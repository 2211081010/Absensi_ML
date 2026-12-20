import 'dart:typed_data';
import 'dart:ui';

import '../../core/utils/image_pre_cropper.dart';

enum LivenessChallengeType {
  turnLeft,
  turnRight,
  blink;

  static LivenessChallengeType? fromApiString(String raw) {
    return switch (raw.trim().toUpperCase()) {
      'TURN_LEFT' => LivenessChallengeType.turnLeft,
      'TURN_RIGHT' => LivenessChallengeType.turnRight,
      'BLINK' => LivenessChallengeType.blink,
      _ => null,
    };
  }

  static List<LivenessChallengeType> parseList(List<String> rawList) {
    final parsed = <LivenessChallengeType>[];
    for (final item in rawList) {
      final type = fromApiString(item);
      if (type != null) {
        parsed.add(type);
      }
    }
    if (parsed.isEmpty) {
      return const [LivenessChallengeType.turnLeft, LivenessChallengeType.blink];
    }
    return parsed;
  }

  String get instruction {
    return switch (this) {
      LivenessChallengeType.turnLeft => 'Tolehkan kepala sedikit ke kiri',
      LivenessChallengeType.turnRight => 'Tolehkan kepala sedikit ke kanan',
      LivenessChallengeType.blink => 'Kedipkan kedua mata secara alami',
    };
  }
}

enum LivenessMode {
  attendance,
  enrollment,
}

enum EnrollmentPose {
  frontal,
  slightLeft,
  slightRight,
  slightUp,
  slightDown;

  String get instruction {
    return switch (this) {
      EnrollmentPose.frontal => 'Pose 1: Hadapkan wajah lurus ke depan & kedipkan mata',
      EnrollmentPose.slightLeft => 'Pose 2: Tolehkan wajah sedikit ke kiri',
      EnrollmentPose.slightRight => 'Pose 3: Tolehkan wajah sedikit ke kanan',
      EnrollmentPose.slightUp => 'Pose 4: Angkat dagu sedikit ke atas',
      EnrollmentPose.slightDown => 'Pose 5: Tundukkan kepala sedikit ke bawah',
    };
  }
}

enum LivenessStepState {
  initializing,
  aligningFrontal,
  performingChallenge,
  recentering,
  waitingBlink,
  readyToCapture,
  capturing,
  completed,
  failed,
}

class FaceObservation {
  const FaceObservation({
    required this.faceCount,
    required this.imageSize,
    this.boundingBox,
    this.yawDeg,
    this.pitchDeg,
    this.leftEyeOpenProb,
    this.rightEyeOpenProb,
  });

  final int faceCount;
  final Size imageSize;
  final FaceBox? boundingBox;
  final double? yawDeg;
  final double? pitchDeg;
  final double? leftEyeOpenProb;
  final double? rightEyeOpenProb;
}

class LivenessEvaluationResult {
  const LivenessEvaluationResult({
    required this.step,
    required this.instruction,
    required this.remainingSeconds,
    required this.progress,
    this.errorCode,
    this.shouldCaptureNow = false,
    this.poseIndex = 0,
    this.totalPoses = 1,
    this.faceValid = false,
  });

  final LivenessStepState step;
  final String instruction;
  final int remainingSeconds;
  final double progress;
  final String? errorCode;
  final bool shouldCaptureNow;
  final int poseIndex;
  final int totalPoses;
  final bool faceValid;
}

class CapturedLivenessFrame {
  const CapturedLivenessFrame({
    required this.bytes,
    required this.width,
    required this.height,
    required this.faceBox,
    this.yawDeg,
    this.pitchDeg,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final FaceBox faceBox;
  final double? yawDeg;
  final double? pitchDeg;
}

class LivenessSessionResult {
  const LivenessSessionResult({
    required this.frames,
    required this.livenessVerified,
  });

  final List<CapturedLivenessFrame> frames;
  final bool livenessVerified;

  CapturedLivenessFrame get primaryFrame => frames.first;
}
