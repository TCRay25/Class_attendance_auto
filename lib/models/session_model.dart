class SessionModel {
  final String id;
  final String courseId;
  final String teacherId;
  final String startTime;
  final String endTime;
  final int durationMinutes;
  final String status; // 'ACTIVE', 'CLOSED', 'CANCELLED'
  final String sessionSecret;

  SessionModel({
    required this.id,
    required this.courseId,
    required this.teacherId,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    required this.status,
    this.sessionSecret = '',
  });

  bool get isActive => status.toUpperCase() == 'ACTIVE';

  factory SessionModel.fromJson(Map<String, dynamic> json) {
    return SessionModel(
      id: json['id'] ?? '',
      courseId: json['course_id'] ?? '',
      teacherId: json['teacher_id'] ?? '',
      startTime: json['start_time'] ?? '',
      endTime: json['end_time'] ?? '',
      durationMinutes: json['duration_minutes'] ?? 40,
      status: json['status'] ?? 'ACTIVE',
      sessionSecret: json['session_secret'] ?? '',
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'course_id': courseId,
      'teacher_id': teacherId,
      'start_time': startTime,
      'end_time': endTime,
      'duration_minutes': durationMinutes,
      'status': status,
      'session_secret': sessionSecret,
    };
  }
}
