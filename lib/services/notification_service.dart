import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import '../db/database_helper.dart';
import 'deadline_urgency.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static const int _uniSummaryId = 101;
  static const int _dailySummaryId = 102;
  static const int _dailySchedulerId = 103;

  static const AndroidNotificationChannel _uniChannel =
      AndroidNotificationChannel(
    'uni_deadlines_channel',
    'University Deadlines',
    description: 'Notifications for Moodle university assignment & exam deadlines',
    importance: Importance.high,
  );

  static const AndroidNotificationChannel _dailyChannel =
      AndroidNotificationChannel(
    'daily_custom_tasks_channel',
    'Daily Custom Tasks',
    description: 'Notifications for your personal daily custom tasks',
    importance: Importance.high,
  );

  static bool _isTaskCompleted(Map<String, dynamic> task) {
    final raw = task['is_completed'] ??
        task['isCompleted'] ??
        task['completed'] ??
        task['is_done'] ??
        task['isDone'] ??
        task['done'] ??
        task['status'];
    if (raw == null) return false;
    if (raw is bool) return raw;
    if (raw is num) return raw != 0;
    final s = raw.toString().trim().toLowerCase();
    return s == '1' || s == 'true' || s == 'completed' || s == 'done';
  }

  static Future<void> init() async {
    if (_initialized) return;

    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Colombo'));
    } catch (_) {}

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(initSettings);

    final androidPlugin =
        _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.requestNotificationsPermission();
    await androidPlugin?.createNotificationChannel(_uniChannel);
    await androidPlugin?.createNotificationChannel(_dailyChannel);

    _initialized = true;
  }

  static Future<void> notifyRemainingDeadlines() async {
    await init();
    await notifyUniversityDeadlines();
    await notifyDailyCustomTasks();
  }

  /// Separate notification specifically for University (Moodle) tasks.
  static Future<void> notifyUniversityDeadlines() async {
    await init();
    final tasks = await DatabaseHelper.instance.getTasks(category: 'university');
    final pending = tasks
        .where((t) => !_isTaskCompleted(Map<String, dynamic>.from(t)))
        .toList();

    if (pending.isEmpty) {
      await _plugin.cancel(_uniSummaryId);
      return;
    }

    final lines = <String>[];
    for (final t in pending.take(5)) {
      final title = (t['title'] as String?) ?? 'University Task';
      final due = t['due_date'] as String?;
      final u = DeadlineUrgency.evaluate(due, isDark: false);
      lines.add('• $title (${u.label})');
    }

    final body = pending.length > 5
        ? '${lines.join('\n')}\n+${pending.length - 5} more university task(s)'
        : lines.join('\n');

    final androidDetails = AndroidNotificationDetails(
      _uniChannel.id,
      _uniChannel.name,
      channelDescription: _uniChannel.description,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: '🎓 University Tasks (${pending.length} pending)',
      ),
    );

    await _plugin.show(
      _uniSummaryId,
      '🎓 University Tasks (${pending.length} pending)',
      body,
      NotificationDetails(android: androidDetails),
    );
  }

  /// Separate notification specifically for Daily Custom tasks so they never get
  /// hidden or overwritten by University notifications.
  static Future<void> notifyDailyCustomTasks() async {
    await init();
    final tasks = await DatabaseHelper.instance.getTasks(category: 'daily');
    final pending = tasks
        .where((t) => !_isTaskCompleted(Map<String, dynamic>.from(t)))
        .toList();

    if (pending.isEmpty) {
      await _plugin.cancel(_dailySummaryId);
      return;
    }

    final lines = <String>[];
    for (final t in pending.take(5)) {
      final title = (t['title'] as String?) ?? 'Daily Task';
      final due = t['due_date'] as String?;
      final u = DeadlineUrgency.evaluateDailyCountdown(due, isDark: false);
      lines.add('• $title (${u.label})');
    }

    final body = pending.length > 5
        ? '${lines.join('\n')}\n+${pending.length - 5} more daily task(s)'
        : lines.join('\n');

    final androidDetails = AndroidNotificationDetails(
      _dailyChannel.id,
      _dailyChannel.name,
      channelDescription: _dailyChannel.description,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
      styleInformation: BigTextStyleInformation(
        body,
        contentTitle: '✅ Daily Custom Tasks (${pending.length} pending)',
      ),
    );

    await _plugin.show(
      _dailySummaryId,
      '✅ Daily Custom Tasks (${pending.length} pending)',
      body,
      NotificationDetails(android: androidDetails),
    );
  }

  static Future<void> showEndOfDayDailyReport({
    required int doneCount,
    required int totalCount,
  }) async {
    await init();
    final pct = totalCount == 0 ? 0 : ((doneCount * 100) / totalCount).round();
    final remaining = (totalCount - doneCount).clamp(0, totalCount);

    final androidDetails = AndroidNotificationDetails(
      _dailyChannel.id,
      _dailyChannel.name,
      channelDescription: _dailyChannel.description,
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    await _plugin.show(
      _dailySchedulerId,
      '🌙 Daily Custom Summary ($pct%)',
      'Completed $doneCount/$totalCount • $remaining remaining today',
      NotificationDetails(android: androidDetails),
    );
  }
}