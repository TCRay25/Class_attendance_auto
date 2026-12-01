import 'dart:collection';

class RssiFilter {
  RssiFilter({
    this.windowSize = 5,
    this.threshold = -70,
    this.requiredConsecutive = 2,
  });

  final int windowSize;
  final int threshold;
  final int requiredConsecutive;

  final ListQueue<int> _samples = ListQueue<int>();
  int _consecutive = 0;
  int? _lastRssi;

  int get lastRssi => _lastRssi ?? -127;
  int get consecutive => _consecutive;
  bool get isQualified => _consecutive >= requiredConsecutive;

  int get median {
    if (_samples.isEmpty) return -127;
    final sorted = _samples.toList()..sort();
    return sorted[sorted.length ~/ 2];
  }

  bool add(int rssi) {
    _lastRssi = rssi;
    _samples.addLast(rssi);
    while (_samples.length > windowSize) {
      _samples.removeFirst();
    }
    if (median >= threshold) {
      _consecutive++;
    } else {
      _consecutive = 0;
    }
    return isQualified;
  }

  void reset() {
    _samples.clear();
    _consecutive = 0;
    _lastRssi = null;
  }
}
