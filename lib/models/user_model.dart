class UserModel {
  final String id;
  final String email;
  final String fullName;
  final String role; // 'TEACHER', 'STUDENT', 'ADMIN'
  final String studentTeacherId;
  final Map<String, dynamic>? boundDevice;

  UserModel({
    required this.id,
    required this.email,
    required this.fullName,
    required this.role,
    required this.studentTeacherId,
    this.boundDevice,
  });

  bool get isTeacher => role.toUpperCase() == 'TEACHER';
  bool get isStudent => role.toUpperCase() == 'STUDENT';
  bool get isAdmin => role.toUpperCase() == 'ADMIN';
  bool get hasBoundDevice => boundDevice != null && boundDevice!['device_uuid'] != null;

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json['id'] ?? '',
      email: json['email'] ?? '',
      fullName: json['full_name'] ?? '',
      role: json['role'] ?? 'STUDENT',
      studentTeacherId: json['student_teacher_id'] ?? '',
      boundDevice: json['bound_device'] != null ? Map<String, dynamic>.from(json['bound_device']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'email': email,
      'full_name': fullName,
      'role': role,
      'student_teacher_id': studentTeacherId,
      'bound_device': boundDevice,
    };
  }
}
