import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/app_exception.dart';
import '../core/csv_parser.dart';
import '../core/localization.dart';
import '../data/app_repository.dart';
import '../models/domain.dart';
import 'ble_advertiser_service.dart';
import 'ble_scanner_service.dart';
import 'device_identity_service.dart';
import 'integrity_service.dart';
import 'offline_queue.dart';

class AppState extends ChangeNotifier {
  AppState({
    required this.repository,
    required this.identity,
    required this.integrity,
    required this.offlineQueue,
    required this.preferences,
    required this.scanner,
    required this.advertiser,
  });

  final AppRepository repository;
  final DeviceIdentityService identity;
  final IntegrityService integrity;
  final OfflineQueue offlineQueue;
  final SharedPreferences preferences;
  final BleScannerService scanner;
  final BleAdvertiserService advertiser;
  final Uuid _uuid = const Uuid();

  AppUser? _user;
  AppLanguage _language = AppLanguage.en;
  AppSettingsData _settings = const AppSettingsData(
    attendanceThreshold: 75,
    lateAfterMinutes: 10,
    tokenTtlSeconds: 30,
    offlineGraceSeconds: 300,
    rssiThreshold: -70,
  );
  int _offlineCount = 0;
  bool _busy = false;
  bool _initialized = false;

  AppUser? get user => _user;
  AppLanguage get language => _language;
  AppSettingsData get settings => _settings;
  int get offlineCount => _offlineCount;
  bool get busy => _busy;
  bool get initialized => _initialized;
  bool get isDemo => repository.isDemo;
  bool get isSignedIn => _user != null;
  bool get canCheckIn => _user?.deviceStatus == DeviceStatus.approved;

  Future<void> initialize() async {
    if (_initialized) return;
    final storedLanguage = preferences.getString('app_language');
    if (storedLanguage == 'bn') {
      _language = AppLanguage.bn;
    } else {
      _language = AppLanguage.en;
    }
    L10n.current = _language;
    _offlineCount = offlineQueue.count;
    try {
      _settings = await repository.settings();
    } catch (_) {
      // Keep defaults when settings are unavailable.
    }
    try {
      _user = await repository.restoreSession();
      if (_user != null) {
        await _ensureDeviceBinding();
      }
    } catch (_) {
      _user = null;
    }
    _initialized = true;
    notifyListeners();
    unawaited(integrity.warmUp());
  }

  Future<void> setLanguage(AppLanguage language) async {
    _language = language;
    L10n.current = language;
    await preferences.setString('app_language', language.name);
    notifyListeners();
  }

  Future<AppUser> login({
    required String identifier,
    required String password,
  }) async {
    _setBusy(true);
    try {
      _user = await repository.login(
        identifier: identifier,
        password: password,
      );
      await _ensureDeviceBinding();
      _settings = await repository.settings();
      return _user!;
    } finally {
      _setBusy(false);
    }
  }

  Future<void> logout() async {
    await advertiser.stop();
    await scanner.stop();
    await repository.logout();
    _user = null;
    _offlineCount = offlineQueue.count;
    notifyListeners();
  }

  Future<RegistrationResult> registerStudent({
    required String fullName,
    required String studentId,
    required String departmentId,
    required String semesterId,
    required String sessionLabel,
    required String email,
    required String password,
  }) {
    return repository.registerStudent(
      fullName: fullName,
      studentId: studentId,
      departmentId: departmentId,
      semesterId: semesterId,
      sessionLabel: sessionLabel,
      email: email,
      password: password,
    );
  }

  Future<RegistrationResult> registerTeacher({
    required String fullName,
    required String teacherId,
    required String departmentId,
    required String email,
    required String password,
  }) {
    return repository.registerTeacher(
      fullName: fullName,
      teacherId: teacherId,
      departmentId: departmentId,
      email: email,
      password: password,
    );
  }

