class Student {
  final int? id;
  final String name;
  final String? className;

  const Student({this.id, required this.name, this.className});

  Student copyWith({int? id, String? name, String? className}) {
    return Student(
      id: id ?? this.id,
      name: name ?? this.name,
      className: className ?? this.className,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'class_name': className,
    };
  }

  factory Student.fromMap(Map<String, dynamic> map) {
    return Student(
      id: map['id'] as int?,
      name: map['name'] as String,
      className: map['class_name'] as String?,
    );
  }
}


