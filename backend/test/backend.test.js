const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const fs = require('node:fs');

// Use a temporary test database file to isolate test runs
const testDbPath = path.join(__dirname, 'test_attendance_db.json');
if (fs.existsSync(testDbPath)) fs.unlinkSync(testDbPath);

const { Database } = require('../src/db/database');
const testDb = new Database(testDbPath);

// Wire testDb into modules for testing
const {
  hashPassword,
  verifyPassword,
  signToken,
  verifyToken,
  generateRollingChallenge,
  verifyRollingChallenge,
  calculateHaversineDistance,
  validateLocationIntegrity
} = require('../src/utils/security');

const attendanceService = require('../src/services/attendanceService');
const { startServer, stopServer } = require('../src/server');

test('1. Security: Password Hashing & Verification', () => {
  const password = 'SecretPassword123!';
  const { hash, salt } = hashPassword(password);
  assert.ok(hash && salt, 'Hash and salt should be generated');

  const valid = verifyPassword(password, hash, salt);
  assert.equal(valid, true, 'Correct password must verify');

  const invalid = verifyPassword('WrongPassword', hash, salt);
  assert.equal(invalid, false, 'Wrong password must be rejected');
});

test('2. Security: Stateless HMAC Token (JWT Equivalent)', () => {
  const payload = { id: 'u1', role: 'STUDENT', email: 's@gstu.edu.bd' };
  const token = signToken(payload, 3600);
  assert.ok(typeof token === 'string' && token.split('.').length === 3);

  const decoded = verifyToken(token);
  assert.equal(decoded.id, 'u1');
  assert.equal(decoded.role, 'STUDENT');

  // Corrupted signature
  const corrupted = token.substring(0, token.length - 4) + 'abcd';
  assert.equal(verifyToken(corrupted), null, 'Corrupted token must fail verification');
});

test('3. Dynamic Rotating Challenge Token (10s TOTP HMAC)', () => {
  const sessionId = 'session-test-101';
  const secret = 'super_secret_session_key_32bytes_long!';
  const now = Date.now();

  const challenge = generateRollingChallenge(sessionId, secret, now);
  assert.ok(challenge.fullToken, 'Should produce full hex token');
  assert.ok(challenge.shortCode && challenge.shortCode.length === 6, 'Should produce 6-digit short code');
  assert.ok(challenge.expiresInSeconds <= 10 && challenge.expiresInSeconds >= 0);

  // Verification with full hex token
  const verifyFull = verifyRollingChallenge(sessionId, secret, challenge.fullToken, 1, now);
  assert.equal(verifyFull.valid, true, 'Full hex token must be verified');

  // Verification with 6-digit short code
  const verifyShort = verifyRollingChallenge(sessionId, secret, challenge.shortCode, 1, now);
  assert.equal(verifyShort.valid, true, '6-digit short code must be verified');

  // Verification within ±10s tolerance window
  const futureMs = now + 8000; // 8 seconds later (same or next window)
  const verifyTolerance = verifyRollingChallenge(sessionId, secret, challenge.shortCode, 1, futureMs);
  assert.equal(verifyTolerance.valid, true, 'Should accept within 1 window tolerance');

  // Rejection after 45 seconds (expired)
  const expiredMs = now + 45000;
  const verifyExpired = verifyRollingChallenge(sessionId, secret, challenge.shortCode, 1, expiredMs);
  assert.equal(verifyExpired.valid, false, 'Must reject expired challenge token');
});

