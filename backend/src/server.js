require('./utils/env.js');
const http = require('node:http');
const crypto = require('node:crypto');
const { db } = require('./db/database');
const {
  hashPassword,
  verifyPassword,
  signToken,
  verifyToken,
  generateRollingChallenge
} = require('./utils/security');
const attendanceService = require('./services/attendanceService');

const PORT = process.env.PORT ? parseInt(process.env.PORT, 10) : 3000;
const HOST = process.env.HOST || '0.0.0.0';

function sendJson(res, statusCode, data) {
  res.writeHead(statusCode, {
    'Content-Type': 'application/json',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
    'Access-Control-Allow-Headers': 'Content-Type, Authorization'
  });
  res.end(JSON.stringify(data));
}

function parseBody(req) {
  return new Promise(resolve => {
    let body = '';
    req.on('data', chunk => {
      body += chunk.toString();
    });
    req.on('end', () => {
      try {
        resolve(body ? JSON.parse(body) : {});
      } catch (e) {
        resolve({});
      }
    });
  });
}

function getAuthUser(req) {
  const authHeader = req.headers['authorization'];
  if (!authHeader || !authHeader.startsWith('Bearer ')) return null;
  const token = authHeader.split(' ')[1];
  return verifyToken(token);
}

const server = http.createServer(async (req, res) => {
  const requestUrl = new URL(req.url, `http://${req.headers.host || 'localhost'}`);
  const pathname = requestUrl.pathname;
  const method = req.method;

  // Handle CORS Preflight
  if (method === 'OPTIONS') {
    res.writeHead(204, {
      'Access-Control-Allow-Origin': '*',
      'Access-Control-Allow-Methods': 'GET, POST, PUT, PATCH, DELETE, OPTIONS',
      'Access-Control-Allow-Headers': 'Content-Type, Authorization'
    });
    return res.end();
  }

  const body = (method === 'POST' || method === 'PUT' || method === 'PATCH')
    ? await parseBody(req)
    : {};

  try {
    // -------------------------------------------------------------
    // Health Check
    // -------------------------------------------------------------
    if (pathname === '/api/health' && method === 'GET') {
      return sendJson(res, 200, {
        status: 'UP',
        timestamp: new Date().toISOString(),
        service: 'GSTU Smart Attendance API'
      });
    }

    // -------------------------------------------------------------
    // AUTH ROUTES
    // -------------------------------------------------------------
    // POST /api/v1/auth/login
    if (pathname === '/api/v1/auth/login' && method === 'POST') {
      const { email, password } = body;
      const user = db.findOne('users', u => u.email.toLowerCase() === (email || '').toLowerCase().trim());
      if (!user) {
        return sendJson(res, 401, { error: 'Invalid email or password.' });
      }

      const isValid = verifyPassword(password || '', user.password_hash, user.password_salt);
      if (!isValid) {
        return sendJson(res, 401, { error: 'Invalid email or password.' });
      }

      // Check device binding if student
      let boundDevice = null;
      if (user.role === 'STUDENT') {
        boundDevice = db.findOne('devices', d => d.user_id === user.id && d.is_active === true);
      }

      const token = signToken({
        id: user.id,
        email: user.email,
        role: user.role,
        student_teacher_id: user.student_teacher_id,
        full_name: user.full_name
      });

      return sendJson(res, 200, {
        token,
        user: {
          id: user.id,
          email: user.email,
          role: user.role,
          student_teacher_id: user.student_teacher_id,
          full_name: user.full_name,
          bound_device: boundDevice ? {
            device_uuid: boundDevice.device_uuid,
            platform: boundDevice.platform,
            bound_at: boundDevice.bound_at
          } : null
        }
      });
    }

    // POST /api/v1/auth/register
    if (pathname === '/api/v1/auth/register' && method === 'POST') {
      const { email, password, full_name, role, student_teacher_id } = body;
      if (!email || !password || !role || !student_teacher_id) {
        return sendJson(res, 400, { error: 'Missing required registration fields.' });
      }

      const existing = db.findOne('users', u => u.email.toLowerCase() === email.toLowerCase().trim());
      if (existing) {
        return sendJson(res, 409, { error: 'User with this email already exists.' });
      }

      const { hash, salt } = hashPassword(password);
      const newUser = db.insert('users', {
        id: crypto.randomUUID(),
        email: email.trim(),
        student_teacher_id: student_teacher_id.trim(),
        full_name: full_name || '',
        role: role.toUpperCase(),
        password_hash: hash,
        password_salt: salt,
        created_at: new Date().toISOString()
      });

      const token = signToken({
        id: newUser.id,
        email: newUser.email,
        role: newUser.role,
        student_teacher_id: newUser.student_teacher_id,
        full_name: newUser.full_name
      });

      return sendJson(res, 201, { token, user: newUser });
    }

    // GET /api/v1/auth/me
    if (pathname === '/api/v1/auth/me' && method === 'GET') {
      const auth = getAuthUser(req);
      if (!auth) return sendJson(res, 401, { error: 'Unauthorized.' });
      const user = db.findOne('users', u => u.id === auth.id);
      if (!user) return sendJson(res, 404, { error: 'User not found.' });

      const boundDevice = db.findOne('devices', d => d.user_id === user.id && d.is_active === true);
      return sendJson(res, 200, {
        user: {
          id: user.id,
          email: user.email,
          role: user.role,
          student_teacher_id: user.student_teacher_id,
          full_name: user.full_name,
          bound_device: boundDevice
        }
      });
    }

    // POST /api/v1/auth/devices/bind
    if (pathname === '/api/v1/auth/devices/bind' && method === 'POST') {
      const auth = getAuthUser(req);
      if (!auth) return sendJson(res, 401, { error: 'Unauthorized.' });
      const { device_uuid, public_key, platform, os_version } = body;

      if (!device_uuid || !platform) {
        return sendJson(res, 400, { error: 'device_uuid and platform are required.' });
      }

      // Check if device is already bound to another user
      const existingDeviceOtherUser = db.findOne(
        'devices',
        d => d.device_uuid === device_uuid && d.user_id !== auth.id && d.is_active === true
      );
      if (existingDeviceOtherUser) {
        return sendJson(res, 409, {
          error: 'This device is already bound to another student account.'
        });
      }

      // Deactivate any previous device bound to this user
      const userDevices = db.find('devices', d => d.user_id === auth.id);
      for (const d of userDevices) {
        db.update('devices', d.id, { is_active: false });
      }

      const newDevice = db.insert('devices', {
        id: crypto.randomUUID(),
        user_id: auth.id,
        device_uuid,
        public_key: public_key || null,
        platform: platform.toUpperCase(),
        os_version: os_version || 'Unknown',
        is_active: true,
        bound_at: new Date().toISOString()
      });

      // Audit log device binding
      db.insert('audit_logs', {
        id: crypto.randomUUID(),
        actor_id: auth.id,
        action: 'DEVICE_BOUND',
        target_entity: 'DEVICES',
        target_id: newDevice.id,
        payload_diff: { device_uuid, platform },
        timestamp: new Date().toISOString()
      });

      return sendJson(res, 200, {
        message: 'Device successfully bound to account.',
        device: newDevice
      });
    }

    // -------------------------------------------------------------
    // COURSE ROUTES
    // -------------------------------------------------------------
    // GET /api/v1/courses
    if (pathname === '/api/v1/courses' && method === 'GET') {
      const auth = getAuthUser(req);
      if (!auth) return sendJson(res, 401, { error: 'Unauthorized.' });

      let courses = [];
      if (auth.role === 'TEACHER') {
        courses = db.find('courses', c => c.teacher_id === auth.id);
      } else if (auth.role === 'STUDENT') {
        const enrollments = db.find('enrollments', e => e.student_id === auth.id);
        const courseIds = enrollments.map(e => e.course_id);
        courses = db.find('courses', c => courseIds.includes(c.id));
      } else {
        courses = db.find('courses', () => true);
      }

      // Attach enrollment headcounts and teacher details
      const enriched = courses.map(c => {
        const studentCount = db.find('enrollments', e => e.course_id === c.id).length;
        const teacher = db.findOne('users', u => u.id === c.teacher_id);
        return {
          ...c,
          student_count: studentCount,
          teacher_name: teacher ? teacher.full_name : 'Unknown'
        };
      });

      return sendJson(res, 200, { courses: enriched });
    }

    // POST /api/v1/courses
    if (pathname === '/api/v1/courses' && method === 'POST') {
      const auth = getAuthUser(req);
      if (!auth || (auth.role !== 'TEACHER' && auth.role !== 'ADMIN')) {
        return sendJson(res, 403, { error: 'Forbidden: Only teachers can create courses.' });
      }

      const { code, title, section, semester, room_number, schedule, geofence } = body;
      if (!code || !title) {
        return sendJson(res, 400, { error: 'Course code and title are required.' });
      }

      const newCourse = db.insert('courses', {
        id: crypto.randomUUID(),
        teacher_id: auth.id,
        code,
        title,
        section: section || 'A',
        semester: semester || 'Current',
        room_number: room_number || 'Room 101',
        schedule: schedule || 'TBA',
        geofence: geofence || {
          latitude: 23.0183,
          longitude: 89.8324,
          radius_meters: 120.0
        },
        created_at: new Date().toISOString()
      });

      return sendJson(res, 201, { course: newCourse });
    }

    // GET /api/v1/courses/:id/students
    const courseStudentsMatch = pathname.match(/^\/api\/v1\/courses\/([a-zA-Z0-9_-]+)\/students$/);
    if (courseStudentsMatch && method === 'GET') {
      const courseId = courseStudentsMatch[1];
      const enrollments = db.find('enrollments', e => e.course_id === courseId);
      const studentIds = enrollments.map(e => e.student_id);
      const students = db.find('users', u => studentIds.includes(u.id)).map(u => ({
        id: u.id,
        student_id: u.student_teacher_id,
        full_name: u.full_name,
        email: u.email
      }));
      return sendJson(res, 200, { count: students.length, students });
    }

    // -------------------------------------------------------------
    // SESSION ROUTES
    // -------------------------------------------------------------
    // POST /api/v1/sessions/start
    if (pathname === '/api/v1/sessions/start' && method === 'POST') {
      const auth = getAuthUser(req);
      if (!auth || auth.role !== 'TEACHER') {
        return sendJson(res, 403, { error: 'Forbidden: Only teachers can start an attendance session.' });
      }

      const { course_id, duration_minutes = 40 } = body;
      const course = db.findOne('courses', c => c.id === course_id);
      if (!course) return sendJson(res, 404, { error: 'Course not found.' });

      // Automatically close any currently open session for this course
      const activeOld = db.find('sessions', s => s.course_id === course_id && s.status === 'ACTIVE');
      for (const s of activeOld) {
        db.update('sessions', s.id, { status: 'CLOSED' });
      }

      const startTime = new Date();
      const endTime = new Date(startTime.getTime() + duration_minutes * 60 * 1000);
      const sessionSecret = crypto.randomBytes(32).toString('hex');

      const newSession = db.insert('sessions', {
        id: crypto.randomUUID(),
        course_id,
        teacher_id: auth.id,
        start_time: startTime.toISOString(),
        end_time: endTime.toISOString(),
        duration_minutes,
        status: 'ACTIVE',
        session_secret: sessionSecret,
        created_at: startTime.toISOString()
      });

      return sendJson(res, 201, {
        message: 'Attendance session started.',
        session: newSession
      });
    }

    // GET /api/v1/sessions/:id/challenge (Dynamic Rotating Token)
    const sessionChallengeMatch = pathname.match(/^\/api\/v1\/sessions\/([a-zA-Z0-9_-]+)\/challenge$/);
    if (sessionChallengeMatch && method === 'GET') {
      const sessionId = sessionChallengeMatch[1];
      const session = db.findOne('sessions', s => s.id === sessionId);
      if (!session) return sendJson(res, 404, { error: 'Session not found.' });

      if (session.status !== 'ACTIVE') {
        return sendJson(res, 400, { error: `Session is ${session.status}` });
      }

      const challenge = generateRollingChallenge(session.id, session.session_secret);
      return sendJson(res, 200, {
        session_id: session.id,
        challenge
      });
    }

    // GET /api/v1/sessions/:id/radar (Live Attendance Radar)
    const sessionRadarMatch = pathname.match(/^\/api\/v1\/sessions\/([a-zA-Z0-9_-]+)\/radar$/);
    if (sessionRadarMatch && method === 'GET') {
      const sessionId = sessionRadarMatch[1];
      const session = db.findOne('sessions', s => s.id === sessionId);
      if (!session) return sendJson(res, 404, { error: 'Session not found.' });

      const enrollments = db.find('enrollments', e => e.course_id === session.course_id);
      const studentIds = enrollments.map(e => e.student_id);
      const students = db.find('users', u => studentIds.includes(u.id));

      const summaries = db.find('attendance_summaries', s => s.session_id === session.id);
      const summaryMap = new Map(summaries.map(s => [s.student_id, s]));

      const studentRoster = students.map(s => {
        const sum = summaryMap.get(s.id);
        return {
          id: s.id,
          student_id: s.student_teacher_id,
          full_name: s.full_name,
          presence_percentage: sum ? sum.presence_percentage : 0.0,
          status: sum ? sum.final_status : 'ABSENT',
          is_overridden: sum ? sum.is_manually_overridden : false,
          override_reason: sum ? sum.override_reason : null
        };
      });

      const presentCount = studentRoster.filter(s => s.status === 'PRESENT').length;
      const lateCount = studentRoster.filter(s => s.status === 'LATE').length;
      const partialCount = studentRoster.filter(s => s.status === 'PARTIAL').length;
      const absentCount = studentRoster.filter(s => s.status === 'ABSENT').length;

      return sendJson(res, 200, {
        session_id: session.id,
        session_status: session.status,
        total_enrolled: studentRoster.length,
        counts: {
          present: presentCount,
          late: lateCount,
          partial: partialCount,
          absent: absentCount
        },
        roster: studentRoster
      });
    }

    // POST /api/v1/sessions/:id/end
    const sessionEndMatch = pathname.match(/^\/api\/v1\/sessions\/([a-zA-Z0-9_-]+)\/end$/);
    if (sessionEndMatch && method === 'POST') {
      const auth = getAuthUser(req);
      if (!auth || auth.role !== 'TEACHER') return sendJson(res, 403, { error: 'Unauthorized.' });

      const sessionId = sessionEndMatch[1];
      const session = db.findOne('sessions', s => s.id === sessionId);
      if (!session) return sendJson(res, 404, { error: 'Session not found.' });

      const updated = db.update('sessions', session.id, {
        status: 'CLOSED',
        actual_end_time: new Date().toISOString()
      });

      return sendJson(res, 200, { message: 'Session closed.', session: updated });
    }

    // -------------------------------------------------------------
    // ATTENDANCE CHECK-IN & OVERRIDES
    // -------------------------------------------------------------
    // POST /api/v1/attendance/check-in
    if (pathname === '/api/v1/attendance/check-in' && method === 'POST') {
      const auth = getAuthUser(req);
      if (!auth || auth.role !== 'STUDENT') {
        return sendJson(res, 403, { error: 'Forbidden: Only students can check in.' });
      }

      const {
        session_id,
        device_uuid,
        token_or_short_code,
        gps,
        sensors,
        client_timestamp_ms
      } = body;

      const result = attendanceService.processCheckIn({
        sessionId: session_id,
        studentId: auth.id,
        deviceUuid: device_uuid,
        tokenOrShortCode: token_or_short_code,
        gps,
        sensors,
        timestampMs: client_timestamp_ms || Date.now()
      });

      if (!result.success) {
        return sendJson(res, 400, result);
      }

      return sendJson(res, 200, result);
    }

    // POST /api/v1/attendance/offline-sync
    if (pathname === '/api/v1/attendance/offline-sync' && method === 'POST') {
      const auth = getAuthUser(req);
      if (!auth || auth.role !== 'STUDENT') return sendJson(res, 403, { error: 'Unauthorized.' });

      const { device_uuid, items } = body;
      const syncResult = attendanceService.processOfflineBatchSync({
        studentId: auth.id,
        deviceUuid: device_uuid,
        items: items || []
      });

      return sendJson(res, 200, syncResult);
    }

    // POST /api/v1/attendance/override
    if (pathname === '/api/v1/attendance/override' && method === 'POST') {
      const auth = getAuthUser(req);
      if (!auth || auth.role !== 'TEACHER') {
        return sendJson(res, 403, { error: 'Forbidden: Only teachers can manually override attendance.' });
      }

      const { session_id, student_id, new_status, reason } = body;
      const result = attendanceService.manualOverride({
        sessionId: session_id,
        studentId: student_id,
        teacherId: auth.id,
        newStatus: new_status,
        reason
      });

      if (!result.success) return sendJson(res, 400, result);
      return sendJson(res, 200, result);
    }

    // -------------------------------------------------------------
    // REPORTS & AUDIT LOGS
    // -------------------------------------------------------------
    // GET /api/v1/reports/course/:id
    const reportCourseMatch = pathname.match(/^\/api\/v1\/reports\/course\/([a-zA-Z0-9_-]+)$/);
    if (reportCourseMatch && method === 'GET') {
      const auth = getAuthUser(req);
      if (!auth) return sendJson(res, 401, { error: 'Unauthorized.' });

      const courseId = reportCourseMatch[1];
      const course = db.findOne('courses', c => c.id === courseId);
      if (!course) return sendJson(res, 404, { error: 'Course not found.' });

      const sessions = db.find('sessions', s => s.course_id === courseId);
      const enrollments = db.find('enrollments', e => e.course_id === courseId);
      const students = db.find('users', u => enrollments.some(e => e.student_id === u.id));

      const summaries = db.find('attendance_summaries', s =>
        sessions.some(sess => sess.id === s.session_id)
      );

      const matrix = students.map(s => {
        const studentSummaries = summaries.filter(sum => sum.student_id === s.id);
        const presentCount = studentSummaries.filter(sum => sum.final_status === 'PRESENT').length;
        const totalSessions = sessions.length;
        const rate = totalSessions > 0 ? ((presentCount / totalSessions) * 100).toFixed(1) : '0.0';

        return {
          id: s.id,
          student_id: s.student_teacher_id,
          full_name: s.full_name,
          present_count: presentCount,
          total_sessions: totalSessions,
          attendance_rate_percentage: parseFloat(rate),
          session_breakdown: sessions.map(sess => {
            const match = studentSummaries.find(sum => sum.session_id === sess.id);
            return {
              session_id: sess.id,
              date: sess.start_time,
              status: match ? match.final_status : 'ABSENT',
              presence_percentage: match ? match.presence_percentage : 0.0
            };
          })
        };
      });

      return sendJson(res, 200, {
        course: { id: course.id, code: course.code, title: course.title },
        total_sessions: sessions.length,
        student_count: students.length,
        report: matrix
      });
    }

    // GET /api/v1/audit-logs
    if (pathname === '/api/v1/audit-logs' && method === 'GET') {
      const auth = getAuthUser(req);
      if (!auth || (auth.role !== 'TEACHER' && auth.role !== 'ADMIN')) {
        return sendJson(res, 403, { error: 'Forbidden.' });
      }

      const logs = db.find('audit_logs', () => true).slice(-100).reverse();
      return sendJson(res, 200, { count: logs.length, logs });
    }

    // Default 404
    return sendJson(res, 404, { error: `Endpoint not found: ${method} ${pathname}` });
  } catch (err) {
    console.error('API Error:', err);
    return sendJson(res, 500, { error: 'Internal Server Error', details: err.message });
  }
});

function startServer(port = PORT, host = HOST) {
  return new Promise(resolve => {
    server.listen(port, host, () => {
      console.log(`GSTU Smart Attendance API running on http://${host}:${port}`);
      resolve(server);
    });
  });
}

function stopServer() {
  return new Promise(resolve => {
    server.close(() => resolve());
  });
}

if (require.main === module) {
  startServer();
}

module.exports = { server, startServer, stopServer };
