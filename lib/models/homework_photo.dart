class HomeworkPhoto {
  final int? id;
  final int homeworkId;
  final String path;
  final DateTime createdAt;

  const HomeworkPhoto({this.id, required this.homeworkId, required this.path, required this.createdAt});

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'homework_id': homeworkId,
      'path': path,
      'created_at': createdAt.millisecondsSinceEpoch,
    };
  }

  factory HomeworkPhoto.fromMap(Map<String, dynamic> map) {
    return HomeworkPhoto(
      id: map['id'] as int?,
      homeworkId: map['homework_id'] as int,
      path: map['path'] as String,
      createdAt: DateTime.fromMillisecondsSinceEpoch(map['created_at'] as int),
    );
  }
}


