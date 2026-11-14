import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../main.dart';
import '../models/task.dart';
import '../models/user_profile.dart';
import '../services/auth_service.dart';
import '../services/task_cache.dart';
import '../services/task_repository.dart';
import '../services/task_service.dart';
import '../widgets/priority_badge.dart';
import '../widgets/user_avatar.dart';
import 'add_task_screen.dart';
import 'login_screen.dart';
import 'profile_screen.dart';
import 'task_detail_screen.dart';

class TaskListScreen extends StatefulWidget {
  const TaskListScreen({super.key});

  @override
  State<TaskListScreen> createState() => _TaskListScreenState();
}

class _TaskListScreenState extends State<TaskListScreen> {
  final DateFormat _fmt = DateFormat('d MMM y, HH:mm', 'fr_FR');
  final TaskRepository _repository = TaskRepository();
  final TextEditingController _searchCtrl = TextEditingController();

  List<Task> _tasks = [];
  bool _loading = true;
  bool _offline = false;
  String? _error;

  String _query = ''; // recherche par titre
  Priority? _filter; // null = toutes les priorités

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  /// Tâches après application de la recherche et du filtre
  List<Task> get _visibleTasks => _tasks.where((t) {
        final matchTitle = _query.isEmpty || t.title.toLowerCase().contains(_query);
        final matchPriority = _filter == null || t.priority == _filter;
        return matchTitle && matchPriority;
      }).toList();

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await _repository.getTasks();
      if (!mounted) return;
      setState(() {
        _tasks = result.tasks;
        _offline = result.fromCache;
        _loading = false;
        if (result.fromCache && result.tasks.isEmpty) {
          _error = 'Aucune connexion et aucune donnée enregistrée sur cet appareil';
        }
      });
    } catch (e) {
      if (!mounted) return;
      if (e is ApiException && e.isUnauthorized) {
        await _sessionExpired();
        return;
      }
      setState(() {
        _error = errorMessage(e);
        _loading = false;
      });
    }
  }

  /// Token expiré : on nettoie et on renvoie à la connexion
  Future<void> _sessionExpired() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      await TaskCache().clear();
      await AuthService().logout();
    } catch (_) {}
    navigator.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
    messenger.showSnackBar(
      const SnackBar(content: Text('Session expirée, reconnectez-vous')),
    );
  }

  /// Liste -> écran d'ajout
  Future<void> _openAdd() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const AddTaskScreen()),
    );
    if (changed == true) _load();
  }

  /// Liste -> écran de détails
  Future<void> _openDetail(Task task) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => TaskDetailScreen(task: task)),
    );
    if (changed == true) _load();
  }

  Future<void> _logout() async {
    try {
      await TaskCache().clear(); // avant logout : on a encore l'utilisateur
      await AuthService().logout();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e is AuthException ? e.message : e.toString())),
      );
      return;
    }
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  Widget _offlineBanner() {
    return Container(
      width: double.infinity,
      color: const Color(0xFFFFF3E0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: const Row(
        children: [
          Icon(Icons.cloud_off, size: 18, color: Color(0xFFFB8C00)),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              "Mode hors ligne : tâches enregistrées sur l'appareil",
              style: TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  /// Puce de filtre (Toutes / Élevée / Moyenne / Basse)
  Widget _chip(String label, Priority? value, Color color) {
    final selected = _filter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        selectedColor: color,
        labelStyle: TextStyle(color: selected ? Colors.white : Colors.black87),
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  /// Barre de recherche + filtres de priorité
  Widget _searchAndFilters() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Column(
        children: [
          TextField(
            controller: _searchCtrl,
            onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            decoration: InputDecoration(
              hintText: 'Rechercher une tâche par titre',
              prefixIcon: const Icon(Icons.search),
              isDense: true,
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _query = '');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _chip('Toutes', null, kPrimary),
                for (final p in Priority.values) _chip(p.label, p, p.color),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 56, color: Colors.black38),
              const SizedBox(height: 12),
              Text(_error!, textAlign: TextAlign.center),
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Réessayer')),
            ],
          ),
        ),
      );
    }

    final tasks = _visibleTasks;

    return RefreshIndicator(
      onRefresh: _load,
      child: tasks.isEmpty
          ? ListView(
              children: [
                const SizedBox(height: 160),
                Center(
                  child: Text(
                    _tasks.isEmpty
                        ? 'Aucune tâche pour le moment'
                        : 'Aucune tâche ne correspond à votre recherche',
                  ),
                ),
              ],
            )
          : ListView.separated(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(14),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final task = tasks[index];
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Material(
                    color: Colors.white,
                    elevation: 1,
                    child: InkWell(
                      onTap: () => _openDetail(task),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          border: Border(
                            left: BorderSide(
                              color: task.priority.color,
                              width: 6,
                            ),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              task.title,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _fmt.format(task.date),
                              style: const TextStyle(color: Colors.black54),
                            ),
                            const SizedBox(height: 6),
                            PriorityBadge(priority: task.priority),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mes tâches'),
        actions: [
          ValueListenableBuilder<UserProfile>(
            valueListenable: currentUser,
            builder: (context, user, _) => GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ProfileScreen()),
              ),
              child: UserAvatar(user: user),
            ),
          ),
          IconButton(
            tooltip: 'Déconnexion',
            icon: const Icon(Icons.logout),
            onPressed: _logout,
          ),
        ],
      ),
      body: Column(
        children: [
          if (_offline) _offlineBanner(),
          if (!_loading && _error == null) _searchAndFilters(),
          Expanded(child: _buildList()),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _openAdd,
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        child: const Icon(Icons.add),
      ),
    );
  }
}