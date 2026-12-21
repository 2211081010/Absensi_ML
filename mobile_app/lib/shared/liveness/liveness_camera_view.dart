import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/widgets/app_buttons.dart';
import 'face_guide_overlay_painter.dart';
import 'liveness_camera_controller.dart';
import 'liveness_models.dart';

class LivenessCameraView extends StatefulWidget {
  const LivenessCameraView({
    super.key,
    required this.mode,
    required this.onCompleted,
    this.challenges = const [
      LivenessChallengeType.turnLeft,
      LivenessChallengeType.blink,
    ],
    this.targetPoseCount = 3,
    this.title = 'Verifikasi Wajah',
    this.passiveCaptureOnly = false,
    this.onReportTimeoutFailure,
  });

  final LivenessMode mode;
  final ValueChanged<LivenessSessionResult> onCompleted;
  final List<LivenessChallengeType> challenges;
  final int targetPoseCount;
  final String title;
  final bool passiveCaptureOnly;
  final VoidCallback? onReportTimeoutFailure;

  @override
  State<LivenessCameraView> createState() => _LivenessCameraViewState();
}

class _LivenessCameraViewState extends State<LivenessCameraView> {
  late final LivenessCameraController _controller;
  int _lastCapturedCount = 0;
  LivenessStepState? _lastStep;

  @override
  void initState() {
    super.initState();
    _controller = LivenessCameraController(
      mode: widget.mode,
      challenges: widget.challenges,
      targetPoseCount: widget.targetPoseCount,
      passiveCaptureOnly: widget.passiveCaptureOnly,
      onCompleted: widget.onCompleted,
    )
      ..addListener(_handleHaptics)
      ..initialize();
  }

  void _handleHaptics() {
    final state = _controller.state;
    if (state.capturedFrames.length > _lastCapturedCount) {
      _lastCapturedCount = state.capturedFrames.length;
      HapticFeedback.mediumImpact();
    } else if (state.capturedFrames.isEmpty) {
      _lastCapturedCount = 0;
    }

    final step = state.evaluation.step;
    if (step != _lastStep) {
      if (step == LivenessStepState.completed) {
        HapticFeedback.lightImpact();
      } else if (step == LivenessStepState.failed) {
        HapticFeedback.heavyImpact();
      }
      _lastStep = step;
    }
  }

  @override
  void dispose() {
    _controller
      ..removeListener(_handleHaptics)
      ..dispose();
    super.dispose();
  }

