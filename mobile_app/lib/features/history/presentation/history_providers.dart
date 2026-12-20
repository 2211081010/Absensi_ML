import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/dio_client.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/security/auth_session_provider.dart';
import '../../attendance/models/attendance_models.dart';
import '../data/history_repository.dart';

final historyRepositoryProvider = Provider<HistoryRepository>((ref) {
  final dioClient = ref.watch(dioClientProvider);
  return HistoryRepository(dio: dioClient.raw);
});

class HistoryFilter {
  const HistoryFilter({this.from, this.to});

  final String? from;
  final String? to;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HistoryFilter && other.from == from && other.to == to;

  @override
  int get hashCode => Object.hash(from, to);
}

final historyFilterProvider = StateProvider<HistoryFilter>((ref) {
  return const HistoryFilter();
});

final attendanceHistoryProvider =
    FutureProvider.autoDispose<List<AttendanceEventResult>>((ref) async {
  final authState = ref.watch(authSessionProvider);
  if (!authState.isAuthenticated) {
    throw const ApiError(
      errorCode: 'UNAUTHENTICATED',
      statusCode: 401,
      message: 'Sesi login tidak aktif.',
    );
  }

  final filter = ref.watch(historyFilterProvider);
  try {
    return await ref.read(historyRepositoryProvider).fetchHistory(
          from: filter.from,
          to: filter.to,
        );
  } on ApiError catch (e) {
    if (e.isUnauthorized) {
      await ref.read(authSessionProvider.notifier).clear();
    }
    rethrow;
  }
});
