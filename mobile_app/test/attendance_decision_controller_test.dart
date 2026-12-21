import 'dart:async';
import 'dart:typed_data';

import 'package:absensi_wajah/core/config/app_config.dart';
import 'package:absensi_wajah/core/errors/api_error.dart';
import 'package:absensi_wajah/core/security/secure_storage_service.dart';
import 'package:absensi_wajah/core/utils/image_pre_cropper.dart';
import 'package:absensi_wajah/features/attendance/data/attendance_repository.dart';
import 'package:absensi_wajah/features/attendance/models/attendance_models.dart';
import 'package:absensi_wajah/features/attendance/presentation/attendance_providers.dart';
import 'package:absensi_wajah/features/face_enroll/models/face_enroll_models.dart';
import 'package:absensi_wajah/shared/liveness/liveness_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers/in_memory_storage.dart';

class _FakeRepo extends AttendanceRepository {
  _FakeRepo({this.result}) : super(dio: Dio());

  final AttendanceEventResult? result;
  int challengeCalls = 0;
  int reviewCalls = 0;
  String? lastReviewNote;
  bool lastEvaluationOnly = false;
  bool? lastLivenessVerified;
  String? lastTestLabel;

  @override
  Future<ChallengeResponse> requestChallenge() async {
    challengeCalls++;
    return ChallengeResponse(
      nonce: 'nonce-$challengeCalls',
      purpose: 'attendance',
      challenges: const [
        LivenessChallengeType.turnLeft,
        LivenessChallengeType.blink,
      ],
    );
  }

  @override
  Future<AttendanceEventResult> submitAttendance({
    required AttendanceType type,
    required String nonce,
    required bool livenessVerified,
    Uint8List? photoBytes,
    required DateTime capturedAt,
    double? yawDeg,
    double? pitchDeg,
    String? testLabel,
    bool evaluationOnly = false,
  }) async {
    lastEvaluationOnly = evaluationOnly;
    lastLivenessVerified = livenessVerified;
    lastTestLabel = testLabel;
    return result!;
  }

  @override
  Future<void> requestReview({required int eventId, String? note}) async {
    reviewCalls++;
    lastReviewNote = note;
  }
}

LivenessSessionResult _session({required bool verified}) {
  final frame = CapturedLivenessFrame(
    bytes: Uint8List.fromList([1, 2, 3]),
    width: 320,
    height: 400,
    faceBox: const FaceBox(left: 0, top: 0, width: 100, height: 120),
  );
  return LivenessSessionResult(frames: [frame], livenessVerified: verified);
}

void main() {
  group('AttendanceController decision handler', () {
    test('rejects unverified liveness locally before upload', () async {
      final repo = _FakeRepo();
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          attendanceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier);
      await notifier.startSession();
      await notifier.handleCameraCompleted(_session(verified: false));

      final state =
          container.read(attendanceControllerProvider(AttendanceType.checkIn));
      expect(state.step, AttendanceStep.error);
      expect(state.error?.errorCode, 'LIVENESS_FAILED');
    });

    test('handles SOFT_REJECT and submits review once', () async {
      final repo = _FakeRepo(
        result: const AttendanceEventResult(
          eventId: 55,
          type: AttendanceType.checkIn,
          decision: DecisionZone.softReject,
          cosineSimilarity: 0.36,
          fasScore: 0.78,
          suggestReEnrollment: true,
        ),
      );
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          attendanceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier);
      await notifier.startSession();
      await notifier.handleCameraCompleted(_session(verified: true));

      final stateAfterSubmit =
          container.read(attendanceControllerProvider(AttendanceType.checkIn));
      expect(stateAfterSubmit.step, AttendanceStep.result);
      expect(stateAfterSubmit.result?.decision, DecisionZone.softReject);
      expect(stateAfterSubmit.needsReEnroll, isTrue);

      final ok1 = await notifier.submitReviewRequest(note: 'Ruangan agak gelap');
      final ok2 = await notifier.submitReviewRequest(note: 'Duplikat');
      expect(ok1, isTrue);
      expect(ok2, isFalse);
      expect(repo.reviewCalls, 1);
      expect(repo.lastReviewNote, 'Ruangan agak gelap');
    });

    test('requests fresh nonce on retry after REJECT', () async {
      final repo = _FakeRepo(
        result: const AttendanceEventResult(
          eventId: 56,
          type: AttendanceType.checkIn,
          decision: DecisionZone.reject,
          reasonCode: 'FACE_MISMATCH',
        ),
      );
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          attendanceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier);
      await notifier.startSession();
      final firstNonce = container
          .read(attendanceControllerProvider(AttendanceType.checkIn))
          .challenge
          ?.nonce;

      await notifier.handleCameraCompleted(_session(verified: true));
      await notifier.startSession();
      final secondNonce = container
          .read(attendanceControllerProvider(AttendanceType.checkIn))
          .challenge
          ?.nonce;

      expect(firstNonce, isNotNull);
      expect(secondNonce, isNotNull);
      expect(secondNonce, isNot(equals(firstNonce)));
    });

    test('passes evaluationOnly and allows passive FAS bypass in test probe mode',
        () async {
      final repo = _FakeRepo(
        result: const AttendanceEventResult(
          eventId: 0,
          type: AttendanceType.checkIn,
          decision: DecisionZone.accept,
          cosineSimilarity: 0.79,
          fasScore: 0.91,
        ),
      );
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      final container = ProviderContainer(
        overrides: [
          secureStorageProvider.overrideWithValue(storage),
          attendanceRepositoryProvider.overrideWithValue(repo),
        ],
      );
      addTearDown(container.dispose);

      final cfg = container.read(appConfigProvider.notifier);
      await cfg.setTestModeUnlocked(true);
      cfg.setSelectedTestLabel('spoof_photo');
      cfg.setEvaluationProbeOnly(true);
      cfg.setBypassActiveLivenessForFasTest(true);

      final notifier = container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier);
      await notifier.startSession();
      await notifier.handleCameraCompleted(_session(verified: false));

      expect(repo.lastEvaluationOnly, isTrue);
      expect(repo.lastLivenessVerified, isFalse);
      expect(repo.lastTestLabel, 'spoof_photo');
    });

    test(
        'AttendanceRepository times out stuck verification cleanly with 504 SERVICE_TIMEOUT',
        () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            // Simulasi server/tunnel menggantung (tidak pernah memanggil handler.resolve)
            Completer<void>();
          },
        ),
      );

      final repo = AttendanceRepository(
        dio: dio,
        challengeTimeout: const Duration(milliseconds: 60),
        verificationTimeout: const Duration(milliseconds: 60),
      );

      await expectLater(
        () => repo.submitAttendance(
          type: AttendanceType.checkIn,
          nonce: 'nonce-timeout',
          livenessVerified: true,
          photoBytes: Uint8List.fromList([1, 2, 3]),
          capturedAt: DateTime(2026, 12, 22, 8, 0),
        ),
        throwsA(
          isA<ApiError>()
              .having((e) => e.errorCode, 'errorCode', 'SERVICE_TIMEOUT')
              .having((e) => e.statusCode, 'statusCode', 504),
        ),
      );
    });
  });
}
