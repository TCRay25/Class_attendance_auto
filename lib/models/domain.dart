import 'dart:convert';

enum UserRole {
  admin,
  teacher,
  student;

  static UserRole parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'admin':
        return UserRole.admin;
      case 'teacher':
        return UserRole.teacher;
      default:
        return UserRole.student;
    }
  }

  String get value => name;
}

enum AccountStatus {
  pending,
  active,
  suspended,
  rejected;

  static AccountStatus parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'active':
        return AccountStatus.active;
      case 'suspended':
        return AccountStatus.suspended;
      case 'rejected':
        return AccountStatus.rejected;
      default:
        return AccountStatus.pending;
    }
  }

  String get value => name;
}

enum AttendanceStatus {
  present,
  late,
  absent,
  partial;

  static AttendanceStatus? parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'present':
        return AttendanceStatus.present;
      case 'late':
        return AttendanceStatus.late;
      case 'absent':
        return AttendanceStatus.absent;
      case 'partial':
        return AttendanceStatus.partial;
      default:
        return null;
    }
  }

  String get value => name;

  String get shortLabel {
    switch (this) {
      case AttendanceStatus.present:
        return 'P';
      case AttendanceStatus.late:
        return 'L';
      case AttendanceStatus.absent:
        return 'A';
      case AttendanceStatus.partial:
        return 'E';
    }
  }
}

enum DeviceStatus {
  none,
  pending,
  approved,
  rejected,
  revoked;

  static DeviceStatus parse(String? value) {
    switch (value?.toLowerCase()) {
      case 'pending':
        return DeviceStatus.pending;
      case 'approved':
        return DeviceStatus.approved;
      case 'rejected':
        return DeviceStatus.rejected;
      case 'revoked':
        return DeviceStatus.revoked;
      default:
        return DeviceStatus.none;
    }
  }

  String get value => name;
}

String _str(Object? value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

int _int(Object? value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse(value?.toString() ?? '') ?? fallback;
}

double _double(Object? value, [double fallback = 0]) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? fallback;
}

DateTime? _date(Object? value) {
  if (value is DateTime) return value;
  final raw = value?.toString();
  return raw == null ? null : DateTime.tryParse(raw)?.toLocal();
}

Map<String, dynamic> _map(Object? value) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return Map<String, dynamic>.from(value);
  return <String, dynamic>{};
}

class Department {
  const Department({required this.id, required this.name, required this.code});

  final String id;
  final String name;
  final String code;

  factory Department.fromJson(Map<String, dynamic> json) => Department(
    id: _str(json['id']),
    name: _str(json['name']),
    code: _str(json['code']),
  );
}

class Semester {
  const Semester({required this.id, required this.number, required this.name});

  final String id;
  final int number;
  final String name;

  factory Semester.fromJson(Map<String, dynamic> json) => Semester(
    id: _str(json['id']),
    number: _int(json['number']),
    name: _str(json['name'], 'Semester ${_int(json['number'])}'),
  );
}

class AcademicTerm {
  const AcademicTerm({required this.id, required this.name});

  final String id;
  final String name;

  factory AcademicTerm.fromJson(Map<String, dynamic> json) =>
      AcademicTerm(id: _str(json['id']), name: _str(json['name']));
}

class AppUser {
  const AppUser({
    required this.id,
    required this.role,
    required this.status,
    required this.fullName,
    this.fullNameBn = '',
    this.studentId = '',
    this.teacherId = '',
    this.departmentId = '',
    this.departmentName = '',
    this.semesterId = '',
    this.semesterName = '',
    this.sessionLabel = '',
    this.email = '',
    this.phone = '',
    this.deviceStatus = DeviceStatus.none,
  });

  final String id;
  final UserRole role;
  final AccountStatus status;
  final String fullName;
  final String fullNameBn;
  final String studentId;
  final String teacherId;
  final String departmentId;
  final String departmentName;
  final String semesterId;
  final String semesterName;
  final String sessionLabel;
  final String email;
  final String phone;
  final DeviceStatus deviceStatus;

  bool get isAdmin => role == UserRole.admin;
  bool get isTeacher => role == UserRole.teacher;
  bool get isStudent => role == UserRole.student;
  bool get isActive => status == AccountStatus.active;
  String get identifier => studentId.isNotEmpty ? studentId : teacherId;

