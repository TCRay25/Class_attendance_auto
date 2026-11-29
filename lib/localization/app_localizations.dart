enum AppLanguage { en, bn }

class AppLocalizations {
  static AppLanguage currentLanguage = AppLanguage.en;

  static final Map<String, Map<AppLanguage, String>> _localizedValues = {
    'app_title': {
      AppLanguage.en: 'GSTU Smart Attendance',
      AppLanguage.bn: 'জিএসটিইউ স্মার্ট উপস্থিতি',
    },
    'tagline': {
      AppLanguage.en: 'Indoor Proximity & Anti-Spoofing Attendance System',
      AppLanguage.bn: 'ইনডোর প্রক্সিমিটি ও ভুয়া-উপস্থিতি প্রতিরোধক ব্যবস্থা',
    },
    'login': {
      AppLanguage.en: 'Login',
      AppLanguage.bn: 'লগইন করুন',
    },
    'register': {
      AppLanguage.en: 'Register',
      AppLanguage.bn: 'নিবন্ধন করুন',
    },
    'email': {
      AppLanguage.en: 'Email Address',
      AppLanguage.bn: 'ইমেইল ঠিকানা',
    },
    'password': {
      AppLanguage.en: 'Password',
      AppLanguage.bn: 'পাসওয়ার্ড',
    },
    'role': {
      AppLanguage.en: 'Role',
      AppLanguage.bn: 'পদবী / ভূমিকা',
    },
    'teacher': {
      AppLanguage.en: 'Teacher',
      AppLanguage.bn: 'শিক্ষক',
    },
    'student': {
      AppLanguage.en: 'Student',
      AppLanguage.bn: 'শিক্ষার্থী',
    },
    'admin': {
      AppLanguage.en: 'Admin',
      AppLanguage.bn: 'অ্যাডমিন',
    },
    'student_id': {
      AppLanguage.en: 'Student ID / Teacher ID',
      AppLanguage.bn: 'শিক্ষার্থী আইডি / শিক্ষক আইডি',
    },
    'full_name': {
      AppLanguage.en: 'Full Name',
      AppLanguage.bn: 'সম্পূর্ণ নাম',
    },
    'dashboard': {
      AppLanguage.en: 'Dashboard',
      AppLanguage.bn: 'ড্যাশবোর্ড',
    },
    'my_courses': {
      AppLanguage.en: 'My Courses',
      AppLanguage.bn: 'আমার কোর্সসমূহ',
    },
    'start_session': {
      AppLanguage.en: 'Start Attendance Session',
      AppLanguage.bn: 'উপস্থিতি সেশন শুরু করুন',
    },
    'session_duration': {
      AppLanguage.en: 'Session Duration (Minutes)',
      AppLanguage.bn: 'সেশনের সময়কাল (মিনিট)',
    },
    'active_session': {
      AppLanguage.en: 'Active Attendance Session',
      AppLanguage.bn: 'চলতি উপস্থিতি সেশন',
    },
    'radar': {
      AppLanguage.en: 'Live Attendance Radar',
      AppLanguage.bn: 'লাইভ উপস্থিতি রাডার',
    },
    'present': {
      AppLanguage.en: 'Present',
      AppLanguage.bn: 'উপস্থিত',
    },
    'late': {
      AppLanguage.en: 'Late',
      AppLanguage.bn: 'দেরি',
    },
    'partial': {
      AppLanguage.en: 'Partial (Left Early)',
      AppLanguage.bn: 'আংশিক (পূর্বে প্রস্থান)',
    },
    'absent': {
      AppLanguage.en: 'Absent',
      AppLanguage.bn: 'অনুপস্থিত',
    },
    'check_in': {
      AppLanguage.en: 'Check In Now',
      AppLanguage.bn: 'এখন উপস্থিতি দিন',
    },
    'scan_qr': {
      AppLanguage.en: 'Scan Dynamic QR',
      AppLanguage.bn: 'ডায়নামিক কিউআর স্ক্যান করুন',
    },
    'enter_code': {
      AppLanguage.en: 'Or Enter 6-Digit Code',
      AppLanguage.bn: 'অথবা ৬ ডিজিটের কোড লিখুন',
    },
    'code_rotates_in': {
      AppLanguage.en: 'Code rotates in',
      AppLanguage.bn: 'কোড পরিবর্তিত হবে',
    },
    'seconds': {
      AppLanguage.en: 'seconds',
      AppLanguage.bn: 'সেকেন্ডে',
    },
    'manual_override': {
      AppLanguage.en: 'Manual Override',
      AppLanguage.bn: 'ম্যানুয়াল পরিবর্তন',
    },
    'override_reason': {
      AppLanguage.en: 'Reason for Override',
      AppLanguage.bn: 'পরিবর্তনের কারণ',
    },
    'device_bound': {
      AppLanguage.en: 'Device Bound',
      AppLanguage.bn: 'ডিভাইস সংযুক্ত',
    },
    'offline_queue': {
      AppLanguage.en: 'Offline Sync Queue',
      AppLanguage.bn: 'অফলাইন সিঙ্ক সারি',
    },
    'sync_now': {
      AppLanguage.en: 'Sync Now',
      AppLanguage.bn: 'এখনই সিঙ্ক করুন',
    },
    'reports': {
      AppLanguage.en: 'Attendance Reports',
      AppLanguage.bn: 'উপস্থিতির রিপোর্ট',
    },
    'audit_logs': {
      AppLanguage.en: 'Audit Logs',
      AppLanguage.bn: 'নিরীক্ষা লগ',
    },
    'switch_language': {
      AppLanguage.en: 'বাংলা',
      AppLanguage.bn: 'English',
    },
  };

  static String tr(String key) {
    final entry = _localizedValues[key];
    if (entry == null) return key;
    return entry[currentLanguage] ?? entry[AppLanguage.en] ?? key;
  }

  static void toggleLanguage() {
    currentLanguage = (currentLanguage == AppLanguage.en) ? AppLanguage.bn : AppLanguage.en;
  }
}
