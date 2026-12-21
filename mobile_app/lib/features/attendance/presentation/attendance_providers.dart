import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/dio_client.dart';
import '../../../core/config/app_config.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/security/auth_session_provider.dart';
import '../../../shared/liveness/liveness_models.dart';
import '../../auth/presentation/auth_providers.dart';
import '../../face_enroll/models/face_enroll_models.dart';
import '../data/attendance_repository.dart';
import '../models/attendance_models.dart';

final attendanceRepositoryProvider = Provider<AttendanceRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return AttendanceRepository(dio: dioClient.raw);
});

enum AttendanceStep {
  loadingChallenge,
  camera,
  submitting,
  result,
  error,
}

class AttendanceState {
  const AttendanceState({
    required this.type,
    this.step = AttendanceStep.loadingChallenge,
    this.challenge,
    this.result,
    this.error,
    this.isSubmittingReview = false,
    this.reviewSubmitted = false,
    this.reviewError,
  });

  final AttendanceType type;
  final AttendanceStep step;
  final ChallengeResponse? challenge;
  final AttendanceEventResult? result;
  final ApiError? error;
  final bool isSubmittingReview;
  final bool reviewSubmitted;
  final String? reviewError;

  bool get needsReEnroll =>
      error?.errorCode == 'TEMPLATE_VERSION_MISMATCH' ||
      result?.suggestReEnrollment == true;

  AttendanceState copyWith({
    AttendanceStep? step,
    ChallengeResponse? challenge,
    AttendanceEventResult? result,
    ApiError? error,
    bool? isSubmittingReview,
    bool? reviewSubmitted,
    String? reviewError,
    bool clearError = false,
    bool clearChallenge = false,
    bool clearReviewError = false,
  }) {
    return AttendanceState(
      type: type,
      step: step ?? this.step,
      challenge: clearChallenge ? null : (challenge ?? this.challenge),
      result: result ?? this.result,
      error: clearError ? null : (error ?? this.error),
      isSubmittingReview: isSubmittingReview ?? this.isSubmittingReview,
      reviewSubmitted: reviewSubmitted ?? this.reviewSubmitted,
      reviewError: clearReviewError ? null : (reviewError ?? this.reviewError),
    );
  }
}

class AttendanceController extends StateNotifier<AttendanceState> {
  AttendanceController(this._ref, AttendanceType type)
      : super(AttendanceState(type: type)) {
    startSession();
  }

  final Ref _ref;

  Future<void> startSession() async {
    state = AttendanceState(
      type: state.type,
      step: AttendanceStep.loadingChallenge,
    );

    try {
      final challenge =
          await _ref.read(attendanceRepositoryProvider).requestChallenge();
      state = state.copyWith(
        step: AttendanceStep.camera,
        challenge: challenge,
        clearError: true,
      );
    } on ApiError catch (e) {
      if (e.isUnauthorized) {
        await _ref.read(authSessionProvider.notifier).clear();
      }
      state = state.copyWith(
        step: AttendanceStep.error,
        error: e,
        clearChallenge: true,
      );
    } catch (_) {
      state = state.copyWith(
        step: AttendanceStep.error,
        error: const ApiError(
          errorCode: 'UNKNOWN_ERROR',
          message: 'Gagal menyiapkan sesi kamera absensi. Silakan coba lagi.',
        ),
        clearChallenge: true,
      );
    }
  }

