import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/errors/api_error.dart';
import '../../../core/router/app_router.dart';
import '../../../core/utils/jakarta_time.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/server_settings_sheet.dart';
import '../../../core/widgets/status_banner.dart';
import '../models/auth_models.dart';
import 'auth_providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Keluar dari Akun?'),
        content: const Text(
          'Sesi Anda akan diakhiri dan Anda harus masuk kembali untuk melakukan absensi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(loginControllerProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final statusAsync = ref.watch(meStatusProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Beranda Karyawan'),
        actions: [
          IconButton(
            tooltip: 'Pengaturan Server',
            icon: const Icon(Icons.settings_ethernet),
            onPressed: () => ServerSettingsSheet.show(context),
          ),
          IconButton(
            tooltip: 'Keluar',
            icon: const Icon(Icons.logout),
            onPressed: () => _confirmLogout(context, ref),
          ),
        ],
      ),
      body: SafeArea(
        child: statusAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) {
            final message = error is ApiError
                ? error.message
                : 'Gagal memuat status harian karyawan.';
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StatusBanner(
                      tone: BannerTone.error,
                      title: 'Gagal Memuat Status',
                      message: message,
                    ),
                    const SizedBox(height: 16),
                    PrimaryButton(
                      label: 'Coba Lagi',
                      icon: Icons.refresh,
                      onPressed: () => ref.invalidate(meStatusProvider),
                    ),
                  ],
                ),
              ),
            );
          },
          data: (status) => RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(meStatusProvider);
              await ref.read(meStatusProvider.future);
            },
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(20),
              children: [
                _ProfileCard(status: status),
                const SizedBox(height: 14),
                if (!status.attendanceEnabled) ...[
                  _DisabledReasonBanner(status: status),
                  const SizedBox(height: 14),
                ],
                _ScheduleAndTodayCard(status: status),
                const SizedBox(height: 20),
                PrimaryButton(
                  key: const Key('check_in_button'),
                  label: status.checkInEvent != null && !status.canCheckIn
                      ? 'Absen Masuk (Selesai)'
                      : 'Absen Masuk',
                  icon: Icons.login,
                  onPressed: status.canCheckIn
                      ? () => context.push('${AppRoutes.attendance}?type=check_in')
                      : null,
                ),
                const SizedBox(height: 10),
                PrimaryButton(
                  key: const Key('check_out_button'),
                  label: status.checkOutEvent != null && !status.canCheckOut
                      ? 'Absen Pulang (Selesai)'
                      : 'Absen Pulang',
                  icon: Icons.logout,
                  onPressed: status.canCheckOut
                      ? () => context.push('${AppRoutes.attendance}?type=check_out')
                      : null,
                ),
                const SizedBox(height: 14),
                SecondaryButton(
                  key: const Key('enroll_button'),
                  label: status.needsInitialEnroll
                      ? 'Daftar Wajah (INITIAL)'
                      : 'Perbarui Wajah (RE_ENROLL)',
                  icon: Icons.face_retouching_natural,
                  onPressed: () {
                    final mode =
                        status.needsInitialEnroll ? 'initial' : 're_enroll';
                    context.push('${AppRoutes.enroll}?mode=$mode');
                  },
                ),
                const SizedBox(height: 10),
                SecondaryButton(
                  key: const Key('history_button'),
                  label: 'Riwayat Kehadiran',
                  icon: Icons.history,
                  onPressed: () => context.push(AppRoutes.history),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ProfileCard extends StatelessWidget {
  const _ProfileCard({required this.status});

  final MeStatusResponse status;

  @override
  Widget build(BuildContext context) {
    final user = status.user;
    final (badgeLabel, badgeBg, badgeFg) = switch (status.faceStatus) {
      'approved' => (
          'Wajah Aktif',
          const Color(0xFFECFDF5),
          const Color(0xFF065F46),
        ),
      'pending_review' => (
          'Menunggu Tinjauan',
          const Color(0xFFFFFBEB),
          const Color(0xFF92400E),
        ),
      'rejected' => (
          'Wajah Ditolak',
          const Color(0xFFFEF2F2),
          const Color(0xFF991B1B),
        ),
      _ => (
          'Belum Terdaftar',
          const Color(0xFFEFF6FF),
          const Color(0xFF1E40AF),
        ),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            CircleAvatar(
              radius: 24,
              backgroundColor: Theme.of(context).colorScheme.primaryContainer,
              child: Icon(
                Icons.person,
                color: Theme.of(context).colorScheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    user.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    user.employeeNumber != null &&
                            user.employeeNumber!.isNotEmpty
                        ? '${user.employeeNumber} • ${user.email}'
                        : user.email,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      badgeLabel,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DisabledReasonBanner extends StatelessWidget {
  const _DisabledReasonBanner({required this.status});

  final MeStatusResponse status;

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
    );
  }
}

class _ScheduleAndTodayCard extends StatelessWidget {
  const _ScheduleAndTodayCard({required this.status});

  final MeStatusResponse status;

  String _formatTimeRange(String start, String end) {
    String hhmm(String raw) => raw.length >= 5 ? raw.substring(0, 5) : raw;
    return '${hhmm(start)} – ${hhmm(end)}';
  }

  String _formatEventLabel(TodayAttendanceSummary? event) {
    if (event == null) return 'Belum absen';
    final statusText = event.attendanceStatus ?? event.decision;
    final timePart = formatJakartaTimeHHmm(event.capturedAt);
    if (timePart != null) {
      return '$statusText ($timePart)';
    }
    return statusText;
  }

  @override
  Widget build(BuildContext context) {
    final schedule = status.workSchedule;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Jadwal & Status Hari Ini',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 12),
            _InfoRow(
              icon: Icons.schedule,
              label: 'Jam Kerja',
              value: _formatTimeRange(
                schedule.workStartTime,
                schedule.workEndTime,
              ),
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.login,
              label: 'Absen Masuk',
              value: _formatEventLabel(status.checkInEvent),
            ),
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.logout,
              label: 'Absen Pulang',
              value: _formatEventLabel(status.checkOutEvent),
            ),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}
