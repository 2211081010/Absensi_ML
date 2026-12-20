import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/utils/jakarta_time.dart';
import '../../face_enroll/models/face_enroll_models.dart';
import '../models/attendance_models.dart';

class AttendanceRepository {
  AttendanceRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<ChallengeResponse> requestChallenge() async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/session/challenge',
        data: {'purpose': 'attendance'},
      );
      final data = response.data;
      if (data == null) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Respons challenge absensi dari server tidak valid.',
        );
      }
      final result = ChallengeResponse.fromJson(data);
      if (result.nonce.isEmpty) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Nonce absensi tidak ditemukan pada respons server.',
        );
      }
      return result;
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }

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
    try {
      final formData = FormData();
      formData.fields.add(MapEntry('type', type.apiValue));
      formData.fields.add(MapEntry('nonce', nonce));
      formData.fields.add(
        MapEntry('liveness_verified', livenessVerified ? '1' : '0'),
      );
      formData.fields.add(
        MapEntry('captured_at', toJakartaIso8601(capturedAt)),
      );

      if (yawDeg != null) {
        formData.fields.add(MapEntry('yaw_deg', yawDeg.toStringAsFixed(2)));
      }
      if (pitchDeg != null) {
        formData.fields.add(MapEntry('pitch_deg', pitchDeg.toStringAsFixed(2)));
      }
      if (testLabel != null && testLabel.trim().isNotEmpty) {
        formData.fields.add(MapEntry('test_label', testLabel.trim()));
      }

      formData.files.add(
        MapEntry(
          'photo',
          MultipartFile.fromBytes(
            photoBytes,
            filename: '${type.apiValue}_${capturedAt.millisecondsSinceEpoch}.jpg',
            contentType: DioMediaType('image', 'jpeg'),
          ),
        ),
      );

      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/attendance/submit',
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );

      final data = response.data;
      if (data == null) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Respons absensi dari server tidak valid.',
        );
      }

      return AttendanceEventResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }

  Future<void> requestReview({
    required int eventId,
    String? note,
  }) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/api/v1/attendance/$eventId/request-review',
        data: {
          if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        },
      );
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }
}
