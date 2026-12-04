import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminIndoorConfigScreen extends StatefulWidget {
  const AdminIndoorConfigScreen({super.key});

  @override
  State<AdminIndoorConfigScreen> createState() =>
      _AdminIndoorConfigScreenState();
}

class _AdminIndoorConfigScreenState extends State<AdminIndoorConfigScreen> {
  bool _loading = true;
  bool _saving = false;
  String? _error;

  String _mode = 'auto';
  double _minConfidence = 0.65;
  int _rssiToleranceDb = 12;
  int _attendanceThreshold = 75;
  int _lateAfterMinutes = 10;
  int _offlineGraceSeconds = 300;
  bool _requireBuildingGeofence = true;
  bool _allowUncertainForReview = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cfg = await context.read<AppState>().repository.indoorConfig();
      if (!mounted) return;
      setState(() {
        _mode = cfg.preferredMode;
        _minConfidence = cfg.minConfidenceScore;
        _rssiToleranceDb = cfg.rssiMatchToleranceDb;
        _attendanceThreshold = cfg.attendanceThreshold;
        _lateAfterMinutes = cfg.lateAfterMinutes;
        _offlineGraceSeconds = cfg.offlineGraceSeconds;
        _requireBuildingGeofence = cfg.requireBuildingGeofence;
        _allowUncertainForReview = cfg.allowUncertainForReview;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final app = context.read<AppState>();
      await app.repository.updateIndoorConfig(
        IndoorLocationConfig(
          attendanceThreshold: _attendanceThreshold,
          lateAfterMinutes: _lateAfterMinutes,
          offlineGraceSeconds: _offlineGraceSeconds,
          preferredMode: _mode,
          minConfidenceScore: _minConfidence,
          rssiMatchToleranceDb: _rssiToleranceDb,
          requireBuildingGeofence: _requireBuildingGeofence,
          allowUncertainForReview: _allowUncertainForReview,
        ),
      );
      await app.refreshIndoorConfig();
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Indoor positioning configuration saved.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('indoor_config', language))),
      body: _loading
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
              children: [
                const InfoBanner(
                  message:
                      'Configure indoor location matching and attendance policy. '
                      'Only Admin users can modify these rules.',
                  icon: Icons.admin_panel_settings_outlined,
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'Indoor Positioning Engine',
                  subtitle: 'Priority order and confidence thresholds',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      DropdownButtonFormField<String>(
                        initialValue: _mode,
                        decoration: const InputDecoration(
                          labelText: 'Preferred positioning mode',
                          prefixIcon: Icon(Icons.my_location_rounded),
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: 'auto',
                            child: Text('Auto (Wi-Fi RTT -> Wi-Fi Fingerprint)'),
                          ),
                          DropdownMenuItem(
                            value: 'wifi_rtt',
                            child: Text('Wi-Fi RTT (IEEE 802.11mc) strict'),
                          ),
                          DropdownMenuItem(
                            value: 'wifi_fingerprint',
                            child: Text('Calibrated Wi-Fi Fingerprinting'),
                          ),
                          DropdownMenuItem(
                            value: 'assisted_manual',
                            child: Text('Assisted Teacher Review'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => _mode = v);
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Minimum detection confidence: ${(_minConfidence * 100).round()}%',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Slider(
                        value: _minConfidence,
                        min: 0.4,
                        max: 0.95,
                        divisions: 11,
                        label: '${(_minConfidence * 100).round()}%',
                        onChanged: (v) => setState(() => _minConfidence = v),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Wi-Fi fingerprint RSSI tolerance: ±$_rssiToleranceDb dBm',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Slider(
                        value: _rssiToleranceDb.toDouble(),
                        min: 4,
                        max: 25,
                        divisions: 21,
                        label: '±$_rssiToleranceDb dBm',
                        onChanged: (v) =>
                            setState(() => _rssiToleranceDb = v.round()),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Require building GPS perimeter check'),
                        subtitle: const Text(
                          'Excludes phones outside the building radius when GPS accuracy is <= 35m.',
                        ),
                        value: _requireBuildingGeofence,
                        onChanged: (v) =>
                            setState(() => _requireBuildingGeofence = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Route uncertain detections to teacher review',
                        ),
                        subtitle: const Text(
                          'Borderline or uncalibrated devices show as Uncertain for teacher confirmation.',
                        ),
                        value: _allowUncertainForReview,
                        onChanged: (v) =>
                            setState(() => _allowUncertainForReview = v),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                SectionCard(
                  title: 'Attendance Policy',
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Minimum attendance threshold: $_attendanceThreshold%',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Slider(
                        value: _attendanceThreshold.toDouble(),
                        min: 50,
                        max: 95,
                        divisions: 9,
                        label: '$_attendanceThreshold%',
                        onChanged: (v) =>
                            setState(() => _attendanceThreshold = v.round()),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Mark late after: $_lateAfterMinutes min',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Slider(
                        value: _lateAfterMinutes.toDouble(),
                        min: 0,
                        max: 30,
                        divisions: 15,
                        label: '$_lateAfterMinutes min',
                        onChanged: (v) =>
                            setState(() => _lateAfterMinutes = v.round()),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Offline sync grace window: $_offlineGraceSeconds s',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Slider(
                        value: _offlineGraceSeconds.toDouble(),
                        min: 60,
                        max: 900,
                        divisions: 14,
                        label: '${_offlineGraceSeconds}s',
                        onChanged: (v) =>
                            setState(() => _offlineGraceSeconds = v.round()),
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
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.save_outlined),
                  label: Text(L10n.t('save', language)),
                ),
              ],
            ),
    );
  }
}
