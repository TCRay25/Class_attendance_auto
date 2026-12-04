import 'dart:math' as math;

import '../models/domain.dart';

class IndoorEvaluationResult {
  const IndoorEvaluationResult({
    required this.presenceState,
    required this.positioningMethod,
    required this.confidenceScore,
    this.computedXM,
    this.computedYM,
    this.distanceFromRoomM,
    required this.explanation,
    this.signalSummary = const {},
  });

  final DevicePresenceState presenceState;
  final String positioningMethod;
  final double confidenceScore;
  final double? computedXM;
  final double? computedYM;
  final double? distanceFromRoomM;
  final String explanation;
  final Map<String, dynamic> signalSummary;
}

class IndoorLocator {
  /// Validates that [candidate] fits inside [floor] and does not overlap
  /// any other room in [existingRooms]. Returns null if valid, or a descriptive error.
  static String? validateRoomPlacement({
    required Floor floor,
    required Room candidate,
    required List<Room> existingRooms,
  }) {
    if (candidate.widthM <= 0 ||
        candidate.lengthM <= 0 ||
        candidate.heightM <= 0) {
      return 'Room width, length, and height must all be positive.';
    }
    if (candidate.originXM < 0 ||
        candidate.originYM < 0 ||
        candidate.originXM + candidate.widthM > floor.widthM + 0.01 ||
        candidate.originYM + candidate.lengthM > floor.lengthM + 0.01) {
      return 'Room ${candidate.code} exceeds floor dimensions '
          '(${floor.widthM.toStringAsFixed(0)}m × ${floor.lengthM.toStringAsFixed(0)}m).';
    }
    for (final other in existingRooms) {
      if (other.id == candidate.id || other.floorId != candidate.floorId) {
        continue;
      }
      final overlapsX =
          candidate.originXM < (other.originXM + other.widthM - 0.05) &&
          (candidate.originXM + candidate.widthM) > (other.originXM + 0.05);
      final overlapsY =
          candidate.originYM < (other.originYM + other.lengthM - 0.05) &&
          (candidate.originYM + candidate.lengthM) > (other.originYM + 0.05);
      if (overlapsX && overlapsY) {
        return 'Room ${candidate.code} overlaps with ${other.displayLabel}.';
      }
    }
    return null;
  }

  static double haversineMeters(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const earthRadiusM = 6371000.0;
    final dLat = _deg2rad(lat2 - lat1);
    final dLon = _deg2rad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_deg2rad(lat1)) *
            math.cos(_deg2rad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusM * c;
  }

  static double _deg2rad(double deg) => deg * math.pi / 180.0;

  static bool isPointInPolygon(RoomPoint p, List<RoomPoint> polygon) {
    if (polygon.length < 3) return false;
    var inside = false;
    for (var i = 0, j = polygon.length - 1; i < polygon.length; j = i++) {
      final xi = polygon[i].x;
      final yi = polygon[i].y;
      final xj = polygon[j].x;
      final yj = polygon[j].y;

      final intersect = ((yi > p.y) != (yj > p.y)) &&
          (p.x < (xj - xi) * (p.y - yi) / ((yj - yi) == 0 ? 1e-9 : (yj - yi)) + xi);
      if (intersect) inside = !inside;
    }
    return inside;
  }

  static double distanceToPolygonMeters(RoomPoint p, List<RoomPoint> polygon) {
    if (polygon.length < 3) return double.infinity;
    if (isPointInPolygon(p, polygon)) return 0.0;
    var minDist = double.infinity;
    for (var i = 0; i < polygon.length; i++) {
      final a = polygon[i];
      final b = polygon[(i + 1) % polygon.length];
      final d = _pointToSegmentDistance(p, a, b);
      if (d < minDist) minDist = d;
    }
    return minDist;
  }

