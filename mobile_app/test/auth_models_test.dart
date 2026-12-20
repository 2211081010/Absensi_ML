import 'package:absensi_wajah/features/auth/models/auth_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Auth models JSON parsing', () {
    test('parses LoginResult with UserProfile', () {
      final result = LoginResult.fromJson({
        'token': 'sanctum-token-123',
        'token_type': 'Bearer',
        'user': {
          'id': 7,
          'employee_number': 'EMP007',
          'name': 'Budi Santoso',
          'email': 'budi@perusahaan.test',
          'role': 'employee',
          'face_status': 'approved',
        },
      });

      expect(result.token, 'sanctum-token-123');
      expect(result.tokenType, 'Bearer');
      expect(result.user.id, 7);
      expect(result.user.employeeNumber, 'EMP007');
      expect(result.user.name, 'Budi Santoso');
      expect(result.user.faceStatus, 'approved');
    });

    test('parses MeStatusResponse on normal working day with check_in event', () {
      final status = MeStatusResponse.fromJson({
        'user': {
          'id': 2,
          'employee_number': 'EMP002',
          'name': 'Siti Aminah',
          'email': 'siti@perusahaan.test',
          'role': 'employee',
          'face_status': 'approved',
        },
        'face_status': 'approved',
        'work_schedule': {
          'work_start_time': '08:00:00',
          'work_end_time': '17:00:00',
          'check_in_open_time': '06:00:00',
          'check_out_close_time': '20:00:00',
          'late_tolerance_minutes': 10,
          'early_leave_tolerance_minutes': 10,
          'work_days': [1, 2, 3, 4, 5],
        },
        'is_working_day': true,
        'holiday': null,
        'attendance_enabled': true,
        'disabled_reason_code': null,
        'can_check_in': false,
        'can_check_out': true,
        'today_events': {
          'check_in': {
            'event_id': 99,
            'type': 'check_in',
            'date': '2026-12-21',
            'captured_at': '2026-12-21T07:55:00+07:00',
            'decision': 'ACCEPT',
            'attendance_status': 'on_time',
            'cosine_similarity': 0.82,
            'fas_score': 0.91,
            'flags': {
              'is_outlier_suspect': false,
              'suggest_re_enrollment': false,
              'reason_code': null,
            },
          },
          'check_out': null,
        },
      });

      expect(status.isFaceApproved, isTrue);
      expect(status.needsInitialEnroll, isFalse);
      expect(status.attendanceEnabled, isTrue);
      expect(status.canCheckIn, isFalse);
      expect(status.canCheckOut, isTrue);
      expect(status.holiday, isNull);
      expect(status.checkInEvent?.eventId, 99);
      expect(status.checkInEvent?.attendanceStatus, 'on_time');
      expect(status.checkOutEvent, isNull);
    });

    test('parses MeStatusResponse on holiday', () {
      final status = MeStatusResponse.fromJson({
        'user': {
          'id': 3,
          'name': 'Rina',
          'email': 'rina@perusahaan.test',
          'face_status': 'approved',
        },
        'face_status': 'approved',
        'work_schedule': {
          'work_start_time': '08:00:00',
          'work_end_time': '17:00:00',
          'check_in_open_time': '06:00:00',
          'check_out_close_time': '20:00:00',
          'late_tolerance_minutes': 10,
          'early_leave_tolerance_minutes': 10,
          'work_days': [1, 2, 3, 4, 5],
        },
        'is_working_day': false,
        'holiday': {
          'date': '2026-12-25',
          'name': 'Hari Raya Natal',
          'type': 'national',
        },
        'attendance_enabled': false,
        'disabled_reason_code': 'HOLIDAY',
        'can_check_in': false,
        'can_check_out': false,
        'today_events': {
          'check_in': null,
          'check_out': null,
        },
      });

      expect(status.isWorkingDay, isFalse);
      expect(status.attendanceEnabled, isFalse);
      expect(status.disabledReasonCode, 'HOLIDAY');
      expect(status.holiday?.name, 'Hari Raya Natal');
      expect(status.canCheckIn, isFalse);
      expect(status.canCheckOut, isFalse);
    });
  });
}
