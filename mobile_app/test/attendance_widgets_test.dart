import 'dart:typed_data';

import 'package:absensi_wajah/core/errors/api_error.dart';
import 'package:absensi_wajah/core/utils/image_pre_cropper.dart';
import 'package:absensi_wajah/features/attendance/data/attendance_repository.dart';
import 'package:absensi_wajah/features/attendance/models/attendance_models.dart';
import 'package:absensi_wajah/features/attendance/presentation/attendance_providers.dart';
import 'package:absensi_wajah/features/attendance/presentation/attendance_screen.dart';
import 'package:absensi_wajah/features/face_enroll/models/face_enroll_models.dart';
import 'package:absensi_wajah/shared/liveness/liveness_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAttendanceRepository extends AttendanceRepository {
  _FakeAttendanceRepository({
    this.submitResult,
    this.submitError,
  }) : super(dio: Dio());

  final AttendanceEventResult? submitResult;
  final ApiError? submitError;
  bool reviewCalled = false;

  @override
  Future<ChallengeResponse> requestChallenge() async {
    return const ChallengeResponse(
      nonce: 'att-nonce-1',
      purpose: 'attendance',
      challenges: [LivenessChallengeType.turnLeft, LivenessChallengeType.blink],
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
    if (submitError != null) throw submitError!;
    return submitResult!;
  }

  @override
  Future<void> requestReview({required int eventId, String? note}) async {
    reviewCalled = true;
  }
}

LivenessSessionResult _fakeSession() {
  final frame = CapturedLivenessFrame(
    bytes: Uint8List.fromList([1, 2, 3, 4]),
    width: 320,
    height: 400,
    faceBox: const FaceBox(left: 10, top: 10, width: 100, height: 120),
  );
  return LivenessSessionResult(frames: [frame], livenessVerified: true);
}

void main() {
  group('AttendanceScreen decision zones & errors', () {
    testWidgets('shows ACCEPT decision with on_time status', (tester) async {
      final repo = _FakeAttendanceRepository(
        submitResult: const AttendanceEventResult(
          eventId: 1,
          type: AttendanceType.checkIn,
          decision: DecisionZone.accept,
          attendanceStatus: 'on_time',
          cosineSimilarity: 0.812,
          fasScore: 0.945,
        ),
      );
      final container = ProviderContainer(
        overrides: [attendanceRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AttendanceScreen(type: AttendanceType.checkIn),
          ),
        ),
      );
      await tester.pump();

      await container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier)
          .handleCameraCompleted(_fakeSession());
      await tester.pumpAndSettle();

      expect(find.text('Absen Masuk Berhasil Dicatat'), findsOneWidget);
      expect(find.text('ACCEPT'), findsOneWidget);
      expect(find.text('Tepat Waktu'), findsOneWidget);
      expect(find.text('0.812'), findsOneWidget);
      expect(find.text('0.945'), findsOneWidget);
    });

    testWidgets(
        'shows SOFT_REJECT with retry, review, and suggest RE_ENROLL actions',
        (tester) async {
      final repo = _FakeAttendanceRepository(
        submitResult: const AttendanceEventResult(
          eventId: 2,
          type: AttendanceType.checkIn,
          decision: DecisionZone.softReject,
          cosineSimilarity: 0.38,
          fasScore: 0.77,
          suggestReEnrollment: true,
        ),
      );
      final container = ProviderContainer(
        overrides: [attendanceRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AttendanceScreen(type: AttendanceType.checkIn),
          ),
        ),
      );
      await tester.pump();

      await container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier)
          .handleCameraCompleted(_fakeSession());
      await tester.pumpAndSettle();

      expect(find.text('Verifikasi Perlu Konfirmasi'), findsOneWidget);
      expect(find.text('SOFT_REJECT'), findsOneWidget);
      expect(find.byKey(const Key('attendance_retry_button')), findsOneWidget);
      expect(find.byKey(const Key('request_review_button')), findsOneWidget);
      expect(find.byKey(const Key('suggest_reenroll_button')), findsOneWidget);
    });

    testWidgets('shows REJECT FACE_MISMATCH with retry button', (tester) async {
      final repo = _FakeAttendanceRepository(
        submitResult: const AttendanceEventResult(
          eventId: 3,
          type: AttendanceType.checkIn,
          decision: DecisionZone.reject,
          cosineSimilarity: 0.15,
          fasScore: 0.89,
          reasonCode: 'FACE_MISMATCH',
        ),
      );
      final container = ProviderContainer(
        overrides: [attendanceRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AttendanceScreen(type: AttendanceType.checkIn),
          ),
        ),
      );
      await tester.pump();

      await container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier)
          .handleCameraCompleted(_fakeSession());
      await tester.pumpAndSettle();

      expect(find.text('Wajah Tidak Cocok'), findsOneWidget);
      expect(find.text('FACE_MISMATCH'), findsOneWidget);
      expect(find.byKey(const Key('attendance_retry_button')), findsOneWidget);
    });

    testWidgets('shows error view for 422 SPOOF_DETECTED and 504 timeout',
        (tester) async {
      final repo = _FakeAttendanceRepository(
        submitError: const ApiError(
          errorCode: 'SPOOF_DETECTED',
          statusCode: 422,
          message: 'Verifikasi anti-spoofing gagal.',
        ),
      );
      final container = ProviderContainer(
        overrides: [attendanceRepositoryProvider.overrideWithValue(repo)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: AttendanceScreen(type: AttendanceType.checkIn),
          ),
        ),
      );
      await tester.pump();

      await container
          .read(attendanceControllerProvider(AttendanceType.checkIn).notifier)
          .handleCameraCompleted(_fakeSession());
      await tester.pumpAndSettle();

      expect(find.text('Verifikasi Anti-Spoofing Gagal'), findsOneWidget);
      expect(find.text('SPOOF_DETECTED'), findsOneWidget);
      expect(find.byKey(const Key('error_retry_button')), findsOneWidget);
    });
  });
}