  Future<DeviceStatus> bindDevice() async {
    final profile = await identity.profile();
    final requestHash = sha256
        .convert(
          utf8.encode(
            '${profile.fingerprintHash}:${profile.platform}:${profile.model}',
          ),
        )
        .toString();
    final integrityToken = await integrity.token(requestHash);
    final status = await repository.bindDevice(
      profile,
      integrityToken: integrityToken,
    );
    if (_user != null) {
      _user = _user!.copyWith(deviceStatus: status);
      notifyListeners();
    }
    return status;
  }

  Future<void> _ensureDeviceBinding() async {
    final user = _user;
    if (user == null || !user.isStudent) return;
    try {
      final status = await bindDevice();
      _user = _user?.copyWith(deviceStatus: status);
    } catch (_) {
      // Binding can be retried from Settings or the check-in screen.
    }
  }

  Future<PresentResult> checkIn({
    required String sessionId,
    required String token,
    required int rssi,
  }) async {
    final clientRequestId = _uuid.v4();
    final signature = await identity.sign('$sessionId:$token:$clientRequestId');
    try {
      final result = await repository.markPresent(
        sessionId: sessionId,
        token: token,
        rssi: rssi,
        deviceSignature: signature,
        clientRequestId: clientRequestId,
      );
      return result;
    } on AppException catch (error) {
      if (_shouldQueue(error)) {
        await _queueProof(
          sessionId: sessionId,
          token: token,
          rssi: rssi,
          signature: signature,
        );
        return const PresentResult(
          status: AttendanceStatus.present,
          message: 'Saved offline. It will sync automatically.',
          queued: true,
        );
      }
      rethrow;
    } catch (_) {
      await _queueProof(
        sessionId: sessionId,
        token: token,
        rssi: rssi,
        signature: signature,
      );
      return const PresentResult(
        status: AttendanceStatus.present,
        message: 'Saved offline. It will sync automatically.',
        queued: true,
      );
    }
  }

  bool _shouldQueue(AppException error) {
    final message = error.message.toLowerCase();
    return message.contains('network') ||
        message.contains('timeout') ||
        message.contains('failed host lookup') ||
        message.contains('socket') ||
        message.contains('connection');
  }

  Future<void> _queueProof({
    required String sessionId,
    required String token,
    required int rssi,
    required String signature,
  }) async {
    await offlineQueue.add(
      PendingProof(
        id: _uuid.v4(),
        sessionId: sessionId,
        token: token,
        rssi: rssi,
        deviceSignature: signature,
        createdAt: DateTime.now(),
      ),
    );
    _offlineCount = offlineQueue.count;
    notifyListeners();
  }

  Future<int> syncOffline() async {
    final items = offlineQueue.all();
    var synced = 0;
    for (final proof in items) {
      try {
        await repository.markPresent(
          sessionId: proof.sessionId,
          token: proof.token,
          rssi: proof.rssi,
          deviceSignature: proof.deviceSignature,
          clientRequestId: proof.id,
        );
        await offlineQueue.remove(proof.id);
        synced++;
      } catch (error) {
        await offlineQueue.update(
          proof.copyWith(
            attempts: proof.attempts + 1,
            lastError: error.toString(),
          ),
        );
      }
    }
    _offlineCount = offlineQueue.count;
    notifyListeners();
    return synced;
  }

  Future<List<PendingProof>> pendingProofs() async => offlineQueue.all();

  Future<void> clearOffline() async {
    await offlineQueue.clear();
    _offlineCount = 0;
    notifyListeners();
  }

  Future<void> refreshUser() async {
    final restored = await repository.restoreSession();
    if (restored != null) {
      _user = restored;
      notifyListeners();
    }
  }

  Future<void> approveUser(String userId) async {
    await repository.approveUser(userId);
  }

  Future<void> rejectUser(String userId) async {
    await repository.rejectUser(userId);
  }

  Future<CsvImportResult> importValidIds({
    required String departmentId,
    required String semesterId,
    required List<ParsedStudentId> rows,
  }) {
    return repository.importValidStudentIds(
      departmentId: departmentId,
      semesterId: semesterId,
      rows: rows,
    );
  }

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }
}

void unawaited(Future<void> future) {
  future.catchError((_) {});
}
