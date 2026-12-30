import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/home_shell.dart';
import 'services/backup_scheduler.dart';
import 'storage/local_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await BackupScheduler.initialize();
    final enabled = await LocalStore().loadAutoDailyBackupEnabled();
    await BackupScheduler.syncDailySchedule(enabled: enabled);
  } catch (_) {
    // Non-fatal on non-Android platforms or restricted environments.
  }
  runApp(const ShariaNotebookApp());
}

class ShariaNotebookApp extends StatelessWidget {
  const ShariaNotebookApp({super.key});

  @override
  Widget build(BuildContext context) {
    const primaryGreen = Color(0xFF1B4332);
    const accentGold = Color(0xFFD4AF37);
    const beigeBg = Color(0xFFF5EFE6);

    return MaterialApp(
      title: 'الأقسام العلمية',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: beigeBg,
        colorScheme: ColorScheme.fromSeed(
          seedColor: primaryGreen,
          primary: primaryGreen,
          secondary: accentGold,
          surface: beigeBg,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: beigeBg,
          foregroundColor: primaryGreen,
          elevation: 0,
        ),
      ),
      home: const HomeShell(),
    );
  }
}
