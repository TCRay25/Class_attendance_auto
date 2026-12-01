import 'dart:io';

import 'package:app_attest/app_attest.dart';

import '../config/app_config.dart';

class IntegrityService {
  bool _warmedUp = false;

  Future<void> warmUp() async {
    if (!AppConfig.hasPlayIntegrity || !Platform.isAndroid) return;
    try {
      final supported = await AppAttest.isSupported();
      if (!supported) return;
      await AppAttest.preparePlayIntegrityTokenProvider(
        cloudProjectNumber: AppConfig.playIntegrityCloudProjectNumber,
      );
      _warmedUp = true;
    } catch (_) {
      _warmedUp = false;
    }
  }

  Future<String?> token(String requestHash) async {
    if (!AppConfig.hasPlayIntegrity || !Platform.isAndroid) return null;
    try {
      if (!_warmedUp) {
        await warmUp();
      }
      if (!_warmedUp) return null;
      return await AppAttest.requestStandardPlayIntegrityToken(
        requestHash: requestHash,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> clear() async {
    if (!Platform.isAndroid) return;
    try {
      await AppAttest.clearPreparedPlayIntegrityTokenProvider();
    } catch (_) {
      // Ignore.
    }
    _warmedUp = false;
  }
}
