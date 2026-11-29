import 'dart:io';
import '../lib/localization/app_localizations.dart';
import '../lib/services/geofence_service.dart';
import '../lib/services/offline_sync_service.dart';
import '../lib/models/offline_record_model.dart';
import '../lib/models/user_model.dart';
import '../lib/models/course_model.dart';
import '../lib/models/session_model.dart';
import '../lib/models/challenge_model.dart';
import '../lib/services/api_service.dart';

void main() async {
  stdout.writeln('------------------------------------------------------------');
  stdout.writeln('  GSTU SMART ATTENDANCE - DART TEST SUITE');
  stdout.writeln('------------------------------------------------------------');

  int passed = 0;
  int failed = 0;

  void test(String name, void Function() fn) {
    try {
      fn();
      passed++;
      stdout.writeln('  [PASS] $name');
    } catch (e, stack) {
      failed++;
      stdout.writeln('  [FAIL] $name: $e\n$stack');
    }
  }

  Future<void> asyncTest(String name, Future<void> Function() fn) async {
    try {
      await fn();
      passed++;
      stdout.writeln('  [PASS] $name');
    } catch (e, stack) {
      failed++;
      stdout.writeln('  [FAIL] $name: $e\n$stack');
    }
  }

  // 1. Localization
  test('Localization: English translations', () {
    AppLocalizations.currentLanguage = AppLanguage.en;
    assert(AppLocalizations.tr('app_title') == 'GSTU Smart Attendance');
    assert(AppLocalizations.tr('teacher') == 'Teacher');
    assert(AppLocalizations.tr('present') == 'Present');
  });

  test('Localization: Bangla (বাংলা) toggle & translations', () {
    AppLocalizations.currentLanguage = AppLanguage.en;
    AppLocalizations.toggleLanguage();
    assert(AppLocalizations.currentLanguage == AppLanguage.bn);
    assert(AppLocalizations.tr('app_title') == 'জিএসটিইউ স্মার্ট উপস্থিতি');
    assert(AppLocalizations.tr('teacher') == 'শিক্ষক');
    assert(AppLocalizations.tr('present') == 'উপস্থিত');
    AppLocalizations.toggleLanguage(); // restore
  });

  // 2. Geofence & Haversine
  test('Geofence: Distance under 30m for classroom proximity', () {
    const classLat = GeofenceService.defaultLat;
    const classLon = GeofenceService.defaultLon;
    const studentInsideLat = classLat + 0.0001;
    const studentInsideLon = classLon + 0.0001;

    final dist = GeofenceService.calculateDistance(studentInsideLat, studentInsideLon, classLat, classLon);
    assert(dist < 30.0, 'Distance must be <30m');

    final isInside = GeofenceService.isInsideGeofence(
      userLat: studentInsideLat,
      userLon: studentInsideLon,
      targetLat: classLat,
      targetLon: classLon,
      radiusMeters: 100.0,
    );
    assert(isInside == true, 'Must be inside geofence');
  });

  test('Geofence: Rejection for coordinates 5.5 km away', () {
    const classLat = GeofenceService.defaultLat;
    const classLon = GeofenceService.defaultLon;
    const studentFarLat = classLat + 0.05;
    const studentFarLon = classLon + 0.05;

    final dist = GeofenceService.calculateDistance(studentFarLat, studentFarLon, classLat, classLon);
    assert(dist > 5000.0, 'Distance must be >5km');

    final isInside = GeofenceService.isInsideGeofence(
      userLat: studentFarLat,
      userLon: studentFarLon,
      targetLat: classLat,
      targetLon: classLon,
      radiusMeters: 100.0,
    );
    assert(isInside == false, 'Must be rejected outside geofence');
  });

  // 3. Offline Sync Queue
  test('Offline Queue: Enqueue, mark synced, and clear', () {
    final syncService = OfflineSyncService();
    final record = OfflineRecordModel(
      id: 'test-off-1',
      sessionId: 'sess-101',
      courseTitle: 'Operating Systems',
      tokenOrShortCode: '584920',
      gps: {'latitude': 23.0183, 'longitude': 89.8324, 'is_mock': false},
      timestampMs: DateTime.now().millisecondsSinceEpoch,
    );

    syncService.addRecord(record);
    assert(syncService.pendingCount == 1);
    assert(syncService.pendingRecords.first.id == 'test-off-1');

    syncService.markSynced('test-off-1');
    assert(syncService.pendingCount == 0);

    syncService.clearSynced();
    assert(syncService.pendingRecords.isEmpty);
  });

  // 4. Models
  test('Models: UserModel, CourseModel, SessionModel, ChallengeModel', () {
    final user = UserModel.fromJson({
      'id': 'u-001',
      'email': 'teacher@gstu.edu.bd',
      'full_name': 'Dr. Anisur Rahman',
      'role': 'TEACHER',
      'student_teacher_id': 'T-101',
    });
    assert(user.isTeacher == true);
    assert(user.isStudent == false);

    final course = CourseModel.fromJson({
      'id': 'c-101',
      'code': 'CSE-3101',
      'title': 'Operating Systems',
      'room_number': 'Room 402',
    });
    assert(course.code == 'CSE-3101');

    final session = SessionModel.fromJson({
      'id': 's-101',
      'course_id': 'c-101',
      'teacher_id': 't-101',
      'start_time': '2026-11-29T10:00:00Z',
      'end_time': '2026-11-29T10:40:00Z',
      'status': 'ACTIVE',
    });
    assert(session.isActive == true);

    final challenge = ChallengeModel.fromJson({
      'counter': 12345,
      'fullToken': 'abcd1234efgh5678',
      'shortCode': '584920',
      'windowSeconds': 10,
      'expiresInSeconds': 8,
    });
    assert(challenge.shortCode == '584920');
  });

  // 5. API Service & End-to-End Workflow
  await asyncTest('API Service: Full Teacher & Student Attendance Flow', () async {
    final api = ApiService();
    final user = await api.login('teacher@gstu.edu.bd', 'Password123!');
    assert(user.isTeacher == true);

    final courses = await api.getCourses();
    assert(courses.isNotEmpty);
    final course = courses.first;

    final session = await api.startSession(course.id, 40);
    assert(session.isActive == true);

    final challenge = await api.getSessionChallenge(session.id);
    assert(challenge.shortCode.length == 6);

    final radar = await api.getSessionRadar(session.id);
    assert(radar.totalEnrolled == 3);

    // Student check in
    final checkInRes = await api.checkIn(
      sessionId: session.id,
      deviceUuid: 'gstu-phone-uuid-001',
      tokenOrShortCode: challenge.shortCode,
      gps: {'latitude': 23.0183, 'longitude': 89.8324, 'is_mock': false},
    );
    assert(checkInRes['success'] == true);
    assert(checkInRes['code'] == 'VERIFIED');

    // Teacher manual override
    await api.manualOverride(
      sessionId: session.id,
      studentId: 'user-student-003',
      newStatus: 'PRESENT',
      reason: 'MEDICAL_LEAVE - Doctor slip approved',
    );

    final updatedRadar = await api.getSessionRadar(session.id);
    final overridden = updatedRadar.roster.firstWhere((s) => s.id == 'user-student-003');
    assert(overridden.status == 'PRESENT');
    assert(overridden.isOverridden == true);
  });

  stdout.writeln('------------------------------------------------------------');
  stdout.writeln('  TEST RESULTS: $passed passed, $failed failed');
  stdout.writeln('------------------------------------------------------------');

  if (failed > 0) exit(1);
}
