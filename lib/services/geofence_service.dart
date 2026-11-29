import 'dart:math' as math;

class GeofenceService {
  // GSTU Academic Building 1 default center
  static const double defaultLat = 23.0183;
  static const double defaultLon = 89.8324;
  static const double defaultRadiusMeters = 120.0;

  /// Haversine great-circle distance calculation in meters
  static double calculateDistance(double lat1, double lon1, double lat2, double lon2) {
    const double earthRadius = 6371000; // in meters
    final dLat = _toRadians(lat2 - lat1);
    final dLon = _toRadians(lon2 - lon1);

    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadius * c;
  }

  static double _toRadians(double degree) {
    return degree * math.pi / 180.0;
  }

  /// Check whether coordinates are inside the allowed radius
  static bool isInsideGeofence({
    required double userLat,
    required double userLon,
    required double targetLat,
    required double targetLon,
    double radiusMeters = defaultRadiusMeters,
  }) {
    final dist = calculateDistance(userLat, userLon, targetLat, targetLon);
    return dist <= radiusMeters;
  }
}
