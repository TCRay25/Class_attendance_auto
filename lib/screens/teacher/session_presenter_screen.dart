import 'dart:async';
import 'package:flutter/material.dart';
import '../../localization/app_localizations.dart';
import '../../models/session_model.dart';
import '../../models/challenge_model.dart';
import '../../models/attendance_model.dart';
import '../../services/api_service.dart';
import 'attendance_roster_screen.dart';

class SessionPresenterScreen extends StatefulWidget {
  final SessionModel session;
  final String courseTitle;

  const SessionPresenterScreen({
    super.key,
    required this.session,
    required this.courseTitle,
  });

  @override
  State<SessionPresenterScreen> createState() => _SessionPresenterScreenState();
}

class _SessionPresenterScreenState extends State<SessionPresenterScreen> {
  Timer? _pollingTimer;
  Timer? _countdownTimer;
  ChallengeModel? _currentChallenge;
  SessionRadarModel? _radar;
  int _secondsRemaining = 10;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchChallengeAndRadar();

    // Poll challenge and radar data every 2 seconds
    _pollingTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      _fetchChallengeAndRadar();
    });

    // Local 1-second countdown tick for smooth UI animation
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          if (_secondsRemaining > 1) {
            _secondsRemaining--;
          } else {
            _secondsRemaining = 10;
          }
        });
      }
    });
  }

  void _fetchChallengeAndRadar() async {
    try {
      final challenge = await ApiService().getSessionChallenge(widget.session.id);
      final radar = await ApiService().getSessionRadar(widget.session.id);
      if (mounted) {
        setState(() {
          _currentChallenge = challenge;
          _radar = radar;
          _secondsRemaining = challenge.expiresInSeconds;
          _isLoading = false;
        });
      }
    } catch (e) {
      // In offline simulator fallback, local calculations continue
    }
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _endSession() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('End Attendance Session?'),
        content: const Text('This will finalize attendance calculations for all enrolled students.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('End Session'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ApiService().endSession(widget.session.id);
      if (mounted) {
        Navigator.pop(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final shortCode = _currentChallenge?.shortCode ?? '------';

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A), // Dark presentation backdrop for high projector contrast
      appBar: AppBar(
        backgroundColor: const Color(0xFF1E293B),
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.courseTitle,
              style: const TextStyle(fontSize: 16, color: Colors.white, fontWeight: FontWeight.bold),
            ),
            Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(color: Colors.greenAccent, shape: BoxShape.circle),
                ),
                const SizedBox(width: 6),
                Text(
                  AppLocalizations.tr('active_session'),
                  style: const TextStyle(fontSize: 12, color: Colors.greenAccent),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.people_alt_outlined, color: Colors.white),
            tooltip: 'View Roster',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => AttendanceRosterScreen(
                    sessionId: widget.session.id,
                    courseTitle: widget.courseTitle,
                  ),
                ),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.stop_circle_outlined, color: Colors.redAccent),
            tooltip: 'End Session',
            onPressed: _endSession,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.deepPurpleAccent))
          : SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Presentation Banner / Instructions
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.deepPurpleAccent.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.screen_rotation_alt, color: Colors.amberAccent, size: 20),
                        const SizedBox(width: 8),
                        Text(
                          '${AppLocalizations.tr('code_rotates_in')} $_secondsRemaining ${AppLocalizations.tr('seconds')}',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  // Dynamic QR Box (High-Contrast White on Slate for Projectors)
                  Container(
                    width: 260,
                    height: 260,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.deepPurpleAccent.withOpacity(0.25),
                          blurRadius: 24,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child: CustomPaint(
                      painter: QrPatternPainter(tokenSeed: shortCode),
                      child: Center(
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: const BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.qr_code_scanner, size: 36, color: Colors.deepPurple),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 20),

                  // High-Visibility 6-Digit Short Code for Backrow Students
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.cyanAccent.withOpacity(0.4)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          AppLocalizations.tr('enter_code'),
                          style: TextStyle(color: Colors.grey.shade400, fontSize: 12),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          shortCode,
                          style: const TextStyle(
                            fontSize: 38,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 8,
                            color: Colors.cyanAccent,
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Live Attendance Radar Counter
                  if (_radar != null) ...[
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF1E293B),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                AppLocalizations.tr('radar'),
                                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              Text(
                                'Enrolled: ${_radar!.totalEnrolled}',
                                style: const TextStyle(color: Colors.grey, fontSize: 12),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              _buildRadarStatChip(
                                label: AppLocalizations.tr('present'),
                                count: _radar!.presentCount,
                                color: Colors.greenAccent,
                              ),
                              const SizedBox(width: 8),
                              _buildRadarStatChip(
                                label: AppLocalizations.tr('late'),
                                count: _radar!.lateCount,
                                color: Colors.amberAccent,
                              ),
                              const SizedBox(width: 8),
                              _buildRadarStatChip(
                                label: AppLocalizations.tr('partial'),
                                count: _radar!.partialCount,
                                color: Colors.orangeAccent,
                              ),
                              const SizedBox(width: 8),
                              _buildRadarStatChip(
                                label: AppLocalizations.tr('absent'),
                                count: _radar!.absentCount,
                                color: Colors.redAccent,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 20),

                  // Open Roster Button
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => AttendanceRosterScreen(
                              sessionId: widget.session.id,
                              courseTitle: widget.courseTitle,
                            ),
                          ),
                        );
                      },
                      icon: const Icon(Icons.checklist),
                      label: const Text('Open Student Roster & Overrides', style: TextStyle(fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.deepPurpleAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildRadarStatChip({required String label, required int count, required Color color}) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: color.withOpacity(0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Column(
          children: [
            Text(
              count.toString(),
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(fontSize: 10, color: color.withOpacity(0.9)),
              textAlign: TextAlign.center,
              maxLines: 1,
            ),
          ],
        ),
      ),
    );
  }
}