  AppUser copyWith({
    AccountStatus? status,
    DeviceStatus? deviceStatus,
    String? semesterId,
    String? semesterName,
  }) {
    return AppUser(
      id: id,
      role: role,
      status: status ?? this.status,
      fullName: fullName,
      fullNameBn: fullNameBn,
      studentId: studentId,
      teacherId: teacherId,
      departmentId: departmentId,
      departmentName: departmentName,
      semesterId: semesterId ?? this.semesterId,
      semesterName: semesterName ?? this.semesterName,
      sessionLabel: sessionLabel,
      email: email,
      phone: phone,
      deviceStatus: deviceStatus ?? this.deviceStatus,
    );
  }

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final department = _map(json['departments']);
    final semester = _map(json['semesters']);
    final device = _map(json['devices']);
    return AppUser(
      id: _str(json['id']),
      role: UserRole.parse(_str(json['role'], 'student')),
      status: AccountStatus.parse(_str(json['status'], 'pending')),
      fullName: _str(json['full_name'], 'Unnamed user'),
      fullNameBn: _str(json['full_name_bn']),
      studentId: _str(json['student_id']),
      teacherId: _str(json['teacher_id']),
      departmentId: _str(json['department_id']),
      departmentName: _str(department['name']),
      semesterId: _str(json['current_semester_id']),
      semesterName: _str(semester['name']),
      sessionLabel: _str(json['session_label']),
      email: _str(json['email']),
      phone: _str(json['phone']),
      deviceStatus: DeviceStatus.parse(_str(device['status'])),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'role': role.value,
    'status': status.value,
    'full_name': fullName,
    'full_name_bn': fullNameBn,
    'student_id': studentId,
    'teacher_id': teacherId,
    'department_id': departmentId,
    'current_semester_id': semesterId,
    'session_label': sessionLabel,
    'email': email,
    'phone': phone,
  };
}

class Course {
  const Course({
    required this.id,
    required this.teacherId,
    required this.code,
    required this.title,
    required this.departmentId,
    required this.semesterId,
    required this.termId,
    required this.section,
    required this.room,
    required this.schedule,
    required this.studentCount,
    this.teacherName = '',
    this.departmentName = '',
    this.semesterName = '',
    this.termName = '',
  });

  final String id;
  final String teacherId;
  final String code;
  final String title;
  final String departmentId;
  final String semesterId;
  final String termId;
  final String section;
  final String room;
  final String schedule;
  final int studentCount;
  final String teacherName;
  final String departmentName;
  final String semesterName;
  final String termName;

  factory Course.fromJson(Map<String, dynamic> json) {
    final department = _map(json['departments']);
    final semester = _map(json['semesters']);
    final term = _map(json['academic_terms']);
    return Course(
      id: _str(json['id']),
      teacherId: _str(json['teacher_id']),
      code: _str(json['code']),
      title: _str(json['title']),
      departmentId: _str(json['department_id']),
      semesterId: _str(json['semester_id']),
      termId: _str(json['term_id']),
      section: _str(json['section'], 'A'),
      room: _str(json['room']),
      schedule: _str(json['schedule']),
      studentCount: _int(json['student_count']),
      teacherName: _str(_map(json['users'])['full_name']),
      departmentName: _str(department['name']),
      semesterName: _str(semester['name']),
      termName: _str(term['name']),
    );
  }
}

class ClassSession {
  const ClassSession({
    required this.id,
    required this.courseId,
    required this.teacherId,
    required this.shortId,
    required this.startsAt,
    this.endsAt,
    this.closedAt,
    required this.status,
    this.courseCode = '',
    this.courseTitle = '',
    this.ttlSeconds = 30,
    this.lateAfterMinutes = 10,
    this.rssiThreshold = -70,
    this.presentCount = 0,
    this.lateCount = 0,
    this.absentCount = 0,
    this.enrolledCount = 0,
  });

  final String id;
  final String courseId;
  final String teacherId;
  final int shortId;
  final DateTime startsAt;
  final DateTime? endsAt;
  final DateTime? closedAt;
  final String status;
  final String courseCode;
  final String courseTitle;
  final int ttlSeconds;
  final int lateAfterMinutes;
  final int rssiThreshold;
  final int presentCount;
  final int lateCount;
  final int absentCount;
  final int enrolledCount;

  bool get isOpen => status.toLowerCase() == 'open';

