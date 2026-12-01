import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../auth/login_screen.dart';
import 'device_binding_screen.dart';
import 'widgets.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final language = app.language;
    final user = app.user;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('settings', language))),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          if (user != null)
            SectionCard(
              title: user.fullName,
              subtitle: user.isStudent
                  ? '${user.studentId} · ${user.departmentName}'
                  : user.isTeacher
                  ? '${user.teacherId} · ${user.departmentName}'
                  : user.email,
              child: Column(
                children: [
                  _InfoRow(
                    icon: Icons.verified_user_outlined,
                    label: 'Role',
                    value: L10n.role(user.role),
                  ),
                  if (user.isStudent)
                    _InfoRow(
                      icon: Icons.layers_outlined,
                      label: 'Semester',
                      value: user.semesterName,
                    ),
                  _InfoRow(
                    icon: Icons.smartphone_outlined,
                    label: L10n.t('device', language),
                    value: _deviceLabel(user.deviceStatus, language),
                  ),
                ],
              ),
            ),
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
          SectionCard(
            title: L10n.t('device', language),
            child: Column(
              children: [
                InfoBanner(
                  message: user?.deviceStatus == DeviceStatus.approved
                      ? 'This phone is bound to your account. Changing phones requires admin approval.'
                      : 'Bind this phone to protect your attendance from proxy check-ins.',
                  icon: user?.deviceStatus == DeviceStatus.approved
                      ? Icons.verified_rounded
                      : Icons.shield_outlined,
                  color: user?.deviceStatus == DeviceStatus.approved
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
                  icon: const Icon(Icons.phonelink_lock_rounded),
                  label: Text(L10n.t('bind_device', language)),
                ),
              ],
            ),
          ),
          if (app.offlineCount > 0) ...[
            const SizedBox(height: 14),
            SectionCard(
              title: L10n.t('offline_queue', language),
              subtitle: '${app.offlineCount} proof(s) waiting',
              child: OutlinedButton.icon(
                onPressed: () async {
                  final synced = await app.syncOffline();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('$synced proof(s) synced.')),
                  );
                },
                icon: const Icon(Icons.sync_rounded),
                label: Text(L10n.t('sync_now', language)),
              ),
            ),
          ],
          if (app.isDemo) ...[
            const SizedBox(height: 14),
            const InfoBanner(
              message: 'Demo mode is active. All data is stored locally on this device.',
              icon: Icons.science_outlined,
              color: AppColors.accent,
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.tonalIcon(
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
      ),
    );
  }

  String _deviceLabel(DeviceStatus status, AppLanguage language) {
    switch (status) {
      case DeviceStatus.approved:
        return L10n.t('device_bound', language);
      case DeviceStatus.pending:
        return L10n.t('device_pending', language);
      case DeviceStatus.rejected:
      case DeviceStatus.revoked:
        return 'Device not approved';
      case DeviceStatus.none:
        return 'Not bound';
    }
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 20, color: Colors.black45),
          const SizedBox(width: 10),
          Text(label, style: const TextStyle(color: Colors.black54)),
          const Spacer(),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
