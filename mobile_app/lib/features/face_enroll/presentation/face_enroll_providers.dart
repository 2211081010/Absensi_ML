import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/dio_client.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/security/auth_session_provider.dart';
import '../../../shared/liveness/liveness_models.dart';
import '../../auth/presentation/auth_providers.dart';
import '../data/face_enroll_repository.dart';
import '../models/face_enroll_models.dart';

final faceEnrollRepositoryProvider = Provider<FaceEnrollRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return FaceEnrollRepository(dio: dioClient.raw);
});

enum FaceEnrollStep {
  intro,
  loadingChallenge,
  camera,
  submitting,
  success,
  error,
}

class FaceEnrollState {
  const FaceEnrollState({
    required this.mode,
    this.step = FaceEnrollStep.intro,
    this.challenge,
    this.result,
    this.error,
    this.password,
  });

  final EnrollMode mode;
  final FaceEnrollStep step;
  final ChallengeResponse? challenge;
  final FaceEnrollResult? result;
  final ApiError? error;
  final String? password;

  bool get needsPasswordAgain => error?.errorCode == 'INVALID_PASSWORD';

  bool get isAlreadyEnrolled => error?.errorCode == 'ALREADY_ENROLLED';

  FaceEnrollState copyWith({
    EnrollMode? mode,
    FaceEnrollStep? step,
    ChallengeResponse? challenge,
    FaceEnrollResult? result,
    ApiError? error,
    String? password,
    bool clearError = false,
    bool clearChallenge = false,
    bool clearPassword = false,
  }) {
    return FaceEnrollState(
      mode: mode ?? this.mode,
      step: step ?? this.step,
      challenge: clearChallenge ? null : (challenge ?? this.challenge),
      result: result ?? this.result,
      error: clearError ? null : (error ?? this.error),
      password: clearPassword ? null : (password ?? this.password),
    );
  }
}

class FaceEnrollController extends StateNotifier<FaceEnrollState> {
  FaceEnrollController(this._ref, EnrollMode initialMode)
      : super(FaceEnrollState(mode: initialMode));

  final Ref _ref;

  Future<void> startCamera({String? password}) async {
    if (state.mode == EnrollMode.reEnroll) {
      final pwd = password ?? state.password ?? '';
      if (pwd.isEmpty) {
        state = state.copyWith(
          step: FaceEnrollStep.intro,
          error: const ApiError(
            errorCode: 'INVALID_PASSWORD',
            statusCode: 422,
            message: 'Masukkan kata sandi akun untuk melanjutkan RE_ENROLL.',
          ),
        );
        return;
      }
      state = state.copyWith(
        step: FaceEnrollStep.loadingChallenge,
        password: pwd,
        clearError: true,
        clearChallenge: true,
      );
    } else {
      state = state.copyWith(
        step: FaceEnrollStep.loadingChallenge,
        clearError: true,
        clearChallenge: true,
        clearPassword: true,
      );
    }

    try {
      final challenge =
          await _ref.read(faceEnrollRepositoryProvider).requestChallenge(
                purpose: 'enroll',
              );
      state = state.copyWith(
        step: FaceEnrollStep.camera,
        challenge: challenge,
        clearError: true,
      );
    } on ApiError catch (e) {
      if (e.isUnauthorized) {
        await _ref.read(authSessionProvider.notifier).clear();
      }
      state = state.copyWith(
        step: FaceEnrollStep.error,
        error: e,
        clearChallenge: true,
      );
    } catch (_) {
      state = state.copyWith(
        step: FaceEnrollStep.error,
        error: const ApiError(
          errorCode: 'UNKNOWN_ERROR',
          message: 'Gagal menyiapkan sesi kamera. Silakan coba lagi.',
        ),
        clearChallenge: true,
      );
    }
  }

  Future<void> handleCameraCompleted(LivenessSessionResult session) async {
    if (!session.livenessVerified) {
      state = state.copyWith(
        step: FaceEnrollStep.error,
        error: const ApiError(
          errorCode: 'LIVENESS_FAILED',
          statusCode: 422,
          message:
              'Verifikasi gerakan wajah/kedipan mata gagal. Silakan ulangi.',
        ),
        clearChallenge: true,
      );
      return;
    }

    if (session.frames.length < 3) {
      state = state.copyWith(
        step: FaceEnrollStep.error,
        error: const ApiError(
          errorCode: 'LOW_FACE_QUALITY',
          statusCode: 422,
          message:
              'Minimal 3 pose wajah diperlukan untuk pendaftaran. Silakan ulangi.',
        ),
        clearChallenge: true,
      );
      return;
    }

    final challenge = state.challenge;
    if (challenge == null || challenge.nonce.isEmpty) {
      state = state.copyWith(
        step: FaceEnrollStep.error,
        error: const ApiError(
          errorCode: 'NONCE_REPLAY_OR_EXPIRED',
          statusCode: 409,
          message: 'Sesi verifikasi tidak ditemukan atau sudah kedaluwarsa.',
        ),
        clearChallenge: true,
      );
      return;
    }

    state = state.copyWith(step: FaceEnrollStep.submitting, clearError: true);

    final config = _ref.read(appConfigProvider);
    final testLabel =
        config.isTestModeUnlocked ? config.selectedTestLabel : null;

    try {
      final result =
          await _ref.read(faceEnrollRepositoryProvider).submitEnrollment(
                mode: state.mode,
                nonce: challenge.nonce,
                livenessVerified: session.livenessVerified,
                photos: session.frames.map((f) => f.bytes).toList(growable: false),
                password: state.password,
                testLabel: testLabel,
              );

      _ref.invalidate(meStatusProvider);
      state = FaceEnrollState(
        mode: state.mode,
        step: FaceEnrollStep.success,
        result: result,
      );
    } on ApiError catch (e) {
      if (e.isUnauthorized) {
        await _ref.read(authSessionProvider.notifier).clear();
      }
      state = state.copyWith(
        step: FaceEnrollStep.error,
        error: e,
        clearChallenge: true,
        clearPassword: e.errorCode == 'INVALID_PASSWORD',
      );
    } catch (_) {
      state = state.copyWith(
        step: FaceEnrollStep.error,
        error: const ApiError(
          errorCode: 'UNKNOWN_ERROR',
          message: 'Gagal mengirim data pendaftaran wajah. Silakan coba lagi.',
        ),
        clearChallenge: true,
      );
    }
  }

  void returnToIntro({bool switchToReEnroll = false}) {
    state = FaceEnrollState(
      mode: switchToReEnroll ? EnrollMode.reEnroll : state.mode,
      step: FaceEnrollStep.intro,
    );
  }
}

final faceEnrollControllerProvider = StateNotifierProvider.autoDispose
    .family<FaceEnrollController, FaceEnrollState, EnrollMode>(
  (ref, mode) => FaceEnrollController(ref, mode),
);
