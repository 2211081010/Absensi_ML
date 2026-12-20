import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/utils/jakarta_time.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/status_banner.dart';
import '../../attendance/models/attendance_models.dart';
import 'history_providers.dart';

class HistoryScreen extends ConsumerWidget {
  const HistoryScreen({super.key});

  String _formatDate(String? dateStr) {
    if (dateStr == null || dateStr.isEmpty) return '-';
    return dateStr;
  }

  String _formatTime(String? iso) {
    return formatJakartaTimeHHmm(iso) ?? '-';
  }

  String _fmtScore(double? score) => score == null ? '-' : score.toStringAsFixed(3);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final historyAsync = ref.watch(attendanceHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat Kehadiran'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(attendanceHistoryProvider),
          ),
        ],
      ),
      body: SafeArea(
        child: historyAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiError
                ? error.message
                : 'Gagal memuat riwayat kehadiran.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusBanner(
                      tone: BannerTone.error,
                      title: 'Gagal Memuat Riwayat',
                      message: message,
                    ),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Coba Lagi',
                      icon: Icons.refresh,
                      onPressed: () => ref.invalidate(attendanceHistoryProvider),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (events) {
            if (events.isEmpty) {
              return RefreshIndicator(
                onRefresh: () async {
                  ref.invalidate(attendanceHistoryProvider);
                  await ref.read(attendanceHistoryProvider.future);
                },
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(24),
                  children: const [
                    SizedBox(height: 64),
                    Icon(Icons.history, size: 52, color: Color(0xFF9CA3AF)),
                    SizedBox(height: 12),
                    Text(
                      'Belum Ada Riwayat Absensi',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'Log absen masuk dan pulang Anda akan tampil di sini.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              );
            }

            return RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(attendanceHistoryProvider);
                await ref.read(attendanceHistoryProvider.future);
              },
              child: ListView.separated(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                itemCount: events.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final event = events[index];
                  return _HistoryCard(
                    event: event,
                    dateText: _formatDate(event.date),
                    timeText: _formatTime(event.capturedAt),
                    cosineText: _fmtScore(event.cosineSimilarity),
                    fasText: _fmtScore(event.fasScore),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({
    required this.event,
    required this.dateText,
    required this.timeText,
    required this.cosineText,
    required this.fasText,
  });

  final AttendanceEventResult event;
  final String dateText;
  final String timeText;
  final String cosineText;
  final String fasText;

  @override
  Widget build(BuildContext context) {
    final (badgeBg, badgeFg) = switch (event.decision) {
      DecisionZone.accept || DecisionZone.overrideApproved => (
          const Color(0xFFECFDF5),
          const Color(0xFF065F46),
        ),
      DecisionZone.softReject => (
          const Color(0xFFFFFBEB),
          const Color(0xFF92400E),
        ),
      DecisionZone.reject => (
          const Color(0xFFFEF2F2),
          const Color(0xFF991B1B),
        ),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  event.type == AttendanceType.checkIn
                      ? Icons.login
                      : Icons.logout,
                  size: 18,
                  color: Theme.of(context).colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${event.type.label} • $dateText ($timeText)',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: badgeBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    event.decision.label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: badgeFg,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                _MetricChip(
                  label: 'Ketepatan',
                  value: event.attendanceStatusLabel,
                ),
                _MetricChip(
                  label: 'Cosine',
                  value: cosineText,
                ),
                _MetricChip(
                  label: 'FAS',
                  value: fasText,
                ),
              ],
            ),
            if (event.reviewRequestedAt != null) ...[
              const SizedBox(height: 8),
              Text(
                'Review Admin telah diajukan',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: const Color(0xFF92400E),
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
            if (event.reasonCode != null && event.reasonCode!.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Kode: ${event.reasonCode}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label: ',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}
