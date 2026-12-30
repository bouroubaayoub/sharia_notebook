import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class LocalStore {
  static const _catKey = 'categories_v2';
  static const _lesKey = 'lessons_v2';
  static const _lastLessonKey = 'last_lesson_id';
  static const _lastPageKey = 'last_page_index';
  static const _lastBackupTimeKey = 'last_successful_backup_at';
  static const _lastBackupErrorKey = 'last_backup_error';
  static const _backupHistoryKey = 'backup_history_v1';
  static const _autoDailyBackupKey = 'auto_daily_backup_enabled';
  static const _preferredProviderKey = 'preferred_transcription_provider';
  static const _transcriptionEndpointKey = 'custom_transcription_endpoint';

  Future<List<CategoryItem>> loadCategories(List<CategoryItem> defaults) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_catKey);
    if (raw == null) return defaults;
    return (jsonDecode(raw) as List)
        .map((e) => CategoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<List<LessonItem>> loadLessons() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_lesKey);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => LessonItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveAll(List<CategoryItem> categories, List<LessonItem> lessons) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_catKey, jsonEncode(categories.map((c) => c.toJson()).toList()));
    await prefs.setString(_lesKey, jsonEncode(lessons.map((l) => l.toJson()).toList()));
  }

  Future<void> saveLastPosition(String lessonId, int pageIndex) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastLessonKey, lessonId);
    await prefs.setInt(_lastPageKey, pageIndex);
  }

  Future<void> clearLastPosition() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastLessonKey);
    await prefs.remove(_lastPageKey);
  }

  Future<(String?, int)> loadLastPosition() async {
    final prefs = await SharedPreferences.getInstance();
    return (prefs.getString(_lastLessonKey), prefs.getInt(_lastPageKey) ?? 0);
  }

  Future<String?> loadLastBackupTime() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastBackupTimeKey);
  }

  Future<void> saveLastBackupTime(String isoTimestamp) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastBackupTimeKey, isoTimestamp);
    await prefs.remove(_lastBackupErrorKey);
  }

  Future<String?> loadLastBackupError() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastBackupErrorKey);
  }

  Future<void> saveLastBackupError(String message) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastBackupErrorKey, message);
  }

  Future<List<BackupRecord>> loadBackupHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_backupHistoryKey);
    if (raw == null) return [];
    return (jsonDecode(raw) as List)
        .map((e) => BackupRecord.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> saveBackupHistory(List<BackupRecord> records) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_backupHistoryKey, jsonEncode(records.map((r) => r.toJson()).toList()));
  }

  Future<bool> loadAutoDailyBackupEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoDailyBackupKey) ?? true;
  }

  Future<void> saveAutoDailyBackupEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoDailyBackupKey, enabled);
  }

  Future<TranscriptionProvider> loadPreferredProvider() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_preferredProviderKey);
    for (final p in TranscriptionProvider.values) {
      if (p.name == raw) return p;
    }
    return TranscriptionProvider.whisperLargeV3;
  }

  Future<void> savePreferredProvider(TranscriptionProvider provider) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_preferredProviderKey, provider.name);
  }

  Future<String> loadTranscriptionEndpoint() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_transcriptionEndpointKey) ?? '';
  }

  Future<void> saveTranscriptionEndpoint(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_transcriptionEndpointKey, url.trim());
  }
}
