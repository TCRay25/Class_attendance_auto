import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_ble_peripheral/flutter_ble_peripheral.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config/app_config.dart';
import '../core/app_exception.dart';
import '../core/token_codec.dart';

class BleAdvertiserService {
  final FlutterBlePeripheral _peripheral = FlutterBlePeripheral();
  String? _activeToken;

  bool get isActive => _activeToken != null;

  Future<void> start(String token) async {
    final bytes = TokenCodec.decodeBytes(token);
    if (bytes == null) {
      throw const AppException('Cannot advertise an invalid token.');
    }
    if (Platform.isAndroid) {
      final statuses = await [
        Permission.bluetoothScan,
        Permission.bluetoothAdvertise,
        Permission.bluetoothConnect,
      ].request();
      if (statuses.values.any((status) => !status.isGranted)) {
        throw const AppException(
          'Bluetooth permissions are required to broadcast attendance.',
          code: 'bluetooth_permission',
        );
      }
    }
    final supported = await _peripheral.isSupported;
    if (!supported) {
      throw const AppException('This device cannot broadcast BLE signals.');
    }
    if (await _peripheral.isAdvertising) {
      await _peripheral.stop();
    }
    final state = await _peripheral.start(
      advertiseData: AdvertiseDataCore(
        serviceUuid: Platform.isIOS
            ? TokenCodec.sessionUuid(token)
            : AppConfig.bleAdvertisedServiceUuid,
        manufacturerId: Platform.isAndroid ? AppConfig.bleManufacturerId : null,
        manufacturerData: Platform.isAndroid ? Uint8List.fromList(bytes) : null,
        includeTxPowerLevel: false,
      ),
      androidSettings: const AndroidAdvertiseSettings(
        advertiseSettings: AdvertiseSettings(
          connectable: false,
          timeout: 0,
          advertiseMode: AdvertiseMode.advertiseModeBalanced,
          txPowerLevel: AdvertiseTxPower.advertiseTxPowerMedium,
        ),
      ),
    );
    if (state != PeripheralBluetoothState.ready) {
      throw AppException('BLE advertising failed: ${state.name}.');
    }
    _activeToken = token;
  }

  Future<void> updateToken(String token) async {
    await start(token);
  }

  Future<void> stop() async {
    _activeToken = null;
    try {
      await _peripheral.stop();
    } catch (_) {
      // Ignore stop failures.
    }
  }
}
