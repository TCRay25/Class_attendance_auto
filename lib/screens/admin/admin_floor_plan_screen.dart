import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/indoor_locator.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';

class AdminFloorPlanScreen extends StatefulWidget {
  const AdminFloorPlanScreen({
    super.key,
    required this.building,
    required this.floor,
  });

  final Building building;
  final Floor floor;

  @override
  State<AdminFloorPlanScreen> createState() => _AdminFloorPlanScreenState();
}

class _AdminFloorPlanScreenState extends State<AdminFloorPlanScreen> {
  late Floor _floor;
  List<Room> _rooms = [];
  List<RoomAccessPoint> _aps = [];
  String? _selectedRoomId;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    _floor = widget.floor;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repo = context.read<AppState>().repository;
      final floors = await repo.floors(widget.building.id);
      _floor = floors.firstWhere(
        (f) => f.id == widget.floor.id,
        orElse: () => widget.floor,
      );
      final rooms = await repo.rooms(
        buildingId: widget.building.id,
        floorId: _floor.id,
      );
      final aps = await repo.roomAccessPoints(_floor.id);
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _aps = aps;
        if (_selectedRoomId == null ||
            !rooms.any((r) => r.id == _selectedRoomId)) {
          _selectedRoomId = rooms.isNotEmpty ? rooms.first.id : null;
        }
        _loading = false;
        _recomputeValidation();
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  Room? get _selectedRoom {
    if (_selectedRoomId == null) return null;
    for (final r in _rooms) {
      if (r.id == _selectedRoomId) return r;
    }
    return null;
  }

  void _recomputeValidation() {
    final sel = _selectedRoom;
    if (sel == null) {
      _validationError = null;
      return;
    }
    _validationError = IndoorLocator.validateRoomPlacement(
      floor: _floor,
      candidate: sel,
      existingRooms: _rooms,
    );
  }

  void _updateSelectedRoom(Room updated) {
    final idx = _rooms.indexWhere((r) => r.id == updated.id);
    if (idx < 0) return;
    setState(() {
      _rooms[idx] = updated;
      _recomputeValidation();
    });
  }

