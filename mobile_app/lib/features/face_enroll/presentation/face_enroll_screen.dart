import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/empty_error_state.dart';
import '../../../core/widgets/loading_overlay.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../core/widgets/status_banner.dart';
import '../../../shared/liveness/liveness_camera_view.dart';
import '../../../shared/liveness/liveness_models.dart';
import '../models/face_enroll_models.dart';
import 'face_enroll_providers.dart';

class FaceEnrollScreen extends ConsumerStatefulWidget {
  const FaceEnrollScreen({
    super.key,
    required this.initialMode,
  });

  final EnrollMode initialMode;

  @override
  ConsumerState<FaceEnrollScreen> createState() => _FaceEnrollScreenState();
}

class _FaceEnrollScreenState extends ConsumerState<FaceEnrollScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _startFlow(EnrollMode currentMode) {
    final notifier =
        ref.read(faceEnrollControllerProvider(widget.initialMode).notifier);
    if (currentMode == EnrollMode.reEnroll) {
      FocusScope.of(context).unfocus();
      if (!(_formKey.currentState?.validate() ?? false)) {
        return;
      }
      notifier.startCamera(password: _passwordController.text);
    } else {
      notifier.startCamera();
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(faceEnrollControllerProvider(widget.initialMode));
    final notifier =
        ref.read(faceEnrollControllerProvider(widget.initialMode).notifier);

    final isOverlayLoading = state.step == FaceEnrollStep.loadingChallenge ||
        state.step == FaceEnrollStep.submitting;
    final overlayMessage = state.step == FaceEnrollStep.loadingChallenge
        ? 'Menyiapkan sesi verifikasi...'
        : 'Memproses data biometrik...';
    final overlaySubtitle = state.step == FaceEnrollStep.loadingChallenge
        ? 'Mengambil tantangan anti-spoofing dari server'
        : 'Mengunggah 3 pose wajah ke gateway aman';
    final isCameraPhase = state.step == FaceEnrollStep.camera ||
        state.step == FaceEnrollStep.submitting;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: isCameraPhase ? AppPalette.zinc950 : null,
        foregroundColor: isCameraPhase ? Colors.white : null,
        title: Text(
          state.mode == EnrollMode.initial
              ? 'Daftar Wajah Awal'
              : 'Perbarui Data Wajah',
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: AppSpacing.md),
            child: Center(
              child: StatusBadge(
                label: state.mode.apiValue.toUpperCase(),
                tone: state.mode == EnrollMode.initial
                    ? BadgeTone.info
                    : BadgeTone.warning,
                monospace: true,
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LoadingOverlay(
          isLoading: isOverlayLoading,
          message: overlayMessage,
          subtitle: overlaySubtitle,
          child: switch (state.step) {
            FaceEnrollStep.intro || FaceEnrollStep.loadingChallenge =>
              _IntroView(
                state: state,
                formKey: _formKey,
                passwordController: _passwordController,
                obscurePassword: _obscurePassword,
                onToggleObscure: () {
                  setState(() {
                    _obscurePassword = !_obscurePassword;
                  });
                },
                onStart: () => _startFlow(state.mode),
              ),
            FaceEnrollStep.camera || FaceEnrollStep.submitting =>
              LivenessCameraView(
                mode: LivenessMode.enrollment,
                targetPoseCount: 3,
                challenges: state.challenge?.challenges ??
                    const [
                      LivenessChallengeType.turnLeft,
                      LivenessChallengeType.blink,
                    ],
                title: state.mode == EnrollMode.initial
                    ? 'Pindai 3 Pose Wajah'
                    : 'Pindai Ulang 3 Pose Wajah',
                onCompleted: notifier.handleCameraCompleted,
              ),
            FaceEnrollStep.success => _SuccessView(
                state: state,
                onDone: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
              ),
            FaceEnrollStep.error => _ErrorView(
                state: state,
                onRetryPassword: () {
                  _passwordController.clear();
                  notifier.returnToIntro();
                },
                onSwitchToReEnroll: () {
                  _passwordController.clear();
                  notifier.returnToIntro(switchToReEnroll: true);
                },
                onRetryCamera: () {
                  if (state.mode == EnrollMode.reEnroll &&
                      (state.password == null || state.password!.isEmpty)) {
                    notifier.returnToIntro();
                  } else {
                    notifier.startCamera(password: state.password);
                  }
                },
                onBack: () {
                  if (context.canPop()) {
                    context.pop();
                  } else {
                    context.go('/home');
                  }
                },
              ),
          },
        ),
      ),
    );
  }
}

