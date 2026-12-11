import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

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
  // Le backend gratuit peut mettre une minute à se réveiller
  static const Duration _timeout = Duration(seconds: 60);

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
      unawaited(_syncPhoto());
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
    await _post('register', {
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
    final session = _session(
      await _post('login', {'email': email, 'password': password}),
    );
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
      final session = _session(
        await _post('biometric/login', {
          'email': account.email,
          'deviceToken': account.deviceToken,
        }),
      );
      await _startSession(session);
    } on AuthException catch (e) {
      // Jeton refusé par le serveur : on désactive la fonction sur cet appareil
      if (e.statusCode == 401) await bio.clear();
      rethrow;
    }
  }

  /// Active la connexion biométrique sur cet appareil (mot de passe demandé)
  Future<void> enableBiometric(String password, BiometricMethod method) async {
    final res = await _post(
      'biometric/enable',
      {'password': password},
      authorized: true,
    );
    final deviceToken = res['deviceToken'];
    if (deviceToken is! String) {
      throw const AuthException('Réponse inattendue du serveur');
    }
    await BiometricService().saveAccount(
      currentUser.value.email,
      deviceToken,
      method,
    );
  }

  Future<void> disableBiometric() async {
    try {
      await _post('biometric/disable', {}, authorized: true);
    } catch (_) {
      // Même si le serveur est injoignable, l'appareil oublie son jeton
    }
    await BiometricService().clear();
  }

  /// Enregistre le nom, le téléphone et l'email sur le serveur
  Future<void> updateProfile({
    required String fullName,
    required String phone,
    required String email,
  }) async {
    final oldEmail = currentUser.value.email;
    final photo = currentUser.value.photoBytes;

    final session = _session(
      await _call('PATCH', 'me', {
        'fullName': fullName,
        'phone': phone,
        'email': email,
      }, authorized: true),
    );
    await _startSession(session);

    final newEmail = currentUser.value.email;
    if (newEmail.toLowerCase() != oldEmail.toLowerCase()) {
      // L'email a changé : la photo et la biométrie suivent le compte
      if (photo != null) await ProfilePhotoStore.save(newEmail, photo);
      final bio = BiometricService();
      final account = await bio.account();
      if (account != null &&
          account.email.toLowerCase() == oldEmail.toLowerCase()) {
        await bio.saveAccount(newEmail, account.deviceToken, account.method);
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

  /// Envoie la photo de profil au serveur pour qu'elle suive le compte
  Future<void> uploadPhoto(Uint8List bytes) async {
    await _call('PUT', 'me/photo', {
      'photo': base64Encode(bytes),
    }, authorized: true);
  }

  /// Récupère la photo du serveur ; si le serveur n'en a pas mais que cet
  /// appareil en a une, elle lui est envoyée.
  Future<void> _syncPhoto() async {
    try {
      final res = await _call('GET', 'me/photo', null, authorized: true);
      final email = currentUser.value.email;
      final remote = res['photo'];
      if (remote is String && remote.isNotEmpty) {
        final bytes = base64Decode(remote);
        await ProfilePhotoStore.save(email, bytes);
        currentUser.value = currentUser.value.copyWith(photoBytes: bytes);
      } else {
        final local = ProfilePhotoStore.load(email);
        if (local != null) await uploadPhoto(local);
      }
    } catch (_) {
      // Hors ligne ou serveur en veille : on garde la copie locale
    }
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
    unawaited(_syncPhoto());
  }

  Map<String, dynamic> _session(Map<String, dynamic> decoded) {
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
  }) =>
      _call('POST', path, payload, authorized: authorized);

  /// Un seul endroit pour tous les appels au serveur (GET, POST, PATCH, PUT)
  Future<Map<String, dynamic>> _call(
    String method,
    String path,
    Map<String, dynamic>? payload, {
    bool authorized = false,
  }) async {
    late final http.Response response;
    try {
      final request = http.Request(method, _uri(path))
        ..headers.addAll({
          'Accept': 'application/json',
          if (payload != null) 'Content-Type': 'application/json',
          if (authorized && _token != null) 'Authorization': 'Bearer $_token',
        });
      if (payload != null) request.body = jsonEncode(payload);
      response = await http.Response.fromStream(
        await request.send().timeout(_timeout),
      );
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