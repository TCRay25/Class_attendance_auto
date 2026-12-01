import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/formatters.dart';
import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../../services/ble_scanner_service.dart';
import '../common/widgets.dart';

class StudentCheckInScreen extends StatefulWidget {
  const StudentCheckInScreen({super.key, required this.course});

  final Course course;

  @override
  State<StudentCheckInScreen> createState() => _StudentCheckInScreenState();
}

class _StudentCheckInScreenState extends State<StudentCheckInScreen> {
  late final BleScannerService _scanner;
  OpenSession? _open;
  bool _loading = true;
  bool _scanning = false;
  bool _submitting = false;
  String? _error;
  BleSignal? _signal;
  PresentResult? _result;
  StreamSubscription<BleSignal>? _subscription;
  Timer? _timeout;

  @override
  void initState() {
    super.initState();
    _scanner = context.read<AppState>().scanner;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final open = await context.read<AppState>().repository.openSession(
        widget.course.id,
      );
      if (!mounted) return;
      setState(() {
        _open = open;
        _loading = false;
      });
      if (open != null && context.read<AppState>().canCheckIn) {
        unawaited(_start());
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _start() async {
    final open = _open;
    if (open == null || _scanning || _submitting) return;
    final app = context.read<AppState>();
    if (!app.canCheckIn) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Device not approved'),
          content: const Text(
            'Bind this phone from Settings. An admin may need to approve the change first.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(context);
                try {
                  await app.bindDevice();
                } catch (error) {
                  if (context.mounted) await showError(context, error);
                }
              },
              child: const Text('Bind'),
            ),
          ],
        ),
      );
      return;
    }
    setState(() {
      _error = null;
      _result = null;
      _signal = null;
      _scanning = true;
    });
    try {
      await _subscription?.cancel();
      _subscription = app.scanner.signals.listen(_onSignal);
      await app.scanner.start(
        sessionShortId: open.session.shortId,
        threshold: open.session.rssiThreshold,
      );
      _timeout?.cancel();
      _timeout = Timer(const Duration(minutes: 2), () async {
        await app.scanner.stop();
        if (!mounted) return;
        setState(() {
          _scanning = false;
          if (_result == null && _error == null) {
            _error =
                'No teacher signal found. Ask the teacher to keep the '
                'session open and try again.';
          }
        });
      });
    } catch (error) {
      await _stopScan();
      if (!mounted) return;
      setState(() {
        _scanning = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _onSignal(BleSignal signal) async {
    if (!mounted) return;
    setState(() => _signal = signal);
  }

  Future<void> _submitPresent() async {
    final signal = _signal;
    final open = _open;
    if (signal == null || !signal.qualified || open == null || _submitting || _result != null) {
      return;
    }
    setState(() => _submitting = true);
    final app = context.read<AppState>();
    await app.scanner.stop();
    _timeout?.cancel();
    try {
      final result = await app.checkIn(
        sessionId: open.session.id,
        token: signal.token,
        rssi: signal.smoothedRssi,
      );
      if (!mounted) return;
      setState(() {
        _result = result;
        _scanning = false;
        _submitting = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _scanning = false;
        _submitting = false;
      });
    }
  }

  Future<void> _stopScan() async {
    _timeout?.cancel();
    await _subscription?.cancel();
    _subscription = null;
    await _scanner.stop();
  }

  @override
  void dispose() {
    _timeout?.cancel();
    _subscription?.cancel();
    _scanner.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    final session = _open?.session;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.course.code),
        actions: const [AppMenu()],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
        children: [
          SectionCard(
            title: widget.course.title,
            subtitle: '${widget.course.schedule} · Room ${widget.course.room}',
            child: _loading
                ? const Padding(
                    padding: EdgeInsets.symmetric(vertical: 28),
                    child: Center(child: CircularProgressIndicator()),
                  )
                : _open == null
                ? const EmptyState(
                    icon: Icons.event_busy_outlined,
                    message: 'No active attendance session for this course.',
                  )
                : Column(
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.sensors_rounded,
                            color: AppColors.present,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Live since ${Fmt.time(session!.startsAt)}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          StatusPill(
                            status: AttendanceStatus.present,
                            label: L10n.t('active_session', language),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Teacher token rotates every ${session.ttlSeconds}s. '
                        'Move within a few metres of the teacher.',
                        style: const TextStyle(color: Colors.black54),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 18),
          if (_error != null) ...[
            InfoBanner(
              message: _error!,
              icon: Icons.error_outline_rounded,
              color: Colors.red,
            ),
            const SizedBox(height: 14),
          ],
          if (_result != null) ...[
            _ResultCard(result: _result!),
            const SizedBox(height: 14),
          ],
          if (_open != null && _result == null) ...[
            Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                width: _scanning ? 190 : 156,
                height: _scanning ? 190 : 156,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: (_signal?.qualified ?? false)
                      ? AppColors.present.withValues(alpha: 0.12)
                      : AppColors.primary.withValues(alpha: 0.08),
                  border: Border.all(
                    color: (_signal?.qualified ?? false)
                        ? AppColors.present
                        : AppColors.primary.withValues(alpha: 0.25),
                    width: 2,
                  ),
                ),
                child: Icon(
                  _submitting
                      ? Icons.verified_rounded
                      : _scanning
                      ? Icons.bluetooth_searching_rounded
                      : Icons.bluetooth_rounded,
                  size: 64,
                  color: (_signal?.qualified ?? false)
                      ? AppColors.present
                      : AppColors.primary,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              _submitting
                  ? 'Verifying attendance…'
                  : _scanning
                  ? (_signal == null
                        ? L10n.t('scanning', language)
                        : _signal!.qualified
                        ? L10n.t('ready_to_mark', language)
                        : L10n.t('outside_classroom', language))
                  : 'Tap Scan to detect classroom BLE signal',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: (_signal?.qualified ?? false)
                    ? AppColors.present
                    : AppColors.ink,
              ),
            ),
            if (_signal != null) ...[
              const SizedBox(height: 6),
              Text(
                'Signal ${_signal!.smoothedRssi} dBm · Threshold ${session?.rssiThreshold ?? -70} dBm',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ],
            const SizedBox(height: 20),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: (_signal?.qualified ?? false)
                    ? AppColors.present
                    : Colors.grey.shade300,
                foregroundColor: (_signal?.qualified ?? false)
                    ? Colors.white
                    : Colors.black45,
              ),
              onPressed: (_signal?.qualified ?? false) && !_submitting
                  ? _submitPresent
                  : null,
              icon: const Icon(Icons.check_circle_rounded),
              label: Text(L10n.t('mark_present', language)),
            ),
            const SizedBox(height: 10),
            if (!_scanning)
              OutlinedButton.icon(
                onPressed: _submitting ? null : _start,
                icon: const Icon(Icons.bluetooth_searching_rounded),
                label: Text(L10n.t('check_in_now', language)),
              ),
            if (_scanning) ...[
              const SizedBox(height: 10),
              TextButton(
                onPressed: () async {
                  await _stopScan();
                  if (!mounted) return;
                  setState(() => _scanning = false);
                },
                child: Text(L10n.t('cancel', language)),
              ),
            ],
          ],
          const SizedBox(height: 16),
          const InfoBanner(
            message: 'Keep this screen open while scanning. Weak or missing signal usually means you are too far from the teacher.',
            icon: Icons.info_outline_rounded,
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.result});

  final PresentResult result;

  @override
  Widget build(BuildContext context) {
    final success = result.status != AttendanceStatus.absent;
    final color = result.queued
        ? AppColors.accent
        : success
        ? AppColors.present
        : AppColors.absent;
    return InfoBanner(
      message: result.message,
      icon: result.queued
          ? Icons.cloud_upload_outlined
          : success
          ? Icons.check_circle_outline_rounded
          : Icons.error_outline_rounded,
      color: color,
      action: TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Done'),
      ),
    );
  }
}
