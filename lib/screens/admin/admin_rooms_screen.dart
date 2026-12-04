import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/localization.dart';
import '../../core/theme.dart';
import '../../models/domain.dart';
import '../../services/app_state.dart';
import '../common/widgets.dart';
import 'admin_floor_plan_screen.dart';

class AdminRoomsScreen extends StatefulWidget {
  const AdminRoomsScreen({super.key});

  @override
  State<AdminRoomsScreen> createState() => _AdminRoomsScreenState();
}

class _AdminRoomsScreenState extends State<AdminRoomsScreen> {
  List<Building> _buildings = [];
  List<Floor> _floors = [];
  List<Room> _rooms = [];
  Building? _selectedBuilding;
  Floor? _selectedFloor;
  bool _loading = true;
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
      final buildings = await repo.buildings();
      Building? building = _selectedBuilding;
      if (building != null) {
        building = buildings.cast<Building?>().firstWhere(
          (b) => b?.id == building!.id,
          orElse: () => buildings.isNotEmpty ? buildings.first : null,
        );
      } else if (buildings.isNotEmpty) {
        building = buildings.first;
      }

      final floors = building == null
          ? <Floor>[]
          : await repo.floors(building.id);
      Floor? floor = _selectedFloor;
      if (floor != null) {
        floor = floors.cast<Floor?>().firstWhere(
          (f) => f?.id == floor!.id,
          orElse: () => floors.isNotEmpty ? floors.first : null,
        );
      } else if (floors.isNotEmpty) {
        floor = floors.first;
      }

      final rooms = floor == null
          ? <Room>[]
          : await repo.rooms(buildingId: building!.id, floorId: floor.id);

