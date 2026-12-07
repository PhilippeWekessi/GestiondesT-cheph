import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../models/user_profile.dart';
import 'api_config.dart';
import 'biometric_service.dart';
import 'jwt_utils.dart';
import 'profile_photo_store.dart';

class AuthException implements Exception {
  final String message;
  final int? statusCode;
  const AuthException(this.message, {this.statusCode});

  @override
  String toString() => message;
}

class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();
  factory AuthService() => instance;

  static const _storage = FlutterSecureStorage();
  static const _sessionKey = 'auth_session';

  String? _token;
  String? get token => _token;
  bool get isAuthenticated => _token != null && _token!.isNotEmpty;

  Uri _uri(String path) => Uri.parse('${ApiConfig.baseUrl}/auths/$path');

  Future<bool> restoreSession() async {
    String? rawSession;
    try {
      rawSession = await _storage.read(key: _sessionKey);
    } catch (error) {
      throw AuthException('Impossible de restaurer la session : $error');
    }
    if (rawSession == null) return false;

    try {
      final session = jsonDecode(rawSession) as Map<String, dynamic>;
      final token = session['token'] as String?;
      final user = session['user'] as Map<String, dynamic>?;
      if (token == null ||
          token.isEmpty ||
          user == null ||
          isJwtExpired(token)) {
        await logout();
        return false;
      }

      _token = token;
      final profile = UserProfile.fromJson(user);
      currentUser.value = profile.copyWith(
        photoBytes: ProfilePhotoStore.load(profile.email),
      );
      return true;
    } on FormatException {
      await logout();
      return false;
    } on TypeError {
      await logout();
      return false;
    }
  }

  Future<void> register({
    required String fullName,
    required String phone,
    required String email,
    required String password,
  }) async {
    await _request('register', {
      'fullName': fullName,
      'phone': phone,
      'email': email,
      'password': password,
    });
  }

  Future<void> login({
    required String email,
    required String password,
  }) async {
    final session = await _request('login', {
      'email': email,
      'password': password,
    });
    await _startSession(session);
  }

  /// Connexion avec le visage ou l'empreinte
  Future<void> loginWithBiometric() async {
    final bio = BiometricService();
    final account = await bio.account();
    if (account == null) {
      throw const AuthException("La connexion biométrique n'est pas activée");
    }
    final ok = await bio.authenticate('Connectez-vous à Gestion des Tâches');
    if (!ok) throw const AuthException('Vérification biométrique annulée');

    try {
      final session = await _request('biometric/login', {
        'email': account.email,
        'deviceToken': account.deviceToken,
      });
      await _startSession(session);
    } on AuthException catch (e) {
      // Jeton refusé par le serveur : on désactive la fonction sur cet appareil
      if (e.statusCode == 401) await bio.clear();
      rethrow;
    }
  }

  /// Active la connexion biométrique sur cet appareil (mot de passe demandé)
  Future<void> enableBiometric(String password) async {
    final res = await _post(
      'biometric/enable',
      {'password': password},
      authorized: true,
    );
    final deviceToken = res['deviceToken'];
    if (deviceToken is! String) {
      throw const AuthException('Réponse inattendue du serveur');
    }
    await BiometricService().saveAccount(currentUser.value.email, deviceToken);
  }

  Future<void> disableBiometric() async {
    try {
      await _post('biometric/disable', {}, authorized: true);
    } catch (_) {
      // Même si le serveur est injoignable, l'appareil oublie son jeton
    }
    await BiometricService().clear();
  }

  Future<void> _startSession(Map<String, dynamic> session) async {
    final user = session['user'] as Map<String, dynamic>;
    final token = session['token'] as String;

    try {
      await _storage.write(
        key: _sessionKey,
        value: jsonEncode({'token': token, 'user': user}),
      );
    } catch (error) {
      throw AuthException('Impossible de sauvegarder la session : $error');
    }
    _token = token;
    final profile = UserProfile.fromJson(user);
    currentUser.value = profile.copyWith(
      photoBytes: ProfilePhotoStore.load(profile.email),
    );
  }

  Future<Map<String, dynamic>> _request(
    String path,
    Map<String, dynamic> payload,
  ) async {
    final decoded = await _post(path, payload);
    if (decoded['token'] is! String ||
        decoded['user'] is! Map<String, dynamic>) {
      throw const AuthException('Réponse inattendue du serveur');
    }
    return decoded;
  }

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> payload, {
    bool authorized = false,
  }) async {
    late final http.Response response;
    try {
      response = await http
          .post(
            _uri(path),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (authorized && _token != null)
                'Authorization': 'Bearer $_token',
            },
            body: jsonEncode(payload),
          )
          .timeout(const Duration(seconds: 10));
    } catch (_) {
      throw const AuthException('Impossible de joindre le serveur');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw AuthException(
          'Erreur serveur (${response.statusCode})',
          statusCode: response.statusCode,
        );
      }
      throw const AuthException('Réponse inattendue du serveur');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message =
          decoded is Map<String, dynamic> ? decoded['message'] : null;
      throw AuthException(
        message is String ? message : 'Erreur serveur (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }

    if (decoded is! Map<String, dynamic>) {
      throw const AuthException('Réponse inattendue du serveur');
    }
    return decoded;
  }

  Future<String> requestPasswordReset(String email) async {
    final response = await _post('forgot-password', {'email': email});
    final message = response['message'];
    if (message is! String) {
      throw const AuthException('Réponse inattendue du serveur');
    }
    return message;
  }

  Future<String> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final response = await _post('reset-password', {
      'email': email,
      'code': code,
      'newPassword': newPassword,
    });
    final message = response['message'];
    if (message is! String) {
      throw const AuthException('Réponse inattendue du serveur');
    }
    return message;
  }

    /// Enregistre le nom, le téléphone et l'email sur le serveur
  Future<void> updateProfile({
    required String fullName,
    required String phone,
    required String email,
  }) async {
    final oldEmail = currentUser.value.email;
    final photo = currentUser.value.photoBytes;

    final session = await _patch('me', {
      'fullName': fullName,
      'phone': phone,
      'email': email,
    });
    await _startSession(session);

    final newEmail = currentUser.value.email;
    if (newEmail.toLowerCase() != oldEmail.toLowerCase()) {
      // L'email a changé : la photo et la biométrie suivent le compte
      if (photo != null) await ProfilePhotoStore.save(newEmail, photo);
      final bio = BiometricService();
      final account = await bio.account();
      if (account != null &&
          account.email.toLowerCase() == oldEmail.toLowerCase()) {
        await bio.saveAccount(newEmail, account.deviceToken);
      }
    }
    if (photo != null) {
      currentUser.value = currentUser.value.copyWith(photoBytes: photo);
    }
  }

  /// Change le mot de passe (l'ancien est vérifié par le serveur)
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await _post('change-password', {
      'currentPassword': currentPassword,
      'newPassword': newPassword,
    }, authorized: true);

    // Le serveur a désactivé la biométrie des appareils : on l'oublie ici aussi
    final bio = BiometricService();
    final account = await bio.account();
    if (account != null &&
        account.email.toLowerCase() == currentUser.value.email.toLowerCase()) {
      await bio.clear();
    }
  }

  Future<Map<String, dynamic>> _patch(
    String path,
    Map<String, dynamic> payload,
  ) async {
    late final http.Response response;
    try {
      final request = http.Request('PATCH', _uri(path))
        ..headers.addAll({
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          if (_token != null) 'Authorization': 'Bearer $_token',
        })
        ..body = jsonEncode(payload);
      response = await http.Response.fromStream(
        await request.send().timeout(const Duration(seconds: 10)),
      );
    } catch (_) {
      throw const AuthException('Impossible de joindre le serveur');
    }

    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } on FormatException {
      throw AuthException(
        'Erreur serveur (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      final message =
          decoded is Map<String, dynamic> ? decoded['message'] : null;
      throw AuthException(
        message is String ? message : 'Erreur serveur (${response.statusCode})',
        statusCode: response.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['token'] is! String ||
        decoded['user'] is! Map<String, dynamic>) {
      throw const AuthException('Réponse inattendue du serveur');
    }
    return decoded;
  }
  /// Déconnexion : la biométrie de l'appareil reste activée pour la reconnexion
  Future<void> logout() async {
    try {
      await _storage.delete(key: _sessionKey);
    } catch (error) {
      throw AuthException('Impossible de supprimer la session : $error');
    }
    _token = null;
    currentUser.value = UserProfile.empty;
  }
}