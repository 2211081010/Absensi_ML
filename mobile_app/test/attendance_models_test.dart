import 'package:absensi_wajah/features/attendance/models/attendance_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Attendance models JSON parsing', () {
    test('AttendanceType maps query and apiValue properly', () {
      expect(AttendanceType.fromQuery('check_in'), AttendanceType.checkIn);
      expect(AttendanceType.fromQuery('check_out'), AttendanceType.checkOut);
      expect(AttendanceType.fromQuery(null), AttendanceType.checkIn);
      expect(AttendanceType.checkIn.apiValue, 'check_in');
      expect(AttendanceType.checkOut.apiValue, 'check_out');
    });

    test('parses ACCEPT event result', () {
      final result = AttendanceEventResult.fromJson({
        'event_id': 101,
        'type': 'check_in',
        'date': '2026-12-21',
        'captured_at': '2026-12-21T07:55:00+07:00',
        'decision': 'ACCEPT',
        'attendance_status': 'on_time',
        'cosine_similarity': 0.84,
        'fas_score': 0.93,
        'det_score': 0.91,
        'flags': {
          'is_outlier_suspect': false,
          'suggest_re_enrollment': false,
          'reason_code': null,
        },
        'model_version': 'buffalo_l',
        'fas_model_version': 'minifasnet_v2_onnx',
        'request_id': 'req-1',
      });

      expect(result.eventId, 101);
      expect(result.decision, DecisionZone.accept);
      expect(result.attendanceStatusLabel, 'Tepat Waktu');
      expect(result.cosineSimilarity, 0.84);
      expect(result.fasScore, 0.93);
      expect(result.suggestReEnrollment, isFalse);
    });

    test('parses SOFT_REJECT with suggest_re_enrollment', () {
      final result = AttendanceEventResult.fromJson({
        'event_id': 102,
        'type': 'check_out',
        'decision': 'SOFT_REJECT',
        'attendance_status': null,
        'cosine_similarity': 0.39,
        'fas_score': 0.72,
        'flags': {
          'is_outlier_suspect': true,
          'suggest_re_enrollment': true,
          'reason_code': 'SOFT_REJECT_GREY_ZONE',
        },
      });

      expect(result.type, AttendanceType.checkOut);
      expect(result.decision, DecisionZone.softReject);
      expect(result.suggestReEnrollment, isTrue);
      expect(result.isOutlierSuspect, isTrue);
    });

    test('parses REJECT FACE_MISMATCH', () {
      final result = AttendanceEventResult.fromJson({
        'event_id': 103,
        'type': 'check_in',
        'decision': 'REJECT',
        'cosine_similarity': 0.18,
        'fas_score': 0.88,
        'flags': {
          'is_outlier_suspect': false,
          'suggest_re_enrollment': false,
          'reason_code': 'FACE_MISMATCH',
        },
      });

      expect(result.decision, DecisionZone.reject);
      expect(result.reasonCode, 'FACE_MISMATCH');
    });
  });
}