  static double _pointToSegmentDistance(
    RoomPoint p,
    RoomPoint a,
    RoomPoint b,
  ) {
    final dx = b.x - a.x;
    final dy = b.y - a.y;
    final lenSq = dx * dx + dy * dy;
    if (lenSq < 1e-9) {
      final dx0 = p.x - a.x;
      final dy0 = p.y - a.y;
      return math.sqrt(dx0 * dx0 + dy0 * dy0);
    }
    final t = (((p.x - a.x) * dx + (p.y - a.y) * dy) / lenSq).clamp(0.0, 1.0);
    final projX = a.x + t * dx;
    final projY = a.y + t * dy;
    final dx1 = p.x - projX;
    final dy1 = p.y - projY;
    return math.sqrt(dx1 * dx1 + dy1 * dy1);
  }

  /// Linearized 2D least-squares multilateration from >= 3 RTT APs with distances in meters.
  static RoomPoint? solveRttPosition2D(
    List<({double x, double y, double rangeM})> anchors,
  ) {
    if (anchors.length < 3) return null;
    final ref = anchors.first;
    final rows = <List<double>>[];
    final rhs = <double>[];
    for (var i = 1; i < anchors.length; i++) {
      final a = anchors[i];
      rows.add([2 * (a.x - ref.x), 2 * (a.y - ref.y)]);
      rhs.add(
        (ref.rangeM * ref.rangeM - a.rangeM * a.rangeM) -
            (ref.x * ref.x - a.x * a.x) -
            (ref.y * ref.y - a.y * a.y),
      );
    }

    // Normal equations: (A^T A) [x, y]^T = A^T b
    var ata00 = 0.0;
    var ata01 = 0.0;
    var ata11 = 0.0;
    var atb0 = 0.0;
    var atb1 = 0.0;
    for (var i = 0; i < rows.length; i++) {
      final r0 = rows[i][0];
      final r1 = rows[i][1];
      ata00 += r0 * r0;
      ata01 += r0 * r1;
      ata11 += r1 * r1;
      atb0 += r0 * rhs[i];
      atb1 += r1 * rhs[i];
    }
    final det = ata00 * ata11 - ata01 * ata01;
    if (det.abs() < 1e-6) return null;
    final x = (ata11 * atb0 - ata01 * atb1) / det;
    final y = (-ata01 * atb0 + ata00 * atb1) / det;
    if (!x.isFinite || !y.isFinite) return null;
    return RoomPoint(x: x, y: y);
  }

