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
    required this.initialSession,
    this.room,
  });

  final Course course;
  final ClassSession initialSession;
  final Room? room;

  @override
  State<TeacherSessionScreen> createState() => _TeacherSessionScreenState();
}

class _TeacherSessionScreenState extends State<TeacherSessionScreen> {
  late final AppState _app;
  late ClassSession _session;
  LiveRoster? _roster;
  String? _error;
  bool _starting = true;
  bool _polling = false;
  bool _closing = false;
  DevicePresenceState? _filter;
  final Set<String> _confirmedIds = {};
  final Set<String> _lateIds = {};
  bool _initializedSelection = false;
  Timer? _rosterTimer;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _session = widget.initialSession;
    _boot();
  }

  Future<void> _boot() async {
    await _refreshRoster();
    _rosterTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refreshRoster(),
    );
    if (!mounted) return;
    setState(() => _starting = false);
  }

  Future<void> _refreshRoster() async {
    if (_polling) return;
    _polling = true;
    try {
      final roster = await _app.repository.liveRoster(_session.id);
      if (!mounted) return;
      setState(() {
        _roster = roster;
        _session = roster.session;
        _error = null;
        if (!_initializedSelection) {
          for (final entry in roster.entries) {
            if (entry.presenceState == DevicePresenceState.detected ||
                entry.status == AttendanceStatus.present) {
              _confirmedIds.add(entry.studentId);
            } else if (entry.status == AttendanceStatus.late) {
              _lateIds.add(entry.studentId);
            }
          }
          _initializedSelection = true;
        } else {
          for (final entry in roster.entries) {
            if (entry.presenceState == DevicePresenceState.detected &&
                entry.status == null &&
                !_lateIds.contains(entry.studentId)) {
              _confirmedIds.add(entry.studentId);
            }
          }
        }
      });
    } catch (error) {
      if (!mounted) return;
      if (_roster == null) setState(() => _error = error.toString());
    } finally {
      _polling = false;
    }
  }

  Future<void> _finalizeSession() async {
    final confirmedCount = _confirmedIds.length;
    final lateCount = _lateIds.length;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm & Finalize Attendance?'),
        content: Text(
          'Present: $confirmedCount student(s)\n'
          'Late: $lateCount student(s)\n'
          'Remaining enrolled students will be saved as Absent.\n\n'
          'Manual overrides already saved will be preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm & Save'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _closing = true);
    _rosterTimer?.cancel();
    try {
      await _app.repository.finalizeSession(
        sessionId: _session.id,
        confirmedStudentIds: _confirmedIds.toList(),
        lateStudentIds: _lateIds.toList(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _closing = false;
        _error = error.toString();
      });
      _rosterTimer = Timer.periodic(
        const Duration(seconds: 5),
        (_) => _refreshRoster(),
      );
    }
  }

  Future<void> _manualMark(RosterEntry entry) async {
    final result = await showDialog<_ManualMarkResult>(
      context: context,
      builder: (_) => _ManualMarkDialog(entry: entry),
    );
    if (result == null) return;
    try {
      await _app.repository.manualMark(
        sessionId: _session.id,
        studentId: entry.studentId,
        status: result.status,
        reason: result.reason,
      );
      setState(() {
        if (result.status == AttendanceStatus.present) {
          _confirmedIds.add(entry.studentId);
          _lateIds.remove(entry.studentId);
        } else if (result.status == AttendanceStatus.late) {
          _lateIds.add(entry.studentId);
          _confirmedIds.remove(entry.studentId);
        } else {
          _confirmedIds.remove(entry.studentId);
          _lateIds.remove(entry.studentId);
        }
      });
      await _refreshRoster();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  Future<void> _rollCall() async {
    final status = await showDialog<AttendanceStatus>(
      context: context,
      builder: (_) => const _RollCallDialog(),
    );
    if (status == null) return;
    try {
      await _app.repository.rollCall(
        sessionId: _session.id,
        defaultStatus: status,
      );
      await _refreshRoster();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  @override
  void dispose() {
    _rosterTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    final roster = _roster;
    final roomLabel = widget.room != null
        ? 'Room ${widget.room!.code} (${widget.room!.name})'
        : 'Room ${widget.course.room}';

    final entries = (roster?.entries ?? const <RosterEntry>[]).where((e) {
      if (_filter == null) return true;
      return e.presenceState == _filter;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.course.code} · $roomLabel'),
        actions: [
          TextButton(
            onPressed: _closing ? null : _finalizeSession,
            child: Text(L10n.t('finalize_attendance', language)),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refreshRoster,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
          children: [
            SectionCard(
              title: widget.course.title,
              subtitle: 'Started ${Fmt.time(_session.startsAt)} · $roomLabel',
              child: Column(
                children: [
                  const InfoBanner(
                    message:
                        'Room detection active. Only registered, bound student devices '
                        'in this course are evaluated; unregistered devices are excluded.',
                    icon: Icons.my_location_rounded,
                    color: AppColors.present,
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Count(
                        value: roster?.detectedCount ?? 0,
                        label: L10n.t('detected_in_room', language),
                        color: AppColors.present,
                      ),
                      _Count(
                        value: roster?.uncertainCount ?? 0,
                        label: L10n.t('uncertain_location', language),
                        color: AppColors.late,
                      ),
                      _Count(
                        value: roster?.undetectedCount ?? 0,
                        label: L10n.t('undetected_outside', language),
                        color: AppColors.absent,
                      ),
                      _Count(
                        value: roster?.offlineCount ?? 0,
                        label: L10n.t('offline_device', language),
                        color: AppColors.muted,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _closing ? null : _rollCall,
                          icon: const Icon(Icons.fact_check_outlined),
                          label: Text(L10n.t('roll_call', language)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        flex: 2,
                        child: FilledButton.icon(
                          onPressed: _closing ? null : _finalizeSession,
                          icon: const Icon(Icons.check_circle_outline_rounded),
                          label: Text(L10n.t('finalize_attendance', language)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              InfoBanner(
                message: _error!,
                icon: Icons.error_outline_rounded,
                color: Colors.red,
              ),
            ],
            const SizedBox(height: 16),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  FilterChip(
                    label: Text('All (${roster?.entries.length ?? 0})'),
                    selected: _filter == null,
                    onSelected: (_) => setState(() => _filter = null),
                  ),
                  const SizedBox(width: 8),
                  for (final st in DevicePresenceState.values) ...[
                    FilterChip(
                      label: Text(L10n.presence(st)),
                      selected: _filter == st,
                      onSelected: (_) => setState(() => _filter = st),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Text(
                  L10n.t('live_attendance', language),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '${_confirmedIds.length} selected Present',
                  style: const TextStyle(
                    color: AppColors.present,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (_starting || roster == null)
              const LoadingView()
            else if (entries.isEmpty)
              const EmptyState(
                icon: Icons.groups_outlined,
                message: 'No students match this filter.',
              )
            else
              ...entries.map((entry) {
                final selectedPresent = _confirmedIds.contains(entry.studentId);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      onTap: _closing ? null : () => _manualMark(entry),
                      leading: Checkbox(
                        value: selectedPresent,
                        onChanged: _closing
                            ? null
                            : (checked) {
                                setState(() {
                                  if (checked == true) {
                                    _confirmedIds.add(entry.studentId);
                                    _lateIds.remove(entry.studentId);
                                  } else {
                                    _confirmedIds.remove(entry.studentId);
                                  }
                                });
                              },
                      ),
                      title: Text(
                        entry.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        [
                          entry.studentCode,
                          entry.isDeviceBound ? 'Bound device' : 'Unbound',
                          if (entry.positioningMethod.isNotEmpty)
                            '${entry.positioningMethod} ${(entry.confidenceScore * 100).round()}%',
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12),
                      ),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          PresencePill(state: entry.presenceState),
                          if (entry.status != null) ...[
                            const SizedBox(height: 4),
                            Text(
                              L10n.attendance(entry.status!),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: statusColor(entry.status),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count({required this.value, required this.label, required this.color});

  final int value;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          '$value',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.black54, fontSize: 11),
        ),
      ],
    );
  }
}

class _ManualMarkResult {
  const _ManualMarkResult(this.status, this.reason);

  final AttendanceStatus status;
  final String reason;
}

class _ManualMarkDialog extends StatefulWidget {
  const _ManualMarkDialog({required this.entry});

  final RosterEntry entry;

  @override
  State<_ManualMarkDialog> createState() => _ManualMarkDialogState();
}

class _ManualMarkDialogState extends State<_ManualMarkDialog> {
  AttendanceStatus _status = AttendanceStatus.present;
  final _reason = TextEditingController();

  @override
  void initState() {
    super.initState();
    _status = widget.entry.status ?? AttendanceStatus.present;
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
      content: RadioGroup<AttendanceStatus>(
        groupValue: _status,
        onChanged: (value) {
          if (value != null) setState(() => _status = value);
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final status in AttendanceStatus.values)
              RadioListTile<AttendanceStatus>(
                value: status,
                contentPadding: EdgeInsets.zero,
                title: Text(L10n.attendance(status)),
              ),
            TextField(
              controller: _reason,
              decoration: const InputDecoration(
                labelText: 'Reason (optional)',
                hintText: 'e.g. verified inside classroom',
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
            Navigator.pop(
              context,
              _ManualMarkResult(
                _status,
                _reason.text.trim().isEmpty
                    ? 'Teacher review mark'
                    : _reason.text.trim(),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _RollCallDialog extends StatefulWidget {
  const _RollCallDialog();

  @override
  State<_RollCallDialog> createState() => _RollCallDialogState();
}

class _RollCallDialogState extends State<_RollCallDialog> {
  AttendanceStatus _status = AttendanceStatus.present;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Roll call'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This sets every enrolled student to one status and overwrites existing marks.',
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<AttendanceStatus>(
            initialValue: _status,
            decoration: const InputDecoration(labelText: 'Status'),
            items: AttendanceStatus.values
                .map(
                  (status) => DropdownMenuItem(
                    value: status,
                    child: Text(L10n.attendance(status)),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value != null) setState(() => _status = value);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _status),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}
