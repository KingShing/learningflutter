import 'dart:math' as math;

/// Mock data for initial seeding

/// Students
final List<Map<String, dynamic>> kSampleStudents = [
  {"name": "张三", "class_name": "高一(1)班"},
  {"name": "李四", "class_name": "高一(1)班"},
  {"name": "王五", "class_name": "高一(2)班"},
  {"name": "赵六", "class_name": "高一(2)班"},
  {"name": "陈七", "class_name": "高一(3)班"},
];

/// Junior + Senior major subjects
const List<String> kCoreSubjects = [
  '语文', '数学', '英语', '物理', '化学', '生物', '历史', '地理', '政治'
];

/// Generate scores for the last ~6 months, twice per week (Tue & Fri)
/// Date format: yyyy-MM-dd
final List<Map<String, dynamic>> kSampleScores = _generateSampleScores();

List<Map<String, dynamic>> _generateSampleScores() {
  final now = DateTime.now();
  // Start 26 weeks ago, align to Monday
  final today = DateTime(now.year, now.month, now.day);
  final start = today.subtract(const Duration(days: 7 * 26));
  final startMonday = start.subtract(Duration(days: (start.weekday + 6) % 7)); // Mon=1 => 0

  final List<DateTime> examDates = [];
  for (int w = 0; w < 26; w++) {
    final weekStart = startMonday.add(Duration(days: 7 * w));
    final tue = weekStart.add(const Duration(days: 1)); // Tue
    final fri = weekStart.add(const Duration(days: 4)); // Fri
    examDates.add(tue);
    examDates.add(fri);
  }

  double _scoreFor(String studentName, String subject, DateTime d) {
    // Deterministic pseudo-random score in [60, 98]
    final seed = studentName.codeUnits.fold<int>(0, (a, b) => a + b) * 31 +
        subject.codeUnits.fold<int>(0, (a, b) => a + b) * 17 +
        d.millisecondsSinceEpoch ~/ (24 * 3600 * 1000);
    final rng = math.Random(seed);
    final base = 70 + (rng.nextDouble() * 28); // 70..98
    // minor trend: later weeks slightly higher
    final trend = (d.difference(startMonday).inDays / (26 * 7)) * 5.0; // up to +5
    return (base + trend).clamp(60, 98);
  }

  final List<Map<String, dynamic>> out = [];
  for (final s in kSampleStudents) {
    final name = s['name'] as String;
    for (final subject in kCoreSubjects) {
      for (final d in examDates) {
        out.add({
          'student_name': name,
          'subject': subject,
          'score': double.parse(_scoreFor(name, subject, d).toStringAsFixed(1)),
          'exam_date': _fmtDate(d),
        });
      }
    }
  }
  return out;
}

String _fmtDate(DateTime d) {
  final mm = d.month.toString().padLeft(2, '0');
  final dd = d.day.toString().padLeft(2, '0');
  return '${d.year}-$mm-$dd';
}