  /// Evaluates a student device probe against a target classroom using verified
  /// indoor positioning signals only (never treats dimensions or coarse GPS alone as room proof).
  static IndoorEvaluationResult evaluate({
    required Room targetRoom,
    Building? building,
    List<Room> siblingRoomsOnFloor = const [],
    List<RoomAccessPoint> floorAccessPoints = const [],
    Map<String, List<RoomWifiFingerprint>> floorFingerprintsByRoom = const {},
    required IndoorProbePayload probe,
    required IndoorLocationConfig config,
  }) {
    final summary = <String, dynamic>{
      'wifi_sample_count': probe.wifiSamples.length,
      'connected_bssid': probe.connectedBssid,
      if (probe.latitude != null) 'latitude': probe.latitude,
      if (probe.longitude != null) 'longitude': probe.longitude,
      if (probe.gpsAccuracyM != null) 'gps_accuracy_m': probe.gpsAccuracyM,
      if (probe.pressureHpa != null) 'pressure_hpa': probe.pressureHpa,
      if (probe.limitationNote.isNotEmpty)
        'limitation_note': probe.limitationNote,
    };

    // 1. Coarse building perimeter filter (excludes clearly off-campus/other-building devices)
    if (config.requireBuildingGeofence &&
        building != null &&
        building.latitude != 0 &&
        building.longitude != 0 &&
        probe.latitude != null &&
        probe.longitude != null) {
      final distToBuilding = haversineMeters(
        probe.latitude!,
        probe.longitude!,
        building.latitude,
        building.longitude,
      );
      final accuracy = probe.gpsAccuracyM ?? 25.0;
      summary['building_distance_m'] = distToBuilding;
      if (accuracy <= 35.0 &&
          distToBuilding > building.geofenceRadiusM + accuracy) {
        return IndoorEvaluationResult(
          presenceState: DevicePresenceState.undetected,
          positioningMethod: 'building_geofence',
          confidenceScore: 0.90,
          distanceFromRoomM: distToBuilding,
          explanation:
              'Device GPS is ${distToBuilding.toStringAsFixed(0)}m away from ${building.code} (radius ${building.geofenceRadiusM.toStringAsFixed(0)}m).',
          signalSummary: summary,
        );
      }
    }

    final effectiveMode = targetRoom.positioningMode == 'auto'
        ? config.preferredMode
        : targetRoom.positioningMode;

    // 2. Tier 1: Wi-Fi RTT (IEEE 802.11mc) multilateration
    if (effectiveMode == 'auto' || effectiveMode == 'wifi_rtt') {
      final rttResult = _evaluateWifiRtt(
        targetRoom: targetRoom,
        siblingRoomsOnFloor: siblingRoomsOnFloor,
        floorAccessPoints: floorAccessPoints,
        probe: probe,
        summary: summary,
      );
      if (rttResult != null) return rttResult;
    }

    // 3. Tier 2: Calibrated Wi-Fi RSSI fingerprinting
    if (effectiveMode == 'auto' ||
        effectiveMode == 'wifi_fingerprint' ||
        effectiveMode == 'wifi_rtt') {
      final fpResult = _evaluateWifiFingerprint(
        targetRoom: targetRoom,
        siblingRoomsOnFloor: siblingRoomsOnFloor,
        floorFingerprintsByRoom: floorFingerprintsByRoom,
        probe: probe,
        config: config,
        summary: summary,
      );
      if (fpResult != null) return fpResult;
    }

    // 4. Honest fallback: hardware/calibration cannot verify room-level location
    final reason = probe.limitationNote.isNotEmpty
        ? probe.limitationNote
        : (floorAccessPoints.where((ap) => ap.supportsRtt).length < 3 &&
              (floorFingerprintsByRoom[targetRoom.id]?.isEmpty ?? true))
        ? 'Room ${targetRoom.code} has neither >=3 RTT APs nor calibrated Wi-Fi fingerprints; GPS/dimensions alone cannot separate classrooms.'
        : 'Insufficient indoor Wi-Fi measurements captured to verify room ${targetRoom.code}.';

    return IndoorEvaluationResult(
      presenceState: DevicePresenceState.uncertain,
      positioningMethod: 'uncalibrated',
      confidenceScore: 0.25,
      explanation: reason,
      signalSummary: summary,
    );
  }

