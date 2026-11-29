import 'package:flutter/material.dart';
import '../../localization/app_localizations.dart';
import '../../models/attendance_model.dart';
import '../../services/api_service.dart';

class AttendanceRosterScreen extends StatefulWidget {
  final String sessionId;
  final String courseTitle;

  const AttendanceRosterScreen({
    super.key,
    required this.sessionId,
    required this.courseTitle,
  });

  @override
  State<AttendanceRosterScreen> createState() => _AttendanceRosterScreenState();
}

class _AttendanceRosterScreenState extends State<AttendanceRosterScreen> {
  SessionRadarModel? _radar;
  bool _isLoading = true;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _loadRoster();
  }

  void _loadRoster() async {
    try {
      final radar = await ApiService().getSessionRadar(widget.sessionId);
      if (mounted) {
        setState(() {
          _radar = radar;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _openOverrideDialog(StudentPresenceItem student) async {
    String selectedStatus = student.status == 'ABSENT' ? 'PRESENT' : student.status;
    String selectedReason = 'MEDICAL_LEAVE';
    final customReasonController = TextEditingController();

    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('${AppLocalizations.tr('manual_override')}: ${student.fullName}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Student ID: ${student.studentId}', style: const TextStyle(fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                const Text('New Status:'),
                DropdownButton<String>(
                  value: selectedStatus,
                  isExpanded: true,
                  items: ['PRESENT', 'LATE', 'PARTIAL', 'ABSENT']
                      .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedStatus = val);
                  },
                ),
                const SizedBox(height: 16),
                Text('${AppLocalizations.tr('override_reason')}:'),
                DropdownButton<String>(
                  value: selectedReason,
                  isExpanded: true,
                  items: const [
                    DropdownMenuItem(value: 'MEDICAL_LEAVE', child: Text('Medical Leave / Sickness')),
                    DropdownMenuItem(value: 'PERMITTED_LEAVE', child: Text('Official University Duty')),
                    DropdownMenuItem(value: 'DEVICE_MALFUNCTION', child: Text('Phone Dead Battery / Malfunction')),
                    DropdownMenuItem(value: 'TECHNICAL_GLITCH', child: Text('Network / Connectivity Glitch')),
                  ],
                  onChanged: (val) {
                    if (val != null) setDialogState(() => selectedReason = val);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: customReasonController,
                  decoration: const InputDecoration(
                    labelText: 'Optional details / remarks',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: Colors.deepPurple, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save Override'),
            ),
          ],
        ),
      ),
    );

    if (result == true) {
      final fullReason = customReasonController.text.isNotEmpty
          ? '$selectedReason: ${customReasonController.text}'
          : selectedReason;

      await ApiService().manualOverride(
        sessionId: widget.sessionId,
        studentId: student.id,
        newStatus: selectedStatus,
        reason: fullReason,
      );

      _loadRoster();
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'PRESENT':
        return Colors.green;
      case 'LATE':
        return Colors.amber.shade700;
      case 'PARTIAL':
        return Colors.orange;
      case 'ABSENT':
      default:
        return Colors.red;
    }
  }

  @override
  Widget build(BuildContext context) {
    final roster = _radar?.roster.where((s) {
      final q = _searchQuery.toLowerCase();
      return s.fullName.toLowerCase().contains(q) || s.studentId.toLowerCase().contains(q);
    }).toList() ?? [];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.courseTitle),
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                // Search bar
                Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search by student name or ID...',
                      prefixIcon: const Icon(Icons.search),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                    ),
                    onChanged: (val) => setState(() => _searchQuery = val),
                  ),
                ),

                // Roster List
                Expanded(
                  child: ListView.separated(
                    itemCount: roster.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (ctx, idx) {
                      final student = roster[idx];
                      final color = _getStatusColor(student.status);

                      return ListTile(
                        onTap: () => _openOverrideDialog(student),
                        leading: CircleAvatar(
                          backgroundColor: color.withOpacity(0.15),
                          child: Text(
                            student.fullName.isNotEmpty ? student.fullName[0] : 'S',
                            style: TextStyle(color: color, fontWeight: FontWeight.bold),
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(student.fullName, style: const TextStyle(fontWeight: FontWeight.bold)),
                            if (student.isOverridden) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: Colors.blue.shade50,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: Colors.blue.shade200),
                                ),
                                child: const Text(
                                  'Manual',
                                  style: TextStyle(fontSize: 10, color: Colors.blue, fontWeight: FontWeight.bold),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ID: ${student.studentId} • Score: ${student.presencePercentage.toStringAsFixed(0)}%'),
                            if (student.overrideReason != null)
                              Text(
                                'Note: ${student.overrideReason}',
                                style: TextStyle(fontSize: 11, color: Colors.grey.shade600, fontStyle: FontStyle.italic),
                              ),
                          ],
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: color.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(color: color.withOpacity(0.4)),
                          ),
                          child: Text(
                            student.status,
                            style: TextStyle(color: color, fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
