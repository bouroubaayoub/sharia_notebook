import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import '../models/models.dart';
import '../storage/local_store.dart';
import 'google_drive_service.dart';

class RestoredBackupBundle {
  final List<CategoryItem> categories;
  final List<LessonItem> lessons;
  final String createdAt;
  final int restoredAudioFiles;

  const RestoredBackupBundle({
    required this.categories,
    required this.lessons,
    required this.createdAt,
    required this.restoredAudioFiles,
  });
}

class BackupService {
  static const int maxRetainedBackups = 7;

  final LocalStore store;
  final GoogleDriveService driveService;

  BackupService({
    required this.store,
    required this.driveService,
  });

  Future<Directory> _getBackupsDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/sharia_backups');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> _getAudioDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/sharia_audio_chunks');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  String _makeFileName(String prefix) {
    final now = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${prefix}_${now.year}-${two(now.month)}-${two(now.day)}_${two(now.hour)}${two(now.minute)}${two(now.second)}.zip';
  }

  /// Packs categories, lessons, pages, pen strokes, and audio chunk files into a single ZIP.
  Future<(Uint8List bytes, int audioChunksCount)> buildArchiveBytes({
    required List<CategoryItem> categories,
    required List<LessonItem> lessons,
  }) async {
    final archive = Archive();
    int audioCount = 0;
    final addedAudioNames = <String>{};

    // Deep-clone lessons data with portable archive filenames for audio chunks.
    final exportedLessons = <Map<String, dynamic>>[];
    for (final lesson in lessons) {
      final lessonJson = lesson.toJson();
      final pagesJson = (lessonJson['pages'] as List).cast<Map<String, dynamic>>();
      for (final page in pagesJson) {
        final recs = (page['audioRecordings'] as List? ?? []).cast<Map<String, dynamic>>();
        for (final rec in recs) {
          final chunks = (rec['chunks'] as List? ?? []).cast<Map<String, dynamic>>();
          for (final chunk in chunks) {
            final originalPath = (chunk['filePath'] as String?) ?? '';
            if (originalPath.isEmpty) continue;
            final file = File(originalPath);
            final fileName = originalPath.split(Platform.pathSeparator).last;
            chunk['archiveFileName'] = fileName;
            if (await file.exists() && addedAudioNames.add(fileName)) {
              final bytes = await file.readAsBytes();
              archive.addFile(ArchiveFile('audio/$fileName', bytes.length, bytes));
              audioCount++;
            }
          }
        }
      }
      exportedLessons.add(lessonJson);
    }

    final payload = {
      'schemaVersion': 2,
      'createdAt': DateTime.now().toIso8601String(),
      'categories': categories.map((c) => c.toJson()).toList(),
      'lessons': exportedLessons,
    };
    final dataBytes = utf8.encode(jsonEncode(payload));
    archive.addFile(ArchiveFile('data.json', dataBytes.length, dataBytes));

    final manifest = {
      'app': 'sharia_notebook',
      'schemaVersion': 2,
      'createdAt': payload['createdAt'],
      'categoriesCount': categories.length,
      'lessonsCount': lessons.length,
      'audioChunksCount': audioCount,
    };
    final manifestBytes = utf8.encode(jsonEncode(manifest));
    archive.addFile(ArchiveFile('manifest.json', manifestBytes.length, manifestBytes));

    final encoded = ZipEncoder().encode(archive);
    if (encoded == null) {
      throw StateError('تعذّر ضغط ملف النسخة الاحتياطية.');
    }
    return (Uint8List.fromList(encoded), audioCount);
  }

  /// Creates a local safety snapshot before any restore operation.
  Future<BackupRecord> createSafetySnapshot({
    required List<CategoryItem> categories,
    required List<LessonItem> lessons,
  }) async {
    return await exportLocalBackup(
      categories: categories,
      lessons: lessons,
      prefix: 'safety_before_restore',
      source: 'safety_snapshot',
      updateLastSuccessfulTime: false,
    );
  }

  Future<BackupRecord> exportLocalBackup({
    required List<CategoryItem> categories,
    required List<LessonItem> lessons,
    String prefix = 'sharia_backup',
    String source = 'local',
    bool updateLastSuccessfulTime = true,
  }) async {
    final (zipBytes, audioCount) = await buildArchiveBytes(
      categories: categories,
      lessons: lessons,
    );
    final dir = await _getBackupsDir();
    final fileName = _makeFileName(prefix);
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(zipBytes, flush: true);

    final nowIso = DateTime.now().toIso8601String();
    final record = BackupRecord(
      id: 'bk_${DateTime.now().millisecondsSinceEpoch}',
      timestamp: nowIso,
      source: source,
      fileName: fileName,
      sizeBytes: zipBytes.length,
      categoriesCount: categories.length,
      lessonsCount: lessons.length,
      audioChunksCount: audioCount,
    );

    await _appendAndPruneHistory(record);
    await _pruneLocalFiles(prefix: prefix, keepLast: maxRetainedBackups);
    if (updateLastSuccessfulTime) {
      await store.saveLastBackupTime(nowIso);
    }
    return record;
  }

  Future<BackupRecord> uploadBackupToGoogleDrive({
    required List<CategoryItem> categories,
    required List<LessonItem> lessons,
  }) async {
    final (zipBytes, audioCount) = await buildArchiveBytes(
      categories: categories,
      lessons: lessons,
    );
    final fileName = _makeFileName('sharia_drive_backup');
    final uploaded = await driveService.uploadBackup(
      fileName: fileName,
      zipBytes: zipBytes,
    );
    await driveService.pruneOldBackups(keepLast: maxRetainedBackups);

    final nowIso = DateTime.now().toIso8601String();
    final record = BackupRecord(
      id: 'drv_${DateTime.now().millisecondsSinceEpoch}',
      timestamp: nowIso,
      source: 'google_drive',
      fileName: uploaded.name,
      remoteFileId: uploaded.id,
      sizeBytes: uploaded.sizeBytes,
      categoriesCount: categories.length,
      lessonsCount: lessons.length,
      audioChunksCount: audioCount,
    );

    await _appendAndPruneHistory(record);
    await store.saveLastBackupTime(nowIso);
    return record;
  }

  /// Checks if 24h have elapsed since the last backup and runs an automatic
  /// backup (Google Drive if signed in, otherwise local snapshot).
  Future<void> runDailyBackupIfDue({
    required List<CategoryItem> categories,
    required List<LessonItem> lessons,
  }) async {
    final enabled = await store.loadAutoDailyBackupEnabled();
    if (!enabled) return;

    final lastIso = await store.loadLastBackupTime();
    if (lastIso != null) {
      final last = DateTime.tryParse(lastIso);
      if (last != null && DateTime.now().difference(last).inHours < 24) {
        return;
      }
    }

    try {
      final silentUser = await driveService.signInSilently();
      if (silentUser != null) {
        await uploadBackupToGoogleDrive(categories: categories, lessons: lessons);
      } else {
        await exportLocalBackup(categories: categories, lessons: lessons);
      }
    } catch (e) {
      await store.saveLastBackupError('فشل النسخ الاحتياطي التلقائي اليومي: $e');
    }
  }

  Future<RestoredBackupBundle?> pickAndDecodeLocalBackup() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;

    final file = result.files.first;
    Uint8List? bytes = file.bytes;
    if (bytes == null && file.path != null) {
      bytes = await File(file.path!).readAsBytes();
    }
    if (bytes == null) {
      throw StateError('تعذّر قراءة ملف النسخة الاحتياطية المختار.');
    }
    return await decodeArchiveBytes(bytes);
  }

  Future<RestoredBackupBundle> restoreLocalRecord(BackupRecord record) async {
    final dir = await _getBackupsDir();
    final file = File('${dir.path}/${record.fileName}');
    if (!await file.exists()) {
      throw StateError('ملف النسخة غير موجود على الجهاز: ${record.fileName}');
    }
    return await decodeArchiveBytes(await file.readAsBytes());
  }

  Future<RestoredBackupBundle> restoreGoogleDriveFile(String fileId) async {
    final bytes = await driveService.downloadBackup(fileId);
    return await decodeArchiveBytes(bytes);
  }

  Future<RestoredBackupBundle> decodeArchiveBytes(Uint8List zipBytes) async {
    final archive = ZipDecoder().decodeBytes(zipBytes);
    final dataFile = archive.findFile('data.json');
    if (dataFile == null) {
      throw StateError('ملف النسخة غير صالح (لا يحتوي على data.json).');
    }

    final audioDir = await _getAudioDir();
    int restoredAudioCount = 0;
    final audioPathMap = <String, String>{};

    for (final entry in archive.files) {
      if (!entry.isFile || !entry.name.startsWith('audio/')) continue;
      final fileName = entry.name.substring('audio/'.length);
      if (fileName.isEmpty) continue;
      final outPath = '${audioDir.path}/$fileName';
      final outFile = File(outPath);
      await outFile.writeAsBytes(entry.content as List<int>, flush: true);
      audioPathMap[fileName] = outPath;
      restoredAudioCount++;
    }

    final dataMap = jsonDecode(utf8.decode(dataFile.content as List<int>)) as Map<String, dynamic>;
    final categories = (dataMap['categories'] as List? ?? [])
        .map((e) => CategoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();

    final lessonsRaw = (dataMap['lessons'] as List? ?? []).cast<Map<String, dynamic>>();
    for (final lesson in lessonsRaw) {
      final pages = (lesson['pages'] as List? ?? []).cast<Map<String, dynamic>>();
      for (final page in pages) {
        final recs = (page['audioRecordings'] as List? ?? []).cast<Map<String, dynamic>>();
        for (final rec in recs) {
          final chunks = (rec['chunks'] as List? ?? []).cast<Map<String, dynamic>>();
          for (final chunk in chunks) {
            final archiveName = chunk['archiveFileName'] as String?;
            if (archiveName != null && audioPathMap.containsKey(archiveName)) {
              chunk['filePath'] = audioPathMap[archiveName];
            }
          }
        }
      }
    }

    final lessons = lessonsRaw.map((e) => LessonItem.fromJson(e)).toList();
    return RestoredBackupBundle(
      categories: categories,
      lessons: lessons,
      createdAt: (dataMap['createdAt'] as String?) ?? '',
      restoredAudioFiles: restoredAudioCount,
    );
  }

  Future<void> _appendAndPruneHistory(BackupRecord record) async {
    final history = await store.loadBackupHistory();
    history.insert(0, record);
    final trimmed = history.take(maxRetainedBackups * 2).toList();
    await store.saveBackupHistory(trimmed);
  }

  Future<void> _pruneLocalFiles({
    required String prefix,
    required int keepLast,
  }) async {
    final dir = await _getBackupsDir();
    final files = dir
        .listSync()
        .whereType<File>()
        .where((f) => f.path.split(Platform.pathSeparator).last.startsWith(prefix))
        .toList()
      ..sort((a, b) => b.lastModifiedSync().compareTo(a.lastModifiedSync()));

    for (int i = keepLast; i < files.length; i++) {
      try {
        await files[i].delete();
      } catch (_) {}
    }
  }
}
