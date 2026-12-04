import 'package:flutter/material.dart';

enum Priority {
  high('Élevée', Color(0xFFE53935), '#E53935'),
  medium('Moyenne', Color(0xFFFB8C00), '#FB8C00'),
  low('Basse', Color(0xFF43A047), '#43A047');

  final String label;
  final Color color;
  final String hex; // couleur envoyée à l'API
  const Priority(this.label, this.color, this.hex);

  /// Convertit la priorité reçue de l'API (texte libre) en enum
  static Priority fromApi(String? raw) {
    final v = (raw ?? '').toLowerCase();
    if (v.contains('lev') ||
        v.contains('high') ||
        v.contains('haute') ||
        v.contains('urgent')) {
      return Priority.high;
    }
    if (v.contains('moy') || v.contains('med')) {
      return Priority.medium;
    }
    return Priority.low;
  }
}

enum TaskStatus {
  todo('À faire', 'À faire', 'todo', Color(0xFF78909C), Icons.radio_button_unchecked),
  inProgress('En cours', 'En cours', 'in_progress', Color(0xFF1E88E5), Icons.play_circle_outline),
  done('Terminée', 'Terminées', 'done', Color(0xFF00897B), Icons.check_circle_outline);

  final String label;
  final String filterLabel;
  final String apiValue;
  final Color color;
  final IconData icon;
  const TaskStatus(this.label, this.filterLabel, this.apiValue, this.color, this.icon);

  static TaskStatus fromApi(String? raw) {
    final v = (raw ?? '').toLowerCase();
    if (v.contains('progress') || v.contains('cours')) return TaskStatus.inProgress;
    if (v.contains('done') || v.contains('termin')) return TaskStatus.done;
    return TaskStatus.todo;
  }
}

class Task {
  final String id;
  final String title;
  final String content;
  final DateTime date; // échéance (date limite)
  final Priority priority;
  final TaskStatus status;
  final DateTime? createdAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  const Task({
    required this.id,
    required this.title,
    required this.content,
    required this.date,
    required this.priority,
    this.status = TaskStatus.todo,
    this.createdAt,
    this.startedAt,
    this.finishedAt,
  });

  /// En retard : échéance dépassée et tâche pas terminée
  bool get isOverdue =>
      status != TaskStatus.done && date.isBefore(DateTime.now());

  factory Task.fromJson(Map<String, dynamic> json) {
    DateTime? parse(dynamic v) =>
        v == null ? null : DateTime.tryParse(v.toString())?.toLocal();
    final created = parse(json['createdAt']);
    return Task(
      id: json['id'].toString(),
      title: (json['title'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      date: parse(json['dueDate']) ?? created ?? DateTime.now(),
      priority: Priority.fromApi(json['priority']?.toString()),
      status: TaskStatus.fromApi(json['status']?.toString()),
      createdAt: created,
      startedAt: parse(json['startedAt']),
      finishedAt: parse(json['finishedAt']),
    );
  }

  /// Envoyé à l'API (les dates de démarrage et de fin sont posées par le serveur)
  Map<String, dynamic> toJson() => {
        'title': title,
        'content': content,
        'priority': priority.label,
        'color': priority.hex,
        'dueDate': date.toUtc().toIso8601String(),
        'status': status.apiValue,
      };

  /// Enregistré dans le cache Hive
  Map<String, dynamic> toCacheJson() => {
        ...toJson(),
        'id': id,
        'createdAt': createdAt?.toUtc().toIso8601String(),
        'startedAt': startedAt?.toUtc().toIso8601String(),
        'finishedAt': finishedAt?.toUtc().toIso8601String(),
      };
}