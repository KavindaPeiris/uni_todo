import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../db/database_helper.dart';
import 'deadline_urgency.dart';

class NotificationService {
  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  static bool _initialized = false;

  static Future<void> init() async {
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);

    await _plugin.initialize(initSettings);

    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();

    _initialized = true;
  }

  static Future<void> notifyRemainingDeadlines() async {
    await init();

    final uniTasks = await DatabaseHelper.instance.getTasks(category: 'university');
    final pending = uniTasks.where((t) {
      final done = (t['is_completed'] as int? ?? 0) == 1;
      final due = t['due_date'] as String?;
      return !done && due != null && due.trim().isNotEmpty;
    }).toList();

    if (pending.isEmpty) return;

    pending.sort((a, b) {
      final da = DeadlineUrgency.parseDaysRemaining(a['due_date'] as String?) ?? 9999;
      final db = DeadlineUrgency.parseDaysRemaining(b['due_date'] as String?) ?? 9999;
      return da.compareTo(db);
    });

    final topTasks = pending.take(4).toList();
    final summaryLines = topTasks.map((t) {
      final title = (t['title'] as String?) ?? 'Task';
      final days = DeadlineUrgency.parseDaysRemaining(t['due_date'] as String?) ?? 0;
      final dayText = days <= 1 ? '1 day left' : '$days days left';
      return '• $title — $dayText';
    }).join('\n');

    final bigText = BigTextStyleInformation(
      summaryLines,
      contentTitle: 'University Deadlines (${pending.length} pending)',
      summaryText: 'Remaining days alert',
    );

    final androidDetails = AndroidNotificationDetails(
      'uni_deadline_alerts_v1',
      'University Deadline Alerts',
      channelDescription: 'Notifications showing remaining days for university deadlines',
      importance: Importance.high,
      priority: Priority.high,
      styleInformation: bigText,
    );

    await _plugin.show(
      1001,
      '${pending.length} Uni Task(s) — Remaining Days',
      topTasks.map((t) {
        final title = (t['title'] as String?) ?? 'Task';
        final days = DeadlineUrgency.parseDaysRemaining(t['due_date'] as String?) ?? 0;
        return '$title (${days <= 1 ? '1d' : '${days}d'} left)';
      }).join(' | '),
      NotificationDetails(android: androidDetails),
    );
  }
}