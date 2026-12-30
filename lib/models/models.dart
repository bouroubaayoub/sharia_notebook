import 'package:flutter/material.dart';

enum CategoryIconKey {
  aqeedah,
  hadith,
  fiqh,
  tafsir,
  seerah,
  arabic,
  notes,
  book,
}

const Map<CategoryIconKey, IconData> kCategoryIcons = {
  CategoryIconKey.aqeedah: Icons.auto_awesome,
  CategoryIconKey.hadith: Icons.menu_book,
  CategoryIconKey.fiqh: Icons.balance,
  CategoryIconKey.tafsir: Icons.library_books,
  CategoryIconKey.seerah: Icons.history_edu,
  CategoryIconKey.arabic: Icons.translate,
  CategoryIconKey.notes: Icons.edit_note,
  CategoryIconKey.book: Icons.book,
};

const Map<CategoryIconKey, String> kCategoryIconLabels = {
  CategoryIconKey.aqeedah: 'العقيدة',
  CategoryIconKey.hadith: 'الحديث',
  CategoryIconKey.fiqh: 'الفقه',
  CategoryIconKey.tafsir: 'التفسير',
  CategoryIconKey.seerah: 'السيرة',
  CategoryIconKey.arabic: 'اللغة',
  CategoryIconKey.notes: 'فوائد',
  CategoryIconKey.book: 'كتاب',
};

CategoryIconKey categoryIconKeyFromString(String? raw) {
  for (final key in CategoryIconKey.values) {
    if (key.name == raw) return key;
  }
  return CategoryIconKey.book;
}

IconData iconDataForCategory(CategoryIconKey key) {
  return kCategoryIcons[key] ?? Icons.book;
}

String labelForCategoryIcon(CategoryIconKey key) {
  return kCategoryIconLabels[key] ?? 'كتاب';
}

class CategoryItem {
  final String id;
  String name;
  CategoryIconKey iconKey;

  CategoryItem({
    required this.id,
    required this.name,
    this.iconKey = CategoryIconKey.book,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'iconKey': iconKey.name,
      };

  factory CategoryItem.fromJson(Map<String, dynamic> j) => CategoryItem(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? '',
        iconKey: categoryIconKeyFromString(j['iconKey'] as String?),
      );
}

class StrokePoint {
  final double x;
  final double y;

  const StrokePoint(this.x, this.y);

  Map<String, dynamic> toJson() => {'x': x, 'y': y};

  factory StrokePoint.fromJson(Map<String, dynamic> j) => StrokePoint(
        ((j['x'] as num?) ?? 0).toDouble(),
        ((j['y'] as num?) ?? 0).toDouble(),
      );
}

class DrawingStroke {
  final String id;
  final int color;
  final double strokeWidth;
  final bool isEraser;
  final List<StrokePoint> points;

