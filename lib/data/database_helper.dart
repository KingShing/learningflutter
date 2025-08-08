import 'dart:async';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'mock_data.dart';

class DatabaseHelper {
  DatabaseHelper._internal();
  static final DatabaseHelper instance = DatabaseHelper._internal();

  static const String _dbName = 'grades_manager.db';
  static const int _dbVersion = 4;

  Database? _database;

  Future<Database> get database async {
    if (_database != null) return _database!;
    _database = await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final docsDir = await getApplicationDocumentsDirectory();
    final dbPath = p.join(docsDir.path, _dbName);
    return openDatabase(
      dbPath,
      version: _dbVersion,
      onCreate: _onCreate,
      onOpen: (db) async {
        await _seedIfEmpty(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        if (oldVersion < 2) {
          // attendance table
          await db.execute('''
            CREATE TABLE IF NOT EXISTS attendance (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              student_id INTEGER NOT NULL,
              date INTEGER NOT NULL,
              status INTEGER NOT NULL,
              FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE
            );
          ''');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_attendance_student_date ON attendance(student_id, date);');

          // homework table
          await db.execute('''
            CREATE TABLE IF NOT EXISTS homework (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              student_id INTEGER NOT NULL,
              subject TEXT NOT NULL,
              title TEXT NOT NULL,
              due_date INTEGER NOT NULL,
              submitted_at INTEGER,
              score REAL,
              FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE
            );
          ''');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_homework_student_due ON homework(student_id, due_date);');
        }
        if (oldVersion < 3) {
          // Extend homework with result fields
          await db.execute('ALTER TABLE homework ADD COLUMN total_questions INTEGER;');
          await db.execute('ALTER TABLE homework ADD COLUMN wrong_questions INTEGER;');
          await db.execute('ALTER TABLE homework ADD COLUMN wrong_types TEXT;');
          await db.execute('ALTER TABLE homework ADD COLUMN photo_path TEXT;');
        }
        if (oldVersion < 4) {
          await db.execute('''
            CREATE TABLE IF NOT EXISTS homework_photos (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              homework_id INTEGER NOT NULL,
              path TEXT NOT NULL,
              created_at INTEGER NOT NULL,
              FOREIGN KEY(homework_id) REFERENCES homework(id) ON DELETE CASCADE
            );
          ''');
          await db.execute('CREATE INDEX IF NOT EXISTS idx_hw_photos_homework ON homework_photos(homework_id, created_at DESC);');
        }
      },
    );
  }

  FutureOr<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE students (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        class_name TEXT
      );
    ''');

    await db.execute('''
      CREATE TABLE scores (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        subject TEXT NOT NULL,
        score REAL NOT NULL,
        exam_date INTEGER NOT NULL,
        FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE
      );
    ''');

    // Helpful indexes for queries
    await db.execute('CREATE INDEX idx_scores_student ON scores(student_id);');
    await db.execute('CREATE INDEX idx_scores_subject ON scores(subject);');
    await db.execute('CREATE INDEX idx_scores_exam_date ON scores(exam_date);');

    // v2 tables
    await db.execute('''
      CREATE TABLE attendance (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        date INTEGER NOT NULL,
        status INTEGER NOT NULL,
        FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX idx_attendance_student_date ON attendance(student_id, date);');

    await db.execute('''
      CREATE TABLE homework (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        student_id INTEGER NOT NULL,
        subject TEXT NOT NULL,
        title TEXT NOT NULL,
        due_date INTEGER NOT NULL,
        submitted_at INTEGER,
        score REAL,
        total_questions INTEGER,
        wrong_questions INTEGER,
        wrong_types TEXT,
        photo_path TEXT,
        FOREIGN KEY(student_id) REFERENCES students(id) ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX idx_homework_student_due ON homework(student_id, due_date);');

    await db.execute('''
      CREATE TABLE homework_photos (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        homework_id INTEGER NOT NULL,
        path TEXT NOT NULL,
        created_at INTEGER NOT NULL,
        FOREIGN KEY(homework_id) REFERENCES homework(id) ON DELETE CASCADE
      );
    ''');
    await db.execute('CREATE INDEX idx_hw_photos_homework ON homework_photos(homework_id, created_at DESC);');
  }

  Future<void> _seedIfEmpty(Database db) async {
    final studentsCountRes = await db.rawQuery('SELECT COUNT(*) AS c FROM students');
    final count = (studentsCountRes.first['c'] as int?) ?? 0;
    if (count > 0) return;

    await db.transaction((txn) async {
      final Map<String, int> nameToId = {};
      for (final s in kSampleStudents) {
        final id = await txn.insert('students', {
          'name': s['name'],
          'class_name': s['class_name'],
        });
        nameToId[s['name'] as String] = id;
      }

      final batch = txn.batch();
      for (final sc in kSampleScores) {
        final name = sc['student_name'] as String;
        final studentId = nameToId[name];
        if (studentId == null) continue;
        final examDate = DateTime.parse(sc['exam_date'] as String).millisecondsSinceEpoch;
        batch.insert('scores', {
          'student_id': studentId,
          'subject': sc['subject'],
          'score': sc['score'],
          'exam_date': examDate,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
      await batch.commit(noResult: true);
    });
  }
}


