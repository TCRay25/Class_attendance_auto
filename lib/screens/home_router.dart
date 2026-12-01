import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/domain.dart';
import '../services/app_state.dart';
import 'admin/admin_home_screen.dart';
import 'auth/login_screen.dart';
import 'student/student_home_screen.dart';
import 'teacher/teacher_home_screen.dart';

class HomeRouter extends StatelessWidget {
  const HomeRouter({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user;
    if (user == null) return const LoginScreen();
    switch (user.role) {
      case UserRole.admin:
        return const AdminHomeScreen();
      case UserRole.teacher:
        return const TeacherHomeScreen();
      case UserRole.student:
        return const StudentHomeScreen();
    }
  }
}