  IconData _cueIcon(String instruction) {
    final lower = instruction.toLowerCase();
    if (lower.contains('kiri')) return Icons.arrow_back_rounded;
    if (lower.contains('kanan')) return Icons.arrow_forward_rounded;
    if (lower.contains('kedip')) return Icons.visibility_outlined;
    if (lower.contains('atas')) return Icons.arrow_upward_rounded;
    if (lower.contains('bawah')) return Icons.arrow_downward_rounded;
    return Icons.center_focus_strong_outlined;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final state = _controller.state;
        final eval = state.evaluation;
        final cam = _controller.cameraController;
        final isUrgent = eval.remainingSeconds <= 5 &&
            eval.step != LivenessStepState.completed &&
            eval.step != LivenessStepState.failed;

        final accentColor = switch (eval.step) {
          LivenessStepState.readyToCapture ||
          LivenessStepState.capturing ||
          LivenessStepState.completed =>
            const Color(0xFF22C55E),
          LivenessStepState.failed => const Color(0xFFEF4444),
          _ => eval.faceValid
              ? const Color(0xFF3B82F6)
              : const Color(0xFFF59E0B),
        };

        return ColoredBox(
          color: AppPalette.zinc950,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Layer 1: Camera Preview (Full-bleed)
              if (state.isCameraReady && cam != null && cam.value.isInitialized)
                FittedBox(
                  fit: BoxFit.cover,
                  child: SizedBox(
                    width: cam.value.previewSize?.height ?? 480,
                    height: cam.value.previewSize?.width ?? 640,
                    child: CameraPreview(cam),
                  ),
                )
              else
                const ColoredBox(
                  color: AppPalette.zinc950,
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.6,
                        ),
                        SizedBox(height: 12),
                        Text(
                          'Menyiapkan kamera depan...',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ),

              // Layer 2: Scrim + Oval Guide Cutout + Progress Arc
              Positioned.fill(
                child: CustomPaint(
                  painter: FaceGuideOverlayPainter(
                    borderColor: accentColor,
                    progress: eval.progress,
                  ),
                ),
              ),

              // Layer 3: Top HUD Bar (judul + timer)
              Positioned(
                top: AppSpacing.md,
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    AnimatedContainer(
                      duration: AppDurations.fast,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: isUrgent
                            ? const Color(0xCCDC2626)
                            : Colors.black.withValues(alpha: 0.58),
                        borderRadius: BorderRadius.circular(AppRadius.pill),
                        border: Border.all(
                          color: isUrgent
                              ? const Color(0xFFFCA5A5)
                              : Colors.white.withValues(alpha: 0.24),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.timer_outlined,
                            size: 14,
                            color: isUrgent ? Colors.white : Colors.white70,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${eval.remainingSeconds} dtk',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: Colors.white,
                              fontFeatures: kTabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Layer 4: Bottom Guidance Panel
              Positioned(
                left: AppSpacing.lg,
                right: AppSpacing.lg,
                bottom: AppSpacing.lg,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.mode == LivenessMode.enrollment) ...[
                      _EnrollmentPoseStrip(
                        totalPoses: eval.totalPoses,
                        capturedFrames: state.capturedFrames,
                        isCompleted: eval.step == LivenessStepState.completed,
                      ),
                      const SizedBox(height: AppSpacing.md),
                    ],
                    Semantics(
                      liveRegion: true,
                      label: state.fatalError ?? eval.instruction,
                      child: AnimatedContainer(
                        duration: AppDurations.fast,
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: eval.step == LivenessStepState.failed
                              ? const Color(0xE67F1D1D)
                              : const Color(0xCC18181B),
                          borderRadius: AppRadius.card,
                          border: Border.all(
                            color: eval.step == LivenessStepState.failed
                                ? const Color(0xFFFCA5A5)
                                : accentColor.withValues(alpha: 0.65),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: accentColor.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Icon(
                                eval.step == LivenessStepState.failed
                                    ? Icons.error_outline
                                    : eval.step == LivenessStepState.completed
                                        ? Icons.check_circle_outline
                                        : _cueIcon(eval.instruction),
                                color: eval.step == LivenessStepState.failed
                                    ? const Color(0xFFFCA5A5)
                                    : accentColor,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    state.fatalError ?? eval.instruction,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w600,
                                      height: 1.32,
                                    ),
                                  ),
                                  if (eval.step != LivenessStepState.failed &&
                                      eval.step !=
                                          LivenessStepState.completed) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Pastikan wajah cukup cahaya & hanya 1 orang di bingkai.',
                                      style: TextStyle(
                                        color:
                                            Colors.white.withValues(alpha: 0.7),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (eval.step == LivenessStepState.failed) ...[
                      const SizedBox(height: AppSpacing.md),
                      PrimaryButton(
                        label: 'Ulangi Verifikasi Liveness',
                        icon: Icons.refresh,
                        onPressed: state.isCameraReady
                            ? _controller.retry
                            : _controller.initialize,
                      ),
                      if (widget.onReportTimeoutFailure != null) ...[
                        const SizedBox(height: AppSpacing.sm),
                        SecondaryButton(
                          label: 'Catat Gagal Liveness ke Log Uji',
                          icon: Icons.fact_check_outlined,
                          onPressed: widget.onReportTimeoutFailure,
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EnrollmentPoseStrip extends StatelessWidget {
  const _EnrollmentPoseStrip({
    required this.totalPoses,
    required this.capturedFrames,
    required this.isCompleted,
  });

  final int totalPoses;
  final List<CapturedLivenessFrame> capturedFrames;
  final bool isCompleted;

  @override
  Widget build(BuildContext context) {
    final labels = ['Lurus', 'Kiri', 'Kanan', 'Atas', 'Bawah'];

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(totalPoses, (index) {
        final captured = index < capturedFrames.length;
        final isActive = !isCompleted && index == capturedFrames.length;
        final frame = captured ? capturedFrames[index] : null;

        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: AppDurations.fast,
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: captured
                        ? const Color(0xFF22C55E)
                        : isActive
                            ? const Color(0xFF3B82F6)
                            : Colors.white.withValues(alpha: 0.3),
                    width: captured || isActive ? 2 : 1,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: frame != null
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.memory(
                            frame.bytes,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.check_circle,
                              color: Color(0xFF22C55E),
                              size: 20,
                            ),
                          ),
                          Positioned(
                            right: 2,
                            bottom: 2,
                            child: Container(
                              decoration: const BoxDecoration(
                                color: Color(0xFF16A34A),
                                shape: BoxShape.circle,
                              ),
                              padding: const EdgeInsets.all(2),
                              child: const Icon(
                                Icons.check,
                                size: 10,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      )
                    : Center(
                        child: Text(
                          '${index + 1}',
                          style: TextStyle(
                            color: isActive ? Colors.white : Colors.white60,
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                          ),
                        ),
                      ),
              ),
              const SizedBox(height: 4),
              Text(
                index < labels.length ? labels[index] : 'Pose ${index + 1}',
                style: TextStyle(
                  color: captured
                      ? const Color(0xFF86EFAC)
                      : isActive
                          ? Colors.white
                          : Colors.white60,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
