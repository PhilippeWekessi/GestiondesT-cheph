import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

enum BiometricMethod { fingerprint, face }

class BiometricAccount {
  final String email;
  final String deviceToken;
  final BiometricMethod method;
  const BiometricAccount({
    required this.email,
    required this.deviceToken,
    required this.method,
  });
}

class BiometricService {
  BiometricService._();
  static final BiometricService instance = BiometricService._();
  factory BiometricService() => instance;

  static const _storage = FlutterSecureStorage();
  static const _key = 'biometric_account';
  final LocalAuthentication _auth = LocalAuthentication();

  /// Méthodes que le téléphone peut proposer.
  /// Android ne précise souvent pas si c'est le visage ou l'empreinte :
  /// dans ce cas on propose les deux, et c'est le téléphone qui choisit le capteur.
  Future<Set<BiometricMethod>> availableMethods() async {
    if (kIsWeb) return {}; // pas de biométrie dans le navigateur
    try {
      if (!await _auth.isDeviceSupported()) return {};
      final types = await _auth.getAvailableBiometrics();
      final result = <BiometricMethod>{};
      for (final type in types) {
        if (type == BiometricType.fingerprint) {
          result.add(BiometricMethod.fingerprint);
        } else if (type == BiometricType.face) {
          result.add(BiometricMethod.face);
        } else if (type == BiometricType.strong || type == BiometricType.weak) {
          result.addAll(BiometricMethod.values);
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<bool> isAvailable() async => (await availableMethods()).isNotEmpty;

  /// Ouvre la fenêtre système (visage ou empreinte, selon le téléphone)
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
        method: BiometricMethod.values.firstWhere(
          (m) => m.name == map['method'],
          orElse: () => BiometricMethod.fingerprint,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveAccount(
    String email,
    String deviceToken,
    BiometricMethod method,
  ) {
    return _storage.write(
      key: _key,
      value: jsonEncode({
        'email': email,
        'deviceToken': deviceToken,
        'method': method.name,
      }),
    );
  }

  Future<void> clear() => _storage.delete(key: _key);
}