import 'dart:ui';

import 'package:absensi_wajah/core/utils/image_pre_cropper.dart';
import 'package:absensi_wajah/shared/liveness/liveness_evaluator.dart';
import 'package:absensi_wajah/shared/liveness/liveness_models.dart';
import 'package:flutter_test/flutter_test.dart';

FaceObservation _obs({
  int faceCount = 1,
  double faceWidth = 220,
  double yaw = 0,
  double pitch = 0,
  double leftEye = 0.90,
  double rightEye = 0.90,
}) {
  return FaceObservation(
    faceCount: faceCount,
    imageSize: const Size(480, 640),
    boundingBox: faceCount == 1
        ? FaceBox(left: 120, top: 150, width: faceWidth, height: 280)
        : null,
    yawDeg: yaw,
    pitchDeg: pitch,
    leftEyeOpenProb: leftEye,
    rightEyeOpenProb: rightEye,
  );
}

void main() {
  group('LivenessEvaluator (attendance mode)', () {
    test('detects NO_FACE_DETECTED and MULTIPLE_FACES', () {
      final t0 = DateTime(2026, 12, 21, 8, 0, 0);
      final evaluator = LivenessEvaluator(
        mode: LivenessMode.attendance,
        startedAt: t0,
      );

      final noFace = evaluator.evaluate(_obs(faceCount: 0), now: t0);
      expect(noFace.errorCode, 'NO_FACE_DETECTED');
      expect(noFace.faceValid, isFalse);

      final multiFace = evaluator.evaluate(_obs(faceCount: 2), now: t0);
      expect(multiFace.errorCode, 'MULTIPLE_FACES');
      expect(multiFace.faceValid, isFalse);
    });

    test(
        'completes TURN_LEFT -> recenter -> BLINK (open-closed-open) and triggers capture once',
        () {
      final t0 = DateTime(2026, 12, 21, 8, 0, 0);
      final evaluator = LivenessEvaluator(
        mode: LivenessMode.attendance,
        challenges: const [
          LivenessChallengeType.turnLeft,
          LivenessChallengeType.blink,
        ],
        startedAt: t0,
      );

      // 1. Frontal alignment -> langsung masuk tantangan TURN_LEFT
      final step1 = evaluator.evaluate(
        _obs(yaw: 0, pitch: 0),
        now: t0.add(const Duration(seconds: 1)),
      );
      expect(step1.step, LivenessStepState.performingChallenge);

      // 2. Salah arah toleh (+22 kanan) tidak menyelesaikan turnLeft
      final wrongTurn = evaluator.evaluate(
        _obs(yaw: 22),
        now: t0.add(const Duration(seconds: 2)),
      );
      expect(wrongTurn.step, LivenessStepState.performingChallenge);

      // 3. Toleh kiri (-22) -> recentering
      final turnLeft = evaluator.evaluate(
        _obs(yaw: -22),
        now: t0.add(const Duration(seconds: 3)),
      );
      expect(turnLeft.step, LivenessStepState.recentering);

      // 4. Kembali frontal -> masuk waitingBlink & mencatat mata terbuka
      final recenter = evaluator.evaluate(
        _obs(yaw: 0, leftEye: 0.90, rightEye: 0.90),
        now: t0.add(const Duration(seconds: 4)),
      );
      expect(recenter.step, LivenessStepState.waitingBlink);

      // 5. Mata menutup (tidak langsung lulus sebelum terbuka lagi)
      final closed = evaluator.evaluate(
        _obs(yaw: 0, leftEye: 0.15, rightEye: 0.12),
        now: t0.add(const Duration(seconds: 5)),
      );
      expect(closed.step, LivenessStepState.waitingBlink);

      // 6. Mata terbuka kembali -> siap auto-capture
      final reopened = evaluator.evaluate(
        _obs(yaw: 0, leftEye: 0.88, rightEye: 0.91),
        now: t0.add(const Duration(seconds: 6)),
      );
      expect(reopened.step, LivenessStepState.readyToCapture);
      expect(reopened.shouldCaptureNow, isTrue);

      evaluator.markCaptureCompleted();
      expect(evaluator.isCompleted, isTrue);
    });

    test('fails with LIVENESS_FAILED after 15 second timeout', () {
      final t0 = DateTime(2026, 12, 21, 8, 0, 0);
      final evaluator = LivenessEvaluator(
        mode: LivenessMode.attendance,
        startedAt: t0,
      );

      final expired = evaluator.evaluate(
        _obs(yaw: 0),
        now: t0.add(const Duration(seconds: 15)),
      );
      expect(expired.step, LivenessStepState.failed);
      expect(expired.errorCode, 'LIVENESS_FAILED');
      expect(expired.remainingSeconds, 0);
    });

    test('passiveCaptureOnly triggers capture after 3 stable frontal frames', () {
      final t0 = DateTime(2026, 12, 21, 8, 0, 0);
      final evaluator = LivenessEvaluator(
        mode: LivenessMode.attendance,
        passiveCaptureOnly: true,
        startedAt: t0,
      );

      final f1 = evaluator.evaluate(_obs(yaw: 0, pitch: 0), now: t0);
      expect(f1.shouldCaptureNow, isFalse);
      final f2 = evaluator.evaluate(
        _obs(yaw: 2, pitch: -1),
        now: t0.add(const Duration(milliseconds: 100)),
      );
      expect(f2.shouldCaptureNow, isFalse);
      final f3 = evaluator.evaluate(
        _obs(yaw: -1, pitch: 1),
        now: t0.add(const Duration(milliseconds: 200)),
      );
      expect(f3.step, LivenessStepState.readyToCapture);
      expect(f3.shouldCaptureNow, isTrue);
    });
  });

  group('LivenessEvaluator (enrollment multi-pose mode)', () {
    test('guides default 3 poses (frontal+blink, slightLeft, slightRight)', () {
      final t0 = DateTime(2026, 12, 21, 8, 0, 0);
      final evaluator = LivenessEvaluator(
        mode: LivenessMode.enrollment,
        targetPoseCount: 3,
        startedAt: t0,
      );

      // Pose 1: frontal + blink (butuh 2 hit stabil)
      evaluator.evaluate(
        _obs(yaw: 0, leftEye: 0.9, rightEye: 0.9),
        now: t0.add(const Duration(seconds: 1)),
      );
      evaluator.evaluate(
        _obs(yaw: 0, leftEye: 0.1, rightEye: 0.1),
        now: t0.add(const Duration(seconds: 2)),
      );
      final hit1 = evaluator.evaluate(
        _obs(yaw: 0, leftEye: 0.9, rightEye: 0.9),
        now: t0.add(const Duration(seconds: 3)),
      );
      expect(hit1.shouldCaptureNow, isFalse);

      final hit2 = evaluator.evaluate(
        _obs(yaw: 0, leftEye: 0.9, rightEye: 0.9),
        now: t0.add(const Duration(seconds: 4)),
      );
      expect(hit2.shouldCaptureNow, isTrue);
      evaluator.markCaptureCompleted(now: t0.add(const Duration(seconds: 4)));

      // Pose 2: slightLeft (-16 deg)
      evaluator.evaluate(
        _obs(yaw: -16),
        now: t0.add(const Duration(seconds: 5)),
      );
      final leftCapture = evaluator.evaluate(
        _obs(yaw: -17),
        now: t0.add(const Duration(seconds: 6)),
      );
      expect(leftCapture.shouldCaptureNow, isTrue);
      expect(leftCapture.poseIndex, 1);
      evaluator.markCaptureCompleted(now: t0.add(const Duration(seconds: 6)));

      // Pose 3: slightRight (+16 deg)
      evaluator.evaluate(
        _obs(yaw: 16),
        now: t0.add(const Duration(seconds: 7)),
      );
      final rightCapture = evaluator.evaluate(
        _obs(yaw: 18),
        now: t0.add(const Duration(seconds: 8)),
      );
      expect(rightCapture.shouldCaptureNow, isTrue);
      expect(rightCapture.poseIndex, 2);
      evaluator.markCaptureCompleted(now: t0.add(const Duration(seconds: 8)));

      expect(evaluator.isCompleted, isTrue);
    });
  });
}
