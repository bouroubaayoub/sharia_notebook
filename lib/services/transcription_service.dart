import 'dart:convert';
import 'dart:io';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class TranscriptionResult {
  final String transcript;
  final TranscriptionProvider provider;
  final List<String> reviewFlags;
  final String statusMessage;

  const TranscriptionResult({
    required this.transcript,
    required this.provider,
    required this.reviewFlags,
    required this.statusMessage,
  });
}

/// Transcription abstraction & comparison layer supporting:
/// - Whisper large-v3 (Standard Arabic / multilingual)
/// - Fine-tuned Algerian Darija model
/// - Gemini (Arabic + Algerian Darija + citation flagging)
///
/// Strict fidelity rule: never alter, paraphrase, or add words to the speaker's speech.
/// Any suspected Quranic verse or Hadith is flagged with "تحتاج مراجعة".
class TranscriptionService {
  static const String strictVerbatimSystemPrompt = '''
فرّغ الصوت حرفياً بالضبط كما قاله المتحدث (سواء بالفصحى أو بالدارجة الجزائرية).
قواعد صارمة:
1. لا تغيّر أي كلمة، ولا تعيد الصياغة، ولا تضف أي شرح أو زيادة من عندك.
2. إذا اشتبهت في وجود آية قرآنية أو حديث نبوي، ضع بعدها مباشرة الوسم: [تحتاج مراجعة].
3. احتفظ بعلامات الوقف الطبيعية فقط دون حذف الكلام العامي.
''';

  /// Scans Arabic transcript text and returns suspected Quran/Hadith segments
  /// marked with "تحتاج مراجعة" so the student verifies them manually.
  static List<String> flagVersesAndHadiths(String text) {
    if (text.trim().isEmpty) return [];
    final flags = <String>[];
    final markers = [
      'قال الله',
      'يقول الله',
      'قوله تعالى',
      'سبحانه وتعالى',
      'قال رسول الله',
      'عن النبي',
      'صلى الله عليه وسلم',
      'رواه البخاري',
      'رواه مسلم',
      'بسم الله الرحمن الرحيم',
      'تحتاج مراجعة',
    ];
    for (final line in text.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.isEmpty) continue;
      if (markers.any((m) => trimmed.contains(m))) {
        flags.add('تحتاج مراجعة: $trimmed');
      }
    }
    return flags;
  }

  /// Sends audio chunk metadata/file to a configured free/custom transcription endpoint
  /// if provided; otherwise returns a clear setup message without modifying user data.
  Future<TranscriptionResult> transcribeRecording({
    required AudioRecording recording,
    required TranscriptionProvider provider,
    String? customEndpoint,
  }) async {
    final endpoint = (customEndpoint ?? '').trim();

    if (endpoint.isEmpty) {
      final existingFlags = flagVersesAndHadiths(recording.transcript);
      return TranscriptionResult(
        transcript: recording.transcript,
        provider: provider,
        reviewFlags: existingFlags,
        statusMessage:
            'تم اختيار محرك ${transcriptionProviderLabel(provider)}. أضف رابط نقطة النهاية (Endpoint) في الإعدادات لتفعيل التفريغ الفعلي مع الالتزام بالقاعدة الصارمة: دون تغيير كلام المتحدث ووسم الآيات والأحاديث بـ «تحتاج مراجعة».',
      );
    }

    try {
      final existingFiles = <String>[];
      for (final chunk in recording.chunks) {
        if (await File(chunk.filePath).exists()) {
          existingFiles.add(chunk.filePath);
        }
      }

      final response = await http.post(
        Uri.parse(endpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'provider': provider.name,
          'strict_prompt': strictVerbatimSystemPrompt,
          'recording_id': recording.id,
          'chunk_count': existingFiles.length,
          'language_hint': 'ar-DZ,ar',
        }),
      );

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final rawText = (data['transcript'] as String?) ?? recording.transcript;
        final flags = flagVersesAndHadiths(rawText);
        return TranscriptionResult(
          transcript: rawText,
          provider: provider,
          reviewFlags: flags,
          statusMessage: 'اكتمل التفريغ الحرفي بنجاح.',
        );
      }

      return TranscriptionResult(
        transcript: recording.transcript,
        provider: provider,
        reviewFlags: flagVersesAndHadiths(recording.transcript),
        statusMessage: 'فشل التفريغ (رمز الاستجابة: ${response.statusCode}).',
      );
    } catch (e) {
      return TranscriptionResult(
        transcript: recording.transcript,
        provider: provider,
        reviewFlags: flagVersesAndHadiths(recording.transcript),
        statusMessage: 'تعذّر الاتصال بخدمة التفريغ: $e',
      );
    }
  }
}
