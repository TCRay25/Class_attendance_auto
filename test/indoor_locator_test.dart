import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/indoor_locator.dart';
import 'package:gstu_attendence/models/domain.dart';

void main() {
  const building = Building(
    id: 'b1',
    name: 'Academic Building 1',
    code: 'AB1',
    latitude: 23.0183,
    longitude: 89.8324,
    geofenceRadiusM: 100,
  );

  const room301 = Room(
    id: 'r301',
    buildingId: 'b1',
    floorId: 'f3',
    code: '301',
    name: 'Room 301',
    centerLat: 23.0183,
    centerLon: 89.8324,
    widthM: 8,
    lengthM: 10,
    originXM: 2,
    originYM: 2,
  );

  const room302 = Room(
    id: 'r302',
    buildingId: 'b1',
    floorId: 'f3',
    code: '302',
    name: 'Room 302',
    centerLat: 23.0184,
    centerLon: 89.8325,
    widthM: 8,
    lengthM: 10,
    originXM: 12,
    originYM: 2,
  );

  const config = IndoorLocationConfig();

  test('polygon point-in-room and distance checks work for rectangle and polygon', () {
    final rectPoly = room301.effectivePolygon();
    expect(IndoorLocator.isPointInPolygon(const RoomPoint(x: 6, y: 7), rectPoly), isTrue);
    expect(IndoorLocator.isPointInPolygon(const RoomPoint(x: 15, y: 7), rectPoly), isFalse);
    expect(
      IndoorLocator.distanceToPolygonMeters(const RoomPoint(x: 13, y: 7), rectPoly),
      closeTo(3.0, 0.01),
    );
  });

  test('building geofence excludes phones far from building', () {
    final result = IndoorLocator.evaluate(
      targetRoom: room301,
      building: building,
      probe: IndoorProbePayload(
        capturedAt: DateTime.now(),
        latitude: 23.0250, // ~740m away
        longitude: 89.8324,
        gpsAccuracyM: 12,
      ),
      config: config,
    );
    expect(result.presenceState, DevicePresenceState.undetected);
    expect(result.positioningMethod, 'building_geofence');
  });

  test('Wi-Fi RTT multilateration detects inside room vs adjacent room', () {
    const aps = [
      RoomAccessPoint(
        id: 'ap1',
        buildingId: 'b1',
        floorId: 'f3',
        bssid: 'aa:bb:cc:00:00:01',
        posXM: 0,
        posYM: 0,
        supportsRtt: true,
      ),
      RoomAccessPoint(
        id: 'ap2',
        buildingId: 'b1',
        floorId: 'f3',
        bssid: 'aa:bb:cc:00:00:02',
        posXM: 20,
        posYM: 0,
        supportsRtt: true,
      ),
      RoomAccessPoint(
        id: 'ap3',
        buildingId: 'b1',
        floorId: 'f3',
        bssid: 'aa:bb:cc:00:00:03',
        posXM: 10,
        posYM: 16,
        supportsRtt: true,
      ),
    ];

    // True point (6, 7) inside room301 (x in [2,10], y in [2,12])
    final insideProbe = IndoorProbePayload(
      capturedAt: DateTime.now(),
      wifiSamples: const [
        WifiSignalSample(
          bssid: 'aa:bb:cc:00:00:01',
          rssi: -50,
          is80211mcResponder: true,
          rttDistanceMm: 9220, // hypot(6,7) = 9.2195m
          rttStdDevMm: 600,
        ),
        WifiSignalSample(
          bssid: 'aa:bb:cc:00:00:02',
          rssi: -62,
          is80211mcResponder: true,
          rttDistanceMm: 15652, // hypot(14,7) = 15.652m
          rttStdDevMm: 600,
        ),
        WifiSignalSample(
          bssid: 'aa:bb:cc:00:00:03',
          rssi: -55,
          is80211mcResponder: true,
          rttDistanceMm: 9849, // hypot(-4,-9) = 9.849m
          rttStdDevMm: 600,
        ),
      ],
    );

    final inside = IndoorLocator.evaluate(
      targetRoom: room301,
      building: building,
      siblingRoomsOnFloor: const [room301, room302],
      floorAccessPoints: aps,
      probe: insideProbe,
      config: config,
    );
    expect(inside.presenceState, DevicePresenceState.detected);
    expect(inside.positioningMethod, 'wifi_rtt');
    expect(inside.computedXM!, closeTo(6.0, 0.2));
    expect(inside.computedYM!, closeTo(7.0, 0.2));

    // True point (15, 7) inside room302 -> undetected for room301
    final adjacentProbe = IndoorProbePayload(
      capturedAt: DateTime.now(),
      wifiSamples: const [
        WifiSignalSample(
          bssid: 'aa:bb:cc:00:00:01',
          rssi: -66,
          is80211mcResponder: true,
          rttDistanceMm: 16553, // hypot(15,7)
        ),
        WifiSignalSample(
          bssid: 'aa:bb:cc:00:00:02',
          rssi: -52,
          is80211mcResponder: true,
          rttDistanceMm: 8602, // hypot(5,7)
        ),
        WifiSignalSample(
          bssid: 'aa:bb:cc:00:00:03',
          rssi: -56,
          is80211mcResponder: true,
          rttDistanceMm: 10296, // hypot(5,-9)
        ),
      ],
    );

    final outside = IndoorLocator.evaluate(
      targetRoom: room301,
      building: building,
      siblingRoomsOnFloor: const [room301, room302],
      floorAccessPoints: aps,
      probe: adjacentProbe,
      config: config,
    );
    expect(outside.presenceState, DevicePresenceState.undetected);
    expect(outside.positioningMethod, 'wifi_rtt');
  });

  test('calibrated Wi-Fi fingerprinting classifies matching room vs adjacent room', () {
    final fps = {
      'r301': [
        RoomWifiFingerprint(
          id: 'fp1',
          roomId: 'r301',
          createdAt: DateTime.now(),
          samples: const [
            WifiSignalSample(bssid: 'aa:01', rssi: -48),
            WifiSignalSample(bssid: 'aa:02', rssi: -68),
            WifiSignalSample(bssid: 'aa:03', rssi: -75),
          ],
        ),
      ],
      'r302': [
        RoomWifiFingerprint(
          id: 'fp2',
          roomId: 'r302',
          createdAt: DateTime.now(),
          samples: const [
            WifiSignalSample(bssid: 'aa:01', rssi: -72),
            WifiSignalSample(bssid: 'aa:02', rssi: -46),
            WifiSignalSample(bssid: 'aa:03', rssi: -64),
          ],
        ),
      ],
    };

    final res = IndoorLocator.evaluate(
      targetRoom: room301,
      building: building,
      siblingRoomsOnFloor: const [room301, room302],
      floorFingerprintsByRoom: fps,
      probe: IndoorProbePayload(
        capturedAt: DateTime.now(),
        wifiSamples: const [
          WifiSignalSample(bssid: 'aa:01', rssi: -50),
          WifiSignalSample(bssid: 'aa:02', rssi: -66),
          WifiSignalSample(bssid: 'aa:03', rssi: -74),
        ],
      ),
      config: config,
    );
    expect(res.presenceState, DevicePresenceState.detected);
    expect(res.positioningMethod, 'wifi_fingerprint');
  });

  test('uncalibrated room with no RTT APs returns honest uncertain fallback', () {
    final res = IndoorLocator.evaluate(
      targetRoom: room301,
      building: building,
      probe: IndoorProbePayload(
        capturedAt: DateTime.now(),
        latitude: 23.0183,
        longitude: 89.8324,
        gpsAccuracyM: 12,
      ),
      config: config,
    );
    expect(res.presenceState, DevicePresenceState.uncertain);
    expect(res.positioningMethod, 'uncalibrated');
  });
}
