import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../config/app_config.dart';

class TokenPayload {
  const TokenPayload({
    required this.version,
    required this.sessionShortId,
    required this.step,
    required this.hmac,
  });

  final int version;
  final int sessionShortId;
  final int step;
  final Uint8List hmac;
}

class TokenCodec {
  static const int tokenLength = 16;
  static const int _payloadLength = 8;
  static const int _hmacLength = 8;

  static String encode(Uint8List bytes) =>
      base64Url.encode(bytes).replaceAll('=', '');

  static Uint8List? decodeBytes(String token) {
    try {
      final normalized = base64Url.normalize(token);
      final bytes = base64Url.decode(normalized);
      if (bytes.length != tokenLength) return null;
      if (bytes[0] != AppConfig.tokenVersion) return null;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  static TokenPayload? parse(String token) {
    final bytes = decodeBytes(token);
    if (bytes == null) return null;
    final sessionShortId = (bytes[1] << 16) | (bytes[2] << 8) | bytes[3];
    final step =
        (bytes[4] << 24) | (bytes[5] << 16) | (bytes[6] << 8) | bytes[7];
    return TokenPayload(
      version: bytes[0],
      sessionShortId: sessionShortId,
      step: step,
      hmac: Uint8List.fromList(bytes.sublist(_payloadLength)),
    );
  }

  static String create({
    required List<int> secret,
    required int sessionShortId,
    required int step,
  }) {
    final payload = Uint8List(_payloadLength);
    payload[0] = AppConfig.tokenVersion;
    payload[1] = (sessionShortId >> 16) & 0xFF;
    payload[2] = (sessionShortId >> 8) & 0xFF;
    payload[3] = sessionShortId & 0xFF;
    payload[4] = (step >> 24) & 0xFF;
    payload[5] = (step >> 16) & 0xFF;
    payload[6] = (step >> 8) & 0xFF;
    payload[7] = step & 0xFF;

    final digest = Hmac(sha256, secret).convert(payload).bytes;
    final token = Uint8List(tokenLength)
      ..setRange(0, _payloadLength, payload)
      ..setRange(_payloadLength, tokenLength, digest.sublist(0, _hmacLength));
    return encode(token);
  }

  static String sessionUuid(String token) {
    final bytes = decodeBytes(token);
    if (bytes == null) return AppConfig.bleServiceUuid;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }
}
