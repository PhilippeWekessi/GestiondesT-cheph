import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gestion_taches/services/jwt_utils.dart';

String _tokenWithPayload(String payload) {
  final encoded = base64Url.encode(utf8.encode(payload)).replaceAll('=', '');
  return 'header.$encoded.signature';
}

void main() {
  test('expired JWT is rejected', () {
    expect(isJwtExpired(_tokenWithPayload('{"exp":1}')), isTrue);
  });

  test('JWT with a future expiration is accepted', () {
    final expiration =
        DateTime.now().add(const Duration(minutes: 5)).millisecondsSinceEpoch ~/
        1000;
    expect(isJwtExpired(_tokenWithPayload('{"exp":$expiration}')), isFalse);
  });

  test('malformed JWT or missing expiration is rejected', () {
    expect(isJwtExpired('not.a.jwt.token'), isTrue);
    expect(isJwtExpired(_tokenWithPayload('{}')), isTrue);
  });
}