/// Custom 2D QR Pattern Painter for Crisp Projector Rendering
class QrPatternPainter extends CustomPainter {
  final String tokenSeed;
  QrPatternPainter({required this.tokenSeed});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.fill;

    const int gridSize = 19;
    final cellWidth = size.width / gridSize;
    final cellHeight = size.height / gridSize;

    // Helper to draw QR corner finder patterns
    void drawFinderPattern(double startX, double startY) {
      // Outer 7x7 square
      canvas.drawRect(Rect.fromLTWH(startX, startY, cellWidth * 7, cellHeight * 7), paint);
      // Inner 5x5 clear
      final whitePaint = Paint()..color = Colors.white;
      canvas.drawRect(Rect.fromLTWH(startX + cellWidth, startY + cellHeight, cellWidth * 5, cellHeight * 5), whitePaint);
      // Center 3x3 solid
      canvas.drawRect(Rect.fromLTWH(startX + cellWidth * 2, startY + cellHeight * 2, cellWidth * 3, cellHeight * 3), paint);
    }

    // Top-Left Finder
    drawFinderPattern(0, 0);
    // Top-Right Finder
    drawFinderPattern(size.width - cellWidth * 7, 0);
    // Bottom-Left Finder
    drawFinderPattern(0, size.height - cellHeight * 7);

    // Pseudorandom internal modules based on rotating token seed
    final seedHash = tokenSeed.hashCode;
    for (int r = 0; r < gridSize; r++) {
      for (int c = 0; c < gridSize; c++) {
        // Skip finder areas
        final inTopLeft = r < 8 && c < 8;
        final inTopRight = r < 8 && c > gridSize - 9;
        final inBottomLeft = r > gridSize - 9 && c < 8;
        final inCenter = (r >= 7 && r <= 11) && (c >= 7 && c <= 11);

        if (!inTopLeft && !inTopRight && !inBottomLeft && !inCenter) {
          final bit = ((seedHash * (r + 1) * (c + 1)) ^ (r * 13 + c * 37)) % 3 == 0;
          if (bit) {
            canvas.drawRRect(
              RRect.fromRectAndRadius(
                Rect.fromLTWH(c * cellWidth + 0.5, r * cellHeight + 0.5, cellWidth - 1, cellHeight - 1),
                const Radius.circular(2),
              ),
              paint,
            );
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant QrPatternPainter oldDelegate) => oldDelegate.tokenSeed != tokenSeed;
}
