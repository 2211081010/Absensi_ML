import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/widgets/app_buttons.dart';
import '../../../core/widgets/loading_overlay.dart';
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
        ? 'Menyiapkan sesi verifikasi wajah...'
        : 'Mengunggah & memproses data biometrik...';

    return Scaffold(
      appBar: AppBar(
        title: Text(state.mode.title),
      ),
      body: SafeArea(
        child: LoadingOverlay(
          isLoading: isOverlayLoading,
          message: overlayMessage,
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
                    ? 'Ambil 3 Pose Wajah (INITIAL)'
                    : 'Ambil 3 Pose Wajah (RE_ENROLL)',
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

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StatusBanner(
              tone: isReEnroll ? BannerTone.warning : BannerTone.info,
              title: isReEnroll
                  ? 'Pembaruan Template Wajah'
                  : 'Pendaftaran Wajah Otomatis Aktif',
              message: isReEnroll
                  ? 'Konfirmasi kata sandi akun diperlukan. Template wajah lama tetap disimpan untuk audit & rollback Admin.'
                  : 'Ambil 3 pose wajah (lurus, sedikit kiri, sedikit kanan). Setelah berhasil diverifikasi, status wajah langsung aktif.',
            ),
            const SizedBox(height: 18),
            Text(
              'Panduan Pengambilan Pose',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 10),
            const _GuideItem(
              icon: Icons.wb_sunny_outlined,
              text: 'Pastikan wajah terkena cahaya cukup dan tidak membelakangi lampu.',
            ),
            const SizedBox(height: 8),
            const _GuideItem(
              icon: Icons.person_outline,
              text: 'Pastikan hanya 1 wajah berada di dalam bingkai kamera.',
            ),
            const SizedBox(height: 8),
            const _GuideItem(
              icon: Icons.looks_3_outlined,
              text: 'Ikuti arahan 3 pose hingga kamera otomatis memotret tiap pose.',
            ),
            if (isReEnroll) ...[
              const SizedBox(height: 22),
              Text(
                'Konfirmasi Kata Sandi Akun',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              const SizedBox(height: 8),
              TextFormField(
                key: const Key('reenroll_password_field'),
                controller: passwordController,
                obscureText: obscurePassword,
                decoration: InputDecoration(
                  labelText: 'Kata Sandi Akun',
                  prefixIcon: const Icon(Icons.lock_outline),
                  border: const OutlineInputBorder(),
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
                    return 'Kata sandi wajib diisi untuk RE_ENROLL.';
                  }
                  return null;
                },
              ),
            ],
            if (state.error != null) ...[
              const SizedBox(height: 14),
              StatusBanner(
                tone: BannerTone.error,
                message: state.error!.message,
              ),
            ],
            const SizedBox(height: 24),
            PrimaryButton(
              key: const Key('start_enroll_button'),
              label: isReEnroll
                  ? 'Lanjutkan ke Kamera (RE_ENROLL)'
                  : 'Mulai Pendaftaran Wajah',
              icon: Icons.camera_alt_outlined,
              onPressed: onStart,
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          icon,
          size: 18,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodyMedium,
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
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.verified_user,
            size: 64,
            color: Color(0xFF16A34A),
          ),
          const SizedBox(height: 16),
          Text(
            state.mode == EnrollMode.initial
                ? 'Pendaftaran Wajah Berhasil!'
                : 'Pembaruan Wajah Berhasil!',
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 10),
          StatusBanner(
            tone: BannerTone.success,
            title: 'Status Wajah: ${result?.faceStatus ?? "approved"}',
            message:
                'Template #${result?.templateId ?? "-"} aktif (${result?.enrollCount ?? 0} pose, model ${result?.modelVersion ?? "-"}).',
          ),
          const SizedBox(height: 24),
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

    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          StatusBanner(
            tone: state.isAlreadyEnrolled ? BannerTone.info : BannerTone.error,
            title: 'Proses Gagal ($code)',
            message: error?.message ?? 'Terjadi kesalahan saat pendaftaran wajah.',
          ),
          const SizedBox(height: 24),
          if (state.needsPasswordAgain) ...[
            PrimaryButton(
              key: const Key('retry_password_button'),
              label: 'Perbaiki Kata Sandi',
              icon: Icons.lock_reset,
              onPressed: onRetryPassword,
            ),
          ] else if (state.isAlreadyEnrolled) ...[
            PrimaryButton(
              key: const Key('switch_reenroll_button'),
              label: 'Beralih ke Pembaruan Wajah (RE_ENROLL)',
              icon: Icons.face_retouching_natural,
              onPressed: onSwitchToReEnroll,
            ),
          ] else ...[
            PrimaryButton(
              key: const Key('retry_camera_button'),
              label: 'Ambil Ulang Kamera',
              icon: Icons.refresh,
              onPressed: onRetryCamera,
            ),
          ],
          const SizedBox(height: 10),
          SecondaryButton(
            label: 'Kembali ke Beranda',
            onPressed: onBack,
          ),
        ],
      ),
    );
  }
}
