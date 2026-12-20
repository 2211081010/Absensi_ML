import '../../../shared/liveness/liveness_models.dart';

enum EnrollMode {
  initial,
  reEnroll;

  String get apiValue {
    return switch (this) {
      EnrollMode.initial => 'INITIAL',
      EnrollMode.reEnroll => 'RE_ENROLL',
    };
  }

  String get queryValue {
    return switch (this) {
      EnrollMode.initial => 'initial',
      EnrollMode.reEnroll => 're_enroll',
    };
  }

  String get title {
    return switch (this) {
      EnrollMode.initial => 'Pendaftaran Wajah Awal',
      EnrollMode.reEnroll => 'Pembaruan Wajah (RE_ENROLL)',
    };
  }

  static EnrollMode fromQuery(String? raw) {
    final normalized = raw?.trim().toLowerCase();
    if (normalized == 're_enroll' || normalized == 're-enroll') {
      return EnrollMode.reEnroll;
    }
    return EnrollMode.initial;
  }
}

class ChallengeResponse {
  const ChallengeResponse({
    required this.nonce,
    required this.purpose,
    required this.challenges,
    this.expiresAt,
  });

  final String nonce;
  final String purpose;
  final String? expiresAt;
  final List<LivenessChallengeType> challenges;

  factory ChallengeResponse.fromJson(Map<String, dynamic> json) {
    final rawChallenges = json['challenges'];
    final challengeStrings = rawChallenges is List
        ? rawChallenges.map((e) => e.toString()).toList(growable: false)
        : const <String>[];

    return ChallengeResponse(
      nonce: (json['nonce'] as String?) ?? '',
      purpose: (json['purpose'] as String?) ?? 'enroll',
      expiresAt: json['expires_at'] as String?,
      challenges: LivenessChallengeType.parseList(challengeStrings),
    );
  }
}

class FaceEnrollResult {
  const FaceEnrollResult({
    required this.templateId,
    required this.faceStatus,
    required this.modelVersion,
    required this.enrollMode,
    required this.enrollCount,
    this.requestId,
  });

  final int templateId;
  final String faceStatus;
  final String modelVersion;
  final String enrollMode;
  final int enrollCount;
  final String? requestId;

  factory FaceEnrollResult.fromJson(Map<String, dynamic> json) {
    return FaceEnrollResult(
      templateId: (json['template_id'] as num?)?.toInt() ?? 0,
      faceStatus: (json['face_status'] as String?) ?? 'approved',
      modelVersion: (json['model_version'] as String?) ?? '',
      enrollMode: (json['enroll_mode'] as String?) ?? 'INITIAL',
      enrollCount: (json['enroll_count'] as num?)?.toInt() ?? 0,
      requestId: json['request_id'] as String?,
    );
  }
}
