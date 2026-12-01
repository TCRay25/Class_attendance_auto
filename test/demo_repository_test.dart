import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/csv_parser.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';

void main() {
  late DemoRepository repository;

  setUp(() {
    repository = DemoRepository();
  });

  test('demo accounts can sign in by email and student ID', () async {
    final admin = await repository.login(
      identifier: 'admin@gstu.edu.bd',
      password: 'admin123',
    );
    expect(admin.role, UserRole.admin);

    final teacher = await repository.login(
      identifier: 'teacher@gstu.edu.bd',
      password: 'teacher123',
    );
    expect(teacher.role, UserRole.teacher);

    final student = await repository.login(
      identifier: '2021001',
      password: 'student123',
    );
    expect(student.role, UserRole.student);
    expect(student.studentId, '2021001');
  });

  test('pending accounts cannot sign in until approved', () async {
    await expectLater(
      repository.login(identifier: '2025999', password: 'student123'),
      throwsA(
        predicate(
          (error) => error.toString().contains('awaiting admin approval'),
        ),
      ),
    );

    await repository.login(
      identifier: 'admin@gstu.edu.bd',
      password: 'admin123',
    );
    final pending = await repository.pendingUsers();
    expect(pending.map((user) => user.studentId), contains('2025999'));

    await repository.approveUser('pending-student-1');
    final student = await repository.login(
      identifier: '2025999',
      password: 'student123',
    );
    expect(student.status, AccountStatus.active);
  });

  test('teacher can start a session and student can check in', () async {
    await repository.login(
      identifier: 'teacher@gstu.edu.bd',
      password: 'teacher123',
    );
    final course = (await repository.myCourses()).firstWhere(
      (item) => item.id == 'course-1',
    );
    final session = await repository.startSession(course.id);
    final batch = await repository.fetchTokenBatch(session.id, count: 2);
    final token = batch.tokens.values.first;

    await repository.login(identifier: '2021001', password: 'student123');
    const profile = DeviceProfile(
      fingerprintHash: 'fingerprint-2021001',
      platform: 'android',
      model: 'Test Phone',
      osVersion: 'Android 14',
      secret: 'device-secret',
    );
    expect(await repository.bindDevice(profile), DeviceStatus.approved);

    const requestId = 'request-1';
    final signature = Hmac(
      sha256,
      utf8.encode(profile.secret),
    ).convert(utf8.encode('${session.id}:$token:$requestId')).toString();

    final result = await repository.markPresent(
      sessionId: session.id,
      token: token,
      rssi: -55,
      deviceSignature: signature,
      clientRequestId: requestId,
    );
    expect(result.status, AttendanceStatus.present);
    expect(result.duplicate, isFalse);

    final duplicate = await repository.markPresent(
      sessionId: session.id,
      token: token,
      rssi: -55,
      deviceSignature: signature,
      clientRequestId: requestId,
    );
    expect(duplicate.duplicate, isTrue);

    await repository.login(
      identifier: 'teacher@gstu.edu.bd',
      password: 'teacher123',
    );
    final roster = await repository.liveRoster(session.id);
    final entry = roster.entries.firstWhere(
      (item) => item.studentCode == '2021001',
    );
    expect(entry.status, AttendanceStatus.present);
    expect(roster.presentCount, 1);

    await repository.closeSession(session.id);
    final sheet = await repository.attendanceSheet(course.id);
    final row = sheet.rows.firstWhere((item) => item.studentCode == '2021001');
    expect(row.statuses[session.id], AttendanceStatus.present);
    expect(sheet.rows, hasLength(8));
  });

  test('a new device fingerprint creates an admin approval request', () async {
    await repository.login(identifier: '2021001', password: 'student123');
    const first = DeviceProfile(
      fingerprintHash: 'fingerprint-a',
      platform: 'android',
      model: 'Phone A',
      osVersion: 'Android 14',
      secret: 'secret-a',
    );
    expect(await repository.bindDevice(first), DeviceStatus.approved);

    const second = DeviceProfile(
      fingerprintHash: 'fingerprint-b',
      platform: 'android',
      model: 'Phone B',
      osVersion: 'Android 15',
      secret: 'secret-b',
    );
    expect(await repository.bindDevice(second), DeviceStatus.pending);

    await repository.login(
      identifier: 'admin@gstu.edu.bd',
      password: 'admin123',
    );
    final requests = await repository.deviceRequests();
    expect(
      requests.any(
        (request) =>
            request.userId == 'student-2021001' &&
            request.fingerprintHash == 'fingerprint-b',
      ),
      isTrue,
    );
  });

  test('admin can import IDs, preview and promote students', () async {
    await repository.login(
      identifier: 'admin@gstu.edu.bd',
      password: 'admin123',
    );
    final options = await repository.registrationOptions();
    final cse = options.departments.firstWhere((item) => item.code == 'CSE');
    final semesterOne = options.semesters.firstWhere(
      (item) => item.number == 1,
    );

    final importResult = await repository.importValidStudentIds(
      departmentId: cse.id,
      semesterId: semesterOne.id,
      rows: const [
        ParsedStudentId(studentId: '2025998', fullName: 'Imported Student'),
      ],
    );
    expect(importResult.inserted, 1);
    expect(importResult.errors, isEmpty);

    final semesterFive = options.semesters.firstWhere(
      (item) => item.number == 5,
    );
    final semesterSix = options.semesters.firstWhere(
      (item) => item.number == 6,
    );
    final preview = await repository.previewPromotion(
      departmentId: cse.id,
      fromSemesterId: semesterFive.id,
      toSemesterId: semesterSix.id,
    );
    expect(preview.count, 8);

    final promoted = await repository.promoteStudents(
      departmentId: cse.id,
      fromSemesterId: semesterFive.id,
      toSemesterId: semesterSix.id,
    );
    expect(promoted, 8);
    expect((await repository.auditLogs()).isNotEmpty, isTrue);
  });

  test('student summary and course sessions are scoped correctly', () async {
    await repository.login(identifier: '2021002', password: 'student123');
    final summary = await repository.studentCourseSummary('course-1');
    expect(summary.totalSessions, 8);
    expect(summary.course.code, 'CSE-3101');

    final open = await repository.openSession('course-1');
    expect(open, isNotNull);
    expect(open!.session.isOpen, isTrue);

    await expectLater(
      repository.courseSessions('course-4'),
      throwsA(predicate((error) => error.toString().contains('not enrolled'))),
    );

    await repository.login(
      identifier: 'teacher@gstu.edu.bd',
      password: 'teacher123',
    );
    final sessions = await repository.courseSessions('course-1');
    expect(sessions, isNotEmpty);
  });
}
