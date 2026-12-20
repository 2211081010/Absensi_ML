import 'dart:typed_data';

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
    required Uint8List photoBytes,
    required DateTime capturedAt,
    double? yawDeg,
    double? pitchDeg,
    String? testLabel,
  }) async {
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
  });
}
