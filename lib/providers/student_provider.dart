import 'dart:io';

import 'package:excel/excel.dart' as xls;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../models/score.dart';
import '../models/attendance.dart';
import '../models/homework.dart';
import '../models/homework_photo.dart';
import '../models/student.dart';
import '../repositories/score_repository.dart';
import '../repositories/student_repository.dart';
import '../repositories/attendance_repository.dart';
import '../repositories/homework_repository.dart';

class StudentProvider extends ChangeNotifier {
  StudentProvider(this._studentRepo, this._scoreRepo, [AttendanceRepository? attendanceRepo, HomeworkRepository? homeworkRepo])
      : _attendanceRepo = attendanceRepo ?? AttendanceRepository(),
        _homeworkRepo = homeworkRepo ?? HomeworkRepository();

  final StudentRepository _studentRepo;
  final ScoreRepository _scoreRepo;
  final AttendanceRepository _attendanceRepo;
  final HomeworkRepository _homeworkRepo;

  List<Student> _students = [];
  List<Student> get students => _students;

  Future<void> loadStudents() async {
    _students = await _studentRepo.getAllStudents();
    notifyListeners();
  }

  Future<void> addStudent(String name, {String? className}) async {
    final id = await _studentRepo.insertStudent(Student(name: name, className: className));
    _students.add(Student(id: id, name: name, className: className));
    _students.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();
  }

  Future<void> updateStudent(Student student) async {
    await _studentRepo.updateStudent(student);
    final idx = _students.indexWhere((s) => s.id == student.id);
    if (idx != -1) {
      _students[idx] = student;
      _students.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
      notifyListeners();
    }
  }

  Future<void> deleteStudent(int id) async {
    await _studentRepo.deleteStudent(id);
    _students.removeWhere((s) => s.id == id);
    notifyListeners();
  }

  Future<List<Score>> getScoresByStudent(int studentId) async {
    return _scoreRepo.getScoresByStudent(studentId);
  }

  Future<List<String>> getSubjectsByStudent(int studentId) async {
    return _scoreRepo.getSubjectsByStudent(studentId);
  }

  // Attendance
  Future<void> markAttendance(int studentId, DateTime date, AttendanceStatus status) async {
    await _attendanceRepo.upsert(Attendance(studentId: studentId, date: date, status: status));
    notifyListeners();
  }

  Future<List<Attendance>> getAttendanceByStudent(int studentId, {DateTime? from, DateTime? to}) {
    return _attendanceRepo.getByStudent(studentId, from: from, to: to);
  }

  Future<int> countAttendanceAnomaliesThisWeek() => _attendanceRepo.countAnomaliesOfWeek(DateTime.now());

  Future<List<Attendance>> getAttendanceAnomaliesInRange(DateTime start, DateTime end) =>
      _attendanceRepo.getAnomaliesInRange(start, end);

  // Homework
  Future<void> addHomework({required int studentId, required String subject, required String title, required DateTime dueDate}) async {
    await _homeworkRepo.upsert(Homework(studentId: studentId, subject: subject, title: title, dueDate: dueDate));
    notifyListeners();
  }

  Future<void> submitHomework(int homeworkId, {double? score}) async {
    await _homeworkRepo.setSubmitted(homeworkId, score: score);
    notifyListeners();
  }

  Future<List<Homework>> getPendingHomeworkAll() => _homeworkRepo.getPendingAll();

  Future<List<Homework>> getHomeworkByStudent(int studentId, {bool onlyPending = false}) {
    return _homeworkRepo.getByStudent(studentId, onlyPending: onlyPending);
  }

  Future<void> updateHomeworkResult(
    int homeworkId, {
    int? totalQuestions,
    int? wrongQuestions,
    String? wrongTypes,
    double? score,
  }) async {
    await _homeworkRepo.updateResult(
      homeworkId,
      totalQuestions: totalQuestions,
      wrongQuestions: wrongQuestions,
      wrongTypes: wrongTypes,
      score: score,
    );
    notifyListeners();
  }

  Future<void> setHomeworkPhoto(int homeworkId, String? path) async {
    await _homeworkRepo.setPhotoPath(homeworkId, path);
    notifyListeners();
  }

  Future<void> addHomeworkPhotos(int homeworkId, List<String> paths) async {
    await _homeworkRepo.addPhotos(homeworkId, paths);
    notifyListeners();
  }

  Future<List<HomeworkPhoto>> getHomeworkPhotos(int homeworkId) async {
    return _homeworkRepo.getPhotos(homeworkId);
  }

  Future<List<HomeworkPhoto>> getStudentHomeworkPhotos(int studentId) {
    return _homeworkRepo.getPhotosByStudent(studentId);
  }

  Future<void> deleteHomeworkPhoto(int photoId) async {
    await _homeworkRepo.deletePhoto(photoId);
    notifyListeners();
  }

  Future<List<DateTime>> getHomeworkDatesByStudent(int studentId, {int maxItems = 30}) {
    return _homeworkRepo.getHomeworkDatesByStudent(studentId, maxItems: maxItems);
  }

