import 'dart:typed_data';

import 'package:absensi_wajah/core/utils/image_pre_cropper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  group('ImagePreCropper', () {
    test(
        'crops with loose 40-60% margin, clamps within <= 480x640, and keeps JPEG < 150KB',
        () {
      // Buat citra 1080x1920 dengan pola noise deterministik agar uji ukuran nyata.
      final synthetic = img.Image(width: 1080, height: 1920);
      for (var y = 0; y < synthetic.height; y += 2) {
        for (var x = 0; x < synthetic.width; x += 2) {
          synthetic.setPixelRgb(
            x,
            y,
            (x * 7 + y) % 255,
            (y * 5 + x) % 255,
            (x + y * 3) % 255,
          );
        }
      }
      final inputBytes = Uint8List.fromList(img.encodeJpg(synthetic, quality: 92));

      final result = ImagePreCropper.processBytes(
        imageBytes: inputBytes,
        faceBox: const FaceBox(left: 340, top: 600, width: 400, height: 500),
        marginRatio: 0.50,
      );

      expect(result.width, lessThanOrEqualTo(ImagePreCropper.maxWidth));
      expect(result.height, lessThanOrEqualTo(ImagePreCropper.maxHeight));
      expect(result.bytes.length, lessThan(ImagePreCropper.maxBytes));
      // Pastikan loose crop jauh lebih besar dari wajah asli (400x500).
      expect(result.cropWidth, greaterThan(400));
      expect(result.cropHeight, greaterThan(500));
    });

    test('handles face near edge of frame without throwing range errors', () {
      final small = img.Image(width: 300, height: 400);
      img.fill(small, color: img.ColorRgb8(180, 140, 120));
      final inputBytes = Uint8List.fromList(img.encodeJpg(small, quality: 90));

      final result = ImagePreCropper.processBytes(
        imageBytes: inputBytes,
        faceBox: const FaceBox(left: 0, top: 0, width: 180, height: 220),
        marginRatio: 0.60,
      );

      expect(result.width, lessThanOrEqualTo(300));
      expect(result.height, lessThanOrEqualTo(400));
      expect(result.bytes.length, lessThan(ImagePreCropper.maxBytes));
    });
  });
}
