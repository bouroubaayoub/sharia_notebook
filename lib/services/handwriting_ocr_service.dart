import '../models/models.dart';

class HandwritingRecognitionResult {
  final String text;
  final String engine;
  final bool isPlaceholder;
  final String note;

  const HandwritingRecognitionResult({
    required this.text,
    required this.engine,
    this.isPlaceholder = false,
    this.note = '',
  });
}

/// Hook/abstraction layer for converting stylus strokes into Arabic text.
/// Keeps the app 100% free/offline-ready while allowing plug-in of
/// Google ML Kit Digital Ink, MyScript, or Gemini Vision later.
class HandwritingOcrService {
  Future<HandwritingRecognitionResult> recognizeStrokes(
    List<DrawingStroke> strokes, {
    String languageTag = 'ar',
  }) async {
    final inkStrokes = strokes.where((s) => !s.isEraser && s.points.isNotEmpty).toList();
    if (inkStrokes.isEmpty) {
      return const HandwritingRecognitionResult(
        text: '',
        engine: 'none',
        isPlaceholder: true,
        note: 'لا توجد خطوط قلم لتحويلها إلى نص.',
      );
    }

    // Point of integration: plug in ML Kit Digital Ink or an HTTP endpoint here.
    return HandwritingRecognitionResult(
      text: '',
      engine: 'ready-hook($languageTag)',
      isPlaceholder: true,
      note:
          'تم حفظ ${inkStrokes.length} خط قلم بنجاح. لتحويل خط اليد إلى نص عربياً، اربط محرك ML Kit Digital Ink أو خدمة OCR في HandwritingOcrService.',
    );
  }
}
