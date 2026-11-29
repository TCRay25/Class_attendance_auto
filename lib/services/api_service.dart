import 'dart:async';
import 'dart:convert';
import 'dart:io';
import '../models/user_model.dart';
import '../models/course_model.dart';
import '../models/session_model.dart';
import '../models/attendance_model.dart';
import '../models/challenge_model.dart';
import '../models/offline_record_model.dart';
import 'geofence_service.dart';

class ApiService {
  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;
  ApiService._internal();

  String baseUrl = 'http://127.0.0.1:3000';
  String? authToken;
  UserModel? currentUser;

  // Local fallback storage for standalone demo mode
  final List<CourseModel> _mockCourses = [
    CourseModel(
      id: 'course-cse-3101',
      teacherId: 'user-teacher-001',
      code: 'CSE-3101',
      title: 'Operating Systems & System Programming',
      section: 'A',
      semester: '5th Semester (Fall 2026)',
      roomNumber: 'Room 402, Academic Building 1',
      schedule: 'Sun/Tue 10:00 AM - 11:30 AM',
      studentCount: 3,
      teacherName: 'Dr. Anisur Rahman',
      geofence: {
        'latitude': GeofenceService.defaultLat,
        'longitude': GeofenceService.defaultLon,
        'radius_meters': GeofenceService.defaultRadiusMeters,
      },
    ),
    CourseModel(
      id: 'course-cse-3102',
      teacherId: 'user-teacher-001',
      code: 'CSE-3102',
      title: 'Database Systems & Cloud Architecture',
      section: 'B',
      semester: '5th Semester (Fall 2026)',
      roomNumber: 'Lab 2, Central Computer Center',
      schedule: 'Mon/Wed 02:00 PM - 03:30 PM',
      studentCount: 3,
      teacherName: 'Dr. Anisur Rahman',
      geofence: {
        'latitude': GeofenceService.defaultLat,
        'longitude': GeofenceService.defaultLon,
        'radius_meters': GeofenceService.defaultRadiusMeters,
      },
    ),
  ];

  SessionModel? _activeMockSession;
  final List<StudentPresenceItem> _mockRoster = [
    StudentPresenceItem(
      id: 'user-student-001',
      studentId: '202101',
      fullName: 'Shakil Ahmed',
      presencePercentage: 0.0,
      status: 'ABSENT',
    ),
    StudentPresenceItem(
      id: 'user-student-002',
      studentId: '202102',
      fullName: 'Fatema Akter',
      presencePercentage: 0.0,
      status: 'ABSENT',
    ),
    StudentPresenceItem(
      id: 'user-student-003',
      studentId: '202103',
      fullName: 'Tanvir Hasan',
      presencePercentage: 0.0,
      status: 'ABSENT',
    ),
  ];

