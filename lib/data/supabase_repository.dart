import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../core/app_exception.dart';
import '../core/csv_parser.dart';
import '../models/domain.dart';
import 'app_repository.dart';

class SupabaseRepository implements AppRepository {
  SupabaseRepository(this._client);

  final SupabaseClient _client;

  @override
  bool get isDemo => false;

  Map<String, dynamic> _map(Object? value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const AppException('Unexpected server response.');
  }

  List<Map<String, dynamic>> _list(Object? value) {
    if (value is List) {
      return value.map((item) => _map(item)).toList();
    }
    if (value == null) return const [];
    return [_map(value)];
  }

  AppException _wrap(Object error) {
    if (error is AppException) return error;
    if (error is AuthException) return AppException(error.message);
    if (error is PostgrestException) {
      return AppException(error.message, code: error.code ?? '');
    }
    if (error is FunctionException) {
      return AppException(
        error.details?.toString() ?? 'Server function failed.',
      );
    }
    return AppException(error.toString());
  }

  Future<AppUser> _profile() async {
    final result = await _client.rpc('get_my_profile');
    if (result == null) {
      throw const AppException('Profile not found. Contact an administrator.');
    }
    return AppUser.fromJson(_map(result));
  }

  @override
  Future<AppUser?> restoreSession() async {
    if (_client.auth.currentUser == null) return null;
    try {
      final user = await _profile();
      if (user.status != AccountStatus.active) return null;
      return user;
    } catch (_) {
      return null;
    }
  }

  Future<AppUser> _signIn(String email, String password) async {
    await _client.auth.signInWithPassword(email: email, password: password);
    final user = await _profile();
    if (user.status != AccountStatus.active) {
      await _client.auth.signOut();
      throw AppException(
        user.status == AccountStatus.pending
            ? 'Your account is awaiting admin approval.'
            : 'This account is not active.',
      );
    }
    return user;
  }

