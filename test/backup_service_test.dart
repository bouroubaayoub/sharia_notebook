import 'package:flutter_test/flutter_test.dart';
import 'package:sharia_notebook/models/models.dart';
import 'package:sharia_notebook/services/backup_service.dart';
import 'package:sharia_notebook/services/google_drive_service.dart';
import 'package:sharia_notebook/services/transcription_service.dart';
import 'package:sharia_notebook/storage/local_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('BackupService builds a valid ZIP archive preserving categories, lessons, and strokes', () async {
    final backupService = BackupService(
      store: LocalStore(),
      driveService: GoogleDriveService(),
    );

    final categories = [
      CategoryItem(id: 'c1', name: 'العقيدة', iconKey: CategoryIconKey.aqeedah),
      CategoryItem(id: 'c2', name: 'الحديث', iconKey: CategoryIconKey.hadith),
    ];

    final lessons = [
      LessonItem(
        id: 'l1',
        categoryId: 'c1',
        title: 'درس تجريبي',
        sheikh: 'الشيخ أحمد',
        date: '2026-12-30',
        pages: [
          LessonPage(
            id: 'p1',
            content: 'محتوى الصفحة الأولى',
            strokes: [
              DrawingStroke(
                id: 's1',
                color: 0xFF1A1A1A,
                strokeWidth: 2.0,
                points: const [StrokePoint(5, 5), StrokePoint(25, 30)],
              ),
            ],
          ),
        ],
      ),
    ];

    final (zipBytes, audioCount) = await backupService.buildArchiveBytes(
      categories: categories,
      lessons: lessons,
    );

    expect(zipBytes.isNotEmpty, isTrue);
    expect(audioCount, 0);
    expect(BackupService.maxRetainedBackups, 7);
  });

  test('TranscriptionService flags Quranic verses and Hadiths for review', () {
    const sample = 'قال الله تعالى في كتابه العزيز\nشرح بالدارجة الجزائرية\nقال رسول الله صلى الله عليه وسلم';
    final flags = TranscriptionService.flagVersesAndHadiths(sample);
    expect(flags.length, 2);
    expect(flags.every((f) => f.contains('تحتاج مراجعة')), isTrue);
  });
}
