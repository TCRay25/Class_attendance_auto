import '../core/csv_parser.dart';
import '../models/domain.dart';

abstract class AppRepository {
  bool get isDemo;

  Future<AppUser?> restoreSession();
  Future<AppUser> login({required String identifier, required String password});
  Future<void> logout();

  Future<RegistrationOptions> registrationOptions();
  Future<RegistrationResult> registerStudent({
    required String fullName,
    required String studentId,
    required String departmentId,
    required String semesterId,
    required String sessionLabel,
    required String email,
    required String password,
  });
  Future<RegistrationResult> registerTeacher({
    required String fullName,
    required String teacherId,
    required String departmentId,
    required String email,
    required String password,
  });

  Future<DeviceStatus> bindDevice(
    DeviceProfile profile, {
    String? integrityToken,
  });

  Future<List<Course>> myCourses();
  Future<Course> createCourse({
    required String code,
    required String title,
    required String departmentId,
    required String semesterId,
    required String termId,
    required String section,
    required String room,
    required String schedule,
  });
  Future<List<ClassSession>> courseSessions(String courseId);
  Future<ClassSession> startSession(String courseId);
  Future<TokenBatch> fetchTokenBatch(String sessionId, {int count = 120});
  Future<LiveRoster> liveRoster(String sessionId);
  Future<void> manualMark({
    required String sessionId,
    required String studentId,
    required AttendanceStatus status,
    required String reason,
  });
  Future<void> rollCall({
    required String sessionId,
    required AttendanceStatus defaultStatus,
    Map<String, AttendanceStatus> exceptions = const {},
  });
  Future<ClassSession> closeSession(String sessionId);
  Future<AttendanceSheet> attendanceSheet(String courseId);

  Future<OpenSession?> openSession(String courseId);
  Future<PresentResult> markPresent({
    required String sessionId,
    required String token,
    required int rssi,
    required String deviceSignature,
    required String clientRequestId,
  });
  Future<CourseAttendanceSummary> studentCourseSummary(String courseId);

  Future<AppSettingsData> settings();
  Future<List<AppUser>> pendingUsers();
  Future<void> approveUser(String userId);
  Future<void> rejectUser(String userId);
  Future<CsvImportResult> importValidStudentIds({
    required String departmentId,
    required String semesterId,
    required List<ParsedStudentId> rows,
  });
  Future<PromotionPreview> previewPromotion({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  });
  Future<int> promoteStudents({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  });
  Future<List<DeviceRequest>> deviceRequests();
  Future<void> approveDevice(String deviceId);
  Future<void> revokeDevice(String deviceId);
  Future<List<AuditEntry>> auditLogs();
}
