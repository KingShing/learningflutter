import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/student_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' as xls;
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:image_picker/image_picker.dart';

class HomeworkScreen extends StatefulWidget {
  const HomeworkScreen({super.key});

  @override
  State<HomeworkScreen> createState() => _HomeworkScreenState();
}

class _HomeworkScreenState extends State<HomeworkScreen> {
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final students = provider.students;

    return Scaffold(
      appBar: AppBar(
        title: const Text('作业'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '导出Excel',
            onSelected: (v) async {
              if (v == 'template') {
                final path = await _exportHomeworkTemplate();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出模板到：$path')));
              } else if (v == 'pending') {
                final path = await _exportPendingHomework();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出待交作业到：$path')));
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'template', child: Text('导出作业模板')),
              PopupMenuItem(value: 'pending', child: Text('导出待交作业')),
            ],
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: '从Excel导入作业',
            icon: const Icon(Icons.file_upload_outlined),
            onPressed: () async => _importHomeworkExcel(context),
          ),
          IconButton(
            tooltip: '发布作业',
            icon: const Icon(Icons.add_task),
            onPressed: () => _showPublishDialog(context, provider, students.isNotEmpty ? students.first.id! : null),
          )
        ],
      ),
      body: FutureBuilder(
        future: provider.getPendingHomeworkAll(),
        builder: (context, snapshot) {
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final list = snapshot.data!;
          if (list.isEmpty) {
            return const Center(child: Text('暂无待交作业'));
          }
          return ListView.separated(
            itemCount: list.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
              final hw = list[index];
              return ListTile(
                title: Text('[${hw.subject}] ${hw.title}'),
                subtitle: Text('截止：${_fmtDate(hw.dueDate)}  学生ID：${hw.studentId}'),
                onTap: () => _openHomeworkDetail(context, hw.id!, '[${hw.subject}] ${hw.title}'),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) async {
                    if (v == 'submit') {
                      await provider.submitHomework(hw.id!);
                      if (!mounted) return; setState(() {});
                    } else if (v == 'result') {
                      await _showResultDialog(context, provider, hw.id!);
                      if (!mounted) return; setState(() {});
                    } else if (v == 'photo') {
                      await _captureOrPickHomeworkPhotos(context, provider, hw.id!);
                      if (!mounted) return; setState(() {});
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'submit', child: Text('标记已提交')),
                    PopupMenuItem(value: 'result', child: Text('录入做题结果')),
                    PopupMenuItem(value: 'photo', child: Text('添加图片（相机/相册，多张）')),
                  ],
                  icon: const Icon(Icons.more_vert),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _showPublishDialog(BuildContext context, StudentProvider provider, int? defaultStudentId) async {
    final subjectCtrl = TextEditingController();
    final titleCtrl = TextEditingController();
    DateTime due = DateTime.now().add(const Duration(days: 3));
    int? studentId = defaultStudentId;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setState) {
        return AlertDialog(
          title: const Text('发布作业'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  value: studentId,
                  items: provider.students
                      .map((s) => DropdownMenuItem(value: s.id!, child: Text('${s.name}${s.className == null ? '' : '（${s.className}）'}')))
                      .toList(),
                  onChanged: (v) => setState(() => studentId = v),
                  decoration: const InputDecoration(labelText: '学生'),
                ),
                TextField(controller: subjectCtrl, decoration: const InputDecoration(labelText: '科目')),
                TextField(controller: titleCtrl, decoration: const InputDecoration(labelText: '标题')),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text('截止：${_fmtDate(due)}'),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: due,
                          firstDate: DateTime.now().subtract(const Duration(days: 1)),
                          lastDate: DateTime.now().add(const Duration(days: 365)),
                        );
                        if (picked != null) setState(() => due = picked);
                      },
                      child: const Text('选择日期'),
                    )
                  ],
                )
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
            FilledButton(
              onPressed: studentId == null || subjectCtrl.text.trim().isEmpty || titleCtrl.text.trim().isEmpty
                  ? null
                  : () async {
                      await provider.addHomework(
                        studentId: studentId!,
                        subject: subjectCtrl.text.trim(),
                        title: titleCtrl.text.trim(),
                        dueDate: due,
                      );
                      if (context.mounted) Navigator.pop(ctx);
                      setState(() {});
                    },
              child: const Text('发布'),
            )
          ],
        );
      }),
    );
  }

  String _fmtDate(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _importHomeworkExcel(BuildContext context) async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'xls']);
    if (picked == null || picked.files.isEmpty) return;
    final path = picked.files.first.path;
    if (path == null) return;
    final bytes = await File(path).readAsBytes();
    final excel = xls.Excel.decodeBytes(bytes);
    final provider = context.read<StudentProvider>();
    final students = provider.students;
    final nameToId = {for (final s in students) s.name.trim(): s.id!};

    int imported = 0;
    for (final sheetName in excel.tables.keys) {
      final sheet = excel.tables[sheetName]!;
      if (sheet.rows.isEmpty) continue;
      final headers = sheet.rows.first.map((c) => (c?.value?.toString() ?? '').trim().toLowerCase()).toList();
      final idxName = headers.indexWhere((h) => ['姓名', 'name', '学生'].contains(h));
      final idxSubject = headers.indexWhere((h) => ['科目', 'subject'].contains(h));
      final idxTitle = headers.indexWhere((h) => ['标题', 'title', '作业'].contains(h));
      final idxDue = headers.indexWhere((h) => ['截止', 'due', '截止日期', 'due_date'].contains(h));
      if (idxName == -1 || idxSubject == -1 || idxTitle == -1 || idxDue == -1) continue;
      for (int r = 1; r < sheet.rows.length; r++) {
        final row = sheet.rows[r];
        final name = (row.length > idxName ? row[idxName]?.value : null)?.toString().trim();
        final subject = (row.length > idxSubject ? row[idxSubject]?.value : null)?.toString().trim();
        final title = (row.length > idxTitle ? row[idxTitle]?.value : null)?.toString().trim();
        final dueRaw = (row.length > idxDue ? row[idxDue]?.value : null);
        if (name == null || subject == null || title == null || dueRaw == null) continue;
        final id = nameToId[name];
        if (id == null) continue;
        DateTime due = DateTime.now().add(const Duration(days: 3));
        final rawStr = dueRaw.toString();
        final rawNum = double.tryParse(rawStr);
        if (rawNum != null) {
          final excelEpoch = DateTime(1899, 12, 30);
          final whole = rawNum.floor();
          final frac = rawNum - whole;
          due = excelEpoch
              .add(Duration(days: whole))
              .add(Duration(milliseconds: (frac * 86400000).round()));
        } else {
          final parsed = DateTime.tryParse(rawStr);
          if (parsed != null) due = parsed;
        }
        await provider.addHomework(studentId: id, subject: subject, title: title, dueDate: due);
        imported++;
      }
    }
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('作业导入完成：$imported 条记录')));
    setState(() {});
  }

  Future<String> _exportHomeworkTemplate() async {
    final excel = xls.Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([
      xls.TextCellValue('姓名'),
      xls.TextCellValue('科目'),
      xls.TextCellValue('标题'),
      xls.TextCellValue('截止(yyyy-MM-dd)'),
    ]);
    return _saveExcel(excel, 'homework_template.xlsx');
  }

  Future<String> _exportPendingHomework() async {
    final provider = context.read<StudentProvider>();
    final list = await provider.getPendingHomeworkAll();
    final excel = xls.Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([
      xls.TextCellValue('学生ID'),
      xls.TextCellValue('科目'),
      xls.TextCellValue('标题'),
      xls.TextCellValue('截止'),
    ]);
    for (final h in list) {
      sheet.appendRow([
        xls.IntCellValue(h.studentId),
        xls.TextCellValue(h.subject),
        xls.TextCellValue(h.title),
        xls.TextCellValue('${h.dueDate.year}-${h.dueDate.month}-${h.dueDate.day}'),
      ]);
    }
    return _saveExcel(excel, 'homework_pending.xlsx');
  }

  Future<String> _saveExcel(xls.Excel excel, String filename) async {
    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(dir.path, filename);
    final bytes = excel.encode()!;
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> _showResultDialog(BuildContext context, StudentProvider provider, int homeworkId) async {
    final totalCtrl = TextEditingController();
    final wrongCtrl = TextEditingController();
    final typesCtrl = TextEditingController();
    final scoreCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('录入做题结果'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: totalCtrl,
                decoration: const InputDecoration(labelText: '题目总数'),
                keyboardType: TextInputType.number,
                validator: (v) => (v==null||v.trim().isEmpty) ? '必填' : null,
              ),
              TextFormField(
                controller: wrongCtrl,
                decoration: const InputDecoration(labelText: '错题数'),
                keyboardType: TextInputType.number,
              ),
              TextFormField(
                controller: typesCtrl,
                decoration: const InputDecoration(labelText: '错题类型（逗号分隔）'),
              ),
              TextFormField(
                controller: scoreCtrl,
                decoration: const InputDecoration(labelText: '作业得分（可选）'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('取消')),
          FilledButton(
            onPressed: () async {
              if (!formKey.currentState!.validate()) return;
              final total = int.tryParse(totalCtrl.text.trim());
              final wrong = int.tryParse(wrongCtrl.text.trim());
              final types = typesCtrl.text.trim().isEmpty ? null : typesCtrl.text.trim();
              final score = double.tryParse(scoreCtrl.text.trim());
              await provider.updateHomeworkResult(
                homeworkId,
                totalQuestions: total,
                wrongQuestions: wrong,
                wrongTypes: types,
                score: score,
              );
              if (context.mounted) Navigator.pop(ctx);
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  Future<void> _captureOrPickHomeworkPhotos(BuildContext context, StudentProvider provider, int homeworkId) async {
    final picker = ImagePicker();
    final action = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(leading: const Icon(Icons.camera_alt), title: const Text('拍照'), onTap: () => Navigator.pop(ctx, 'camera')),
            ListTile(leading: const Icon(Icons.photo_library), title: const Text('从相册选择（可多选）'), onTap: () => Navigator.pop(ctx, 'gallery')),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == null) return;
    if (action == 'camera') {
      final XFile? photo = await picker.pickImage(source: ImageSource.camera, imageQuality: 85);
      if (photo == null) return;
      await provider.addHomeworkPhotos(homeworkId, [photo.path]);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('已添加1张照片')));
    } else {
      final List<XFile> photos = await picker.pickMultiImage(imageQuality: 85);
      if (photos.isEmpty) return;
      await provider.addHomeworkPhotos(homeworkId, photos.map((e) => e.path).toList());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已添加${photos.length}张照片')));
    }
  }

  Future<void> _openHomeworkDetail(BuildContext context, int homeworkId, String title) async {
    final provider = context.read<StudentProvider>();
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (ctx, controller) {
          return FutureBuilder(
            future: provider.getHomeworkPhotos(homeworkId),
            builder: (context, snap) {
              final photos = (snap.data ?? []);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
                        IconButton(
                          tooltip: '添加图片',
                          icon: const Icon(Icons.add_a_photo_outlined),
                          onPressed: () async {
                            await _captureOrPickHomeworkPhotos(context, provider, homeworkId);
                            // ignore: use_build_context_synchronously
                            Navigator.pop(context);
                            _openHomeworkDetail(context, homeworkId, title);
                          },
                        )
                      ],
                    ),
                  ),
                  Expanded(
                    child: photos.isEmpty
                        ? const Center(child: Text('暂无图片'))
                        : GridView.builder(
                            controller: controller,
                            padding: const EdgeInsets.all(12),
                            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 3,
                              mainAxisSpacing: 8,
                              crossAxisSpacing: 8,
                            ),
                            itemCount: photos.length,
                            itemBuilder: (context, index) {
                              final p = photos[index];
                              return GestureDetector(
                                onTap: () => _previewPhoto(context, p.path, p.id!),
                                child: Hero(
                                  tag: p.path,
                                  child: Image.file(File(p.path), fit: BoxFit.cover),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _previewPhoto(BuildContext context, String path, int photoId) async {
    await Navigator.of(context).push(PageRouteBuilder(
      opaque: false,
      pageBuilder: (_, __, ___) {
        return GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Container(
            color: Colors.black.withOpacity(0.95),
            child: Stack(
              children: [
                Center(child: Hero(tag: path, child: Image.file(File(path)))),
                Positioned(
                  top: 40,
                  right: 16,
                  child: IconButton(
                    tooltip: '删除',
                    icon: const Icon(Icons.delete_outline, color: Colors.white),
                    onPressed: () async {
                      final provider = context.read<StudentProvider>();
                      await provider.deleteHomeworkPhoto(photoId);
                      // ignore: use_build_context_synchronously
                      Navigator.pop(context);
                    },
                  ),
                )
              ],
            ),
          ),
        );
      },
    ));
  }
}


