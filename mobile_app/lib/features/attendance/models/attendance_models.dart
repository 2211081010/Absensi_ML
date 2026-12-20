enum AttendanceType {
  checkIn,
  checkOut;

  String get apiValue {
    return switch (this) {
      AttendanceType.checkIn => 'check_in',
      AttendanceType.checkOut => 'check_out',
    };
  }

  String get label {
    return switch (this) {
      AttendanceType.checkIn => 'Absen Masuk',
      AttendanceType.checkOut => 'Absen Pulang',
    };
  }

  static AttendanceType fromQuery(String? raw) {
    if (raw?.trim().toLowerCase() == 'check_out') {
      return AttendanceType.checkOut;
    }
    return AttendanceType.checkIn;
  }
}

enum DecisionZone {
  accept,
  softReject,
  reject,
  overrideApproved;

  static DecisionZone fromApi(String? raw) {
    return switch (raw?.trim().toUpperCase()) {
      'ACCEPT' => DecisionZone.accept,
      'SOFT_REJECT' => DecisionZone.softReject,
      'OVERRIDE_APPROVED' => DecisionZone.overrideApproved,
      _ => DecisionZone.reject,
    };
  }

  String get label {
    return switch (this) {
      DecisionZone.accept => 'ACCEPT',
      DecisionZone.softReject => 'SOFT_REJECT',
      DecisionZone.reject => 'REJECT',
      DecisionZone.overrideApproved => 'OVERRIDE_APPROVED',
    };
  }
}

class AttendanceEventResult {
  const AttendanceEventResult({
    required this.eventId,
    required this.type,
    required this.decision,
    this.date,
    this.capturedAt,
    this.attendanceStatus,
    this.cosineSimilarity,
    this.fasScore,
    this.detScore,
    this.isOutlierSuspect = false,
    this.suggestReEnrollment = false,
    this.reasonCode,
    this.modelVersion,
    this.fasModelVersion,
    this.requestId,
    this.reviewRequestedAt,
    this.overrideReason,
  });

  final int eventId;
  final AttendanceType type;
  final String? date;
  final String? capturedAt;
  final DecisionZone decision;
  final String? attendanceStatus;
  final double? cosineSimilarity;
  final double? fasScore;
  final double? detScore;
  final bool isOutlierSuspect;
  final bool suggestReEnrollment;
  final String? reasonCode;
  final String? modelVersion;
  final String? fasModelVersion;
  final String? requestId;
  final String? reviewRequestedAt;
  final String? overrideReason;

  String get attendanceStatusLabel {
    return switch (attendanceStatus) {
      'on_time' => 'Tepat Waktu',
      'late' => 'Terlambat',
      'early_leave' => 'Pulang Cepat',
      null || '' => '-',
      _ => attendanceStatus!,
    };
  }

  factory AttendanceEventResult.fromJson(Map<String, dynamic> json) {
    final flagsRaw = json['flags'];
    final flags =
        flagsRaw is Map ? Map<String, dynamic>.from(flagsRaw) : const {};

    return AttendanceEventResult(
      eventId: (json['event_id'] as num?)?.toInt() ?? 0,
      type: AttendanceType.fromQuery(json['type'] as String?),
      date: json['date'] as String?,
      capturedAt: json['captured_at'] as String?,
      decision: DecisionZone.fromApi(json['decision'] as String?),
      attendanceStatus: json['attendance_status'] as String?,
      cosineSimilarity: (json['cosine_similarity'] as num?)?.toDouble(),
      fasScore: (json['fas_score'] as num?)?.toDouble(),
      detScore: (json['det_score'] as num?)?.toDouble(),
      isOutlierSuspect: (flags['is_outlier_suspect'] as bool?) ?? false,
      suggestReEnrollment: (flags['suggest_re_enrollment'] as bool?) ?? false,
      reasonCode: flags['reason_code'] as String?,
      modelVersion: json['model_version'] as String?,
      fasModelVersion: json['fas_model_version'] as String?,
      requestId: json['request_id'] as String?,
      reviewRequestedAt: json['review_requested_at'] as String?,
      overrideReason: json['override_reason'] as String?,
    );
  }
}