  // Helper HTTP POST/GET via HttpClient with fallback
  Future<Map<String, dynamic>> _post(String endpoint, Map<String, dynamic> body) async {
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 3);
      final request = await client.postUrl(Uri.parse('$baseUrl$endpoint'));
      request.headers.set('Content-Type', 'application/json');
      if (authToken != null) {
        request.headers.set('Authorization', 'Bearer $authToken');
      }
      request.write(jsonEncode(body));
      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();
      client.close();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return jsonDecode(responseBody) as Map<String, dynamic>;
      } else {
        final err = jsonDecode(responseBody);
        throw Exception(err['error'] ?? err['message'] ?? 'Request failed');
      }
    } catch (e) {
      // Return simulated responses when backend is offline
      return _simulatePost(endpoint, body);
    }
  }

  Future<Map<String, dynamic>> _get(String endpoint) async {
    try {
      final client = HttpClient();
      client.connectionTimeout = const Duration(seconds: 3);
      final request = await client.getUrl(Uri.parse('$baseUrl$endpoint'));
      if (authToken != null) {
        request.headers.set('Authorization', 'Bearer $authToken');
      }
      final response = await request.close();
      final responseBody = await response.transform(utf8.decoder).join();
      client.close();

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return jsonDecode(responseBody) as Map<String, dynamic>;
      } else {
        final err = jsonDecode(responseBody);
        throw Exception(err['error'] ?? err['message'] ?? 'Request failed');
      }
    } catch (e) {
      return _simulateGet(endpoint);
    }
  }

  // Fallback simulator for offline or standalone demo
  Map<String, dynamic> _simulatePost(String endpoint, Map<String, dynamic> body) {
    if (endpoint == '/api/v1/auth/login') {
      final email = (body['email'] ?? '').toString().toLowerCase();
      if (email.contains('teacher')) {
        currentUser = UserModel(
          id: 'user-teacher-001',
          email: 'teacher@gstu.edu.bd',
          fullName: 'Dr. Anisur Rahman',
          role: 'TEACHER',
          studentTeacherId: 'T-101',
        );
      } else {
        currentUser = UserModel(
          id: 'user-student-001',
          email: 'student1@gstu.edu.bd',
          fullName: 'Shakil Ahmed',
          role: 'STUDENT',
          studentTeacherId: '202101',
          boundDevice: {
            'device_uuid': 'gstu-phone-uuid-001',
            'platform': 'ANDROID',
            'bound_at': DateTime.now().toIso8601String(),
          },
        );
      }
      authToken = 'mock_jwt_token_${currentUser!.id}';
      return {'token': authToken, 'user': currentUser!.toJson()};
    }

    if (endpoint == '/api/v1/sessions/start') {
      final courseId = body['course_id'] ?? 'course-cse-3101';
      final duration = body['duration_minutes'] ?? 40;
      final startTime = DateTime.now();
      final endTime = startTime.add(Duration(minutes: duration));

      _activeMockSession = SessionModel(
        id: 'sess-${DateTime.now().millisecondsSinceEpoch}',
        courseId: courseId,
        teacherId: currentUser?.id ?? 'user-teacher-001',
        startTime: startTime.toIso8601String(),
        endTime: endTime.toIso8601String(),
        durationMinutes: duration,
        status: 'ACTIVE',
        sessionSecret: 'mock_session_secret_key',
      );
      return {'message': 'Session started', 'session': _activeMockSession!.toJson()};
    }

    if (endpoint == '/api/v1/attendance/check-in') {
      final studentId = currentUser?.id ?? 'user-student-001';
      final idx = _mockRoster.indexWhere((s) => s.id == studentId);
      if (idx != -1) {
        _mockRoster[idx] = StudentPresenceItem(
          id: _mockRoster[idx].id,
          studentId: _mockRoster[idx].studentId,
          fullName: _mockRoster[idx].fullName,
          presencePercentage: 100.0,
          status: 'PRESENT',
        );
      }
      return {
        'success': true,
        'code': 'VERIFIED',
        'message': 'Attendance registered successfully.',
        'summary': {
          'final_status': 'PRESENT',
          'presence_percentage': 100.0,
        }
      };
    }

    if (endpoint == '/api/v1/attendance/override') {
      final studentId = body['student_id'];
      final newStatus = body['new_status'] ?? 'PRESENT';
      final reason = body['reason'] ?? 'Manual override';
      final idx = _mockRoster.indexWhere((s) => s.id == studentId);
      if (idx != -1) {
        _mockRoster[idx] = StudentPresenceItem(
          id: _mockRoster[idx].id,
          studentId: _mockRoster[idx].studentId,
          fullName: _mockRoster[idx].fullName,
          presencePercentage: newStatus == 'PRESENT' ? 100.0 : 0.0,
          status: newStatus,
          isOverridden: true,
          overrideReason: reason,
        );
      }
      return {'success': true, 'message': 'Status updated'};
    }

    return {'success': true};
  }

  Map<String, dynamic> _simulateGet(String endpoint) {
    if (endpoint == '/api/v1/courses') {
      return {'courses': _mockCourses.map((c) => c.toJson()).toList()};
    }

    if (endpoint.contains('/challenge')) {
      final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
      final remaining = 10 - (nowSec % 10);
      final counter = nowSec ~/ 10;
      final code = (300000 + (counter % 700000)).toString();
      return {
        'session_id': _activeMockSession?.id ?? 'sess-mock',
        'challenge': {
          'counter': counter,
          'fullToken': 'mock_token_$counter',
          'shortCode': code,
          'windowSeconds': 10,
          'expiresInSeconds': remaining,
        }
      };
    }

    if (endpoint.contains('/radar')) {
      final present = _mockRoster.where((s) => s.status == 'PRESENT').length;
      final late = _mockRoster.where((s) => s.status == 'LATE').length;
      final partial = _mockRoster.where((s) => s.status == 'PARTIAL').length;
      final absent = _mockRoster.where((s) => s.status == 'ABSENT').length;

      return {
        'session_id': _activeMockSession?.id ?? 'sess-mock',
        'session_status': _activeMockSession?.status ?? 'ACTIVE',
        'total_enrolled': _mockRoster.length,
        'counts': {
          'present': present,
          'late': late,
          'partial': partial,
          'absent': absent,
        },
        'roster': _mockRoster
            .map((s) => {
                  'id': s.id,
                  'student_id': s.studentId,
                  'full_name': s.fullName,
                  'presence_percentage': s.presencePercentage,
                  'status': s.status,
                  'is_overridden': s.isOverridden,
                  'override_reason': s.overrideReason,
                })
            .toList()
      };
    }

    return {'success': true};
  }

  // Public Methods
  Future<UserModel> login(String email, String password) async {
    final res = await _post('/api/v1/auth/login', {'email': email, 'password': password});
    authToken = res['token'];
    currentUser = UserModel.fromJson(res['user']);
    return currentUser!;
  }

  Future<void> bindDevice(String deviceUuid, String platform) async {
    await _post('/api/v1/auth/devices/bind', {
      'device_uuid': deviceUuid,
      'platform': platform,
    });
    if (currentUser != null) {
      currentUser = UserModel(
        id: currentUser!.id,
        email: currentUser!.email,
        fullName: currentUser!.fullName,
        role: currentUser!.role,
        studentTeacherId: currentUser!.studentTeacherId,
        boundDevice: {
          'device_uuid': deviceUuid,
          'platform': platform,
          'bound_at': DateTime.now().toIso8601String(),
        },
      );
    }
  }

  Future<List<CourseModel>> getCourses() async {
    final res = await _get('/api/v1/courses');
    final list = res['courses'] as List? ?? [];
    return list.map((x) => CourseModel.fromJson(x)).toList();
  }

  Future<CourseModel> createCourse({
    required String code,
    required String title,
    required String section,
    required String roomNumber,
    required String schedule,
  }) async {
    final res = await _post('/api/v1/courses', {
      'code': code,
      'title': title,
      'section': section,
      'room_number': roomNumber,
      'schedule': schedule,
    });
    final course = CourseModel.fromJson(res['course']);
    _mockCourses.add(course);
    return course;
  }

  Future<SessionModel> startSession(String courseId, int durationMinutes) async {
    final res = await _post('/api/v1/sessions/start', {
      'course_id': courseId,
      'duration_minutes': durationMinutes,
    });
    final sess = SessionModel.fromJson(res['session']);
    _activeMockSession = sess;
    return sess;
  }

  Future<ChallengeModel> getSessionChallenge(String sessionId) async {
    final res = await _get('/api/v1/sessions/$sessionId/challenge');
    return ChallengeModel.fromJson(res['challenge']);
  }

  Future<SessionRadarModel> getSessionRadar(String sessionId) async {
    final res = await _get('/api/v1/sessions/$sessionId/radar');
    return SessionRadarModel.fromJson(res);
  }

  Future<void> endSession(String sessionId) async {
    await _post('/api/v1/sessions/$sessionId/end', {});
    if (_activeMockSession != null && _activeMockSession!.id == sessionId) {
      _activeMockSession = null;
    }
  }

  Future<Map<String, dynamic>> checkIn({
    required String sessionId,
    required String deviceUuid,
    required String tokenOrShortCode,
    required Map<String, dynamic> gps,
  }) async {
    return await _post('/api/v1/attendance/check-in', {
      'session_id': sessionId,
      'device_uuid': deviceUuid,
      'token_or_short_code': tokenOrShortCode,
      'gps': gps,
      'client_timestamp_ms': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> manualOverride({
    required String sessionId,
    required String studentId,
    required String newStatus,
    required String reason,
  }) async {
    await _post('/api/v1/attendance/override', {
      'session_id': sessionId,
      'student_id': studentId,
      'new_status': newStatus,
      'reason': reason,
    });
  }

  Future<void> syncOfflineBatch(String deviceUuid, List<OfflineRecordModel> records) async {
    final items = records.map((r) => r.toJson()).toList();
    await _post('/api/v1/attendance/offline-sync', {
      'device_uuid': deviceUuid,
      'items': items,
    });
  }
}