test('4. Haversine Distance & Geofence Validator', () => {
  // GSTU Academic Building coordinates: Lat 23.0183, Lon 89.8324
  const classroomLat = 23.0183;
  const classroomLon = 89.8324;
  const geofence = { latitude: classroomLat, longitude: classroomLon, radius_meters: 100.0 };

  // Student 25m away (inside classroom/hallway)
  const insideGps = { latitude: 23.0184, longitude: 89.8325, accuracy: 10.0, is_mock: false };
  const insideResult = validateLocationIntegrity(insideGps, geofence);
  assert.equal(insideResult.valid, true, 'Student within 25m should pass geofence');
  assert.ok(insideResult.distanceMeters < 30);

  // Student 500m away (at home/dorm)
  const farGps = { latitude: 23.0225, longitude: 89.8360, accuracy: 15.0, is_mock: false };
  const farResult = validateLocationIntegrity(farGps, geofence);
  assert.equal(farResult.valid, false, 'Student 500m away must be rejected');
  assert.equal(farResult.reason, 'OUTSIDE_GEOFENCE');

  // Mock location attempt (Fake GPS app active)
  const mockGps = { latitude: 23.0183, longitude: 89.8324, accuracy: 5.0, is_mock: true };
  const mockResult = validateLocationIntegrity(mockGps, geofence);
  assert.equal(mockResult.valid, false, 'Mock location must be blocked');
  assert.equal(mockResult.reason, 'MOCK_LOCATION_DETECTED');
});

test('5. Multi-Checkpoint Attendance Scoring Engine', () => {
  const { db } = require('../src/db/database');
  const course = db.findOne('courses', () => true);
  const teacher = db.findOne('users', u => u.role === 'TEACHER');
  const student = db.findOne('users', u => u.id === 'user-student-001');
  const device = db.findOne('devices', d => d.user_id === student.id && d.is_active === true);

  // Start 40-minute session
  const startTime = new Date();
  const endTime = new Date(startTime.getTime() + 40 * 60 * 1000);
  const session = db.insert('sessions', {
    course_id: course.id,
    teacher_id: teacher.id,
    start_time: startTime.toISOString(),
    end_time: endTime.toISOString(),
    duration_minutes: 40,
    status: 'ACTIVE',
    session_secret: 'session_test_secret_for_scoring'
  });

  // Check 1: Start of class (Minute 2)
  const challengeAtMin2 = generateRollingChallenge(session.id, session.session_secret, startTime.getTime() + 2 * 60 * 1000);
  const res1 = attendanceService.processCheckIn({
    sessionId: session.id,
    studentId: student.id,
    deviceUuid: device.device_uuid,
    tokenOrShortCode: challengeAtMin2.shortCode,
    gps: { latitude: course.geofence.latitude, longitude: course.geofence.longitude, accuracy: 8, is_mock: false },
    timestampMs: startTime.getTime() + 2 * 60 * 1000
  });

  assert.equal(res1.success, true);
  assert.equal(res1.code, 'VERIFIED');
  assert.equal(res1.summary.final_status, 'PARTIAL', 'With 1 initial check, status is partial presence');

  // Check 2: Middle of class (Minute 20)
  const challengeAtMin20 = generateRollingChallenge(session.id, session.session_secret, startTime.getTime() + 20 * 60 * 1000);
  const res2 = attendanceService.processCheckIn({
    sessionId: session.id,
    studentId: student.id,
    deviceUuid: device.device_uuid,
    tokenOrShortCode: challengeAtMin20.shortCode,
    gps: { latitude: course.geofence.latitude, longitude: course.geofence.longitude, accuracy: 8, is_mock: false },
    timestampMs: startTime.getTime() + 20 * 60 * 1000
  });
  assert.equal(res2.success, true);
  assert.equal(res2.summary.presence_percentage, 70, 'Hit Window 1 (35) + Window 2 (35) = 70%');
  assert.equal(res2.summary.final_status, 'PRESENT', '>=70% qualifies as PRESENT');

  // Check 3: End of class (Minute 36)
  const challengeAtMin36 = generateRollingChallenge(session.id, session.session_secret, startTime.getTime() + 36 * 60 * 1000);
  const res3 = attendanceService.processCheckIn({
    sessionId: session.id,
    studentId: student.id,
    deviceUuid: device.device_uuid,
    tokenOrShortCode: challengeAtMin36.shortCode,
    gps: { latitude: course.geofence.latitude, longitude: course.geofence.longitude, accuracy: 8, is_mock: false },
    timestampMs: startTime.getTime() + 36 * 60 * 1000
  });
  assert.equal(res3.success, true);
  assert.equal(res3.summary.presence_percentage, 100, 'All 3 checkpoints hit = 100%');
  assert.equal(res3.summary.final_status, 'PRESENT');
});