  factory ClassSession.fromJson(Map<String, dynamic> json) {
    final course = _map(json['courses']);
    return ClassSession(
      id: _str(json['id']),
      courseId: _str(json['course_id']),
      teacherId: _str(json['teacher_id']),
      shortId: _int(json['short_id']),
      startsAt: _date(json['starts_at']) ?? DateTime.now(),
      endsAt: _date(json['ends_at']),
      closedAt: _date(json['closed_at']),
      status: _str(json['status'], 'open'),
      courseCode: _str(course['code']),
      courseTitle: _str(course['title']),
      ttlSeconds: _int(json['token_ttl_seconds'], 30),
      lateAfterMinutes: _int(json['late_after_minutes'], 10),
      rssiThreshold: _int(json['rssi_threshold'], -70),
      presentCount: _int(json['present_count']),
      lateCount: _int(json['late_count']),
      absentCount: _int(json['absent_count']),
      enrolledCount: _int(json['enrolled_count']),
    );
  }
}

class AttendanceRecord {
  const AttendanceRecord({
    required this.id,
    required this.sessionId,
    required this.studentId,
    required this.status,
    required this.markedAt,
    this.studentName = '',
    this.studentCode = '',
    this.method = 'ble',
    this.rssi,
    this.isManual = false,
    this.overrideReason = '',
  });

  final String id;
  final String sessionId;
  final String studentId;
  final AttendanceStatus status;
  final DateTime markedAt;
  final String studentName;
  final String studentCode;
  final String method;
  final int? rssi;
  final bool isManual;
  final String overrideReason;

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    final user = _map(json['users']);
    return AttendanceRecord(
      id: _str(json['id']),
      sessionId: _str(json['session_id']),
      studentId: _str(json['student_id']),
      status:
          AttendanceStatus.parse(_str(json['status'])) ??
          AttendanceStatus.absent,
      markedAt: _date(json['marked_at']) ?? DateTime.now(),
      studentName: _str(user['full_name']),
      studentCode: _str(user['student_id']),
      method: _str(json['method'], 'ble'),
      rssi: json['rssi'] == null ? null : _int(json['rssi']),
      isManual: json['is_manual'] == true,
      overrideReason: _str(json['override_reason']),
    );
  }
}

class RosterEntry {
  const RosterEntry({
    required this.studentId,
    required this.studentCode,
    required this.name,
    this.status,
    this.markedAt,
    this.rssi,
    this.method = '',
  });

  final String studentId;
  final String studentCode;
  final String name;
  final AttendanceStatus? status;
  final DateTime? markedAt;
  final int? rssi;
  final String method;

  factory RosterEntry.fromJson(Map<String, dynamic> json) => RosterEntry(
    studentId: _str(json['student_id']),
    studentCode: _str(json['student_code']),
    name: _str(json['full_name']),
    status: AttendanceStatus.parse(_str(json['status'])),
    markedAt: _date(json['marked_at']),
    rssi: json['rssi'] == null ? null : _int(json['rssi']),
    method: _str(json['method']),
  );
}

class LiveRoster {
  const LiveRoster({
    required this.session,
    required this.entries,
    required this.presentCount,
    required this.lateCount,
    required this.absentCount,
  });

  final ClassSession session;
  final List<RosterEntry> entries;
  final int presentCount;
  final int lateCount;
  final int absentCount;

  int get markedCount => presentCount + lateCount;

  factory LiveRoster.fromJson(Map<String, dynamic> json) {
    final session = _map(json['session']);
    final entries = (json['entries'] as List? ?? const [])
        .map((item) => RosterEntry.fromJson(_map(item)))
        .toList();
    return LiveRoster(
      session: ClassSession.fromJson(session),
      entries: entries,
      presentCount: _int(json['present_count']),
      lateCount: _int(json['late_count']),
      absentCount: _int(json['absent_count']),
    );
  }
}

class SheetSession {
  const SheetSession({
    required this.id,
    required this.startsAt,
    required this.status,
    required this.shortId,
  });

  final String id;
  final DateTime startsAt;
  final String status;
  final int shortId;

  factory SheetSession.fromJson(Map<String, dynamic> json) => SheetSession(
    id: _str(json['id']),
    startsAt: _date(json['starts_at']) ?? DateTime.now(),
    status: _str(json['status'], 'open'),
    shortId: _int(json['short_id']),
  );
}

