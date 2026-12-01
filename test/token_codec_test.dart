import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/config/app_config.dart';
import 'package:gstu_attendence/core/token_codec.dart';

void main() {
  final secret = List<int>.generate(32, (index) => index);
  const shortId = 0xABCDEF;
  const step = 42;

  test('creates and parses a 16-byte token', () {
    final token = TokenCodec.create(
      secret: secret,
      sessionShortId: shortId,
      step: step,
    );
    final bytes = TokenCodec.decodeBytes(token);
    expect(bytes, isNotNull);
    expect(bytes!.length, TokenCodec.tokenLength);
    expect(bytes.first, AppConfig.tokenVersion);

    final payload = TokenCodec.parse(token);
    expect(payload, isNotNull);
    expect(payload!.sessionShortId, shortId);
    expect(payload.step, step);
    expect(payload.hmac.length, 8);
  });

  test('token generation is deterministic', () {
    final first = TokenCodec.create(
      secret: secret,
      sessionShortId: shortId,
      step: step,
    );
    final second = TokenCodec.create(
      secret: secret,
      sessionShortId: shortId,
      step: step,
    );
    expect(first, second);
  });

  test('different steps produce different tokens', () {
    final first = TokenCodec.create(
      secret: secret,
      sessionShortId: shortId,
      step: step,
    );
    final second = TokenCodec.create(
      secret: secret,
      sessionShortId: shortId,
      step: step + 1,
    );
    expect(first, isNot(second));
  });

  test('rejects invalid and wrong-version tokens', () {
    expect(TokenCodec.decodeBytes('not-a-token'), isNull);
    final wrongVersion = Uint8List(16)..[0] = 0x01;
    final encoded = base64Url.encode(wrongVersion).replaceAll('=', '');
    expect(TokenCodec.decodeBytes(encoded), isNull);
    expect(TokenCodec.decodeBytes('AAAA'), isNull);
  });

  test('session uuid is derived from token bytes', () {
    final token = TokenCodec.create(
      secret: secret,
      sessionShortId: shortId,
      step: step,
    );
    final uuid = TokenCodec.sessionUuid(token);
    expect(
      uuid,
      matches(
        RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        ),
      ),
    );
  });
}
