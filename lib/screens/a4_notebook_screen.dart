import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/audio_recording_service.dart';
import '../services/handwriting_ocr_service.dart';
import '../services/pdf_exporter.dart';
import '../services/transcription_service.dart';
import '../storage/local_store.dart';
import '../utils/a4_paginator.dart';
import '../widgets/ruled_lines_painter.dart';

enum _NotebookMode { keyboard, pen, audio }

class A4NotebookScreen extends StatefulWidget {
  final LessonItem lesson;
  final int initialPage;
  final LocalStore store;
  final VoidCallback onChanged;
  final void Function(int) onPageChanged;

  const A4NotebookScreen({
    super.key,
    required this.lesson,
    required this.initialPage,
    required this.store,
    required this.onChanged,
    required this.onPageChanged,
  });

  @override
  State<A4NotebookScreen> createState() => _A4NotebookScreenState();
}

class _A4NotebookScreenState extends State<A4NotebookScreen> {
  static const List<int> _textPalette = [
    0xFF1A1A1A, // أسود حبر
    0xFFB71C1C, // أحمر داكن
    0xFF1B4332, // أخضر داكن
    0xFF0D47A1, // أزرق داكن
  ];

  static const List<int> _highlightPalette = [
    0x00000000, // أبيض بدون تظليل
    0xFFFFF8E1, // أصفر هادئ
    0xFFE8F5E9, // أخضر هادئ
    0xFFE3F2FD, // أزرق هادئ
  ];

  late PageController pageController;
  late List<TextEditingController> controllers;
  final AudioRecordingService _audioService = AudioRecordingService();
  final HandwritingOcrService _ocrService = HandwritingOcrService();
  final TranscriptionService _transcriptionService = TranscriptionService();

  int currentPage = 0;
  String saveStatus = 'تم الحفظ';
  bool isOverflowing = false;
  _NotebookMode mode = _NotebookMode.keyboard;

  // Stylus / Pen state
  int penColor = 0xFF1A1A1A;
  double penWidth = 2.6;
  bool isEraser = false;
  DrawingStroke? activeStroke;
  bool _autoAdvancingByPen = false;

  // Measured writing area updated dynamically by LayoutBuilder (phone vs tablet).
  Size _measuredTextAreaSize = const Size(320, 460);

  @override
  void initState() {
    super.initState();
    if (widget.lesson.pages.isEmpty) {
      widget.lesson.pages.add(LessonPage(id: 'p1'));
    }
    currentPage = widget.initialPage.clamp(0, widget.lesson.pages.length - 1);
    pageController = PageController(initialPage: currentPage);
    controllers = widget.lesson.pages.map((p) => TextEditingController(text: p.content)).toList();
    widget.onPageChanged(currentPage);
  }

