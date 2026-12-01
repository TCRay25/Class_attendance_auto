import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/app_config.dart';
import '../core/app_exception.dart';
import '../core/rssi_filter.dart';
import '../core/token_codec.dart';
import 'device_identity_service.dart';

class BleSignal {
  const BleSignal({
    required this.token,
    required this.rssi,
    required this.smoothedRssi,
    required this.qualified,
    required this.deviceId,
    required this.seenAt,
  });

  final String token;
  final int rssi;
  final int smoothedRssi;
  final bool qualified;
  final String deviceId;
  final DateTime seenAt;
}

class BleScannerService {
  BleScannerService(this._identity);

  final DeviceIdentityService _identity;
  final _controller = StreamController<BleSignal>.broadcast();
  final Map<String, RssiFilter> _filters = {};
  StreamSubscription<List<ScanResult>>? _subscription;

  Stream<BleSignal> get signals => _controller.stream;

  Future<bool> isSupported() async {
    if (Platform.isIOS) return true;
    if (!Platform.isAndroid) return false;
    final sdk = await _identity.androidSdkInt();
    return sdk != null && sdk >= 31;
  }

  Future<void> start({
    required int sessionShortId,
    int threshold = AppConfig.rssiThreshold,
    Duration timeout = const Duration(minutes: 2),
  }) async {
    if (!await isSupported()) {
      throw const AppException(
        'BLE check-in requires Android 12 or newer.',
        code: 'android_12_required',
      );
    }
    if (Platform.isAndroid) {
      final status = await Permission.bluetoothScan.request();
      if (!status.isGranted) {
        throw const AppException(
          'Bluetooth scan permission is required.',
          code: 'bluetooth_permission',
        );
      }
    }
    final adapter = await FlutterBluePlus.adapterState
        .where((state) => state != BluetoothAdapterState.unknown)
        .first
        .timeout(const Duration(seconds: 5));
    if (adapter != BluetoothAdapterState.on) {
      throw const AppException(
        'Turn on Bluetooth to check in.',
        code: 'bluetooth_off',
      );
    }
    await stop();
    _filters.clear();
    await FlutterBluePlus.startScan(
      withServices: [Guid(AppConfig.bleServiceUuid)],
      continuousUpdates: true,
      timeout: timeout,
      androidUsesFineLocation: false,
    );
    _subscription = FlutterBluePlus.onScanResults.listen((results) {
      for (final result in results) {
        _handleResult(result, sessionShortId, threshold);
      }
    });
  }

  void _handleResult(ScanResult result, int sessionShortId, int threshold) {
    final raw =
        result.advertisementData.manufacturerData[AppConfig.bleManufacturerId];
    if (raw == null || raw.length < TokenCodec.tokenLength) return;
    final bytes = Uint8List.fromList(raw);
    final token = TokenCodec.encode(bytes);
    final payload = TokenCodec.parse(token);
    if (payload == null || payload.sessionShortId != sessionShortId) return;
    final deviceId = result.device.remoteId.str;
    final filter = _filters.putIfAbsent(
      deviceId,
      () => RssiFilter(threshold: threshold),
    );
    final qualified = filter.add(result.rssi);
    if (_controller.isClosed) return;
    _controller.add(
      BleSignal(
        token: token,
        rssi: result.rssi,
        smoothedRssi: filter.median,
        qualified: qualified,
        deviceId: deviceId,
        seenAt: DateTime.now(),
      ),
    );
  }

  Future<void> stop() async {
    await _subscription?.cancel();
    _subscription = null;
    try {
      await FlutterBluePlus.stopScan();
    } catch (_) {
      // Scan may not have started.
    }
  }

  Future<void> dispose() async {
    await stop();
    await _controller.close();
  }
}
