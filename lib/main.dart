import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'core/theme.dart';
import 'data/demo_repository.dart';
import 'data/supabase_repository.dart';
import 'screens/splash_screen.dart';
import 'services/app_state.dart';
import 'services/ble_advertiser_service.dart';
import 'services/ble_scanner_service.dart';
import 'services/device_identity_service.dart';
import 'services/integrity_service.dart';
import 'services/offline_queue.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final preferences = await SharedPreferences.getInstance();

  if (!AppConfig.demoMode) {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabaseAnonKey,
    );
  }

  final repository = AppConfig.demoMode
      ? DemoRepository()
      : SupabaseRepository(Supabase.instance.client);
  final identity = DeviceIdentityService();
  final appState = AppState(
    repository: repository,
    identity: identity,
    integrity: IntegrityService(),
    offlineQueue: OfflineQueue(preferences),
    preferences: preferences,
    scanner: BleScannerService(identity),
    advertiser: BleAdvertiserService(),
  );

  runApp(
    ChangeNotifierProvider.value(
      value: appState,
      child: const SmartAttendanceApp(),
    ),
  );
}

class SmartAttendanceApp extends StatelessWidget {
  const SmartAttendanceApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'GSTU Smart Attendance',
      theme: AppTheme.light,
      home: const SplashScreen(),
    );
  }
}
