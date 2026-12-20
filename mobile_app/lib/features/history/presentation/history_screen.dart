import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/jakarta_time.dart';
import '../../../core/widgets/empty_error_state.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/status_badge.dart';
import '../../attendance/models/attendance_models.dart';
import 'history_providers.dart';

enum _QuickRange { all, last7, last30, custom }

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  _QuickRange _selectedRange = _QuickRange.all;

  void _applyRange(_QuickRange range) {
    setState(() => _selectedRange = range);
    final now = toJakartaDateTime(DateTime.now());
    final filterNotifier = ref.read(historyFilterProvider.notifier);

    switch (range) {
      case _QuickRange.all:
        filterNotifier.state = const HistoryFilter();
      case _QuickRange.last7:
        final from = now.subtract(const Duration(days: 6));
        filterNotifier.state = HistoryFilter(
          from: formatApiDate(from),
          to: formatApiDate(now),
        );
      case _QuickRange.last30:
        final from = now.subtract(const Duration(days: 29));
        filterNotifier.state = HistoryFilter(
          from: formatApiDate(from),
          to: formatApiDate(now),
        );
      case _QuickRange.custom:
        break;
    }
  }

  Future<void> _pickCustomRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 2),
      lastDate: now.add(const Duration(days: 1)),
      helpText: 'Pilih Rentang Tanggal',
      saveText: 'Terapkan',
      cancelText: 'Batal',
    );
    if (picked == null || !mounted) return;

    setState(() => _selectedRange = _QuickRange.custom);
    ref.read(historyFilterProvider.notifier).state = HistoryFilter(
      from: formatApiDate(picked.start),
      to: formatApiDate(picked.end),
    );
  }

  @override
  Widget build(BuildContext context) {
    final historyAsync = ref.watch(attendanceHistoryProvider);
    final filter = ref.watch(historyFilterProvider);
    final hasFilter = filter.from != null || filter.to != null;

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
        child: Column(
          children: [
            _FilterBar(
              selectedRange: _selectedRange,
              customLabel: hasFilter && _selectedRange == _QuickRange.custom
                  ? '${filter.from ?? ''} – ${filter.to ?? ''}'
                  : 'Pilih Tanggal',
              onSelectRange: _applyRange,
              onPickCustom: _pickCustomRange,
            ),
            Expanded(
              child: historyAsync.when(
                loading: () => const _HistorySkeleton(),
                error: (error, _) {
                  final message = error is ApiError
                      ? error.message
                      : 'Gagal memuat riwayat kehadiran.';
                  final code = error is ApiError ? error.errorCode : null;
                  return EmptyErrorState(
                    icon: Icons.cloud_off_outlined,
                    tone: BadgeTone.error,
                    title: 'Gagal Memuat Riwayat',
                    codeLabel: code,
                    message: message,
                    primaryActionLabel: 'Coba Lagi',
                    primaryActionIcon: Icons.refresh,
                    onPrimaryAction: () =>
                        ref.invalidate(attendanceHistoryProvider),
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
                        children: [
                          const SizedBox(height: 36),
                          EmptyErrorState(
                            icon: hasFilter
                                ? Icons.filter_alt_off_outlined
                                : Icons.history,
                            title: hasFilter
                                ? 'Tidak Ada Data pada Periode Ini'
                                : 'Belum Ada Riwayat Absensi',
                            message: hasFilter
                                ? 'Coba pilih rentang tanggal lain atau tampilkan semua riwayat.'
                                : 'Log absen masuk dan pulang Anda akan tampil di sini.',
                            primaryActionLabel:
                                hasFilter ? 'Reset Filter' : null,
                            primaryActionIcon:
                                hasFilter ? Icons.restart_alt : null,
                            onPrimaryAction: hasFilter
                                ? () => _applyRange(_QuickRange.all)
                                : null,
                          ),
                        ],
                      ),
                    );
                  }

                  final grouped = _groupEventsByDate(events);
                  return RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(attendanceHistoryProvider);
                      await ref.read(attendanceHistoryProvider.future);
                    },
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.lg,
                        AppSpacing.sm,
                        AppSpacing.lg,
                        AppSpacing.xl,
                      ),
                      children: [
                        _SummaryStrip(events: events),
                        const SizedBox(height: AppSpacing.lg),
                        for (final entry in grouped.entries) ...[
                          Padding(
                            padding: const EdgeInsets.only(
                              left: 2,
                              bottom: AppSpacing.sm,
                              top: AppSpacing.xs,
                            ),
                            child: Text(
                              formatIndonesianDateString(entry.key),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelMedium
                                  ?.copyWith(
                                    color: context.semantic.textSecondary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                          for (final event in entry.value) ...[
                            _HistoryCard(event: event),
                            const SizedBox(height: 10),
                          ],
                          const SizedBox(height: AppSpacing.xs),
                        ],
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Map<String, List<AttendanceEventResult>> _groupEventsByDate(
    List<AttendanceEventResult> events,
  ) {
    final map = <String, List<AttendanceEventResult>>{};
    for (final e in events) {
      final key = (e.date != null && e.date!.isNotEmpty) ? e.date! : '-';
      map.putIfAbsent(key, () => []).add(e);
    }
    return map;
  }
}

class _FilterBar extends StatelessWidget {
  const _FilterBar({
    required this.selectedRange,
    required this.customLabel,
    required this.onSelectRange,
    required this.onPickCustom,
  });

  final _QuickRange selectedRange;
  final String customLabel;
  final ValueChanged<_QuickRange> onSelectRange;
  final VoidCallback onPickCustom;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(color: context.semantic.border.withValues(alpha: 0.7)),
        ),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            ChoiceChip(
              label: const Text('Semua'),
              selected: selectedRange == _QuickRange.all,
              onSelected: (_) => onSelectRange(_QuickRange.all),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('7 Hari'),
              selected: selectedRange == _QuickRange.last7,
              onSelected: (_) => onSelectRange(_QuickRange.last7),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('30 Hari'),
              selected: selectedRange == _QuickRange.last30,
              onSelected: (_) => onSelectRange(_QuickRange.last30),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              avatar: const Icon(Icons.date_range_outlined, size: 15),
              label: Text(customLabel),
              selected: selectedRange == _QuickRange.custom,
              onSelected: (_) => onPickCustom(),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryStrip extends StatelessWidget {
  const _SummaryStrip({required this.events});

  final List<AttendanceEventResult> events;

  @override
  Widget build(BuildContext context) {
    final accepted = events
        .where(
          (e) =>
              e.decision == DecisionZone.accept ||
              e.decision == DecisionZone.overrideApproved,
        )
        .length;
    final softReject =
        events.where((e) => e.decision == DecisionZone.softReject).length;
    final rejected =
        events.where((e) => e.decision == DecisionZone.reject).length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.md,
        ),
        child: Row(
          children: [
            Expanded(
              child: _SummaryCell(
                label: 'Total',
                value: '${events.length}',
                color: context.semantic.textPrimary,
              ),
            ),
            Expanded(
              child: _SummaryCell(
                label: 'Diterima',
                value: '$accepted',
                color: context.semantic.success.fg,
              ),
            ),
            Expanded(
              child: _SummaryCell(
                label: 'Ragu',
                value: '$softReject',
                color: context.semantic.warning.fg,
              ),
            ),
            Expanded(
              child: _SummaryCell(
                label: 'Ditolak',
                value: '$rejected',
                color: context.semantic.error.fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryCell extends StatelessWidget {
  const _SummaryCell({
    required this.label,
    required this.value,
    required this.color,
  });

  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          value,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: color,
                fontFeatures: kTabularFigures,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(fontSize: 11.5),
        ),
      ],
    );
  }
}

class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.all(AppSpacing.lg),
      itemCount: 4,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (_, __) => const SkeletonBox(
        height: 110,
        borderRadius: BorderRadius.all(Radius.circular(16)),
      ),
    );
  }
}

class _HistoryCard extends StatelessWidget {
  const _HistoryCard({required this.event});

  final AttendanceEventResult event;

  String _fmtScore(double? score) =>
      score == null ? '-' : score.toStringAsFixed(3);

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final timeText = formatJakartaTimeHHmm(event.capturedAt) ?? '-';
    final badgeTone = switch (event.decision) {
      DecisionZone.accept || DecisionZone.overrideApproved => BadgeTone.success,
      DecisionZone.softReject => BadgeTone.warning,
      DecisionZone.reject => BadgeTone.error,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: semantic.surfaceSubtle,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    event.type == AttendanceType.checkIn
                        ? Icons.login
                        : Icons.logout,
                    size: 16,
                    color: semantic.textPrimary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event.type.label,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$timeText WIB',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              fontFeatures: kTabularFigures,
                              color: semantic.textSecondary,
                            ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(
                  label: event.decision.label,
                  tone: badgeTone,
                  showDot: true,
                  monospace: true,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: semantic.surfaceSubtle.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Wrap(
                spacing: 16,
                runSpacing: 6,
                children: [
                  _MetricItem(
                    label: 'Ketepatan',
                    value: event.attendanceStatusLabel,
                  ),
                  _MetricItem(
                    label: 'Cosine',
                    value: _fmtScore(event.cosineSimilarity),
                    tabular: true,
                  ),
                  _MetricItem(
                    label: 'FAS',
                    value: _fmtScore(event.fasScore),
                    tabular: true,
                  ),
                ],
              ),
            ),
            if (event.reviewRequestedAt != null ||
                (event.reasonCode != null && event.reasonCode!.isNotEmpty)) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (event.reviewRequestedAt != null)
                    const StatusBadge(
                      label: 'Review Admin diajukan',
                      icon: Icons.support_agent,
                      tone: BadgeTone.warning,
                    ),
                  if (event.reasonCode != null && event.reasonCode!.isNotEmpty)
                    StatusBadge(
                      label: event.reasonCode!,
                      tone: BadgeTone.neutral,
                      monospace: true,
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MetricItem extends StatelessWidget {
  const _MetricItem({
    required this.label,
    required this.value,
    this.tabular = false,
  });

  final String label;
  final String value;
  final bool tabular;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label ',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: semantic.textMuted,
              ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: semantic.textPrimary,
                fontWeight: FontWeight.w700,
                fontFeatures: tabular ? kTabularFigures : null,
              ),
        ),
      ],
    );
  }
}
