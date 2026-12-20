class UserProfile {
  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.faceStatus,
    this.employeeNumber,
    this.role,
  });

  final int id;
  final String? employeeNumber;
  final String name;
  final String email;
  final String? role;
  final String faceStatus;

  factory UserProfile.fromJson(Map<String, dynamic> json) {
    return UserProfile(
      id: (json['id'] as num).toInt(),
      employeeNumber: json['employee_number'] as String?,
      name: (json['name'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      role: json['role'] as String?,
      faceStatus: (json['face_status'] as String?) ?? 'unregistered',
    );
  }
}

class LoginResult {
  const LoginResult({
    required this.token,
    required this.tokenType,
    required this.user,
  });

  final String token;
  final String tokenType;
  final UserProfile user;

  factory LoginResult.fromJson(Map<String, dynamic> json) {
    final userRaw = json['user'];
    return LoginResult(
      token: (json['token'] as String?) ?? '',
      tokenType: (json['token_type'] as String?) ?? 'Bearer',
      user: UserProfile.fromJson(
        userRaw is Map ? Map<String, dynamic>.from(userRaw) : const {},
      ),
    );
  }
}

class WorkSchedule {
  const WorkSchedule({
    required this.workStartTime,
    required this.workEndTime,
    required this.checkInOpenTime,
    required this.checkOutCloseTime,
    required this.lateToleranceMinutes,
    required this.earlyLeaveToleranceMinutes,
    required this.workDays,
  });

  final String workStartTime;
  final String workEndTime;
  final String checkInOpenTime;
  final String checkOutCloseTime;
  final int lateToleranceMinutes;
  final int earlyLeaveToleranceMinutes;
  final List<int> workDays;

  factory WorkSchedule.fromJson(Map<String, dynamic> json) {
    final rawDays = json['work_days'];
    return WorkSchedule(
      workStartTime: (json['work_start_time'] as String?) ?? '08:00:00',
      workEndTime: (json['work_end_time'] as String?) ?? '17:00:00',
      checkInOpenTime: (json['check_in_open_time'] as String?) ?? '06:00:00',
      checkOutCloseTime: (json['check_out_close_time'] as String?) ?? '20:00:00',
      lateToleranceMinutes: (json['late_tolerance_minutes'] as num?)?.toInt() ?? 10,
      earlyLeaveToleranceMinutes:
          (json['early_leave_tolerance_minutes'] as num?)?.toInt() ?? 10,
      workDays: rawDays is List
          ? rawDays.map((e) => (e as num).toInt()).toList(growable: false)
          : const [],
    );
  }
}

class HolidayInfo {
  const HolidayInfo({
    required this.date,
    required this.name,
    required this.type,
  });

  final String date;
  final String name;
  final String type;

  factory HolidayInfo.fromJson(Map<String, dynamic> json) {
    return HolidayInfo(
      date: (json['date'] as String?) ?? '',
      name: (json['name'] as String?) ?? '',
      type: (json['type'] as String?) ?? '',
    );
  }
}

class TodayAttendanceSummary {
  const TodayAttendanceSummary({
    required this.eventId,
    required this.type,
    required this.decision,
    this.date,
    this.capturedAt,
    this.attendanceStatus,
    this.cosineSimilarity,
    this.fasScore,
    this.reasonCode,
  });

  final int eventId;
  final String type;
  final String? date;
  final String? capturedAt;
  final String decision;
  final String? attendanceStatus;
  final double? cosineSimilarity;
  final double? fasScore;
  final String? reasonCode;

  factory TodayAttendanceSummary.fromJson(Map<String, dynamic> json) {
    final flagsRaw = json['flags'];
    final flags = flagsRaw is Map ? Map<String, dynamic>.from(flagsRaw) : const {};
    return TodayAttendanceSummary(
      eventId: (json['event_id'] as num?)?.toInt() ?? 0,
      type: (json['type'] as String?) ?? '',
      date: json['date'] as String?,
      capturedAt: json['captured_at'] as String?,
      decision: (json['decision'] as String?) ?? '',
      attendanceStatus: json['attendance_status'] as String?,
      cosineSimilarity: (json['cosine_similarity'] as num?)?.toDouble(),
      fasScore: (json['fas_score'] as num?)?.toDouble(),
      reasonCode: flags['reason_code'] as String?,
    );
  }
}

class MeStatusResponse {
  const MeStatusResponse({
    required this.user,
    required this.faceStatus,
    required this.workSchedule,
    required this.isWorkingDay,
    required this.attendanceEnabled,
    required this.canCheckIn,
    required this.canCheckOut,
    this.holiday,
    this.disabledReasonCode,
    this.checkInEvent,
    this.checkOutEvent,
  });

  final UserProfile user;
  final String faceStatus;
  final WorkSchedule workSchedule;
  final bool isWorkingDay;
  final HolidayInfo? holiday;
  final bool attendanceEnabled;
  final String? disabledReasonCode;
  final bool canCheckIn;
  final bool canCheckOut;
  final TodayAttendanceSummary? checkInEvent;
  final TodayAttendanceSummary? checkOutEvent;

  bool get isFaceApproved => faceStatus == 'approved';

  bool get needsInitialEnroll => faceStatus == 'unregistered';

  factory MeStatusResponse.fromJson(Map<String, dynamic> json) {
    final userRaw = json['user'];
    final scheduleRaw = json['work_schedule'];
    final holidayRaw = json['holiday'];
    final todayEventsRaw = json['today_events'];
    final todayEvents = todayEventsRaw is Map
        ? Map<String, dynamic>.from(todayEventsRaw)
        : const <String, dynamic>{};

    final checkInRaw = todayEvents['check_in'];
    final checkOutRaw = todayEvents['check_out'];

    return MeStatusResponse(
      user: UserProfile.fromJson(
        userRaw is Map ? Map<String, dynamic>.from(userRaw) : const {},
      ),
      faceStatus: (json['face_status'] as String?) ?? 'unregistered',
      workSchedule: WorkSchedule.fromJson(
        scheduleRaw is Map
            ? Map<String, dynamic>.from(scheduleRaw)
            : const {},
      ),
      isWorkingDay: (json['is_working_day'] as bool?) ?? false,
      holiday: holidayRaw is Map
          ? HolidayInfo.fromJson(Map<String, dynamic>.from(holidayRaw))
          : null,
      attendanceEnabled: (json['attendance_enabled'] as bool?) ?? false,
      disabledReasonCode: json['disabled_reason_code'] as String?,
      canCheckIn: (json['can_check_in'] as bool?) ?? false,
      canCheckOut: (json['can_check_out'] as bool?) ?? false,
      checkInEvent: checkInRaw is Map
          ? TodayAttendanceSummary.fromJson(
              Map<String, dynamic>.from(checkInRaw),
            )
          : null,
      checkOutEvent: checkOutRaw is Map
          ? TodayAttendanceSummary.fromJson(
              Map<String, dynamic>.from(checkOutRaw),
            )
          : null,
    );
  }
}
