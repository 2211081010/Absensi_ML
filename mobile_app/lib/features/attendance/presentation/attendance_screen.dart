import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/loading_overlay.dart';
import '../../../core/widgets/status_banner.dart';
import '../../../shared/liveness/liveness_camera_view.dart';
import '../../../shared/liveness/liveness_models.dart';
import '../models/attendance_models.dart';
import 'attendance_providers.dart';

class AttendanceScreen extends ConsumerWidget {
  const AttendanceScreen({
    super.key,
    required this.type,
  });

  final AttendanceType type;

  Future<void> _showReviewDialog(
    BuildContext context,
    AttendanceController notifier,
  ) async {
    final noteController = TextEditingController();
    final submitted = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Ajukan Review Admin'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Kirim catatan singkat (opsional) agar Admin dapat meninjau bukti absensi ini.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: noteController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Catatan (opsional)',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Kirim Pengajuan'),
          ),
        ],
      ),
    );

    if (submitted == true) {
      await notifier.submitReviewRequest(note: noteController.text);
    }
    noteController.dispose();
  }

  void _goHome(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.home);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(attendanceControllerProvider(type));
    final notifier = ref.read(attendanceControllerProvider(type).notifier);

    final isOverlayLoading = state.step == AttendanceStep.loadingChallenge ||
        state.step == AttendanceStep.submitting;
    final overlayMessage = state.step == AttendanceStep.loadingChallenge
        ? 'Menyiapkan tantangan liveness...'
        : 'Memverifikasi wajah & anti-spoofing...';

    return Scaffold(
      appBar: AppBar(
        title: Text(type.label),
      ),
      body: SafeArea(
        child: LoadingOverlay(
          isLoading: isOverlayLoading,
          message: overlayMessage,
          child: switch (state.step) {
            AttendanceStep.loadingChallenge => const SizedBox.expand(),
            AttendanceStep.camera || AttendanceStep.submitting =>
              LivenessCameraView(
                mode: LivenessMode.attendance,
                challenges: state.challenge?.challenges ??
                    const [
                      LivenessChallengeType.turnLeft,
                      LivenessChallengeType.blink,
                    ],
                title: 'Verifikasi ${type.label}',
                onCompleted: notifier.handleCameraCompleted,
              ),
            AttendanceStep.result => _DecisionResultView(
                state: state,
                onRetry: notifier.startSession,
                onRequestReview: () => _showReviewDialog(context, notifier),
                onGoReEnroll: () => context.push('${AppRoutes.enroll}?mode=re_enroll'),
                onDone: () => _goHome(context),
              ),
            AttendanceStep.error => _AttendanceErrorView(
                state: state,
                onRetry: notifier.startSession,
                onGoReEnroll: () => context.push('${AppRoutes.enroll}?mode=re_enroll'),
                onDone: () => _goHome(context),
              ),
          },
        ),
      ),
    );
  }
}

class _DecisionResultView extends StatelessWidget {
  const _DecisionResultView({
    required this.state,
    required this.onRetry,
    required this.onRequestReview,
    required this.onGoReEnroll,
    required this.onDone,
  });

  final AttendanceState state;
  final VoidCallback onRetry;
  final VoidCallback onRequestReview;
  final VoidCallback onGoReEnroll;
  final VoidCallback onDone;

  String _fmtScore(double? v) => v == null ? '-' : v.toStringAsFixed(3);

