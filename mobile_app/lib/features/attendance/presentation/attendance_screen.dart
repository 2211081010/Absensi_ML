import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/config/app_config.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/jakarta_time.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/empty_error_state.dart';
import '../../../core/widgets/loading_overlay.dart';
import '../../../core/widgets/status_badge.dart';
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

  Future<void> _showReviewSheet(
    BuildContext context,
    AttendanceController notifier,
  ) async {
    final noteController = TextEditingController();
    final submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final bottomInset = MediaQuery.of(sheetContext).viewInsets.bottom;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            AppSpacing.xl,
            AppSpacing.xs,
            AppSpacing.xl,
            bottomInset + AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ajukan Tinjauan Admin',
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Tambahkan catatan singkat (opsional) agar Admin dapat memverifikasi bukti absensi Anda.',
                style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                      color: sheetContext.semantic.textSecondary,
                    ),
              ),
              const SizedBox(height: AppSpacing.lg),
              TextField(
                controller: noteController,
                maxLines: 3,
                maxLength: 250,
                decoration: const InputDecoration(
                  labelText: 'Catatan (opsional)',
                  hintText: 'Contoh: Cahaya ruang lobby agak redup.',
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              Row(
                children: [
                  Expanded(
                    child: SecondaryButton(
                      label: 'Batal',
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PrimaryButton(
                      label: 'Kirim Pengajuan',
                      icon: Icons.send_outlined,
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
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
    final config = ref.watch(appConfigProvider);
    final isProbe = config.isEvaluationProbeActive;
    final passiveCapture = config.isPassiveFasBypassActive;

    final isOverlayLoading = state.step == AttendanceStep.loadingChallenge ||
        state.step == AttendanceStep.submitting;
    final overlayMessage = state.step == AttendanceStep.loadingChallenge
        ? 'Menyiapkan tantangan liveness...'
        : 'Memverifikasi wajah & keaslian...';
    final overlaySubtitle = state.step == AttendanceStep.loadingChallenge
        ? 'Membuat sesi aman sekali pakai'
        : 'Mencocokkan biometrik dan anti-spoofing';
    final isCameraPhase = state.step == AttendanceStep.camera ||
        state.step == AttendanceStep.submitting ||
        state.step == AttendanceStep.loadingChallenge;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isCameraPhase ? AppPalette.zinc950 : null,
        foregroundColor: isCameraPhase ? Colors.white : null,
        title: Text(type.label),
      ),
      body: SafeArea(
        child: LoadingOverlay(
          isLoading: isOverlayLoading,
          message: overlayMessage,
          subtitle: overlaySubtitle,
          child: switch (state.step) {
            AttendanceStep.loadingChallenge => const ColoredBox(
                color: AppPalette.zinc950,
                child: SizedBox.expand(),
              ),
            AttendanceStep.camera || AttendanceStep.submitting =>
              LivenessCameraView(
                mode: LivenessMode.attendance,
                challenges: state.challenge?.challenges ??
                    const [
                      LivenessChallengeType.turnLeft,
                      LivenessChallengeType.blink,
                    ],
                title: isProbe
                    ? 'Uji Sampel (${config.selectedTestLabel})'
                    : 'Verifikasi ${type.label}',
                passiveCaptureOnly: passiveCapture,
                onReportTimeoutFailure: isProbe && !passiveCapture
                    ? notifier.reportLivenessTimeoutFailure
                    : null,
                onCompleted: notifier.handleCameraCompleted,
              ),
            AttendanceStep.result => _DecisionResultView(
                state: state,
                onRetry: notifier.startSession,
                onRequestReview: () => _showReviewSheet(context, notifier),
                onGoReEnroll: () =>
                    context.push('${AppRoutes.enroll}?mode=re_enroll'),
                onDone: () => _goHome(context),
              ),
            AttendanceStep.error => _AttendanceErrorView(
                state: state,
                onRetry: notifier.startSession,
                onGoReEnroll: () =>
                    context.push('${AppRoutes.enroll}?mode=re_enroll'),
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
    final semantic = context.semantic;
    final capturedTime = formatJakartaTimeHHmm(result.capturedAt);

    final isProbeResult = result.eventId == 0;
    final (icon, tone, badgeTone, title, subtitle) = switch (result.decision) {
      DecisionZone.accept || DecisionZone.overrideApproved => (
          Icons.check_circle,
          semantic.success,
          BadgeTone.success,
          isProbeResult
              ? 'Sampel Uji Berhasil Dicatat'
              : '${state.type.label} Berhasil Dicatat',
          isProbeResult
              ? 'Tersimpan di log evaluasi tanpa mengubah kehadiran harian.'
              : 'Status ketepatan waktu: ${result.attendanceStatusLabel}.',
        ),
      DecisionZone.softReject => (
          Icons.warning_amber_rounded,
          semantic.warning,
          BadgeTone.warning,
          'Verifikasi Perlu Konfirmasi',
          'Hasil berada di zona abu-abu. Coba ulang di cahaya lebih baik atau ajukan tinjauan Admin.',
        ),
      DecisionZone.reject => (
          Icons.cancel,
          semantic.error,
          BadgeTone.error,
          'Wajah Tidak Cocok',
          result.reasonCode == 'FACE_MISMATCH'
              ? 'Kemiripan wajah belum memenuhi batas verifikasi. Silakan coba ulang.'
              : 'Verifikasi wajah ditolak. Silakan coba ulang.',
        ),
    };

    return SingleChildScrollView(
      padding: AppSpacing.screenPadding,
      child: Column(
        children: [
          const SizedBox(height: AppSpacing.md),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.72, end: 1.0),
            duration: AppDurations.slow,
            curve: Curves.elasticOut,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: tone.bg,
                shape: BoxShape.circle,
                border: Border.all(color: tone.border, width: 2),
              ),
              child: Icon(icon, size: 42, color: tone.solid),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            title,
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.sm),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              StatusBadge(
                label: result.decision.label,
                tone: badgeTone,
                showDot: true,
                monospace: true,
              ),
              if (result.reasonCode != null && result.reasonCode!.isNotEmpty)
                StatusBadge(
                  label: result.reasonCode!,
                  tone: BadgeTone.neutral,
                  monospace: true,
                ),
              if (capturedTime != null)
                StatusBadge(
                  label: '$capturedTime WIB',
                  icon: Icons.schedule,
                  tone: BadgeTone.neutral,
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          StatusBanner(
            tone: switch (badgeTone) {
              BadgeTone.success => BannerTone.success,
              BadgeTone.warning => BannerTone.warning,
              BadgeTone.error => BannerTone.error,
              _ => BannerTone.info,
            },
            message: subtitle,
            compact: true,
          ),
          const SizedBox(height: AppSpacing.lg),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Ringkasan Skor Verifikasi',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _ScoreBarRow(
                    label: 'Skor Kemiripan (Cosine)',
                    valueText: _fmtScore(result.cosineSimilarity),
                    value: result.cosineSimilarity,
                    color: tone.solid,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  _ScoreBarRow(
                    label: 'Skor Anti-Spoofing (FAS)',
                    valueText: _fmtScore(result.fasScore),
                    value: result.fasScore,
                    color: semantic.info.solid,
                  ),
                  if (result.attendanceStatus != null) ...[
                    const Divider(height: 24),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Ketepatan Waktu',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(color: semantic.textSecondary),
                          ),
                        ),
                        StatusBadge(
                          label: result.attendanceStatusLabel,
                          tone: result.attendanceStatus == 'on_time'
                              ? BadgeTone.success
                              : BadgeTone.warning,
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (state.reviewError != null) ...[
            const SizedBox(height: AppSpacing.md),
            StatusBanner(
              tone: BannerTone.error,
              message: state.reviewError!,
              compact: true,
            ),
          ],
          if (state.reviewSubmitted) ...[
            const SizedBox(height: AppSpacing.md),
            const StatusBanner(
              tone: BannerTone.info,
              title: 'Tinjauan Admin Diajukan',
              message:
                  'Permintaan sudah tercatat. Tunggu konfirmasi Admin pada Web Admin.',
              compact: true,
            ),
          ],
          if (result.suggestReEnrollment) ...[
            const SizedBox(height: AppSpacing.md),
            const StatusBanner(
              tone: BannerTone.warning,
              title: 'Saran Pembaruan Wajah',
              message:
                  'Skor kemiripan mulai menurun. Pertimbangkan memperbarui data wajah Anda.',
              compact: true,
            ),
          ],
          const SizedBox(height: AppSpacing.xl),
          if (result.decision == DecisionZone.softReject) ...[
            PrimaryButton(
              key: const Key('attendance_retry_button'),
              label: isProbeResult
                  ? 'Ambil Sampel Uji Berikutnya'
                  : 'Coba Ulang Verifikasi',
              icon: Icons.refresh,
              onPressed: onRetry,
            ),
            if (!isProbeResult) ...[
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
            ],
            if (result.suggestReEnrollment) ...[
              const SizedBox(height: 10),
              SecondaryButton(
                key: const Key('suggest_reenroll_button'),
                label: 'Perbarui Data Wajah',
                icon: Icons.face_retouching_natural,
                onPressed: onGoReEnroll,
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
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
            if (isProbeResult) ...[
              PrimaryButton(
                key: const Key('probe_next_sample_button'),
                label: 'Ambil Sampel Uji Berikutnya',
                icon: Icons.camera_front_outlined,
                onPressed: onRetry,
              ),
              const SizedBox(height: 10),
              SecondaryButton(
                label: 'Kembali ke Beranda',
                icon: Icons.home_outlined,
                onPressed: onDone,
              ),
            ] else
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

class _ScoreBarRow extends StatelessWidget {
  const _ScoreBarRow({
    required this.label,
    required this.valueText,
    required this.value,
    required this.color,
  });

  final String label;
  final String valueText;
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final ratio = (value ?? 0).clamp(0.0, 1.0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: semantic.textSecondary,
                    ),
              ),
            ),
            Text(
              valueText,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: kTabularFigures,
                  ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.pill),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: ratio),
            duration: AppDurations.slow,
            curve: Curves.easeOutCubic,
            builder: (context, animatedVal, _) => LinearProgressIndicator(
              value: value == null ? 0 : animatedVal,
              minHeight: 8,
              color: color,
              backgroundColor: semantic.surfaceSubtle,
            ),
          ),
        ),
      ],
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

    final friendlyTitle = switch (code) {
      'SPOOF_DETECTED' => 'Verifikasi Anti-Spoofing Gagal',
      'LIVENESS_FAILED' => 'Gerakan Liveness Belum Terpenuhi',
      'NO_FACE_DETECTED' => 'Wajah Tidak Terdeteksi',
      'MULTIPLE_FACES' => 'Terdeteksi Lebih dari 1 Wajah',
      'LOW_FACE_QUALITY' => 'Kualitas Foto Belum Memadai',
      'SERVICE_TIMEOUT' => 'Server Sedang Lambat',
      'HOLIDAY' => 'Hari Libur Aktif',
      'NON_WORKING_DAY' => 'Bukan Hari Kerja',
      'TEMPLATE_VERSION_MISMATCH' => 'Template Wajah Perlu Diperbarui',
      _ => 'Absensi Belum Berhasil',
    };

    return SingleChildScrollView(
      child: EmptyErrorState(
        icon: error?.isTimeout == true
            ? Icons.schedule
            : Icons.error_outline,
        tone: error?.isTimeout == true ? BadgeTone.warning : BadgeTone.error,
        title: friendlyTitle,
        codeLabel: code,
        message: error?.message ?? 'Terjadi kesalahan saat memproses absensi.',
        primaryActionKey: Key(
          isVersionMismatch ? 'error_reenroll_button' : 'error_retry_button',
        ),
        primaryActionLabel:
            isVersionMismatch ? 'Perbarui Data Wajah' : 'Coba Lagi',
        primaryActionIcon:
            isVersionMismatch ? Icons.face_retouching_natural : Icons.refresh,
        onPrimaryAction: isVersionMismatch ? onGoReEnroll : onRetry,
        secondaryActionLabel: 'Kembali ke Beranda',
        onSecondaryAction: onDone,
      ),
    );
  }
}
