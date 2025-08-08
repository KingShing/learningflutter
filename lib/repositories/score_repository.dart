import 'package:sqflite/sqflite.dart';

import '../data/database_helper.dart';
import '../models/score.dart';

class ScoreRepository {
  Future<int> insertScore(Score score) async {
    final db = await DatabaseHelper.instance.database;
    return db.insert('scores', score.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
  }

  Future<void> insertScoresBatch(List<Score> scores) async {
    final db = await DatabaseHelper.instance.database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      for (final s in scores) {
        batch.insert('scores', s.toMap(), conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }

  Future<List<Score>> getScoresByStudent(int studentId) async {
    final db = await DatabaseHelper.instance.database;
    final maps = await db.query('scores', where: 'student_id = ?', whereArgs: [studentId], orderBy: 'exam_date ASC');
    return maps.map((m) => Score.fromMap(m)).toList();
  }

  Future<List<String>> getSubjectsByStudent(int studentId) async {
    final db = await DatabaseHelper.instance.database;
    final result = await db.rawQuery(
      'SELECT DISTINCT subject FROM scores WHERE student_id = ? ORDER BY subject COLLATE NOCASE ASC',
      [studentId],
    );
    return result.map((e) => e['subject'] as String).toList();
  }
}


