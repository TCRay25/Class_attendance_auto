import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/models/domain.dart';
import 'package:gstu_attendence/services/offline_queue.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('stores, updates and removes pending room-presence proofs', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final queue = OfflineQueue(preferences);
    final proof = PendingProof(
      id: 'proof-1',
      sessionId: 'session-1',
      roomId: 'room-301',
      presenceState: DevicePresenceState.detected,
      positioningMethod: 'wifi_rtt',
      confidenceScore: 0.91,
      deviceSignature: 'signature',
      createdAt: DateTime.utc(2026, 1, 1),
    );

    await queue.add(proof);
    expect(queue.count, 1);
    expect(queue.all().single.sessionId, 'session-1');
    expect(queue.all().single.roomId, 'room-301');

    await queue.update(proof.copyWith(attempts: 2, lastError: 'offline'));
    expect(queue.all().single.attempts, 2);
    expect(queue.all().single.lastError, 'offline');

    await queue.remove('proof-1');
    expect(queue.count, 0);
  });

  test('clear removes all proofs', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final queue = OfflineQueue(preferences);
    await queue.add(
      PendingProof(
        id: 'proof-1',
        sessionId: 'session-1',
        roomId: 'room-301',
        presenceState: DevicePresenceState.uncertain,
        positioningMethod: 'uncalibrated',
        confidenceScore: 0.25,
        deviceSignature: 'signature',
        createdAt: DateTime.utc(2026, 1, 1),
      ),
    );
    await queue.clear();
    expect(queue.count, 0);
  });
}
