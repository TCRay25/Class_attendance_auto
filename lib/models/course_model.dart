class CourseModel {
  final String id;
  final String teacherId;
  final String code;
  final String title;
  final String section;
  final String semester;
  final String roomNumber;
  final String schedule;
  final int studentCount;
  final String teacherName;
  final Map<String, dynamic>? geofence;

  CourseModel({
    required this.id,
    required this.teacherId,
    required this.code,
    required this.title,
    required this.section,
    required this.semester,
    required this.roomNumber,
    required this.schedule,
    this.studentCount = 0,
    this.teacherName = '',
    this.geofence,
  });

  factory CourseModel.fromJson(Map<String, dynamic> json) {
    return CourseModel(
      id: json['id'] ?? '',
      teacherId: json['teacher_id'] ?? '',
      code: json['code'] ?? '',
      title: json['title'] ?? '',
      section: json['section'] ?? 'A',
      semester: json['semester'] ?? 'Fall 2026',
      roomNumber: json['room_number'] ?? 'Room 101',
      schedule: json['schedule'] ?? 'TBA',
      studentCount: json['student_count'] ?? 0,
      teacherName: json['teacher_name'] ?? '',
      geofence: json['geofence'] != null ? Map<String, dynamic>.from(json['geofence']) : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'teacher_id': teacherId,
      'code': code,
      'title': title,
      'section': section,
      'semester': semester,
      'room_number': roomNumber,
      'schedule': schedule,
      'student_count': studentCount,
      'teacher_name': teacherName,
      'geofence': geofence,
    };
  }
}
