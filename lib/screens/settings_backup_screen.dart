import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/backup_scheduler.dart';
import '../services/backup_service.dart';
import '../services/google_drive_service.dart';
import '../storage/local_store.dart';

class SettingsBackupView extends StatefulWidget {
  final LocalStore store;
  final BackupService backupService;
  final GoogleDriveService driveService;
  final List<CategoryItem> categories;
  final List<LessonItem> lessons;
  final Future<void> Function(RestoredBackupBundle bundle) onRestored;

  const SettingsBackupView({
    super.key,
    required this.store,
    required this.backupService,
    required this.driveService,
    required this.categories,
    required this.lessons,
    required this.onRestored,
  });

  @override
  State<SettingsBackupView> createState() => _SettingsBackupViewState();
}

class _SettingsBackupViewState extends State<SettingsBackupView> {
  bool busy = false;
  bool autoDailyEnabled = true;
  String? lastBackupIso;
  String? lastBackupError;
  List<BackupRecord> localHistory = [];
  List<DriveBackupFile> driveFiles = [];
  TranscriptionProvider preferredProvider = TranscriptionProvider.whisperLargeV3;
  final TextEditingController _endpointCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _endpointCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    autoDailyEnabled = await widget.store.loadAutoDailyBackupEnabled();
    lastBackupIso = await widget.store.loadLastBackupTime();
    lastBackupError = await widget.store.loadLastBackupError();
    localHistory = await widget.store.loadBackupHistory();
    preferredProvider = await widget.store.loadPreferredProvider();
    _endpointCtrl.text = await widget.store.loadTranscriptionEndpoint();