  static IndoorEvaluationResult? _evaluateWifiRtt({
    required Room targetRoom,
    required List<Room> siblingRoomsOnFloor,
    required List<RoomAccessPoint> floorAccessPoints,
    required IndoorProbePayload probe,
    required Map<String, dynamic> summary,
  }) {
    final apMap = {
      for (final ap in floorAccessPoints)
        if (ap.supportsRtt) ap.bssid.toLowerCase(): ap,
    };
    if (apMap.length < 3) return null;

    final anchors = <({double x, double y, double rangeM})>[];
    var avgStdDevM = 0.0;
    for (final sample in probe.wifiSamples) {
      if (sample.rttDistanceMm == null || sample.rttDistanceMm! < 0) continue;
      final ap = apMap[sample.bssid.toLowerCase()];
      if (ap == null) continue;
      anchors.add((
        x: ap.posXM,
        y: ap.posYM,
        rangeM: sample.rttDistanceMm! / 1000.0,
      ));
      avgStdDevM += (sample.rttStdDevMm ?? 1200) / 1000.0;
    }
    if (anchors.length < 3) return null;
    avgStdDevM /= anchors.length;

    final pos = solveRttPosition2D(anchors);
    if (pos == null) return null;

    final polygon = targetRoom.effectivePolygon();
    final inside = isPointInPolygon(pos, polygon);
    final dist = distanceToPolygonMeters(pos, polygon);
    summary['rtt_anchor_count'] = anchors.length;
    summary['rtt_std_dev_m'] = avgStdDevM;

    if (inside) {
      return IndoorEvaluationResult(
        presenceState: DevicePresenceState.detected,
        positioningMethod: 'wifi_rtt',
        confidenceScore: (0.95 - (avgStdDevM * 0.05)).clamp(0.75, 0.98),
        computedXM: pos.x,
        computedYM: pos.y,
        distanceFromRoomM: 0,
        explanation:
            'Wi-Fi RTT (${anchors.length} APs) placed device at (${pos.x.toStringAsFixed(1)}m, ${pos.y.toStringAsFixed(1)}m) inside ${targetRoom.code}.',
        signalSummary: summary,
      );
    }

    // Check if clearly inside a sibling room on the floor
    for (final other in siblingRoomsOnFloor) {
      if (other.id == targetRoom.id) continue;
      if (isPointInPolygon(pos, other.effectivePolygon())) {
        return IndoorEvaluationResult(
          presenceState: DevicePresenceState.undetected,
          positioningMethod: 'wifi_rtt',
          confidenceScore: 0.90,
          computedXM: pos.x,
          computedYM: pos.y,
          distanceFromRoomM: dist,
          explanation:
              'Wi-Fi RTT placed device inside adjacent room ${other.code} (${dist.toStringAsFixed(1)}m outside ${targetRoom.code}).',
          signalSummary: summary,
        );
      }
    }

    if (dist <= math.max(1.5, avgStdDevM)) {
      return IndoorEvaluationResult(
        presenceState: DevicePresenceState.uncertain,
        positioningMethod: 'wifi_rtt',
        confidenceScore: 0.55,
        computedXM: pos.x,
        computedYM: pos.y,
        distanceFromRoomM: dist,
        explanation:
            'Wi-Fi RTT placed device near ${targetRoom.code} boundary (${dist.toStringAsFixed(1)}m away; within RTT error).',
        signalSummary: summary,
      );
    }

    return IndoorEvaluationResult(
      presenceState: DevicePresenceState.undetected,
      positioningMethod: 'wifi_rtt',
      confidenceScore: 0.88,
      computedXM: pos.x,
      computedYM: pos.y,
      distanceFromRoomM: dist,
      explanation:
          'Wi-Fi RTT placed device ${dist.toStringAsFixed(1)}m outside ${targetRoom.code}.',
      signalSummary: summary,
    );
  }

