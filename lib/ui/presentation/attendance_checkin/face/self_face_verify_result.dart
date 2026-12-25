class SelfFaceVerifyResult {
  const SelfFaceVerifyResult({
    required this.verified,
    required this.score,
    required this.livenessOk,
    this.message,
    this.deviceIssue,
  });

  final bool verified;
  final double score;
  final bool livenessOk;
  final String? message;

  /// 'device' / 'timeout' when the phone itself could not run face check.
  final String? deviceIssue;

  bool get isLowEndDevice => deviceIssue != null;

  static const failedMatch = SelfFaceVerifyResult(
    verified: false,
    score: 0,
    livenessOk: false,
    message: 'Face not matched. Please try again or contact HR.',
  );
}
