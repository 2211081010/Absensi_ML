import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../core/config/app_config.dart';
import '../../core/utils/image_pre_cropper.dart';
import 'liveness_evaluator.dart';
import 'liveness_models.dart';
import 'mlkit_face_detector_adapter.dart';

class LivenessControllerState {
  const LivenessControllerState({
    required this.evaluation,
    this.isCameraReady = false,
    this.capturedFrames = const [],
    this.fatalError,
  });

  final LivenessEvaluationResult evaluation;
  final bool isCameraReady;
  final List<CapturedLivenessFrame> capturedFrames;
  final String? fatalError;

  LivenessControllerState copyWith({
    LivenessEvaluationResult? evaluation,
    bool? isCameraReady,
    List<CapturedLivenessFrame>? capturedFrames,
    String? fatalError,
    bool clearFatalError = false,
  }) {
    return LivenessControllerState(
      evaluation: evaluation ?? this.evaluation,
      isCameraReady: isCameraReady ?? this.isCameraReady,
      capturedFrames: capturedFrames ?? this.capturedFrames,
      fatalError: clearFatalError ? null : (fatalError ?? this.fatalError),
    );
  }
}

class LivenessCameraController extends ChangeNotifier {
  LivenessCameraController({
    required this.mode,
    List<LivenessChallengeType> challenges = const [
      LivenessChallengeType.turnLeft,
      LivenessChallengeType.blink,
    ],
    int targetPoseCount = 3,
    this.passiveCaptureOnly = false,
    this.onCompleted,
    MlKitFaceDetectorAdapter? faceDetector,
  })  : _faceDetector = faceDetector ?? MlKitFaceDetectorAdapter(),
        _evaluator = LivenessEvaluator(
          mode: mode,
          challenges: challenges,
          targetPoseCount: targetPoseCount,
          passiveCaptureOnly: passiveCaptureOnly,
        ),
        _state = LivenessControllerState(
          evaluation: LivenessEvaluationResult(
            step: LivenessStepState.initializing,
            instruction: 'Menyiapkan kamera depan...',
            remainingSeconds: 15,
            progress: 0,
            totalPoses: mode == LivenessMode.enrollment
                ? targetPoseCount.clamp(3, 5)
                : 1,
          ),
        );

  final LivenessMode mode;
  final bool passiveCaptureOnly;
  final ValueChanged<LivenessSessionResult>? onCompleted;
  final MlKitFaceDetectorAdapter _faceDetector;
  final LivenessEvaluator _evaluator;

  /// Throttling 50ms => maksimum ~20 FPS (dalam target 15-24 FPS).
  static const Duration frameThrottle = Duration(milliseconds: 50);

  CameraController? _cameraController;
  CameraDescription? _cameraDescription;
  Timer? _countdownTimer;
  Timer? _operationTimeoutTimer;

  DateTime _lastProcessedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _isProcessingFrame = false;
  bool _isCapturing = false;
  bool _isDisposed = false;

  LivenessControllerState _state;
  LivenessControllerState get state => _state;
  CameraController? get cameraController => _cameraController;

  Future<T> _runWithCancellableTimeout<T>(
    Future<T> Function() action,
    Duration timeout,
  ) {
    final completer = Completer<T>();
    _operationTimeoutTimer?.cancel();
    _operationTimeoutTimer = Timer(timeout, () {
      if (!completer.isCompleted && !_isDisposed) {
        completer.completeError(TimeoutException('Operation timed out', timeout));
      }
    });

    action().then((value) {
      _operationTimeoutTimer?.cancel();
      if (!completer.isCompleted) {
        completer.complete(value);
      }
    }, onError: (Object error, StackTrace stackTrace) {
      _operationTimeoutTimer?.cancel();
      if (!completer.isCompleted) {
        completer.completeError(error, stackTrace);
      }
    });

    return completer.future;
  }

  Future<void> initialize() async {
    try {
      final cameras = await _runWithCancellableTimeout(
        availableCameras,
        AppConfig.cameraInitTimeout,
      );
      if (_isDisposed) return;
      if (cameras.isEmpty) {
        _setFatalError('Kamera tidak ditemukan pada perangkat.');
        return;
      }

      _cameraDescription = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final imageFormat = defaultTargetPlatform == TargetPlatform.iOS
          ? ImageFormatGroup.bgra8888
          : ImageFormatGroup.nv21;

      final controller = CameraController(
        _cameraDescription!,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: imageFormat,
      );

      await _runWithCancellableTimeout(
        controller.initialize,
        AppConfig.cameraInitTimeout,
      );
      if (_isDisposed) {
        await controller.dispose();
        return;
      }

      _cameraController = controller;
      await startSession();
    } on TimeoutException {
      _setFatalError(
        'Waktu inisialisasi kamera habis. Silakan tekan Ulangi untuk mencoba lagi.',
      );
    } on CameraException catch (e) {
      _setFatalError(
        e.description ?? 'Izin kamera ditolak atau gagal membuka kamera.',
      );
    } catch (_) {
      _setFatalError('Terjadi kesalahan saat menginisialisasi kamera.');
    }
  }

