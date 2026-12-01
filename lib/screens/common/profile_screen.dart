import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../auth/login_screen.dart';
import 'device_binding_screen.dart';
import 'offline_queue_screen.dart';
import 'settings_screen.dart';
import 'widgets.dart';

class ProfileBody extends StatelessWidget {
  const ProfileBody({super.key, this.showAppBar = false});

  final bool showAppBar;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;

    if (user == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final heroColors = user.isAdmin
        ? const [AppColors.adminNavy, AppColors.adminNavyDark]
        : const [AppColors.primary, AppColors.primaryDark];

    final content = ListView(
      padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
      children: [
        HeroGradientCard(
          colors: heroColors,
          child: Column(
            children: [
              CircleAvatar(
                radius: 38,
                backgroundColor: Colors.white.withValues(alpha: 0.18),
                child: Text(
                  _initials(user.fullName),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                user.fullName,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                user.email,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
                child: Text(
                  L10n.role(user.role).toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SectionCard(
          title: L10n.t('profile', language),
          child: Column(
            children: [
              _ProfileRow(
                icon: Icons.verified_user_outlined,
                label: L10n.t('account_status', language),
                value: L10n.t('active_status', language),
                valueColor: AppColors.present,
              ),
              if (user.isStudent) ...[
                _ProfileRow(
                  icon: Icons.badge_outlined,
                  label: L10n.t('student_id', language),
                  value: user.studentId.isEmpty ? '—' : user.studentId,
                ),
                _ProfileRow(
                  icon: Icons.apartment_rounded,
                  label: L10n.t('department', language),
                  value: user.departmentName.isEmpty ? '—' : user.departmentName,
                ),
                _ProfileRow(
                  icon: Icons.layers_outlined,
                  label: L10n.t('semester', language),
                  value: user.semesterName.isEmpty ? '—' : user.semesterName,
                ),
                _ProfileRow(
                  icon: Icons.calendar_today_outlined,
                  label: L10n.t('session_label', language),
                  value: user.sessionLabel.isEmpty ? '—' : user.sessionLabel,
                ),
              ],
              if (user.isTeacher) ...[
                _ProfileRow(
                  icon: Icons.badge_outlined,
                  label: L10n.t('teacher_id', language),
                  value: user.teacherId.isEmpty ? '—' : user.teacherId,
                ),
                _ProfileRow(
                  icon: Icons.apartment_rounded,
                  label: L10n.t('department', language),
                  value: user.departmentName.isEmpty ? '—' : user.departmentName,
                ),
              ],
              if (user.isAdmin)
                _ProfileRow(
                  icon: Icons.admin_panel_settings_outlined,
                  label: 'Role',
                  value: 'University System Administrator',
                ),
            ],
          ),
        ),
        if (user.isStudent) ...[
          const SizedBox(height: 14),
          SectionCard(
            title: L10n.t('device', language),
            child: Column(
              children: [
                InfoBanner(
                  message: user.deviceStatus == DeviceStatus.approved
                      ? 'This phone is bound to your account. Changing phones requires admin approval.'
                      : 'Bind this phone before marking attendance.',
                  icon: user.deviceStatus == DeviceStatus.approved
                      ? Icons.phonelink_lock_rounded
                      : Icons.warning_amber_rounded,
                  color: user.deviceStatus == DeviceStatus.approved
                      ? AppColors.present
                      : AppColors.late,
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const DeviceBindingScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.smartphone_rounded),
                  label: Text(L10n.t('bind_device', language)),
                ),
              ],
            ),
          ),
          if (app.offlineCount > 0) ...[
            const SizedBox(height: 14),
            SectionCard(
              title: L10n.t('offline_queue', language),
              subtitle: '${app.offlineCount} proof(s) waiting to sync',
              child: OutlinedButton.icon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const OfflineQueueScreen(),
                    ),
                  );
                },
                icon: const Icon(Icons.cloud_upload_outlined),
                label: Text(L10n.t('sync_now', language)),
              ),
            ),
          ],
        ],
        const SizedBox(height: 14),
        SectionCard(
          title: L10n.t('language', language),
          child: SegmentedButton<AppLanguage>(
            segments: const [
              ButtonSegment(value: AppLanguage.en, label: Text('English')),
              ButtonSegment(value: AppLanguage.bn, label: Text('বাংলা')),
            ],
            selected: {language},
            onSelectionChanged: (value) => app.setLanguage(value.first),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: ListTile(
            leading: const Icon(Icons.settings_outlined),
            title: Text(L10n.t('settings', language)),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SettingsScreen()),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.absent.withValues(alpha: 0.1),
            foregroundColor: AppColors.absent,
          ),
          onPressed: () async {
            await app.logout();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
              (_) => false,
            );
          },
          icon: const Icon(Icons.logout_rounded),
          label: Text(L10n.t('logout', language)),
        ),
      ],
    );

    if (!showAppBar) return content;

    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('profile', language))),
      body: content,
    );
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

class _ProfileRow extends StatelessWidget {
  const _ProfileRow({
    required this.icon,
    required this.label,
    required this.value,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, size: 19, color: AppColors.muted),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(color: AppColors.muted)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: valueColor ?? AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
