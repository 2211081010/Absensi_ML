import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../config/app_config.dart';
import '../security/secure_storage_service.dart';

typedef UnauthorizedCallback = void Function();

class ApiAuthHeaderInterceptor extends Interceptor {
  ApiAuthHeaderInterceptor({
    required SecureStorageService storage,
    Uuid? uuid,
    this.onUnauthorized,
  })  : _storage = storage,
        _uuid = uuid ?? const Uuid();

  final SecureStorageService _storage;
  final Uuid _uuid;
  final UnauthorizedCallback? onUnauthorized;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    options.headers.putIfAbsent('Accept', () => 'application/json');

    final existingReqId = options.headers['X-Request-Id']?.toString().trim();
    if (existingReqId == null || existingReqId.isEmpty) {
      options.headers['X-Request-Id'] = _uuid.v4();
    }

    final existingDeviceId = options.headers['X-Device-Id']?.toString().trim();
    if (existingDeviceId == null || existingDeviceId.isEmpty) {
      options.headers['X-Device-Id'] = await _storage.getOrCreateDeviceId();
    }

    if (!options.headers.containsKey('Authorization')) {
      final token = await _storage.getAuthToken();
      if (token != null && token.trim().isNotEmpty) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    }

    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (err.response?.statusCode == 401) {
      await _storage.deleteAuthToken();
      onUnauthorized?.call();
    }
    handler.next(err);
  }
}

class DioClient {
  DioClient({
    required String baseUrl,
    required SecureStorageService storage,
    Dio? dio,
    UnauthorizedCallback? onUnauthorized,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: AppConfig.connectTimeout,
                sendTimeout: AppConfig.sendTimeout,
                receiveTimeout: AppConfig.receiveTimeout,
                headers: const {'Accept': 'application/json'},
              ),
            ) {
    _dio.interceptors.add(
      ApiAuthHeaderInterceptor(
        storage: storage,
        onUnauthorized: onUnauthorized,
      ),
    );
  }

  final Dio _dio;

  Dio get raw => _dio;

  String get baseUrl => _dio.options.baseUrl;

  void updateBaseUrl(String newBaseUrl) {
    _dio.options.baseUrl = AppConfig.normalizeBaseUrl(newBaseUrl);
  }

  /// Menguji konektivitas ke gateway Laravel melalui GET /api/v1/ping.
  Future<bool> ping() async {
    final response = await _dio.get<Map<String, dynamic>>('/api/v1/ping');
    return response.statusCode == 200 && response.data?['status'] == 'ok';
  }
}

final dioClientProvider = Provider<DioClient>((ref) {
  final storage = ref.watch(secureStorageProvider);
  final initialBaseUrl = ref.read(appConfigProvider).baseUrl;

  final client = DioClient(
    baseUrl: initialBaseUrl,
    storage: storage,
  );

  ref.listen<AppConfigState>(appConfigProvider, (_, next) {
    client.updateBaseUrl(next.baseUrl);
  });

  return client;
});
