const crypto = require('node:crypto');
const { db } = require('../db/database');
const {
  verifyRollingChallenge,
  validateLocationIntegrity
} = require('../utils/security');

class AttendanceService {
  /**
   * Process a live student check-in
   */
  processCheckIn({ sessionId, studentId, deviceUuid, tokenOrShortCode, gps, sensors = {}, timestampMs = Date.now() }) {
    // 1. Verify Session is Active
    const session = db.findOne('sessions', s => s.id === sessionId);
    if (!session) {
      return { success: false, code: 'SESSION_NOT_FOUND', message: 'Session does not exist.' };
    }
    if (session.status !== 'ACTIVE') {
      return { success: false, code: 'SESSION_INACTIVE', message: `Session is ${session.status}.` };
    }

    // Check if current time is within session bounds
    const now = new Date(timestampMs);
    const sessionStart = new Date(session.start_time);
    const sessionEnd = new Date(session.end_time);

    if (now < sessionStart || now > sessionEnd) {
      return { success: false, code: 'SESSION_EXPIRED', message: 'Current time is outside session hours.' };
    }

    // 2. Verify Student is Enrolled in Course
    const enrollment = db.findOne(
      'enrollments',
      e => e.course_id === session.course_id && e.student_id === studentId
    );
    if (!enrollment) {
      return { success: false, code: 'NOT_ENROLLED', message: 'Student is not enrolled in this course.' };
    }

    // 3. Verify Device Binding (One Account = One Device)
    const device = db.findOne(
      'devices',
      d => d.user_id === studentId && d.device_uuid === deviceUuid && d.is_active === true
    );
    if (!device) {
      return {
        success: false,
        code: 'DEVICE_NOT_BOUND',
        message: 'This account is bound to a different physical device.'
      };
    }

    // 4. Verify Course & Geofence
    const course = db.findOne('courses', c => c.id === session.course_id);
    if (!course) {
      return { success: false, code: 'COURSE_NOT_FOUND', message: 'Associated course not found.' };
    }

    if (course.geofence) {
      const geoCheck = validateLocationIntegrity(gps, course.geofence);
      if (!geoCheck.valid) {
        return {
          success: false,
          code: geoCheck.reason,
          message: `Location verification failed: ${geoCheck.reason}`,
          details: geoCheck
        };
      }
    }

    // 5. Verify Challenge Token (Dynamic Rotating QR / Rolling Short Code)
    const tokenResult = verifyRollingChallenge(
      session.id,
      session.session_secret,
      tokenOrShortCode,
      1, // tolerance ±1 window
      timestampMs
    );

    if (!tokenResult.valid) {
      return {
        success: false,
        code: 'INVALID_CHALLENGE_TOKEN',
        message: 'Challenge token is invalid or has expired (rotates every 10 seconds).'
      };
    }

    // 6. Record Attendance Check
    const checkRecord = db.insert('attendance_checks', {
      id: crypto.randomUUID(),
      session_id: sessionId,
      student_id: studentId,
      check_timestamp: now.toISOString(),
      check_type: 'QR_CHALLENGE',
      rssi_value: sensors.rssi || null,
      barometric_pressure: sensors.barometer_hpa || null,
      gps_latitude: gps ? gps.latitude : null,
      gps_longitude: gps ? gps.longitude : null,
      is_mock: gps ? gps.is_mock : false
    });

    // 7. Update or Recompute Attendance Summary for Student
    const summary = this.recomputeStudentSummary(session, studentId);

    return {
      success: true,
      code: 'VERIFIED',
      message: 'Attendance checkpoint successfully registered.',
      check: checkRecord,
      summary
    };
  }

