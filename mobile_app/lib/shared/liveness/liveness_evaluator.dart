import 'dart:math' as math;

import 'liveness_models.dart';

class LivenessEvaluator {
  LivenessEvaluator({
    required this.mode,
    List<LivenessChallengeType> challenges = const [
      LivenessChallengeType.turnLeft,
      LivenessChallengeType.blink,
    ],
    int targetPoseCount = 3,
    this.timeout = const Duration(seconds: 15),
    this.invertYaw = false,
    this.passiveCaptureOnly = false,
    DateTime? startedAt,
  })  : challenges = List.unmodifiable(challenges),
        targetPoseCount = targetPoseCount.clamp(3, 5),
        _startedAt = startedAt ?? DateTime.now() {
    if (mode == LivenessMode.enrollment) {
      _poses = _buildEnrollmentPoses(this.targetPoseCount);
    } else {
      _poses = const [];
    }
  }

  final LivenessMode mode;
  final List<LivenessChallengeType> challenges;
  final int targetPoseCount;
  final Duration timeout;
  final bool invertYaw;
  final bool passiveCaptureOnly;

  late final List<EnrollmentPose> _poses;
  DateTime _startedAt;

  // Threshold kalibrasi Google ML Kit Face Detection.
  static const double minFaceWidthRatio = 0.22;
  static const double frontalMaxYawDeg = 12.0;
  static const double frontalMaxPitchDeg = 15.0;
  static const double challengeTurnYawDeg = 18.0;
  static const double enrollTurnMinYawDeg = 10.0;
  static const double enrollTurnMaxYawDeg = 32.0;
  static const double enrollPitchMinDeg = 8.0;
  static const double eyeOpenThreshold = 0.65;
  static const double eyeClosedThreshold = 0.35;

  bool _frontalAligned = false;
  int _challengeIndex = 0;
  bool _awaitingRecenter = false;

  // State siklus kedipan alami: open -> closed -> open
  bool _sawEyesOpenBeforeBlink = false;
  bool _sawEyesClosedDuringBlink = false;
  bool _blinkCompleted = false;

  // State multi-pose enrollment
  int _poseIndex = 0;
  int _stablePoseHits = 0;
  bool _captureDispatchedForStep = false;
  bool _failed = false;
  String? _failureErrorCode;
  String? _failureMessage;

  void reset({DateTime? now}) {
    _startedAt = now ?? DateTime.now();
    _frontalAligned = false;
    _challengeIndex = 0;
    _awaitingRecenter = false;
    _sawEyesOpenBeforeBlink = false;
    _sawEyesClosedDuringBlink = false;
    _blinkCompleted = false;
    _poseIndex = 0;
    _stablePoseHits = 0;
    _captureDispatchedForStep = false;
    _failed = false;
    _failureErrorCode = null;
    _failureMessage = null;
  }

  /// Dipanggil setelah frame pada pose tertentu berhasil di-capture untuk lanjut ke pose berikutnya.
  void markCaptureCompleted({DateTime? now}) {
    if (mode == LivenessMode.attendance) {
      _captureDispatchedForStep = true;
      return;
    }

    _poseIndex++;
    _stablePoseHits = 0;
    _captureDispatchedForStep = false;
    // Reset timer per pose pada enrollment agar pengguna punya waktu cukup per pose.
    if (now != null) {
      _startedAt = now;
    }
  }

  bool get isCompleted => mode == LivenessMode.attendance
      ? _captureDispatchedForStep
      : _poseIndex >= _poses.length;

