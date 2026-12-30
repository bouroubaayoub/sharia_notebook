import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/backup_service.dart';
import '../services/google_drive_service.dart';
import '../storage/local_store.dart';
import 'a4_notebook_screen.dart';
import 'lessons_list_screen.dart';
import 'settings_backup_screen.dart';

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  final store = LocalStore();
  late final GoogleDriveService driveService = GoogleDriveService();
  late final BackupService backupService = BackupService(
    store: store,
    driveService: driveService,
  );

  int navIndex = 0;
  String query = '';
  bool loading = true;
  List<CategoryItem> categories = [];
  List<LessonItem> lessons = [];

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final defaults = [
      CategoryItem(id: 'c1', name: 'العقيدة', iconKey: CategoryIconKey.aqeedah),
      CategoryItem(id: 'c2', name: 'الحديث', iconKey: CategoryIconKey.hadith),
      CategoryItem(id: 'c3', name: 'الفقه', iconKey: CategoryIconKey.fiqh),
      CategoryItem(id: 'c4', name: 'التفسير', iconKey: CategoryIconKey.tafsir),
    ];
    categories = await store.loadCategories(defaults);
    lessons = await store.loadLessons();
    final (lastId, lastPage) = await store.loadLastPosition();
    if (!mounted) return;
    setState(() => loading = false);

    // Non-blocking daily automatic backup check.
    Future.microtask(() async {
      await backupService.runDailyBackupIfDue(
        categories: categories,
        lessons: lessons,
      );
    });

    if (lastId != null && mounted) {
      final idx = lessons.indexWhere((l) => l.id == lastId && !l.isDeleted);
      if (idx != -1) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _openLesson(lessons[idx], initialPage: lastPage);
        });
      }
    }
  }

  Future<void> _save() async => store.saveAll(categories, lessons);

  Future<void> _applyRestoredBundle(RestoredBackupBundle bundle) async {
    categories = bundle.categories;
    lessons = bundle.lessons;
    await _save();
    await store.clearLastPosition();
    if (mounted) setState(() {});
  }

  Future<void> _openLesson(LessonItem lesson, {int initialPage = 0}) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => A4NotebookScreen(
          lesson: lesson,
          initialPage: initialPage,
          store: store,
          onChanged: _save,
          onPageChanged: (p) => store.saveLastPosition(lesson.id, p),
        ),
      ),
    );
    if (mounted) setState(() {});
  }

  String _formatLessonCount(int count) {
    if (count == 0) return 'لا دروس بعد';
    if (count == 1) return 'درس واحد';
    if (count == 2) return 'درسان';
    if (count >= 3 && count <= 10) return '$count دروس';
    return '$count درساً';
  }

  Future<void> _addOrEditCategory({CategoryItem? existing}) async {
    final ctrl = TextEditingController(text: existing?.name ?? '');
    CategoryIconKey selectedIcon = existing?.iconKey ?? CategoryIconKey.book;

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: Text(existing == null ? 'إضافة قسم' : 'تعديل قسم'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: ctrl,
                      decoration: const InputDecoration(
                        labelText: 'اسم القسم',
                        prefixIcon: Icon(Icons.folder_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'اختر أيقونة القسم:',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: CategoryIconKey.values.map((key) {
                        final isSelected = selectedIcon == key;
                        return ChoiceChip(
                          label: Text(labelForCategoryIcon(key)),
                          avatar: Icon(
                            iconDataForCategory(key),
                            size: 18,
                            color: isSelected ? Colors.white : const Color(0xFF1B4332),
                          ),
                          selected: isSelected,
                          selectedColor: const Color(0xFF1B4332),
                          labelStyle: TextStyle(
                            color: isSelected ? Colors.white : Colors.black87,
                          ),
                          onSelected: (_) => setDialogState(() => selectedIcon = key),
                        );
                      }).toList(),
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
                    final name = ctrl.text.trim();
                    if (name.isEmpty) return;
                    if (existing == null) {
                      categories.add(
                        CategoryItem(
                          id: DateTime.now().millisecondsSinceEpoch.toString(),
                          name: name,
                          iconKey: selectedIcon,
                        ),
                      );
                    } else {
                      existing.name = name;
                      existing.iconKey = selectedIcon;
                    }
                    await _save();
                    if (ctx.mounted) Navigator.pop(ctx);
                    if (mounted) setState(() {});
                  },
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      ctrl.dispose();
    }
  }

  void _confirmDeleteCategory(CategoryItem cat) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('تأكيد حذف القسم'),
          content: Text(
            'هل تريد حذف قسم "${cat.name}"؟\nستبقى الدروس المرتبطة به محفوظة في البحث ولن تُفقد.',
          ),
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
              onPressed: () async {
                categories.removeWhere((c) => c.id == cat.id);
                await _save();
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
  }

  void _categorySheet(CategoryItem cat) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.edit, color: Color(0xFF1B4332)),
                title: const Text('تعديل القسم'),
                onTap: () {
                  Navigator.pop(ctx);
                  _addOrEditCategory(existing: cat);
                },
              ),
              ListTile(
                leading: const Icon(Icons.delete_outline, color: Colors.red),
                title: const Text('حذف القسم'),
                onTap: () {
                  Navigator.pop(ctx);
                  _confirmDeleteCategory(cat);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (loading) {
      return const Scaffold(
        backgroundColor: Color(0xFFF5EFE6),
        body: Center(child: CircularProgressIndicator(color: Color(0xFF1B4332))),
      );
    }

    final tabs = [
      _categoriesGrid(),
      _searchView(),
      _trashView(),
      SettingsBackupView(
        store: store,
        backupService: backupService,
        driveService: driveService,
        categories: categories,
        lessons: lessons,
        onRestored: _applyRestoredBundle,
      ),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFFF5EFE6),
        appBar: AppBar(
          backgroundColor: const Color(0xFFF5EFE6),
          elevation: 0,
          centerTitle: false,
          title: Text(
            const ['الأقسام العلمية', 'البحث في الدروس', 'المحذوفات', 'الإعدادات والنسخ'][navIndex],
            style: const TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 23,
              color: Color(0xFF1B4332),
            ),
          ),
          actions: [
            if (navIndex == 0)
              IconButton(
                icon: const Icon(Icons.add_circle_outline, color: Color(0xFF1B4332), size: 28),
                tooltip: 'إضافة قسم',
                onPressed: () => _addOrEditCategory(),
              ),
          ],
        ),
        body: tabs[navIndex],
        bottomNavigationBar: Container(
          color: const Color(0xFF1B4332),
          child: SafeArea(
            child: BottomNavigationBar(
              currentIndex: navIndex,
              onTap: (i) => setState(() => navIndex = i),
              type: BottomNavigationBarType.fixed,
              backgroundColor: const Color(0xFF1B4332),
              selectedItemColor: const Color(0xFFD4AF37),
              unselectedItemColor: Colors.white70,
              selectedLabelStyle: const TextStyle(fontWeight: FontWeight.bold),
              items: const [
                BottomNavigationBarItem(icon: Icon(Icons.home), label: 'الرئيسية'),
                BottomNavigationBarItem(icon: Icon(Icons.search), label: 'البحث'),
                BottomNavigationBarItem(icon: Icon(Icons.delete_outline), label: 'المحذوفات'),
                BottomNavigationBarItem(icon: Icon(Icons.settings), label: 'الإعدادات'),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoriesGrid() {
    final width = MediaQuery.of(context).size.width;
    final cols = width >= 700 ? 3 : 2;

    if (categories.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.menu_book_outlined, size: 56, color: Colors.black26),
            const SizedBox(height: 10),
            const Text('لا توجد أقسام حالياً', style: TextStyle(fontSize: 16, color: Colors.black54)),
            const SizedBox(height: 10),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF1B4332),
                foregroundColor: Colors.white,
              ),
              onPressed: () => _addOrEditCategory(),
              icon: const Icon(Icons.add),
              label: const Text('إضافة قسم جديد'),
            ),
          ],
        ),
      );
    }

    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: cols,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: width >= 700 ? 1.35 : 1.18,
      ),
      itemCount: categories.length,
      itemBuilder: (_, i) {
        final cat = categories[i];
        final count = lessons.where((l) => l.categoryId == cat.id && !l.isDeleted).length;
        return InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => LessonsListScreen(
                category: cat,
                allLessons: lessons,
                onUpdate: () {
                  _save();
                  setState(() {});
                },
                onOpenLesson: (l) => _openLesson(l),
              ),
            ),
          ),
          onLongPress: () => _categorySheet(cat),
          child: Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF1B4332).withOpacity(0.08)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x14000000),
                  blurRadius: 8,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1B4332).withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        iconDataForCategory(cat.iconKey),
                        color: const Color(0xFF1B4332),
                        size: 24,
                      ),
                    ),
                    IconButton(
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(),
                      icon: const Icon(Icons.more_vert, size: 20, color: Colors.black45),
                      onPressed: () => _categorySheet(cat),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: Color(0xFF1B4332),
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 3),
                    Text(
                      _formatLessonCount(count),
                      style: const TextStyle(color: Colors.black54, fontSize: 12.5),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _searchView() {
    final q = query.trim();
    final matches = q.isEmpty
        ? <LessonItem>[]
        : lessons.where((l) {
            if (l.isDeleted) return false;
            if (l.title.contains(q) || l.sheikh.contains(q) || l.date.contains(q)) {
              return true;
            }
            return l.pages.any(
              (p) =>
                  p.content.contains(q) ||
                  p.audioRecordings.any((r) => r.transcript.contains(q)),
            );
          }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            decoration: const InputDecoration(
              hintText: 'ابحث في العنوان، الشيخ، نص الصفحات، أو التفريغ الصوتي...',
              prefixIcon: Icon(Icons.search, color: Color(0xFF1B4332)),
              filled: true,
              fillColor: Colors.white,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.all(Radius.circular(14)),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (v) => setState(() => query = v),
          ),
        ),
        Expanded(
          child: q.isEmpty
              ? const Center(
                  child: Text(
                    'اكتب كلمة للبحث داخل جميع الدروس والصفحات',
                    style: TextStyle(color: Colors.black54),
                  ),
                )
              : matches.isEmpty
                  ? const Center(
                      child: Text(
                        'لا توجد نتائج مطابقة',
                        style: TextStyle(color: Colors.black54),
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      itemCount: matches.length,
                      itemBuilder: (_, i) {
                        final l = matches[i];
                        return Card(
                          color: Colors.white,
                          margin: const EdgeInsets.only(bottom: 8),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          child: ListTile(
                            leading: const Icon(Icons.description_outlined, color: Color(0xFF1B4332)),
                            title: Text(l.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text('${l.sheikh.isEmpty ? "—" : l.sheikh}  |  ${l.date}'),
                            onTap: () => _openLesson(l),
                          ),
                        );
                      },
                    ),
        ),
      ],
    );
  }

  Widget _trashView() {
    final trashed = lessons.where((l) => l.isDeleted).toList();
    if (trashed.isEmpty) {
      return const Center(
        child: Text(
          'سلة المحذوفات فارغة',
          style: TextStyle(color: Colors.black54, fontSize: 16),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(12),
      itemCount: trashed.length,
      itemBuilder: (_, i) {
        final l = trashed[i];
        return Card(
          color: Colors.white,
          margin: const EdgeInsets.only(bottom: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          child: ListTile(
            title: Text(l.title, style: const TextStyle(fontWeight: FontWeight.bold)),
            subtitle: Text('${l.sheikh.isEmpty ? "—" : l.sheikh} — ${l.date}'),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  icon: const Icon(Icons.restore, color: Colors.green),
                  tooltip: 'استرجاع',
                  onPressed: () async {
                    l.isDeleted = false;
                    await _save();
                    if (mounted) setState(() {});
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.delete_forever, color: Colors.red),
                  tooltip: 'حذف نهائي',
                  onPressed: () => _confirmPermanentDelete(l),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _confirmPermanentDelete(LessonItem lesson) {
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('حذف نهائي'),
          content: Text('هل أنت متأكد من حذف "${lesson.title}" نهائياً؟ لا يمكن التراجع.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade800,
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                lessons.removeWhere((x) => x.id == lesson.id);
                await _save();
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) setState(() {});
              },
              child: const Text('حذف نهائياً'),
            ),
          ],
        ),
      ),
    );
  }
}
