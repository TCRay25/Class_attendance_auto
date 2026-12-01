import 'package:flutter_test/flutter_test.dart';
import 'package:gstu_attendence/core/rssi_filter.dart';

void main() {
  test('median uses the rolling window', () {
    final filter = RssiFilter(windowSize: 5, threshold: -70);
    for (final value in [-90, -80, -60, -50, -40, -30]) {
      filter.add(value);
    }
    expect(filter.median, -50);
    expect(filter.lastRssi, -30);
  });

  test('requires consecutive qualified samples', () {
    final filter = RssiFilter(threshold: -70, requiredConsecutive: 2);
    expect(filter.add(-60), isFalse);
    expect(filter.add(-61), isTrue);
    expect(filter.isQualified, isTrue);
  });

  test('weak signal resets the consecutive count', () {
    final filter = RssiFilter(threshold: -70, requiredConsecutive: 2);
    filter.add(-60);
    expect(filter.consecutive, 1);
    filter.add(-90);
    filter.add(-90);
    expect(filter.consecutive, 0);
    expect(filter.isQualified, isFalse);
  });

  test('reset clears samples and state', () {
    final filter = RssiFilter(threshold: -70, requiredConsecutive: 1);
    filter.add(-50);
    expect(filter.isQualified, isTrue);
    filter.reset();
    expect(filter.isQualified, isFalse);
    expect(filter.median, -127);
    expect(filter.lastRssi, -127);
  });
}
