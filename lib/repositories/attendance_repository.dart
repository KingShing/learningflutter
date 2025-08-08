import 'package:sqflite/sqflite.dart';

import '../data/database_helper.dart';
import '../models/attendance.dart';

class AttendanceRepository {
  Future<int> upsert(Attendance att) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('attendance', att.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<List<Attendance>> getByDate(DateTime date) async {
    final db = await DatabaseHelper.instance.database;
    final day = DateTime(date.year, date.month, date.day).millisecondsSinceEpoch;
    final maps = await db.query('attendance', where: 'date = ?', whereArgs: [day]);
    return maps.map((m) => Attendance.fromMap(m)).toList();
  }

  Future<List<Attendance>> getByStudent(int studentId, {DateTime? from, DateTime? to}) async {
    final db = await DatabaseHelper.instance.database;
    final where = StringBuffer('student_id = ?');
    final args = <Object?>[studentId];
    if (from != null) {
      where.write(' AND date >= ?');
      args.add(DateTime(from.year, from.month, from.day).millisecondsSinceEpoch);
    }
    if (to != null) {
      where.write(' AND date <= ?');
      args.add(DateTime(to.year, to.month, to.day).millisecondsSinceEpoch);
    }
    final maps = await db.query('attendance', where: where.toString(), whereArgs: args, orderBy: 'date DESC');
    return maps.map((m) => Attendance.fromMap(m)).toList();
  }

  Future<int> countAnomaliesOfWeek(DateTime anyDayInWeek) async {
    final db = await DatabaseHelper.instance.database;
    final start = _startOfWeek(anyDayInWeek);
    final end = start.add(const Duration(days: 7)).millisecondsSinceEpoch - 1;
    final startMs = start.millisecondsSinceEpoch;
    final res = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM attendance WHERE date BETWEEN ? AND ? AND status != ?',
      [startMs, end, AttendanceStatus.present.index],
    );
    return (res.first['c'] as int?) ?? 0;
  }

  DateTime _startOfWeek(DateTime d) {
    final wd = d.weekday; // 1 Mon..7 Sun
    return DateTime(d.year, d.month, d.day).subtract(Duration(days: wd - 1));
  }

  Future<List<Attendance>> getAnomaliesInRange(DateTime start, DateTime end) async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.query(
      'attendance',
      where: 'date BETWEEN ? AND ? AND status != ?',
      whereArgs: [
        DateTime(start.year, start.month, start.day).millisecondsSinceEpoch,
        DateTime(end.year, end.month, end.day, 23, 59, 59).millisecondsSinceEpoch,
        AttendanceStatus.present.index,
      ],
      orderBy: 'date DESC',
    );
    return maps.map((m) => Attendance.fromMap(m)).toList();
  }
}


