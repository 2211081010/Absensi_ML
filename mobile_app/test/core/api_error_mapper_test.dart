import 'package:absensi_wajah/core/errors/api_error.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ApiErrorMapper', () {
    test('maps all PRD 4 error codes from server JSON payload', () {
      const expectedCodes = [
        'UNAUTHENTICATED',
        'FORBIDDEN',
        'FACE_NOT_APPROVED',
        'NON_WORKING_DAY',
        'HOLIDAY',
        'OUTSIDE_WORK_HOURS',
        'NONCE_REPLAY_OR_EXPIRED',
        'ALREADY_CHECKED_IN',
        'ALREADY_CHECKED_OUT',
        'CHECK_IN_REQUIRED',
        'TEMPLATE_VERSION_MISMATCH',
        'INVALID_PASSWORD',
        'NO_FACE_DETECTED',
        'MULTIPLE_FACES',
        'LOW_FACE_QUALITY',
        'LIVENESS_FAILED',
        'SPOOF_DETECTED',
        'EMBEDDING_NORM_INVALID',
        'SERVICE_TIMEOUT',
      ];

      for (final code in expectedCodes) {
        final err = ApiErrorMapper.fromResponseData(
          statusCode: 422,
          data: {
            'error_code': code,
            'message': '',
            'request_id': 'req-123',
            'details': {'foo': 'bar'},
          },
        );
        expect(err.errorCode, code);
        expect(err.message, isNotEmpty);
        expect(err.requestId, 'req-123');
        expect(err.details['foo'], 'bar');
      }
    });

    test('maps Dio timeout and connection errors cleanly', () {
      final options = RequestOptions(
        path: '/api/v1/attendance/submit',
        headers: {'X-Request-Id': 'req-timeout-1'},
      );

      final timeoutError = ApiErrorMapper.fromDioException(
        DioException(
          requestOptions: options,
          type: DioExceptionType.receiveTimeout,
        ),
      );
      expect(timeoutError.errorCode, 'NETWORK_TIMEOUT');
      expect(timeoutError.isTimeout, isTrue);
      expect(timeoutError.requestId, 'req-timeout-1');

      final connError = ApiErrorMapper.fromDioException(
        DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );
      expect(connError.errorCode, 'NETWORK_ERROR');
      expect(connError.message, contains('Tidak dapat terhubung ke server'));
    });
  });
}
