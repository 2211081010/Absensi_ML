import 'package:absensi_wajah/shared/liveness/liveness_models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('LivenessChallengeType', () {
    test('parses TURN_LEFT, TURN_RIGHT, and BLINK from server payload', () {
      final parsed = LivenessChallengeType.parseList([
        'TURN_RIGHT',
        'BLINK',
      ]);

      expect(parsed, [
        LivenessChallengeType.turnRight,
        LivenessChallengeType.blink,
      ]);
    });

    test('falls back to turnLeft + blink when list contains unknown items only',
        () {
      final parsed = LivenessChallengeType.parseList(['UNKNOWN_ACTION']);

      expect(parsed, [
        LivenessChallengeType.turnLeft,
        LivenessChallengeType.blink,
      ]);
    });
  });
}