class SheetRow {
  const SheetRow({
    required this.studentId,
    required this.studentCode,
    required this.name,
    required this.statuses,
    required this.presentCount,
    required this.lateCount,
    required this.absentCount,
    required this.percentage,
    required this.atRisk,
  });

  final String studentId;
  final String studentCode;
  final String name;
  final Map<String, AttendanceStatus?> statuses;
  final int presentCount;
  final int lateCount;
  final int absentCount;
  final double percentage;
  final bool atRisk;

  factory SheetRow.fromJson(Map<String, dynamic> json) {
    final rawStatuses = _map(json['statuses']);
    final statuses = <String, AttendanceStatus?>{};
    rawStatuses.forEach((key, value) {
      statuses[key] = AttendanceStatus.parse(value?.toString());
    });
    return SheetRow(
      studentId: _str(json['student_id']),
      studentCode: _str(json['student_code']),
      name: _str(json['full_name']),
      statuses: statuses,
      presentCount: _int(json['present_count']),
      lateCount: _int(json['late_count']),
      absentCount: _int(json['absent_count']),
      percentage: _double(json['percentage']),
      atRisk: json['at_risk'] == true,
    );
  }
}

class AttendanceSheet {
  const AttendanceSheet({
    required this.course,
    required this.sessions,
    required this.rows,
    required this.threshold,
  });

  final Course course;
  final List<SheetSession> sessions;
  final List<SheetRow> rows;
  final int threshold;

  factory AttendanceSheet.fromJson(Map<String, dynamic> json) {
    return AttendanceSheet(
      course: Course.fromJson(_map(json['course'])),
      sessions: (json['sessions'] as List? ?? const [])
          .map((item) => SheetSession.fromJson(_map(item)))
          .toList(),
      rows: (json['rows'] as List? ?? const [])
          .map((item) => SheetRow.fromJson(_map(item)))
          .toList(),
      threshold: _int(json['threshold'], 75),
    );
  }
}

class OpenSession {
  const OpenSession({required this.session, required this.course});

  final ClassSession session;
  final Course course;

  factory OpenSession.fromJson(Map<String, dynamic> json) => OpenSession(
    session: ClassSession.fromJson(_map(json['session'])),
    course: Course.fromJson(_map(json['course'])),
  );
}

class TokenBatch {
  const TokenBatch({
    required this.sessionId,
    required this.shortId,
    required this.generatedAt,
    required this.ttlSeconds,
    required this.tokens,
  });

  final String sessionId;
  final int shortId;
  final DateTime generatedAt;
  final int ttlSeconds;
  final Map<int, String> tokens;

  factory TokenBatch.fromJson(Map<String, dynamic> json) {
    final rawTokens = _map(json['tokens']);
    final tokens = <int, String>{};
    rawTokens.forEach((key, value) {
      final step = int.tryParse(key);
      if (step != null) tokens[step] = value.toString();
    });
    return TokenBatch(
      sessionId: _str(json['session_id']),
      shortId: _int(json['short_id']),
      generatedAt: _date(json['generated_at']) ?? DateTime.now(),
      ttlSeconds: _int(json['ttl_seconds'], 30),
      tokens: tokens,
    );
  }
}

class PendingProof {
  const PendingProof({
    required this.id,
    required this.sessionId,
    required this.token,
    required this.rssi,
    required this.deviceSignature,
    required this.createdAt,
    this.attempts = 0,
    this.lastError = '',
  });

  final String id;
  final String sessionId;
  final String token;
  final int rssi;
  final String deviceSignature;
  final DateTime createdAt;
  final int attempts;
  final String lastError;

  PendingProof copyWith({int? attempts, String? lastError}) => PendingProof(
    id: id,
    sessionId: sessionId,
    token: token,
    rssi: rssi,
    deviceSignature: deviceSignature,
    createdAt: createdAt,
    attempts: attempts ?? this.attempts,
    lastError: lastError ?? this.lastError,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'session_id': sessionId,
    'token': token,
    'rssi': rssi,
    'device_signature': deviceSignature,
    'created_at': createdAt.toIso8601String(),
    'attempts': attempts,
    'last_error': lastError,
  };