  @override
  void dispose() {
    _audioService.dispose();
    pageController.dispose();
    for (final c in controllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _triggerAutoSave() {
    widget.lesson.updatedAt = DateTime.now().toIso8601String();
    widget.onChanged();
    if (mounted) {
      setState(() => saveStatus = 'تم الحفظ');
    }
  }

  TextStyle _styleForPage(LessonPage p) {
    return TextStyle(
      fontSize: p.isHeading ? 21 : 16.5,
      fontWeight: p.isHeading ? FontWeight.bold : FontWeight.normal,
      color: Color(p.textColor),
      height: p.isHeading ? 1.65 : 1.9,
    );
  }

  /// Measures whether [text] exceeds the actual rendered height of the A4 writing area.
  int? _findOverflowSplitIndex({
    required String text,
    required TextStyle style,
    required double maxWidth,
    required double maxHeight,
  }) =>
      A4Paginator.findOverflowSplitIndex(
        text: text,
        style: style,
        maxWidth: maxWidth,
        maxHeight: maxHeight,
      );

  void _onTextChanged(int index, String value) {
    final page = widget.lesson.pages[index];
    page.content = value;
    setState(() => saveStatus = 'جاري الحفظ...');
    widget.onChanged();
    setState(() => saveStatus = 'تم الحفظ');

    if (isOverflowing) return;

    final splitAt = _findOverflowSplitIndex(
      text: value,
      style: _styleForPage(page),
      maxWidth: _measuredTextAreaSize.width,
      maxHeight: _measuredTextAreaSize.height,
    );

    if (splitAt != null) {
      isOverflowing = true;
      final currentPart = value.substring(0, splitAt).trimRight();
      final overflowPart = value.substring(splitAt).trimLeft();

      page.content = currentPart;
      controllers[index].value = TextEditingValue(
        text: currentPart,
        selection: TextSelection.collapsed(offset: currentPart.length),
      );

      if (index + 1 >= widget.lesson.pages.length) {
        final newPage = LessonPage(
          id: 'p_${DateTime.now().millisecondsSinceEpoch}',
          content: overflowPart,
          textColor: page.textColor,
          highlightColor: page.highlightColor,
        );
        widget.lesson.pages.add(newPage);
        controllers.add(TextEditingController(text: overflowPart));
      } else {
        final nextPage = widget.lesson.pages[index + 1];
        nextPage.content = overflowPart.isEmpty
            ? nextPage.content
            : '$overflowPart ${nextPage.content}'.trim();
        controllers[index + 1].value = TextEditingValue(
          text: nextPage.content,
          selection: TextSelection.collapsed(offset: overflowPart.length.clamp(0, nextPage.content.length)),
        );
      }

      _triggerAutoSave();
      pageController
          .nextPage(duration: const Duration(milliseconds: 240), curve: Curves.easeOut)
          .whenComplete(() => isOverflowing = false);
    }
  }

  void _addNewPage({bool jump = true}) {
    widget.lesson.pages.add(
      LessonPage(id: 'p_${DateTime.now().millisecondsSinceEpoch}'),
    );
    controllers.add(TextEditingController());
    _triggerAutoSave();
    setState(() {});
    if (jump) {
      pageController.animateToPage(
        widget.lesson.pages.length - 1,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      );
    }
  }

  void _deleteCurrentPage() {
    if (widget.lesson.pages.length <= 1) return;
    final removedIndex = currentPage;
    widget.lesson.pages.removeAt(removedIndex);
    final removedController = controllers.removeAt(removedIndex);
    removedController.dispose();
    currentPage = (removedIndex - 1).clamp(0, widget.lesson.pages.length - 1);
    _triggerAutoSave();
    pageController.jumpToPage(currentPage);
    setState(() {});
  }

  void _handlePenEnd(int pageIndex, double pageHeight) {
    final stroke = activeStroke;
    if (stroke == null) return;
    final page = widget.lesson.pages[pageIndex];
    page.strokes.add(stroke);
    activeStroke = null;
    _triggerAutoSave();

    // Auto-show next page when stylus reaches near the last line.
    if (!_autoAdvancingByPen &&
        !isEraser &&
        stroke.points.isNotEmpty &&
        stroke.points.last.y >= pageHeight * 0.88) {
      _autoAdvancingByPen = true;
      if (pageIndex + 1 >= widget.lesson.pages.length) {
        _addNewPage(jump: true);
      } else {
        pageController.nextPage(
          duration: const Duration(milliseconds: 260),
          curve: Curves.easeOut,
        );
      }
      Future.delayed(const Duration(milliseconds: 450), () {
        _autoAdvancingByPen = false;
      });
    }
  }

  Future<void> _runHandwritingOcr(LessonPage page) async {
    final result = await _ocrService.recognizeStrokes(page.strokes);
    if (!mounted) return;
    if (result.text.isNotEmpty) {
      page.content = '${page.content}\n${result.text}'.trim();
      controllers[currentPage].text = page.content;
      _triggerAutoSave();
    }
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تحويل خط اليد إلى نص'),
          content: Text(result.note),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('حسناً'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleAudioRecording(LessonPage page) async {
    if (_audioService.isRecording) {
      await _audioService.stopSession(
        lessonId: widget.lesson.id,
        pageId: page.id,
      );
      _triggerAutoSave();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم إيقاف التسجيل وحفظ جميع الأجزاء والملف الأصلي للمراجعة.'),
            backgroundColor: Color(0xFF1B4332),
          ),
        );
      }
    } else {
      final result = await _audioService.startSession(
        lessonId: widget.lesson.id,
        pageId: page.id,
        onChunkFlushed: (recording) {
          final exists = page.audioRecordings.any((r) => r.id == recording.id);
          if (!exists) {
            page.audioRecordings.insert(0, recording);
          }
          _triggerAutoSave();
        },
      );
      if (!mounted) return;
      if (!result.isOk) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.message),
            backgroundColor: Colors.red.shade800,
            action: result.status == AudioStartStatus.permissionPermanentlyDenied
                ? SnackBarAction(
                    label: 'الإعدادات',
                    textColor: const Color(0xFFD4AF37),
                    onPressed: _audioService.openSystemAppSettings,
                  )
                : null,
          ),
        );
      } else {
        setState(() {});
      }
    }
  }

  Future<void> _openTranscriptionDialog(AudioRecording recording) async {
    TranscriptionProvider selected = await widget.store.loadPreferredProvider();
    final endpoint = await widget.store.loadTranscriptionEndpoint();
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تفريغ التسجيل الصوتي'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'القاعدة الصارمة: التفريغ الحرفي دون تغيير كلام المتحدث أو الإضافة إليه، ووسم الآيات والأحاديث بـ «تحتاج مراجعة».',
                    style: TextStyle(fontSize: 12, color: Colors.black87),
                  ),
                  const SizedBox(height: 10),
                  ...TranscriptionProvider.values.map(
                    (p) => RadioListTile<TranscriptionProvider>(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: p,
                      groupValue: selected,
                      activeColor: const Color(0xFF1B4332),
                      title: Text(transcriptionProviderLabel(p)),
                      subtitle: Text(transcriptionProviderNote(p), style: const TextStyle(fontSize: 11)),
                      onChanged: (v) {
                        if (v != null) setDialogState(() => selected = v);
                      },
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF1B4332),
                  foregroundColor: Colors.white,
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  final res = await _transcriptionService.transcribeRecording(
                    recording: recording,
                    provider: selected,
                    customEndpoint: endpoint,
                  );
                  recording.transcript = res.transcript;
                  recording.transcriptProvider = res.provider;
                  recording.reviewFlags = res.reviewFlags;
                  _triggerAutoSave();
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(res.statusMessage),
                        backgroundColor: const Color(0xFF1B4332),
                      ),
                    );
                  }
                },
                child: const Text('تشغيل التفريغ'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.lesson.pages[currentPage];
    final screenWidth = MediaQuery.of(context).size.width;
    final maxPageWidth = screenWidth >= 700 ? 680.0 : screenWidth - 20;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5EFE6),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1B4332),
          foregroundColor: Colors.white,
          title: Text(widget.lesson.title, overflow: TextOverflow.ellipsis),
          actions: [
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  saveStatus,
                  style: const TextStyle(fontSize: 12, color: Color(0xFFD4AF37)),
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.picture_as_pdf),
              tooltip: 'تصدير PDF',
              onPressed: () => PdfExporter.exportLesson(widget.lesson),
            ),
          ],
        ),
        body: Column(
          children: [
            _buildModeAndToolsBar(page),
            Expanded(
              child: PageView.builder(
                controller: pageController,
                physics: mode == _NotebookMode.pen
                    ? const NeverScrollableScrollPhysics()
                    : const PageScrollPhysics(),
                itemCount: widget.lesson.pages.length,
                onPageChanged: (i) {
                  setState(() => currentPage = i);
                  widget.onPageChanged(i);
                },
                itemBuilder: (_, i) => _buildA4Page(i, maxPageWidth),
              ),
            ),
            if (mode == _NotebookMode.audio) _buildAudioTray(page),
          ],
        ),
      ),
    );
  }

  Widget _buildModeAndToolsBar(LessonPage page) {
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('لوحة المفاتيح'),
                  avatar: const Icon(Icons.keyboard_outlined, size: 17),
                  selected: mode == _NotebookMode.keyboard,
                  selectedColor: const Color(0xFF1B4332),
                  labelStyle: TextStyle(
                    color: mode == _NotebookMode.keyboard ? Colors.white : Colors.black87,
                  ),
                  onSelected: (_) => setState(() => mode = _NotebookMode.keyboard),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('القلم'),
                  avatar: const Icon(Icons.draw_outlined, size: 17),
                  selected: mode == _NotebookMode.pen,
                  selectedColor: const Color(0xFF1B4332),
                  labelStyle: TextStyle(
                    color: mode == _NotebookMode.pen ? Colors.white : Colors.black87,
                  ),
                  onSelected: (_) => setState(() => mode = _NotebookMode.pen),
                ),
                const SizedBox(width: 6),
                ChoiceChip(
                  label: const Text('الصوت'),
                  avatar: Icon(
                    _audioService.isRecording ? Icons.mic : Icons.mic_none,
                    size: 17,
                    color: _audioService.isRecording ? Colors.redAccent : null,
                  ),
                  selected: mode == _NotebookMode.audio,
                  selectedColor: const Color(0xFF1B4332),
                  labelStyle: TextStyle(
                    color: mode == _NotebookMode.audio ? Colors.white : Colors.black87,
                  ),
                  onSelected: (_) => setState(() => mode = _NotebookMode.audio),
                ),
                const SizedBox(width: 10),
                IconButton(
                  icon: const Icon(Icons.note_add_outlined, color: Color(0xFF1B4332)),
                  tooltip: 'إضافة صفحة',
                  onPressed: () => _addNewPage(jump: true),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_sweep_outlined, color: Colors.redAccent),
                  tooltip: 'حذف الصفحة الحالية',
                  onPressed: widget.lesson.pages.length <= 1 ? null : _deleteCurrentPage,
                ),
              ],
            ),
          ),
          if (mode == _NotebookMode.keyboard)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: const Text('عنوان'),
                    selected: page.isHeading,
                    onSelected: (v) {
                      setState(() => page.isHeading = v);
                      _triggerAutoSave();
                    },
                  ),
                  const SizedBox(width: 8),
                  ..._textPalette.map(
                    (c) => _colorDot(
                      colorValue: c,
                      selected: page.textColor == c,
                      onTap: () {
                        setState(() => page.textColor = c);
                        _triggerAutoSave();
                      },
                    ),
                  ),
                  const VerticalDivider(width: 18),
                  const Text('تظليل:', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 4),
                  ..._highlightPalette.map(
                    (c) => _colorDot(
                      colorValue: c == 0 ? 0xFFFFFFFF : c,
                      selected: page.highlightColor == c,
                      bordered: true,
                      onTap: () {
                        setState(() => page.highlightColor = c);
                        _triggerAutoSave();
                      },
                    ),
                  ),
                ],
              ),
            ),
          if (mode == _NotebookMode.pen)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  ..._textPalette.map(
                    (c) => _colorDot(
                      colorValue: c,
                      selected: !isEraser && penColor == c,
                      onTap: () => setState(() {
                        isEraser = false;
                        penColor = c;
                      }),
                    ),
                  ),
                  const SizedBox(width: 6),
                  FilterChip(
                    label: const Text('ممحاة'),
                    avatar: const Icon(Icons.auto_fix_normal, size: 16),
                    selected: isEraser,
                    onSelected: (v) => setState(() => isEraser = v),
                  ),
                  const SizedBox(width: 6),
                  SizedBox(
                    width: 100,
                    child: Slider(
                      value: penWidth,
                      min: 1.5,
                      max: 7.0,
                      onChanged: (v) => setState(() => penWidth = v),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.undo),
                    tooltip: 'تراجع',
                    onPressed: page.strokes.isEmpty
                        ? null
                        : () {
                            page.strokes.removeLast();
                            _triggerAutoSave();
                          },
                  ),
                  IconButton(
                    icon: const Icon(Icons.clear_all),
                    tooltip: 'مسح الخطوط',
                    onPressed: page.strokes.isEmpty
                        ? null
                        : () {
                            page.strokes.clear();
                            _triggerAutoSave();
                          },
                  ),
                  TextButton.icon(
                    onPressed: () => _runHandwritingOcr(page),
                    icon: const Icon(Icons.text_fields, size: 18),
                    label: const Text('تحويل لنص'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _colorDot({
    required int colorValue,
    required bool selected,
    bool bordered = false,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        width: 24,
        height: 24,
        decoration: BoxDecoration(
          color: Color(colorValue),
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? const Color(0xFFD4AF37)
                : (bordered ? Colors.black26 : Colors.transparent),
            width: selected ? 2.8 : 1,
          ),
        ),
      ),
    );
  }

  Widget _buildA4Page(int i, double maxPageWidth) {
    final p = widget.lesson.pages[i];
    final bgColor = p.highlightColor == 0 ? Colors.white : Color(p.highlightColor);

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        child: Container(
          width: maxPageWidth,
          constraints: BoxConstraints(
            minHeight: maxPageWidth * (297 / 210),
            maxHeight: maxPageWidth * (297 / 210),
          ),
          padding: const EdgeInsets.fromLTRB(20, 14, 24, 16),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(10),
            boxShadow: const [
              BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3)),
            ],
          ),
          child: CustomPaint(
            painter: const RuledLinesPainter(lineSpacing: 31.5),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      widget.lesson.sheikh.isEmpty ? widget.lesson.date : widget.lesson.sheikh,
                      style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                    ),
                    Text(
                      'صفحة ${i + 1} / ${widget.lesson.pages.length}',
                      style: const TextStyle(fontSize: 11.5, color: Colors.black54),
                    ),
                  ],
                ),
                const Divider(height: 12),
                Expanded(
                  child: LayoutBuilder(
                    builder: (ctx, constraints) {
                      _measuredTextAreaSize = Size(
                        constraints.maxWidth,
                        constraints.maxHeight,
                      );
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: IgnorePointer(
                              ignoring: mode == _NotebookMode.pen,
                              child: TextField(
                                controller: controllers[i],
                                maxLines: null,
                                expands: true,
                                textAlignVertical: TextAlignVertical.top,
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  hintText: 'ابدأ الكتابة هنا... سيتم الانتقال تلقائياً إلى الصفحة التالية عند امتلاء المساحة.',
                                ),
                                style: _styleForPage(p),
                                onChanged: (val) => _onTextChanged(i, val),
                              ),
                            ),
                          ),
                          Positioned.fill(
                            child: IgnorePointer(
                              ignoring: mode != _NotebookMode.pen,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onPanStart: (d) {
                                  setState(() {
                                    activeStroke = DrawingStroke(
                                      id: 'st_${DateTime.now().microsecondsSinceEpoch}',
                                      color: penColor,
                                      strokeWidth: penWidth,
                                      isEraser: isEraser,
                                      points: [StrokePoint(d.localPosition.dx, d.localPosition.dy)],
                                    );
                                  });
                                },
                                onPanUpdate: (d) {
                                  if (activeStroke == null) return;
                                  setState(() {
                                    activeStroke!.points.add(
                                      StrokePoint(d.localPosition.dx, d.localPosition.dy),
                                    );
                                  });
                                },
                                onPanEnd: (_) => _handlePenEnd(i, constraints.maxHeight),
                                child: CustomPaint(
                                  painter: InkStrokesPainter(
                                    strokes: p.strokes,
                                    activeStroke: activeStroke,
                                    pageBackgroundColor: bgColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAudioTray(LessonPage page) {
    final recordings = page.audioRecordings;
    return Container(
      constraints: const BoxConstraints(maxHeight: 210),
      padding: const EdgeInsets.all(10),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Colors.black12)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: _audioService.isRecording ? Colors.red.shade700 : const Color(0xFF1B4332),
                  foregroundColor: Colors.white,
                ),
                onPressed: () => _toggleAudioRecording(page),
                icon: Icon(_audioService.isRecording ? Icons.stop : Icons.mic),
                label: Text(_audioService.isRecording ? 'إيقاف وحفظ الأجزاء' : 'بدء تسجيل مجزّأ (30ث)'),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'تُحفظ التسجيلات على أجزاء مع الاحتفاظ بالملف الأصلي للمراجعة.',
                  style: TextStyle(fontSize: 11, color: Colors.black54),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          if (recordings.isNotEmpty)
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: recordings.length,
                itemBuilder: (_, idx) {
                  final rec = recordings[idx];
                  return ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      rec.isInterrupted ? Icons.warning_amber_rounded : Icons.audiotrack_outlined,
                      color: rec.isInterrupted ? Colors.orange : const Color(0xFF1B4332),
                    ),
                    title: Text(rec.title),
                    subtitle: Text(
                      '${rec.chunks.length} أجزاء'
                      '${rec.isInterrupted ? " • متوقف بانقطاع (محفوظ جزئياً)" : ""}'
                      '${rec.reviewFlags.isNotEmpty ? " • ${rec.reviewFlags.length} تحتاج مراجعة" : ""}',
                      style: const TextStyle(fontSize: 11.5),
                    ),
                    trailing: TextButton.icon(
                      onPressed: () => _openTranscriptionDialog(rec),
                      icon: const Icon(Icons.subtitles_outlined, size: 17),
                      label: const Text('تفريغ'),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