  LivenessEvaluationResult evaluate(
    FaceObservation observation, {
    DateTime? now,
  }) {
    final currentTime = now ?? DateTime.now();
    if (_failed) {
      return LivenessEvaluationResult(
        step: LivenessStepState.failed,
        instruction: _failureMessage ?? 'Verifikasi liveness gagal.',
        remainingSeconds: 0,
        progress: _currentProgress(),
        errorCode: _failureErrorCode ?? 'LIVENESS_FAILED',
        poseIndex: _poseIndex,
        totalPoses: mode == LivenessMode.enrollment ? _poses.length : 1,
      );
    }

    final elapsed = currentTime.difference(_startedAt);
    final remainingMs = timeout.inMilliseconds - elapsed.inMilliseconds;
    final remainingSeconds = math.max(0, (remainingMs / 1000).ceil());

    if (elapsed >= timeout) {
      _failed = true;
      _failureErrorCode = 'LIVENESS_FAILED';
      _failureMessage =
          'Batas waktu verifikasi liveness (15 detik) habis. Silakan ulangi.';
      return LivenessEvaluationResult(
        step: LivenessStepState.failed,
        instruction: _failureMessage!,
        remainingSeconds: 0,
        progress: _currentProgress(),
        errorCode: 'LIVENESS_FAILED',
        poseIndex: _poseIndex,
        totalPoses: mode == LivenessMode.enrollment ? _poses.length : 1,
      );
    }

    if (observation.faceCount > 1) {
      _stablePoseHits = 0;
      return LivenessEvaluationResult(
        step: LivenessStepState.aligningFrontal,
        instruction:
            'Terdeteksi lebih dari 1 wajah. Pastikan hanya wajah Anda di kamera.',
        remainingSeconds: remainingSeconds,
        progress: _currentProgress(),
        errorCode: 'MULTIPLE_FACES',
        poseIndex: _poseIndex,
        totalPoses: mode == LivenessMode.enrollment ? _poses.length : 1,
      );
    }

    if (observation.faceCount == 0 || observation.boundingBox == null) {
      _stablePoseHits = 0;
      return LivenessEvaluationResult(
        step: LivenessStepState.aligningFrontal,
        instruction: 'Wajah tidak terdeteksi. Posisikan wajah di dalam bingkai.',
        remainingSeconds: remainingSeconds,
        progress: _currentProgress(),
        errorCode: 'NO_FACE_DETECTED',
        poseIndex: _poseIndex,
        totalPoses: mode == LivenessMode.enrollment ? _poses.length : 1,
      );
    }

    final imgW = math.max(1.0, observation.imageSize.width);
    final faceRatio = observation.boundingBox!.width / imgW;
    if (faceRatio < minFaceWidthRatio) {
      _stablePoseHits = 0;
      return LivenessEvaluationResult(
        step: LivenessStepState.aligningFrontal,
        instruction: 'Dekatkan wajah sedikit ke kamera.',
        remainingSeconds: remainingSeconds,
        progress: _currentProgress(),
        poseIndex: _poseIndex,
        totalPoses: mode == LivenessMode.enrollment ? _poses.length : 1,
      );
    }

    if (mode == LivenessMode.enrollment) {
      return _evaluateEnrollment(observation, remainingSeconds);
    }
    return _evaluateAttendance(observation, remainingSeconds);
  }

