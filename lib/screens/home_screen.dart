import 'package:flutter/material.dart';
import '../db/database_helper.dart';
import '../services/daily_scheduler.dart';
import '../services/drive_backup_service.dart';
import '../services/moodle_import_service.dart';

class HomeScreen extends StatefulWidget {
  final VoidCallback onToggleTheme;
  final bool isDark;

  const HomeScreen({
    super.key,
    required this.onToggleTheme,
    required this.isDark,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Map<String, dynamic>> _uniTasks = [];
  List<Map<String, dynamic>> _dailyTasks = [];
  bool _isLoading = true;
  bool _isSyncingMoodle = false;
  bool _isBackingUp = false;
  String? _savedMoodleUrl;

  @override
  void initState() {
    super.initState();
    _initAppData();
  }

  Future<void> _initAppData() async {
    final url = await MoodleImportService.getSavedUrl();
    setState(() => _savedMoodleUrl = url);

    await _loadTasks();

    if (url != null && url.trim().isNotEmpty) {
      try {
        final added = await MoodleImportService.syncSavedUrlIfExists();
        await _loadTasks();
        if (added > 0 && mounted) {
          _showSnack('Imported $added new task(s) from Moodle');
        }
      } catch (_) {}
    }

    try {
      await DailyScheduler.initAndScheduleEndOfDay();
    } catch (_) {}
  }

  Future<void> _loadTasks() async {
    final uni = await DatabaseHelper.instance.getTasks(category: 'university');
    final daily = await DatabaseHelper.instance.getTasks(category: 'daily');
    if (!mounted) return;
    setState(() {
      _uniTasks = uni;
      _dailyTasks = daily;
      _isLoading = false;
    });
  }

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  int _calcPct(List<Map<String, dynamic>> tasks) {
    if (tasks.isEmpty) return 0;
    final done = tasks.where((t) => (t['is_completed'] as int? ?? 0) == 1).length;
    return ((done * 100) / tasks.length).round();
  }

  int _doneCount(List<Map<String, dynamic>> tasks) {
    return tasks.where((t) => (t['is_completed'] as int? ?? 0) == 1).length;
  }

  Future<void> _openAddTaskDialog(String category) async {
    final titleCtrl = TextEditingController();
    final dueCtrl = TextEditingController();
    final label = category == 'university' ? 'University Task' : 'Daily Custom Task';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add $label'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Task title',
                hintText: 'e.g. EEI5364 Assignment 2',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: dueCtrl,
              decoration: const InputDecoration(
                labelText: 'Due date (optional)',
                hintText: 'e.g. 2026-12-20',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );

    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      await DatabaseHelper.instance.insertTask(
        title: titleCtrl.text.trim(),
        category: category,
        dueDate: dueCtrl.text.trim().isEmpty ? null : dueCtrl.text.trim(),
      );
      await _loadTasks();
    }
  }

  Future<void> _openMoodleDialog() async {
    final urlCtrl = TextEditingController(text: _savedMoodleUrl ?? '');

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Moodle Auto Import'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste your Moodle Calendar (.ics) link or course page URL. Tasks will auto-import into University Tasks.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Moodle Link',
                hintText: 'https://.../calendar/export_execute.php?...',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, 'cancel'),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, 'import'),
            icon: const Icon(Icons.sync, size: 18),
            label: const Text('Save & Import'),
          ),
        ],
      ),
    );

    if (action == 'import') {
      final link = urlCtrl.text.trim();
      setState(() => _isSyncingMoodle = true);
      try {
        final added = await MoodleImportService.importFromUrl(link);
        final updatedUrl = await MoodleImportService.getSavedUrl();
        setState(() => _savedMoodleUrl = updatedUrl);
        await _loadTasks();
        _showSnack('Moodle synced! Added $added new task(s).');
      } catch (e) {
        _showSnack('Moodle import failed: $e');
      } finally {
        if (mounted) setState(() => _isSyncingMoodle = false);
      }
    }
  }

  Future<void> _syncMoodleNow() async {
    if (_savedMoodleUrl == null || _savedMoodleUrl!.trim().isEmpty) {
      await _openMoodleDialog();
      return;
    }
    setState(() => _isSyncingMoodle = true);
    try {
      final added = await MoodleImportService.syncSavedUrlIfExists();
      await _loadTasks();
      _showSnack('Synced Moodle: $added new task(s) added.');
    } catch (e) {
      _showSnack('Sync error: $e');
    } finally {
      if (mounted) setState(() => _isSyncingMoodle = false);
    }
  }

  Future<void> _backupNow() async {
    setState(() => _isBackingUp = true);
    try {
      await DriveBackupService.uploadDatabaseToDrive(interactive: true);
      _showSnack('Backed up SQLite database to Google Drive.');
    } catch (e) {
      _showSnack('Drive backup error: $e');
    } finally {
      if (mounted) setState(() => _isBackingUp = false);
    }
  }

  Future<void> _clearCompleted() async {
    await DatabaseHelper.instance.clearCompletedTasks();
    await _loadTasks();
    _showSnack('Cleared completed tasks.');
  }

  @override
  Widget build(BuildContext context) {
    final uniPct = _calcPct(_uniTasks);
    final uniDone = _doneCount(_uniTasks);
    final uniTotal = _uniTasks.length;

    final dailyPct = _calcPct(_dailyTasks);
    final dailyDone = _doneCount(_dailyTasks);
    final dailyTotal = _dailyTasks.length;

    final surfaceCard = widget.isDark
        ? const Color(0xFF1E1C26)
        : const Color(0xFFF3EFFA);

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Uni & Daily Smart TO-DO',
          style: TextStyle(fontWeight: FontWeight.w500),
        ),
        actions: [
          IconButton(
            tooltip: 'Sync Moodle',
            onPressed: _isSyncingMoodle ? null : _syncMoodleNow,
            icon: _isSyncingMoodle
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.school_outlined),
          ),
          IconButton(
            tooltip: 'Backup to Drive',
            onPressed: _isBackingUp ? null : _backupNow,
            icon: _isBackingUp
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload_outlined),
          ),
          IconButton(
            tooltip: 'Toggle Theme',
            onPressed: widget.onToggleTheme,
            icon: Icon(widget.isDark ? Icons.wb_sunny_outlined : Icons.nightlight_round),
          ),
          PopupMenuButton<String>(
            tooltip: 'Options',
            onSelected: (value) async {
              if (value == 'moodle_link') {
                await _openMoodleDialog();
              } else if (value == 'moodle_sync') {
                await _syncMoodleNow();
              } else if (value == 'drive_backup') {
                await _backupNow();
              } else if (value == 'clear_done') {
                await _clearCompleted();
              }
            },
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'moodle_link',
                child: ListTile(
                  leading: Icon(Icons.link),
                  title: Text('Moodle Link & Auto Import'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'moodle_sync',
                child: ListTile(
                  leading: Icon(Icons.sync),
                  title: Text('Sync Moodle Now'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'drive_backup',
                child: ListTile(
                  leading: Icon(Icons.cloud_done_outlined),
                  title: Text('Backup to Google Drive'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'clear_done',
                child: ListTile(
                  leading: Icon(Icons.cleaning_services_outlined),
                  title: Text('Clear Completed'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: () async {
                await _syncMoodleNow();
                await _loadTasks();
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      color: surfaceCard,
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Auto Drive Backup scheduled daily at 23:55 • Local SQLite active',
                          style: TextStyle(fontSize: 13.5),
                        ),
                        if (_savedMoodleUrl != null && _savedMoodleUrl!.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Moodle auto-sync active: $_savedMoodleUrl',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Colors.deepPurple),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: _ProgressSummaryCard(
                          title: 'University',
                          pct: uniPct,
                          done: uniDone,
                          total: uniTotal,
                          cardColor: surfaceCard,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: _ProgressSummaryCard(
                          title: 'Daily Custom',
                          pct: dailyPct,
                          done: dailyDone,
                          total: dailyTotal,
                          cardColor: surfaceCard,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _TaskSectionCard(
                    title: 'University Tasks',
                    tasks: _uniTasks,
                    cardColor: surfaceCard,
                    onAdd: () => _openAddTaskDialog('university'),
                    onToggle: (id, val) async {
                      await DatabaseHelper.instance.toggleTaskCompleted(id, val);
                      await _loadTasks();
                    },
                    onDelete: (id) async {
                      await DatabaseHelper.instance.deleteTask(id);
                      await _loadTasks();
                    },
                  ),
                  const SizedBox(height: 16),
                  _TaskSectionCard(
                    title: 'Daily Custom Tasks',
                    tasks: _dailyTasks,
                    cardColor: surfaceCard,
                    onAdd: () => _openAddTaskDialog('daily'),
                    onToggle: (id, val) async {
                      await DatabaseHelper.instance.toggleTaskCompleted(id, val);
                      await _loadTasks();
                    },
                    onDelete: (id) async {
                      await DatabaseHelper.instance.deleteTask(id);
                      await _loadTasks();
                    },
                  ),
                ],
              ),
            ),
    );
  }
}

class _ProgressSummaryCard extends StatelessWidget {
  final String title;
  final int pct;
  final int done;
  final int total;
  final Color cardColor;

  const _ProgressSummaryCard({
    required this.title,
    required this.pct,
    required this.done,
    required this.total,
    required this.cardColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 112,
            height: 112,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: total == 0 ? 0 : (done / total).clamp(0.0, 1.0),
                    strokeWidth: 12,
                    backgroundColor: Colors.black12,
                  ),
                ),
                Text(
                  '$pct%',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '$done / $total\ncompleted',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13.5),
          ),
        ],
      ),
    );
  }
}

