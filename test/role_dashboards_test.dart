import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/theme.dart';
import 'package:gstu_attendence/data/demo_repository.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/screens/admin/admin_home_screen.dart';
import 'package:gstu_attendence/screens/student/student_home_screen.dart';
import 'package:gstu_attendence/screens/teacher/teacher_home_screen.dart';
import 'package:gstu_attendence/services/app_state.dart';
import 'package:gstu_attendence/services/device_identity_service.dart';
import 'package:gstu_attendence/services/indoor_positioning_service.dart';
import 'package:gstu_attendence/services/integrity_service.dart';
import 'package:gstu_attendence/services/offline_queue.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeDeviceIdentityService extends DeviceIdentityService {
  @override
  Future<String> getOrCreateSecret() async => 'test-device-secret';

  @override
  Future<DeviceProfile> profile() async => const DeviceProfile(
        fingerprintHash: 'test-fingerprint-hash',
        platform: 'android',
        model: 'Test Phone',
        osVersion: 'Android 14',
        secret: 'test-device-secret',
      );

  @override
  Future<String> sign(String payload) async => 'signed:$payload';

  @override
  Future<int?> androidSdkInt() async => 34;
}

Future<AppState> _createState(String identifier, String password) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final identity = _FakeDeviceIdentityService();
  final state = AppState(
    repository: DemoRepository(),
    identity: identity,
    integrity: IntegrityService(),
    offlineQueue: OfflineQueue(prefs),
    preferences: prefs,
    indoorPositioning: IndoorPositioningService(),
  );
  await state.initialize();
  await state.login(identifier: identifier, password: password);
  return state;
}

Widget _wrap(AppState state, Widget home) {
  return ChangeNotifierProvider.value(
    value: state,
    child: MaterialApp(theme: AppTheme.light, home: home),
  );
}

void main() {
  testWidgets('Admin panel has room management, no Settings, and Edit Profile', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('admin@gstu.edu.bd', 'admin123'),
    );
    await tester.pumpWidget(_wrap(state!, const AdminHomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Buildings & rooms'), findsWidgets);

    await tester.tap(find.text('Manage').last);
    await tester.pumpAndSettle();
    expect(find.text('Indoor location rules'), findsOneWidget);
    expect(find.text('Users & roles'), findsOneWidget);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Edit profile'), findsWidgets);
    expect(find.text('System Administrator'), findsWidgets);
  });

  testWidgets('Teacher panel has room-based attendance and Edit Profile', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('teacher@gstu.edu.bd', 'teacher123'),
    );
    await tester.pumpWidget(_wrap(state!, const TeacherHomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Start Class Attendance'), findsOneWidget);
    expect(find.text('Start attendance'), findsWidgets);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Edit profile'), findsWidgets);
    expect(find.text('Dr. Mahmudur Rahman'), findsWidgets);
    expect(find.text('T-1001'), findsOneWidget);
  });

  testWidgets('Student panel has Check in, no Settings, and Edit Profile', (
    tester,
  ) async {
    final state = await tester.runAsync(
      () => _createState('2021001', 'student123'),
    );
    await tester.pumpWidget(_wrap(state!, const StudentHomeScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('My courses'), findsWidgets);
    expect(find.text('Check in'), findsWidgets);

    await tester.tap(find.text('Profile').last);
    await tester.pumpAndSettle();

    expect(find.text('Settings'), findsNothing);
    expect(find.text('Edit profile'), findsWidgets);
    expect(find.text('Ayesha Siddika'), findsWidgets);
    expect(find.text('2021001'), findsOneWidget);

    await tester.tap(find.text('Edit profile').first);
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
  });
}
