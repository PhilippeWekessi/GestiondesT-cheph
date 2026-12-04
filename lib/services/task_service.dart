import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/task.dart';
import 'api_config.dart';
import 'auth_service.dart';

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  const ApiException(this.message, {this.statusCode});

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

String errorMessage(Object e) =>
    e is ApiException ? e.message : 'Une erreur est survenue';

class TaskService {
  static const String _tasksPath = '/task';

  static const Duration _timeout = Duration(seconds: 10);
  static const Map<String, String> _baseHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  Uri _uri([String suffix = '']) =>
      Uri.parse('${ApiConfig.baseUrl}$_tasksPath$suffix');

  Map<String, String> _headers() {
    final token = AuthService().token;
    return {
      ..._baseHeaders,
      if (token != null) 'Authorization': 'Bearer $token',
    };
  }

  Future<http.Response> _send(Future<http.Response> Function() request) async {
    try {
      final res = await request().timeout(_timeout);
      if (res.statusCode < 200 || res.statusCode >= 300) {
        throw ApiException(
          res.statusCode == 401
              ? 'Session expirée, reconnectez-vous'
              : 'Erreur serveur (${res.statusCode})',
          statusCode: res.statusCode,
        );
      }
      return res;
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException('Le serveur ne répond pas');
    } catch (_) {
      throw const ApiException('Impossible de joindre le serveur');
    }
  }

  /// Certaines API renvoient directement l'objet, d'autres {"data": {...}}
  Map<String, dynamic> _asMap(dynamic body) {
    if (body is Map<String, dynamic>) {
      final data = body['data'];
      return data is Map<String, dynamic> ? data : body;
    }
    throw const ApiException('Réponse inattendue du serveur');
  }

  /// Lire : récupérer la liste des tâches
  Future<List<Task>> getTasks() async {
    final headers = _headers();
    final res = await _send(() => http.get(_uri(), headers: headers));
    final body = jsonDecode(res.body);
    final list =
        body is List ? body : (body is Map ? (body['data'] as List? ?? []) : []);
    return list.map((e) => Task.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// Créer une tâche
  Future<Task> createTask(Task task) async {
    final headers = _headers();
    final res = await _send(
      () => http.post(_uri(), headers: headers, body: jsonEncode(task.toJson())),
    );
    return Task.fromJson(_asMap(jsonDecode(res.body)));
  }

  /// Modifier une tâche (PATCH, confirmé par Swagger)
  Future<Task> updateTask(Task task) async {
    final headers = _headers();
    final res = await _send(
      () => http.patch(
        _uri('/${task.id}'),
        headers: headers,
        body: jsonEncode(task.toJson()),
      ),
    );
    return Task.fromJson(_asMap(jsonDecode(res.body)));
  }

  /// Changer seulement le statut (le serveur pose les dates de démarrage et de fin)
  Future<Task> changeStatus(String id, TaskStatus status) async {
    final headers = _headers();
    final res = await _send(
      () => http.patch(
        _uri('/$id'),
        headers: headers,
        body: jsonEncode({'status': status.apiValue}),
      ),
    );
    return Task.fromJson(_asMap(jsonDecode(res.body)));
  }

  /// Supprimer une tâche
  Future<void> deleteTask(String id) async {
    final headers = _headers();
    await _send(() => http.delete(_uri('/$id'), headers: headers));
  }
}