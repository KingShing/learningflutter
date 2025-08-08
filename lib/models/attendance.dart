enum AttendanceStatus { present, absent, late, excused }

class Attendance {
  final int? id;
  final int studentId;
  final DateTime date;
  final AttendanceStatus status;

  const Attendance({this.id, required this.studentId, required this.date, required this.status});

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'student_id': studentId,
      'date': DateTime(date.year, date.month, date.day).millisecondsSinceEpoch,
      'status': status.index,
    };
  }

  factory Attendance.fromMap(Map<String, dynamic> map) {
    return Attendance(
      id: map['id'] as int?,
      studentId: map['student_id'] as int,
      date: DateTime.fromMillisecondsSinceEpoch(map['date'] as int),
      status: AttendanceStatus.values[map['status'] as int],
    );
  }
}


