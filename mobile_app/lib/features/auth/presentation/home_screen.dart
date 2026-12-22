import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/errors/api_error.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/jakarta_time.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/empty_error_state.dart';
import '../../../core/widgets/server_settings_sheet.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/status_banner.dart';
import '../models/auth_models.dart';
import 'auth_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(meStatusProvider);
    final config = ref.watch(appConfigProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda'),
        actions: [
          IconButton(
            tooltip: 'Muat Ulang Status',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(meStatusProvider),
          ),
        ],
      ),
      body: SafeArea(
        child: statusAsync.when(
          loading: () => const _HomeSkeleton(),
          error: (error, _) {
            final message = error is ApiError
                ? error.message
                : 'Gagal memuat status harian karyawan.';
            final code = error is ApiError ? error.errorCode : null;
            return EmptyErrorState(
              icon: Icons.cloud_off_outlined,
              tone: BadgeTone.error,
              title: 'Gagal Memuat Status',
              codeLabel: code,
              message: message,
              primaryActionLabel: 'Coba Lagi',
              primaryActionIcon: Icons.refresh,
              onPrimaryAction: () => ref.invalidate(meStatusProvider),
            );
          },
          data: (status) => RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(meStatusProvider);
              await ref.read(meStatusProvider.future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: AppSpacing.screenPadding,
              children: [
                _ProfileHeader(status: status),
                const SizedBox(height: AppSpacing.lg),
                _HeroClockScheduleCard(status: status),
                const SizedBox(height: AppSpacing.md),
                if (!status.attendanceEnabled) ...[
                  _DisabledReasonBanner(
                    status: status,
                    onEnrollTap: status.needsInitialEnroll
                        ? () => context.push('${AppRoutes.enroll}?mode=initial')
                        : null,
                  ),
                  const SizedBox(height: AppSpacing.md),
                ],
                _AttendanceActionSection(status: status),
                if (config.isTestModeUnlocked) ...[
                  const SizedBox(height: AppSpacing.md),
                  _EvaluationProbeCard(config: config),
                ],
                const SizedBox(height: AppSpacing.xl),
                Text(
                  'Akses Cepat',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    Expanded(
                      child: _QuickActionTile(
                        key: const Key('enroll_button'),
                        icon: Icons.face_retouching_natural,
                        title: status.needsInitialEnroll
                            ? 'Daftar Wajah'
                            : 'Perbarui Wajah',
                        subtitle: status.needsInitialEnroll
                            ? 'Aktivasi awal'
                            : 'Ganti template',
                        highlight: status.needsInitialEnroll,
                        onTap: () {
                          final mode = status.needsInitialEnroll
                              ? 'initial'
                              : 're_enroll';
                          context.push('${AppRoutes.enroll}?mode=$mode');
                        },
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: _QuickActionTile(
                        key: const Key('history_button'),
                        icon: Icons.history,
                        title: 'Riwayat',
                        subtitle: 'Log & skor harian',
                        onTap: () => context.push(AppRoutes.history),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HomeSkeleton extends StatelessWidget {
  const _HomeSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: AppSpacing.screenPadding,
      children: const [
        Row(
          children: [
            SkeletonBox(
              width: 48,
              height: 48,
              borderRadius: BorderRadius.all(Radius.circular(999)),
            ),
            SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SkeletonBox(width: 140, height: 14),
                  SizedBox(height: 8),
                  SkeletonBox(width: 200, height: 18),
                ],
              ),
            ),
          ],
        ),
        SizedBox(height: 20),
        SkeletonBox(height: 188, borderRadius: BorderRadius.all(Radius.circular(16))),
        SizedBox(height: 16),
        SkeletonBox(height: 50, borderRadius: BorderRadius.all(Radius.circular(12))),
        SizedBox(height: 10),
        SkeletonBox(height: 50, borderRadius: BorderRadius.all(Radius.circular(12))),
        SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: SkeletonBox(
                height: 88,
                borderRadius: BorderRadius.all(Radius.circular(16)),
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: SkeletonBox(
                height: 88,
                borderRadius: BorderRadius.all(Radius.circular(16)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

String _initialsOf(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty);
  final list = parts.toList(growable: false);
  if (list.isEmpty) return '?';
  if (list.length == 1) return list.first.substring(0, 1).toUpperCase();
  return '${list.first[0]}${list.last[0]}'.toUpperCase();
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.status});

  final MeStatusResponse status;

  @override
  Widget build(BuildContext context) {
    final user = status.user;
    final semantic = context.semantic;
    final colorScheme = Theme.of(context).colorScheme;
    final (badgeLabel, badgeTone) = switch (status.faceStatus) {
      'approved' => ('Wajah Aktif', BadgeTone.success),
      'pending_review' => ('Menunggu Tinjauan', BadgeTone.warning),
      'rejected' => ('Wajah Ditolak', BadgeTone.error),
      _ => ('Belum Terdaftar', BadgeTone.info),
    };

    return Row(
      children: [
        CircleAvatar(
          radius: 22,
          backgroundColor: colorScheme.primary,
          child: Text(
            _initialsOf(user.name),
            style: TextStyle(
              color: colorScheme.onPrimary,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${jakartaGreeting(DateTime.now())},',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: semantic.textMuted,
                    ),
              ),
              Text(
                user.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              if (user.employeeNumber != null &&
                  user.employeeNumber!.isNotEmpty)
                Text(
                  user.employeeNumber!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                ),
            ],
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          flex: 0,
          child: StatusBadge(
            label: badgeLabel,
            tone: badgeTone,
            showDot: true,
          ),
        ),
      ],
    );
  }
}

class _HeroClockScheduleCard extends StatefulWidget {
  const _HeroClockScheduleCard({required this.status});

  final MeStatusResponse status;

  @override
  State<_HeroClockScheduleCard> createState() => _HeroClockScheduleCardState();
}

class _HeroClockScheduleCardState extends State<_HeroClockScheduleCard> {
  late DateTime _now;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _now = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() => _now = DateTime.now());
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatTimeRange(String start, String end) {
    String hhmm(String raw) => raw.length >= 5 ? raw.substring(0, 5) : raw;
    return '${hhmm(start)} – ${hhmm(end)} WIB';
  }

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final schedule = widget.status.workSchedule;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    formatIndonesianFullDate(_now),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: semantic.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  StatusBadge(
                    label: _formatTimeRange(
                      schedule.workStartTime,
                      schedule.workEndTime,
                    ),
                    icon: Icons.schedule,
                    tone: BadgeTone.neutral,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    formatJakartaClockHHmmss(_now),
                    style: Theme.of(context).textTheme.displaySmall?.copyWith(
                          fontFeatures: kTabularFigures,
                        ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'WIB',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: semantic.textMuted,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            const Divider(),
            const SizedBox(height: AppSpacing.md),
            Row(
              children: [
                Expanded(
                  child: _ShiftSlot(
                    label: 'Absen Masuk',
                    icon: Icons.login,
                    event: widget.status.checkInEvent,
                  ),
                ),
                Container(
                  width: 1,
                  height: 44,
                  margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                  color: semantic.border,
                ),
                Expanded(
                  child: _ShiftSlot(
                    label: 'Absen Pulang',
                    icon: Icons.logout,
                    event: widget.status.checkOutEvent,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ShiftSlot extends StatelessWidget {
  const _ShiftSlot({
    required this.label,
    required this.icon,
    required this.event,
  });

  final String label;
  final IconData icon;
  final TodayAttendanceSummary? event;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final hasEvent = event != null;
    final timePart = hasEvent ? formatJakartaTimeHHmm(event!.capturedAt) : null;
    final statusText = hasEvent
        ? switch (event!.attendanceStatus) {
            'on_time' => 'Tepat Waktu',
            'late' => 'Terlambat',
            'early_leave' => 'Pulang Cepat',
            null || '' => event!.decision,
            _ => event!.attendanceStatus!,
          }
        : 'Belum absen';

    final statusColor = hasEvent
        ? (event!.attendanceStatus == 'late' ||
                event!.attendanceStatus == 'early_leave'
            ? semantic.warning.fg
            : semantic.success.fg)
        : semantic.textMuted;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              hasEvent ? Icons.check_circle : icon,
              size: 15,
              color: hasEvent ? semantic.success.solid : semantic.textMuted,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: semantic.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          timePart != null ? '$timePart WIB' : '--:--',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                fontFeatures: kTabularFigures,
                color: hasEvent ? semantic.textPrimary : semantic.textMuted,
              ),
        ),
        Text(
          statusText,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: statusColor,
          ),
        ),
      ],
    );
  }
}

class _AttendanceActionSection extends StatelessWidget {
  const _AttendanceActionSection({required this.status});

  final MeStatusResponse status;

  @override
  Widget build(BuildContext context) {
    final checkInDone = status.checkInEvent != null && !status.canCheckIn;
    final checkOutDone = status.checkOutEvent != null && !status.canCheckOut;

    return Column(
      children: [
        PrimaryButton(
          key: const Key('check_in_button'),
          label: checkInDone ? 'Absen Masuk (Selesai)' : 'Absen Masuk',
          icon: checkInDone ? Icons.check_circle_outline : Icons.login,
          onPressed: status.canCheckIn
              ? () => context.push('${AppRoutes.attendance}?type=check_in')
              : null,
        ),
        const SizedBox(height: 10),
        PrimaryButton(
          key: const Key('check_out_button'),
          label: checkOutDone ? 'Absen Pulang (Selesai)' : 'Absen Pulang',
          icon: checkOutDone ? Icons.check_circle_outline : Icons.logout,
          onPressed: status.canCheckOut
              ? () => context.push('${AppRoutes.attendance}?type=check_out')
              : null,
        ),
      ],
    );
  }
}

class _EvaluationProbeCard extends StatelessWidget {
  const _EvaluationProbeCard({required this.config});

  final AppConfigState config;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final label = config.selectedTestLabel;
    final guide = AppConfig.guideForTestLabel(label);
    final probeActive = config.isEvaluationProbeActive;
    final showBypassMismatch =
        guide != null && !guide.isSpoofScenario && config.isPassiveFasBypassActive;

    return Container(
      key: const Key('home_evaluation_probe_card'),
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: semantic.warning.bg,
        borderRadius: AppRadius.card,
        border: Border.all(color: semantic.warning.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                Icons.science_outlined,
                size: 18,
                color: semantic.warning.fg,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label != null
                      ? 'Mode Uji Skripsi: ${guide?.dropdownLabel ?? label}'
                      : 'Mode Uji Skripsi Aktif (Label belum dipilih)',
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: semantic.warning.fg,
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: semantic.warning.fg,
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                ),
                onPressed: () => ServerSettingsSheet.show(context),
                child: const Text('Atur'),
              ),
            ],
          ),
          if (guide != null) ...[
            const SizedBox(height: 4),
            Container(
              key: const Key('home_test_label_instruction'),
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: semantic.surface,
                borderRadius: AppRadius.control,
                border: Border.all(color: semantic.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Subjek: ${guide.subject}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: semantic.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    guide.instruction,
                    style: const TextStyle(fontSize: 12),
                  ),
                ],
              ),
            ),
          ],
          if (showBypassMismatch) ...[
            const SizedBox(height: 6),
            Text(
              'Perhatian: Bypass Active Liveness masih ON. Buka "Atur" untuk mematikannya pada skenario ${guide.label}.',
              key: const Key('home_bypass_mismatch_warning'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: semantic.error.fg,
              ),
            ),
          ],
          if (probeActive) ...[
            const SizedBox(height: 6),
            Text(
              config.isPassiveFasBypassActive
                  ? 'Mode Probe Evaluasi • Bypass Active Liveness (uji Passive MiniFASNet)'
                  : 'Mode Probe Evaluasi • Hybrid Liveness penuh (tanpa mengubah absen harian)',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: semantic.textSecondary,
                  ),
            ),
            const SizedBox(height: AppSpacing.sm),
            SecondaryButton(
              key: const Key('home_take_probe_sample_button'),
              label: 'Ambil Sampel Uji ($label)',
              icon: Icons.camera_front_outlined,
              onPressed: () =>
                  context.push('${AppRoutes.attendance}?type=check_in'),
            ),
          ],
        ],
      ),
    );
  }
}