  Future<List<Homework>> getHomeworkByStudentOnDate(int studentId, DateTime day) {
    return _homeworkRepo.getByStudentOnDate(studentId, day);
  }

  // Excel import: expects headers like: 姓名/Name, 科目/Subject, 成绩/Score, 日期/Date (optional)
  Future<ImportResult> importFromExcelInteractive() async {
    final picked = await FilePicker.platform.pickFiles(type: FileType.custom, allowedExtensions: ['xlsx', 'xls']);
    if (picked == null || picked.files.isEmpty) {
      return ImportResult(importedRows: 0, createdStudents: 0, createdScores: 0, message: '已取消');
    }
    final path = picked.files.first.path;
    if (path == null) {
      return ImportResult(importedRows: 0, createdStudents: 0, createdScores: 0, message: '未获取到文件路径');
    }
    return importFromExcel(File(path));
  }

  Future<ImportResult> importFromExcel(File file) async {
    final bytes = await file.readAsBytes();
    final excel = xls.Excel.decodeBytes(bytes);

    final Map<String, int> studentNameToId = {
      for (final s in _students) s.name.trim(): s.id!,
    };

    int createdStudents = 0;
    int createdScores = 0;
    int importedRows = 0;
    final List<Score> scoreBuffer = [];

    for (final sheetName in excel.tables.keys) {
      final sheet = excel.tables[sheetName]!;
      if (sheet.rows.isEmpty) continue;

      // Header mapping
      final headers = sheet.rows.first.map((c) => (c?.value?.toString() ?? '').trim()).toList();
      int idxName = _indexOfHeader(headers, ['姓名', 'name', 'student', '学生']);
      int idxSubject = _indexOfHeader(headers, ['科目', 'subject', '课程']);
      int idxScore = _indexOfHeader(headers, ['成绩', '分数', 'score']);
      int idxDate = _indexOfHeader(headers, ['日期', 'date', '时间']);

      if (idxName == -1 || idxSubject == -1 || idxScore == -1) {
        // Skip sheet if essential headers missing
        continue;
      }

      for (int r = 1; r < sheet.rows.length; r++) {
        final row = sheet.rows[r];
        if (row.isEmpty) continue;
        final nameRaw = (row.length > idxName ? row[idxName]?.value : null)?.toString().trim();
        final subjectRaw = (row.length > idxSubject ? row[idxSubject]?.value : null)?.toString().trim();
        final scoreRaw = (row.length > idxScore ? row[idxScore]?.value : null);
        final dateRaw = (idxDate != -1 && row.length > idxDate) ? row[idxDate]?.value : null;

        if (nameRaw == null || nameRaw.isEmpty || subjectRaw == null || subjectRaw.isEmpty || scoreRaw == null) {
          continue;
        }

        final studentName = nameRaw;
        final subject = subjectRaw;
        final parsedScore = _parseToDouble(scoreRaw);
        if (parsedScore == null) continue;

        DateTime examDate = DateTime.now();
        if (dateRaw != null) {
          final d = _parseToDate(dateRaw);
          if (d != null) examDate = d;
        }

        int? studentId = studentNameToId[studentName];
        if (studentId == null) {
          // create student
          studentId = await _studentRepo.insertStudent(Student(name: studentName));
          studentNameToId[studentName] = studentId;
          _students.add(Student(id: studentId, name: studentName));
          createdStudents++;
        }

        scoreBuffer.add(Score(studentId: studentId, subject: subject, score: parsedScore, examDate: examDate));
        importedRows++;
      }
    }

    if (scoreBuffer.isNotEmpty) {
      await _scoreRepo.insertScoresBatch(scoreBuffer);
      createdScores += scoreBuffer.length;
    }

    // Sort and notify after import
    _students.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    notifyListeners();

    return ImportResult(
      importedRows: importedRows,
      createdStudents: createdStudents,
      createdScores: createdScores,
      message: '导入完成',
    );
  }

  int _indexOfHeader(List<String> headers, List<String> candidates) {
    final lower = headers.map((e) => e.toLowerCase()).toList();
    for (final c in candidates) {
      final idx = lower.indexOf(c.toLowerCase());
      if (idx != -1) return idx;
    }
    return -1;
  }

  double? _parseToDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    final s = value.toString().trim();
    if (s.isEmpty) return null;
    return double.tryParse(s.replaceAll(',', ''));
  }

  DateTime? _parseToDate(dynamic value) {
    try {
      if (value is DateTime) return value;
      if (value is num) {
        // Excel date (days since 1899-12-30)
        final excelEpoch = DateTime(1899, 12, 30);
        return excelEpoch.add(Duration(days: value.floor()))
            .add(Duration(milliseconds: (((value - value.floor()) * 86400000)).round()));
      }
      final s = value.toString().trim();
      if (s.isEmpty) return null;
      // Try common formats
      return DateTime.tryParse(s);
    } catch (_) {
      return null;
    }
  }
}

class ImportResult {
  final int importedRows;
  final int createdStudents;
  final int createdScores;
  final String message;

  const ImportResult({
    required this.importedRows,
    required this.createdStudents,
    required this.createdScores,
    required this.message,
  });
}


