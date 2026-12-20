import 'package:dio/dio.dart';

class ApiError implements Exception {
  const ApiError({
    required this.errorCode,
    required this.message,
    this.statusCode,
    this.requestId,
    this.details = const {},
  });

  final String errorCode;
  final String message;
  final int? statusCode;
  final String? requestId;
  final Map<String, dynamic> details;

  bool get isUnauthorized =>
      statusCode == 401 || errorCode == 'UNAUTHENTICATED';

  bool get isTimeout =>
      statusCode == 504 ||
      errorCode == 'SERVICE_TIMEOUT' ||
      errorCode == 'NETWORK_TIMEOUT';

  @override
  String toString() => 'ApiError($errorCode, status=$statusCode): $message';
}

class ApiErrorMapper {
  const ApiErrorMapper._();

  static const Map<String, String> _defaultMessages = {
    'UNAUTHENTICATED': 'Sesi login telah berakhir. Silakan masuk kembali.',
    'FORBIDDEN': 'Anda tidak memiliki izin untuk melakukan tindakan ini.',
    'FACE_NOT_APPROVED':
        'Status wajah belum aktif. Selesaikan pendaftaran atau pembaruan wajah terlebih dahulu.',
    'NON_WORKING_DAY': 'Hari ini bukan hari kerja aktif. Absensi dinonaktifkan.',
    'HOLIDAY': 'Hari ini merupakan hari libur aktif. Absensi dinonaktifkan.',
    'OUTSIDE_WORK_HOURS':
        'Waktu saat ini berada di luar jam operasional absensi.',
    'NONCE_REPLAY_OR_EXPIRED':
        'Sesi liveness telah kedaluwarsa atau sudah dipakai. Silakan ulangi verifikasi kamera.',
    'ALREADY_CHECKED_IN': 'Anda sudah melakukan check-in hari ini.',
    'ALREADY_CHECKED_OUT': 'Anda sudah melakukan check-out hari ini.',
    'CHECK_IN_REQUIRED':
        'Silakan lakukan check-in terlebih dahulu sebelum check-out.',
    'TEMPLATE_VERSION_MISMATCH':
        'Versi model wajah berubah. Silakan lakukan pembaruan wajah (RE_ENROLL).',
    'ALREADY_ENROLLED':
        'Wajah Anda sudah terdaftar aktif. Gunakan menu Pembaruan Wajah (RE_ENROLL).',
    'INVALID_PASSWORD': 'Kata sandi konfirmasi tidak sesuai.',
    'NO_FACE_DETECTED':
        'Wajah tidak terdeteksi. Posisikan wajah di tengah bingkai dengan cahaya cukup.',
    'MULTIPLE_FACES':
        'Terdeteksi lebih dari satu wajah. Pastikan hanya wajah Anda di depan kamera.',
    'LOW_FACE_QUALITY':
        'Kualitas atau ketajaman wajah terlalu rendah. Perbaiki pencahayaan dan stabilkan kamera.',
    'LIVENESS_FAILED':
        'Verifikasi gerakan/kedipan mata gagal. Ulangi tantangan liveness.',
    'SPOOF_DETECTED':
        'Verifikasi anti-spoofing gagal. Pastikan menggunakan wajah asli secara langsung.',
    'EMBEDDING_NORM_INVALID':
        'Terjadi anomali pemrosesan biometrik. Silakan coba ambil ulang foto.',
    'SERVICE_TIMEOUT':
        'Layanan pengenalan wajah sedang lambat atau tidak merespons. Coba beberapa saat lagi.',
    'VALIDATION_ERROR': 'Data yang dikirim belum valid. Periksa kembali isian Anda.',
  };

  static ApiError fromDioException(DioException exception) {
    final response = exception.response;
    if (response != null) {
      return fromResponseData(
        statusCode: response.statusCode,
        data: response.data,
        fallbackRequestId: exception.requestOptions.headers['X-Request-Id']
            ?.toString(),
      );
    }

    switch (exception.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ApiError(
          errorCode: 'NETWORK_TIMEOUT',
          statusCode: 504,
          message:
              'Koneksi ke server melebihi batas waktu. Periksa jaringan Anda.',
          requestId:
              exception.requestOptions.headers['X-Request-Id']?.toString(),
        );
      case DioExceptionType.connectionError:
        return ApiError(
          errorCode: 'NETWORK_ERROR',
          message:
              'Tidak dapat terhubung ke server. Periksa alamat server dan koneksi internet Anda.',
          requestId:
              exception.requestOptions.headers['X-Request-Id']?.toString(),
        );
      case DioExceptionType.cancel:
        return const ApiError(
          errorCode: 'REQUEST_CANCELLED',
          message: 'Permintaan dibatalkan.',
        );
      default:
        return ApiError(
          errorCode: 'UNKNOWN_ERROR',
          message: 'Terjadi gangguan jaringan yang tidak terduga.',
          requestId:
              exception.requestOptions.headers['X-Request-Id']?.toString(),
        );
    }
  }

  static ApiError fromResponseData({
    required int? statusCode,
    required dynamic data,
    String? fallbackRequestId,
  }) {
    if (data is Map) {
      final map = Map<String, dynamic>.from(data);
      final errorCode = (map['error_code'] as String?) ??
          _inferCodeFromStatus(statusCode);
      final serverMessage = (map['message'] as String?)?.trim();
      final mappedDefault = _defaultMessages[errorCode];
      final detailsRaw = map['details'];

      return ApiError(
        errorCode: errorCode,
        statusCode: statusCode,
        message: (serverMessage != null && serverMessage.isNotEmpty)
            ? serverMessage
            : (mappedDefault ?? 'Permintaan gagal diproses ($statusCode).'),
        requestId: (map['request_id'] as String?) ?? fallbackRequestId,
        details: detailsRaw is Map
            ? Map<String, dynamic>.from(detailsRaw)
            : const {},
      );
    }

    final inferredCode = _inferCodeFromStatus(statusCode);
    return ApiError(
      errorCode: inferredCode,
      statusCode: statusCode,
      message: _defaultMessages[inferredCode] ??
          'Server mengembalikan respons tidak valid ($statusCode).',
      requestId: fallbackRequestId,
    );
  }

  static String messageForCode(String errorCode) {
    return _defaultMessages[errorCode] ?? 'Terjadi kesalahan ($errorCode).';
  }

  static String _inferCodeFromStatus(int? statusCode) {
    return switch (statusCode) {
      401 => 'UNAUTHENTICATED',
      403 => 'FORBIDDEN',
      409 => 'NONCE_REPLAY_OR_EXPIRED',
      422 => 'VALIDATION_ERROR',
      504 => 'SERVICE_TIMEOUT',
      _ => 'HTTP_ERROR',
    };
  }
}
