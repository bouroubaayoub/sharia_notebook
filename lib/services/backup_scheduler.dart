import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';
import '../models/models.dart';
import '../storage/local_store.dart';
import 'backup_service.dart';
import 'google_drive_service.dart';

const String kDailyBackupTaskName = 'sharia_notebook_daily_backup';
const String kDailyBackupUniqueName = 'sharia_notebook_daily_backup_periodic';

/// Top-level background entry point executed by Android WorkManager.
@pragma('vm:entry-point')
void backupCallbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    if (task != kDailyBackupTaskName) {
      return Future.value(true);
    }

    final store = LocalStore();
    final driveService = GoogleDriveService();
    final backupService = BackupService(
      store: store,
      driveService: driveService,
    );

    try {
      final enabled = await store.loadAutoDailyBackupEnabled();
      if (!enabled) return true;

      final defaults = [
        CategoryItem(id: 'c1', name: 'العقيدة', iconKey: CategoryIconKey.aqeedah),
        CategoryItem(id: 'c2', name: 'الحديث', iconKey: CategoryIconKey.hadith),
        CategoryItem(id: 'c3', name: 'الفقه', iconKey: CategoryIconKey.fiqh),
        CategoryItem(id: 'c4', name: 'التفسير', iconKey: CategoryIconKey.tafsir),
      ];
      final categories = await store.loadCategories(defaults);
      final lessons = await store.loadLessons();

      await backupService.runDailyBackupIfDue(
        categories: categories,
        lessons: lessons,
      );
      return true;
    } catch (e) {
      await store.saveLastBackupError('فشل مهمة النسخ اليومية في الخلفية: $e');
      return false;
    }
  });
}

/// Manages real Android WorkManager periodic daily backup scheduling.
class BackupScheduler {
  static bool _initialized = false;

  static Future<void> initialize() async {
    if (!Platform.isAndroid || _initialized) return;
    await Workmanager().initialize(
      backupCallbackDispatcher,
      isInDebugMode: false,
    );
    _initialized = true;
  }

  static Future<void> syncDailySchedule({required bool enabled}) async {
    if (!Platform.isAndroid) return;
    await initialize();

    if (!enabled) {
      await Workmanager().cancelByUniqueName(kDailyBackupUniqueName);
      return;
    }

    await Workmanager().registerPeriodicTask(
      kDailyBackupUniqueName,
      kDailyBackupTaskName,
      frequency: const Duration(hours: 24),
      existingWorkPolicy: ExistingWorkPolicy.keep,
      constraints: Constraints(
        networkType: NetworkType.connected,
        requiresBatteryNotLow: true,
      ),
      backoffPolicy: BackoffPolicy.exponential,
      backoffPolicyDelay: const Duration(minutes: 30),
    );
  }
}