  @override
  Widget build(BuildContext context) {
    final result = state.result!;
    final (icon, iconColor, tone, title, subtitle) = switch (result.decision) {
      DecisionZone.accept || DecisionZone.overrideApproved => (
          Icons.check_circle,
          const Color(0xFF16A34A),
          BannerTone.success,
          '${state.type.label} Diterima (ACCEPT)',
          'Status ketepatan waktu: ${result.attendanceStatusLabel}.',
        ),
      DecisionZone.softReject => (
          Icons.warning_amber_rounded,
          const Color(0xFFD97706),
          BannerTone.warning,
          'Verifikasi Ragu-Ragu (SOFT_REJECT)',
          'Wajah berada di zona abu-abu. Anda dapat mencoba ulang di cahaya lebih baik atau mengajukan review Admin.',
        ),
      DecisionZone.reject => (
          Icons.cancel,
          const Color(0xFFDC2626),
          BannerTone.error,
          'Wajah Tidak Cocok (REJECT)',
          result.reasonCode == 'FACE_MISMATCH'
              ? 'Kemiripan wajah di bawah batas (FACE_MISMATCH). Silakan coba ulang.'
              : 'Verifikasi wajah ditolak. Silakan coba ulang.',
        ),
    };

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          const SizedBox(height: 16),
          Icon(icon, size: 64, color: iconColor),
          const SizedBox(height: 14),
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          StatusBanner(tone: tone, message: subtitle),
          const SizedBox(height: 14),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _ScoreRow(
                    label: 'Keputusan',
                    value: result.decision.label,
                  ),
                  const SizedBox(height: 8),
                  _ScoreRow(
                    label: 'Skor Kemiripan (Cosine)',
                    value: _fmtScore(result.cosineSimilarity),
                  ),
                  const SizedBox(height: 8),
                  _ScoreRow(
                    label: 'Skor Anti-Spoofing (FAS)',
                    value: _fmtScore(result.fasScore),
                  ),
                  if (result.attendanceStatus != null) ...[
                    const SizedBox(height: 8),
                    _ScoreRow(
                      label: 'Ketepatan Waktu',
                      value: result.attendanceStatusLabel,
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (state.reviewError != null) ...[
            const SizedBox(height: 12),
            StatusBanner(tone: BannerTone.error, message: state.reviewError!),
          ],
          if (state.reviewSubmitted) ...[
            const SizedBox(height: 12),
            const StatusBanner(
              tone: BannerTone.info,
              title: 'Review Admin Diajukan',
              message:
                  'Permintaan peninjauan sudah tercatat. Tunggu konfirmasi Admin pada Web Admin.',
            ),
          ],
          if (result.suggestReEnrollment) ...[
            const SizedBox(height: 12),
            const StatusBanner(
              tone: BannerTone.warning,
              title: 'Saran Pembaruan Wajah',
              message:
                  'Skor kemiripan mulai menurun. Pertimbangkan melakukan RE_ENROLL mandiri.',
            ),
          ],
          const SizedBox(height: 22),
          if (result.decision == DecisionZone.softReject) ...[
            PrimaryButton(
              key: const Key('attendance_retry_button'),
              label: 'Coba Ulang Verifikasi',
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              key: const Key('request_review_button'),
              label: state.reviewSubmitted
                  ? 'Review Sudah Diajukan'
                  : 'Ajukan Review Admin',
              icon: Icons.support_agent,
              isLoading: state.isSubmittingReview,
              onPressed: state.reviewSubmitted ? null : onRequestReview,
            ),
            if (result.suggestReEnrollment) ...[
              const SizedBox(height: 10),
              SecondaryButton(
                key: const Key('suggest_reenroll_button'),
                label: 'Perbarui Wajah (RE_ENROLL)',
                icon: Icons.face_retouching_natural,
                onPressed: onGoReEnroll,
              ),
            ],
            const SizedBox(height: 10),
            TextButton(
              onPressed: onDone,
              child: const Text('Kembali ke Beranda'),
            ),
          ] else if (result.decision == DecisionZone.reject) ...[
            PrimaryButton(
              key: const Key('attendance_retry_button'),
              label: 'Coba Ulang Verifikasi',
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: 'Kembali ke Beranda',
              onPressed: onDone,
            ),
          ] else ...[
            PrimaryButton(
              label: 'Kembali ke Beranda',
              icon: Icons.home_outlined,
              onPressed: onDone,
            ),
          ],
        ],
      ),
    );
  }
}

class _AttendanceErrorView extends StatelessWidget {
  const _AttendanceErrorView({
    required this.state,
    required this.onRetry,
    required this.onGoReEnroll,
    required this.onDone,
  });

  final AttendanceState state;
  final VoidCallback onRetry;
  final VoidCallback onGoReEnroll;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final error = state.error;
    final code = error?.errorCode ?? 'ERROR';
    final isVersionMismatch = code == 'TEMPLATE_VERSION_MISMATCH';

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          StatusBanner(
            tone: error?.isTimeout == true ? BannerTone.warning : BannerTone.error,
            title: 'Absensi Gagal ($code)',
            message: error?.message ?? 'Terjadi kesalahan saat memproses absensi.',
          ),
          const SizedBox(height: 24),
          if (isVersionMismatch) ...[
            PrimaryButton(
              key: const Key('error_reenroll_button'),
              label: 'Perbarui Wajah (RE_ENROLL)',
              icon: Icons.face_retouching_natural,
              onPressed: onGoReEnroll,
            ),
          ] else ...[
            PrimaryButton(
              key: const Key('error_retry_button'),
              label: 'Coba Lagi',
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
          ],
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'Kembali ke Beranda',
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}

class _ScoreRow extends StatelessWidget {
  const _ScoreRow({
    required this.label,
    required this.value,
  });

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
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
                fontWeight: FontWeight.w700,
              ),
        ),
      ],
    );
  }
}
