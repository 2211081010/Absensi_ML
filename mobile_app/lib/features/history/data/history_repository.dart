import 'package:dio/dio.dart';

import '../../../core/errors/api_error.dart';
import '../../attendance/models/attendance_models.dart';

class HistoryRepository {
  HistoryRepository({required Dio dio}) : _dio = dio;

  final Dio _dio;

  Future<List<AttendanceEventResult>> fetchHistory({
    String? from,
    String? to,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (from != null && from.trim().isNotEmpty) {
        queryParams['from'] = from.trim();
      }
      if (to != null && to.trim().isNotEmpty) {
        queryParams['to'] = to.trim();
      }

      final response = await _dio.get<Map<String, dynamic>>(
        '/api/v1/attendance/history',
        queryParameters: queryParams.isEmpty ? null : queryParams,
      );

      final data = response.data;
      if (data == null) {
        throw const ApiError(
          errorCode: 'INVALID_RESPONSE',
          message: 'Respons riwayat kehadiran tidak valid.',
        );
      }

      final items = data['data'];
      if (items is! List) {
        return const [];
      }

      return items
          .whereType<Map>()
          .map(
            (e) => AttendanceEventResult.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList(growable: false);
    } on DioException catch (e) {
      throw ApiErrorMapper.fromDioException(e);
    }
  }
}