  static IndoorEvaluationResult? _evaluateWifiFingerprint({
    required Room targetRoom,
    required List<Room> siblingRoomsOnFloor,
    required Map<String, List<RoomWifiFingerprint>> floorFingerprintsByRoom,
    required IndoorProbePayload probe,
    required IndoorLocationConfig config,
    required Map<String, dynamic> summary,
  }) {
    final targetFps = floorFingerprintsByRoom[targetRoom.id];
    if (targetFps == null || targetFps.isEmpty) return null;

    final liveMap = <String, int>{};
    for (final s in probe.wifiSamples) {
      liveMap[s.bssid.toLowerCase()] = s.rssi;
    }
    if (probe.connectedBssid.isNotEmpty && probe.connectedRssi != null) {
      liveMap.putIfAbsent(
        probe.connectedBssid.toLowerCase(),
        () => probe.connectedRssi!,
      );
    }
    if (liveMap.isEmpty) return null;

    double bestTargetDist = double.infinity;
    var bestOverlap = 0;
    for (final fp in targetFps) {
      final score = _fingerprintDistance(liveMap, fp.samples);
      if (score.overlap > 0 && score.meanAbsDiff < bestTargetDist) {
        bestTargetDist = score.meanAbsDiff;
        bestOverlap = score.overlap;
      }
    }
    if (!bestTargetDist.isFinite || bestOverlap == 0) {
      return IndoorEvaluationResult(
        presenceState: DevicePresenceState.undetected,
        positioningMethod: 'wifi_fingerprint',
        confidenceScore: 0.72,
        explanation:
            'Scanned Wi-Fi APs did not match calibrated access points for ${targetRoom.code}.',
        signalSummary: summary,
      );
    }

    // Compare against any sibling room fingerprints on the same floor
    var bestOtherDist = double.infinity;
    String? bestOtherCode;
    for (final other in siblingRoomsOnFloor) {
      if (other.id == targetRoom.id) continue;
      final fps = floorFingerprintsByRoom[other.id];
      if (fps == null) continue;
      for (final fp in fps) {
        final score = _fingerprintDistance(liveMap, fp.samples);
        if (score.overlap > 0 && score.meanAbsDiff < bestOtherDist) {
          bestOtherDist = score.meanAbsDiff;
          bestOtherCode = other.code;
        }
      }
    }

    final tolerance = config.rssiMatchToleranceDb.toDouble();
    final margin = bestOtherDist.isFinite ? (bestOtherDist - bestTargetDist) : 8.0;
    summary['fp_mean_diff_db'] = bestTargetDist;
    summary['fp_bssid_overlap'] = bestOverlap;
    if (bestOtherCode != null) {
      summary['fp_closest_other_room'] = bestOtherCode;
      summary['fp_margin_db'] = margin;
    }

    // Clearly closer to another room
    if (bestOtherCode != null && margin < -3.0) {
      return IndoorEvaluationResult(
        presenceState: DevicePresenceState.undetected,
        positioningMethod: 'wifi_fingerprint',
        confidenceScore: 0.80,
        explanation:
            'Wi-Fi signature matches $bestOtherCode better than ${targetRoom.code} (margin ${margin.toStringAsFixed(1)} dB).',
        signalSummary: summary,
      );
    }

    final normalizedFit = (1.0 - (bestTargetDist / (tolerance * 2.0))).clamp(
      0.0,
      1.0,
    );
    final overlapBonus = (bestOverlap >= 3 ? 0.15 : bestOverlap == 2 ? 0.08 : 0.0);
    final marginPenalty = (bestOtherCode != null && margin < 2.5) ? 0.25 : 0.0;
    final confidence = (normalizedFit + overlapBonus - marginPenalty).clamp(
      0.0,
      0.95,
    );

    if (bestTargetDist <= tolerance &&
        bestOverlap >= 2 &&
        confidence >= targetRoom.minConfidenceScore &&
        marginPenalty == 0) {
      return IndoorEvaluationResult(
        presenceState: DevicePresenceState.detected,
        positioningMethod: 'wifi_fingerprint',
        confidenceScore: confidence,
        explanation:
            'Matched ${targetRoom.code} Wi-Fi fingerprint ($bestOverlap APs, avg diff ${bestTargetDist.toStringAsFixed(1)} dB).',
        signalSummary: summary,
      );
    }

    return IndoorEvaluationResult(
      presenceState: DevicePresenceState.uncertain,
      positioningMethod: 'wifi_fingerprint',
      confidenceScore: confidence,
      explanation: bestOverlap < 2
          ? 'Only $bestOverlap calibrated AP matched ${targetRoom.code}; insufficient to isolate adjacent rooms.'
          : 'Ambiguous Wi-Fi RSSI match between ${targetRoom.code} and ${bestOtherCode ?? 'corridor'} (margin ${margin.toStringAsFixed(1)} dB).',
      signalSummary: summary,
    );
  }

  static ({double meanAbsDiff, int overlap}) _fingerprintDistance(
    Map<String, int> liveMap,
    List<WifiSignalSample> refSamples,
  ) {
    var sum = 0.0;
    var overlap = 0;
    for (final ref in refSamples) {
      final live = liveMap[ref.bssid.toLowerCase()];
      if (live != null) {
        sum += (live - ref.rssi).abs();
        overlap++;
      }
    }
    if (overlap == 0) {
      return (meanAbsDiff: double.infinity, overlap: 0);
    }
    return (meanAbsDiff: sum / overlap, overlap: overlap);
  }
}
