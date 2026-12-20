import 'dart:typed_data';

import 'package:absensi_wajah/core/errors/api_error.dart';
import 'package:absensi_wajah/core/utils/image_pre_cropper.dart';
import 'package:absensi_wajah/features/face_enroll/data/face_enroll_repository.dart';
import 'package:absensi_wajah/features/face_enroll/models/face_enroll_models.dart';
import 'package:absensi_wajah/features/face_enroll/presentation/face_enroll_providers.dart';
import 'package:absensi_wajah/features/face_enroll/presentation/face_enroll_screen.dart';
import 'package:absensi_wajah/shared/liveness/liveness_models.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeFaceEnrollRepository extends FaceEnrollRepository {
  _FakeFaceEnrollRepository({
    this.submitError,
  }) : super(dio: Dio());

  final ApiError? submitError;

  @override
  Future<ChallengeResponse> requestChallenge({
    String purpose = 'enroll',
  }) async {
    return const ChallengeResponse(
      nonce: 'nonce-123',
      purpose: 'enroll',
      challenges: [LivenessChallengeType.turnLeft, LivenessChallengeType.blink],
    );
  }

  @override
  Future<FaceEnrollResult> submitEnrollment({
    required EnrollMode mode,
    required String nonce,
    required bool livenessVerified,
    required List<Uint8List> photos,
    String? password,
    String? testLabel,
  }) async {
    if (submitError != null) throw submitError!;
    return FaceEnrollResult(
      templateId: 10,
      faceStatus: 'approved',
      modelVersion: 'buffalo_l',
      enrollMode: mode.apiValue,
      enrollCount: photos.length,
    );
  }
}

LivenessSessionResult _fakeSession() {
  final frame = CapturedLivenessFrame(
    bytes: Uint8List.fromList([1, 2, 3, 4]),
    width: 320,
    height: 400,
    faceBox: const FaceBox(left: 10, top: 10, width: 100, height: 120),
  );
  return LivenessSessionResult(
    frames: [frame, frame, frame],
    livenessVerified: true,
  );
}

void main() {
  group('FaceEnrollScreen', () {
    testWidgets('INITIAL mode hides password field', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            faceEnrollRepositoryProvider.overrideWithValue(
              _FakeFaceEnrollRepository(),
            ),
          ],
          child: const MaterialApp(
            home: FaceEnrollScreen(initialMode: EnrollMode.initial),
          ),
        ),
      );

      expect(find.byKey(const Key('reenroll_password_field')), findsNothing);
      expect(find.text('Mulai Pendaftaran Wajah'), findsOneWidget);
    });

    testWidgets('RE_ENROLL mode requires password before continuing',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            faceEnrollRepositoryProvider.overrideWithValue(
              _FakeFaceEnrollRepository(),
            ),
          ],
          child: const MaterialApp(
            home: FaceEnrollScreen(initialMode: EnrollMode.reEnroll),
          ),
        ),
      );

      expect(find.byKey(const Key('reenroll_password_field')), findsOneWidget);

      await tester.tap(find.byKey(const Key('start_enroll_button')));
      await tester.pump();

      expect(
        find.text('Kata sandi wajib diisi untuk pembaruan wajah.'),
        findsOneWidget,
      );
    });

    testWidgets('INVALID_PASSWORD shows retry password action', (tester) async {
      final container = ProviderContainer(
        overrides: [
          faceEnrollRepositoryProvider.overrideWithValue(
            _FakeFaceEnrollRepository(
              submitError: const ApiError(
                errorCode: 'INVALID_PASSWORD',
                statusCode: 422,
                message: 'Password konfirmasi tidak sesuai.',
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: FaceEnrollScreen(initialMode: EnrollMode.reEnroll),
          ),
        ),
      );

      final notifier =
          container.read(faceEnrollControllerProvider(EnrollMode.reEnroll).notifier);
      await notifier.startCamera(password: 'wrong');
      await notifier.handleCameraCompleted(_fakeSession());
      await tester.pumpAndSettle();

      expect(find.text('Kata Sandi Tidak Sesuai'), findsOneWidget);
      expect(find.text('INVALID_PASSWORD'), findsOneWidget);
      expect(find.byKey(const Key('retry_password_button')), findsOneWidget);
    });

    testWidgets('SPOOF_DETECTED shows retry camera action', (tester) async {
      final container = ProviderContainer(
        overrides: [
          faceEnrollRepositoryProvider.overrideWithValue(
            _FakeFaceEnrollRepository(
              submitError: const ApiError(
                errorCode: 'SPOOF_DETECTED',
                statusCode: 422,
                message: 'Verifikasi anti-spoofing gagal.',
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: FaceEnrollScreen(initialMode: EnrollMode.initial),
          ),
        ),
      );

      final notifier =
          container.read(faceEnrollControllerProvider(EnrollMode.initial).notifier);
      await notifier.startCamera();
      await notifier.handleCameraCompleted(_fakeSession());
      await tester.pumpAndSettle();

      expect(find.text('Wajah Tidak Terverifikasi Asli'), findsOneWidget);
      expect(find.text('SPOOF_DETECTED'), findsOneWidget);
      expect(find.byKey(const Key('retry_camera_button')), findsOneWidget);
    });
  });
}
