import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/attendance.dart';
import '../providers/student_provider.dart';
import 'package:file_picker/file_picker.dart';
import 'dart:io';
import 'package:excel/excel.dart' as xls;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  DateTime _date = DateTime.now();
  AttendanceStatus _defaultStatus = AttendanceStatus.present;
  String? _classFilter;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<StudentProvider>();
    final students = _applyFilter(provider.students);

    return Scaffold(
      appBar: AppBar(
        title: const Text('考勤'),
        actions: [
          PopupMenuButton<String>(
            tooltip: '导出Excel',
            onSelected: (v) async {
              if (v == 'template') {
                final path = await _exportAttendanceTemplate();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出模板到：$path')));
              } else if (v == 'week_anomalies') {
                final path = await _exportWeekAnomalies();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('已导出本周异常到：$path')));
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'template', child: Text('导出考勤模板')),
              PopupMenuItem(value: 'week_anomalies', child: Text('导出本周异常')),
            ],
            icon: const Icon(Icons.download_outlined),
          ),
          IconButton(
            tooltip: '从Excel导入考勤',
            icon: const Icon(Icons.file_upload_outlined),
            onPressed: () async {
              await _importAttendanceExcel(context);
            },
          ),
          IconButton(
            tooltip: '按默认状态批量标记（当前列表）',
            icon: const Icon(Icons.done_all),
            onPressed: () async {
              final provider = context.read<StudentProvider>();
              final students = _applyFilter(provider.students);
              for (final s in students) {
                await provider.markAttendance(s.id!, _date, _defaultStatus);
              }
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('批量标记完成')));
            },
          ),
          PopupMenuButton<AttendanceStatus>(
            initialValue: _defaultStatus,
            onSelected: (v) => setState(() => _defaultStatus = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: AttendanceStatus.present, child: Text('默认：出勤')),
              PopupMenuItem(value: AttendanceStatus.absent, child: Text('默认：缺勤')),
              PopupMenuItem(value: AttendanceStatus.late, child: Text('默认：迟到')),
              PopupMenuItem(value: AttendanceStatus.excused, child: Text('默认：请假')),
            ],
            icon: const Icon(Icons.tune),
          ),
          IconButton(
            tooltip: '选择日期',
            icon: const Icon(Icons.event),
            onPressed: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: _date,
                firstDate: DateTime.now().subtract(const Duration(days: 365)),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (picked != null) setState(() => _date = picked);
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    value: _classFilter,
                    items: _buildClassItems(context),
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.filter_alt_outlined), labelText: '按班级筛选'),
                    onChanged: (v) => setState(() => _classFilter = v),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView.separated(
              itemCount: students.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final s = students[index];
                return ListTile(
                  title: Text(s.name),
                  subtitle: s.className == null || s.className!.isEmpty ? null : Text(s.className!),
                  trailing: DropdownButton<AttendanceStatus>(
                    value: _defaultStatus,
                    onChanged: (v) async {
                      final vv = v ?? _defaultStatus;
                      await provider.markAttendance(s.id!, _date, vv);
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('${s.name} 考勤已标记为 ${_label(vv)}')),
                      );
                    },
                    items: AttendanceStatus.values
                        .map((e) => DropdownMenuItem(value: e, child: Text(_label(e))))
                        .toList(),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _importAttendanceExcel(BuildContext context) async {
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
      int idxName = headers.indexWhere((h) => ['姓名', 'name', '学生'].contains(h));
      int idxDate = headers.indexWhere((h) => ['日期', 'date', '时间'].contains(h));
      int idxStatus = headers.indexWhere((h) => ['状态', 'status', '考勤'].contains(h));
      if (idxName == -1 || idxDate == -1 || idxStatus == -1) continue;
      for (int r = 1; r < sheet.rows.length; r++) {
        final row = sheet.rows[r];
        final name = (row.length > idxName ? row[idxName]?.value : null)?.toString().trim();
        final dateRaw = (row.length > idxDate ? row[idxDate]?.value : null);
        final statusRaw = (row.length > idxStatus ? row[idxStatus]?.value : null)?.toString().trim();
        if (name == null || name.isEmpty || dateRaw == null || statusRaw == null) continue;
        final id = nameToId[name];
        if (id == null) continue;
        DateTime date = DateTime.now();
        final rawStr = dateRaw.toString();
        final rawNum = double.tryParse(rawStr);
        if (rawNum != null) {
          final excelEpoch = DateTime(1899, 12, 30);
          final whole = rawNum.floor();
          final frac = rawNum - whole;
          date = excelEpoch
              .add(Duration(days: whole))
              .add(Duration(milliseconds: (frac * 86400000).round()));
        } else {
          final parsed = DateTime.tryParse(rawStr);
          if (parsed != null) date = parsed;
        }
        final status = _parseStatus(statusRaw);
        await provider.markAttendance(id, date, status);
        imported++;
      }
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('考勤导入完成：$imported 条记录')));
  }

  AttendanceStatus _parseStatus(String s) {
    final v = s.toLowerCase();
    if (v.contains('缺') || v.contains('absent')) return AttendanceStatus.absent;
    if (v.contains('迟') || v.contains('late')) return AttendanceStatus.late;
    if (v.contains('假') || v.contains('excuse')) return AttendanceStatus.excused;
    return AttendanceStatus.present;
  }

  List<DropdownMenuItem<String?>> _buildClassItems(BuildContext context) {
    final classes = <String>{};
    for (final s in context.read<StudentProvider>().students) {
      if ((s.className ?? '').isNotEmpty) classes.add(s.className!);
    }
    final list = classes.toList()..sort();
    return [
      const DropdownMenuItem<String?>(value: null, child: Text('全部')),
      ...list.map((e) => DropdownMenuItem<String?>(value: e, child: Text(e)))
    ];
  }

  List students_type_guard<T>(List list) => list.cast<T>();

  List _applyFilter(List students) {
    if (_classFilter == null) return students;
    return students.where((s) => s.className == _classFilter).toList();
  }

  Future<String> _exportAttendanceTemplate() async {
    final excel = xls.Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([
      xls.TextCellValue('姓名'),
      xls.TextCellValue('日期(yyyy-MM-dd)'),
      xls.TextCellValue('状态(出勤/缺勤/迟到/请假)'),
    ]);
    return _saveExcel(excel, 'attendance_template.xlsx');
  }

  Future<String> _exportWeekAnomalies() async {
    final provider = context.read<StudentProvider>();
    final now = DateTime.now();
    final monday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    final sunday = monday.add(const Duration(days: 6));
    final list = await provider.getAttendanceAnomaliesInRange(monday, sunday);
    final excel = xls.Excel.createExcel();
    final sheet = excel['Sheet1'];
    sheet.appendRow([
      xls.TextCellValue('学生ID'),
      xls.TextCellValue('日期'),
      xls.TextCellValue('状态'),
    ]);
    for (final a in list) {
      sheet.appendRow([
        xls.IntCellValue(a.studentId),
        xls.TextCellValue('${a.date.year}-${a.date.month}-${a.date.day}'),
        xls.TextCellValue(_label(a.status)),
      ]);
    }
    return _saveExcel(excel, 'attendance_week_anomalies.xlsx');
  }

  Future<String> _saveExcel(xls.Excel excel, String filename) async {
    final dir = await getApplicationDocumentsDirectory();
    final filePath = p.join(dir.path, filename);
    final bytes = excel.encode()!;
    final file = File(filePath);
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  String _label(AttendanceStatus s) {
    switch (s) {
      case AttendanceStatus.present:
        return '出勤';
      case AttendanceStatus.absent:
        return '缺勤';
      case AttendanceStatus.late:
        return '迟到';
      case AttendanceStatus.excused:
        return '请假';
    }
  }
}