  factory PendingProof.fromJson(Map<String, dynamic> json) => PendingProof(
    id: _str(json['id']),
    sessionId: _str(json['session_id']),
    token: _str(json['token']),
    rssi: _int(json['rssi']),
    deviceSignature: _str(json['device_signature']),
    createdAt: _date(json['created_at']) ?? DateTime.now(),
    attempts: _int(json['attempts']),
    lastError: _str(json['last_error']),
  );
}

class DeviceProfile {
  const DeviceProfile({
    required this.fingerprintHash,
    required this.platform,
    required this.model,
    required this.osVersion,
    required this.secret,
  });

  final String fingerprintHash;
  final String platform;
  final String model;
  final String osVersion;
  final String secret;

  Map<String, dynamic> toJson() => {
    'fingerprint_hash': fingerprintHash,
    'platform': platform,
    'model': model,
    'os_version': osVersion,
    'device_secret': secret,
  };
}

class RegistrationResult {
  const RegistrationResult({required this.status, required this.message});

  final AccountStatus status;
  final String message;

  factory RegistrationResult.fromJson(Map<String, dynamic> json) =>
      RegistrationResult(
        status: AccountStatus.parse(_str(json['status'])),
        message: _str(json['message']),
      );
}

class PresentResult {
  const PresentResult({
    required this.status,
    required this.message,
    this.duplicate = false,
    this.queued = false,
  });

  final AttendanceStatus status;
  final String message;
  final bool duplicate;
  final bool queued;

  factory PresentResult.fromJson(Map<String, dynamic> json) => PresentResult(
    status:
        AttendanceStatus.parse(_str(json['status'])) ?? AttendanceStatus.absent,
    message: _str(json['message']),
    duplicate: json['duplicate'] == true,
    queued: json['queued'] == true,
  );
}

class CsvImportResult {
  const CsvImportResult({
    required this.inserted,
    required this.updated,
    required this.skipped,
    required this.errors,
  });

  final int inserted;
  final int updated;
  final int skipped;
  final List<String> errors;

  factory CsvImportResult.fromJson(Map<String, dynamic> json) =>
      CsvImportResult(
        inserted: _int(json['inserted']),
        updated: _int(json['updated']),
        skipped: _int(json['skipped']),
        errors: (json['errors'] as List? ?? const [])
            .map((item) => item.toString())
            .toList(),
      );
}

class PromotionCandidate {
  const PromotionCandidate({
    required this.studentId,
    required this.name,
    required this.currentSemester,
  });

  final String studentId;
  final String name;
  final String currentSemester;

  factory PromotionCandidate.fromJson(Map<String, dynamic> json) =>
      PromotionCandidate(
        studentId: _str(json['student_id']),
        name: _str(json['full_name']),
        currentSemester: _str(json['current_semester']),
      );
}

class PromotionPreview {
  const PromotionPreview({required this.count, required this.items});

  final int count;
  final List<PromotionCandidate> items;

  factory PromotionPreview.fromJson(Map<String, dynamic> json) =>
      PromotionPreview(
        count: _int(json['count']),
        items: (json['items'] as List? ?? const [])
            .map((item) => PromotionCandidate.fromJson(_map(item)))
            .toList(),
      );
}

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.action,
    required this.actorName,
    required this.details,
    required this.createdAt,
  });

  final String id;
  final String action;
  final String actorName;
  final String details;
  final DateTime createdAt;

  factory AuditEntry.fromJson(Map<String, dynamic> json) {
    final actor = _map(json['users']);
    final details = json['details'];
    return AuditEntry(
      id: _str(json['id']),
      action: _str(json['action']),
      actorName: _str(actor['full_name'], 'System'),
      details: details is String ? details : jsonEncode(details ?? {}),
      createdAt: _date(json['created_at']) ?? DateTime.now(),
    );
  }
}

class DeviceRequest {
  const DeviceRequest({
    required this.id,
    required this.userId,
    required this.userName,
    required this.studentId,
    required this.fingerprintHash,
    required this.platform,
    required this.model,
    required this.status,
    required this.requestedAt,
  });

  final String id;
  final String userId;
  final String userName;
  final String studentId;
  final String fingerprintHash;
  final String platform;
  final String model;
  final String status;
  final DateTime requestedAt;

