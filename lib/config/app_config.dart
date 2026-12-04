class AppConfig {
  static const String supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
  );
  static const String institutionName = String.fromEnvironment(
    'INSTITUTION_NAME',
    defaultValue: 'Gopalganj Science and Technology University',
  );
  static const String institutionShortName = String.fromEnvironment(
    'INSTITUTION_SHORT_NAME',
    defaultValue: 'GSTU',
  );
  static const String timezone = String.fromEnvironment(
    'INSTITUTION_TIMEZONE',
    defaultValue: 'Asia/Dhaka',
  );
  static const String androidPackageName = String.fromEnvironment(
    'ANDROID_PACKAGE_NAME',
    defaultValue: 'com.example.gstu_attendence',
  );
  static const int playIntegrityCloudProjectNumber = int.fromEnvironment(
    'PLAY_INTEGRITY_CLOUD_PROJECT_NUMBER',
    defaultValue: 0,
  );

  static const int offlineGraceSeconds = 300;
  static const int lateAfterMinutes = 10;
  static const int attendanceThreshold = 75;
  static const int maxSessionHours = 3;
  static const double defaultMinConfidenceScore = 0.65;
  static const int defaultRssiToleranceDb = 12;

  static const bool _forceDemo = bool.fromEnvironment('DEMO_MODE');

  static bool get hasSupabase =>
      supabaseUrl.trim().isNotEmpty && supabaseAnonKey.trim().isNotEmpty;

  static bool get demoMode => _forceDemo || !hasSupabase;

  static bool get hasPlayIntegrity => playIntegrityCloudProjectNumber > 0;
}
