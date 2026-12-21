import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/api_error.dart';
import '../models/face_enroll_models.dart';

class FaceEnrollRepository {
  FaceEnrollRepository({
    required Dio dio,
    Duration? challengeTimeout,
    Duration? verificationTimeout,
  })  : _dio = dio,
        _challengeTimeout =
            challengeTimeout ?? AppConfig.challengeRequestTimeout,
        _verificationTimeout =
            verificationTimeout ?? AppConfig.verificationRequestTimeout;

  final Dio _dio;
  final Duration _challengeTimeout;
  final Duration _verificationTimeout;

  Future<ChallengeResponse> requestChallenge({
    String purpose = 'enroll',
  }) async {
    try {
      final response = await _dio
          .post<Map<String, dynamic>>(
            '/api/v1/session/challenge',
            data: {'purpose': purpose},
          )
          .timeout(_challengeTimeout);
      final data = response.data;
      if (data == null) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Respons challenge dari server tidak valid.',
        );
      }
      final result = ChallengeResponse.fromJson(data);
      if (result.nonce.isEmpty) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Nonce verifikasi tidak ditemukan pada respons server.',
        );
      }
      return result;
    } on TimeoutException {
      throw const ApiError(
        errorCode: 'SERVICE_TIMEOUT',
        statusCode: 504,
        message:
            'Waktu permintaan sesi pendaftaran habis. Periksa koneksi server lalu coba lagi.',
      );
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }

  Future<FaceEnrollResult> submitEnrollment({
    required EnrollMode mode,
    required String nonce,
    required bool livenessVerified,
    required List<Uint8List> photos,
    String? password,
    String? testLabel,
  }) async {
    try {
      final formData = FormData();
      formData.fields.add(MapEntry('mode', mode.apiValue));
      formData.fields.add(MapEntry('nonce', nonce));
      formData.fields.add(
        MapEntry('liveness_verified', livenessVerified ? '1' : '0'),
      );

      if (mode == EnrollMode.reEnroll &&
          password != null &&
          password.isNotEmpty) {
        formData.fields.add(MapEntry('password', password));
      }

      if (testLabel != null && testLabel.trim().isNotEmpty) {
        formData.fields.add(MapEntry('test_label', testLabel.trim()));
      }

      for (var i = 0; i < photos.length; i++) {
        formData.files.add(
          MapEntry(
            'photos[]',
            MultipartFile.fromBytes(
              photos[i],
              filename: 'enroll_pose_${i + 1}.jpg',
              contentType: DioMediaType('image', 'jpeg'),
            ),
          ),
        );
      }

      final response = await _dio
          .post<Map<String, dynamic>>(
            '/api/v1/face/enroll',
            data: formData,
            options: Options(contentType: 'multipart/form-data'),
          )
          .timeout(_verificationTimeout);

      final data = response.data;
      if (data == null) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Respons pendaftaran wajah dari server tidak valid.',
        );
      }

      return FaceEnrollResult.fromJson(data);
    } on TimeoutException {
      throw const ApiError(
        errorCode: 'SERVICE_TIMEOUT',
        statusCode: 504,
        message:
            'Waktu verifikasi pendaftaran wajah habis (server/AI tidak merespons). Silakan coba lagi.',
      );
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }
}
