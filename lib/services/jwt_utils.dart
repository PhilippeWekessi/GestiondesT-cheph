import 'dart:convert';

bool isJwtExpired(String token) {
  final parts = token.split('.');
  if (parts.length != 3) return true;

  try {
    final decodedPayload = utf8.decode(
      base64Url.decode(base64Url.normalize(parts[1])),
    );
    final payload = jsonDecode(decodedPayload) as Map<String, dynamic>;
    final expiresAt = payload['exp'];
    if (expiresAt is! num) return true;
    return expiresAt <= DateTime.now().millisecondsSinceEpoch / 1000;
  } on FormatException {
    return true;
  } on TypeError {
    return true;
  }
}
