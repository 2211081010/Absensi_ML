import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Menggambar overlay gelap dengan potongan oval (*cutout scrim*) dan
/// busur progres verifikasi di sekeliling panduan wajah.
class FaceGuideOverlayPainter extends CustomPainter {
  FaceGuideOverlayPainter({
    required this.borderColor,
    required this.progress,
    this.scrimColor = const Color(0x9E09090B),
    this.ovalWidthFactor = 0.66,
    this.ovalHeightRatio = 1.32,
  });

  final Color borderColor;
  final double progress;
  final Color scrimColor;
  final double ovalWidthFactor;
  final double ovalHeightRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final maxOvalWidth = math.min(size.width * ovalWidthFactor, 260.0);
    final ovalWidth = math.max(160.0, maxOvalWidth);
    final ovalHeight = math.min(ovalWidth * ovalHeightRatio, size.height * 0.68);
    final center = Offset(size.width / 2, size.height * 0.47);
    final ovalRect = Rect.fromCenter(
      center: center,
      width: ovalWidth,
      height: ovalHeight,
    );

    final backgroundPath = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));
    final cutoutPath = Path()..addOval(ovalRect);
    final scrimPath =
        Path.combine(PathOperation.difference, backgroundPath, cutoutPath);

    canvas.drawPath(scrimPath, Paint()..color = scrimColor);

    // Garis panduan tipis dasar.
    final trackPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = Colors.white.withValues(alpha: 0.28);
    canvas.drawOval(ovalRect, trackPaint);

    // Garis status aktif.
    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..color = borderColor.withValues(alpha: 0.9);
    canvas.drawOval(ovalRect.inflate(2), borderPaint);

    // Busur progres lembut mengelilingi oval.
    final clampedProgress = progress.clamp(0.0, 1.0);
    if (clampedProgress > 0.01) {
      final progressPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5.0
        ..strokeCap = StrokeCap.round
        ..color = borderColor;
      canvas.drawArc(
        ovalRect.inflate(9),
        -math.pi / 2,
        2 * math.pi * clampedProgress,
        false,
        progressPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant FaceGuideOverlayPainter oldDelegate) {
    return oldDelegate.borderColor != borderColor ||
        (oldDelegate.progress - progress).abs() > 0.005 ||
        oldDelegate.scrimColor != scrimColor;
  }
}
