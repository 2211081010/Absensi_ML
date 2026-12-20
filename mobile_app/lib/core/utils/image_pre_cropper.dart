import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

class FaceBox {
  const FaceBox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;
}

class PreCropResult {
  const PreCropResult({
    required this.bytes,
    required this.width,
    required this.height,
    required this.originalWidth,
    required this.originalHeight,
    required this.cropWidth,
    required this.cropHeight,
  });

  final Uint8List bytes;
  final int width;
  final int height;
  final int originalWidth;
  final int originalHeight;
  final int cropWidth;
  final int cropHeight;
}

/// Utilitas loose pre-crop untuk mendukung CNN Anti-Spoofing (MiniFASNet) & ArcFace:
/// - Margin ~40%-60% dari bounding box wajah (rasio potret)
/// - Dimensi maksimum <= 480x640 px
/// - Ukuran JPEG < 150 KB
class ImagePreCropper {
  const ImagePreCropper._();

  static const int maxWidth = 480;
  static const int maxHeight = 640;
  static const int maxBytes = 150 * 1024;
  static const double minMarginRatio = 0.40;
  static const double maxMarginRatio = 0.60;

  static PreCropResult processBytes({
    required Uint8List imageBytes,
    required FaceBox faceBox,
    double marginRatio = 0.50,
  }) {
    final decoded = img.decodeImage(imageBytes);
    if (decoded == null) {
      throw const FormatException('Gagal mendekode citra JPEG/PNG.');
    }

    final oriented = img.bakeOrientation(decoded);
    final origW = oriented.width;
    final origH = oriented.height;

    final clampedMargin = marginRatio.clamp(minMarginRatio, maxMarginRatio);
    final padX = faceBox.width * clampedMargin;
    final padY = faceBox.height * clampedMargin;

    var cropW = faceBox.width + (padX * 2);
    var cropH = faceBox.height + (padY * 2);

    // Pertahankan rasio potret 3:4 agar konsisten dengan batas 480x640.
    const targetRatio = 3.0 / 4.0;
    if (cropW / cropH > targetRatio) {
      cropH = cropW / targetRatio;
    } else {
      cropW = cropH * targetRatio;
    }

    cropW = math.min(cropW, origW.toDouble());
    cropH = math.min(cropH, origH.toDouble());

    final centerX = faceBox.left + (faceBox.width / 2.0);
    final centerY = faceBox.top + (faceBox.height / 2.0);

    var cropX = (centerX - (cropW / 2.0)).round();
    var cropY = (centerY - (cropH / 2.0)).round();
    final finalCropW = math.max(1, cropW.round());
    final finalCropH = math.max(1, cropH.round());

    cropX = cropX.clamp(0, math.max(0, origW - finalCropW));
    cropY = cropY.clamp(0, math.max(0, origH - finalCropH));

    final cropped = img.copyCrop(
      oriented,
      x: cropX,
      y: cropY,
      width: math.min(finalCropW, origW - cropX),
      height: math.min(finalCropH, origH - cropY),
    );

    var working = _resizeWithinBounds(cropped, maxWidth, maxHeight);
    var jpegBytes = _encodeWithinBudget(working);

    while (jpegBytes.length >= maxBytes &&
        working.width > 160 &&
        working.height > 200) {
      working = img.copyResize(
        working,
        width: (working.width * 0.85).round(),
        height: (working.height * 0.85).round(),
        interpolation: img.Interpolation.linear,
      );
      jpegBytes = _encodeWithinBudget(working);
    }

    return PreCropResult(
      bytes: jpegBytes,
      width: working.width,
      height: working.height,
      originalWidth: origW,
      originalHeight: origH,
      cropWidth: cropped.width,
      cropHeight: cropped.height,
    );
  }

  static img.Image _resizeWithinBounds(
    img.Image source,
    int maxW,
    int maxH,
  ) {
    if (source.width <= maxW && source.height <= maxH) {
      return source;
    }
    final scale = math.min(maxW / source.width, maxH / source.height);
    return img.copyResize(
      source,
      width: math.max(1, (source.width * scale).round()),
      height: math.max(1, (source.height * scale).round()),
      interpolation: img.Interpolation.linear,
    );
  }

  static Uint8List _encodeWithinBudget(img.Image image) {
    const qualities = [88, 80, 72, 64, 56, 48, 40];
    Uint8List last = Uint8List.fromList(img.encodeJpg(image, quality: 88));
    for (final q in qualities) {
      final candidate = Uint8List.fromList(img.encodeJpg(image, quality: q));
      last = candidate;
      if (candidate.length < maxBytes) {
        return candidate;
      }
    }
    return last;
  }
}
