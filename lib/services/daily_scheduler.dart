import 'package:workmanager/workmanager.dart';
import 'drive_backup_service.dart';

const String endOfDayBackupTask = 'endOfDayDriveBackupTask';
const String endOfDayUniqueId = 'uni_todo_end_of_day_backup_v1';

@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    if (task == endOfDayBackupTask || task == Workmanager.iOSBackgroundTask) {
      await DriveBackupService.uploadDatabaseToDrive(interactive: false);
    }
    return Future.value(true);
  });
}

class DailyScheduler {
  static Future<void> initAndScheduleEndOfDay() async {
    await Workmanager().initialize(
      callbackDispatcher,
      isInDebugMode: false,
    );

    final now = DateTime.now();
    var targetTime = DateTime(now.year, now.month, now.day, 23, 55);
    if (!targetTime.isAfter(now)) {
      targetTime = targetTime.add(const Duration(days: 1));
    }
    final initialDelay = targetTime.difference(now);

    await Workmanager().registerPeriodicTask(
      endOfDayUniqueId,
      endOfDayBackupTask,
      frequency: const Duration(hours: 24),
      initialDelay: initialDelay,
      existingWorkPolicy: ExistingPeriodicWorkPolicy.replace,
      constraints: Constraints(
        networkType: NetworkType.connected,
      ),
    );
  }
}