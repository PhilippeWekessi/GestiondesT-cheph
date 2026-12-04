import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import '../models/task.dart';
import '../models/user_profile.dart';
import 'secure_hive.dart';

class TaskCache {
  Box<String> get _box => Hive.box<String>(SecureHive.tasksBox);

  /// Une entrée par utilisateur
  String get _key => 'tasks_${currentUser.value.email}';

  Future<void> saveAll(List<Task> tasks) async {
    final data = tasks.map((t) => t.toCacheJson()).toList();
    await _box.put(_key, jsonEncode(data));
  }

  List<Task> getAll() {
    final raw = _box.get(_key);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => Task.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> clear() => _box.clear();
}