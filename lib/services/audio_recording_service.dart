import 'dart:async';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:record/record.dart';
import '../models/models.dart';

enum AudioStartStatus {
  started,
  alreadyRecording,
  permissionDenied,
  permissionPermanentlyDenied,
  failed,
}

class AudioStartResult {
  final AudioStartStatus status;
  final AudioRecording? recording;
  final String message;

  const AudioStartResult({
    required this.status,
    this.recording,
    this.message = '',
  });

  bool get isOk => status == AudioStartStatus.started || status == AudioStartStatus.alreadyRecording;
}

/// Manages real microphone audio capture using `record` and `permission_handler`,
/// rotating into 30-second AAC/M4A chunk files on disk so recordings survive
/// interruptions and original audio files remain available for review & backup.
class AudioRecordingService {
  static const int defaultChunkSeconds = 30;

  final AudioRecorder _recorder = AudioRecorder();
  Timer? _chunkTimer;
  AudioRecording? _activeRecording;
  String? _activeLessonId;
  String? _activePageId;
  String? _currentChunkPath;
  DateTime? _chunkStartedAt;
  bool _isRecording = false;
  bool _isRotating = false;
  void Function(AudioRecording)? _onChunkFlushed;

  bool get isRecording => _isRecording;
  AudioRecording? get activeRecording => _activeRecording;

  Future<Directory> getAudioRootDir() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory('${base.path}/sharia_audio_chunks');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<AudioStartResult> ensureMicrophonePermission() async {
    final current = await Permission.microphone.status;
    if (current.isGranted) {
      return const AudioStartResult(status: AudioStartStatus.started);
    }

    final requested = await Permission.microphone.request();
    if (requested.isGranted) {
      return const AudioStartResult(status: AudioStartStatus.started);
    }
    if (requested.isPermanentlyDenied) {
      return const AudioStartResult(
        status: AudioStartStatus.permissionPermanentlyDenied,
        message: 'تم رفض إذن الميكروفون نهائياً. يرجى تفعيله من إعدادات التطبيق.',
      );
    }
    return const AudioStartResult(
      status: AudioStartStatus.permissionDenied,
      message: 'يرجى السماح بإذن الميكروفون لبدء التسجيل الصوتي.',
    );
  }

  Future<bool> openSystemAppSettings() => openAppSettings();

  Future<AudioStartResult> startSession({
    required String lessonId,
    required String pageId,
    String? title,
    int chunkSeconds = defaultChunkSeconds,
    required void Function(AudioRecording recording) onChunkFlushed,
  }) async {
    if (_isRecording && _activeRecording != null) {
      return AudioStartResult(
        status: AudioStartStatus.alreadyRecording,
        recording: _activeRecording,
        message: 'التسجيل جارٍ بالفعل.',
      );
    }

    final perm = await ensureMicrophonePermission();
    if (!perm.isOk) {
      return perm;
    }

    try {
      final hasMic = await _recorder.hasPermission();
      if (!hasMic) {
        return const AudioStartResult(
          status: AudioStartStatus.permissionDenied,
          message: 'لا يمكن الوصول إلى الميكروفون. تحقق من أذونات الجهاز.',
        );
      }

      final now = DateTime.now();
      final rec = AudioRecording(
        id: 'rec_${now.millisecondsSinceEpoch}',
        title: title ??
            'تسجيل ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}',
        createdAt: now.toIso8601String(),
        chunks: [],
        isInterrupted: true, // Cleared to false only on clean stop().
      );

      _activeRecording = rec;
      _activeLessonId = lessonId;
      _activePageId = pageId;
      _onChunkFlushed = onChunkFlushed;
      _isRecording = true;

      await _startNextChunkFile();
      _onChunkFlushed?.call(rec);

      _chunkTimer?.cancel();
      _chunkTimer = Timer.periodic(Duration(seconds: chunkSeconds), (_) async {
        await _rotateChunk();
      });

      return AudioStartResult(
        status: AudioStartStatus.started,
        recording: rec,
        message: 'بدأ التسجيل الصوتي المجزّأ (كل $chunkSeconds ثانية).',
      );
    } catch (e) {
      _isRecording = false;
      _activeRecording = null;
      _chunkTimer?.cancel();
      _chunkTimer = null;
      return AudioStartResult(
        status: AudioStartStatus.failed,
        message: 'تعذّر بدء التسجيل الصوتي: $e',
      );
    }
  }

  Future<void> _startNextChunkFile() async {
    final rec = _activeRecording;
    final lessonId = _activeLessonId;
    final pageId = _activePageId;
    if (rec == null || lessonId == null || pageId == null) return;

    final dir = await getAudioRootDir();
    final now = DateTime.now();
    final index = rec.chunks.length + 1;
    final chunkId = 'chunk_${rec.id}_$index';
    final filePath = '${dir.path}/${lessonId}_${pageId}_$chunkId.m4a';

    _currentChunkPath = filePath;
    _chunkStartedAt = now;

    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 64000,
        sampleRate: 16000,
        numChannels: 1,
      ),
      path: filePath,
    );
  }

  Future<void> _finalizeCurrentChunk() async {
    final rec = _activeRecording;
    final fallbackPath = _currentChunkPath;
    if (rec == null) return;

    final stoppedPath = await _recorder.stop();
    final actualPath = (stoppedPath != null && stoppedPath.isNotEmpty)
        ? stoppedPath
        : fallbackPath;
    if (actualPath == null || actualPath.isEmpty) return;

    final now = DateTime.now();
    final started = _chunkStartedAt ?? now;
    final durationMs = now.difference(started).inMilliseconds.clamp(200, 600000);
    final file = File(actualPath);
    final exists = await file.exists();
    final sizeBytes = exists ? await file.length() : 0;

    if (exists && sizeBytes > 0) {
      final chunkId = 'chunk_${rec.id}_${rec.chunks.length + 1}';
      rec.chunks.add(
        AudioChunk(
          id: chunkId,
          filePath: actualPath,
          durationMs: durationMs,
          sizeBytes: sizeBytes,
          createdAt: now.toIso8601String(),
        ),
      );
      _onChunkFlushed?.call(rec);
    }

    _currentChunkPath = null;
    _chunkStartedAt = null;
  }

  Future<void> _rotateChunk() async {
    if (!_isRecording || _isRotating) return;
    _isRotating = true;
    try {
      await _finalizeCurrentChunk();
      if (_isRecording) {
        await _startNextChunkFile();
      }
    } catch (_) {
      // Keep already-flushed chunks safe even if rotation hits a transient error.
    } finally {
      _isRotating = false;
    }
  }

  Future<AudioRecording?> stopSession({
    required String lessonId,
    required String pageId,
  }) async {
    if (!_isRecording || _activeRecording == null) return null;
    _chunkTimer?.cancel();
    _chunkTimer = null;

    final rec = _activeRecording!;
    try {
      await _finalizeCurrentChunk();
    } catch (_) {
      // Any previously completed chunks remain saved.
    } finally {
      rec.isInterrupted = false;
      _isRecording = false;
      _activeRecording = null;
      _activeLessonId = null;
      _activePageId = null;
      _onChunkFlushed?.call(rec);
    }
    return rec;
  }

  void dispose() {
    _chunkTimer?.cancel();
    _chunkTimer = null;
    _recorder.dispose();
  }
}
