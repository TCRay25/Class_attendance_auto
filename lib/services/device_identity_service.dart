import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/domain.dart';

class DeviceIdentityService {
  DeviceIdentityService({
    FlutterSecureStorage? storage,
    DeviceInfoPlugin? deviceInfo,
  }) : _storage = storage ?? const FlutterSecureStorage(),
       _deviceInfo = deviceInfo ?? DeviceInfoPlugin();

  static const _secretKey = 'gstu_device_secret_v1';
  final FlutterSecureStorage _storage;
  final DeviceInfoPlugin _deviceInfo;
  String? _cachedSecret;

  Future<String> getOrCreateSecret() async {
    if (_cachedSecret != null) return _cachedSecret!;
    try {
      final existing = await _storage.read(key: _secretKey);
      if (existing != null && existing.isNotEmpty) {
        _cachedSecret = existing;
        return existing;
      }
    } catch (_) {
      // Fall through to a memory-only secret if secure storage is unavailable.
    }
    final random = Random.secure();
    final bytes = List<int>.generate(32, (_) => random.nextInt(256));
    final secret = base64Url.encode(bytes);
    _cachedSecret = secret;
    try {
      await _storage.write(key: _secretKey, value: secret);
    } catch (_) {
      // Keep the in-memory secret for this session.
    }
    return secret;
  }

  Future<DeviceProfile> profile() async {
    final secret = await getOrCreateSecret();
    var platform = 'unknown';
    var model = 'Unknown device';
    var osVersion = 'Unknown OS';
    var stableId = '';

    try {
      if (Platform.isAndroid) {
        platform = 'android';
        final info = await _deviceInfo.androidInfo;
        model = '${info.manufacturer} ${info.model}'.trim();
        osVersion =
            'Android ${info.version.release} (SDK ${info.version.sdkInt})';
        stableId = '${info.id}|${info.board}|${info.hardware}';
      } else if (Platform.isIOS) {
        platform = 'ios';
        final info = await _deviceInfo.iosInfo;
        model = info.utsname.machine;
        osVersion = 'iOS ${info.systemVersion}';
        stableId = info.identifierForVendor ?? info.utsname.machine;
      }
    } catch (_) {
      // Device metadata is best effort. The secret still binds the install.
    }

    final fingerprint = sha256
        .convert(utf8.encode('$platform|$stableId|$model|$osVersion'))
        .toString();
    return DeviceProfile(
      fingerprintHash: fingerprint,
      platform: platform,
      model: model,
      osVersion: osVersion,
      secret: secret,
    );
  }

  Future<String> sign(String payload) async {
    final secret = await getOrCreateSecret();
    return Hmac(
      sha256,
      utf8.encode(secret),
    ).convert(utf8.encode(payload)).toString();
  }

  Future<int?> androidSdkInt() async {
    if (!Platform.isAndroid) return null;
    try {
      final info = await _deviceInfo.androidInfo;
      return info.version.sdkInt;
    } catch (_) {
      return null;
    }
  }
}
