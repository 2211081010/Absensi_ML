import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';

import '../../core/utils/image_pre_cropper.dart';
import 'liveness_models.dart';

class MlKitFaceDetectorAdapter {
  MlKitFaceDetectorAdapter({FaceDetector? detector})
      : _detector = detector ??
            FaceDetector(
              options: FaceDetectorOptions(
                enableClassification: true,
                enableTracking: true,
                minFaceSize: 0.20,
                // Mode accurate wajib agar headEulerAngleY (yaw) dihitung presisi.
                performanceMode: FaceDetectorMode.accurate,
              ),
            );

  final FaceDetector _detector;

  static const Map<DeviceOrientation, int> _orientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  Future<FaceObservation?> detectFromCameraImage({
    required CameraImage image,
    required CameraDescription camera,
    required DeviceOrientation deviceOrientation,
  }) async {
    final inputImage = _toInputImage(
      image: image,
      camera: camera,
      deviceOrientation: deviceOrientation,
    );
    if (inputImage == null) {
      return null;
    }

    final faces = await _detector.processImage(inputImage);
    final size = Size(image.width.toDouble(), image.height.toDouble());

    if (faces.isEmpty) {
      return FaceObservation(faceCount: 0, imageSize: size);
    }
    if (faces.length > 1) {
      return FaceObservation(faceCount: faces.length, imageSize: size);
    }

    final face = faces.first;
    final box = face.boundingBox;
    return FaceObservation(
      faceCount: 1,
      imageSize: size,
      boundingBox: FaceBox(
        left: box.left,
        top: box.top,
        width: box.width,
        height: box.height,
      ),
      yawDeg: face.headEulerAngleY,
      pitchDeg: face.headEulerAngleX,
      leftEyeOpenProb: face.leftEyeOpenProbability,
      rightEyeOpenProb: face.rightEyeOpenProbability,
    );
  }

  /// Mendeteksi bounding box tepat 1 wajah pada file foto hasil takePicture().
  Future<FaceObservation> detectFromFilePath(
    String filePath, {
    required Size fallbackImageSize,
  }) async {
    final inputImage = InputImage.fromFilePath(filePath);
    final faces = await _detector.processImage(inputImage);

    if (faces.isEmpty) {
      return FaceObservation(faceCount: 0, imageSize: fallbackImageSize);
    }
    if (faces.length > 1) {
      return FaceObservation(
        faceCount: faces.length,
        imageSize: fallbackImageSize,
      );
    }

    final face = faces.first;
    final box = face.boundingBox;
    return FaceObservation(
      faceCount: 1,
      imageSize: fallbackImageSize,
      boundingBox: FaceBox(
        left: box.left,
        top: box.top,
        width: box.width,
        height: box.height,
      ),
      yawDeg: face.headEulerAngleY,
      pitchDeg: face.headEulerAngleX,
      leftEyeOpenProb: face.leftEyeOpenProbability,
      rightEyeOpenProb: face.rightEyeOpenProbability,
    );
  }

  Future<void> dispose() => _detector.close();

  InputImage? _toInputImage({
    required CameraImage image,
    required CameraDescription camera,
    required DeviceOrientation deviceOrientation,
  }) {
    final rotation = _resolveRotation(camera, deviceOrientation);
    if (rotation == null) {
      return null;
    }

    final size = Size(image.width.toDouble(), image.height.toDouble());

    if (defaultTargetPlatform == TargetPlatform.iOS) {
      if (image.planes.isEmpty) return null;
      final plane = image.planes.first;
      return InputImage.fromBytes(
        bytes: plane.bytes,
        metadata: InputImageMetadata(
          size: size,
          rotation: rotation,
          format: InputImageFormat.bgra8888,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
    }

    // Android: dukung langsung NV21 (1 plane) atau konversi YUV_420_888 (3 planes) ke NV21.
    if (image.planes.length == 1) {
      final plane = image.planes.first;
      return InputImage.fromBytes(
        bytes: plane.bytes,
        metadata: InputImageMetadata(
          size: size,
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: plane.bytesPerRow,
        ),
      );
    }

    if (image.planes.length >= 3) {
      final nv21Bytes = _yuv420ToNv21(image);
      return InputImage.fromBytes(
        bytes: nv21Bytes,
        metadata: InputImageMetadata(
          size: size,
          rotation: rotation,
          format: InputImageFormat.nv21,
          bytesPerRow: image.width,
        ),
      );
    }

    return null;
  }

  InputImageRotation? _resolveRotation(
    CameraDescription camera,
    DeviceOrientation deviceOrientation,
  ) {
    final sensorOrientation = camera.sensorOrientation;
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return InputImageRotationValue.fromRawValue(sensorOrientation);
    }

    final compensation = _orientations[deviceOrientation];
    if (compensation == null) {
      return null;
    }

    final angle = camera.lensDirection == CameraLensDirection.front
        ? (sensorOrientation + compensation) % 360
        : (sensorOrientation - compensation + 360) % 360;

    return InputImageRotationValue.fromRawValue(angle);
  }

  Uint8List _yuv420ToNv21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final out = Uint8List(width * height + (width * height ~/ 2));
    var offset = 0;

    for (var row = 0; row < height; row++) {
      final rowStart = row * yPlane.bytesPerRow;
      out.setRange(offset, offset + width, yPlane.bytes, rowStart);
      offset += width;
    }

    final uvHeight = height ~/ 2;
    final uvWidth = width ~/ 2;
    final uvPixelStride = uPlane.bytesPerPixel ?? 1;
    final vPixelStride = vPlane.bytesPerPixel ?? 1;

    for (var row = 0; row < uvHeight; row++) {
      final uRowStart = row * uPlane.bytesPerRow;
      final vRowStart = row * vPlane.bytesPerRow;
      for (var col = 0; col < uvWidth; col++) {
        // Format NV21: V lalu U secara interleaved.
        out[offset++] = vPlane.bytes[vRowStart + (col * vPixelStride)];
        out[offset++] = uPlane.bytes[uRowStart + (col * uvPixelStride)];
      }
    }

    return out;
  }
}