  Future<void> handleCameraCompleted(LivenessSessionResult session) async {
    final config = _ref.read(appConfigProvider);
    final isProbe = config.isEvaluationProbeActive;
    final allowPassiveBypass = config.isPassiveFasBypassActive;

    if ((!session.livenessVerified && !allowPassiveBypass) ||
        session.frames.isEmpty) {
      state = state.copyWith(
        step: AttendanceStep.error,
        error: const ApiError(
          errorCode: 'LIVENESS_FAILED',
          statusCode: 422,
          message: 'Verifikasi gerakan wajah/kedipan mata gagal. Silakan ulangi.',
        ),
        clearChallenge: true,
      );
      return;
    }

    final challenge = state.challenge;
    if (challenge == null || challenge.nonce.isEmpty) {
      state = state.copyWith(
        step: AttendanceStep.error,
        error: const ApiError(
          errorCode: 'NONCE_REPLAY_OR_EXPIRED',
          statusCode: 409,
          message: 'Sesi verifikasi tidak ditemukan atau sudah kedaluwarsa.',
        ),
        clearChallenge: true,
      );
      return;
    }

    state = state.copyWith(step: AttendanceStep.submitting, clearError: true);

    final primary = session.primaryFrame;
    final testLabel =
        config.isTestModeUnlocked ? config.selectedTestLabel : null;

    try {
      final result =
          await _ref.read(attendanceRepositoryProvider).submitAttendance(
                type: state.type,
                nonce: challenge.nonce,
                livenessVerified: session.livenessVerified,
                photoBytes: primary.bytes,
                capturedAt: DateTime.now(),
                yawDeg: primary.yawDeg,
                pitchDeg: primary.pitchDeg,
                testLabel: testLabel,
                evaluationOnly: isProbe,
              );

      if (!isProbe) {
        _ref.invalidate(meStatusProvider);
      }
      state = AttendanceState(
        type: state.type,
        step: AttendanceStep.result,
        result: result,
        reviewSubmitted: result.reviewRequestedAt != null,
      );
    } on ApiError catch (e) {
      if (e.isUnauthorized) {
        await _ref.read(authSessionProvider.notifier).clear();
      }
      state = state.copyWith(
        step: AttendanceStep.error,
        error: e,
        clearChallenge: true,
      );
    } catch (_) {
      state = state.copyWith(
        step: AttendanceStep.error,
        error: const ApiError(
          errorCode: 'UNKNOWN_ERROR',
          message: 'Gagal mengirim absensi. Silakan coba lagi.',
        ),
        clearChallenge: true,
      );
    }
  }

  /// Mencatat kegagalan Active Liveness on-device (timeout 15 dtk) ke log evaluasi server pada Mode Probe Uji.
  Future<void> reportLivenessTimeoutFailure() async {
    final config = _ref.read(appConfigProvider);
    if (!config.isEvaluationProbeActive) return;

    final challenge = state.challenge;
    if (challenge == null || challenge.nonce.isEmpty) {
      state = state.copyWith(
        step: AttendanceStep.error,
        error: const ApiError(
          errorCode: 'LIVENESS_FAILED',
          statusCode: 422,
          message: 'Verifikasi active liveness gagal (timeout).',
        ),
        clearChallenge: true,
      );
      return;
    }

    state = state.copyWith(step: AttendanceStep.submitting, clearError: true);

    try {
      await _ref.read(attendanceRepositoryProvider).submitAttendance(
            type: state.type,
            nonce: challenge.nonce,
            livenessVerified: false,
            photoBytes: null,
            capturedAt: DateTime.now(),
            testLabel: config.selectedTestLabel,
            evaluationOnly: true,
          );
    } on ApiError catch (e) {
      state = state.copyWith(
        step: AttendanceStep.error,
        error: e,
        clearChallenge: true,
      );
    } catch (_) {
      state = state.copyWith(
        step: AttendanceStep.error,
        error: const ApiError(
          errorCode: 'LIVENESS_FAILED',
          statusCode: 422,
          message: 'Gagal mencatat percobaan liveness ke server.',
        ),
        clearChallenge: true,
      );
    }
  }

  Future<bool> submitReviewRequest({String? note}) async {
    final eventId = state.result?.eventId;
    if (eventId == null || eventId == 0 || state.reviewSubmitted) {
      return false;
    }

    state = state.copyWith(
      isSubmittingReview: true,
      clearReviewError: true,
    );

    try {
      await _ref.read(attendanceRepositoryProvider).requestReview(
            eventId: eventId,
            note: note,
          );
      _ref.invalidate(meStatusProvider);
      state = state.copyWith(
        isSubmittingReview: false,
        reviewSubmitted: true,
      );
      return true;
    } on ApiError catch (e) {
      state = state.copyWith(
        isSubmittingReview: false,
        reviewError: e.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmittingReview: false,
        reviewError: 'Gagal mengajukan review Admin.',
      );
      return false;
    }
  }
}

final attendanceControllerProvider = StateNotifierProvider.autoDispose
    .family<AttendanceController, AttendanceState, AttendanceType>(
  (ref, type) => AttendanceController(ref, type),
);
