class StudentPresenceItem {
  final String id;
  final String studentId;
  final String fullName;
  final double presencePercentage;
  final String status; // 'PRESENT', 'LATE', 'PARTIAL', 'ABSENT'
  final bool isOverridden;
  final String? overrideReason;

  StudentPresenceItem({
    required this.id,
    required this.studentId,
    required this.fullName,
    required this.presencePercentage,
    required this.status,
    this.isOverridden = false,
    this.overrideReason,
  });

  factory StudentPresenceItem.fromJson(Map<String, dynamic> json) {
    return StudentPresenceItem(
      id: json['id'] ?? '',
      studentId: json['student_id'] ?? '',
      fullName: json['full_name'] ?? '',
      presencePercentage: (json['presence_percentage'] is num)
          ? (json['presence_percentage'] as num).toDouble()
          : 0.0,
      status: json['status'] ?? 'ABSENT',
      isOverridden: json['is_overridden'] ?? false,
      overrideReason: json['override_reason'],
    );
  }
}

class SessionRadarModel {
  final String sessionId;
  final String sessionStatus;
  final int totalEnrolled;
  final int presentCount;
  final int lateCount;
  final int partialCount;
  final int absentCount;
  final List<StudentPresenceItem> roster;

  SessionRadarModel({
    required this.sessionId,
    required this.sessionStatus,
    required this.totalEnrolled,
    required this.presentCount,
    required this.lateCount,
    required this.partialCount,
    required this.absentCount,
    required this.roster,
  });

  factory SessionRadarModel.fromJson(Map<String, dynamic> json) {
    final counts = json['counts'] ?? {};
    final rawRoster = json['roster'] as List? ?? [];
    return SessionRadarModel(
      sessionId: json['session_id'] ?? '',
      sessionStatus: json['session_status'] ?? 'ACTIVE',
      totalEnrolled: json['total_enrolled'] ?? 0,
      presentCount: counts['present'] ?? 0,
      lateCount: counts['late'] ?? 0,
      partialCount: counts['partial'] ?? 0,
      absentCount: counts['absent'] ?? 0,
      roster: rawRoster.map((x) => StudentPresenceItem.fromJson(x)).toList(),
    );
  }
}
