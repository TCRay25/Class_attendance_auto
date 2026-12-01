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
  });

  final Course course;
  final ClassSession initialSession;

  @override
  State<TeacherSessionScreen> createState() => _TeacherSessionScreenState();
}

class _TeacherSessionScreenState extends State<TeacherSessionScreen> {
  late final AppState _app;
  late ClassSession _session;
  TokenBatch? _batch;
  LiveRoster? _roster;
  String? _token;
  String? _error;
  String? _advertiserError;
  bool _starting = true;
  bool _refreshingBatch = false;
  bool _polling = false;
  bool _advertising = false;
  bool _closing = false;
  int _lastStep = -1;
  Timer? _tokenTimer;
  Timer? _rosterTimer;

  @override
  void initState() {
    super.initState();
    _app = context.read<AppState>();
    _session = widget.initialSession;
    _boot();
  }

  Future<void> _boot() async {
    await _refreshBatch();
    await _startAdvertising();
    await _refreshRoster();
    _tokenTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    _rosterTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _refreshRoster(),
    );
    if (!mounted) return;
    setState(() => _starting = false);
  }

  Future<void> _refreshBatch() async {
    if (_refreshingBatch) return;
    _refreshingBatch = true;
    try {
      final batch = await _app.repository.fetchTokenBatch(
        _session.id,
        count: 240,
      );
      if (!mounted) return;
      setState(() {
        _batch = batch;
        _lastStep = -1;
      });
      await _tick();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      _refreshingBatch = false;
    }
  }

  Future<void> _tick() async {
    if (!mounted) return;
    final batch = _batch;
    if (batch == null) return;
    final step =
        DateTime.now().difference(_session.startsAt).inSeconds ~/
        _session.ttlSeconds;
    if (step == _lastStep) return;
    final token = batch.tokens[step];
    if (token == null) {
      if (step > _lastStep) await _refreshBatch();
      return;
    }
    _lastStep = step;
    setState(() => _token = token);
    if (_advertising) {
      try {
        await _app.advertiser.updateToken(token);
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _advertising = false;
          _advertiserError = error.toString();
        });
      }
    }
  }

  Future<void> _startAdvertising() async {
    if (_token == null) {
      await _refreshBatch();
    }
    final token = _token;
    if (token == null) {
      if (!mounted) return;
      setState(() {
        _advertising = false;
        _advertiserError = 'Could not generate BLE session token. Pull to refresh.';
      });
      return;
    }
    try {
      await _app.advertiser.start(token);
      if (!mounted) return;
      setState(() {
        _advertising = true;
        _advertiserError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _advertising = false;
        _advertiserError = error.toString();
      });
    }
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
      });
    } catch (error) {
      if (!mounted) return;
      if (_roster == null) setState(() => _error = error.toString());
    } finally {
      _polling = false;
    }
  }

  Future<void> _closeSession() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Close attendance?'),
        content: const Text(
          'Unmarked students will be saved as absent. BLE broadcasting will stop.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Close'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    setState(() => _closing = true);
    _tokenTimer?.cancel();
    _rosterTimer?.cancel();
    try {
      await _app.repository.closeSession(_session.id);
      await _app.advertiser.stop();
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _closing = false;
        _error = error.toString();
      });
      _tokenTimer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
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
    _tokenTimer?.cancel();
    _rosterTimer?.cancel();
    _app.advertiser.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    final roster = _roster;
    final present = roster?.presentCount ?? _session.presentCount;
    final late = roster?.lateCount ?? _session.lateCount;
    final absent = roster?.absentCount ?? _session.absentCount;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.code),
        actions: [
          TextButton(
            onPressed: _closing ? null : _closeSession,
            child: Text(L10n.t('close_session', language)),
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
              subtitle:
                  'Started ${Fmt.time(_session.startsAt)} · ${widget.course.room}',
              child: Column(
                children: [
                  InfoBanner(
                    message: _advertising
                        ? 'BLE signal is live. Keep this screen open while students check in.'
                        : _advertiserError ?? 'BLE signal is not running. Tap below to start broadcasting or use Roll Call.',
                    icon: _advertising
                        ? Icons.sensors_rounded
                        : Icons.sensors_off_rounded,
                    color: _advertising ? AppColors.present : AppColors.late,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          _advertising ? AppColors.present : AppColors.primary,
                      minimumSize: const Size.fromHeight(46),
                    ),
                    onPressed: _closing ? null : _startAdvertising,
                    icon: Icon(
                      _advertising
                          ? Icons.refresh_rounded
                          : Icons.sensors_rounded,
                    ),
                    label: Text(
                      _advertising
                          ? L10n.t('restart_ble_signal', language)
                          : L10n.t('start_ble_signal', language),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Count(
                        value: present,
                        label: L10n.t('present', language),
                        color: AppColors.present,
                      ),
                      _Count(
                        value: late,
                        label: L10n.t('late', language),
                        color: AppColors.late,
                      ),
                      _Count(
                        value: absent,
                        label: L10n.t('absent', language),
                        color: AppColors.absent,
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
                        child: FilledButton.tonalIcon(
                          onPressed: _closing ? null : _closeSession,
                          icon: const Icon(Icons.stop_circle_outlined),
                          label: Text(L10n.t('close_session', language)),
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
            const SizedBox(height: 20),
            Row(
              children: [
                Text(
                  L10n.t('live_attendance', language),
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const Spacer(),
                if (_token != null)
                  Text(
                    'Token $_lastStep',
                    style: const TextStyle(color: Colors.black38, fontSize: 11),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (_starting || roster == null)
              const LoadingView()
            else if (roster.entries.isEmpty)
              const EmptyState(
                icon: Icons.groups_outlined,
                message: 'No students are enrolled in this course.',
              )
            else
              ...roster.entries.map(
                (entry) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Card(
                    child: ListTile(
                      onTap: _closing ? null : () => _manualMark(entry),
                      leading: PersonAvatar(name: entry.name),
                      title: Text(
                        entry.name,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        entry.status == null
                            ? entry.studentCode
                            : '${entry.studentCode} · ${entry.method}'
                                  '${entry.rssi == null ? '' : ' · ${entry.rssi} dBm'}',
                      ),
                      trailing: StatusPill(
                        status: entry.status,
                        label: entry.status == null
                            ? L10n.t('absent', language)
                            : null,
                      ),
                    ),
                  ),
                ),
              ),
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
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.black54, fontSize: 12),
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
                hintText: 'e.g. verified medical leave',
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
                    ? 'Teacher manual mark'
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
