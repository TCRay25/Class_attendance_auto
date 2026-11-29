import '../models/offline_record_model.dart';

class OfflineSyncService {
  static final OfflineSyncService _instance = OfflineSyncService._internal();
  factory OfflineSyncService() => _instance;
  OfflineSyncService._internal();

  final List<OfflineRecordModel> _queue = [];

  List<OfflineRecordModel> get pendingRecords =>
      _queue.where((item) => !item.synced).toList();

  int get pendingCount => pendingRecords.length;

  void addRecord(OfflineRecordModel record) {
    _queue.add(record);
  }

  void markSynced(String recordId) {
    final idx = _queue.indexWhere((item) => item.id == recordId);
    if (idx != -1) {
      final old = _queue[idx];
      _queue[idx] = OfflineRecordModel(
        id: old.id,
        sessionId: old.sessionId,
        courseTitle: old.courseTitle,
        tokenOrShortCode: old.tokenOrShortCode,
        gps: old.gps,
        timestampMs: old.timestampMs,
        synced: true,
      );
    }
  }

  void clearSynced() {
    _queue.removeWhere((item) => item.synced);
  }
}
