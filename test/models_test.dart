import 'package:flutter_test/flutter_test.dart';
import 'package:sharia_notebook/models/models.dart';

void main() {
  group('CategoryItem & fixed icons', () {
    test('serializes and deserializes round-trip with fixed enum icon', () {
      final cat = CategoryItem(
        id: 'c_aqeedah',
        name: 'العقيدة',
        iconKey: CategoryIconKey.aqeedah,
      );
      final decoded = CategoryItem.fromJson(cat.toJson());
      expect(decoded.id, 'c_aqeedah');
      expect(decoded.name, 'العقيدة');
      expect(decoded.iconKey, CategoryIconKey.aqeedah);
      expect(iconDataForCategory(decoded.iconKey), kCategoryIcons[CategoryIconKey.aqeedah]);
    });

    test('falls back safely to book icon for unknown icon key', () {
      expect(categoryIconKeyFromString('nonexistent'), CategoryIconKey.book);
      expect(categoryIconKeyFromString(null), CategoryIconKey.book);
    });
  });

  group('LessonItem, strokes & audio chunks', () {
    test('round-trips strokes, audio recordings, and review flags', () {
      final lesson = LessonItem(
        id: 'l1',
        categoryId: 'c1',
        title: 'شرح الأصول الثلاثة',
        sheikh: 'الشيخ فلان',
        date: '2026-12-30',
        pages: [
          LessonPage(
            id: 'p1',
            content: 'بسم الله الرحمن الرحيم',
            isHeading: true,
            textColor: 0xFF1B4332,
            highlightColor: 0xFFFFF8E1,
            strokes: [
              DrawingStroke(
                id: 's1',
                color: 0xFF1A1A1A,
                strokeWidth: 2.5,
                points: const [StrokePoint(10, 20), StrokePoint(30, 40)],
              ),
            ],
            audioRecordings: [
              AudioRecording(
                id: 'r1',
                title: 'تسجيل 1',
                createdAt: '2026-12-30T10:00:00',
                chunks: [
                  AudioChunk(
                    id: 'ch1',
                    filePath: '/tmp/ch1.m4a',
                    durationMs: 30000,
                    sizeBytes: 12000,
                    createdAt: '2026-12-30T10:00:30',
                  ),
                ],
                transcript: 'قال الله تعالى...',
                transcriptProvider: TranscriptionProvider.gemini,
                reviewFlags: ['تحتاج مراجعة: قال الله تعالى...'],
              ),
            ],
          ),
        ],
      );

      final decoded = LessonItem.fromJson(lesson.toJson());
      expect(decoded.title, lesson.title);
      expect(decoded.totalStrokes, 1);
      expect(decoded.totalAudioChunks, 1);
      expect(decoded.pages.first.isHeading, isTrue);
      expect(decoded.pages.first.strokes.first.points.length, 2);
      expect(decoded.pages.first.audioRecordings.first.transcriptProvider, TranscriptionProvider.gemini);
      expect(decoded.pages.first.audioRecordings.first.reviewFlags.length, 1);
    });
  });

  group('BackupRecord', () {
    test('round-trips JSON cleanly', () {
      final rec = BackupRecord(
        id: 'bk1',
        timestamp: '2026-12-30T12:00:00',
        source: 'google_drive',
        fileName: 'sharia_drive_backup.zip',
        remoteFileId: 'drive_123',
        sizeBytes: 2048,
        categoriesCount: 4,
        lessonsCount: 2,
        audioChunksCount: 3,
      );
      final decoded = BackupRecord.fromJson(rec.toJson());
      expect(decoded.id, 'bk1');
      expect(decoded.source, 'google_drive');
      expect(decoded.remoteFileId, 'drive_123');
      expect(decoded.audioChunksCount, 3);
    });
  });
}