class _HorizontalStepper extends StatelessWidget {
  const _HorizontalStepper({required this.activeIndex});

  final int activeIndex;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    final steps = ['Persiapan', 'Pindai 3 Pose', 'Aktif'];

    return Row(
      children: List.generate(steps.length * 2 - 1, (i) {
        if (i.isOdd) {
          final done = (i ~/ 2) < activeIndex;
          return Expanded(
            child: Container(
              height: 2,
              margin: const EdgeInsets.symmetric(horizontal: 6),
              color: done ? semantic.success.solid : semantic.border,
            ),
          );
        }

        final idx = i ~/ 2;
        final isActive = idx == activeIndex;
        final isDone = idx < activeIndex;
        final colorScheme = Theme.of(context).colorScheme;

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: isDone
                    ? semantic.success.solid
                    : isActive
                        ? colorScheme.primary
                        : semantic.surfaceSubtle,
                border: Border.all(
                  color: isDone
                      ? semantic.success.solid
                      : isActive
                          ? colorScheme.primary
                          : semantic.borderStrong,
                ),
              ),
              child: Center(
                child: isDone
                    ? const Icon(Icons.check, size: 14, color: Colors.white)
                    : Text(
                        '${idx + 1}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? colorScheme.onPrimary
                              : semantic.textMuted,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              steps[idx],
              style: TextStyle(
                fontSize: 12,
                fontWeight: isActive || isDone
                    ? FontWeight.w700
                    : FontWeight.w500,
                color: isActive || isDone
                    ? semantic.textPrimary
                    : semantic.textMuted,
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _IntroView extends StatelessWidget {
  const _IntroView({
    required this.state,
    required this.formKey,
    required this.passwordController,
    required this.obscurePassword,
    required this.onToggleObscure,
    required this.onStart,
  });

  final FaceEnrollState state;
  final GlobalKey<FormState> formKey;
  final TextEditingController passwordController;
  final bool obscurePassword;
  final VoidCallback onToggleObscure;
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final isReEnroll = state.mode == EnrollMode.reEnroll;
    final semantic = context.semantic;

    return Form(
      key: formKey,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: AppSpacing.screenPadding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _HorizontalStepper(activeIndex: 0),
                  const SizedBox(height: AppSpacing.lg),
                  StatusBanner(
                    tone: isReEnroll ? BannerTone.warning : BannerTone.info,
                    title: isReEnroll
                        ? 'Pembaruan Template Wajah'
                        : 'Aktivasi Otomatis Setelah Verifikasi',
                    message: isReEnroll
                        ? 'Verifikasi kata sandi akun diperlukan. Template wajah lama tetap disimpan sebagai arsip audit & rollback Admin.'
                        : 'Ambil 3 pose wajah (lurus, sedikit kiri, sedikit kanan). Setelah lolos uji keaslian, wajah langsung aktif untuk absensi.',
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Text(
                    '3 Pose yang Akan Diambil',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const Row(
                    children: [
                      Expanded(
                        child: _PosePreviewCard(
                          icon: Icons.face,
                          title: 'Pose 1',
                          subtitle: 'Lurus & kedip',
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: _PosePreviewCard(
                          icon: Icons.arrow_back_rounded,
                          title: 'Pose 2',
                          subtitle: 'Toleh kiri',
                        ),
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: _PosePreviewCard(
                          icon: Icons.arrow_forward_rounded,
                          title: 'Pose 3',
                          subtitle: 'Toleh kanan',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tips Hasil Optimal',
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          const SizedBox(height: AppSpacing.md),
                          const _GuideItem(
                            icon: Icons.wb_sunny_outlined,
                            text:
                                'Pastikan pencahayaan merata dan hindari membelakangi lampu.',
                          ),
                          const SizedBox(height: 10),
                          const _GuideItem(
                            icon: Icons.person_outline,
                            text:
                                'Pastikan hanya 1 wajah yang terlihat di kamera.',
                          ),
                          const SizedBox(height: 10),
                          const _GuideItem(
                            icon: Icons.camera_front_outlined,
                            text:
                                'Posisikan wajah di dalam oval hingga kamera memotret otomatis.',
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isReEnroll) ...[
                    const SizedBox(height: AppSpacing.xl),
                    Text(
                      'Konfirmasi Kata Sandi Akun',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Diperlukan untuk menjaga keamanan pembaruan biometrik.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: semantic.textSecondary,
                          ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    TextFormField(
                      key: const Key('reenroll_password_field'),
                      controller: passwordController,
                      obscureText: obscurePassword,
                      decoration: InputDecoration(
                        labelText: 'Kata Sandi Akun',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: obscurePassword
                              ? 'Tampilkan kata sandi'
                              : 'Sembunyikan kata sandi',
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                          onPressed: onToggleObscure,
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Kata sandi wajib diisi untuk pembaruan wajah.';
                        }
                        return null;
                      },
                    ),
                  ],
                  if (state.error != null) ...[
                    const SizedBox(height: AppSpacing.md),
                    StatusBanner(
                      tone: BannerTone.error,
                      message: state.error!.message,
                      compact: true,
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.xl,
              AppSpacing.md,
              AppSpacing.xl,
              AppSpacing.lg,
            ),
            decoration: BoxDecoration(
              color: Theme.of(context).scaffoldBackgroundColor,
              border: Border(top: BorderSide(color: semantic.border)),
            ),
            child: PrimaryButton(
              key: const Key('start_enroll_button'),
              label: isReEnroll
                  ? 'Lanjutkan ke Kamera'
                  : 'Mulai Pendaftaran Wajah',
              icon: Icons.camera_alt_outlined,
              onPressed: onStart,
            ),
          ),
        ],
      ),
    );
  }
}

class _PosePreviewCard extends StatelessWidget {
  const _PosePreviewCard({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: AppSpacing.md,
        ),
        child: Column(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: semantic.surfaceSubtle,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 18, color: semantic.textPrimary),
            ),
            const SizedBox(height: 6),
            Text(
              title,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            Text(
              subtitle,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 11,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuideItem extends StatelessWidget {
  const _GuideItem({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: semantic.textSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: semantic.textSecondary,
                ),
          ),
        ),
      ],
    );
  }
}

class _SuccessView extends StatelessWidget {
  const _SuccessView({
    required this.state,
    required this.onDone,
  });

  final FaceEnrollState state;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final result = state.result;
    final semantic = context.semantic;

    return Padding(
      padding: AppSpacing.screenPadding,
      child: Column(
        children: [
          const _HorizontalStepper(activeIndex: 2),
          const Spacer(),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.7, end: 1.0),
            duration: AppDurations.slow,
            curve: Curves.elasticOut,
            builder: (context, scale, child) =>
                Transform.scale(scale: scale, child: child),
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                color: semantic.success.bg,
                shape: BoxShape.circle,
                border: Border.all(color: semantic.success.border, width: 2),
              ),
              child: Icon(
                Icons.verified_user,
                size: 42,
                color: semantic.success.solid,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.lg),
          Text(
            state.mode == EnrollMode.initial
                ? 'Pendaftaran Wajah Berhasil!'
                : 'Pembaruan Wajah Berhasil!',
            style: Theme.of(context).textTheme.headlineSmall,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Data biometrik Anda sudah aktif dan siap digunakan untuk absensi harian.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: semantic.textSecondary,
                ),
          ),
          const SizedBox(height: AppSpacing.xl),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                children: [
                  _DetailRow(
                    label: 'Status Wajah',
                    value: result?.faceStatus == 'approved'
                        ? 'Aktif'
                        : (result?.faceStatus ?? 'approved'),
                    badgeTone: BadgeTone.success,
                  ),
                  const Divider(height: 20),
                  _DetailRow(
                    label: 'ID Template',
                    value: '#${result?.templateId ?? "-"}',
                    monospace: true,
                  ),
                  const Divider(height: 20),
                  _DetailRow(
                    label: 'Jumlah Pose',
                    value: '${result?.enrollCount ?? 0} pose',
                  ),
                  const Divider(height: 20),
                  _DetailRow(
                    label: 'Model AI',
                    value: result?.modelVersion ?? '-',
                    monospace: true,
                  ),
                ],
              ),
            ),
          ),
          const Spacer(),
          PrimaryButton(
            label: 'Kembali ke Beranda',
            icon: Icons.home_outlined,
            onPressed: onDone,
          ),
        ],
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.badgeTone,
    this.monospace = false,
  });

  final String label;
  final String value;
  final BadgeTone? badgeTone;
  final bool monospace;

  @override
  Widget build(BuildContext context) {
    final semantic = context.semantic;
    return Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: semantic.textSecondary,
                ),
          ),
        ),
        if (badgeTone != null)
          StatusBadge(label: value, tone: badgeTone!, showDot: true)
        else
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFamily: monospace ? 'monospace' : null,
                ),
          ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({
    required this.state,
    required this.onRetryPassword,
    required this.onSwitchToReEnroll,
    required this.onRetryCamera,
    required this.onBack,
  });