test('6. Anti-Proxy: Device Binding Enforces One Account = One Device', () => {
  const { db } = require('../src/db/database');
  const course = db.findOne('courses', () => true);
  const session = db.findOne('sessions', s => s.status === 'ACTIVE');
  const student = db.findOne('users', u => u.id === 'user-student-001');

  // A friend tries to check in for student using their own device
  const foreignDeviceUuid = 'foreign-phone-uuid-999';
  const challenge = generateRollingChallenge(session.id, session.session_secret);

  const res = attendanceService.processCheckIn({
    sessionId: session.id,
    studentId: student.id,
    deviceUuid: foreignDeviceUuid,
    tokenOrShortCode: challenge.shortCode,
    gps: { latitude: course.geofence.latitude, longitude: course.geofence.longitude, accuracy: 8, is_mock: false }
  });

  assert.equal(res.success, false);
  assert.equal(res.code, 'DEVICE_NOT_BOUND', 'Friend device must be rejected');
});

test('7. Teacher Manual Override & Immutable Audit Logging', () => {
  const { db } = require('../src/db/database');
  const session = db.findOne('sessions', s => s.status === 'ACTIVE');
  const teacher = db.findOne('users', u => u.role === 'TEACHER');
  const absentStudent = db.findOne('users', u => u.id === 'user-student-003');

  const overrideRes = attendanceService.manualOverride({
    sessionId: session.id,
    studentId: absentStudent.id,
    teacherId: teacher.id,
    newStatus: 'PRESENT',
    reason: 'MEDICAL_LEAVE - Doctor prescription submitted'
  });

  assert.equal(overrideRes.success, true);
  assert.equal(overrideRes.summary.final_status, 'PRESENT');
  assert.equal(overrideRes.summary.is_manually_overridden, true);

  // Check audit log entry
  const auditLogs = db.find('audit_logs', a => a.target_id === overrideRes.summary.id);
  assert.ok(auditLogs.length > 0, 'Audit log must record the manual override');
  assert.equal(auditLogs[0].action, 'OVERRIDE_ATTENDANCE');
  assert.equal(auditLogs[0].payload_diff.reason, 'MEDICAL_LEAVE - Doctor prescription submitted');
});

test('8. Offline Batch Sync Reconciliation', () => {
  const { db } = require('../src/db/database');
  const course = db.findOne('courses', () => true);
  const session = db.findOne('sessions', s => s.status === 'ACTIVE');
  const student = db.findOne('users', u => u.id === 'user-student-002');
  const device = db.findOne('devices', d => d.user_id === student.id && d.is_active === true);

  const checkTime = new Date(session.start_time).getTime() + 10 * 60 * 1000;
  const challenge = generateRollingChallenge(session.id, session.session_secret, checkTime);

  const queuedItems = [
    {
      id: 'local-queue-item-1',
      session_id: session.id,
      token_or_short_code: challenge.shortCode,
      gps: { latitude: course.geofence.latitude, longitude: course.geofence.longitude, accuracy: 10, is_mock: false },
      client_timestamp_ms: checkTime
    }
  ];

  const syncResult = attendanceService.processOfflineBatchSync({
    studentId: student.id,
    deviceUuid: device.device_uuid,
    items: queuedItems
  });

  assert.equal(syncResult.success, true);
  assert.equal(syncResult.processedCount, 1);
  assert.equal(syncResult.results[0].success, true);
});

