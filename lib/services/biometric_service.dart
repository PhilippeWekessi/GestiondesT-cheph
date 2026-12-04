import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

class BiometricAccount {
  final String email;
  final String deviceToken;
  const BiometricAccount({required this.email, required this.deviceToken});
}

class BiometricService {
  BiometricService._();
  static final BiometricService instance = BiometricService._();
  factory BiometricService() => instance;

  static const _storage = FlutterSecureStorage();
  static const _key = 'biometric_account';
  final LocalAuthentication _auth = LocalAuthentication();

  /// Le téléphone sait-il faire de la biométrie, et est-elle enregistrée ?
  Future<bool> isAvailable() async {
    if (kIsWeb) return false; // pas de biométrie dans le navigateur
    try {
      if (!await _auth.isDeviceSupported()) return false;
      final types = await _auth.getAvailableBiometrics();
      return types.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  /// Ouvre la fenêtre système (visage ou empreinte)
  Future<bool> authenticate(String reason) async {
    if (kIsWeb) return false;
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } catch (_) {
      return false;
    }
  }

  Future<BiometricAccount?> account() async {
    try {
      final raw = await _storage.read(key: _key);
      if (raw == null) return null;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return BiometricAccount(
        email: map['email'] as String,
        deviceToken: map['deviceToken'] as String,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveAccount(String email, String deviceToken) {
    return _storage.write(
      key: _key,
      value: jsonEncode({'email': email, 'deviceToken': deviceToken}),
    );
  }

  Future<void> clear() => _storage.delete(key: _key);
}