  LivenessEvaluationResult _evaluateAttendance(
    FaceObservation obs,
    int remainingSeconds,
  ) {
    final yaw = _normalizedYaw(obs.yawDeg ?? 0.0);
    final pitch = obs.pitchDeg ?? 0.0;

    if (passiveCaptureOnly) {
      if (_isFrontal(yaw, pitch)) {
        _stablePoseHits++;
        if (_stablePoseHits >= 3 && !_captureDispatchedForStep) {
          _captureDispatchedForStep = true;
          return LivenessEvaluationResult(
            step: LivenessStepState.readyToCapture,
            instruction: 'Menangkap sampel uji Passive MiniFASNet...',
            remainingSeconds: remainingSeconds,
            progress: 1.0,
            shouldCaptureNow: true,
            faceValid: true,
          );
        }
        return LivenessEvaluationResult(
          step: LivenessStepState.aligningFrontal,
          instruction: 'Tahan posisi wajah/sampel uji tetap stabil...',
          remainingSeconds: remainingSeconds,
          progress: (_stablePoseHits / 3).clamp(0.0, 1.0),
          faceValid: true,
        );
      }
      _stablePoseHits = 0;
      return LivenessEvaluationResult(
        step: LivenessStepState.aligningFrontal,
        instruction: 'Arahkan wajah/sampel uji lurus di dalam bingkai.',
        remainingSeconds: remainingSeconds,
        progress: 0.2,
        faceValid: true,
      );
    }

    if (!_frontalAligned) {
      if (_isFrontal(yaw, pitch)) {
        _frontalAligned = true;
      } else {
        return LivenessEvaluationResult(
          step: LivenessStepState.aligningFrontal,
          instruction: 'Hadapkan wajah lurus ke depan di dalam bingkai.',
          remainingSeconds: remainingSeconds,
          progress: _currentProgress(),
          faceValid: true,
        );
      }
    }

    if (_challengeIndex < challenges.length) {
      final activeChallenge = challenges[_challengeIndex];

      if (_awaitingRecenter) {
        if (_isFrontal(yaw, pitch)) {
          _awaitingRecenter = false;
          _challengeIndex++;
        } else {
          return LivenessEvaluationResult(
            step: LivenessStepState.recentering,
            instruction: 'Bagus! Sekarang hadapkan wajah kembali lurus ke depan.',
            remainingSeconds: remainingSeconds,
            progress: _currentProgress(),
            faceValid: true,
          );
        }
      }

      if (_challengeIndex < challenges.length) {
        final current = challenges[_challengeIndex];
        switch (current) {
          case LivenessChallengeType.turnLeft:
            if (yaw <= -challengeTurnYawDeg) {
              _awaitingRecenter = true;
              return LivenessEvaluationResult(
                step: LivenessStepState.recentering,
                instruction: 'Hadapkan wajah kembali lurus ke depan.',
                remainingSeconds: remainingSeconds,
                progress: _currentProgress(),
                faceValid: true,
              );
            }
            return LivenessEvaluationResult(
              step: LivenessStepState.performingChallenge,
              instruction: activeChallenge.instruction,
              remainingSeconds: remainingSeconds,
              progress: _currentProgress(),
              faceValid: true,
            );

          case LivenessChallengeType.turnRight:
            if (yaw >= challengeTurnYawDeg) {
              _awaitingRecenter = true;
              return LivenessEvaluationResult(
                step: LivenessStepState.recentering,
                instruction: 'Hadapkan wajah kembali lurus ke depan.',
                remainingSeconds: remainingSeconds,
                progress: _currentProgress(),
                faceValid: true,
              );
            }
            return LivenessEvaluationResult(
              step: LivenessStepState.performingChallenge,
              instruction: activeChallenge.instruction,
              remainingSeconds: remainingSeconds,
              progress: _currentProgress(),
              faceValid: true,
            );

          case LivenessChallengeType.blink:
            _trackBlink(obs);
            if (_blinkCompleted) {
              _challengeIndex++;
            } else {
              return LivenessEvaluationResult(
                step: LivenessStepState.waitingBlink,
                instruction: current.instruction,
                remainingSeconds: remainingSeconds,
                progress: _currentProgress(),
                faceValid: true,
              );
            }
        }
      }
    }

    if (!_isFrontal(yaw, pitch)) {
      return LivenessEvaluationResult(
        step: LivenessStepState.recentering,
        instruction: 'Tahan wajah lurus ke depan untuk mengambil foto...',
        remainingSeconds: remainingSeconds,
        progress: 0.95,
        faceValid: true,
      );
    }

    final shouldCapture = !_captureDispatchedForStep;
    _captureDispatchedForStep = true;

    return LivenessEvaluationResult(
      step: LivenessStepState.readyToCapture,
      instruction: 'Verifikasi berhasil! Mengambil foto...',
      remainingSeconds: remainingSeconds,
      progress: 1.0,
      shouldCaptureNow: shouldCapture,
      faceValid: true,
    );
  }