  Future<void> startSession() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isDisposed) {
      return;
    }

    _evaluator.reset();
    _state = LivenessControllerState(
      isCameraReady: true,
      capturedFrames: const [],
      evaluation: LivenessEvaluationResult(
        step: LivenessStepState.aligningFrontal,
        instruction: 'Hadapkan wajah lurus ke depan di dalam bingkai.',
        remainingSeconds: 15,
        progress: 0,
        totalPoses: _evaluator.mode == LivenessMode.enrollment
            ? _evaluator.targetPoseCount
            : 1,
      ),
    );
    notifyListeners();

    _startCountdownTimer();

    if (!controller.value.isStreamingImages) {
      await controller.startImageStream(_onCameraImage);
    }
  }

  Future<void> retry() => startSession();

  void _startCountdownTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed || _isCapturing || _evaluator.isCompleted) return;
      final res = _evaluator.evaluate(
        const FaceObservation(faceCount: 0, imageSize: Size(1, 1)),
      );
      if (res.step == LivenessStepState.failed) {
        _stopStreamSafely();
        _countdownTimer?.cancel();
        _state = _state.copyWith(evaluation: res);
        notifyListeners();
      } else if (res.remainingSeconds != _state.evaluation.remainingSeconds) {
        _state = _state.copyWith(
          evaluation: LivenessEvaluationResult(
            step: _state.evaluation.step,
            instruction: _state.evaluation.instruction,
            remainingSeconds: res.remainingSeconds,
            progress: _state.evaluation.progress,
            errorCode: _state.evaluation.errorCode,
            poseIndex: _state.evaluation.poseIndex,
            totalPoses: _state.evaluation.totalPoses,
            faceValid: _state.evaluation.faceValid,
          ),
        );
        notifyListeners();
      }
    });
  }

  Future<void> _onCameraImage(CameraImage image) async {
    if (_isDisposed ||
        _isProcessingFrame ||
        _isCapturing ||
        _evaluator.isCompleted) {
      return;
    }

    final now = DateTime.now();
    if (now.difference(_lastProcessedAt) < frameThrottle) {
      return;
    }

    _isProcessingFrame = true;
    _lastProcessedAt = now;

    try {
      final camera = _cameraDescription;
      final controller = _cameraController;
      if (camera == null || controller == null) return;

      final observation = await _faceDetector.detectFromCameraImage(
        image: image,
        camera: camera,
        deviceOrientation: controller.value.deviceOrientation,
      );
      if (observation == null || _isDisposed || _isCapturing) return;

      final result = _evaluator.evaluate(observation, now: DateTime.now());
      _state = _state.copyWith(evaluation: result);
      notifyListeners();

      if (result.step == LivenessStepState.failed) {
        _countdownTimer?.cancel();
        await _stopStreamSafely();
        return;
      }

      if (result.shouldCaptureNow) {
        await _captureAndPreCropFrame(observation);
      }
    } finally {
      _isProcessingFrame = false;
    }
  }

  Future<void> _captureAndPreCropFrame(FaceObservation streamObservation) async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized || _isDisposed) {
      return;
    }

    _isCapturing = true;
    _state = _state.copyWith(
      evaluation: LivenessEvaluationResult(
        step: LivenessStepState.capturing,
        instruction: 'Mengambil & memproses foto wajah...',
        remainingSeconds: _state.evaluation.remainingSeconds,
        progress: _state.evaluation.progress,
        poseIndex: _state.evaluation.poseIndex,
        totalPoses: _state.evaluation.totalPoses,
        faceValid: true,
      ),
    );
    notifyListeners();

    XFile? taken;
    try {
      await _stopStreamSafely();
      final capturedFile = await _runWithCancellableTimeout(
        controller.takePicture,
        AppConfig.cameraCaptureTimeout,
      );
      taken = capturedFile;
      final rawBytes = await _runWithCancellableTimeout(
        capturedFile.readAsBytes,
        AppConfig.cameraCaptureTimeout,
      );

      final fileObs = await _runWithCancellableTimeout(
        () => _faceDetector.detectFromFilePath(
          capturedFile.path,
          fallbackImageSize: streamObservation.imageSize,
        ),
        AppConfig.cameraCaptureTimeout,
      );

      final box = fileObs.boundingBox ?? streamObservation.boundingBox;
      if (box == null || fileObs.faceCount > 1) {
        // Jika foto capture gagal/lebih dari 1 wajah, izinkan lanjut streaming ulang.
        _isCapturing = false;
        if (fileObs.faceCount > 1) {
          _state = _state.copyWith(
            evaluation: LivenessEvaluationResult(
              step: LivenessStepState.aligningFrontal,
              instruction: 'Terdeteksi lebih dari 1 wajah saat capture. Ulangi.',
              remainingSeconds: _state.evaluation.remainingSeconds,
              progress: _state.evaluation.progress,
              errorCode: 'MULTIPLE_FACES',
              poseIndex: _state.evaluation.poseIndex,
              totalPoses: _state.evaluation.totalPoses,
            ),
          );
        }
        await controller.startImageStream(_onCameraImage);
        notifyListeners();
        return;
      }

      final preCropped = ImagePreCropper.processBytes(
        imageBytes: rawBytes,
        faceBox: box,
        marginRatio: 0.50,
      );

      final capturedFrame = CapturedLivenessFrame(
        bytes: preCropped.bytes,
        width: preCropped.width,
        height: preCropped.height,
        faceBox: box,
        yawDeg: fileObs.yawDeg ?? streamObservation.yawDeg,
        pitchDeg: fileObs.pitchDeg ?? streamObservation.pitchDeg,
      );

      final updatedFrames = [..._state.capturedFrames, capturedFrame];
      _evaluator.markCaptureCompleted(now: DateTime.now());

      if (_evaluator.isCompleted) {
        _countdownTimer?.cancel();
        _state = _state.copyWith(
          capturedFrames: updatedFrames,
          evaluation: LivenessEvaluationResult(
            step: LivenessStepState.completed,
            instruction: 'Verifikasi wajah selesai!',
            remainingSeconds: _state.evaluation.remainingSeconds,
            progress: 1.0,
            poseIndex: updatedFrames.length,
            totalPoses: updatedFrames.length,
            faceValid: true,
          ),
        );
        notifyListeners();

        onCompleted?.call(
          LivenessSessionResult(
            frames: updatedFrames,
            livenessVerified: !passiveCaptureOnly,
          ),
        );
      } else {
        _state = _state.copyWith(
          capturedFrames: updatedFrames,
          evaluation: LivenessEvaluationResult(
            step: LivenessStepState.performingChallenge,
            instruction:
                'Pose ${updatedFrames.length} tersimpan. Lanjut ke pose berikutnya...',
            remainingSeconds: 15,
            progress: updatedFrames.length / _evaluator.targetPoseCount,
            poseIndex: updatedFrames.length,
            totalPoses: _evaluator.targetPoseCount,
            faceValid: true,
          ),
        );
        notifyListeners();
        await controller.startImageStream(_onCameraImage);
      }
    } on TimeoutException {
      _setFatalError(
        'Waktu pengambilan foto wajah habis. Silakan tekan Ulangi untuk mencoba lagi.',
      );
    } catch (_) {
      _setFatalError('Gagal mengambil foto wajah. Silakan coba kembali.');
    } finally {
      _isCapturing = false;
      if (taken != null) {
        try {
          final file = File(taken.path);
          if (await file.exists()) {
            await file.delete();
          }
        } catch (_) {}
      }
    }
  }

  Future<void> _stopStreamSafely() async {
    final controller = _cameraController;
    if (controller != null && controller.value.isStreamingImages) {
      try {
        await controller.stopImageStream();
      } catch (_) {}
    }
  }

  void _setFatalError(String message) {
    _countdownTimer?.cancel();
    _state = _state.copyWith(
      fatalError: message,
      evaluation: LivenessEvaluationResult(
        step: LivenessStepState.failed,
        instruction: message,
        remainingSeconds: 0,
        progress: 0,
        errorCode: 'LIVENESS_FAILED',
      ),
    );
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    _countdownTimer?.cancel();
    _operationTimeoutTimer?.cancel();
    final controller = _cameraController;
    _cameraController = null;
    if (controller != null) {
      if (controller.value.isStreamingImages) {
        controller.stopImageStream().whenComplete(controller.dispose);
      } else {
        controller.dispose();
      }
    }
    _faceDetector.dispose();
    super.dispose();
  }
}
