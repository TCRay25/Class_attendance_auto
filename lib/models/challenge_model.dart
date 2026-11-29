class ChallengeModel {
  final int counter;
  final String fullToken;
  final String shortCode;
  final int windowSeconds;
  final int expiresInSeconds;

  ChallengeModel({
    required this.counter,
    required this.fullToken,
    required this.shortCode,
    required this.windowSeconds,
    required this.expiresInSeconds,
  });

  factory ChallengeModel.fromJson(Map<String, dynamic> json) {
    return ChallengeModel(
      counter: json['counter'] ?? 0,
      fullToken: json['fullToken'] ?? '',
      shortCode: json['shortCode'] ?? '000000',
      windowSeconds: json['windowSeconds'] ?? 10,
      expiresInSeconds: json['expiresInSeconds'] ?? 10,
    );
  }
}
