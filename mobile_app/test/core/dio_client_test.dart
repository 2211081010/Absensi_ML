import 'package:absensi_wajah/core/api/dio_client.dart';
import 'package:absensi_wajah/core/security/secure_storage_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/in_memory_storage.dart';

class _FakeHttpClientAdapter implements HttpClientAdapter {
  _FakeHttpClientAdapter(this.onFetch);

  final Future<ResponseBody> Function(RequestOptions options) onFetch;

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) {
    return onFetch(options);
  }
}

void main() {
  group('DioClient & ApiAuthHeaderInterceptor', () {
    test('injects Accept, Authorization, X-Device-Id, and X-Request-Id headers',
        () async {
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      await storage.saveAuthToken('token-abc');

      RequestOptions? captured;
      final client = DioClient(
        baseUrl: 'http://10.0.2.2:8000',
        storage: storage,
      );
      client.raw.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        captured = options;
        return ResponseBody.fromString(
          '{"status":"ok"}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final ok = await client.ping();
      expect(ok, isTrue);
      expect(captured, isNotNull);
      expect(captured!.headers['Accept'], 'application/json');
      expect(captured!.headers['Authorization'], 'Bearer token-abc');
      expect(captured!.headers['X-Device-Id'], isA<String>());
      expect((captured!.headers['X-Device-Id'] as String).isNotEmpty, isTrue);
      expect((captured!.headers['X-Request-Id'] as String).isNotEmpty, isTrue);

      final deviceIdFirst = captured!.headers['X-Device-Id'];

      // Preserve caller-supplied X-Request-Id for idempotency retry.
      await client.raw.post<void>(
        '/api/v1/attendance/submit',
        options: Options(headers: {'X-Request-Id': 'fixed-idempotent-uuid'}),
      );
      expect(captured!.headers['X-Request-Id'], 'fixed-idempotent-uuid');
      expect(captured!.headers['X-Device-Id'], deviceIdFirst);
    });

    test('clears token and triggers callback on 401 response', () async {
      final storage = SecureStorageService(storage: InMemoryKeyValueStorage());
      await storage.saveAuthToken('expired-token');

      var unauthorizedCalled = false;
      final client = DioClient(
        baseUrl: 'http://10.0.2.2:8000',
        storage: storage,
        onUnauthorized: () => unauthorizedCalled = true,
      );
      client.raw.httpClientAdapter = _FakeHttpClientAdapter((options) async {
        return ResponseBody.fromString(
          '{"error_code":"UNAUTHENTICATED","message":"Expired"}',
          401,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      await expectLater(
        client.raw.get<void>('/api/v1/me/status'),
        throwsA(isA<DioException>()),
      );

      expect(unauthorizedCalled, isTrue);
      expect(await storage.getAuthToken(), isNull);
    });
  });
}
