import 'package:flutter/material.dart';
import '../../localization/app_localizations.dart';
import '../../models/course_model.dart';
import '../../services/api_service.dart';
import '../../services/geofence_service.dart';
import '../../services/offline_sync_service.dart';
import '../../models/offline_record_model.dart';

class StudentCheckInScreen extends StatefulWidget {
  final CourseModel course;
  final String sessionId;

  const StudentCheckInScreen({
    super.key,
    required this.course,
    required this.sessionId,
  });

  @override
  State<StudentCheckInScreen> createState() => _StudentCheckInScreenState();
}

class _StudentCheckInScreenState extends State<StudentCheckInScreen>
    with SingleTickerProviderStateMixin {
  final _codeController = TextEditingController();
  late AnimationController _laserController;
  bool _isSubmitting = false;
  String? _statusMessage;
  bool _isSuccess = false;

  // Anti-spoofing and proximity simulation toggles for interactive demonstration
  bool _simulateMockGps = false;
  bool _simulateFarDistance = false;
  bool _simulateOffline = false;

  @override
  void initState() {
    super.initState();
    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _laserController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  void _submitCheckIn(String tokenOrCode) async {
    final cleanCode = tokenOrCode.trim();
    if (cleanCode.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please scan QR or enter the 6-digit code')),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
      _statusMessage = null;
    });

    // Determine simulated GPS coordinates
    final double userLat = _simulateFarDistance
        ? GeofenceService.defaultLat + 0.05 // ~5.5 km away
        : GeofenceService.defaultLat + 0.0001; // ~15m away
    final double userLon = _simulateFarDistance
        ? GeofenceService.defaultLon + 0.05
        : GeofenceService.defaultLon + 0.0001;

    final gpsPayload = {
      'latitude': userLat,
      'longitude': userLon,
      'accuracy': 8.5,
      'is_mock': _simulateMockGps,
    };

    // If simulating offline network failure, save directly to queue
    if (_simulateOffline) {
      await Future.delayed(const Duration(milliseconds: 600));
      final offlineRecord = OfflineRecordModel(
        id: 'off-${DateTime.now().millisecondsSinceEpoch}',
        sessionId: widget.sessionId,
        courseTitle: widget.course.title,
        tokenOrShortCode: cleanCode,
        gps: gpsPayload,
        timestampMs: DateTime.now().millisecondsSinceEpoch,
      );
      OfflineSyncService().addRecord(offlineRecord);

      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _isSuccess = true;
          _statusMessage = '⚠️ No network connection. Attendance safely queued in offline storage. Will auto-sync when connected.';
        });
      }
      return;
    }

    // Attempt live server verification
    try {
      final user = ApiService().currentUser;
      final deviceUuid = user?.boundDevice?['device_uuid'] ?? 'gstu-phone-uuid-001';

      final res = await ApiService().checkIn(
        sessionId: widget.sessionId,
        deviceUuid: deviceUuid,
        tokenOrShortCode: cleanCode,
        gps: gpsPayload,
      );

      if (!mounted) return;
      setState(() {
        _isSuccess = res['success'] == true;
        _statusMessage = res['message'] ?? 'Attendance verified.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSuccess = false;
        _statusMessage = e.toString().replaceAll('Exception: ', '');
      });
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
        title: Text(widget.course.code),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Scanner Viewfinder Area
            Container(
              height: 240,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.black45,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: Colors.tealAccent.withOpacity(0.5), width: 2),
              ),
              child: Stack(
                children: [
                  Center(
                    child: Container(
                      width: 170,
                      height: 170,
                      decoration: BoxDecoration(
                        border: Border.all(color: Colors.white30, width: 1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(Icons.qr_code_scanner, size: 48, color: Colors.tealAccent),
                          SizedBox(height: 8),
                          Text('Align Dynamic QR', style: TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                    ),
                  ),

                  // Animated Scanning Laser Bar
                  AnimatedBuilder(
                    animation: _laserController,
                    builder: (context, child) {
                      return Positioned(
                        top: 35 + (_laserController.value * 165),
                        left: 40,
                        right: 40,
                        child: Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: Colors.tealAccent,
                            boxShadow: [
                              BoxShadow(color: Colors.tealAccent.withOpacity(0.8), blurRadius: 8, spreadRadius: 1),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            // 6-Digit Manual Code Entry Field
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppLocalizations.tr('enter_code'),
                    style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _codeController,
                          keyboardType: TextInputType.number,
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            letterSpacing: 6,
                            fontWeight: FontWeight.bold,
                          ),
                          decoration: InputDecoration(
                            counterText: '',
                            hintText: '000000',
                            hintStyle: TextStyle(color: Colors.white.withOpacity(0.2)),
                            filled: true,
                            fillColor: const Color(0xFF0F172A),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.teal.shade700),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      ElevatedButton(
                        onPressed: _isSubmitting ? null : () => _submitCheckIn(_codeController.text),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.tealAccent.shade700,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Text('Verify', style: TextStyle(fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Status / Result Feedback Banner
            if (_statusMessage != null) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: _isSuccess ? Colors.green.shade900.withOpacity(0.5) : Colors.red.shade900.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _isSuccess ? Colors.greenAccent : Colors.redAccent),
                ),
                child: Row(
                  children: [
                    Icon(
                      _isSuccess ? Icons.check_circle : Icons.error_outline,
                      color: _isSuccess ? Colors.greenAccent : Colors.redAccent,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _statusMessage!,
                        style: TextStyle(color: _isSuccess ? Colors.greenAccent : Colors.redAccent, fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Sensor & Anti-Spoofing Diagnostic Toggles (For Test & Verification)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFF1E293B),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    '🛡️ Security & Sensor Diagnostics',
                    style: TextStyle(color: Colors.grey, fontSize: 12, fontWeight: FontWeight.bold),
                  ),
                  const Divider(color: Colors.white12),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Simulate Outside Geofence', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: Text(
                      _simulateFarDistance ? 'Location: 5.5km away (Should fail)' : 'Location: Room 402 (~15m)',
                      style: TextStyle(color: _simulateFarDistance ? Colors.redAccent : Colors.greenAccent, fontSize: 11),
                    ),
                    value: _simulateFarDistance,
                    onChanged: (val) => setState(() => _simulateFarDistance = val),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Simulate Mock Location (Fake GPS)', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: Text(
                      _simulateMockGps ? 'Fake GPS flag: True (Should fail)' : 'Fake GPS flag: False',
                      style: TextStyle(color: _simulateMockGps ? Colors.redAccent : Colors.greenAccent, fontSize: 11),
                    ),
                    value: _simulateMockGps,
                    onChanged: (val) => setState(() => _simulateMockGps = val),
                  ),
                  SwitchListTile(
                    dense: true,
                    title: const Text('Simulate Offline Mode', style: TextStyle(color: Colors.white, fontSize: 13)),
                    subtitle: Text(
                      _simulateOffline ? 'Network: Disconnected (Will queue locally)' : 'Network: Connected',
                      style: TextStyle(color: _simulateOffline ? Colors.amberAccent : Colors.greenAccent, fontSize: 11),
                    ),
                    value: _simulateOffline,
                    onChanged: (val) => setState(() => _simulateOffline = val),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
