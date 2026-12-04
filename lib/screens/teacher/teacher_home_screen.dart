import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/profile_screen.dart';
import '../common/widgets.dart';
import 'attendance_sheet_screen.dart';
import 'create_course_screen.dart';
import 'teacher_session_screen.dart';

class TeacherHomeScreen extends StatefulWidget {
  const TeacherHomeScreen({super.key});

  @override
  State<TeacherHomeScreen> createState() => _TeacherHomeScreenState();
}

class _TeacherHomeScreenState extends State<TeacherHomeScreen> {
  int _tabIndex = 0;
  late Future<List<Course>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Course>> _load() =>
      context.read<AppState>().repository.myCourses();

  Future<void> _refresh() async {
    setState(() => _future = _load());
    await _future;
  }

  Future<void> _quickStartAttendance(List<Course> courses) async {
    if (courses.isEmpty) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const CreateCourseScreen()),
      );
      await _refresh();
      return;
    }
    if (courses.length == 1) {
      await _startSession(courses.first);
      return;
    }

    final selected = await showModalBottomSheet<Course>(
      context: context,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 4, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                L10n.t(
                  'quick_start_attendance',
                  context.read<AppState>().language,
                ),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Select a course to start room-based indoor attendance',
                style: TextStyle(color: AppColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 14),
              ...courses.map(
                (course) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Card(
                    child: ListTile(
                      leading: CircleAvatar(
                        backgroundColor: AppColors.primarySoft,
                        child: const Icon(
                          Icons.meeting_room_outlined,
                          color: AppColors.primary,
                        ),
                      ),
                      title: Text(
                        '${course.code} · ${course.title}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${course.semesterName} · Room ${course.room}',
                      ),
                      trailing: const Icon(Icons.play_arrow_rounded),
                      onTap: () => Navigator.pop(context, course),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      await _startSession(selected);
    }
  }

  Future<void> _startSession(Course course) async {
    final app = context.read<AppState>();
    List<Room> availableRooms = const [];
    try {
      availableRooms = await app.repository.rooms();
    } catch (_) {}
    if (!mounted) return;

    String? selectedRoomId = course.roomId;
    if (selectedRoomId == null && availableRooms.isNotEmpty) {
      final byCode = availableRooms.cast<Room?>().firstWhere(
        (r) => r?.code.toLowerCase() == course.room.toLowerCase(),
        orElse: () => availableRooms.first,
      );
      selectedRoomId = byCode?.id;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setInner) => AlertDialog(
          title: Text('Start ${course.code}?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Select the classroom for indoor location detection. '
                'Any previous open session for this course will be closed.',
              ),
              if (availableRooms.isNotEmpty) ...[
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: selectedRoomId,
                  decoration: const InputDecoration(
                    labelText: 'Classroom',
                    prefixIcon: Icon(Icons.meeting_room_outlined),
                  ),
                  items: availableRooms
                      .map(
                        (r) => DropdownMenuItem(
                          value: r.id,
                          child: Text('Room ${r.code} · ${r.name}'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setInner(() => selectedRoomId = v),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Start'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    try {
      final session = await app.repository.startSession(
        course.id,
        roomId: selectedRoomId,
      );
      final selectedRoom = selectedRoomId == null
          ? null
          : availableRooms.cast<Room?>().firstWhere(
              (r) => r?.id == selectedRoomId,
              orElse: () => null,
            );
      if (!mounted) return;
      await Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => TeacherSessionScreen(
            course: course,
            initialSession: session,
            room: selectedRoom,
          ),
        ),
      );
      await _refresh();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;

    final titles = [
      L10n.t('teacher_panel', language),
      L10n.t('reports', language),
      L10n.t('profile', language),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(titles[_tabIndex]),
        actions: [
          const LanguageToggleChip(),
          if (_tabIndex != 2)
            ProfileIconButton(onTap: () => setState(() => _tabIndex = 2)),
        ],
      ),
      floatingActionButton: _tabIndex == 0
          ? FloatingActionButton.extended(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CreateCourseScreen()),
                );
                await _refresh();
              },
              icon: const Icon(Icons.add_rounded),
              label: Text(L10n.t('create_course', language)),
            )
          : null,
      body: _tabIndex == 2
          ? const ProfileBody()
          : RefreshIndicator(
              onRefresh: _refresh,
              child: FutureBuilder<List<Course>>(
                future: _future,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting &&
                      !snapshot.hasData) {
                    return const LoadingView();
                  }
                  if (snapshot.hasError) {
                    return ErrorView(
                      message: snapshot.error.toString(),
                      onRetry: _refresh,
                    );
                  }
                  final courses = snapshot.data ?? const [];

                  if (_tabIndex == 1) {
                    return _buildSheetsTab(courses, language);
                  }
                  return _buildHomeTab(user, courses, language);
                },
              ),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tabIndex,
        onDestinationSelected: (idx) => setState(() => _tabIndex = idx),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.dashboard_outlined),
            selectedIcon: const Icon(Icons.dashboard_rounded),
            label: L10n.t('dashboard', language),
          ),
          NavigationDestination(
            icon: const Icon(Icons.table_chart_outlined),
            selectedIcon: const Icon(Icons.table_chart_rounded),
            label: L10n.t('sheets', language),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline_rounded),
            selectedIcon: const Icon(Icons.person_rounded),
            label: L10n.t('profile', language),
          ),
        ],
      ),
    );
  }

  Widget _buildHomeTab(
    AppUser? user,
    List<Course> courses,
    AppLanguage language,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 100),
      children: [
        HeroGradientCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 24,
                    backgroundColor: Colors.white.withValues(alpha: 0.18),
                    child: Text(
                      Fmt.initials(user?.fullName ?? 'T'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.fullName ?? 'Teacher',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          '${user?.teacherId ?? ''} · ${user?.departmentName ?? ''}',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: AppColors.primaryDark,
                  minimumSize: const Size.fromHeight(48),
                ),
                onPressed: () => _quickStartAttendance(courses),
                icon: const Icon(Icons.my_location_rounded),
                label: Text(
                  courses.isEmpty
                      ? L10n.t('create_course', language)
                      : L10n.t('quick_start_attendance', language),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Text(
              L10n.t('my_courses', language),
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const Spacer(),
            Text(
              '${courses.length} course(s)',
              style: const TextStyle(color: AppColors.muted, fontSize: 12),
            ),
          ],
        ),
        const SizedBox(height: 10),
        if (courses.isEmpty)
          EmptyState(
            icon: Icons.menu_book_outlined,
            message: 'No courses yet. Create one to start attendance.',
            action: FilledButton.tonal(
              onPressed: () async {
                await Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const CreateCourseScreen()),
                );
                await _refresh();
              },
              child: Text(L10n.t('create_course', language)),
            ),
          )
        else
          ...courses.map(
            (course) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _TeacherCourseCard(
                course: course,
                language: language,
                onStart: () => _startSession(course),
                onSheet: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => AttendanceSheetScreen(course: course),
                    ),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildSheetsTab(List<Course> courses, AppLanguage language) {
    if (courses.isEmpty) {
      return const EmptyState(
        icon: Icons.table_chart_outlined,
        message: 'Create a course first to view attendance sheets.',
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: courses
          .map(
            (course) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Card(
                child: ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 8,
                  ),
                  leading: CircleAvatar(
                    backgroundColor: AppColors.primarySoft,
                    child: const Icon(
                      Icons.table_chart_outlined,
                      color: AppColors.primary,
                    ),
                  ),
                  title: Text(
                    '${course.code} · ${course.title}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    '${course.termName} · ${course.studentCount} ${L10n.t('students', language)}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => AttendanceSheetScreen(course: course),
                      ),
                    );
                  },
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _TeacherCourseCard extends StatelessWidget {
  const _TeacherCourseCard({
    required this.course,
    required this.language,
    required this.onStart,
    required this.onSheet,
  });

  final Course course;
  final AppLanguage language;
  final VoidCallback onStart;
  final VoidCallback onSheet;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    course.code,
                    style: const TextStyle(
                      color: AppColors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  course.termName,
                  style: const TextStyle(color: AppColors.muted, fontSize: 12),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.05),
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '${course.studentCount} ${L10n.t('students', language)}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              course.title,
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.schedule_rounded,
                  size: 15,
                  color: AppColors.muted,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${course.schedule} · Room ${course.room} · ${course.semesterName}',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  flex: 3,
                  child: FilledButton.icon(
                    onPressed: onStart,
                    icon: const Icon(Icons.my_location_rounded, size: 18),
                    label: Text(L10n.t('start_session', language)),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: OutlinedButton.icon(
                    onPressed: onSheet,
                    icon: const Icon(Icons.table_chart_outlined, size: 18),
                    label: Text(L10n.t('sheets', language)),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