  factory DeviceRequest.fromJson(Map<String, dynamic> json) {
    final user = _map(json['users']);
    return DeviceRequest(
      id: _str(json['id']),
      userId: _str(json['user_id']),
      userName: _str(user['full_name']),
      studentId: _str(user['student_id']),
      fingerprintHash: _str(json['fingerprint_hash']),
      platform: _str(json['platform']),
      model: _str(json['model']),
      status: _str(json['status']),
      requestedAt: _date(json['requested_at']) ?? DateTime.now(),
    );
  }
}

class AppSettingsData {
  const AppSettingsData({
    required this.attendanceThreshold,
    required this.lateAfterMinutes,
    required this.tokenTtlSeconds,
    required this.offlineGraceSeconds,
    required this.rssiThreshold,
  });

  final int attendanceThreshold;
  final int lateAfterMinutes;
  final int tokenTtlSeconds;
  final int offlineGraceSeconds;
  final int rssiThreshold;

  factory AppSettingsData.fromJson(Map<String, dynamic> json) =>
      AppSettingsData(
        attendanceThreshold: _int(json['attendance_threshold'], 75),
        lateAfterMinutes: _int(json['late_after_minutes'], 10),
        tokenTtlSeconds: _int(json['token_ttl_seconds'], 30),
        offlineGraceSeconds: _int(json['offline_grace_seconds'], 300),
        rssiThreshold: _int(json['rssi_threshold'], -70),
      );
}

class RegistrationOptions {
  const RegistrationOptions({
    required this.departments,
    required this.semesters,
    required this.terms,
  });

  final List<Department> departments;
  final List<Semester> semesters;
  final List<AcademicTerm> terms;
}

class StudentSessionStatus {
  const StudentSessionStatus({
    required this.sessionId,
    required this.startsAt,
    required this.status,
  });

  final String sessionId;
  final DateTime startsAt;
  final AttendanceStatus? status;

  factory StudentSessionStatus.fromJson(Map<String, dynamic> json) =>
      StudentSessionStatus(
        sessionId: _str(json['session_id']),
        startsAt: _date(json['starts_at']) ?? DateTime.now(),
        status: AttendanceStatus.parse(_str(json['status'])),
      );
}

class CourseAttendanceSummary {
  const CourseAttendanceSummary({
    required this.course,
    required this.totalSessions,
    required this.presentCount,
    required this.lateCount,
    required this.absentCount,
    required this.percentage,
    required this.threshold,
    required this.sessions,
  });

  final Course course;
  final int totalSessions;
  final int presentCount;
  final int lateCount;
  final int absentCount;
  final double percentage;
  final int threshold;
  final List<StudentSessionStatus> sessions;

  bool get atRisk => percentage < threshold;

  factory CourseAttendanceSummary.fromJson(Map<String, dynamic> json) {
    return CourseAttendanceSummary(
      course: Course.fromJson(_map(json['course'])),
      totalSessions: _int(json['total_sessions']),
      presentCount: _int(json['present_count']),
      lateCount: _int(json['late_count']),
      absentCount: _int(json['absent_count']),
      percentage: _double(json['percentage']),
      threshold: _int(json['threshold'], 75),
      sessions: (json['sessions'] as List? ?? const [])
          .map((item) => StudentSessionStatus.fromJson(_map(item)))
          .toList(),
    );
  }
}

extension CourseCopy on Course {
  Course withStudentCount(int count) => Course(
    id: id,
    teacherId: teacherId,
    code: code,
    title: title,
    departmentId: departmentId,
    semesterId: semesterId,
    termId: termId,
    section: section,
    room: room,
    schedule: schedule,
    studentCount: count,
    teacherName: teacherName,
    departmentName: departmentName,
    semesterName: semesterName,
    termName: termName,
  );
}

extension SessionCopy on ClassSession {
  ClassSession withStatus(String value, {DateTime? closedAt}) => ClassSession(
    id: id,
    courseId: courseId,
    teacherId: teacherId,
    shortId: shortId,
    startsAt: startsAt,
    endsAt: endsAt,
    closedAt: closedAt ?? this.closedAt,
    status: value,
    courseCode: courseCode,
    courseTitle: courseTitle,
    ttlSeconds: ttlSeconds,
    lateAfterMinutes: lateAfterMinutes,
    rssiThreshold: rssiThreshold,
    presentCount: presentCount,
    lateCount: lateCount,
    absentCount: absentCount,
    enrolledCount: enrolledCount,
  );
}
