import 'dart:async';
import 'package:flutter/material.dart';
import '../db/database_helper.dart';
import '../services/daily_scheduler.dart';
import '../services/deadline_urgency.dart';
import '../services/drive_backup_service.dart';
import '../services/moodle_import_service.dart';
import '../services/notification_service.dart';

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

class _HomeScreenState extends State<HomeScreen> with SingleTickerProviderStateMixin {
  List<Map<String, dynamic>> _uniTasks = [];
  List<Map<String, dynamic>> _dailyTasks = [];
  bool _isLoading = true;
  bool _isSyncingMoodle = false;
  bool _isBackingUp = false;
  bool _isRestoring = false;
  String? _savedMoodleUrl;
  late final AnimationController _pulseController;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _dailyTasks.isNotEmpty) {
        setState(() {});
      }
    });
    _initAppData();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _initAppData() async {
    await NotificationService.init();
    final url = await MoodleImportService.getSavedUrl();
    if (mounted) {
      setState(() => _savedMoodleUrl = url);
    }

    await _loadTasks();

    if (url != null && url.trim().isNotEmpty) {
      try {
        final added = await MoodleImportService.syncSavedUrlIfExists();
        await _loadTasks();
        if (added > 0 && mounted) {
          _showSnack('Imported $added new Moodle task(s)');
        }
      } catch (_) {}
    }

    try {
      await NotificationService.notifyRemainingDeadlines();
    } catch (_) {}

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
      SnackBar(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        content: Text(message),
      ),
    );
  }

  /// Returns true when a daily custom task is completed AND its due date/time has passed.
  bool _isDailyTaskArchived(Map<String, dynamic> task) {
    final isDone = (task['is_completed'] as int? ?? 0) == 1;
    if (!isDone) return false;
    final dueDate = task['due_date'] as String?;
    if (dueDate == null || dueDate.trim().isEmpty) return false;
    final urgency = DeadlineUrgency.evaluateDailyCountdown(dueDate, isDark: widget.isDark);
    return urgency.isPastOrDue;
  }

  List<Map<String, dynamic>> get _visibleDailyTasks =>
      _dailyTasks.where((t) => !_isDailyTaskArchived(t)).toList();

  List<Map<String, dynamic>> get _archivedDailyTasks =>
      _dailyTasks.where((t) => _isDailyTaskArchived(t)).toList();

  int _calcPct(List<Map<String, dynamic>> tasks) {
    if (tasks.isEmpty) return 0;
    final done = tasks.where((t) => (t['is_completed'] as int? ?? 0) == 1).length;
    return ((done * 100) / tasks.length).round();
  }

  int _doneCount(List<Map<String, dynamic>> tasks) {
    return tasks.where((t) => (t['is_completed'] as int? ?? 0) == 1).length;
  }

  String _formatDateTime(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $hh:$mm';
  }

  Future<void> _openAddDailyTaskDialog() async {
    final titleCtrl = TextEditingController();
    DateTime? selectedDate;
    TimeOfDay? selectedTime;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (innerCtx, setDialogState) {
          final dateLabel = selectedDate == null
              ? 'Pick Date (Calendar)'
              : '${selectedDate!.year.toString().padLeft(4, '0')}-${selectedDate!.month.toString().padLeft(2, '0')}-${selectedDate!.day.toString().padLeft(2, '0')}';
          final timeLabel = selectedTime == null
              ? 'Pick Time (Clock)'
              : selectedTime!.format(innerCtx);

          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            title: const Text('Add Daily Custom Task'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: 'Task title',
                      hintText: 'e.g. Evening revision / Lab report',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final now = DateTime.now();
                      final picked = await showDatePicker(
                        context: innerCtx,
                        initialDate: selectedDate ?? now,
                        firstDate: DateTime(now.year, now.month, now.day),
                        lastDate: DateTime(now.year + 5),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedDate = picked);
                      }
                    },
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(dateLabel),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final now = TimeOfDay.now();
                      final picked = await showTimePicker(
                        context: innerCtx,
                        initialTime: selectedTime ?? now,
                      );
                      if (picked != null) {
                        setDialogState(() => selectedTime = picked);
                      }
                    },
                    icon: const Icon(Icons.access_time_rounded),
                    label: Text(timeLabel),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Add Task'),
              ),
            ],
          );
        },
      ),
    );

    if (ok == true && titleCtrl.text.trim().isNotEmpty) {
      String? scheduledStr;
      if (selectedDate != null || selectedTime != null) {
        final now = DateTime.now();
        final baseDate = selectedDate ?? now;
        final time = selectedTime ?? const TimeOfDay(hour: 23, minute: 59);
        final combined = DateTime(
          baseDate.year,
          baseDate.month,
          baseDate.day,
          time.hour,
          time.minute,
        );
        scheduledStr = _formatDateTime(combined);
      }

      await DatabaseHelper.instance.insertTask(
        title: titleCtrl.text.trim(),
        category: 'daily',
        dueDate: scheduledStr,
      );
      await _loadTasks();
    }
  }

  Future<void> _openTaskHistorySheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (innerCtx, setSheetState) {
            final isDark = widget.isDark;
            final bg = isDark ? const Color(0xFF111827) : Colors.white;
            final cardBg = isDark
                ? const Color(0xFF1E293B).withValues(alpha: 0.9)
                : const Color(0xFFF8FAFC);
            final stroke = isDark
                ? Colors.white.withValues(alpha: 0.10)
                : const Color(0xFFCBD5E1);

            final completedUni = _uniTasks
                .where((t) => (t['is_completed'] as int? ?? 0) == 1)
                .toList();
            final archivedDaily = _archivedDailyTasks;
            final otherCompletedDaily = _dailyTasks
                .where((t) =>
                    (t['is_completed'] as int? ?? 0) == 1 &&
                    !_isDailyTaskArchived(t))
                .toList();

            return DraggableScrollableSheet(
              initialChildSize: 0.72,
              minChildSize: 0.45,
              maxChildSize: 0.92,
              builder: (_, scrollController) {
                return Container(
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  ),
                  child: Column(
                    children: [
                      const SizedBox(height: 10),
                      Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.grey.withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 14, 14, 8),
                        child: Row(
                          children: [
                            const Icon(Icons.history_rounded, color: Color(0xFF06B6D4)),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Text(
                                'Task History',
                                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                              ),
                            ),
                            IconButton(
                              onPressed: () => Navigator.pop(sheetCtx),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 1),
                      Expanded(
                        child: ListView(
                          controller: scrollController,
                          padding: const EdgeInsets.all(16),
                          children: [
                            Text(
                              'Auto-Hidden Expired & Completed Daily Tasks (${archivedDaily.length})',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF06B6D4),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (archivedDaily.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  'No past completed custom tasks in history yet.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark ? Colors.white70 : Colors.black54,
                                  ),
                                ),
                              )
                            else
                              ...archivedDaily.map((task) {
                                final id = task['id'] as int;
                                final title = (task['title'] as String?) ?? '';
                                final due = (task['due_date'] as String?) ?? 'No due date';
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: stroke),
                                  ),
                                  child: ListTile(
                                    dense: true,
                                    leading: const Icon(
                                      Icons.check_circle_rounded,
                                      color: Color(0xFF10B981),
                                    ),
                                    title: Text(
                                      title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                    subtitle: Text('Due: $due • Archived'),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          tooltip: 'Restore (Uncheck)',
                                          icon: const Icon(Icons.undo_rounded, size: 20),
                                          onPressed: () async {
                                            await DatabaseHelper.instance
                                                .toggleTaskCompleted(id, false);
                                            await _loadTasks();
                                            setSheetState(() {});
                                          },
                                        ),
                                        IconButton(
                                          tooltip: 'Delete Forever',
                                          icon: const Icon(
                                            Icons.delete_outline_rounded,
                                            size: 20,
                                          ),
                                          onPressed: () async {
                                            await DatabaseHelper.instance
                                                .deleteDailyTask(id);
                                            await _loadTasks();
                                            setSheetState(() {});
                                          },
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }),
                            if (otherCompletedDaily.isNotEmpty) ...[
                              const SizedBox(height: 16),
                              Text(
                                'Active Completed Daily Tasks (${otherCompletedDaily.length})',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF10B981),
                                ),
                              ),
                              const SizedBox(height: 8),
                              ...otherCompletedDaily.map((task) {
                                final title = (task['title'] as String?) ?? '';
                                final due = (task['due_date'] as String?) ?? 'No due date';
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: stroke),
                                  ),
                                  child: ListTile(
                                    dense: true,
                                    leading: const Icon(
                                      Icons.task_alt_rounded,
                                      color: Color(0xFF10B981),
                                    ),
                                    title: Text(
                                      title,
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text('Due: $due • Hides automatically after due time'),
                                  ),
                                );
                              }),
                            ],
                            const SizedBox(height: 16),
                            Text(
                              'Completed University Tasks (${completedUni.length})',
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF6366F1),
                              ),
                            ),
                            const SizedBox(height: 8),
                            if (completedUni.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                child: Text(
                                  'No completed university tasks yet.',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isDark ? Colors.white70 : Colors.black54,
                                  ),
                                ),
                              )
                            else
                              ...completedUni.map((task) {
                                final title = (task['title'] as String?) ?? '';
                                final due = (task['due_date'] as String?) ?? 'No due date';
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 8),
                                  decoration: BoxDecoration(
                                    color: cardBg,
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: stroke),
                                  ),
                                  child: ListTile(
                                    dense: true,
                                    leading: const Icon(
                                      Icons.school_rounded,
                                      color: Color(0xFF6366F1),
                                    ),
                                    title: Text(
                                      title,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w600,
                                        decoration: TextDecoration.lineThrough,
                                      ),
                                    ),
                                    subtitle: Text('Due: $due'),
                                  ),
                                );
                              }),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _openMoodleDialog() async {
    final urlCtrl = TextEditingController(text: _savedMoodleUrl ?? '');

    final action = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Moodle Auto Import'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste your Moodle Calendar (.ics) feed link. University tasks sync automatically and cannot be manually added or deleted.',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: urlCtrl,
              keyboardType: TextInputType.url,
              decoration: InputDecoration(
                labelText: 'Moodle Calendar / Feed Link',
                hintText: 'https://oulms.ou.ac.lk/calendar/...',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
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
            icon: const Icon(Icons.sync_rounded, size: 18),
            label: const Text('Save & Sync'),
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
        if (mounted) {
          setState(() => _savedMoodleUrl = updatedUrl);
        }
        await _loadTasks();
        await NotificationService.notifyRemainingDeadlines();
        _showSnack('Moodle synced ($added new task(s)).');
      } catch (e) {
        _showSnack('Moodle sync failed: $e');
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
      await NotificationService.notifyRemainingDeadlines();
      _showSnack('Synced Moodle ($added new task(s)).');
    } catch (e) {
      _showSnack('Sync error: $e');
    } finally {
      if (mounted) setState(() => _isSyncingMoodle = false);
    }
  }

  Future<void> _sendDeadlineAlertNow() async {
    try {
      await NotificationService.notifyRemainingDeadlines();
      _showSnack('Sent remaining days notification.');
    } catch (e) {
      _showSnack('Notification error: $e');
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

  Future<void> _restoreFromDriveNow() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text('Import Backup from Drive?'),
        content: const Text(
          'This will replace your current local database with the saved backup file from Google Drive.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.cloud_download_rounded, size: 18),
            label: const Text('Import DB'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isRestoring = true);
    try {
      await DriveBackupService.restoreDatabaseFromDrive(interactive: true);
      final url = await MoodleImportService.getSavedUrl();
      if (mounted) {
        setState(() => _savedMoodleUrl = url);
      }
      await _loadTasks();
      _showSnack('Imported saved SQLite database from Google Drive.');
    } catch (e) {
      _showSnack('Drive import error: $e');
    } finally {
      if (mounted) setState(() => _isRestoring = false);
    }
  }

  Future<void> _clearCompletedDaily() async {
    await DatabaseHelper.instance.clearCompletedDailyTasks();
    await _loadTasks();
    _showSnack('Cleared completed daily custom tasks.');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.isDark;
    final uniPct = _calcPct(_uniTasks);
    final uniDone = _doneCount(_uniTasks);
    final uniTotal = _uniTasks.length;

    final visibleDaily = _visibleDailyTasks;
    final archivedCount = _archivedDailyTasks.length;
    final dailyPct = _calcPct(visibleDaily);
    final dailyDone = _doneCount(visibleDaily);
    final dailyTotal = visibleDaily.length;

    final bgTop = isDark ? const Color(0xFF0B0F1A) : const Color(0xFFF3F6FC);
    final bgBottom = isDark ? const Color(0xFF111827) : const Color(0xFFE9EFFA);
    final glassCard = isDark
        ? const Color(0xFF161E2E).withValues(alpha: 0.88)
        : Colors.white.withValues(alpha: 0.90);
    final strokeColor = isDark
        ? Colors.white.withValues(alpha: 0.09)
        : const Color(0xFFCBD5E1).withValues(alpha: 0.65);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: isDark
            ? const Color(0xFF0B0F1A).withValues(alpha: 0.78)
            : const Color(0xFFF3F6FC).withValues(alpha: 0.82),
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF6366F1), Color(0xFF06B6D4)],
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 18),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Smart Uni Planner',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 18),
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Task History',
            onPressed: _openTaskHistorySheet,
            icon: Badge(
              isLabelVisible: archivedCount > 0,
              label: Text('$archivedCount'),
              child: const Icon(Icons.history_rounded),
            ),
          ),
          IconButton(
            tooltip: 'Sync Moodle',
            onPressed: _isSyncingMoodle ? null : _syncMoodleNow,
            icon: _isSyncingMoodle
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.school_rounded),
          ),
          IconButton(
            tooltip: 'Deadline Alert',
            onPressed: _sendDeadlineAlertNow,
            icon: const Icon(Icons.notifications_active_outlined),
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
                : const Icon(Icons.cloud_upload_rounded),
          ),
          IconButton(
            tooltip: 'Import DB from Drive',
            onPressed: _isRestoring ? null : _restoreFromDriveNow,
            icon: _isRestoring
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.cloud_download_rounded),
          ),
          IconButton(
            tooltip: isDark ? 'Light Theme' : 'Dark Theme',
            onPressed: widget.onToggleTheme,
            icon: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              transitionBuilder: (child, anim) => RotationTransition(
                turns: Tween(begin: 0.75, end: 1.0).animate(anim),
                child: FadeTransition(opacity: anim, child: child),
              ),
              child: Icon(
                isDark ? Icons.wb_sunny_rounded : Icons.nightlight_round,
                key: ValueKey(isDark),
              ),
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Options',
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            onSelected: (value) async {
              if (value == 'task_history') {
                await _openTaskHistorySheet();
              } else if (value == 'moodle_link') {
                await _openMoodleDialog();
              } else if (value == 'moodle_sync') {
                await _syncMoodleNow();
              } else if (value == 'deadline_notify') {
                await _sendDeadlineAlertNow();
              } else if (value == 'drive_backup') {
                await _backupNow();
              } else if (value == 'drive_restore') {
                await _restoreFromDriveNow();
              } else if (value == 'clear_daily_done') {
                await _clearCompletedDaily();
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(
                value: 'task_history',
                child: ListTile(
                  leading: Icon(Icons.history_rounded),
                  title: Text('Task History'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'moodle_link',
                child: ListTile(
                  leading: Icon(Icons.link_rounded),
                  title: Text('Moodle Feed Link'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'moodle_sync',
                child: ListTile(
                  leading: Icon(Icons.sync_rounded),
                  title: Text('Sync Moodle Now'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'deadline_notify',
                child: ListTile(
                  leading: Icon(Icons.notifications_active_outlined),
                  title: Text('Remaining Days Alert'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'drive_backup',
                child: ListTile(
                  leading: Icon(Icons.cloud_done_rounded),
                  title: Text('Backup to Google Drive'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'drive_restore',
                child: ListTile(
                  leading: Icon(Icons.cloud_download_rounded),
                  title: Text('Import DB from Google Drive'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              PopupMenuItem(
                value: 'clear_daily_done',
                child: ListTile(
                  leading: Icon(Icons.cleaning_services_rounded),
                  title: Text('Clear Completed Daily'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [bgTop, bgBottom],
          ),
        ),
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () async {
                  await _syncMoodleNow();
                  await _loadTasks();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 104, 16, 28),
                  children: [
                    _ColorLegendBar(
                      glassCard: glassCard,
                      strokeColor: strokeColor,
                      isDark: isDark,
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: _AnimatedProgressCard(
                            title: 'University',
                            pct: uniPct,
                            done: uniDone,
                            total: uniTotal,
                            accent: const Color(0xFF6366F1),
                            glassCard: glassCard,
                            strokeColor: strokeColor,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _AnimatedProgressCard(
                            title: 'Daily Custom',
                            pct: dailyPct,
                            done: dailyDone,
                            total: dailyTotal,
                            accent: const Color(0xFF06B6D4),
                            glassCard: glassCard,
                            strokeColor: strokeColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    _UniversityReadOnlySection(
                      tasks: _uniTasks,
                      glassCard: glassCard,
                      strokeColor: strokeColor,
                      isDark: isDark,
                      pulseAnimation: _pulseController,
                      onToggle: (id, val) async {
                        await DatabaseHelper.instance.toggleTaskCompleted(id, val);
                        await _loadTasks();
                      },
                      onConfigureMoodle: _openMoodleDialog,
                    ),
                    const SizedBox(height: 18),
                    _DailyEditableSection(
                      tasks: visibleDaily,
                      archivedCount: archivedCount,
                      glassCard: glassCard,
                      strokeColor: strokeColor,
                      isDark: isDark,
                      onAdd: _openAddDailyTaskDialog,
                      onOpenHistory: _openTaskHistorySheet,
                      onToggle: (id, val) async {
                        await DatabaseHelper.instance.toggleTaskCompleted(id, val);
                        await _loadTasks();
                      },
                      onDelete: (id) async {
                        await DatabaseHelper.instance.deleteDailyTask(id);
                        await _loadTasks();
                      },
                    ),
                  
                    const SizedBox(height: 22),
                    Center(
                      child: Text(
                        'Created by KRPVertex',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.4,
                          color: isDark ? Colors.white54 : Colors.black54,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}

class _ColorLegendBar extends StatelessWidget {
  final Color glassCard;
  final Color strokeColor;
  final bool isDark;

  const _ColorLegendBar({
    required this.glassCard,
    required this.strokeColor,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      ('>12h Light Green', isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D)),
      ('12-8h Light Yellow', isDark ? const Color(0xFFFDE047) : const Color(0xFFCA8A04)),
      ('8-4h Dark Yellow', isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706)),
      ('4-2h Orange', const Color(0xFFF97316)),
      ('2-0h Red', const Color(0xFFEF4444)),
      ('Time Up / Due Grey', const Color(0xFF6B7280)),
    ];

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: glassCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: strokeColor),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Text(
            'Urgency:',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700),
          ),
          ...items.map(
            (e) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(color: e.$2, shape: BoxShape.circle),
                ),
                const SizedBox(width: 4),
                Text(e.$1, style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedProgressCard extends StatelessWidget {
  final String title;
  final int pct;
  final int done;
  final int total;
  final Color accent;
  final Color glassCard;
  final Color strokeColor;

  const _AnimatedProgressCard({
    required this.title,
    required this.pct,
    required this.done,
    required this.total,
    required this.accent,
    required this.glassCard,
    required this.strokeColor,
  });

  @override
  Widget build(BuildContext context) {
    final targetProgress = total == 0 ? 0.0 : (done / total).clamp(0.0, 1.0);

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 14),
      decoration: BoxDecoration(
        color: glassCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: strokeColor),
      ),
      child: Column(
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: 114,
            height: 114,
            child: TweenAnimationBuilder<double>(
              tween: Tween<double>(begin: 0, end: targetProgress),
              duration: const Duration(milliseconds: 700),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) {
                return Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: value,
                        strokeWidth: 11,
                        strokeCap: StrokeCap.round,
                        color: accent,
                        backgroundColor: accent.withValues(alpha: 0.14),
                      ),
                    ),
                    Text(
                      '$pct%',
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Text(
            '$done / $total completed',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

class _UniversityReadOnlySection extends StatelessWidget {
  final List<Map<String, dynamic>> tasks;
  final Color glassCard;
  final Color strokeColor;
  final bool isDark;
  final Animation<double> pulseAnimation;
  final Future<void> Function(int id, bool val) onToggle;
  final VoidCallback onConfigureMoodle;

  const _UniversityReadOnlySection({
    required this.tasks,
    required this.glassCard,
    required this.strokeColor,
    required this.isDark,
    required this.pulseAnimation,
    required this.onToggle,
    required this.onConfigureMoodle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glassCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: strokeColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'University Tasks',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                    ),
                    Text(
                      'Auto-synced from Moodle • Locked from add/delete',
                      style: TextStyle(fontSize: 11.5),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFF6366F1).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Text(
                  'MOODLE SYNC',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF6366F1),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (tasks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'No Moodle tasks yet. Connect your feed link.',
                      style: TextStyle(fontSize: 13.5),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: onConfigureMoodle,
                    icon: const Icon(Icons.link_rounded, size: 16),
                    label: const Text('Set Link'),
                  ),
                ],
              ),
            )
          else
            ...tasks.map((task) {
              final id = task['id'] as int;
              final title = (task['title'] as String?) ?? '';
              final dueDate = task['due_date'] as String?;
              final isDone = (task['is_completed'] as int? ?? 0) == 1;
              final urgency = DeadlineUrgency.evaluate(dueDate, isDark: isDark);

              final cardBg = urgency.isPastOrDue
                  ? (isDark
                      ? const Color(0xFF374151).withValues(alpha: 0.72)
                      : const Color(0xFFD1D5DB).withValues(alpha: 0.65))
                  : (isDone
                      ? urgency.badgeBg.withValues(alpha: 0.35)
                      : urgency.badgeBg);
              final cardBorder = urgency.isPastOrDue
                  ? (isDark ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF))
                  : (isDone ? strokeColor : urgency.borderColor);

              return AnimatedBuilder(
                animation: pulseAnimation,
                builder: (context, child) {
                  final glowAlpha = (!isDone && !urgency.isPastOrDue && urgency.isUrgent)
                      ? (0.12 + (pulseAnimation.value * 0.18))
                      : 0.0;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    decoration: BoxDecoration(
                      color: cardBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: cardBorder,
                        width: 1.2,
                      ),
                      boxShadow: glowAlpha > 0
                          ? [
                              BoxShadow(
                                color: urgency.color.withValues(alpha: glowAlpha),
                                blurRadius: 12,
                                spreadRadius: 1,
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      children: [
                        Checkbox(
                          value: isDone,
                          activeColor: urgency.color,
                          onChanged: (v) => onToggle(id, v ?? false),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                title,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: urgency.isPastOrDue
                                      ? (isDark
                                          ? const Color(0xFFD1D5DB)
                                          : const Color(0xFF374151))
                                      : null,
                                  decoration:
                                      isDone ? TextDecoration.lineThrough : null,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: urgency.color.withValues(alpha: 0.18),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      urgency.label,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: urgency.color,
                                      ),
                                    ),
                                  ),
                                  if (dueDate != null && dueDate.isNotEmpty)
                                    Text(
                                      'Due: $dueDate',
                                      style: const TextStyle(fontSize: 11.5),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                },
              );
            }),
        ],
      ),
    );
  }
}

class _DailyEditableSection extends StatelessWidget {
  final List<Map<String, dynamic>> tasks;
  final int archivedCount;
  final Color glassCard;
  final Color strokeColor;
  final bool isDark;
  final VoidCallback onAdd;
  final VoidCallback onOpenHistory;
  final Future<void> Function(int id, bool val) onToggle;
  final Future<void> Function(int id) onDelete;

  const _DailyEditableSection({
    required this.tasks,
    required this.archivedCount,
    required this.glassCard,
    required this.strokeColor,
    required this.isDark,
    required this.onAdd,
    required this.onOpenHistory,
    required this.onToggle,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: glassCard,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: strokeColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Daily Custom Tasks',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ),
              TextButton.icon(
                onPressed: onOpenHistory,
                icon: const Icon(Icons.history_rounded, size: 18),
                label: Text(
                  archivedCount > 0 ? 'History ($archivedCount)' : 'History',
                ),
              ),
              const SizedBox(width: 4),
              FilledButton.tonalIcon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (tasks.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'No active daily custom tasks. Tap Add to create one.',
                style: TextStyle(fontSize: 13.5),
              ),
            )
          else
            ...tasks.map((task) {
              final id = task['id'] as int;
              final title = (task['title'] as String?) ?? '';
              final dueDate = task['due_date'] as String?;
              final isDone = (task['is_completed'] as int? ?? 0) == 1;
              final urgency = DeadlineUrgency.evaluateDailyCountdown(
                dueDate,
                isDark: isDark,
              );

              final tileBg = urgency.isPastOrDue
                  ? (isDark
                      ? const Color(0xFF374151).withValues(alpha: 0.72)
                      : const Color(0xFFD1D5DB).withValues(alpha: 0.65))
                  : urgency.badgeBg;

              final tileBorder = urgency.isPastOrDue
                  ? (isDark ? const Color(0xFF6B7280) : const Color(0xFF9CA3AF))
                  : urgency.borderColor;

              return AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: tileBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: tileBorder, width: 1.2),
                ),
                child: ListTile(
                  dense: true,
                  leading: Checkbox(
                    value: isDone,
                    activeColor: urgency.color,
                    onChanged: (v) => onToggle(id, v ?? false),
                  ),
                  title: Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: urgency.isPastOrDue
                          ? (isDark
                              ? const Color(0xFFD1D5DB)
                              : const Color(0xFF374151))
                          : null,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: urgency.color.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              urgency.label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: urgency.color,
                              ),
                            ),
                          ),
                          if (dueDate != null && dueDate.isNotEmpty)
                            Text(
                              dueDate,
                              style: const TextStyle(fontSize: 11),
                            ),
                        ],
                      ),
                    ],
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline_rounded, size: 20),
                    onPressed: () => onDelete(id),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}