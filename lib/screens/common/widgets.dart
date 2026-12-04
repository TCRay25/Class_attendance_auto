import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../auth/login_screen.dart';
import '../common/profile_screen.dart';

class LanguageToggleChip extends StatelessWidget {
  const LanguageToggleChip({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final isBn = app.language == AppLanguage.bn;
    return Padding(
      padding: const EdgeInsets.only(right: 4),
      child: ActionChip(
        avatar: const Icon(
          Icons.translate_rounded,
          size: 15,
          color: AppColors.primary,
        ),
        label: Text(
          isBn ? 'EN' : 'বাংলা',
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 12,
            color: AppColors.primary,
          ),
        ),
        backgroundColor: AppColors.primarySoft,
        side: BorderSide.none,
        visualDensity: VisualDensity.compact,
        onPressed: () {
          app.setLanguage(isBn ? AppLanguage.en : AppLanguage.bn);
        },
      ),
    );
  }
}

class ProfileIconButton extends StatelessWidget {
  const ProfileIconButton({super.key, this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AppState>().user;
    return IconButton(
      tooltip: L10n.t('profile', context.watch<AppState>().language),
      onPressed:
          onTap ??
          () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const Scaffold(body: ProfileBody(showAppBar: true)),
              ),
            );
          },
      icon: PersonAvatar(name: user?.fullName ?? 'U', radius: 16),
    );
  }
}

class HeroGradientCard extends StatelessWidget {
  const HeroGradientCard({
    super.key,
    required this.child,
    this.colors = const [AppColors.primaryDark, AppColors.primary],
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final List<Color> colors;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: colors,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: colors.first.withValues(alpha: 0.22),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: child,
    );
  }
}

/// Shared architectural room visualization used consistently in Admin floor plans
/// and Teacher's selected-room live detection view.
class RoomBlueprintCard extends StatelessWidget {
  const RoomBlueprintCard({
    super.key,
    required this.roomLabel,
    this.roomSubtitle = '',
    this.dimensionsText = '',
    required this.insideCount,
    this.outsideOrUnknownCount,
    this.isLive = false,
    this.statusLabel = '',
    this.lastUpdatedText = '',
    this.aspectRatio = 1.45,
  });

