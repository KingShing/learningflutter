class Score {
  final int? id;
  final int studentId;
  final String subject;
  final double score;
  final DateTime examDate;

  const Score({
    this.id,
    required this.studentId,
    required this.subject,
    required this.score,
    required this.examDate,
  });

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'student_id': studentId,
      'subject': subject,
      'score': score,
      'exam_date': examDate.millisecondsSinceEpoch,
    };
  }

  factory Score.fromMap(Map<String, dynamic> map) {
    return Score(
      id: map['id'] as int?,
      studentId: map['student_id'] as int,
      subject: map['subject'] as String,
      score: (map['score'] as num).toDouble(),
      examDate: DateTime.fromMillisecondsSinceEpoch(map['exam_date'] as int),
    );
  }
}