  Future<void> _saveSelected() async {
    final room = _selectedRoom;
    if (room == null) return;
    final validation = IndoorLocator.validateRoomPlacement(
      floor: _floor,
      candidate: room,
      existingRooms: _rooms,
    );
    if (validation != null) {
      setState(() => _validationError = validation);
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await context.read<AppState>().repository.saveRoom(
        id: room.id,
        buildingId: room.buildingId,
        floorId: room.floorId,
        code: room.code,
        name: room.name,
        centerLat: room.centerLat,
        centerLon: room.centerLon,
        widthM: room.widthM,
        lengthM: room.lengthM,
        heightM: room.heightM,
        originXM: room.originXM,
        originYM: room.originYM,
        rotationDeg: room.rotationDeg,
        boundaryType: room.boundaryType,
        boundaryPoints: room.boundaryPoints,
        positioningMode: room.positioningMode,
        minConfidenceScore: room.minConfidenceScore,
        attendanceThreshold: room.attendanceThreshold,
      );
      _updateSelectedRoom(saved);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved layout for ${saved.displayLabel}.')),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = error.toString();
      });
    }
  }

  Future<void> _addCorridor() async {
    final labelCtrl = TextEditingController(text: 'Corridor');
    final xCtrl = TextEditingController(text: '1');
    final yCtrl = TextEditingController(text: '13');
    final wCtrl = TextEditingController(
      text: (_floor.widthM - 2).clamp(4, 60).toStringAsFixed(0),
    );
    final lCtrl = TextEditingController(text: '3');

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Corridor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: labelCtrl,
                decoration: const InputDecoration(labelText: 'Corridor Label'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: xCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'X (m)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: yCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Y (m)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: wCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Width (m)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Length (m)'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final nextCorridors = [
      ..._floor.corridors,
      FloorCorridor(
        id: 'cor-${DateTime.now().microsecondsSinceEpoch}',
        label: labelCtrl.text.trim().isEmpty
            ? 'Corridor'
            : labelCtrl.text.trim(),
        x: double.tryParse(xCtrl.text) ?? 1,
        y: double.tryParse(yCtrl.text) ?? 13,
        width: double.tryParse(wCtrl.text) ?? 10,
        length: double.tryParse(lCtrl.text) ?? 3,
      ),
    ];
    try {
      final saved = await context.read<AppState>().repository.saveFloor(
        id: _floor.id,
        buildingId: _floor.buildingId,
        floorNumber: _floor.floorNumber,
        name: _floor.name,
        widthM: _floor.widthM,
        lengthM: _floor.lengthM,
        elevationM: _floor.elevationM,
        corridors: nextCorridors,
      );
      if (!mounted) return;
      setState(() => _floor = saved);
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  Future<void> _removeCorridor(FloorCorridor c) async {
    final next = _floor.corridors.where((item) => item.id != c.id).toList();
    try {
      final saved = await context.read<AppState>().repository.saveFloor(
        id: _floor.id,
        buildingId: _floor.buildingId,
        floorNumber: _floor.floorNumber,
        name: _floor.name,
        widthM: _floor.widthM,
        lengthM: _floor.lengthM,
        elevationM: _floor.elevationM,
        corridors: next,
      );
      if (!mounted) return;
      setState(() => _floor = saved);
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selectedRoom;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.building.code} · ${_floor.name}'),
        actions: [
          IconButton(
            tooltip: 'Add Corridor',
            onPressed: _addCorridor,
            icon: const Icon(Icons.route_outlined),
          ),
          if (selected != null)
            TextButton.icon(
              onPressed: _saving || _validationError != null
                  ? null
                  : _saveSelected,
              icon: _saving
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
              label: const Text('Save'),
            ),
        ],
      ),
      body: _loading
          ? const LoadingView()
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                if (_error != null) ...[
                  InfoBanner(
                    message: _error!,
                    icon: Icons.error_outline_rounded,
                    color: AppColors.absent,
                  ),
                  const SizedBox(height: 10),
                ],
                if (_validationError != null) ...[
                  InfoBanner(
                    message: _validationError!,
                    icon: Icons.warning_amber_rounded,
                    color: AppColors.absent,
                  ),
                  const SizedBox(height: 10),
                ],
                SectionCard(
                  title:
                      'Floor Plan (${_floor.widthM.toStringAsFixed(0)}m × ${_floor.lengthM.toStringAsFixed(0)}m)',
                  subtitle:
                      'Tap a room rectangle to select, drag to reposition. Overlapping boundaries are blocked.',
                  trailing: TextButton.icon(
                    onPressed: _addCorridor,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Corridor'),
                  ),
                  child: Column(
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final canvasWidth = constraints.maxWidth;
                          final pxPerMeterX = canvasWidth / _floor.widthM;
                          final rawHeight = _floor.lengthM * pxPerMeterX;
                          final canvasHeight = rawHeight.clamp(220.0, 420.0);
                          final pxPerMeterY = canvasHeight / _floor.lengthM;
                          final mScale = pxPerMeterX < pxPerMeterY
                              ? pxPerMeterX
                              : pxPerMeterY;

                          return GestureDetector(
                            onTapUp: (details) {
                              final mx = details.localPosition.dx / mScale;
                              final my = details.localPosition.dy / mScale;
                              for (final r in _rooms) {
                                final poly = r.effectivePolygon();
                                if (IndoorLocator.isPointInPolygon(
                                  RoomPoint(x: mx, y: my),
                                  poly,
                                )) {
                                  setState(() {
                                    _selectedRoomId = r.id;
                                    _recomputeValidation();
                                  });
                                  return;
                                }
                              }
                            },
                            onPanUpdate: (details) {
                              final cur = _selectedRoom;
                              if (cur == null) return;
                              final dxM = details.delta.dx / mScale;
                              final dyM = details.delta.dy / mScale;
                              final newX = (cur.originXM + dxM).clamp(
                                0.0,
                                (_floor.widthM - cur.widthM).clamp(
                                  0.0,
                                  _floor.widthM,
                                ),
                              );
                              final newY = (cur.originYM + dyM).clamp(
                                0.0,
                                (_floor.lengthM - cur.lengthM).clamp(
                                  0.0,
                                  _floor.lengthM,
                                ),
                              );
                              _updateSelectedRoom(
                                cur.copyWith(
                                  originXM: (newX * 2).round() / 2,
                                  originYM: (newY * 2).round() / 2,
                                ),
                              );
                            },
                            child: Container(
                              width: canvasWidth,
                              height: canvasHeight,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: CustomPaint(
                                painter: _FloorPlanPainter(
                                  floor: _floor,
                                  rooms: _rooms,
                                  aps: _aps,
                                  selectedRoomId: _selectedRoomId,
                                  hasOverlapError: _validationError != null,
                                  pxPerMeter: mScale,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (_floor.corridors.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: _floor.corridors
                              .map(
                                (c) => InputChip(
                                  label: Text(
                                    '${c.label} (${c.width.toStringAsFixed(0)}×${c.length.toStringAsFixed(0)}m)',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  onDeleted: () => _removeCorridor(c),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ),
                ),
                if (selected != null) ...[
                  const SizedBox(height: 14),
                  SectionCard(
                    title: '${selected.displayLabel} · Boundary & Dimensions',
                    subtitle:
                        'Position (${selected.originXM.toStringAsFixed(1)}m, ${selected.originYM.toStringAsFixed(1)}m) · '
                        '${selected.widthM.toStringAsFixed(1)}m × ${selected.lengthM.toStringAsFixed(1)}m × ${selected.heightM.toStringAsFixed(1)}m',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Width: ${selected.widthM.toStringAsFixed(1)} m',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Slider(
                          value: selected.widthM.clamp(2, _floor.widthM),
                          min: 2,
                          max: _floor.widthM,
                          onChanged: (v) => _updateSelectedRoom(
                            selected.copyWith(widthM: (v * 2).round() / 2),
                          ),
                        ),
                        Text(
                          'Length: ${selected.lengthM.toStringAsFixed(1)} m',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Slider(
                          value: selected.lengthM.clamp(2, _floor.lengthM),
                          min: 2,
                          max: _floor.lengthM,
                          onChanged: (v) => _updateSelectedRoom(
                            selected.copyWith(lengthM: (v * 2).round() / 2),
                          ),
                        ),
                        Text(
                          'Height: ${selected.heightM.toStringAsFixed(1)} m',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        Slider(
                          value: selected.heightM.clamp(2.0, 8.0),
                          min: 2.0,
                          max: 8.0,
                          onChanged: (v) => _updateSelectedRoom(
                            selected.copyWith(heightM: (v * 2).round() / 2),
                          ),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.icon(
                          onPressed: _saving || _validationError != null
                              ? null
                              : _saveSelected,
                          icon: const Icon(Icons.save_outlined),
                          label: Text('Save ${selected.displayLabel} Boundary'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

class _FloorPlanPainter extends CustomPainter {
  const _FloorPlanPainter({
    required this.floor,
    required this.rooms,
    required this.aps,
    required this.selectedRoomId,
    required this.hasOverlapError,
    required this.pxPerMeter,
  });

  final Floor floor;
  final List<Room> rooms;
  final List<RoomAccessPoint> aps;
  final String? selectedRoomId;
  final bool hasOverlapError;
  final double pxPerMeter;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = AppColors.primaryDark.withValues(alpha: 0.06)
      ..strokeWidth = 1;

    for (var x = 0.0; x <= floor.widthM; x += 2.0) {
      final dx = x * pxPerMeter;
      canvas.drawLine(
        Offset(dx, 0),
        Offset(dx, floor.lengthM * pxPerMeter),
        gridPaint,
      );
    }
    for (var y = 0.0; y <= floor.lengthM; y += 2.0) {
      final dy = y * pxPerMeter;
      canvas.drawLine(
        Offset(0, dy),
        Offset(floor.widthM * pxPerMeter, dy),
        gridPaint,
      );
    }

    // Draw corridors first
    for (final c in floor.corridors) {
      final rect = Rect.fromLTWH(
        c.x * pxPerMeter,
        c.y * pxPerMeter,
        c.width * pxPerMeter,
        c.length * pxPerMeter,
      );
      canvas.drawRect(
        rect,
        Paint()..color = AppColors.muted.withValues(alpha: 0.14),
      );
      canvas.drawRect(
        rect,
        Paint()
          ..color = AppColors.muted.withValues(alpha: 0.4)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
      final tp = TextPainter(
        text: TextSpan(
          text: c.label.toUpperCase(),
          style: const TextStyle(
            color: AppColors.muted,
            fontSize: 9,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.1,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(rect.center.dx - tp.width / 2, rect.center.dy - tp.height / 2),
      );
    }

    // Draw rooms as architectural rectangles/squares
    for (final room in rooms) {
      final isSelected = room.id == selectedRoomId;
      final poly = room.effectivePolygon();
      if (poly.length < 3) continue;

      final path = Path()
        ..moveTo(poly.first.x * pxPerMeter, poly.first.y * pxPerMeter);
      for (var i = 1; i < poly.length; i++) {
        path.lineTo(poly[i].x * pxPerMeter, poly[i].y * pxPerMeter);
      }
      path.close();

      final color = isSelected && hasOverlapError
          ? AppColors.absent
          : isSelected
          ? AppColors.primary
          : AppColors.primaryDark;

      canvas.drawPath(
        path,
        Paint()..color = color.withValues(alpha: isSelected ? 0.18 : 0.08),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..strokeWidth = isSelected ? 2.6 : 1.5
          ..style = PaintingStyle.stroke,
      );

      var cx = 0.0;
      var cy = 0.0;
      for (final p in poly) {
        cx += p.x;
        cy += p.y;
      }
      cx = (cx / poly.length) * pxPerMeter;
      cy = (cy / poly.length) * pxPerMeter;

      final tp = TextPainter(
        text: TextSpan(
          text:
              '${room.displayLabel}\n${room.widthM.toStringAsFixed(0)}×${room.lengthM.toStringAsFixed(0)}m',
          style: TextStyle(
            color: isSelected && hasOverlapError
                ? AppColors.absent
                : AppColors.ink,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
    }

    final apPaint = Paint()..color = AppColors.accent;
    for (final ap in aps) {
      canvas.drawCircle(
        Offset(ap.posXM * pxPerMeter, ap.posYM * pxPerMeter),
        4.5,
        apPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _FloorPlanPainter oldDelegate) => true;
}
