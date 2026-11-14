import 'dart:convert';

import 'package:hive_flutter/hive_flutter.dart';

import '../models/task.dart';
import '../models/user_profile.dart';

class TaskCache {
  static const String _boxName = 'tasks_cache';

  /// À appeler une fois au démarrage (dans main)
  static Future<void> init() async {
    await Hive.initFlutter();
    await Hive.openBox<String>(_boxName);
  }

  Box<String> get _box => Hive.box<String>(_boxName);

  /// Une entrée par utilisateur
  String get _key => 'tasks_${currentUser.value.email}';

  Future<void> saveAll(List<Task> tasks) async {
    final data = tasks.map((t) => {...t.toJson(), 'id': t.id}).toList();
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