  LivenessEvaluationResult _evaluateEnrollment(
    FaceObservation obs,
    int remainingSeconds,
  ) {
    if (_poseIndex >= _poses.length) {
      return LivenessEvaluationResult(
        step: LivenessStepState.completed,
        instruction: 'Seluruh pose pendaftaran berhasil diambil.',
        remainingSeconds: remainingSeconds,
        progress: 1.0,
        poseIndex: _poses.length,
        totalPoses: _poses.length,
        faceValid: true,
      );
    }

    final pose = _poses[_poseIndex];
    final yaw = _normalizedYaw(obs.yawDeg ?? 0.0);
    final pitch = obs.pitchDeg ?? 0.0;

    if (!_blinkCompleted) {
      _trackBlink(obs);
    }

    final poseMatched = switch (pose) {
      EnrollmentPose.frontal => _isFrontal(yaw, pitch) && _blinkCompleted,
      EnrollmentPose.slightLeft =>
        yaw <= -enrollTurnMinYawDeg && yaw >= -enrollTurnMaxYawDeg,
      EnrollmentPose.slightRight =>
        yaw >= enrollTurnMinYawDeg && yaw <= enrollTurnMaxYawDeg,
      EnrollmentPose.slightUp => pitch >= enrollPitchMinDeg,
      EnrollmentPose.slightDown => pitch <= -enrollPitchMinDeg,
    };

    if (poseMatched) {
      _stablePoseHits++;
    } else {
      _stablePoseHits = 0;
    }

    if (_stablePoseHits >= 2 && !_captureDispatchedForStep) {
      _captureDispatchedForStep = true;
      return LivenessEvaluationResult(
        step: LivenessStepState.readyToCapture,
        instruction: 'Pose ${_poseIndex + 1} siap! Mengambil foto...',
        remainingSeconds: remainingSeconds,
        progress: (_poseIndex + 0.9) / _poses.length,
        shouldCaptureNow: true,
        poseIndex: _poseIndex,
        totalPoses: _poses.length,
        faceValid: true,
      );
    }

    final stepState = pose == EnrollmentPose.frontal && !_blinkCompleted
        ? LivenessStepState.waitingBlink
        : LivenessStepState.performingChallenge;

    return LivenessEvaluationResult(
      step: stepState,
      instruction: pose.instruction,
      remainingSeconds: remainingSeconds,
      progress: _currentProgress(),
      poseIndex: _poseIndex,
      totalPoses: _poses.length,
      faceValid: true,
    );
  }

  void _trackBlink(FaceObservation obs) {
    final left = obs.leftEyeOpenProb;
    final right = obs.rightEyeOpenProb;
    if (left == null || right == null) {
      return;
    }

    final bothOpen = left >= eyeOpenThreshold && right >= eyeOpenThreshold;
    final bothClosed = left <= eyeClosedThreshold && right <= eyeClosedThreshold;

    if (!_sawEyesOpenBeforeBlink) {
      if (bothOpen) {
        _sawEyesOpenBeforeBlink = true;
      }
      return;
    }

    if (!_sawEyesClosedDuringBlink) {
      if (bothClosed) {
        _sawEyesClosedDuringBlink = true;
      }
      return;
    }

    if (bothOpen) {
      _blinkCompleted = true;
    }
  }

  double _normalizedYaw(double rawYaw) => invertYaw ? -rawYaw : rawYaw;

  bool _isFrontal(double yaw, double pitch) {
    return yaw.abs() <= frontalMaxYawDeg && pitch.abs() <= frontalMaxPitchDeg;
  }

  double _currentProgress() {
    if (mode == LivenessMode.enrollment) {
      return _poseIndex / math.max(1, _poses.length);
    }
    final totalSteps = challenges.length + 1;
    final completed = (_frontalAligned ? 1 : 0) + _challengeIndex;
    return (completed / totalSteps).clamp(0.0, 0.95);
  }

  List<EnrollmentPose> _buildEnrollmentPoses(int count) {
    const all = [
      EnrollmentPose.frontal,
      EnrollmentPose.slightLeft,
      EnrollmentPose.slightRight,
      EnrollmentPose.slightUp,
      EnrollmentPose.slightDown,
    ];
    return all.take(count.clamp(3, 5)).toList(growable: false);
  }
}