test('9. HTTP API Integration Test: Live Server End-to-End', async () => {
  const testPort = 3987;
  await startServer(testPort);

  try {
    // A) Health Check
    const healthRes = await fetch(`http://localhost:${testPort}/api/health`);
    assert.equal(healthRes.status, 200);
    const healthData = await healthRes.json();
    assert.equal(healthData.status, 'UP');

    // B) Teacher Login
    const loginRes = await fetch(`http://localhost:${testPort}/api/v1/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'teacher@gstu.edu.bd', password: 'Password123!' })
    });
    assert.equal(loginRes.status, 200);
    const loginData = await loginRes.json();
    assert.ok(loginData.token, 'Should receive JWT token');
    const teacherToken = loginData.token;

    // C) Get Courses
    const coursesRes = await fetch(`http://localhost:${testPort}/api/v1/courses`, {
      headers: { Authorization: `Bearer ${teacherToken}` }
    });
    assert.equal(coursesRes.status, 200);
    const coursesData = await coursesRes.json();
    assert.ok(coursesData.courses.length > 0);
    const courseId = coursesData.courses[0].id;

    // D) Start Session
    const startSessRes = await fetch(`http://localhost:${testPort}/api/v1/sessions/start`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${teacherToken}`
      },
      body: JSON.stringify({ course_id: courseId, duration_minutes: 40 })
    });
    assert.equal(startSessRes.status, 201);
    const sessData = await startSessRes.json();
    const sessionId = sessData.session.id;

    // E) Get Rotating Challenge Token for Teacher Screen
    const challengeRes = await fetch(`http://localhost:${testPort}/api/v1/sessions/${sessionId}/challenge`);
    assert.equal(challengeRes.status, 200);
    const challengeData = await challengeRes.json();
    assert.ok(challengeData.challenge.shortCode);

    // F) Student Login & Check-in
    const studentLoginRes = await fetch(`http://localhost:${testPort}/api/v1/auth/login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email: 'student1@gstu.edu.bd', password: 'Password123!' })
    });
    assert.equal(studentLoginRes.status, 200);
    const studentLoginData = await studentLoginRes.json();
    const studentToken = studentLoginData.token;
    const studentDeviceUuid = studentLoginData.user.bound_device.device_uuid;

    const checkInRes = await fetch(`http://localhost:${testPort}/api/v1/attendance/check-in`, {
      method: 'POST',
      headers: {
        'Content-Type': 'application/json',
        Authorization: `Bearer ${studentToken}`
      },
      body: JSON.stringify({
        session_id: sessionId,
        device_uuid: studentDeviceUuid,
        token_or_short_code: challengeData.challenge.shortCode,
        gps: {
          latitude: coursesData.courses[0].geofence.latitude,
          longitude: coursesData.courses[0].geofence.longitude,
          accuracy: 5.0,
          is_mock: false
        }
      })
    });
    assert.equal(checkInRes.status, 200);
    const checkInData = await checkInRes.json();
    assert.equal(checkInData.success, true);
    assert.equal(checkInData.code, 'VERIFIED');

    // G) Teacher Radar Check
    const radarRes = await fetch(`http://localhost:${testPort}/api/v1/sessions/${sessionId}/radar`);
    assert.equal(radarRes.status, 200);
    const radarData = await radarRes.json();
    assert.equal(radarData.total_enrolled, 3);
    const studentInRadar = radarData.roster.find(s => s.id === 'user-student-001');
    assert.ok(studentInRadar);
    assert.ok(studentInRadar.presence_percentage > 0);

    // H) Reports
    const reportRes = await fetch(`http://localhost:${testPort}/api/v1/reports/course/${courseId}`, {
      headers: { Authorization: `Bearer ${teacherToken}` }
    });
    assert.equal(reportRes.status, 200);
    const reportData = await reportRes.json();
    assert.ok(reportData.report.length > 0);
  } finally {
    await stopServer();
    if (fs.existsSync(testDbPath)) fs.unlinkSync(testDbPath);
  }
});