  final String roomLabel;
  final String roomSubtitle;
  final String dimensionsText;
  final int insideCount;
  final int? outsideOrUnknownCount;
  final bool isLive;
  final String statusLabel;
  final String lastUpdatedText;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final borderColor = isLive ? AppColors.present : AppColors.primary;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: isLive
                      ? AppColors.presentSoft
                      : AppColors.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      isLive
                          ? Icons.sensors_rounded
                          : Icons.meeting_room_outlined,
                      size: 14,
                      color: borderColor,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      statusLabel.isNotEmpty
                          ? statusLabel
                          : (isLive ? 'Detection Active' : 'Room Preview'),
                      style: TextStyle(
                        color: borderColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (lastUpdatedText.isNotEmpty)
                Text(
                  lastUpdatedText,
                  style: const TextStyle(color: AppColors.muted, fontSize: 11),
                ),
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final height = (constraints.maxWidth / aspectRatio).clamp(
                185.0,
                235.0,
              );
              return SizedBox(
                width: constraints.maxWidth,
                height: height,
                child: CustomPaint(
                  painter: _RoomBlueprintPainter(
                    accentColor: borderColor,
                    isLive: isLive,
                  ),
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            roomLabel,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -0.5,
                              color: AppColors.ink,
                            ),
                          ),
                          if (roomSubtitle.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              roomSubtitle,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 10),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: isLive
                                  ? AppColors.present
                                  : AppColors.primaryDark,
                              borderRadius: BorderRadius.circular(16),
                              boxShadow: [
                                BoxShadow(
                                  color: (isLive
                                          ? AppColors.present
                                          : AppColors.primaryDark)
                                      .withValues(alpha: 0.25),
                                  blurRadius: 12,
                                  offset: const Offset(0, 6),
                                ),
                              ],
                            ),
                            child: Column(
                              children: [
                                Text(
                                  '$insideCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 26,
                                    height: 1.05,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Registered Devices Inside',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (dimensionsText.isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(
                              dimensionsText,
                              style: const TextStyle(
                                color: AppColors.muted,
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (outsideOrUnknownCount != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _BlueprintStatPill(
                    label: 'Inside Room',
                    value: '$insideCount',
                    color: AppColors.present,
                    bg: AppColors.presentSoft,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _BlueprintStatPill(
                    label: 'Outside / Unknown',
                    value: '$outsideOrUnknownCount',
                    color: AppColors.unknown,
                    bg: AppColors.unknownSoft,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _BlueprintStatPill extends StatelessWidget {
  const _BlueprintStatPill({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final String value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
        ],
      ),
    );
  }
}

class _RoomBlueprintPainter extends CustomPainter {
  const _RoomBlueprintPainter({
    required this.accentColor,
    required this.isLive,
  });

  final Color accentColor;
  final bool isLive;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(18),
    );
    final fillPaint = Paint()..color = AppColors.surface;
    canvas.drawRRect(rect, fillPaint);

    // Subtle blueprint grid
    final gridPaint = Paint()
      ..color = AppColors.primaryDark.withValues(alpha: 0.06)
      ..strokeWidth = 1;
    const step = 20.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), gridPaint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    // Room wall boundary box (inset architectural rectangle)
    final roomRect = Rect.fromLTWH(10, 10, size.width - 20, size.height - 20);
    final roomFill = Paint()
      ..color = accentColor.withValues(alpha: isLive ? 0.09 : 0.05);
    final roomWall = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6;

    canvas.drawRect(roomRect, roomFill);
    canvas.drawRect(roomRect, roomWall);

    // Door gap marker along bottom wall for clear floor-plan feel
    final doorClear = Paint()
      ..color = AppColors.surface
      ..strokeWidth = 4;
    final doorStart = size.width * 0.42;
    final doorEnd = size.width * 0.58;
    canvas.drawLine(
      Offset(doorStart, roomRect.bottom),
      Offset(doorEnd, roomRect.bottom),
      doorClear,
    );
  }

  @override
  bool shouldRepaint(covariant _RoomBlueprintPainter oldDelegate) =>
      oldDelegate.accentColor != accentColor || oldDelegate.isLive != isLive;
}

class AppMenu extends StatelessWidget {
  const AppMenu({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded),
      onSelected: (value) async {
        switch (value) {
          case 'language':
            await app.setLanguage(
              app.language == AppLanguage.en ? AppLanguage.bn : AppLanguage.en,
            );
            break;
          case 'profile':
            if (!context.mounted) return;
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => const Scaffold(body: ProfileBody(showAppBar: true)),
              ),
            );
            break;
          case 'logout':
            await app.logout();
            if (!context.mounted) return;
            Navigator.of(context).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginScreen()),
              (_) => false,
            );
            break;
        }
      },
      itemBuilder: (context) => [
        PopupMenuItem(
          value: 'profile',
          child: ListTile(
            leading: const Icon(Icons.person_outline_rounded),
            title: Text(L10n.t('profile', app.language)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'language',
          child: ListTile(
            leading: const Icon(Icons.translate_rounded),
            title: Text(app.language == AppLanguage.en ? 'বাংলা' : 'English'),
            contentPadding: EdgeInsets.zero,
          ),
        ),
        PopupMenuItem(
          value: 'logout',
          child: ListTile(
            leading: const Icon(Icons.logout_rounded),
            title: Text(L10n.t('logout', app.language)),
            contentPadding: EdgeInsets.zero,
          ),
        ),
      ],
    );
  }
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.child,
    this.title,
    this.subtitle,
    this.trailing,
    this.padding = const EdgeInsets.all(18),
  });

  final Widget child;
  final String? title;
  final String? subtitle;
  final Widget? trailing;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title != null || trailing != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (title != null)
                          Text(
                            title!,
                            style: Theme.of(context).textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        if (subtitle != null) ...[
                          const SizedBox(height: 3),
                          Text(
                            subtitle!,
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: AppColors.muted),
                          ),
                        ],
                      ],
                    ),
                  ),
                  ?trailing,
                ],
              ),
            if (title != null || trailing != null) const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.status, this.label});

  final AttendanceStatus? status;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label ?? (status == null ? '—' : L10n.attendance(status!)),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}

class PresencePill extends StatelessWidget {
  const PresencePill({super.key, required this.state});

  final DevicePresenceState state;

  @override
  Widget build(BuildContext context) {
    final isInside = state.isInsideRoom;
    final color = isInside
        ? AppColors.present
        : (state == DevicePresenceState.undetected
              ? AppColors.absent
              : AppColors.unknown);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        isInside ? L10n.t('inside_room') : L10n.t('outside_unknown'),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 11,
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          CircleAvatar(
            radius: 26,
            backgroundColor: AppColors.primarySoft,
            child: Icon(icon, size: 28, color: AppColors.primary),
          ),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ],
      ),
    );
  }
}

class LoadingView extends StatelessWidget {
  const LoadingView({super.key});

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Padding(
        padding: EdgeInsets.all(32),
        child: CircularProgressIndicator(),
      ),
    );
  }
}

class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 44,
              color: AppColors.absent,
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.color = AppColors.primary,
    this.action,
  });

  final String message;
  final IconData icon;
  final Color color;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, required this.name, this.radius = 22});

  final String name;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: AppColors.primarySoft,
      child: Text(
        Fmt.initials(name),
        style: TextStyle(
          color: AppColors.primaryDark,
          fontWeight: FontWeight.w800,
          fontSize: radius * 0.7,
        ),
      ),
    );
  }
}

Future<void> showError(BuildContext context, Object error) async {
  if (!context.mounted) return;
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Error'),
      content: Text(error.toString()),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );
}