      if (!mounted) return;
      setState(() {
        _buildings = buildings;
        _selectedBuilding = building;
        _floors = floors;
        _selectedFloor = floor;
        _rooms = rooms;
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

  Future<void> _selectBuilding(Building building) async {
    setState(() {
      _selectedBuilding = building;
      _selectedFloor = null;
    });
    await _load();
  }

  Future<void> _selectFloor(Floor floor) async {
    setState(() => _selectedFloor = floor);
    await _load();
  }

  Future<void> _editBuilding([Building? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final latCtrl = TextEditingController(
      text: (existing?.latitude ?? 23.0183).toString(),
    );
    final lonCtrl = TextEditingController(
      text: (existing?.longitude ?? 89.8324).toString(),
    );
    final radCtrl = TextEditingController(
      text: (existing?.geofenceRadiusM ?? 120).toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'New Building' : 'Edit Building'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: codeCtrl,
                decoration: const InputDecoration(labelText: 'Building Code'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Building Name'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: latCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Latitude'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: lonCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Longitude'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: radCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Geofence Radius (m)',
                ),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: () async {
                  final pos = context.read<AppState>().indoorPositioning;
                  await pos.requestPermissions();
                  final probe = await pos.captureProbe();
                  if (probe.latitude != null && probe.longitude != null) {
                    latCtrl.text = probe.latitude!.toStringAsFixed(6);
                    lonCtrl.text = probe.longitude!.toStringAsFixed(6);
                  }
                },
                icon: const Icon(Icons.my_location_rounded, size: 16),
                label: const Text('Use Device Location'),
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final saved = await context.read<AppState>().repository.saveBuilding(
        id: existing?.id,
        name: nameCtrl.text,
        code: codeCtrl.text,
        latitude: double.tryParse(latCtrl.text) ?? 23.0183,
        longitude: double.tryParse(lonCtrl.text) ?? 89.8324,
        geofenceRadiusM: double.tryParse(radCtrl.text) ?? 120,
      );
      _selectedBuilding = saved;
      await _load();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  Future<void> _editFloor([Floor? existing]) async {
    final building = _selectedBuilding;
    if (building == null) return;
    final numCtrl = TextEditingController(
      text: (existing?.floorNumber ?? (_floors.length + 1)).toString(),
    );
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final widthCtrl = TextEditingController(
      text: (existing?.widthM ?? 40).toString(),
    );
    final lengthCtrl = TextEditingController(
      text: (existing?.lengthM ?? 30).toString(),
    );
    final elevCtrl = TextEditingController(
      text: (existing?.elevationM ?? 0).toString(),
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(existing == null ? 'New Floor' : 'Edit Floor'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: numCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Floor Number'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Floor Name'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: widthCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Width (m)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: lengthCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Length (m)',
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: elevCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Elevation (m)'),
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
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      final fNum = int.tryParse(numCtrl.text) ?? 1;
      final saved = await context.read<AppState>().repository.saveFloor(
        id: existing?.id,
        buildingId: building.id,
        floorNumber: fNum,
        name: nameCtrl.text.trim().isEmpty ? 'Floor $fNum' : nameCtrl.text,
        widthM: double.tryParse(widthCtrl.text) ?? 40,
        lengthM: double.tryParse(lengthCtrl.text) ?? 30,
        elevationM: double.tryParse(elevCtrl.text) ?? 0,
      );
      _selectedFloor = saved;
      await _load();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  Future<void> _editRoom([Room? existing]) async {
    final building = _selectedBuilding;
    final floor = _selectedFloor;
    if (building == null || floor == null) return;

    final codeCtrl = TextEditingController(text: existing?.code ?? '');
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final latCtrl = TextEditingController(
      text: (existing?.centerLat ?? building.latitude).toString(),
    );
    final lonCtrl = TextEditingController(
      text: (existing?.centerLon ?? building.longitude).toString(),
    );
    final widthCtrl = TextEditingController(
      text: (existing?.widthM ?? 8).toString(),
    );
    final lengthCtrl = TextEditingController(
      text: (existing?.lengthM ?? 10).toString(),
    );
    final heightCtrl = TextEditingController(
      text: (existing?.heightM ?? 3.2).toString(),
    );
    final lateCtrl = TextEditingController(
      text: (existing?.lateAfterMinutes ?? 10).toString(),
    );
    final thresholdCtrl = TextEditingController(
      text: (existing?.attendanceThreshold ?? 75).toString(),
    );
    var mode = existing?.positioningMode ?? 'auto';

    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setInner) => AlertDialog(
          title: Text(existing == null ? 'New Room' : 'Edit Room ${existing.code}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(labelText: 'Room Code (e.g. 301)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Room Name'),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: latCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Center Lat',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: lonCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Center Lon',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: widthCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Width (m)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: lengthCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Length (m)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: heightCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Height (m)',
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  decoration: const InputDecoration(
                    labelText: 'Indoor Positioning Mode',
                  ),
                  items: const [
                    DropdownMenuItem(value: 'auto', child: Text('Auto')),
                    DropdownMenuItem(value: 'wifi_rtt', child: Text('Wi-Fi RTT')),
                    DropdownMenuItem(
                      value: 'wifi_fingerprint',
                      child: Text('Wi-Fi Fingerprint'),
                    ),
                    DropdownMenuItem(
                      value: 'assisted_manual',
                      child: Text('Assisted Review'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setInner(() => mode = v);
                  },
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: lateCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Late (min)',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: thresholdCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Threshold %',
                        ),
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
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await context.read<AppState>().repository.saveRoom(
        id: existing?.id,
        buildingId: building.id,
        floorId: floor.id,
        code: codeCtrl.text,
        name: nameCtrl.text,
        centerLat: double.tryParse(latCtrl.text) ?? building.latitude,
        centerLon: double.tryParse(lonCtrl.text) ?? building.longitude,
        widthM: double.tryParse(widthCtrl.text) ?? 8,
        lengthM: double.tryParse(lengthCtrl.text) ?? 10,
        heightM: double.tryParse(heightCtrl.text) ?? 3.2,
        originXM: existing?.originXM ?? 2,
        originYM: existing?.originYM ?? 2,
        rotationDeg: existing?.rotationDeg ?? 0,
        boundaryType: existing?.boundaryType ?? RoomBoundaryType.rectangle,
        boundaryPoints: existing?.boundaryPoints ?? const [],
        positioningMode: mode,
        minConfidenceScore: existing?.minConfidenceScore ?? 0.65,
        lateAfterMinutes: int.tryParse(lateCtrl.text) ?? 10,
        attendanceThreshold: int.tryParse(thresholdCtrl.text) ?? 75,
      );
      await _load();
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  Future<void> _assignUsers(Room room) async {
    try {
      final repo = context.read<AppState>().repository;
      final users = await repo.allUsers();
      final existing = await repo.roomAssignments(room.id);
      if (!mounted) return;

      final selectedTeachers = existing
          .where((a) => a.role == UserRole.teacher)
          .map((a) => a.userId)
          .toSet();
      final selectedStudents = existing
          .where((a) => a.role == UserRole.student)
          .map((a) => a.userId)
          .toSet();

      final teachers = users
          .where((u) => u.isTeacher && u.isActive)
          .toList();
      final students = users
          .where((u) => u.isStudent && u.isActive)
          .toList();

      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setInner) => AlertDialog(
            title: Text('Assign Users · Room ${room.code}'),
            content: SizedBox(
              width: 340,
              height: 360,
              child: ListView(
                children: [
                  const Text(
                    'Teachers',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  for (final t in teachers)
                    CheckboxListTile(
                      dense: true,
                      value: selectedTeachers.contains(t.id),
                      title: Text(t.fullName),
                      subtitle: Text(t.teacherId),
                      onChanged: (checked) => setInner(() {
                        if (checked == true) {
                          selectedTeachers.add(t.id);
                        } else {
                          selectedTeachers.remove(t.id);
                        }
                      }),
                    ),
                  const Divider(),
                  const Text(
                    'Students',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  for (final s in students)
                    CheckboxListTile(
                      dense: true,
                      value: selectedStudents.contains(s.id),
                      title: Text(s.fullName),
                      subtitle: Text('${s.studentId} · ${s.semesterName}'),
                      onChanged: (checked) => setInner(() {
                        if (checked == true) {
                          selectedStudents.add(s.id);
                        } else {
                          selectedStudents.remove(s.id);
                        }
                      }),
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
                child: const Text('Save'),
              ),
            ],
          ),
        ),
      );

      if (ok != true || !mounted) return;
      await repo.assignRoomUsers(
        roomId: room.id,
        teacherIds: selectedTeachers.toList(),
        studentIds: selectedStudents.toList(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Updated assignments for Room ${room.code}.')),
      );
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  Future<void> _calibrateRoom(Room room) async {
    try {
      final app = context.read<AppState>();
      final caps = await app.indoorPositioning.requestPermissions();
      if (!caps.wifiSupported || !caps.wifiEnabled) {
        if (!mounted) return;
        await showError(
          context,
          'Real Wi-Fi scan hardware must be enabled to capture room calibration (${caps.limitationReason}).',
        );
        return;
      }
      final probe = await app.indoorPositioning.captureProbe();
      if (probe.wifiSamples.isEmpty) {
        if (!mounted) return;
        await showError(
          context,
          'No Wi-Fi AP scan samples captured (${probe.limitationNote}).',
        );
        return;
      }
      final profile = await app.identity.profile();
      await app.repository.recordRoomFingerprint(
        roomId: room.id,
        samples: probe.wifiSamples,
        deviceModel: profile.model,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Captured ${probe.wifiSamples.length} Wi-Fi AP signals for Room ${room.code}.',
          ),
        ),
      );
    } catch (error) {
      if (mounted) await showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final language = context.watch<AppState>().language;
    return Scaffold(
      appBar: AppBar(title: Text(L10n.t('room_management', language))),
      floatingActionButton: _selectedFloor != null
          ? FloatingActionButton.extended(
              onPressed: () => _editRoom(),
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add Room'),
            )
          : null,
      body: _loading
          ? const LoadingView()
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 90),
                children: [
                  if (_error != null) ...[
                    InfoBanner(
                      message: _error!,
                      icon: Icons.error_outline_rounded,
                      color: Colors.red,
                    ),
                    const SizedBox(height: 12),
                  ],
                  SectionCard(
                    title: 'Buildings',
                    trailing: TextButton.icon(
                      onPressed: () => _editBuilding(),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('New'),
                    ),
                    child: _buildings.isEmpty
                        ? const EmptyState(
                            icon: Icons.apartment_rounded,
                            message: 'No buildings configured yet.',
                          )
                        : Column(
                            children: _buildings.map((b) {
                              final selected = _selectedBuilding?.id == b.id;
                              return ListTile(
                                dense: true,
                                selected: selected,
                                selectedTileColor:
                                    AppColors.primarySoft.withValues(alpha: 0.6),
                                leading: const Icon(Icons.apartment_rounded),
                                title: Text(
                                  '${b.code} · ${b.name}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${b.latitude.toStringAsFixed(4)}, ${b.longitude.toStringAsFixed(4)} · ${b.geofenceRadiusM.toStringAsFixed(0)}m radius',
                                  style: const TextStyle(fontSize: 11),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.edit_outlined, size: 18),
                                  onPressed: () => _editBuilding(b),
                                ),
                                onTap: () => _selectBuilding(b),
                              );
                            }).toList(),
                          ),
                  ),
                  if (_selectedBuilding != null) ...[
                    const SizedBox(height: 14),
                    SectionCard(
                      title: 'Floors · ${_selectedBuilding!.code}',
                      trailing: TextButton.icon(
                        onPressed: () => _editFloor(),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('New'),
                      ),
                      child: _floors.isEmpty
                          ? const EmptyState(
                              icon: Icons.layers_outlined,
                              message: 'Add a floor to manage rooms.',
                            )
                          : Column(
                              children: [
                                SingleChildScrollView(
                                  scrollDirection: Axis.horizontal,
                                  child: Row(
                                    children: _floors.map((f) {
                                      final sel = _selectedFloor?.id == f.id;
                                      return Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                          label: Text(
                                            '${f.name} (${f.widthM.toStringAsFixed(0)}×${f.lengthM.toStringAsFixed(0)}m)',
                                          ),
                                          selected: sel,
                                          onSelected: (_) => _selectFloor(f),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                                if (_selectedFloor != null) ...[
                                  const SizedBox(height: 12),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: FilledButton.tonalIcon(
                                          onPressed: () async {
                                            await Navigator.of(context).push(
                                              MaterialPageRoute(
                                                builder: (_) =>
                                                    AdminFloorPlanScreen(
                                                      building:
                                                          _selectedBuilding!,
                                                      floor: _selectedFloor!,
                                                    ),
                                              ),
                                            );
                                            await _load();
                                          },
                                          icon: const Icon(
                                            Icons.map_outlined,
                                            size: 18,
                                          ),
                                          label: Text(
                                            L10n.t(
                                              'floor_plan_editor',
                                              language,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      IconButton(
                                        tooltip: 'Edit Floor',
                                        onPressed: () =>
                                            _editFloor(_selectedFloor),
                                        icon: const Icon(Icons.edit_outlined),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                  if (_selectedFloor != null) ...[
                    const SizedBox(height: 14),
                    Text(
                      'Rooms (${_rooms.length})',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (_rooms.isEmpty)
                      const EmptyState(
                        icon: Icons.meeting_room_outlined,
                        message: 'No rooms on this floor yet.',
                      )
                    else
                      ..._rooms.map(
                        (room) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: SectionCard(
                            title: 'Room ${room.code} · ${room.name}',
                            subtitle:
                                '${room.widthM}m × ${room.lengthM}m × ${room.heightM}m · Mode: ${room.positioningMode}',
                            trailing: IconButton(
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => _editRoom(room),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Center: ${room.centerLat.toStringAsFixed(5)}, ${room.centerLon.toStringAsFixed(5)} · Boundary: ${room.boundaryType.value}',
                                  style: const TextStyle(
                                    color: AppColors.muted,
                                    fontSize: 12,
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () => _assignUsers(room),
                                      icon: const Icon(
                                        Icons.group_add_outlined,
                                        size: 16,
                                      ),
                                      label: const Text('Assign Users'),
                                    ),
                                    OutlinedButton.icon(
                                      onPressed: () => _calibrateRoom(room),
                                      icon: const Icon(
                                        Icons.wifi_find_rounded,
                                        size: 16,
                                      ),
                                      label: const Text('Calibrate Wi-Fi'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}