class _DisabledReasonBanner extends StatelessWidget {
  const _DisabledReasonBanner({
    required this.status,
    this.onEnrollTap,
  });

  final MeStatusResponse status;
  final VoidCallback? onEnrollTap;

  @override
  Widget build(BuildContext context) {
    final code = status.disabledReasonCode;
    final (tone, title, message) = switch (code) {
      'HOLIDAY' => (
          BannerTone.info,
          'Hari Libur Aktif',
          status.holiday != null
              ? 'Hari ini libur: ${status.holiday!.name}. Tombol absensi dinonaktifkan.'
              : 'Hari ini merupakan hari libur. Tombol absensi dinonaktifkan.',
        ),
      'NON_WORKING_DAY' => (
          BannerTone.info,
          'Bukan Hari Kerja',
          'Hari ini bukan hari kerja aktif. Tombol absensi dinonaktifkan.',
        ),
      'FACE_NOT_APPROVED' => (
          BannerTone.warning,
          'Wajah Belum Aktif',
          'Selesaikan pendaftaran wajah terlebih dahulu untuk mengaktifkan tombol absensi.',
        ),
      _ => (
          BannerTone.warning,
          'Absensi Dinonaktifkan',
          code != null
              ? ApiErrorMapper.messageForCode(code)
              : 'Absensi saat ini belum tersedia.',
        ),
    };

    return StatusBanner(
      tone: tone,
      title: title,
      message: message,
      actionLabel:
          code == 'FACE_NOT_APPROVED' && onEnrollTap != null ? 'Daftar Sekarang' : null,
      onAction: onEnrollTap,
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final borderColor =
        highlight ? semantic.info.border : semantic.border;
    final iconBg = highlight ? semantic.info.bg : semantic.surfaceSubtle;
    final iconFg = highlight ? semantic.info.fg : semantic.textPrimary;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.card,
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        borderRadius: AppRadius.card,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: iconFg),
              ),
              const SizedBox(height: 10),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