  final FaceEnrollState state;
  final VoidCallback onRetryPassword;
  final VoidCallback onSwitchToReEnroll;
  final VoidCallback onRetryCamera;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final error = state.error;
    final code = error?.errorCode ?? 'ERROR';
    final friendlyTitle = switch (code) {
      'INVALID_PASSWORD' => 'Kata Sandi Tidak Sesuai',
      'ALREADY_ENROLLED' => 'Wajah Sudah Terdaftar',
      'SPOOF_DETECTED' => 'Wajah Tidak Terverifikasi Asli',
      'LIVENESS_FAILED' => 'Verifikasi Gerakan Belum Berhasil',
      'NONCE_REPLAY_OR_EXPIRED' => 'Sesi Kedaluwarsa',
      'SERVICE_TIMEOUT' => 'Server Sedang Lambat',
      _ => 'Proses Belum Berhasil',
    };

    return SingleChildScrollView(
      child: EmptyErrorState(
        icon: state.isAlreadyEnrolled
            ? Icons.info_outline
            : Icons.error_outline,
        tone: state.isAlreadyEnrolled ? BadgeTone.info : BadgeTone.error,
        title: friendlyTitle,
        codeLabel: code,
        message: error?.message ?? 'Terjadi kesalahan saat pendaftaran wajah.',
        primaryActionKey: Key(
          state.needsPasswordAgain
              ? 'retry_password_button'
              : state.isAlreadyEnrolled
                  ? 'switch_reenroll_button'
                  : 'retry_camera_button',
        ),
        primaryActionLabel: state.needsPasswordAgain
            ? 'Perbaiki Kata Sandi'
            : state.isAlreadyEnrolled
                ? 'Beralih ke Pembaruan Wajah'
                : 'Ambil Ulang Kamera',
        primaryActionIcon: state.needsPasswordAgain
            ? Icons.lock_reset
            : state.isAlreadyEnrolled
                ? Icons.face_retouching_natural
                : Icons.refresh,
        onPrimaryAction: state.needsPasswordAgain
            ? onRetryPassword
            : state.isAlreadyEnrolled
                ? onSwitchToReEnroll
                : onRetryCamera,
        secondaryActionLabel: 'Kembali ke Beranda',
        onSecondaryAction: onBack,
      ),
    );
  }
}
