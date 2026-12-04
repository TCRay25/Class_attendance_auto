import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
  List<Room> _rooms = [];
  List<RoomAccessPoint> _aps = [];
  String? _selectedRoomId;
  bool _loading = true;
  bool _saving = false;
  String? _error;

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
      final repo = context.read<AppState>().repository;
      final rooms = await repo.rooms(
        buildingId: widget.building.id,
        floorId: widget.floor.id,
      );
      final aps = await repo.roomAccessPoints(widget.floor.id);
      if (!mounted) return;
      setState(() {
        _rooms = rooms;
        _aps = aps;
        _selectedRoomId ??= rooms.isNotEmpty ? rooms.first.id : null;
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

  Room? get _selectedRoom {
    if (_selectedRoomId == null) return null;
    for (final r in _rooms) {
      if (r.id == _selectedRoomId) return r;
    }
    return null;
  }

  void _updateSelectedRoom(Room updated) {
    final idx = _rooms.indexWhere((r) => r.id == updated.id);
    if (idx < 0) return;
    setState(() {
      _rooms[idx] = updated;
    });
  }

  Future<void> _saveSelected() async {
    final room = _selectedRoom;
    if (room == null) return;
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
        lateAfterMinutes: room.lateAfterMinutes,
        attendanceThreshold: room.attendanceThreshold,
      );
      _updateSelectedRoom(saved);
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Saved layout for Room ${saved.code}.')),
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
    final selected = _selectedRoom;
    return Scaffold(
      appBar: AppBar(
        title: Text('${widget.building.code} · ${widget.floor.name}'),
        actions: [
          if (selected != null)
            TextButton.icon(
              onPressed: _saving ? null : _saveSelected,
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
                    color: Colors.red,
                  ),
                  const SizedBox(height: 10),
                ],
                SectionCard(
                  title:
                      'Interactive Floor Plan (${widget.floor.widthM.toStringAsFixed(0)}m × ${widget.floor.lengthM.toStringAsFixed(0)}m)',
                  subtitle:
                      'Tap a room to select, drag to reposition on the 1m grid',
                  child: Column(
                    children: [
                      LayoutBuilder(
                        builder: (context, constraints) {
                          final canvasWidth = constraints.maxWidth;
                          final scale = canvasWidth / widget.floor.widthM;
                          final canvasHeight = (widget.floor.lengthM * scale)
                              .clamp(220.0, 420.0);
                          final pxPerMeterX = canvasWidth / widget.floor.widthM;
                          final pxPerMeterY =
                              canvasHeight / widget.floor.lengthM;
                          final mScale = pxPerMeterX < pxPerMeterY
                              ? pxPerMeterX
                              : pxPerMeterY;

                          return GestureDetector(
                            onTapUp: (details) {
                              final mx = details.localPosition.dx / mScale;
                              final my = details.localPosition.dy / mScale;
                              for (final r in _rooms) {
                                final poly = r.effectivePolygon();
                                if (_containsPoint(mx, my, poly)) {
                                  setState(() => _selectedRoomId = r.id);
                                  return;
                                }
                              }
                            },
                            onPanUpdate: (details) {
                              final cur = _selectedRoom;
                              if (cur == null) return;
                              final dxM = details.delta.dx / mScale;
                              final dyM = details.delta.dy / mScale;
                              if (cur.boundaryType ==
                                      RoomBoundaryType.polygon &&
                                  cur.boundaryPoints.isNotEmpty) {
                                _updateSelectedRoom(
                                  cur.copyWith(
                                    boundaryPoints: cur.boundaryPoints
                                        .map(
                                          (p) => RoomPoint(
                                            x: (p.x + dxM).clamp(
                                              0.0,
                                              widget.floor.widthM,
                                            ),
                                            y: (p.y + dyM).clamp(
                                              0.0,
                                              widget.floor.lengthM,
                                            ),
                                          ),
                                        )
                                        .toList(),
                                  ),
                                );
                              } else {
                                final newX = (cur.originXM + dxM).clamp(
                                  0.0,
                                  (widget.floor.widthM - cur.widthM).clamp(
                                    0.0,
                                    widget.floor.widthM,
                                  ),
                                );
                                final newY = (cur.originYM + dyM).clamp(
                                  0.0,
                                  (widget.floor.lengthM - cur.lengthM).clamp(
                                    0.0,
                                    widget.floor.lengthM,
                                  ),
                                );
                                _updateSelectedRoom(
                                  cur.copyWith(
                                    originXM: (newX * 2).round() / 2,
                                    originYM: (newY * 2).round() / 2,
                                  ),
                                );
                              }
                            },
                            child: Container(
                              width: canvasWidth,
                              height: canvasHeight,
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: AppColors.adminNavy.withValues(
                                    alpha: 0.25,
                                  ),
                                ),
                              ),
                              child: CustomPaint(
                                painter: _FloorPlanPainter(
                                  floor: widget.floor,
                                  rooms: _rooms,
                                  aps: _aps,
                                  selectedRoomId: _selectedRoomId,
                                  pxPerMeter: mScale,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: const [
                          Icon(
                            Icons.wifi_tethering_rounded,
                            size: 16,
                            color: AppColors.accent,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Wi-Fi APs',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                          SizedBox(width: 14),
                          Icon(
                            Icons.crop_square_rounded,
                            size: 16,
                            color: AppColors.primary,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'Selected Room Boundary',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (selected != null) ...[
                  const SizedBox(height: 14),
                  SectionCard(
                    title: 'Boundary Editor · Room ${selected.code}',
                    subtitle:
                        '${selected.name} (${selected.widthM.toStringAsFixed(1)}m × ${selected.lengthM.toStringAsFixed(1)}m × ${selected.heightM.toStringAsFixed(1)}m)',
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SegmentedButton<RoomBoundaryType>(
                          segments: const [
                            ButtonSegment(
                              value: RoomBoundaryType.rectangle,
                              label: Text('Rectangle'),
                              icon: Icon(Icons.crop_square_rounded),
                            ),
                            ButtonSegment(
                              value: RoomBoundaryType.polygon,
                              label: Text('Polygon (future-ready)'),
                              icon: Icon(Icons.polyline_rounded),
                            ),
                          ],
                          selected: {selected.boundaryType},
                          onSelectionChanged: (val) {
                            final nextType = val.first;
                            if (nextType == RoomBoundaryType.polygon &&
                                selected.boundaryPoints.length < 3) {
                              _updateSelectedRoom(
                                selected.copyWith(
                                  boundaryType: nextType,
                                  boundaryPoints: selected.effectivePolygon(),
                                ),
                              );
                            } else {
                              _updateSelectedRoom(
                                selected.copyWith(boundaryType: nextType),
                              );
                            }
                          },
                        ),
                        const SizedBox(height: 14),
                        if (selected.boundaryType ==
                            RoomBoundaryType.rectangle) ...[
                          Text(
                            'Width: ${selected.widthM.toStringAsFixed(1)} m',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Slider(
                            value: selected.widthM.clamp(2, widget.floor.widthM),
                            min: 2,
                            max: widget.floor.widthM,
                            onChanged: (v) => _updateSelectedRoom(
                              selected.copyWith(widthM: (v * 2).round() / 2),
                            ),
                          ),
                          Text(
                            'Length: ${selected.lengthM.toStringAsFixed(1)} m',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Slider(
                            value: selected.lengthM.clamp(
                              2,
                              widget.floor.lengthM,
                            ),
                            min: 2,
                            max: widget.floor.lengthM,
                            onChanged: (v) => _updateSelectedRoom(
                              selected.copyWith(lengthM: (v * 2).round() / 2),
                            ),
                          ),
                          Text(
                            'Rotation: ${selected.rotationDeg.toStringAsFixed(0)}°',
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Slider(
                            value: selected.rotationDeg.clamp(-180, 180),
                            min: -180,
                            max: 180,
                            divisions: 24,
                            onChanged: (v) => _updateSelectedRoom(
                              selected.copyWith(rotationDeg: v),
                            ),
                          ),
                        ] else ...[
                          const Text(
                            'Polygon boundary vertices (meters relative to floor origin):',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (
                            var i = 0;
                            i < selected.boundaryPoints.length;
                            i++
                          )
                            Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: Row(
                                children: [
                                  Text(
                                    'V${i + 1}: (${selected.boundaryPoints[i].x.toStringAsFixed(1)}m, ${selected.boundaryPoints[i].y.toStringAsFixed(1)}m)',
                                    style: const TextStyle(fontSize: 13),
                                  ),
                                  const Spacer(),
                                  IconButton(
                                    icon: const Icon(Icons.remove_circle_outline, size: 18),
                                    onPressed:
                                        selected.boundaryPoints.length > 3
                                        ? () {
                                            final next = List<RoomPoint>.from(
                                              selected.boundaryPoints,
                                            )..removeAt(i);
                                            _updateSelectedRoom(
                                              selected.copyWith(
                                                boundaryPoints: next,
                                              ),
                                            );
                                          }
                                        : null,
                                  ),
                                ],
                              ),
                            ),
                        ],
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          onPressed: _saving ? null : _saveSelected,
                          icon: const Icon(Icons.save_outlined),
                          label: Text('Save Room ${selected.code} Boundary'),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }

  bool _containsPoint(double x, double y, List<RoomPoint> poly) {
    if (poly.length < 3) return false;
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final xi = poly[i].x;
      final yi = poly[i].y;
      final xj = poly[j].x;
      final yj = poly[j].y;
      final hit =
          ((yi > y) != (yj > y)) &&
          (x < (xj - xi) * (y - yi) / ((yj - yi) == 0 ? 1e-9 : (yj - yi)) + xi);
      if (hit) inside = !inside;
    }
    return inside;
  }
}

class _FloorPlanPainter extends CustomPainter {
  const _FloorPlanPainter({
    required this.floor,
    required this.rooms,
    required this.aps,
    required this.selectedRoomId,
    required this.pxPerMeter,
  });

  final Floor floor;
  final List<Room> rooms;
  final List<RoomAccessPoint> aps;
  final String? selectedRoomId;
  final double pxPerMeter;

  @override
  void paint(Canvas canvas, Size size) {
    final gridPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.06)
      ..strokeWidth = 1;

    // 2m grid lines
    for (var x = 0.0; x <= floor.widthM; x += 2.0) {
      final dx = x * pxPerMeter;
      canvas.drawLine(Offset(dx, 0), Offset(dx, floor.lengthM * pxPerMeter), gridPaint);
    }
    for (var y = 0.0; y <= floor.lengthM; y += 2.0) {
      final dy = y * pxPerMeter;
      canvas.drawLine(Offset(0, dy), Offset(floor.widthM * pxPerMeter, dy), gridPaint);
    }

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

      final fill = Paint()
        ..color = (isSelected ? AppColors.primary : AppColors.adminNavy)
            .withValues(alpha: isSelected ? 0.22 : 0.10)
        ..style = PaintingStyle.fill;
      final stroke = Paint()
        ..color = isSelected ? AppColors.primary : AppColors.adminNavy
        ..strokeWidth = isSelected ? 2.5 : 1.4
        ..style = PaintingStyle.stroke;

      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);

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
          text: '${room.code}\n${room.widthM.toStringAsFixed(0)}×${room.lengthM.toStringAsFixed(0)}m',
          style: TextStyle(
            color: isSelected ? AppColors.primaryDark : AppColors.ink,
            fontSize: 11,
            fontWeight: FontWeight.w800,
          ),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(cx - tp.width / 2, cy - tp.height / 2));
    }

    // Draw registered AP anchors
    final apPaint = Paint()..color = AppColors.accent;
    for (final ap in aps) {
      final pt = Offset(ap.posXM * pxPerMeter, ap.posYM * pxPerMeter);
      canvas.drawCircle(pt, 5, apPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _FloorPlanPainter oldDelegate) => true;
}
