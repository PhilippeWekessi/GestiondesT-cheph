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
import '../widgets/status_badge.dart';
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

class _TaskListScreenState extends State<TaskListScreen>
    with SingleTickerProviderStateMixin {
  final DateFormat _fmt = DateFormat('d MMM y, HH:mm', 'fr_FR');
  final TaskRepository _repository = TaskRepository();
  final TextEditingController _searchCtrl = TextEditingController();
  late final TabController _tabs = TabController(
    length: 1 + TaskStatus.values.length,
    vsync: this,
  );

  List<Task> _tasks = [];
  bool _loading = true;
  bool _offline = false;
  String? _error;

  String _query = ''; // recherche par titre
  Priority? _filter; // null = toutes les priorités
  TaskStatus? _statusFilter; // null = tous les statuts

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _tabs.dispose();
    super.dispose();
  }

  bool get _hasActiveFilter =>
      _query.isNotEmpty || _filter != null || _statusFilter != null;

  /// Tâches après application de la recherche et des filtres
  List<Task> get _visibleTasks => _tasks.where((t) {
        final matchTitle = _query.isEmpty || t.title.toLowerCase().contains(_query);
        final matchPriority = _filter == null || t.priority == _filter;
        final matchStatus = _statusFilter == null || t.status == _statusFilter;
        return matchTitle && matchPriority && matchStatus;
      }).toList();

  int _count(TaskStatus? status) => status == null
      ? _tasks.length
      : _tasks.where((t) => t.status == status).length;

  void _resetFilters() {
    _searchCtrl.clear();
    _tabs.animateTo(0);
    setState(() {
      _query = '';
      _filter = null;
      _statusFilter = null;
    });
  }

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

  /// Onglet de statut avec son compteur
  Tab _statusTab(String label, int count) {
    return Tab(
      height: 44,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: Colors.white24,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text('$count', style: const TextStyle(fontSize: 11)),
          ),
        ],
      ),
    );
  }

  /// Puce compacte de priorité (pastille de couleur + libellé)
  Widget _priorityChip(String label, Priority? value) {
    final selected = _filter == value;
    final color = value?.color ?? kPrimary;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        avatar: value == null
            ? Icon(
                Icons.flag_outlined,
                size: 16,
                color: selected ? kPrimary : Colors.black54,
              )
            : Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: const StadiumBorder(),
        side: BorderSide(color: selected ? color : const Color(0xFFD0D5E2)),
        backgroundColor: Colors.white,
        selectedColor: color.withValues(alpha: 0.14),
        labelStyle: TextStyle(
          fontSize: 13,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: Colors.black87,
        ),
        onSelected: (_) => setState(() => _filter = value),
      ),
    );
  }

  /// Recherche + priorités, alignées à gauche
  Widget _searchAndPriority() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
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
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _priorityChip('Toutes priorités', null),
                  for (final p in Priority.values) _priorityChip(p.label, p),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Nombre de résultats + réinitialisation
  Widget _resultsBar(int count) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 0),
      child: SizedBox(
        height: 36,
        child: Row(
          children: [
            Text(
              '$count tâche${count > 1 ? 's' : ''}',
              style: const TextStyle(color: Colors.black54, fontSize: 13),
            ),
            const Spacer(),
            if (_hasActiveFilter)
              TextButton.icon(
                onPressed: _resetFilters,
                icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                label: const Text('Réinitialiser'),
              ),
          ],
        ),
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
                const SizedBox(height: 140),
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
              padding: const EdgeInsets.fromLTRB(14, 6, 14, 90),
              itemCount: tasks.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final task = tasks[index];
                final done = task.status == TaskStatus.done;
                return ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Material(
                    color: done ? const Color(0xFFECEFF4) : Colors.white,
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
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                decoration:
                                    done ? TextDecoration.lineThrough : null,
                                color: done ? Colors.black54 : Colors.black87,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Échéance : ${_fmt.format(task.date)}',
                              style: const TextStyle(color: Colors.black54),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              children: [
                                PriorityBadge(priority: task.priority),
                                StatusBadge(status: task.status),
                                if (task.isOverdue) const OverdueBadge(),
                              ],
                            ),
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
    final showFilters = !_loading && _error == null;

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
        bottom: TabBar(
          controller: _tabs,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          dividerColor: Colors.transparent,
          labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          unselectedLabelStyle: const TextStyle(fontSize: 14),
          onTap: (i) => setState(
            () => _statusFilter = i == 0 ? null : TaskStatus.values[i - 1],
          ),
          tabs: [
            _statusTab('Toutes', _count(null)),
            for (final s in TaskStatus.values)
              _statusTab(s.filterLabel, _count(s)),
          ],
        ),
      ),
      body: Column(
        children: [
          if (_offline) _offlineBanner(),
          if (showFilters) _searchAndPriority(),
          if (showFilters) _resultsBar(_visibleTasks.length),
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