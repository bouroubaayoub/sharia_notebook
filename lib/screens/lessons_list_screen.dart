import 'package:flutter/material.dart';
import '../models/models.dart';

class LessonsListScreen extends StatefulWidget {
  final CategoryItem category;
  final List<LessonItem> allLessons;
  final VoidCallback onUpdate;
  final void Function(LessonItem) onOpenLesson;

  const LessonsListScreen({
    super.key,
    required this.category,
    required this.allLessons,
    required this.onUpdate,
    required this.onOpenLesson,
  });

  @override
  State<LessonsListScreen> createState() => _LessonsListScreenState();
}

class _LessonsListScreenState extends State<LessonsListScreen> {
  Future<void> _addOrEdit({LessonItem? existing}) async {
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final sheikhCtrl = TextEditingController(text: existing?.sheikh ?? '');
    final dateCtrl = TextEditingController(
      text: existing?.date ?? DateTime.now().toIso8601String().split('T').first,
    );

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: Text(existing == null ? 'درس جديد' : 'تعديل الدرس'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: titleCtrl,
                    decoration: const InputDecoration(
                      labelText: 'عنوان الدرس',
                      prefixIcon: Icon(Icons.title),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: sheikhCtrl,
                    decoration: const InputDecoration(
                      labelText: 'اسم الشيخ',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: dateCtrl,
                    decoration: const InputDecoration(
                      labelText: 'تاريخ الدرس',
                      hintText: 'YYYY-MM-DD',
                      prefixIcon: Icon(Icons.calendar_today_outlined),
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
                onPressed: () {
                  final title = titleCtrl.text.trim();
                  if (title.isEmpty) return;
                  if (existing == null) {
                    widget.allLessons.add(
                      LessonItem(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        categoryId: widget.category.id,
                        title: title,
                        sheikh: sheikhCtrl.text.trim(),
                        date: dateCtrl.text.trim(),
                        pages: [LessonPage(id: 'p1')],
                      ),
                    );
                  } else {
                    existing.title = title;
                    existing.sheikh = sheikhCtrl.text.trim();
                    existing.date = dateCtrl.text.trim();
                    existing.updatedAt = DateTime.now().toIso8601String();
                  }
                  widget.onUpdate();
                  if (mounted) setState(() {});
                  Navigator.pop(ctx);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      );
    } finally {
      titleCtrl.dispose();
      sheikhCtrl.dispose();
      dateCtrl.dispose();
    }
  }

  void _confirmDelete(LessonItem lesson) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد الحذف'),
          content: Text('هل تريد نقل "${lesson.title}" إلى سلة المحذوفات؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                foregroundColor: Colors.white,
              ),
              onPressed: () {
                lesson.isDeleted = true;
                lesson.updatedAt = DateTime.now().toIso8601String();
                widget.onUpdate();
                setState(() {});
                Navigator.pop(ctx);
              },
              child: const Text('نقل للمحذوفات'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.allLessons
        .where((l) => l.categoryId == widget.category.id && !l.isDeleted)
        .toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5EFE6),
        appBar: AppBar(
          backgroundColor: const Color(0xFF1B4332),
          foregroundColor: Colors.white,
          title: Text(widget.category.name),
        ),
        floatingActionButton: FloatingActionButton(
          backgroundColor: const Color(0xFFD4AF37),
          onPressed: () => _addOrEdit(),
          tooltip: 'إضافة درس',
          child: const Icon(Icons.add, color: Color(0xFF1B4332)),
        ),
        body: items.isEmpty
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      iconDataForCategory(widget.category.iconKey),
                      size: 56,
                      color: const Color(0xFF1B4332).withOpacity(0.35),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'لا توجد دروس في هذا القسم بعد',
                      style: TextStyle(fontSize: 16, color: Colors.black54),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'اضغط على زر + لإضافة أول درس',
                      style: TextStyle(fontSize: 13, color: Colors.black45),
                    ),
                  ],
                ),
              )
            : ListView.builder(
                padding: const EdgeInsets.only(top: 8, bottom: 88),
                itemCount: items.length,
                itemBuilder: (_, i) {
                  final l = items[i];
                  final audioChunks = l.totalAudioChunks;
                  final strokesCount = l.totalStrokes;
                  return Card(
                    color: Colors.white,
                    elevation: 1.5,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                      title: Text(
                        l.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1B4332),
                        ),
                      ),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'الشيخ: ${l.sheikh.isEmpty ? "—" : l.sheikh}  |  ${l.date}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: [
                                _infoChip(Icons.description_outlined, '${l.pages.length} صفحات'),
                                if (strokesCount > 0)
                                  _infoChip(Icons.draw_outlined, '$strokesCount خطوط'),
                                if (audioChunks > 0)
                                  _infoChip(Icons.mic_none, '$audioChunks مقاطع صوت'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      onTap: () => widget.onOpenLesson(l),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            tooltip: 'تعديل الدرس',
                            onPressed: () => _addOrEdit(existing: l),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
                            tooltip: 'حذف الدرس',
                            onPressed: () => _confirmDelete(l),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  Widget _infoChip(IconData icon, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: const Color(0xFFF5EFE6),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: const Color(0xFF1B4332)),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 11.5, color: Color(0xFF1B4332))),
        ],
      ),
    );
  }
}