    if (widget.driveService.isSignedIn) {
      try {
        driveFiles = await widget.driveService.listBackups();
      } catch (_) {}
    }
    if (mounted) setState(() {});
  }

  String _formatDate(String? iso) {
    if (iso == null || iso.isEmpty) return 'لم تُنشأ بعد';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)}  ${two(dt.hour)}:${two(dt.minute)}';
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? Colors.red.shade800 : const Color(0xFF1B4332),
      ),
    );
  }

  Future<void> _backupNowLocal() async {
    setState(() => busy = true);
    try {
      final rec = await widget.backupService.exportLocalBackup(
        categories: widget.categories,
        lessons: widget.lessons,
      );
      lastBackupIso = rec.timestamp;
      lastBackupError = null;
      await _loadState();
      _showSnack('تم حفظ نسخة محلية بنجاح (${rec.fileName})');
    } catch (e) {
      await widget.store.saveLastBackupError('فشل النسخ المحلي: $e');
      lastBackupError = 'فشل النسخ المحلي: $e';
      _showSnack('فشل النسخ المحلي: $e', isError: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _backupNowDrive() async {
    setState(() => busy = true);
    try {
      if (!widget.driveService.isSignedIn) {
        final acc = await widget.driveService.signIn();
        if (acc == null) {
          _showSnack('تم إلغاء تسجيل الدخول إلى Google.', isError: true);
          return;
        }
      }
      final rec = await widget.backupService.uploadBackupToGoogleDrive(
        categories: widget.categories,
        lessons: widget.lessons,
      );
      lastBackupIso = rec.timestamp;
      lastBackupError = null;
      await _loadState();
      _showSnack('تم رفع النسخة إلى Google Drive والاحتفاظ بآخر 7 نسخ.');
    } catch (e) {
      final msg = 'فشل النسخ إلى Google Drive: $e';
      await widget.store.saveLastBackupError(msg);
      lastBackupError = msg;
      _showSnack(msg, isError: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _confirmRestoreWithSafetySnapshot(String sourceLabel) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد الاسترجاع'),
          content: Text(
            'سيتم استرجاع البيانات من ($sourceLabel).\n\n'
            'لأمانك: سيأخذ التطبيق تلقائياً نسخة أمان محلية من بياناتك الحالية قبل الاسترجاع.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B4332),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('استرجاع بأمان'),
            ),
          ],
        ),
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _performRestore(Future<RestoredBackupBundle?> Function() loader, String label) async {
    final ok = await _confirmRestoreWithSafetySnapshot(label);
    if (!ok) return;

    setState(() => busy = true);
    try {
      await widget.backupService.createSafetySnapshot(
        categories: widget.categories,
        lessons: widget.lessons,
      );
      final bundle = await loader();
      if (bundle == null) return;
      await widget.onRestored(bundle);
      await _loadState();
      _showSnack(
        'تم الاسترجاع بنجاح (${bundle.categories.length} أقسام، ${bundle.lessons.length} دروس، ${bundle.restoredAudioFiles} ملفات صوت).',
      );
    } catch (e) {
      _showSnack('فشل الاسترجاع: $e', isError: true);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.driveService.currentAccount;

    return ListView(
      padding: const EdgeInsets.all(14),
      children: [
        if (busy) const LinearProgressIndicator(color: Color(0xFFD4AF37)),
        if (lastBackupError != null && lastBackupError!.isNotEmpty)
          Card(
            color: Colors.red.shade50,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: Colors.red.shade300),
            ),
            child: ListTile(
              leading: Icon(Icons.error_outline, color: Colors.red.shade800),
              title: Text(
                'تنبيه: فشل آخر نسخ احتياطي',
                style: TextStyle(color: Colors.red.shade900, fontWeight: FontWeight.bold),
              ),
              subtitle: Text(lastBackupError!, style: TextStyle(color: Colors.red.shade900)),
            ),
          ),
        Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.offline_pin, color: Color(0xFF1B4332)),
                    SizedBox(width: 8),
                    Text(
                      'الحفظ التلقائي والنسخ الاحتياطي',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1B4332)),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text('آخر نسخة ناجحة: ${_formatDate(lastBackupIso)}'),
                const Text(
                  'يشمل: الأقسام، الدروس، الصفحات، خطوط القلم، والتسجيلات الصوتية (الاحتفاظ بآخر 7 نسخ).',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('نسخ يومي تلقائي'),
                  subtitle: const Text('يعمل تلقائياً عند فتح التطبيق بعد مرور 24 ساعة'),
                  value: autoDailyEnabled,
                  activeColor: const Color(0xFF1B4332),
                  onChanged: (v) async {
                    await widget.store.saveAutoDailyBackupEnabled(v);
                    await BackupScheduler.syncDailySchedule(enabled: v);
                    setState(() => autoDailyEnabled = v);
                  },
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1B4332),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: busy ? null : _backupNowDrive,
                      icon: const Icon(Icons.cloud_upload_outlined),
                      label: const Text('انسخ الآن (Google Drive)'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _backupNowLocal,
                      icon: const Icon(Icons.save_alt),
                      label: const Text('تصدير نسخة محلية ZIP'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => _performRestore(
                                widget.backupService.pickAndDecodeLocalBackup,
                                'ملف محلي على الهاتف',
                              ),
                      icon: const Icon(Icons.restore_page_outlined),
                      label: const Text('استيراد من ملف محلي'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.cloud_done_outlined, color: Color(0xFFD4AF37)),
                        SizedBox(width: 8),
                        Text(
                          'حساب Google Drive',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () async {
                              if (user == null) {
                                try {
                                  await widget.driveService.signIn();
                                  await _loadState();
                                } catch (e) {
                                  _showSnack('تعذّر تسجيل الدخول (تحقق من إعداد OAuth): $e', isError: true);
                                }
                              } else {
                                await widget.driveService.signOut();
                                driveFiles = [];
                                setState(() {});
                              }
                            },
                      child: Text(user == null ? 'ربط الحساب' : 'فصل الحساب'),
                    ),
                  ],
                ),
                Text(
                  user == null ? 'غير مرتبط — يمكنك الربط بعد ضبط OAuth SHA-1.' : 'مرتبط بـ: ${user.email}',
                  style: const TextStyle(fontSize: 12.5, color: Colors.black54),
                ),
                if (driveFiles.isNotEmpty) ...[
                  const Divider(),
                  const Text('النسخ المحفوظة في Google Drive (آخر 7):', style: TextStyle(fontWeight: FontWeight.bold)),
                  ...driveFiles.take(7).map(
                        (f) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: const Icon(Icons.folder_zip_outlined, color: Color(0xFF1B4332)),
                          title: Text(f.name, overflow: TextOverflow.ellipsis),
                          subtitle: Text(_formatDate(f.createdTime)),
                          trailing: TextButton(
                            onPressed: busy
                                ? null
                                : () => _performRestore(
                                      () => widget.backupService.restoreGoogleDriveFile(f.id),
                                      'Google Drive: ${f.name}',
                                    ),
                            child: const Text('استرجاع'),
                          ),
                        ),
                      ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        if (localHistory.isNotEmpty)
          Card(
            color: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'سجل النسخ المحلية ونسخ الأمان',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 6),
                  ...localHistory.take(7).map(
                        (rec) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            rec.source == 'safety_snapshot'
                                ? Icons.shield_outlined
                                : rec.source == 'google_drive'
                                    ? Icons.cloud_outlined
                                    : Icons.inventory_2_outlined,
                            color: const Color(0xFF1B4332),
                          ),
                          title: Text(rec.fileName, overflow: TextOverflow.ellipsis),
                          subtitle: Text(
                            '${_formatDate(rec.timestamp)}  |  ${rec.lessonsCount} دروس  |  ${rec.audioChunksCount} مقاطع صوت',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                          trailing: rec.source == 'google_drive'
                              ? null
                              : TextButton(
                                  onPressed: busy
                                      ? null
                                      : () => _performRestore(
                                            () => widget.backupService.restoreLocalRecord(rec),
                                            rec.fileName,
                                          ),
                                  child: const Text('استرجاع'),
                                ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        const SizedBox(height: 10),
        Card(
          color: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.mic_external_on_outlined, color: Color(0xFF1B4332)),
                    SizedBox(width: 8),
                    Text(
                      'إعدادات تفريغ الصوت (فصحى / دارجة جزائرية)',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'القاعدة الصارمة: عدم تغيير كلام المستخدم أو الإضافة إليه، ووسم الآيات والأحاديث بـ «تحتاج مراجعة».',
                  style: TextStyle(fontSize: 12, color: Colors.black87),
                ),
                const SizedBox(height: 8),
                ...TranscriptionProvider.values.map(
                  (provider) => RadioListTile<TranscriptionProvider>(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    activeColor: const Color(0xFF1B4332),
                    value: provider,
                    groupValue: preferredProvider,
                    title: Text(transcriptionProviderLabel(provider)),
                    subtitle: Text(
                      transcriptionProviderNote(provider),
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    onChanged: (v) async {
                      if (v == null) return;
                      await widget.store.savePreferredProvider(v);
                      setState(() => preferredProvider = v);
                    },
                  ),
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _endpointCtrl,
                  decoration: const InputDecoration(
                    labelText: 'رابط نقطة النهاية (اختياري)',
                    hintText: 'https://...',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  onChanged: (v) => widget.store.saveTranscriptionEndpoint(v),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
      ],
    );
  }
}
