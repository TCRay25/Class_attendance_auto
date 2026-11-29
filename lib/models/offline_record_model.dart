class OfflineRecordModel {
  final String id;
  final String sessionId;
  final String courseTitle;
  final String tokenOrShortCode;
  final Map<String, dynamic> gps;
  final int timestampMs;
  final bool synced;

  OfflineRecordModel({
    required this.id,
    required this.sessionId,
    required this.courseTitle,
    required this.tokenOrShortCode,
    required this.gps,
    required this.timestampMs,
    this.synced = false,
  });

  factory OfflineRecordModel.fromJson(Map<String, dynamic> json) {
    return OfflineRecordModel(
      id: json['id'] ?? '',
      sessionId: json['session_id'] ?? '',
      courseTitle: json['course_title'] ?? '',
      tokenOrShortCode: json['token_or_short_code'] ?? '',
      gps: json['gps'] != null ? Map<String, dynamic>.from(json['gps']) : {},
      timestampMs: json['timestamp_ms'] ?? DateTime.now().millisecondsSinceEpoch,
      synced: json['synced'] ?? false,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'session_id': sessionId,
      'course_title': courseTitle,
      'token_or_short_code': tokenOrShortCode,
      'gps': gps,
      'timestamp_ms': timestampMs,
      'synced': synced,
    };
  }
}
