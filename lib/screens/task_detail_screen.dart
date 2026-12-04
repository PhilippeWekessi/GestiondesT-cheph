import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../models/task.dart';
import '../services/task_service.dart';
import '../widgets/priority_badge.dart';
import '../widgets/status_badge.dart';
import 'add_task_screen.dart';

class TaskDetailScreen extends StatefulWidget {
  final Task task;

  const TaskDetailScreen({super.key, required this.task});

  @override
  State<TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends State<TaskDetailScreen> {
  final TaskService _service = TaskService();
  final DateFormat _fmt = DateFormat('d MMM y, HH:mm', 'fr_FR');

  late Task _task;
  bool _busy = false;
  bool _changed = false; // true si la liste doit se recharger

  @override
  void initState() {
    super.initState();
    _task = widget.task;
  }

  Future<void> _edit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AddTaskScreen(task: _task)),
    );
    if (changed == true && mounted) {
      Navigator.pop(context, true); // la liste se recharge
    }
  }

  Future<void> _changeStatus(TaskStatus next) async {
    setState(() => _busy = true);
    try {
      final updated = await _service.changeStatus(_task.id, next);
      if (!mounted) return;
      setState(() {
        _task = updated;
        _changed = true;
        _busy = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }

  Future<void> _delete() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la tâche'),
        content: const Text('Voulez-vous vraiment supprimer cette tâche ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Annuler'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text(
              'Supprimer',
              style: TextStyle(color: Color(0xFFE53935)),
            ),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;

    setState(() => _busy = true);
    try {
      await _service.deleteTask(_task.id);
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(errorMessage(e))),
      );
    }
  }

  Widget _dateRow(IconData icon, String label, DateTime? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: Colors.black54),
          const SizedBox(width: 10),
          Expanded(
            child: Text(label, style: const TextStyle(color: Colors.black54)),
          ),
          Text(
            value == null ? '—' : _fmt.format(value),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final task = _task;
    final done = task.status == TaskStatus.done;

    // Action principale selon le statut
    TaskStatus? next;
    String? nextLabel;
    IconData? nextIcon;
    if (task.status == TaskStatus.todo) {
      next = TaskStatus.inProgress;
      nextLabel = 'Démarrer la tâche';
      nextIcon = Icons.play_arrow;
    } else if (task.status == TaskStatus.inProgress) {
      next = TaskStatus.done;
      nextLabel = 'Marquer comme terminée';
      nextIcon = Icons.check;
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Détails de la tâche')),
        body: Column(
          children: [
            if (_busy) const LinearProgressIndicator(),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      task.title,
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        decoration: done ? TextDecoration.lineThrough : null,
                        color: done ? Colors.black54 : Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        PriorityBadge(priority: task.priority),
                        StatusBadge(status: task.status),
                        if (task.isOverdue) const OverdueBadge(),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(
                      task.content,
                      style: const TextStyle(fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          _dateRow(Icons.edit_calendar, 'Créée le', task.createdAt),
                          _dateRow(Icons.play_circle_outline, 'Démarrée le', task.startedAt),
                          _dateRow(Icons.check_circle_outline, 'Terminée le', task.finishedAt),
                          _dateRow(Icons.event, 'Échéance', task.date),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                    if (next != null) ...[
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _changeStatus(next!),
                        icon: Icon(nextIcon),
                        label: Text(nextLabel!),
                      ),
                      const SizedBox(height: 10),
                    ],
                    OutlinedButton(
                      onPressed: _busy ? null : _edit,
                      child: const Text('Modifier'),
                    ),
                    const SizedBox(height: 10),
                    FilledButton(
                      onPressed: _busy ? null : _delete,
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFFE53935),
                      ),
                      child: const Text('Supprimer'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: _busy ? null : () => Navigator.pop(context, _changed),
                      child: const Text('Retour à la liste'),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}