  DrawingStroke({
    required this.id,
    required this.color,
    required this.strokeWidth,
    this.isEraser = false,
    required this.points,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'color': color,
        'strokeWidth': strokeWidth,
        'isEraser': isEraser,
        'points': points.map((p) => p.toJson()).toList(),
      };

  factory DrawingStroke.fromJson(Map<String, dynamic> j) => DrawingStroke(
        id: (j['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
        color: (j['color'] as num?)?.toInt() ?? 0xFF1A1A1A,
        strokeWidth: ((j['strokeWidth'] as num?) ?? 2.5).toDouble(),
        isEraser: (j['isEraser'] as bool?) ?? false,
        points: (j['points'] as List? ?? [])
            .map((e) => StrokePoint.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

enum TranscriptionProvider {
  whisperLargeV3,
  algerianDarija,
  gemini,
}

String transcriptionProviderLabel(TranscriptionProvider provider) {
  switch (provider) {
    case TranscriptionProvider.whisperLargeV3:
      return 'Whisper large-v3 (فصحى / عام)';
    case TranscriptionProvider.algerianDarija:
      return 'نموذج الدارجة الجزائرية (مخصص)';
    case TranscriptionProvider.gemini:
      return 'Gemini (فصحى + دارجة + سياق)';
  }
}

String transcriptionProviderNote(TranscriptionProvider provider) {
  switch (provider) {
    case TranscriptionProvider.whisperLargeV3:
      return 'دقة عالية جداً للفصحى ويعمل مجاناً محلياً/سحابياً عبر خوادم مفتوحة.';
    case TranscriptionProvider.algerianDarija:
      return 'أفضل للتعابير اليومية والمصطلحات بالدارجة الجزائرية عند ضبط نقطة النهاية.';
    case TranscriptionProvider.gemini:
      return 'قوي في الدمج بين الفصحى والدارجة مع وسم الآيات والأحاديث بـ «تحتاج مراجعة».';
  }
}

class AudioChunk {
  final String id;
  final String filePath;
  final int durationMs;
  final int sizeBytes;
  final String createdAt;

  AudioChunk({
    required this.id,
    required this.filePath,
    this.durationMs = 0,
    this.sizeBytes = 0,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'filePath': filePath,
        'durationMs': durationMs,
        'sizeBytes': sizeBytes,
        'createdAt': createdAt,
      };

  factory AudioChunk.fromJson(Map<String, dynamic> j) => AudioChunk(
        id: (j['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
        filePath: (j['filePath'] as String?) ?? '',
        durationMs: (j['durationMs'] as num?)?.toInt() ?? 0,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        createdAt: (j['createdAt'] as String?) ?? DateTime.now().toIso8601String(),
      );
}

class AudioRecording {
  final String id;
  String title;
  final String createdAt;
  final List<AudioChunk> chunks;
  bool isInterrupted;
  String transcript;
  TranscriptionProvider? transcriptProvider;
  List<String> reviewFlags;

  AudioRecording({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.chunks,
    this.isInterrupted = false,
    this.transcript = '',
    this.transcriptProvider,
    List<String>? reviewFlags,
  }) : reviewFlags = reviewFlags ?? [];

  int get totalDurationMs => chunks.fold(0, (sum, c) => sum + c.durationMs);

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'createdAt': createdAt,
        'chunks': chunks.map((c) => c.toJson()).toList(),
        'isInterrupted': isInterrupted,
        'transcript': transcript,
        'transcriptProvider': transcriptProvider?.name,
        'reviewFlags': reviewFlags,
      };

  factory AudioRecording.fromJson(Map<String, dynamic> j) {
    final providerRaw = j['transcriptProvider'] as String?;
    TranscriptionProvider? provider;
    if (providerRaw != null) {
      for (final p in TranscriptionProvider.values) {
        if (p.name == providerRaw) provider = p;
      }
    }
    return AudioRecording(
      id: (j['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: (j['title'] as String?) ?? 'تسجيل صوتي',
      createdAt: (j['createdAt'] as String?) ?? DateTime.now().toIso8601String(),
      chunks: (j['chunks'] as List? ?? [])
          .map((e) => AudioChunk.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList(),
      isInterrupted: (j['isInterrupted'] as bool?) ?? false,
      transcript: (j['transcript'] as String?) ?? '',
      transcriptProvider: provider,
      reviewFlags: (j['reviewFlags'] as List? ?? []).map((e) => e.toString()).toList(),
    );
  }
}

class LessonPage {
  final String id;
  String content;
  bool isHeading;
  int textColor;
  int highlightColor;
  List<DrawingStroke> strokes;
  List<AudioRecording> audioRecordings;

  LessonPage({
    required this.id,
    this.content = '',
    this.isHeading = false,
    this.textColor = 0xFF1A1A1A,
    this.highlightColor = 0x00000000,
    List<DrawingStroke>? strokes,
    List<AudioRecording>? audioRecordings,
  })  : strokes = strokes ?? [],
        audioRecordings = audioRecordings ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'content': content,
        'isHeading': isHeading,
        'textColor': textColor,
        'highlightColor': highlightColor,
        'strokes': strokes.map((s) => s.toJson()).toList(),
        'audioRecordings': audioRecordings.map((r) => r.toJson()).toList(),
      };

  factory LessonPage.fromJson(Map<String, dynamic> j) => LessonPage(
        id: (j['id'] as String?) ?? DateTime.now().microsecondsSinceEpoch.toString(),
        content: (j['content'] as String?) ?? '',
        isHeading: (j['isHeading'] as bool?) ?? false,
        textColor: (j['textColor'] as num?)?.toInt() ?? 0xFF1A1A1A,
        highlightColor: (j['highlightColor'] as num?)?.toInt() ?? 0x00000000,
        strokes: (j['strokes'] as List? ?? [])
            .map((e) => DrawingStroke.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
        audioRecordings: (j['audioRecordings'] as List? ?? [])
            .map((e) => AudioRecording.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList(),
      );
}

class LessonItem {
  final String id;
  String categoryId;
  String title;
  String sheikh;
  String date;
  bool isDeleted;
  String updatedAt;
  List<LessonPage> pages;

  LessonItem({
    required this.id,
    required this.categoryId,
    required this.title,
    required this.sheikh,
    required this.date,
    this.isDeleted = false,
    String? updatedAt,
    required this.pages,
  }) : updatedAt = updatedAt ?? DateTime.now().toIso8601String();

  int get totalAudioChunks => pages.fold(
        0,
        (sum, p) => sum + p.audioRecordings.fold(0, (s, r) => s + r.chunks.length),
      );

  int get totalStrokes => pages.fold(0, (sum, p) => sum + p.strokes.length);

  Map<String, dynamic> toJson() => {
        'id': id,
        'categoryId': categoryId,
        'title': title,
        'sheikh': sheikh,
        'date': date,
        'isDeleted': isDeleted,
        'updatedAt': updatedAt,
        'pages': pages.map((p) => p.toJson()).toList(),
      };

  factory LessonItem.fromJson(Map<String, dynamic> j) => LessonItem(
        id: j['id'] as String,
        categoryId: (j['categoryId'] as String?) ?? 'c1',
        title: (j['title'] as String?) ?? '',
        sheikh: (j['sheikh'] as String?) ?? '',
        date: (j['date'] as String?) ?? '',
        isDeleted: (j['isDeleted'] as bool?) ?? false,
        updatedAt: j['updatedAt'] as String?,
        pages: (j['pages'] as List? ?? [])
            .map((p) => LessonPage.fromJson(Map<String, dynamic>.from(p as Map)))
            .toList(),
      );
}

class BackupRecord {
  final String id;
  final String timestamp;
  final String source; // 'local' | 'google_drive' | 'safety_snapshot'
  final String fileName;
  final String? remoteFileId;
  final int sizeBytes;
  final int categoriesCount;
  final int lessonsCount;
  final int audioChunksCount;

  BackupRecord({
    required this.id,
    required this.timestamp,
    required this.source,
    required this.fileName,
    this.remoteFileId,
    this.sizeBytes = 0,
    this.categoriesCount = 0,
    this.lessonsCount = 0,
    this.audioChunksCount = 0,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'timestamp': timestamp,
        'source': source,
        'fileName': fileName,
        'remoteFileId': remoteFileId,
        'sizeBytes': sizeBytes,
        'categoriesCount': categoriesCount,
        'lessonsCount': lessonsCount,
        'audioChunksCount': audioChunksCount,
      };

  factory BackupRecord.fromJson(Map<String, dynamic> j) => BackupRecord(
        id: (j['id'] as String?) ?? '',
        timestamp: (j['timestamp'] as String?) ?? '',
        source: (j['source'] as String?) ?? 'local',
        fileName: (j['fileName'] as String?) ?? '',
        remoteFileId: j['remoteFileId'] as String?,
        sizeBytes: (j['sizeBytes'] as num?)?.toInt() ?? 0,
        categoriesCount: (j['categoriesCount'] as num?)?.toInt() ?? 0,
        lessonsCount: (j['lessonsCount'] as num?)?.toInt() ?? 0,
        audioChunksCount: (j['audioChunksCount'] as num?)?.toInt() ?? 0,
      );
}
