import 'package:flutter_test/flutter_test.dart';
import '../lib/localization/app_localizations.dart';
import '../lib/services/geofence_service.dart';
import '../lib/services/offline_sync_service.dart';
import '../lib/models/offline_record_model.dart';
import '../lib/models/user_model.dart';
import '../lib/models/course_model.dart';
import '../lib/models/session_model.dart';
import '../lib/models/challenge_model.dart';
import '../lib/services/api_service.dart';

void main() {
  group('1. Localization & Bilingual Support (English + বাংলা)', () {
    test('Default language is English and translates correctly', () {
      AppLocalizations.currentLanguage = AppLanguage.en;
      expect(AppLocalizations.tr('app_title'), 'GSTU Smart Attendance');
      expect(AppLocalizations.tr('teacher'), 'Teacher');
      expect(AppLocalizations.tr('student'), 'Student');
      expect(AppLocalizations.tr('present'), 'Present');
      expect(AppLocalizations.tr('absent'), 'Absent');
    });

    test('Toggle language switches to Bangla (বাংলা)', () {
      AppLocalizations.currentLanguage = AppLanguage.en;
      AppLocalizations.toggleLanguage();
      expect(AppLocalizations.currentLanguage == AppLanguage.bn, true);
      expect(AppLocalizations.tr('app_title'), 'জিএসটিইউ স্মার্ট উপস্থিতি');
      expect(AppLocalizations.tr('teacher'), 'শিক্ষক');
      expect(AppLocalizations.tr('student'), 'শিক্ষার্থী');
      expect(AppLocalizations.tr('present'), 'উপস্থিত');
      expect(AppLocalizations.tr('absent'), 'অনুপস্থিত');

      // Switch back to English
      AppLocalizations.toggleLanguage();
      expect(AppLocalizations.currentLanguage == AppLanguage.en, true);
    });
  });

  group('2. Geofence & Haversine Distance Calculations', () {
    test('Calculates distance and verifies classroom proximity', () {
      const classLat = GeofenceService.defaultLat;
      const classLon = GeofenceService.defaultLon;

      // Student ~15 meters away
      const studentInsideLat = classLat + 0.0001;
      const studentInsideLon = classLon + 0.0001;

      final distanceInside = GeofenceService.calculateDistance(
        studentInsideLat,
        studentInsideLon,
        classLat,
        classLon,
      );
      expect(distanceInside < 30.0, true);

      final isInside = GeofenceService.isInsideGeofence(
        userLat: studentInsideLat,
        userLon: studentInsideLon,
        targetLat: classLat,
        targetLon: classLon,
        radiusMeters: 100.0,
      );
      expect(isInside, true);

      // Student 5.5 km away (outside campus)
      const studentFarLat = classLat + 0.05;
      const studentFarLon = classLon + 0.05;

      final distanceFar = GeofenceService.calculateDistance(
        studentFarLat,
        studentFarLon,
        classLat,
        classLon,
      );
      expect(distanceFar > 5000.0, true);

      final isFarInside = GeofenceService.isInsideGeofence(
        userLat: studentFarLat,
        userLon: studentFarLon,
        targetLat: classLat,
        targetLon: classLon,
        radiusMeters: 100.0,
      );
      expect(isFarInside, false);
    });
  });

  group('3. Offline Sync Queue Service', () {
    test('Queues offline check-ins, marks synced and clears queue', () {
      final syncService = OfflineSyncService();
      expect(syncService.pendingCount, 0);

      final record = OfflineRecordModel(
        id: 'test-off-1',
        sessionId: 'sess-101',
        courseTitle: 'Operating Systems',
        tokenOrShortCode: '584920',
        gps: {'latitude': 23.0183, 'longitude': 89.8324, 'is_mock': false},
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      );

      syncService.addRecord(record);
      expect(syncService.pendingCount, 1);
      expect(syncService.pendingRecords.first.id, 'test-off-1');

      syncService.markSynced('test-off-1');
      expect(syncService.pendingCount, 0);

      syncService.clearSynced();
      expect(syncService.pendingRecords.isEmpty, true);
    });
  });

  group('4. Models Serialization & Deserialization', () {
    test('UserModel JSON parsing and role checks', () {
      final user = UserModel.fromJson({
        'id': 'u-001',
        'email': 'teacher@gstu.edu.bd',
        'full_name': 'Dr. Anisur Rahman',
        'role': 'TEACHER',
        'student_teacher_id': 'T-101',
      });

      expect(user.id, 'u-001');
      expect(user.isTeacher, true);
      expect(user.isStudent, false);
      expect(user.studentTeacherId, 'T-101');
    });

    test('CourseModel and SessionModel parsing', () {
      final course = CourseModel.fromJson({
        'id': 'c-101',
        'code': 'CSE-3101',
        'title': 'Operating Systems',
        'room_number': 'Room 402',
      });
      expect(course.code, 'CSE-3101');
      expect(course.roomNumber, 'Room 402');

      final session = SessionModel.fromJson({
        'id': 's-101',
        'course_id': 'c-101',
        'teacher_id': 't-101',
        'start_time': '2026-11-29T10:00:00Z',
        'end_time': '2026-11-29T10:40:00Z',
        'status': 'ACTIVE',
      });
      expect(session.isActive, true);
      expect(session.durationMinutes, 40);
    });

    test('ChallengeModel parsing', () {
      final challenge = ChallengeModel.fromJson({
        'counter': 12345,
        'fullToken': 'abcd1234efgh5678',
        'shortCode': '584920',
        'windowSeconds': 10,
        'expiresInSeconds': 8,
      });
      expect(challenge.shortCode, '584920');
      expect(challenge.expiresInSeconds, 8);
    });
  });

  group('5. Mobile API Service & Attendance Workflow', () {
    test('Teacher Login and Session Lifecycle', () async {
      final api = ApiService();
      final user = await api.login('teacher@gstu.edu.bd', 'Password123!');
      expect(user.isTeacher, true);
      expect(user.fullName, 'Dr. Anisur Rahman');

      final courses = await api.getCourses();
      expect(courses.isNotEmpty, true);
      final course = courses.first;

      final session = await api.startSession(course.id, 40);
      expect(session.isActive, true);

      final challenge = await api.getSessionChallenge(session.id);
      expect(challenge.shortCode.length, 6);
      expect(challenge.expiresInSeconds >= 0, true);

      final radar = await api.getSessionRadar(session.id);
      expect(radar.totalEnrolled, 3);
      expect(radar.roster.length, 3);

      // Student checks in
      final checkInRes = await api.checkIn(
        sessionId: session.id,
        deviceUuid: 'gstu-phone-uuid-001',
        tokenOrShortCode: challenge.shortCode,
        gps: {'latitude': 23.0183, 'longitude': 89.8324, 'is_mock': false},
      );
      expect(checkInRes['success'], true);
      expect(checkInRes['code'], 'VERIFIED');

      // Manual Override by teacher
      await api.manualOverride(
        sessionId: session.id,
        studentId: 'user-student-003',
        newStatus: 'PRESENT',
        reason: 'MEDICAL_LEAVE - Doctor slip approved',
      );

      final updatedRadar = await api.getSessionRadar(session.id);
      final overriddenStudent = updatedRadar.roster.firstWhere((s) => s.id == 'user-student-003');
      expect(overriddenStudent.status, 'PRESENT');
      expect(overriddenStudent.isOverridden, true);
    });
  });
}