class _TaskSectionCard extends StatelessWidget {
  final String title;
  final List<Map<String, dynamic>> tasks;
  final Color cardColor;
  final VoidCallback onAdd;
  final Future<void> Function(int id, bool val) onToggle;
  final Future<void> Function(int id) onDelete;

  const _TaskSectionCard({
    required this.title,
    required this.tasks,
    required this.cardColor,
    required this.onAdd,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                title,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
              ),
              FilledButton.tonalIcon(
                onPressed: onAdd,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'No tasks yet. Tap Add to create one.',
                style: TextStyle(fontSize: 14),
              ),
            )
          else
            ...tasks.map((task) {
              final id = task['id'] as int;
              final taskTitle = (task['title'] as String?) ?? '';
              final dueDate = task['due_date'] as String?;
              final isDone = (task['is_completed'] as int? ?? 0) == 1;

              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(
                  value: isDone,
                  onChanged: (v) => onToggle(id, v ?? false),
                ),
                title: Text(
                  taskTitle,
                  style: TextStyle(
                    decoration: isDone ? TextDecoration.lineThrough : null,
                  ),
                ),
                subtitle: dueDate != null && dueDate.isNotEmpty
                    ? Text('Due: $dueDate', style: const TextStyle(fontSize: 12))
                    : null,
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline, size: 20),
                  onPressed: () => onDelete(id),
                ),
              );
            }),
        ],
      ),
    );
  }
}
