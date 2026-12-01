import '../models/domain.dart';

enum AppLanguage { en, bn }

class L10n {
  static AppLanguage current = AppLanguage.en;

  static String t(String key, [AppLanguage? language]) {
    final lang = language ?? current;
    return _values[key]?[lang] ?? _values[key]?[AppLanguage.en] ?? key;
  }

  static String role(UserRole role) {
    switch (role) {
      case UserRole.admin:
        return t('admin');
      case UserRole.teacher:
        return t('teacher');
      case UserRole.student:
        return t('student');
    }
  }

  static String attendance(AttendanceStatus status) {
    switch (status) {
      case AttendanceStatus.present:
        return t('present');
      case AttendanceStatus.late:
        return t('late');
      case AttendanceStatus.absent:
        return t('absent');
      case AttendanceStatus.partial:
        return t('partial');
    }
  }

  static const Map<String, Map<AppLanguage, String>> _values = {
    'app_title': {
      AppLanguage.en: 'GSTU Smart Attendance',
      AppLanguage.bn: 'জিএসটিইউ স্মার্ট উপস্থিতি',
    },
    'tagline': {
      AppLanguage.en: 'BLE proximity attendance',
      AppLanguage.bn: 'বিএলই প্রক্সিমিটি উপস্থিতি',
    },
    'login': {AppLanguage.en: 'Sign in', AppLanguage.bn: 'সাইন ইন'},
    'logout': {AppLanguage.en: 'Sign out', AppLanguage.bn: 'সাইন আউট'},
    'register': {
      AppLanguage.en: 'Create account',
      AppLanguage.bn: 'অ্যাকাউন্ট তৈরি করুন',
    },
    'identifier': {
      AppLanguage.en: 'Student ID / Email',
      AppLanguage.bn: 'শিক্ষার্থী আইডি / ইমেইল',
    },
    'password': {AppLanguage.en: 'Password', AppLanguage.bn: 'পাসওয়ার্ড'},
    'confirm_password': {
      AppLanguage.en: 'Confirm password',
      AppLanguage.bn: 'পাসওয়ার্ড নিশ্চিত করুন',
    },
    'full_name': {AppLanguage.en: 'Full name', AppLanguage.bn: 'সম্পূর্ণ নাম'},
    'student_id': {
      AppLanguage.en: 'Student ID',
      AppLanguage.bn: 'শিক্ষার্থী আইডি',
    },
    'teacher_id': {AppLanguage.en: 'Teacher ID', AppLanguage.bn: 'শিক্ষক আইডি'},
    'email': {AppLanguage.en: 'Email', AppLanguage.bn: 'ইমেইল'},
    'department': {AppLanguage.en: 'Department', AppLanguage.bn: 'বিভাগ'},
    'semester': {AppLanguage.en: 'Semester', AppLanguage.bn: 'সেমিস্টার'},
    'session_label': {
      AppLanguage.en: 'Session / Batch',
      AppLanguage.bn: 'সেশন / ব্যাচ',
    },
    'student': {AppLanguage.en: 'Student', AppLanguage.bn: 'শিক্ষার্থী'},
    'teacher': {AppLanguage.en: 'Teacher', AppLanguage.bn: 'শিক্ষক'},
    'admin': {AppLanguage.en: 'Admin', AppLanguage.bn: 'অ্যাডমিন'},
    'dashboard': {AppLanguage.en: 'Dashboard', AppLanguage.bn: 'ড্যাশবোর্ড'},
    'my_courses': {
      AppLanguage.en: 'My courses',
      AppLanguage.bn: 'আমার কোর্সসমূহ',
    },
    'attendance': {AppLanguage.en: 'Attendance', AppLanguage.bn: 'উপস্থিতি'},
    'attendance_percentage': {
      AppLanguage.en: 'Attendance percentage',
      AppLanguage.bn: 'উপস্থিতির শতাংশ',
    },
    'check_in': {AppLanguage.en: 'Check in', AppLanguage.bn: 'উপস্থিতি দিন'},
    'check_in_now': {
      AppLanguage.en: 'Check in now',
      AppLanguage.bn: 'এখন উপস্থিতি দিন',
    },
    'scanning': {
      AppLanguage.en: 'Scanning for the teacher’s signal…',
      AppLanguage.bn: 'শিক্ষকের সিগন্যাল খোঁজা হচ্ছে…',
    },
    'signal_found': {
      AppLanguage.en: 'Signal found',
      AppLanguage.bn: 'সিগন্যাল পাওয়া গেছে',
    },
    'signal_weak': {
      AppLanguage.en: 'Move closer to the teacher',
      AppLanguage.bn: 'শিক্ষকের কাছে যান',
    },
    'bluetooth_off': {
      AppLanguage.en: 'Bluetooth is off',
      AppLanguage.bn: 'ব্লুটুথ বন্ধ আছে',
    },
    'bluetooth_required': {
      AppLanguage.en: 'Bluetooth permission is required',
      AppLanguage.bn: 'ব্লুটুথ অনুমতি প্রয়োজন',
    },
    'android_12_required': {
      AppLanguage.en: 'BLE check-in requires Android 12 or newer',
      AppLanguage.bn: 'বিএলই উপস্থিতির জন্য অ্যান্ড্রয়েড ১২ বা নতুন প্রয়োজন',
    },
    'present': {AppLanguage.en: 'Present', AppLanguage.bn: 'উপস্থিত'},
    'late': {AppLanguage.en: 'Late', AppLanguage.bn: 'দেরি'},
    'absent': {AppLanguage.en: 'Absent', AppLanguage.bn: 'অনুপস্থিত'},
    'partial': {
      AppLanguage.en: 'Excused / partial',
      AppLanguage.bn: 'আংশিক / অনুমোদিত',
    },
    'active_session': {
      AppLanguage.en: 'Active session',
      AppLanguage.bn: 'চলতি সেশন',
    },
    'no_active_session': {
      AppLanguage.en: 'No active attendance session',
      AppLanguage.bn: 'কোনো চলতি উপস্থিতি সেশন নেই',
    },
    'start_session': {
      AppLanguage.en: 'Start attendance',
      AppLanguage.bn: 'উপস্থিতি শুরু করুন',
    },
    'close_session': {
      AppLanguage.en: 'Close session',
      AppLanguage.bn: 'সেশন বন্ধ করুন',
    },
    'broadcasting': {
      AppLanguage.en: 'BLE signal is live',
      AppLanguage.bn: 'বিএলই সিগন্যাল চালু',
    },
    'not_broadcasting': {
      AppLanguage.en: 'BLE signal is not running',
      AppLanguage.bn: 'বিএলই সিগন্যাল চলছে না',
    },
    'live_attendance': {
      AppLanguage.en: 'Live attendance',
      AppLanguage.bn: 'লাইভ উপস্থিতি',
    },
    'roll_call': {AppLanguage.en: 'Roll call', AppLanguage.bn: 'রোল কল'},
    'manual_mark': {
      AppLanguage.en: 'Manual mark',
      AppLanguage.bn: 'ম্যানুয়াল মার্ক',
    },
    'override_reason': {AppLanguage.en: 'Reason', AppLanguage.bn: 'কারণ'},
    'save': {AppLanguage.en: 'Save', AppLanguage.bn: 'সংরক্ষণ'},
    'cancel': {AppLanguage.en: 'Cancel', AppLanguage.bn: 'বাতিল'},
    'reports': {
      AppLanguage.en: 'Attendance sheet',
      AppLanguage.bn: 'উপস্থিতি শিট',
    },
    'export_csv': {
      AppLanguage.en: 'Export CSV',
      AppLanguage.bn: 'সিএসভি এক্সপোর্ট',
    },
    'export_excel': {
      AppLanguage.en: 'Export Excel',
      AppLanguage.bn: 'এক্সেল এক্সপোর্ট',
    },
    'export_pdf': {
      AppLanguage.en: 'Export PDF',
      AppLanguage.bn: 'পিডিএফ এক্সপোর্ট',
    },
    'threshold': {AppLanguage.en: 'Threshold', AppLanguage.bn: 'থ্রেশহোল্ড'},
    'at_risk': {AppLanguage.en: 'At risk', AppLanguage.bn: 'ঝুঁকিতে'},
    'offline_queue': {
      AppLanguage.en: 'Offline queue',
      AppLanguage.bn: 'অফলাইন সারি',
    },
    'sync_now': {AppLanguage.en: 'Sync now', AppLanguage.bn: 'এখনই সিঙ্ক করুন'},
    'queued': {
      AppLanguage.en: 'Saved offline. It will sync automatically.',
      AppLanguage.bn: 'অফলাইনে সংরক্ষিত। স্বয়ংক্রিয়ভাবে সিঙ্ক হবে।',
    },
    'device': {AppLanguage.en: 'Device', AppLanguage.bn: 'ডিভাইস'},
    'bind_device': {
      AppLanguage.en: 'Bind this device',
      AppLanguage.bn: 'এই ডিভাইস সংযুক্ত করুন',
    },
    'device_bound': {
      AppLanguage.en: 'Device bound',
      AppLanguage.bn: 'ডিভাইস সংযুক্ত',
    },
    'device_pending': {
      AppLanguage.en: 'Device approval pending',
      AppLanguage.bn: 'ডিভাইস অনুমোদন অপেক্ষমাণ',
    },
    'settings': {AppLanguage.en: 'Settings', AppLanguage.bn: 'সেটিংস'},
    'language': {AppLanguage.en: 'Language', AppLanguage.bn: 'ভাষা'},
    'pending_approvals': {
      AppLanguage.en: 'Pending approvals',
      AppLanguage.bn: 'অপেক্ষমাণ অনুমোদন',
    },
    'approve': {AppLanguage.en: 'Approve', AppLanguage.bn: 'অনুমোদন'},
    'reject': {AppLanguage.en: 'Reject', AppLanguage.bn: 'প্রত্যাখ্যান'},
    'valid_ids': {
      AppLanguage.en: 'Valid student IDs',
      AppLanguage.bn: 'বৈধ শিক্ষার্থী আইডি',
    },
    'import_csv': {
      AppLanguage.en: 'Import CSV',
      AppLanguage.bn: 'সিএসভি ইমপোর্ট',
    },
    'promotion': {
      AppLanguage.en: 'Semester promotion',
      AppLanguage.bn: 'সেমিস্টার প্রমোশন',
    },
    'promote': {
      AppLanguage.en: 'Promote students',
      AppLanguage.bn: 'শিক্ষার্থী প্রমোশন',
    },
    'from_semester': {
      AppLanguage.en: 'From semester',
      AppLanguage.bn: 'শুরু সেমিস্টার',
    },
    'to_semester': {
      AppLanguage.en: 'To semester',
      AppLanguage.bn: 'শেষ সেমিস্টার',
    },
    'preview': {AppLanguage.en: 'Preview', AppLanguage.bn: 'প্রিভিউ'},
    'confirm': {AppLanguage.en: 'Confirm', AppLanguage.bn: 'নিশ্চিত করুন'},
    'devices': {
      AppLanguage.en: 'Device requests',
      AppLanguage.bn: 'ডিভাইস অনুরোধ',
    },
    'audit_logs': {AppLanguage.en: 'Audit logs', AppLanguage.bn: 'নিরীক্ষা লগ'},
    'no_data': {
      AppLanguage.en: 'Nothing here yet',
      AppLanguage.bn: 'এখনো কিছু নেই',
    },
    'retry': {AppLanguage.en: 'Retry', AppLanguage.bn: 'আবার চেষ্টা করুন'},
    'error': {
      AppLanguage.en: 'Something went wrong',
      AppLanguage.bn: 'কিছু সমস্যা হয়েছে',
    },
    'demo_mode': {AppLanguage.en: 'Demo mode', AppLanguage.bn: 'ডেমো মোড'},
    'demo_hint': {
      AppLanguage.en: 'Demo accounts: admin@gstu.edu.bd / admin123',
      AppLanguage.bn: 'ডেমো অ্যাকাউন্ট: admin@gstu.edu.bd / admin123',
    },
    'create_course': {
      AppLanguage.en: 'Create course',
      AppLanguage.bn: 'কোর্স তৈরি করুন',
    },
    'course_code': {AppLanguage.en: 'Course code', AppLanguage.bn: 'কোর্স কোড'},
    'course_title': {
      AppLanguage.en: 'Course title',
      AppLanguage.bn: 'কোর্সের নাম',
    },
    'section': {AppLanguage.en: 'Section', AppLanguage.bn: 'সেকশন'},
    'room': {AppLanguage.en: 'Room', AppLanguage.bn: 'রুম'},
    'schedule': {AppLanguage.en: 'Schedule', AppLanguage.bn: 'সময়সূচি'},
    'term': {AppLanguage.en: 'Term', AppLanguage.bn: 'টার্ম'},
    'students': {AppLanguage.en: 'students', AppLanguage.bn: 'শিক্ষার্থী'},
    'loading': {AppLanguage.en: 'Loading…', AppLanguage.bn: 'লোড হচ্ছে…'},
    'profile': {AppLanguage.en: 'Profile', AppLanguage.bn: 'প্রোফাইল'},
    'manage': {AppLanguage.en: 'Manage', AppLanguage.bn: 'পরিচালনা'},
    'sheets': {AppLanguage.en: 'Sheets', AppLanguage.bn: 'শিট'},
    'overview': {AppLanguage.en: 'Overview', AppLanguage.bn: 'সারসংক্ষেপ'},
    'quick_start_attendance': {
      AppLanguage.en: 'Start Class Attendance',
      AppLanguage.bn: 'ক্লাস উপস্থিতি চালু করুন',
    },
    'start_ble_signal': {
      AppLanguage.en: 'Start BLE Signal',
      AppLanguage.bn: 'বিএলই সিগন্যাল চালু করুন',
    },
    'restart_ble_signal': {
      AppLanguage.en: 'Restart BLE Signal',
      AppLanguage.bn: 'বিএলই সিগন্যাল পুনরায় চালু করুন',
    },
    'mark_present': {
      AppLanguage.en: 'Mark Present',
      AppLanguage.bn: 'উপস্থিতি নিশ্চিত করুন',
    },
    'outside_classroom': {
      AppLanguage.en: 'Outside classroom or weak signal',
      AppLanguage.bn: 'ক্লাসরুমের বাইরে বা সিগন্যাল দুর্বল',
    },
    'ready_to_mark': {
      AppLanguage.en: 'Inside classroom — tap Present',
      AppLanguage.bn: 'ক্লাসরুমের ভেতরে — উপস্থিতি দিন',
    },
    'account_status': {
      AppLanguage.en: 'Account status',
      AppLanguage.bn: 'অ্যাকাউন্টের অবস্থা',
    },
    'active_status': {AppLanguage.en: 'Active', AppLanguage.bn: 'সক্রিয়'},
    'admin_panel': {
      AppLanguage.en: 'Admin Panel',
      AppLanguage.bn: 'অ্যাডমিন প্যানেল',
    },
    'teacher_panel': {
      AppLanguage.en: 'Teacher Panel',
      AppLanguage.bn: 'শিক্ষক প্যানেল',
    },
    'student_panel': {
      AppLanguage.en: 'Student Panel',
      AppLanguage.bn: 'শিক্ষার্থী প্যানেল',
    },
  };
}