  /**
   * Recompute attendance summary for a student in a session
   */
  recomputeStudentSummary(session, studentId) {
    const checks = db.find(
      'attendance_checks',
      c => c.session_id === session.id && c.student_id === studentId
    );

    // If already manually overridden, do not overwrite unless explicit
    let existingSummary = db.findOne(
      'attendance_summaries',
      s => s.session_id === session.id && s.student_id === studentId
    );

    if (existingSummary && existingSummary.is_manually_overridden) {
      return existingSummary;
    }

    const durationMinutes = session.duration_minutes || 40;
    const sessionStart = new Date(session.start_time).getTime();
    const sessionEnd = new Date(session.end_time).getTime();

    // Define 3 temporal checkpoint windows:
    // Window 1 (Start): 0% - 25% of class
    // Window 2 (Middle): 35% - 65% of class
    // Window 3 (End): 75% - 100% of class
    const totalMs = Math.max(sessionEnd - sessionStart, durationMinutes * 60 * 1000);

    const w1Start = sessionStart;
    const w1End = sessionStart + totalMs * 0.35; // Start window

    const w2Start = sessionStart + totalMs * 0.30;
    const w2End = sessionStart + totalMs * 0.70; // Middle window

    const w3Start = sessionStart + totalMs * 0.65;
    const w3End = sessionStart + totalMs; // End window

    let hitW1 = false;
    let hitW2 = false;
    let hitW3 = false;

    for (const check of checks) {
      const t = new Date(check.check_timestamp).getTime();
      if (t >= w1Start && t <= w1End) hitW1 = true;
      if (t >= w2Start && t <= w2End) hitW2 = true;
      if (t >= w3Start && t <= w3End) hitW3 = true;
    }

    // Weight allocation:
    // If class duration is short (<15 mins), single check gives 100%
    let presencePercentage = 0.0;
    let finalStatus = 'ABSENT';

    if (durationMinutes <= 15) {
      presencePercentage = checks.length > 0 ? 100.0 : 0.0;
      finalStatus = presencePercentage > 0 ? 'PRESENT' : 'ABSENT';
    } else {
      let score = 0;
      if (hitW1) score += 35;
      if (hitW2) score += 35;
      if (hitW3) score += 30;

      // Bonus if at least 1 check succeeded even if not falling into specific window
      if (score === 0 && checks.length > 0) {
        score = 30;
      }

      presencePercentage = Math.min(100, score);

      if (presencePercentage >= 70) {
        finalStatus = 'PRESENT';
      } else if (!hitW1 && (hitW2 || hitW3) && presencePercentage >= 40) {
        finalStatus = 'LATE';
      } else if (hitW1 && !hitW3 && presencePercentage >= 35) {
        finalStatus = 'PARTIAL'; // Left early
      } else if (presencePercentage > 0) {
        finalStatus = 'PARTIAL';
      } else {
        finalStatus = 'ABSENT';
      }
    }

    const payload = {
      session_id: session.id,
      student_id: studentId,
      presence_percentage: presencePercentage,
      final_status: finalStatus,
      is_manually_overridden: false,
      override_reason: null,
      overridden_by: null,
      total_checkpoints_hit: (hitW1 ? 1 : 0) + (hitW2 ? 1 : 0) + (hitW3 ? 1 : 0),
      raw_checks_count: checks.length,
      computed_at: new Date().toISOString()
    };

    if (existingSummary) {
      return db.update('attendance_summaries', existingSummary.id, payload);
    } else {
      return db.insert('attendance_summaries', payload);
    }
  }

  /**
   * Reconcile Offline Queued Check-ins
   */
  processOfflineBatchSync({ studentId, deviceUuid, items = [] }) {
    const results = [];
    for (const item of items) {
      const res = this.processCheckIn({
        sessionId: item.session_id,
        studentId,
        deviceUuid,
        tokenOrShortCode: item.token_or_short_code,
        gps: item.gps,
        sensors: item.sensors || {},
        timestampMs: item.client_timestamp_ms || Date.now()
      });
      results.push({ item_id: item.id || null, ...res });
    }
    return {
      success: true,
      processedCount: results.length,
      results
    };
  }

  /**
   * Teacher Manual Override with Audit Logging
   */
  manualOverride({ sessionId, studentId, teacherId, newStatus, reason }) {
    const session = db.findOne('sessions', s => s.id === sessionId);
    if (!session) {
      return { success: false, message: 'Session not found.' };
    }
    if (session.teacher_id !== teacherId) {
      return { success: false, message: 'Unauthorized: Only the course teacher can override attendance.' };
    }

    let summary = db.findOne(
      'attendance_summaries',
      s => s.session_id === sessionId && s.student_id === studentId
    );

    const oldStatus = summary ? summary.final_status : 'ABSENT';

    const updates = {
      session_id: sessionId,
      student_id: studentId,
      final_status: newStatus,
      presence_percentage: newStatus === 'PRESENT' ? 100.0 : newStatus === 'LATE' ? 60.0 : 0.0,
      is_manually_overridden: true,
      override_reason: reason || 'Teacher manual override',
      overridden_by: teacherId
    };

    if (summary) {
      summary = db.update('attendance_summaries', summary.id, updates);
    } else {
      summary = db.insert('attendance_summaries', updates);
    }

    // Write to immutable audit log
    db.insert('audit_logs', {
      id: crypto.randomUUID(),
      actor_id: teacherId,
      action: 'OVERRIDE_ATTENDANCE',
      target_entity: 'ATTENDANCE_SUMMARY',
      target_id: summary.id,
      payload_diff: {
        session_id: sessionId,
        student_id: studentId,
        old_status: oldStatus,
        new_status: newStatus,
        reason
      },
      timestamp: new Date().toISOString()
    });

    return {
      success: true,
      message: 'Attendance manually updated.',
      summary
    };
  }
}

module.exports = new AttendanceService();
