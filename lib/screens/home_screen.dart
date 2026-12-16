import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../db/todo_db.dart';
import '../services/drive_backup_service.dart';

class HomeScreen extends StatefulWidget {
  final bool isDark;
  final VoidCallback onToggleTheme;

  const HomeScreen({
    super.key,
    required this.isDark,
    required this.onToggleTheme,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Map<String, dynamic>> _uniTasks = [];
  List<Map<String, dynamic>> _customTasks = [];
  bool _isLoading = true;
  bool _isUploading = false;
  String? _lastBackup;

  @override
  void initState() {
    super.initState();
    _refreshAll();
  }

  String _todayISO() {
    final now = DateTime.now();
    final y = now.year.toString().padLeft(4, '0');
    final m = now.month.toString().padLeft(2, '0');
    final d = now.day.toString().padLeft(2, '0');
    return '\$y-\$m-\$d';
  }

  Future<void> _refreshAll() async {
    final uni = await TodoDatabase.instance.getTasksByCategory('uni');
    final custom = await TodoDatabase.instance.getTasksByCategory('custom');
    final lastBackup = await DriveBackupService.getLastBackupTimestamp();

    if (!mounted) return;
    setState(() {
      _uniTasks = uni;
      _customTasks = custom;
      _lastBackup = lastBackup;
      _isLoading = false;
    });
  }

  Future<void> _showAddTaskDialog(String category) async {
    final titleCtrl = TextEditingController();
    final courseCtrl = TextEditingController();
    final dueCtrl = TextEditingController(text: _todayISO());

    final isUni = category == 'uni';

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(isUni ? 'Add University Task' : 'Add Daily Custom Task'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: titleCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Task Title',
                  border: OutlineInputBorder(),
                ),
              ),
              if (isUni) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: courseCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Course Code (e.g., EEI5364)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              TextField(
                controller: dueCtrl,
                decoration: const InputDecoration(
                  labelText: 'Target / Due Date (YYYY-MM-DD)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final title = titleCtrl.text.trim();
              if (title.isEmpty) return;
              await TodoDatabase.instance.insertTask(
                title: title,
                category: category,
                courseCode: courseCtrl.text,
                dueDate: dueCtrl.text,
              );
              if (ctx.mounted) Navigator.pop(ctx);
              await _refreshAll();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleTask(Map<String, dynamic> task) async {
    final id = task['id'] as int;
    final currentlyDone = (task['is_completed'] as int) == 1;
    await TodoDatabase.instance.toggleTaskCompletion(
      id,
      !currentlyDone,
      _todayISO(),
    );
    await _refreshAll();
  }

  Future<void> _deleteTask(int id) async {
    await TodoDatabase.instance.deleteTask(id);
    await _refreshAll();
  }

  Future<void> _manualDriveUpload() async {
    setState(() => _isUploading = true);
    final ok = await DriveBackupService.uploadDatabaseToDrive(interactive: true);
    await _refreshAll();
    if (!mounted) return;
    setState(() => _isUploading = false);

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Database uploaded to Google Drive (uni_todo.db)'
              : 'Drive upload skipped/failed. Check Google sign-in & internet.',
        ),
      ),
    );
  }

  Widget _buildDoughnutCard({
    required String label,
    required int done,
    required int total,
    required Color activeColor,
  }) {
    final pending = (total - done).clamp(0, 999999);
    final pct = total > 0 ? ((done / total) * 100).round() : 0;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 120,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 38,
                      sections: total > 0
                          ? [
                              PieChartSectionData(
                                value: done.toDouble(),
                                color: activeColor,
                                radius: 14,
                                showTitle: false,
                              ),
                              PieChartSectionData(
                                value: pending.toDouble(),
                                color: Colors.grey.withOpacity(0.25),
                                radius: 14,
                                showTitle: false,
                              ),
                            ]
                          : [
                              PieChartSectionData(
                                value: 1,
                                color: Colors.grey.withOpacity(0.2),
                                radius: 14,
                                showTitle: false,
                              ),
                            ],
                    ),
                  ),
                  Text(
                    '\$pct%',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '\$done / \$total completed',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTaskSection({
    required String title,
    required String category,
    required List<Map<String, dynamic>> tasks,
    required Color accentColor,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                ),
                FilledButton.tonalIcon(
                  onPressed: () => _showAddTaskDialog(category),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (tasks.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Text('No tasks yet. Tap Add to create one.'),
              )
            else
              ...tasks.map((task) {
                final id = task['id'] as int;
                final isDone = (task['is_completed'] as int) == 1;
                final course = (task['course_code'] ?? '').toString();
                final due = (task['due_date'] ?? '').toString();

                final subtitleParts = <String>[];
                if (course.isNotEmpty) subtitleParts.add(course);
                if (due.isNotEmpty) subtitleParts.add('Due: \$due');

                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Checkbox(
                    value: isDone,
                    activeColor: accentColor,
                    onChanged: (_) => _toggleTask(task),
                  ),
                  title: Text(
                    task['title'].toString(),
                    style: TextStyle(
                      decoration: isDone ? TextDecoration.lineThrough : null,
                      color: isDone ? Colors.grey : null,
                    ),
                  ),
                  subtitle: subtitleParts.isNotEmpty
                      ? Text(subtitleParts.join(' • '))
                      : null,
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                    onPressed: () => _deleteTask(id),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final uniDone =
        _uniTasks.where((t) => (t['is_completed'] as int) == 1).length;
    final customDone =
        _customTasks.where((t) => (t['is_completed'] as int) == 1).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Uni & Daily Smart TO-DO'),
        actions: [
          IconButton(
            tooltip: _isUploading ? 'Uploading...' : 'Backup DB to Drive now',
            onPressed: _isUploading ? null : _manualDriveUpload,
            icon: _isUploading
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_upload_outlined),
          ),
          IconButton(
            tooltip: 'Toggle Theme',
            onPressed: widget.onToggleTheme,
            icon: Icon(widget.isDark ? Icons.light_mode : Icons.dark_mode),
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _refreshAll,
              child: ListView(
                padding: const EdgeInsets.all(14),
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      color: Theme.of(context).colorScheme.primaryContainer.withOpacity(0.45),
                    ),
                    child: Text(
                      _lastBackup != null
                          ? 'Auto Drive Backup scheduled daily at 23:55 • Last upload: \$_lastBackup'
                          : 'Auto Drive Backup scheduled daily at 23:55 • Local SQLite active',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ),
                  Row(
                    children: [
                      Expanded(
                        child: _buildDoughnutCard(
                          label: 'University',
                          done: uniDone,
                          total: _uniTasks.length,
                          activeColor: Colors.indigo,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _buildDoughnutCard(
                          label: 'Daily Custom',
                          done: customDone,
                          total: _customTasks.length,
                          activeColor: Colors.teal,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildTaskSection(
                    title: 'University Tasks',
                    category: 'uni',
                    tasks: _uniTasks,
                    accentColor: Colors.indigo,
                  ),
                  _buildTaskSection(
                    title: 'Daily Custom Tasks',
                    category: 'custom',
                    tasks: _customTasks,
                    accentColor: Colors.teal,
                  ),
                ],
              ),
            ),
    );
  }
}
