import 'package:absensi_wajah/features/face_enroll/models/face_enroll_models.dart';
import 'package:absensi_wajah/shared/liveness/liveness_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('FaceEnroll models', () {
    test('EnrollMode maps apiValue and query parameter correctly', () {
      expect(EnrollMode.initial.apiValue, 'INITIAL');
      expect(EnrollMode.reEnroll.apiValue, 'RE_ENROLL');
      expect(EnrollMode.fromQuery('initial'), EnrollMode.initial);
      expect(EnrollMode.fromQuery('re_enroll'), EnrollMode.reEnroll);
      expect(EnrollMode.fromQuery('RE-ENROLL'), EnrollMode.reEnroll);
      expect(EnrollMode.fromQuery(null), EnrollMode.initial);
    });

    test('parses ChallengeResponse JSON', () {
      final challenge = ChallengeResponse.fromJson({
        'nonce': 'nonce-abc-123',
        'purpose': 'enroll',
        'expires_at': '2026-12-21T01:15:00+07:00',
        'challenges': ['TURN_RIGHT', 'BLINK'],
      });

      expect(challenge.nonce, 'nonce-abc-123');
      expect(challenge.purpose, 'enroll');
      expect(challenge.challenges, [
        LivenessChallengeType.turnRight,
        LivenessChallengeType.blink,
      ]);
    });

    test('parses FaceEnrollResult JSON', () {
      final result = FaceEnrollResult.fromJson({
        'template_id': 12,
        'face_status': 'approved',
        'model_version': 'buffalo_l',
        'enroll_mode': 'RE_ENROLL',
        'enroll_count': 3,
        'request_id': 'req-xyz',
      });

      expect(result.templateId, 12);
      expect(result.faceStatus, 'approved');
      expect(result.modelVersion, 'buffalo_l');
      expect(result.enrollMode, 'RE_ENROLL');
      expect(result.enrollCount, 3);
      expect(result.requestId, 'req-xyz');
    });
  });
}
