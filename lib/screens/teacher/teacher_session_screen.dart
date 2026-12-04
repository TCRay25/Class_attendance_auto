import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class TeacherSessionScreen extends StatefulWidget {
  const TeacherSessionScreen({
    super.key,
    required this.course,
    this.initialSession,
    this.initialRoom,
  });

  final Course course;
  final ClassSession? initialSession;
  final Room? initialRoom;

  @override
  State<TeacherSessionScreen> createState() => _TeacherSessionScreenState();
}

class _TeacherSessionScreenState extends State<TeacherSessionScreen> {
  ClassSession? _session;
  Room? _selectedRoom;
  LiveRoster? _roster;
  bool _loading = true;
  bool _busy = false;
  String? _error;
  Timer? _pollTimer;

  /// Student IDs currently confirmed Present when finalizing a live room session.
  final Set<String> _confirmedPresentIds = {};
  final Set<String> _touchedIds = {};

  @override
  void initState() {
    super.initState();
    _session = widget.initialSession;
    _selectedRoom = widget.initialRoom;
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<AppState>().repository;
      if (_selectedRoom == null) {
        final rooms = await repo.rooms();
        final targetId = _session?.roomId ?? widget.course.roomId;
        for (final room in rooms) {
          if (room.id == targetId) {
            _selectedRoom = room;
            break;
          }
        }
        _selectedRoom ??= rooms.isNotEmpty ? rooms.first : null;
      }
      await _loadRoster();
      _ensurePolling();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _ensurePolling() {
    _pollTimer?.cancel();
    final isOpen = _session?.isOpen ?? false;
    // Poll every 4 seconds during an open session (or every 6 seconds in room preview).
    _pollTimer = Timer.periodic(
      Duration(seconds: isOpen ? 4 : 6),
      (_) => _loadRoster(silent: true),
    );
  }

  Future<void> _loadRoster({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final repo = context.read<AppState>().repository;
      LiveRoster roster;
      if (_session != null) {
        roster = await repo.liveRoster(_session!.id);
        _session = roster.session;
      } else if (_selectedRoom != null) {
        roster = await repo.roomPreviewRoster(
          widget.course.id,
          _selectedRoom!.id,
        );
      } else {
        throw StateError('No session or room selected');
      }

      if (!mounted) return;
      setState(() {
        _roster = roster;
        _loading = false;
        _syncConfirmedFromRoster(roster);
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  void _syncConfirmedFromRoster(LiveRoster roster) {
    for (final entry in roster.entries) {
      if (_touchedIds.contains(entry.studentId)) continue;
      if (entry.status == AttendanceStatus.present ||
          (entry.status == null && entry.presenceState.isInsideRoom)) {
        _confirmedPresentIds.add(entry.studentId);
      }
    }
  }

  Future<void> _startAttendance() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = context.read<AppState>().repository;
      final started = await repo.startSession(
        widget.course.id,
        roomId: _selectedRoom?.id,
      );
      if (!mounted) return;
      setState(() {
        _session = started;
        _busy = false;
      });
      await _loadRoster();
      _ensurePolling();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showError(context, e);
    }
  }

  Future<void> _finalizeAttendance() async {
    final session = _session;
    final roster = _roster;
    if (session == null || roster == null) return;

    final confirmed = _confirmedPresentIds.toList();
    final presentTotal = confirmed.length;
    final absentTotal = (roster.entries.length - presentTotal).clamp(0, 9999);

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Finalize Attendance'),
        content: Text(
          'Confirm two-status attendance for ${widget.course.code}?\n\n'
          'Present: $presentTotal student(s)\n'
          'Absent: $absentTotal student(s)\n\n'
          'The session will be closed and locked after saving.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Finalize'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final finalized = await context
          .read<AppState>()
          .repository
          .finalizeSession(
            sessionId: session.id,
            confirmedStudentIds: confirmed,
          );
      if (!mounted) return;
      _pollTimer?.cancel();
      setState(() {
        _session = finalized;
        _busy = false;
      });
      await _loadRoster();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Attendance finalized (Present / Absent saved).'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showError(context, e);
    }
  }

  Future<void> _manualMark(RosterEntry entry) async {
    final session = _session;
    if (session == null) return;

    final currentStatus = _confirmedPresentIds.contains(entry.studentId)
        ? AttendanceStatus.present
        : (entry.status ?? AttendanceStatus.absent);

    final result = await showDialog<_ManualMarkResult>(
      context: context,
      builder: (context) =>
          _ManualMarkDialog(entry: entry, initialStatus: currentStatus),
    );
    if (result == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await context.read<AppState>().repository.manualMark(
        sessionId: session.id,
        studentId: entry.studentId,
        status: result.status,
        reason: result.reason,
      );
      _touchedIds.add(entry.studentId);
      if (result.status == AttendanceStatus.present) {
        _confirmedPresentIds.add(entry.studentId);
      } else {
        _confirmedPresentIds.remove(entry.studentId);
      }
      if (!mounted) return;
      setState(() => _busy = false);
      await _loadRoster(silent: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showError(context, e);
    }
  }

  Future<void> _openRollCall() async {
    final session = _session;
    final roster = _roster;
    if (session == null || roster == null) return;

    final result = await showDialog<_RollCallResult>(
      context: context,
      builder: (context) => _RollCallDialog(entries: roster.entries),
    );
    if (result == null || !mounted) return;

    setState(() => _busy = true);
    try {
      await context.read<AppState>().repository.rollCall(
        sessionId: session.id,
        defaultStatus: result.defaultStatus,
        exceptions: result.exceptions,
      );
      for (final entry in roster.entries) {
        final effective =
            result.exceptions[entry.studentId] ?? result.defaultStatus;
        _touchedIds.add(entry.studentId);
        if (effective == AttendanceStatus.present) {
          _confirmedPresentIds.add(entry.studentId);
        } else {
          _confirmedPresentIds.remove(entry.studentId);
        }
      }
      if (!mounted) return;
      setState(() => _busy = false);
      await _loadRoster(silent: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      await showError(context, e);
    }
  }

  String _roomDisplayTitle() {
    if (_selectedRoom != null) return _selectedRoom!.displayLabel;
    if (_session != null && _session!.roomCode.isNotEmpty) {
      final code = _session!.roomCode;
      return code.toLowerCase().startsWith('room') ? code : 'Room $code';
    }
    final raw = widget.course.room;
    return raw.toLowerCase().startsWith('room') ? raw : 'Room $raw';
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<AppState>().language;
    final roster = _roster;
    final session = _session;
    final isPreview = session == null;
    final isOpen = session?.isOpen ?? false;

    final insideEntries = (roster?.entries ?? const <RosterEntry>[])
        .where((e) => e.presenceState.isInsideRoom)
        .toList();
    final outsideEntries = (roster?.entries ?? const <RosterEntry>[])
        .where((e) => e.presenceState.isOutsideOrUnknown)
        .toList();

    final roomSubtitle = _selectedRoom != null
        ? [
            if (_selectedRoom!.name.isNotEmpty) _selectedRoom!.name,
            if (_selectedRoom!.buildingName.isNotEmpty)
              _selectedRoom!.buildingName,
            if (_selectedRoom!.floorName.isNotEmpty) _selectedRoom!.floorName,
          ].join(' · ')
        : '${widget.course.code} · ${widget.course.title}';

    final dimensions = _selectedRoom != null
        ? '${_selectedRoom!.widthM.toStringAsFixed(1)}m × ${_selectedRoom!.lengthM.toStringAsFixed(1)}m × ${_selectedRoom!.heightM.toStringAsFixed(1)}m'
        : '';

    final lastUpdatedText = roster?.lastUpdatedAt != null
        ? 'Updated ${Fmt.time(roster!.lastUpdatedAt!)}'
        : '';

    final aspect = _selectedRoom != null && _selectedRoom!.lengthM > 0
        ? (_selectedRoom!.widthM / _selectedRoom!.lengthM).clamp(0.95, 1.8)
        : 1.45;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${widget.course.code} · ${_roomDisplayTitle()}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
            ),
            Text(
              widget.course.title,
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: L10n.t('retry', lang),
            onPressed: _busy ? null : () => _loadRoster(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: _loading && roster == null
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _loadRoster,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 36),
                children: [
                  if (_error != null) ...[
                    InfoBanner(
                      message: _error!,
                      icon: Icons.error_outline_rounded,
                      color: AppColors.absent,
                    ),
                    const SizedBox(height: 12),
                  ],
                  RoomBlueprintCard(
                    roomLabel: _roomDisplayTitle(),
                    roomSubtitle: roomSubtitle,
                    dimensionsText: dimensions,
                    insideCount: roster?.insideCount ?? 0,
                    outsideOrUnknownCount: roster?.outsideOrUnknownCount ?? 0,
                    isLive: isOpen,
                    statusLabel: isPreview
                        ? 'Room Selected · Ready to Start'
                        : (isOpen
                              ? 'Indoor Detection Active'
                              : 'Session Finalized'),
                    lastUpdatedText: lastUpdatedText,
                    aspectRatio: aspect,
                  ),
                  const SizedBox(height: 14),
                  if (isPreview) ...[
                    const InfoBanner(
                      message:
                          'Previewing enrolled student devices in this room. Tap Start Attendance to open the official attendance window.',
                      icon: Icons.play_circle_outline_rounded,
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _busy ? null : _startAttendance,
                      icon: _busy
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.play_arrow_rounded),
                      label: Text(L10n.t('start_session', lang)),
                    ),
                  ] else ...[
                    Row(
                      children: [
                        Expanded(
                          child: _CountBadge(
                            label: L10n.t('present', lang),
                            value: isOpen
                                ? _confirmedPresentIds.length
                                : (roster?.presentCount ?? 0),
                            color: AppColors.present,
                            bg: AppColors.presentSoft,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _CountBadge(
                            label: L10n.t('absent', lang),
                            value: isOpen
                                ? ((roster?.entries.length ?? 0) -
                                          _confirmedPresentIds.length)
                                      .clamp(0, 9999)
                                : (roster?.absentCount ?? 0),
                            color: AppColors.absent,
                            bg: AppColors.absentSoft,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (isOpen)
                      Row(
                        children: [
                          Expanded(
                            flex: 3,
                            child: FilledButton.icon(
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.present,
                              ),
                              onPressed: _busy ? null : _finalizeAttendance,
                              icon: const Icon(Icons.verified_rounded),
                              label: Text(
                                L10n.t('finalize_attendance', lang),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: OutlinedButton.icon(
                              onPressed: _busy ? null : _openRollCall,
                              icon: const Icon(Icons.checklist_rtl_rounded),
                              label: Text(
                                L10n.t('roll_call', lang),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                      )
                    else
                      InfoBanner(
                        message:
                            'Session locked (${Fmt.dateTime(session.finalizedAt ?? session.closedAt ?? session.startsAt)}). Only Present and Absent are recorded.',
                        icon: Icons.lock_outline_rounded,
                        color: AppColors.present,
                      ),
                  ],
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: 'Inside ${_roomDisplayTitle()}',
                    count: insideEntries.length,
                    color: AppColors.present,
                    subtitle:
                        'Registered devices verified inside room boundaries',
                  ),
                  const SizedBox(height: 8),
                  if (insideEntries.isEmpty)
                    const EmptyState(
                      icon: Icons.sensors_off_rounded,
                      message:
                          'No registered student devices detected inside this room yet.',
                    )
                  else
                    ...insideEntries.map(
                      (entry) => _StudentPresenceTile(
                        entry: entry,
                        isPreview: isPreview,
                        isOpen: isOpen,
                        isConfirmedPresent: _confirmedPresentIds.contains(
                          entry.studentId,
                        ),
                        onToggleConfirmed: isPreview || !isOpen
                            ? null
                            : (checked) {
                                setState(() {
                                  _touchedIds.add(entry.studentId);
                                  if (checked) {
                                    _confirmedPresentIds.add(entry.studentId);
                                  } else {
                                    _confirmedPresentIds.remove(
                                      entry.studentId,
                                    );
                                  }
                                });
                              },
                        onManualMark: isPreview || !isOpen
                            ? null
                            : () => _manualMark(entry),
                      ),
                    ),
                  const SizedBox(height: 20),
                  _SectionHeader(
                    title: L10n.t('outside_unknown', lang),
                    count: outsideEntries.length,
                    color: AppColors.unknown,
                    subtitle:
                        'Other rooms, outside perimeter, or unverified — never counted inside',
                  ),
                  const SizedBox(height: 8),
                  if (outsideEntries.isEmpty)
                    const EmptyState(
                      icon: Icons.check_circle_outline_rounded,
                      message: 'All enrolled students are inside the room.',
                    )
                  else
                    ...outsideEntries.map(
                      (entry) => _StudentPresenceTile(
                        entry: entry,
                        isPreview: isPreview,
                        isOpen: isOpen,
                        isConfirmedPresent: _confirmedPresentIds.contains(
                          entry.studentId,
                        ),
                        onToggleConfirmed: isPreview || !isOpen
                            ? null
                            : (checked) {
                                setState(() {
                                  _touchedIds.add(entry.studentId);
                                  if (checked) {
                                    _confirmedPresentIds.add(entry.studentId);
                                  } else {
                                    _confirmedPresentIds.remove(
                                      entry.studentId,
                                    );
                                  }
                                });
                              },
                        onManualMark: isPreview || !isOpen
                            ? null
                            : () => _manualMark(entry),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge({
    required this.label,
    required this.value,
    required this.color,
    required this.bg,
  });

  final String label;
  final int value;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Text(
            '$value',
            style: TextStyle(
              color: color,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    required this.count,
    required this.color,
    required this.subtitle,
  });

  final String title;
  final int count;
  final Color color;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            '$count',
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
          ),
        ),
      ],
    );
  }
}

class _StudentPresenceTile extends StatelessWidget {
  const _StudentPresenceTile({
    required this.entry,
    required this.isPreview,
    required this.isOpen,
    required this.isConfirmedPresent,
    this.onToggleConfirmed,
    this.onManualMark,
  });

  final RosterEntry entry;
  final bool isPreview;
  final bool isOpen;
  final bool isConfirmedPresent;
  final ValueChanged<bool>? onToggleConfirmed;
  final VoidCallback? onManualMark;

  @override
  Widget build(BuildContext context) {
    final effectiveStatus = isPreview
        ? null
        : (isOpen
              ? (isConfirmedPresent
                    ? AttendanceStatus.present
                    : AttendanceStatus.absent)
              : entry.status);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: PersonAvatar(name: entry.name, radius: 20),
          title: Text(
            entry.name,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 2),
              Text(
                [
                  entry.studentCode,
                  if (entry.positioningMethod.isNotEmpty)
                    entry.positioningMethod,
                  if (entry.confidenceScore > 0)
                    '${(entry.confidenceScore * 100).round()}% conf.',
                ].join(' · '),
                style: const TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  PresencePill(state: entry.presenceState),
                  if (effectiveStatus != null)
                    StatusPill(status: effectiveStatus),
                ],
              ),
            ],
          ),
          trailing: isPreview
              ? null
              : (isOpen
                    ? Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Checkbox(
                            value: isConfirmedPresent,
                            activeColor: AppColors.present,
                            onChanged: onToggleConfirmed == null
                                ? null
                                : (v) => onToggleConfirmed!(v ?? false),
                          ),
                          IconButton(
                            tooltip: 'Manual mark',
                            onPressed: onManualMark,
                            icon: const Icon(Icons.edit_note_rounded),
                          ),
                        ],
                      )
                    : StatusPill(status: entry.status)),
          onTap: onManualMark,
        ),
      ),
    );
  }
}

class _ManualMarkResult {
  const _ManualMarkResult(this.status, this.reason);

  final AttendanceStatus status;
  final String reason;
}

class _ManualMarkDialog extends StatefulWidget {
  const _ManualMarkDialog({required this.entry, required this.initialStatus});

  final RosterEntry entry;
  final AttendanceStatus initialStatus;

  @override
  State<_ManualMarkDialog> createState() => _ManualMarkDialogState();
}

class _ManualMarkDialogState extends State<_ManualMarkDialog> {
  late AttendanceStatus _status;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _status = widget.initialStatus;
  }

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.entry.name),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ID: ${widget.entry.studentCode}',
            style: const TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 14),
          SegmentedButton<AttendanceStatus>(
            segments: const [
              ButtonSegment(
                value: AttendanceStatus.present,
                label: Text('Present'),
                icon: Icon(Icons.check_circle_outline_rounded),
              ),
              ButtonSegment(
                value: AttendanceStatus.absent,
                label: Text('Absent'),
                icon: Icon(Icons.cancel_outlined),
              ),
            ],
            selected: {_status},
            onSelectionChanged: (set) => setState(() => _status = set.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            decoration: const InputDecoration(
              labelText: 'Reason (optional)',
              hintText: 'e.g., Verified physically in seat',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            _ManualMarkResult(_status, _reason.text.trim()),
          ),
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _RollCallResult {
  const _RollCallResult(this.defaultStatus, this.exceptions);

  final AttendanceStatus defaultStatus;
  final Map<String, AttendanceStatus> exceptions;
}

class _RollCallDialog extends StatefulWidget {
  const _RollCallDialog({required this.entries});

  final List<RosterEntry> entries;

  @override
  State<_RollCallDialog> createState() => _RollCallDialogState();
}

class _RollCallDialogState extends State<_RollCallDialog> {
  AttendanceStatus _defaultStatus = AttendanceStatus.present;
  final Set<String> _exceptionIds = {};

  @override
  Widget build(BuildContext context) {
    final exceptionTarget = _defaultStatus == AttendanceStatus.present
        ? AttendanceStatus.absent
        : AttendanceStatus.present;

    return AlertDialog(
      title: const Text('Roll call (Present / Absent)'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<AttendanceStatus>(
              segments: const [
                ButtonSegment(
                  value: AttendanceStatus.present,
                  label: Text('All Present'),
                ),
                ButtonSegment(
                  value: AttendanceStatus.absent,
                  label: Text('All Absent'),
                ),
              ],
              selected: {_defaultStatus},
              onSelectionChanged: (s) => setState(() {
                _defaultStatus = s.first;
                _exceptionIds.clear();
              }),
            ),
            const SizedBox(height: 10),
            Text(
              'Tap exceptions to mark ${exceptionTarget == AttendanceStatus.present ? 'Present' : 'Absent'}:',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 8),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: widget.entries.length,
                itemBuilder: (context, idx) {
                  final entry = widget.entries[idx];
                  final isException = _exceptionIds.contains(entry.studentId);
                  return CheckboxListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    value: isException,
                    title: Text(entry.name),
                    subtitle: Text(entry.studentCode),
                    secondary: StatusPill(
                      status: isException ? exceptionTarget : _defaultStatus,
                    ),
                    onChanged: (checked) {
                      setState(() {
                        if (checked == true) {
                          _exceptionIds.add(entry.studentId);
                        } else {
                          _exceptionIds.remove(entry.studentId);
                        }
                      });
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final exceptions = {
              for (final id in _exceptionIds) id: exceptionTarget,
            };
            Navigator.pop(context, _RollCallResult(_defaultStatus, exceptions));
          },
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