  @override
  Future<AppUser> login({
    required String identifier,
    required String password,
  }) async {
    final trimmed = identifier.trim();
    try {
      if (trimmed.contains('@')) {
        return await _signIn(trimmed, password);
      }
      try {
        return await _signIn('$trimmed@students.gstu.internal', password);
      } on AuthException {
        return await _signIn('$trimmed@teachers.gstu.internal', password);
      }
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> logout() async {
    await _client.auth.signOut();
  }

  @override
  Future<RegistrationOptions> registrationOptions() async {
    try {
      final results = await Future.wait([
        _client.from('departments').select().order('name'),
        _client.from('semesters').select().order('number'),
        _client.from('academic_terms').select().order('name'),
      ]);
      return RegistrationOptions(
        departments: _list(results[0]).map(Department.fromJson).toList(),
        semesters: _list(results[1]).map(Semester.fromJson).toList(),
        terms: _list(results[2]).map(AcademicTerm.fromJson).toList(),
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  Future<RegistrationResult> _register({
    required String email,
    required String password,
    required String rpc,
    required Map<String, dynamic> params,
  }) async {
    final response = await _client.auth.signUp(
      email: email,
      password: password,
    );
    if (response.session == null) {
      throw const AppException(
        'Account created, but email confirmation is enabled. '
        'Ask the administrator to confirm the account.',
      );
    }
    try {
      final result = await _client.rpc(rpc, params: params);
      return RegistrationResult.fromJson(_map(result));
    } catch (error) {
      await _client.auth.signOut();
      rethrow;
    }
  }

  @override
  Future<RegistrationResult> registerStudent({
    required String fullName,
    required String studentId,
    required String departmentId,
    required String semesterId,
    required String sessionLabel,
    required String email,
    required String password,
  }) async {
    try {
      return await _register(
        email: '$studentId@students.gstu.internal',
        password: password,
        rpc: 'register_student',
        params: {
          'p_full_name': fullName,
          'p_student_id': studentId,
          'p_department_id': departmentId,
          'p_semester_id': semesterId,
          'p_session_label': sessionLabel,
          'p_contact_email': email,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<RegistrationResult> registerTeacher({
    required String fullName,
    required String teacherId,
    required String departmentId,
    required String email,
    required String password,
  }) async {
    try {
      return await _register(
        email: email,
        password: password,
        rpc: 'register_teacher',
        params: {
          'p_full_name': fullName,
          'p_teacher_id': teacherId,
          'p_department_id': departmentId,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<DeviceStatus> bindDevice(
    DeviceProfile profile, {
    String? integrityToken,
  }) async {
    try {
      if (AppConfig.hasPlayIntegrity && integrityToken != null) {
        final response = await _client.functions.invoke(
          'verify-integrity',
          body: {...profile.toJson(), 'integrity_token': integrityToken},
        );
        final data = _map(response.data);
        return DeviceStatus.parse(data['status']?.toString());
      }
      final result = await _client.rpc('bind_device', params: profile.toJson());
      final data = _map(result);
      return DeviceStatus.parse(data['status']?.toString());
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<Course>> myCourses() async {
    try {
      final result = await _client
          .from('courses')
          .select(
            '*, departments(name), semesters(name), academic_terms(name), '
            'users(full_name)',
          )
          .order('code');
      return _list(result).map(Course.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<Course> createCourse({
    required String code,
    required String title,
    required String departmentId,
    required String semesterId,
    required String termId,
    required String section,
    required String room,
    required String schedule,
  }) async {
    try {
      final result = await _client.rpc(
        'create_course',
        params: {
          'p_code': code,
          'p_title': title,
          'p_department_id': departmentId,
          'p_semester_id': semesterId,
          'p_term_id': termId,
          'p_section': section,
          'p_room': room,
          'p_schedule': schedule,
        },
      );
      return Course.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<ClassSession>> courseSessions(String courseId) async {
    try {
      final result = await _client
          .from('class_sessions')
          .select('*, courses(code, title)')
          .eq('course_id', courseId)
          .order('starts_at', ascending: false);
      return _list(result).map(ClassSession.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<ClassSession> startSession(String courseId) async {
    try {
      final result = await _client.rpc(
        'start_session',
        params: {'p_course_id': courseId},
      );
      return ClassSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<TokenBatch> fetchTokenBatch(
    String sessionId, {
    int count = 120,
  }) async {
    try {
      final result = await _client.rpc(
        'fetch_token_batch',
        params: {'p_session_id': sessionId, 'p_count': count},
      );
      return TokenBatch.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<LiveRoster> liveRoster(String sessionId) async {
    try {
      final result = await _client.rpc(
        'get_live_roster',
        params: {'p_session_id': sessionId},
      );
      return LiveRoster.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> manualMark({
    required String sessionId,
    required String studentId,
    required AttendanceStatus status,
    required String reason,
  }) async {
    try {
      await _client.rpc(
        'manual_attendance',
        params: {
          'p_session_id': sessionId,
          'p_student_id': studentId,
          'p_status': status.value,
          'p_reason': reason,
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> rollCall({
    required String sessionId,
    required AttendanceStatus defaultStatus,
    Map<String, AttendanceStatus> exceptions = const {},
  }) async {
    try {
      await _client.rpc(
        'roll_call',
        params: {
          'p_session_id': sessionId,
          'p_default_status': defaultStatus.value,
          'p_exceptions': exceptions.map(
            (key, value) => MapEntry(key, value.value),
          ),
        },
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<ClassSession> closeSession(String sessionId) async {
    try {
      final result = await _client.rpc(
        'close_session',
        params: {'p_session_id': sessionId},
      );
      return ClassSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AttendanceSheet> attendanceSheet(String courseId) async {
    try {
      final result = await _client.rpc(
        'get_attendance_sheet',
        params: {'p_course_id': courseId},
      );
      return AttendanceSheet.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<OpenSession?> openSession(String courseId) async {
    try {
      final result = await _client.rpc(
        'get_open_session',
        params: {'p_course_id': courseId},
      );
      if (result == null) return null;
      return OpenSession.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<PresentResult> markPresent({
    required String sessionId,
    required String token,
    required int rssi,
    required String deviceSignature,
    required String clientRequestId,
  }) async {
    try {
      final result = await _client.rpc(
        'mark_present_ble',
        params: {
          'p_session_id': sessionId,
          'p_token': token,
          'p_rssi': rssi,
          'p_device_signature': deviceSignature,
          'p_client_request_id': clientRequestId,
        },
      );
      return PresentResult.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<CourseAttendanceSummary> studentCourseSummary(String courseId) async {
    try {
      final result = await _client.rpc(
        'get_student_course_summary',
        params: {'p_course_id': courseId},
      );
      return CourseAttendanceSummary.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<AppSettingsData> settings() async {
    try {
      final result = await _client
          .from('settings')
          .select()
          .eq('id', 1)
          .maybeSingle();
      if (result == null) {
        return const AppSettingsData(
          attendanceThreshold: 75,
          lateAfterMinutes: 10,
          tokenTtlSeconds: 30,
          offlineGraceSeconds: 300,
          rssiThreshold: -70,
        );
      }
      return AppSettingsData.fromJson(result);
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<AppUser>> pendingUsers() async {
    try {
      final result = await _client
          .from('users')
          .select('*, departments(name), semesters(name)')
          .eq('status', 'pending')
          .order('full_name');
      return _list(result).map(AppUser.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> approveUser(String userId) async {
    try {
      await _client.rpc('admin_approve_user', params: {'p_user_id': userId});
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> rejectUser(String userId) async {
    try {
      await _client.rpc('admin_reject_user', params: {'p_user_id': userId});
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<CsvImportResult> importValidStudentIds({
    required String departmentId,
    required String semesterId,
    required List<ParsedStudentId> rows,
  }) async {
    try {
      var inserted = 0;
      var updated = 0;
      var skipped = 0;
      final errors = <String>[];
      const chunkSize = 500;
      for (var start = 0; start < rows.length; start += chunkSize) {
        final end = (start + chunkSize).clamp(0, rows.length).toInt();
        final chunk = rows.sublist(start, end);
        final result = await _client.rpc(
          'admin_import_valid_ids',
          params: {
            'p_department_id': departmentId,
            'p_semester_id': semesterId,
            'p_rows': chunk
                .map(
                  (row) => {
                    'student_id': row.studentId,
                    'full_name': row.fullName,
                    'session_label': row.sessionLabel,
                  },
                )
                .toList(),
          },
        );
        final data = _map(result);
        inserted += (data['inserted'] as num?)?.toInt() ?? 0;
        updated += (data['updated'] as num?)?.toInt() ?? 0;
        skipped += (data['skipped'] as num?)?.toInt() ?? 0;
        errors.addAll(
          (data['errors'] as List? ?? const []).map((e) => e.toString()),
        );
      }
      return CsvImportResult(
        inserted: inserted,
        updated: updated,
        skipped: skipped,
        errors: errors,
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<PromotionPreview> previewPromotion({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  }) async {
    try {
      final result = await _client.rpc(
        'admin_preview_promotion',
        params: {
          'p_department_id': departmentId,
          'p_from_semester_id': fromSemesterId,
          'p_to_semester_id': toSemesterId,
        },
      );
      return PromotionPreview.fromJson(_map(result));
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<int> promoteStudents({
    required String departmentId,
    required String fromSemesterId,
    required String toSemesterId,
  }) async {
    try {
      final result = await _client.rpc(
        'admin_promote_students',
        params: {
          'p_department_id': departmentId,
          'p_from_semester_id': fromSemesterId,
          'p_to_semester_id': toSemesterId,
        },
      );
      if (result is num) return result.toInt();
      if (result is Map) {
        return (result['count'] as num?)?.toInt() ?? 0;
      }
      return 0;
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<DeviceRequest>> deviceRequests() async {
    try {
      final result = await _client.rpc('admin_device_requests');
      return _list(result).map(DeviceRequest.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> approveDevice(String deviceId) async {
    try {
      await _client.rpc(
        'admin_approve_device',
        params: {'p_device_id': deviceId},
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<void> revokeDevice(String deviceId) async {
    try {
      await _client.rpc(
        'admin_revoke_device',
        params: {'p_device_id': deviceId},
      );
    } catch (error) {
      throw _wrap(error);
    }
  }

  @override
  Future<List<AuditEntry>> auditLogs() async {
    try {
      final result = await _client
          .from('audit_logs')
          .select('*, users(full_name)')
          .order('created_at', ascending: false)
          .limit(200);
      return _list(result).map(AuditEntry.fromJson).toList();
    } catch (error) {
      throw _wrap(error);
    }
  }
}
