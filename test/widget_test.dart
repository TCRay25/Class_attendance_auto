import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/main.dart';
import 'package:gstu_attendence/screens/splash_screen.dart';

void main() {
  testWidgets('App renders splash screen initially', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.byType(SplashScreen), findsOneWidget);
    expect(find.text('GSTU Attendance'), findsOneWidget);

    // Advance time past the splash screen timer duration
    await tester.pumpAndSettle(const Duration(seconds: 3));
  });
}
