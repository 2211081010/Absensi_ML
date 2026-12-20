import 'package:dio/dio.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/security/secure_storage_service.dart';
import '../models/auth_models.dart';

class AuthRepository {
  AuthRepository({
    required Dio dio,
    required SecureStorageService storage,
  })  : _dio = dio,
        _storage = storage;

  final Dio _dio;
  final SecureStorageService _storage;

  Future<LoginResult> login({
    required String login,
    required String password,
  }) async {
    try {
      final deviceId = await _storage.getOrCreateDeviceId();
      final response = await _dio.post<Map<String, dynamic>>(
        '/api/v1/auth/login',
        data: {
          'login': login.trim(),
          'password': password,
          'device_id': deviceId,
        },
      );

      final data = response.data;
      if (data == null) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Respons login dari server tidak valid.',
        );
      }

      final result = LoginResult.fromJson(data);
      if (result.token.isEmpty) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Token autentikasi tidak ditemukan pada respons server.',
        );
      }
      return result;
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }

  Future<void> logout() async {
    try {
      await _dio.post<Map<String, dynamic>>('/api/v1/auth/logout');
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }

  Future<MeStatusResponse> fetchMeStatus() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/api/v1/me/status');
      final data = response.data;
      if (data == null) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Respons status harian dari server tidak valid.',
        );
      }
      return MeStatusResponse.fromJson(data);
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }
}
