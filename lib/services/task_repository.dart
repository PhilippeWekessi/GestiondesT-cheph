import '../models/task.dart';
import 'task_cache.dart';
import 'task_service.dart';

class TasksResult {
  final List<Task> tasks;
  final bool fromCache; // true = affichées hors ligne
  const TasksResult(this.tasks, {required this.fromCache});
}

class TaskRepository {
  final TaskService _service;
  final TaskCache _cache;

  TaskRepository({TaskService? service, TaskCache? cache})
      : _service = service ?? TaskService(),
        _cache = cache ?? TaskCache();

  Future<TasksResult> getTasks() async {
    try {
      final remote = await _service.getTasks();
      await _cache.saveAll(remote);
      return TasksResult(_cache.getAll(), fromCache: false);
    } on ApiException catch (e) {
      if (e.isUnauthorized) rethrow; // session expirée : pas de mode hors ligne
      return TasksResult(_cache.getAll(), fromCache: true);
    }
  }
}