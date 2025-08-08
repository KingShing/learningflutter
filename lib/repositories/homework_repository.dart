import 'package:sqflite/sqflite.dart';

import '../data/database_helper.dart';
import '../models/homework.dart';
import '../models/homework_photo.dart';

class HomeworkRepository {
  Future<int> upsert(Homework hw) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('homework', hw.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Homework>> getByStudent(int studentId, {bool onlyPending = false}) async {
    final db = await DatabaseHelper.instance.database;
    String where = 'student_id = ?';
    final args = <Object?>[studentId];
    if (onlyPending) {
      where += ' AND submitted_at IS NULL';
    }
    final maps = await db.query('homework', where: where, whereArgs: args, orderBy: 'due_date ASC');
    return maps.map((m) => Homework.fromMap(m)).toList();
  }

  Future<List<Homework>> getDueInDays(int days) async {
    final db = await DatabaseHelper.instance.database;
    final now = DateTime.now();
    final end = DateTime(now.year, now.month, now.day).add(Duration(days: days)).millisecondsSinceEpoch;
    final maps = await db.query('homework', where: 'due_date <= ? AND submitted_at IS NULL', whereArgs: [end], orderBy: 'due_date ASC');
    return maps.map((m) => Homework.fromMap(m)).toList();
  }

  Future<List<Homework>> getPendingAll() async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.query('homework', where: 'submitted_at IS NULL', orderBy: 'due_date ASC');
    return maps.map((m) => Homework.fromMap(m)).toList();
  }

  Future<int> setSubmitted(int id, {double? score, DateTime? submittedAt}) async {
    final db = await DatabaseHelper.instance.database;
    final values = <String, Object?>{
      'submitted_at': (submittedAt ?? DateTime.now()).millisecondsSinceEpoch,
      'score': score,
    };
    return db.update('homework', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> updateResult(
    int id, {
    int? totalQuestions,
    int? wrongQuestions,
    String? wrongTypes,
    double? score,
  }) async {
    final db = await DatabaseHelper.instance.database;
    final values = <String, Object?>{};
    if (totalQuestions != null) values['total_questions'] = totalQuestions;
    if (wrongQuestions != null) values['wrong_questions'] = wrongQuestions;
    if (wrongTypes != null) values['wrong_types'] = wrongTypes;
    if (score != null) values['score'] = score;
    return db.update('homework', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<int> setPhotoPath(int id, String? photoPath) async {
    final db = await DatabaseHelper.instance.database;
    return db.update('homework', {'photo_path': photoPath}, where: 'id = ?', whereArgs: [id]);
  }

  // Photos (multi)
  Future<int> addPhoto(int homeworkId, String path) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('homework_photos', HomeworkPhoto(homeworkId: homeworkId, path: path, createdAt: DateTime.now()).toMap());
  }

  Future<void> addPhotos(int homeworkId, List<String> paths) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final p in paths) {
        batch.insert('homework_photos', HomeworkPhoto(homeworkId: homeworkId, path: p, createdAt: DateTime.now()).toMap());
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<HomeworkPhoto>> getPhotos(int homeworkId) async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.query('homework_photos', where: 'homework_id = ?', whereArgs: [homeworkId], orderBy: 'created_at DESC');
    return maps.map((m) => HomeworkPhoto.fromMap(m)).toList();
  }

  Future<int> deletePhoto(int id) async {
    final db = await DatabaseHelper.instance.database;
    return db.delete('homework_photos', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<HomeworkPhoto>> getPhotosByStudent(int studentId) async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.rawQuery(
      'SELECT p.* FROM homework_photos p INNER JOIN homework h ON p.homework_id = h.id WHERE h.student_id = ? ORDER BY p.created_at DESC',
      [studentId],
    );
    return maps.map((m) => HomeworkPhoto.fromMap(m)).toList();
  }

  Future<List<DateTime>> getHomeworkDatesByStudent(int studentId, {int maxItems = 30}) async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.query(
      'homework',
      columns: ['due_date'],
      where: 'student_id = ?',
      whereArgs: [studentId],
      orderBy: 'due_date DESC',
    );
    final Set<String> dayKeys = {};
    final List<DateTime> days = [];
    for (final m in maps) {
      final d = DateTime.fromMillisecondsSinceEpoch(m['due_date'] as int);
      final key = '${d.year}-${d.month}-${d.day}';
      if (dayKeys.add(key)) {
        days.add(DateTime(d.year, d.month, d.day));
        if (days.length >= maxItems) break;
      }
    }
    return days;
  }

  Future<List<Homework>> getByStudentOnDate(int studentId, DateTime day) async {
    final db = await DatabaseHelper.instance.database;
    final start = DateTime(day.year, day.month, day.day).millisecondsSinceEpoch;
    final end = DateTime(day.year, day.month, day.day, 23, 59, 59).millisecondsSinceEpoch;
    final maps = await db.query(
      'homework',
      where: 'student_id = ? AND due_date BETWEEN ? AND ?',
      whereArgs: [studentId, start, end],
      orderBy: 'subject COLLATE NOCASE ASC',
    );
    return maps.map((m) => Homework.fromMap(m)).toList();
  }
}


