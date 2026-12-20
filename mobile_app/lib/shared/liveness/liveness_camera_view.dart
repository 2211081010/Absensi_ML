import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../../core/widgets/app_buttons.dart';
import '../../core/widgets/status_banner.dart';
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
  });

  final LivenessMode mode;
  final ValueChanged<LivenessSessionResult> onCompleted;
  final List<LivenessChallengeType> challenges;
  final int targetPoseCount;
  final String title;

  @override
  State<LivenessCameraView> createState() => _LivenessCameraViewState();
}

class _LivenessCameraViewState extends State<LivenessCameraView> {
  late final LivenessCameraController _controller;

  @override
  void initState() {
    super.initState();
    _controller = LivenessCameraController(
      mode: widget.mode,
      challenges: widget.challenges,
      targetPoseCount: widget.targetPoseCount,
      onCompleted: widget.onCompleted,
    )..initialize();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final state = _controller.state;
        final eval = state.evaluation;
        final cam = _controller.cameraController;

        final borderColor = switch (eval.step) {
          LivenessStepState.readyToCapture ||
          LivenessStepState.capturing ||
          LivenessStepState.completed =>
            const Color(0xFF16A34A),
          LivenessStepState.failed => const Color(0xFFDC2626),
          _ => eval.faceValid
              ? const Color(0xFF2563EB)
              : const Color(0xFFD97706),
        };

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: eval.remainingSeconds <= 5
                          ? const Color(0xFFFEF2F2)
                          : const Color(0xFFF4F4F5),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '${eval.remainingSeconds} dtk',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: eval.remainingSeconds <= 5
                            ? const Color(0xFFB91C1C)
                            : const Color(0xFF27272A),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(
                value: eval.progress.clamp(0.0, 1.0),
                minHeight: 6,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (state.isCameraReady &&
                          cam != null &&
                          cam.value.isInitialized)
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
                          color: Color(0xFF18181B),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: Colors.white,
                            ),
                          ),
                        ),
                      Center(
                        child: Container(
                          width: 230,
                          height: 300,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(150),
                            border: Border.all(color: borderColor, width: 3.5),
                          ),
                        ),
                      ),
                      if (widget.mode == LivenessMode.enrollment)
                        Positioned(
                          top: 14,
                          left: 14,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.65),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              'Pose ${state.capturedFrames.length + (eval.step == LivenessStepState.completed ? 0 : 1)} / ${eval.totalPoses}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusBanner(
                    tone: eval.step == LivenessStepState.failed
                        ? BannerTone.error
                        : (eval.errorCode != null
                            ? BannerTone.warning
                            : (eval.faceValid
                                ? BannerTone.success
                                : BannerTone.info)),
                    message: state.fatalError ?? eval.instruction,
                  ),
                  if (eval.step == LivenessStepState.failed) ...[
                    const SizedBox(height: 12),
                    PrimaryButton(
                      label: 'Ulangi Verifikasi Liveness',
                      icon: Icons.refresh,
                      onPressed: state.isCameraReady
                          ? _controller.retry
                          : _controller.initialize,
                    ),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
