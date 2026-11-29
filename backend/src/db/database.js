const fs = require('node:fs');
const path = require('node:path');
const crypto = require('node:crypto');

class Database {
  constructor(filePath = null) {
    this.filePath = filePath || path.join(__dirname, '../../data/attendance_db.json');
    this.data = {
      users: [],
      devices: [],
      courses: [],
      enrollments: [],
      sessions: [],
      attendance_checks: [],
      attendance_summaries: [],
      audit_logs: []
    };
    this.load();
  }

  load() {
    try {
      if (fs.existsSync(this.filePath)) {
        const raw = fs.readFileSync(this.filePath, 'utf8');
        this.data = JSON.parse(raw);
      } else {
        this.ensureDir();
        this.seed();
        this.save();
      }
    } catch (err) {
      this.seed();
    }
  }

  ensureDir() {
    const dir = path.dirname(this.filePath);
    if (!fs.existsSync(dir)) {
      fs.mkdirSync(dir, { recursive: true });
    }
  }

  save() {
    try {
      this.ensureDir();
      fs.writeFileSync(this.filePath, JSON.stringify(this.data, null, 2), 'utf8');
    } catch (err) {
      console.error('Failed to persist database:', err);
    }
  }

  seed() {
    // Generate salt and hash for default password: "Password123!"
    const salt = 'gstu_default_salt';
    const hash = crypto.createHash('sha256').update('Password123!' + salt).digest('hex');

    const teacherId = 'user-teacher-001';
    const student1Id = 'user-student-001';
    const student2Id = 'user-student-002';
    const student3Id = 'user-student-003';
    const adminId = 'user-admin-001';

    this.data.users = [
      {
        id: teacherId,
        email: 'teacher@gstu.edu.bd',
        student_teacher_id: 'T-101',
        full_name: 'Dr. Anisur Rahman',
        role: 'TEACHER',
        password_hash: hash,
        password_salt: salt,
        created_at: new Date().toISOString()
      },
      {
        id: student1Id,
        email: 'student1@gstu.edu.bd',
        student_teacher_id: '202101',
        full_name: 'Shakil Ahmed',
        role: 'STUDENT',
        password_hash: hash,
        password_salt: salt,
        created_at: new Date().toISOString()
      },
      {
        id: student2Id,
        email: 'student2@gstu.edu.bd',
        student_teacher_id: '202102',
        full_name: 'Fatema Akter',
        role: 'STUDENT',
        password_hash: hash,
        password_salt: salt,
        created_at: new Date().toISOString()
      },
      {
        id: student3Id,
        email: 'student3@gstu.edu.bd',
        student_teacher_id: '202103',
        full_name: 'Tanvir Hasan',
        role: 'STUDENT',
        password_hash: hash,
        password_salt: salt,
        created_at: new Date().toISOString()
      },
      {
        id: adminId,
        email: 'admin@gstu.edu.bd',
        student_teacher_id: 'A-001',
        full_name: 'Department Admin',
        role: 'ADMIN',
        password_hash: hash,
        password_salt: salt,
        created_at: new Date().toISOString()
      }
    ];

    // Seed devices with initial binding
    this.data.devices = [
      {
        id: 'dev-001',
        user_id: student1Id,
        device_uuid: 'device-shakil-uuid-001',
        public_key: 'pubkey_shakil_ed25519_sample',
        platform: 'ANDROID',
        os_version: 'Android 14',
        is_active: true,
        bound_at: new Date().toISOString()
      },
      {
        id: 'dev-002',
        user_id: student2Id,
        device_uuid: 'device-fatema-uuid-002',
        public_key: 'pubkey_fatema_ed25519_sample',
        platform: 'IOS',
        os_version: 'iOS 17.5',
        is_active: true,
        bound_at: new Date().toISOString()
      }
    ];

    // Seed Course
    const courseId = 'course-cse-3101';
    this.data.courses = [
      {
        id: courseId,
        teacher_id: teacherId,
        code: 'CSE-3101',
        title: 'Operating Systems & System Programming',
        section: 'A',
        semester: '5th Semester (Fall 2026)',
        room_number: 'Room 402, Academic Building 1',
        schedule: 'Sun/Tue 10:00 AM - 11:30 AM',
        // GSTU coordinates sample: Lat 23.0183, Lon 89.8324
        geofence: {
          latitude: 23.0183,
          longitude: 89.8324,
          radius_meters: 120.0
        },
        beacon_config: {
          uuid: 'E2C56DB5-DFFB-48D2-B060-D0F5A71096E0',
          major: 101,
          minor: 402,
          tx_power: -59,
          rssi_threshold: -78
        },
        created_at: new Date().toISOString()
      }
    ];

    // Enroll students in course
    this.data.enrollments = [
      { id: 'enr-001', course_id: courseId, student_id: student1Id, enrolled_at: new Date().toISOString() },
      { id: 'enr-002', course_id: courseId, student_id: student2Id, enrolled_at: new Date().toISOString() },
      { id: 'enr-003', course_id: courseId, student_id: student3Id, enrolled_at: new Date().toISOString() }
    ];
  }

  // Generic Query Helpers
  find(table, predicate) {
    return this.data[table].filter(predicate);
  }

  findOne(table, predicate) {
    return this.data[table].find(predicate) || null;
  }

  insert(table, item) {
    if (!item.id) item.id = crypto.randomUUID();
    if (!item.created_at) item.created_at = new Date().toISOString();
    this.data[table].push(item);
    this.save();
    return item;
  }

  update(table, id, updates) {
    const idx = this.data[table].findIndex(x => x.id === id);
    if (idx === -1) return null;
    this.data[table][idx] = { ...this.data[table][idx], ...updates, updated_at: new Date().toISOString() };
    this.save();
    return this.data[table][idx];
  }

  delete(table, id) {
    const idx = this.data[table].findIndex(x => x.id === id);
    if (idx === -1) return false;
    this.data[table].splice(idx, 1);
    this.save();
    return true;
  }

  reset() {
    this.data = {
      users: [],
      devices: [],
      courses: [],
      enrollments: [],
      sessions: [],
      attendance_checks: [],
      attendance_summaries: [],
      audit_logs: []
    };
    this.seed();
    this.save();
  }
}

// Export singleton or class
const defaultDb = new Database();
module.exports = { Database, db: defaultDb };
