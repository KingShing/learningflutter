class Homework {
  final int? id;
  final int studentId;
  final String subject;
  final String title;
  final DateTime dueDate;
  final DateTime? submittedAt;
  final double? score; // optional homework score or correctness rate
  final int? totalQuestions; // 做题总数
  final int? wrongQuestions; // 错题数
  final String? wrongTypes; // 错题类型（逗号分隔）
  final String? photoPath; // 作业拍照图片路径（单张，后续可扩展为多图）

  const Homework({
    this.id,
    required this.studentId,
    required this.subject,
    required this.title,
    required this.dueDate,
    this.submittedAt,
    this.score,
    this.totalQuestions,
    this.wrongQuestions,
    this.wrongTypes,
    this.photoPath,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'student_id': studentId,
      'subject': subject,
      'title': title,
      'due_date': DateTime(dueDate.year, dueDate.month, dueDate.day).millisecondsSinceEpoch,
      'submitted_at': submittedAt?.millisecondsSinceEpoch,
      'score': score,
      'total_questions': totalQuestions,
      'wrong_questions': wrongQuestions,
      'wrong_types': wrongTypes,
      'photo_path': photoPath,
    };
  }

  factory Homework.fromMap(Map<String, dynamic> map) {
    return Homework(
      id: map['id'] as int?,
      studentId: map['student_id'] as int,
      subject: map['subject'] as String,
      title: map['title'] as String,
      dueDate: DateTime.fromMillisecondsSinceEpoch(map['due_date'] as int),
      submittedAt: map['submitted_at'] == null ? null : DateTime.fromMillisecondsSinceEpoch(map['submitted_at'] as int),
      score: (map['score'] as num?)?.toDouble(),
      totalQuestions: map['total_questions'] as int?,
      wrongQuestions: map['wrong_questions'] as int?,
      wrongTypes: map['wrong_types'] as String?,
      photoPath: map['photo_path'] as String?,
    );
  }
}


