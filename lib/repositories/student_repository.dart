import 'package:sqflite/sqflite.dart';

import '../data/database_helper.dart';
import '../models/student.dart';

class StudentRepository {
  Future<int> insertStudent(Student student) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('students', student.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<int> updateStudent(Student student) async {
    final db = await DatabaseHelper.instance.database;
    return db.update('students', student.toMap(), where: 'id = ?', whereArgs: [student.id]);
  }

  Future<int> deleteStudent(int id) async {
    final db = await DatabaseHelper.instance.database;
    return db.delete('students', where: 'id = ?', whereArgs: [id]);
  }

  Future<List<Student>> getAllStudents() async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.query('students', orderBy: 'name COLLATE NOCASE ASC');
    return maps.map((m) => Student.fromMap(m)).toList();
  }
}


