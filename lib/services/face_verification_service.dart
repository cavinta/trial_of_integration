import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';

import 'package:crypto/crypto.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:tflite_flutter/tflite_flutter.dart';

import '../models/face_verification_models.dart';
import 'ocr_service.dart';

typedef IdDocumentValidator = Future<IdDocumentValidationResult> Function(
  File idCardImage,
);

abstract class FaceVerificationService {
  Future<IdFaceCaptureResult> extractIdFace(
    File capturedIdImage, {
    Rect? normalizedCardRect,
  });

  Future<FaceVerificationResult> verifyLiveFace({
    required IdFaceCaptureResult idFace,
    required File liveSelfieImage,
    bool livenessVerified = false,
  });

  Future<void> clearTemporaryFiles(List<File?> files);

  Future<void> dispose();
}

/// Abstracts neural face embedding inference so production code runs offline
/// MobileFaceNet via TensorFlow Lite while tests can inject deterministic fakes.
abstract class FaceEmbedder {
  int get inputSize;

  Future<Float32List?> embedAlignedFace(img.Image alignedRgbImage);

  Future<void> dispose();
}

class FaceModelUnavailableException implements Exception {
  final String message;

  const FaceModelUnavailableException(this.message);

  @override
  String toString() => message;
}

/// Offline TensorFlow Lite embedder for MobileFaceNet (`112x112` RGB -> 192-D).
class TfliteMobileFaceNetEmbedder implements FaceEmbedder {
  static const String defaultModelAsset = 'assets/models/mobilefacenet.tflite';
  static const int expectedInputSize = 112;

  final String modelAsset;
  final int numThreads;

  Interpreter? _interpreter;
  Future<Interpreter>? _loadingFuture;
  int _inputSize = expectedInputSize;
  int _embeddingSize = 192;
  TensorType _inputType = TensorType.float32;
  TensorType _outputType = TensorType.float32;

  TfliteMobileFaceNetEmbedder({
    this.modelAsset = defaultModelAsset,
    this.numThreads = 2,
  });

  @override
  int get inputSize => _inputSize;

  Future<Interpreter> _ensureInterpreter() async {
    final existing = _interpreter;
    if (existing != null && !existing.isDeleted) {
      return existing;
    }

    final inFlight = _loadingFuture;
    if (inFlight != null) return inFlight;

    final future = _loadInterpreter();
    _loadingFuture = future;
    try {
      return await future;
    } finally {
      _loadingFuture = null;
    }
  }

  Future<Interpreter> _loadInterpreter() async {
    InterpreterOptions? options;
    try {
      options = InterpreterOptions()..threads = numThreads;
      final interpreter = await Interpreter.fromAsset(
        modelAsset,
        options: options,
      );
      options.delete();
      options = null;

      final inputTensor = interpreter.getInputTensor(0);
      final outputTensor = interpreter.getOutputTensor(0);
      final inputShape = inputTensor.shape;
      if (inputShape.length != 4 ||
          inputShape[1] != inputShape[2] ||
          inputShape[3] != 3) {
        interpreter.close();
        throw FaceModelUnavailableException(
          'Unsupported face embedding input shape $inputShape in $modelAsset.',
        );
      }

      _inputSize = inputShape[1];
      _inputType = inputTensor.type;
      _outputType = outputTensor.type;
      _embeddingSize = outputTensor.numElements();
      _interpreter = interpreter;
      return interpreter;
    } on FaceModelUnavailableException {
      options?.delete();
      rethrow;
    } catch (e) {
      options?.delete();
      throw FaceModelUnavailableException(
        'Could not load on-device face model ($modelAsset): $e',
      );
    }
  }

  @override
  Future<Float32List?> embedAlignedFace(img.Image alignedRgbImage) async {
    final interpreter = await _ensureInterpreter();
    final targetSize = _inputSize;
    final prepared = (alignedRgbImage.width == targetSize &&
            alignedRgbImage.height == targetSize)
        ? alignedRgbImage
        : img.copyResize(
            alignedRgbImage,
            width: targetSize,
            height: targetSize,
            interpolation: img.Interpolation.linear,
          );

    final Object inputBuffer;
    if (_inputType == TensorType.uint8) {
      final bytes = Uint8List(targetSize * targetSize * 3);
      var idx = 0;
      for (var y = 0; y < targetSize; y++) {
        for (var x = 0; x < targetSize; x++) {
          final p = prepared.getPixel(x, y);
          bytes[idx++] = p.r.toInt().clamp(0, 255);
          bytes[idx++] = p.g.toInt().clamp(0, 255);
          bytes[idx++] = p.b.toInt().clamp(0, 255);
        }
      }
      inputBuffer = bytes;
    } else {
      final floats = Float32List(targetSize * targetSize * 3);
      var idx = 0;
      for (var y = 0; y < targetSize; y++) {
        for (var x = 0; x < targetSize; x++) {
          final p = prepared.getPixel(x, y);
          floats[idx++] = (p.r.toDouble() - 127.5) / 128.0;
          floats[idx++] = (p.g.toDouble() - 127.5) / 128.0;
          floats[idx++] = (p.b.toDouble() - 127.5) / 128.0;
        }
      }
      inputBuffer = floats.buffer;
    }

    if (_outputType != TensorType.float32) {
      throw FaceModelUnavailableException(
        'Unsupported output tensor type $_outputType in $modelAsset.',
      );
    }

    final outputFloats = Float32List(_embeddingSize);
    interpreter.run(inputBuffer, outputFloats.buffer);
    return FaceComparisonEngine.l2Normalize(outputFloats);
  }

  @override
  Future<void> dispose() async {
    final interpreter = _interpreter;
    _interpreter = null;
    if (interpreter != null && !interpreter.isDeleted) {
      try {
        interpreter.close();
      } catch (_) {
        // Ignore teardown errors when native resources are already released.
      }
    }
  }
}

/// On-device face detection, quality gating, 5-point similarity alignment,
/// deep MobileFaceNet embedding extraction, and cosine similarity verification.
class MlKitFaceVerificationService implements FaceVerificationService {
  FaceDetector? _accurateDetector;
  FaceDetector? _fastGuidanceDetector;
  final FaceEmbedder _embedder;
  final bool _ownsEmbedder;
  final IdDocumentValidator _validateIdDocument;

  MlKitFaceVerificationService({
    FaceDetector? faceDetector,
    FaceDetector? guidanceFaceDetector,
    FaceEmbedder? embedder,
    IdDocumentValidator? idDocumentValidator,
  })  : _accurateDetector = faceDetector,
        _fastGuidanceDetector = guidanceFaceDetector,
        _embedder = embedder ?? TfliteMobileFaceNetEmbedder(),
        _ownsEmbedder = embedder == null,
        _validateIdDocument =
            idDocumentValidator ?? OcrService.instance.validateSupportedIdImage;

  FaceDetector get _detector => _accurateDetector ??= FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.accurate,
          enableLandmarks: true,
          enableContours: false,
          enableClassification: true,
          minFaceSize: 0.08,
        ),
      );

  /// Fast detector intended for throttled live camera stream guidance & blink
  /// liveness checks on [LiveFaceVerificationScreen].
  FaceDetector get guidanceDetector => _fastGuidanceDetector ??= FaceDetector(
        options: FaceDetectorOptions(
          performanceMode: FaceDetectorMode.fast,
          enableLandmarks: true,
          enableContours: false,
          enableClassification: true,
          minFaceSize: 0.18,
        ),
      );

  @override
  Future<IdFaceCaptureResult> extractIdFace(
    File capturedIdImage, {
    Rect? normalizedCardRect,
  }) async {
    File? idCardFile;
    File? croppedFaceFile;
    try {
      final prepared = await _prepareUprightImage(
        capturedIdImage,
        tempPrefix: 'ridewise_id_card',
        normalizedCropRect: normalizedCardRect,
        maxDimension: 1600,
      );
      if (prepared == null) {
        return IdFaceCaptureResult.failure(
          'Could not read the captured ID image. Please try again.',
        );
      }

      idCardFile = prepared.file;
      final cardQuality = FaceComparisonEngine.assessCardImageQuality(
        prepared.image,
      );
      if (!cardQuality.isAcceptable) {
        await _safeDelete(idCardFile);
        return IdFaceCaptureResult.failure(cardQuality.reason!);
      }

      final inputImage = InputImage.fromFile(idCardFile);
      final faces = await _detector.processImage(inputImage);

      final selection = FaceComparisonEngine.selectPrimaryFace(
        faces,
        allowSecondarySmallFaces: true,
      );
      if (!selection.isSuccess) {
        await _safeDelete(idCardFile);
        return IdFaceCaptureResult.failure(
          selection.errorMessage ??
              'No clear face was detected on the ID photo. Capture the whole ID in even lighting.',
        );
      }

      final face = selection.face!;
      final proportionCheck = FaceComparisonEngine.assessIdFaceProportions(
        cardImage: prepared.image,
        faceBox: face.boundingBox,
      );
      if (!proportionCheck.isAcceptable) {
        await _safeDelete(idCardFile);
        return IdFaceCaptureResult.failure(proportionCheck.reason!);
      }

      final idValidation = await _validateIdDocument(idCardFile);
      if (!idValidation.isValid || idValidation.detectedIdType == null) {
        await _safeDelete(idCardFile);
        return IdFaceCaptureResult.failure(
          idValidation.errorMessage ??
              'Only valid supported Philippine IDs are allowed. Capture the full front of your ID.',
        );
      }

      final faceQuality = FaceComparisonEngine.assessFaceQuality(
        image: prepared.image,
        faceBox: face.boundingBox,
        isIdCard: true,
      );
      if (!faceQuality.isAcceptable) {
        await _safeDelete(idCardFile);
        return IdFaceCaptureResult.failure(faceQuality.reason!);
      }

      croppedFaceFile = await _saveCroppedFace(
        prepared.image,
        face.boundingBox,
      );

      final signature = await _buildSignature(
        image: prepared.image,
        face: face,
      );
      if (signature == null) {
        await _safeDelete(idCardFile);
        await _safeDelete(croppedFaceFile);
        return IdFaceCaptureResult.failure(
          'Could not extract facial features from the ID photo. Please retake in clearer lighting.',
        );
      }

      final idBytes = await idCardFile.readAsBytes();
      final idCardSha256 = sha256.convert(idBytes).toString();
      final idCardDhash = FaceComparisonEngine.computeImageDhash(prepared.image);

      return IdFaceCaptureResult.success(
        idCardFile: idCardFile,
        croppedFaceFile: croppedFaceFile,
        idCardSha256: idCardSha256,
        idCardDhash: idCardDhash,
        signature: signature,
        detectedIdType: idValidation.detectedIdType,
      );
    } on FaceModelUnavailableException catch (e) {
      await _safeDelete(idCardFile);
      await _safeDelete(croppedFaceFile);
      return IdFaceCaptureResult.failure(e.message);
    } catch (_) {
      await _safeDelete(idCardFile);
      await _safeDelete(croppedFaceFile);
      return IdFaceCaptureResult.failure(
        'Unable to process the ID photo on-device. Please try again.',
      );
    } finally {
      await _safeDelete(capturedIdImage);
    }
  }

  @override
  Future<FaceVerificationResult> verifyLiveFace({
    required IdFaceCaptureResult idFace,
    required File liveSelfieImage,
    bool livenessVerified = false,
  }) async {
    if (!idFace.success || idFace.signature == null) {
      return FaceVerificationResult.error(
        'Please capture your ID photo first before starting face verification.',
      );
    }

    File? uprightTempFile;
    var preserveLiveFile = false;
    try {
      final prepared = await _prepareUprightImage(
        liveSelfieImage,
        tempPrefix: 'ridewise_selfie_upright',
        maxDimension: 1280,
      );
      if (prepared == null) {
        return FaceVerificationResult.error(
          'Could not read the captured selfie. Please try again.',
        );
      }

      uprightTempFile = prepared.file;
      final inputImage = InputImage.fromFile(uprightTempFile);
      final faces = await _detector.processImage(inputImage);

      final selection = FaceComparisonEngine.selectPrimaryFace(
        faces,
        allowSecondarySmallFaces: false,
      );
      if (!selection.isSuccess) {
        return FaceVerificationResult.error(
          selection.errorMessage ??
              'No face was detected in your selfie. Look straight at the camera in good lighting and try again.',
        );
      }

      final face = selection.face!;
      final pitch = face.headEulerAngleX;
      final yaw = face.headEulerAngleY;
      final roll = face.headEulerAngleZ;
      if ((pitch != null && pitch.abs() > 16) ||
          (yaw != null && yaw.abs() > 18) ||
          (roll != null && roll.abs() > 16)) {
        return FaceVerificationResult.error(
          'Please look straight toward the camera with your head level and try again.',
        );
      }

      final leftEyeOpen = face.leftEyeOpenProbability;
      final rightEyeOpen = face.rightEyeOpenProbability;
      if (leftEyeOpen != null &&
          rightEyeOpen != null &&
          (leftEyeOpen < 0.40 || rightEyeOpen < 0.40)) {
        return FaceVerificationResult.error(
          'Keep both eyes open when the final photo is taken and try again.',
        );
      }

      final leftEye = toOffset(face.landmarks[FaceLandmarkType.leftEye]);
      final rightEye = toOffset(face.landmarks[FaceLandmarkType.rightEye]);
      final noseBase = toOffset(face.landmarks[FaceLandmarkType.noseBase]);
      if (leftEye == null || rightEye == null || noseBase == null) {
        return FaceVerificationResult.error(
          'Facial features were partially obscured. Remove obstructions and ensure even lighting.',
        );
      }

      final faceQuality = FaceComparisonEngine.assessFaceQuality(
        image: prepared.image,
        faceBox: face.boundingBox,
        isIdCard: false,
      );
      if (!faceQuality.isAcceptable) {
        return FaceVerificationResult.error(faceQuality.reason!);
      }

      final liveSignature = await _buildSignature(
        image: prepared.image,
        face: face,
      );
      if (liveSignature == null) {
        return FaceVerificationResult.error(
          'Could not align your facial features. Please try again.',
        );
      }

      final result = FaceComparisonEngine.compare(
        idSignature: idFace.signature!,
        liveSignature: liveSignature,
        livenessVerified: livenessVerified,
        liveFaceFile: uprightTempFile,
      );
      if (result.isMatch) {
        preserveLiveFile = true;
      }
      return result;
    } on FaceModelUnavailableException catch (e) {
      return FaceVerificationResult.error(e.message);
    } catch (_) {
      return FaceVerificationResult.error(
        'Face verification failed due to a local processing error. Please try again.',
      );
    } finally {
      if (!preserveLiveFile) {
        await _safeDelete(uprightTempFile);
      }
      await _safeDelete(liveSelfieImage);
    }
  }

  Future<FaceSignature?> _buildSignature({
    required img.Image image,
    required Face face,
  }) async {
    final leftEye = toOffset(face.landmarks[FaceLandmarkType.leftEye]);
    final rightEye = toOffset(face.landmarks[FaceLandmarkType.rightEye]);
    final noseBase = toOffset(face.landmarks[FaceLandmarkType.noseBase]);
    final leftMouth = toOffset(face.landmarks[FaceLandmarkType.leftMouth]);
    final rightMouth = toOffset(face.landmarks[FaceLandmarkType.rightMouth]);

    final alignedFace = FaceComparisonEngine.alignFaceForEmbedding(
      image: image,
      boundingBox: face.boundingBox,
      leftEye: leftEye,
      rightEye: rightEye,
      noseBase: noseBase,
      leftMouth: leftMouth,
      rightMouth: rightMouth,
      targetSize: _embedder.inputSize,
    );

    final embedding = await _embedder.embedAlignedFace(alignedFace);
    if (embedding == null || embedding.isEmpty) return null;

    final ratios = FaceComparisonEngine.computeLandmarkRatios(
      leftEye: leftEye,
      rightEye: rightEye,
      noseBase: noseBase,
      leftMouth: leftMouth,
      rightMouth: rightMouth,
    );

    return FaceSignature(
      embedding: embedding,
      landmarkRatios: ratios,
      headEulerAngleX: face.headEulerAngleX,
      headEulerAngleY: face.headEulerAngleY,
      headEulerAngleZ: face.headEulerAngleZ,
    );
  }

  @override
  Future<void> clearTemporaryFiles(List<File?> files) async {
    for (final file in files) {
      await _safeDelete(file);
    }
  }

  @override
  Future<void> dispose() async {
    final accurate = _accurateDetector;
    _accurateDetector = null;
    if (accurate != null) {
      try {
        await accurate.close();
      } catch (_) {
        // Ignore plugin channel errors in non-device environments.
      }
    }

    final guidance = _fastGuidanceDetector;
    _fastGuidanceDetector = null;
    if (guidance != null) {
      try {
        await guidance.close();
      } catch (_) {
        // Ignore plugin channel errors in non-device environments.
      }
    }

    if (_ownsEmbedder) {
      await _embedder.dispose();
    }
  }

  Future<_PreparedImage?> _prepareUprightImage(
    File sourceFile, {
    required String tempPrefix,
    Rect? normalizedCropRect,
    int maxDimension = 1400,
  }) async {
    if (!await sourceFile.exists()) return null;
    final rawBytes = await sourceFile.readAsBytes();
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) return null;

    var upright = img.bakeOrientation(decoded);

    if (normalizedCropRect != null) {
      final nx = normalizedCropRect.left.clamp(0.0, 0.95);
      final ny = normalizedCropRect.top.clamp(0.0, 0.95);
      final nr = normalizedCropRect.right.clamp(nx + 0.05, 1.0);
      final nb = normalizedCropRect.bottom.clamp(ny + 0.05, 1.0);

      final cropX = (nx * upright.width).floor().clamp(0, upright.width - 1);
      final cropY = (ny * upright.height).floor().clamp(0, upright.height - 1);
      final cropW = math.max(
        1,
        math.min(upright.width - cropX, ((nr - nx) * upright.width).round()),
      );
      final cropH = math.max(
        1,
        math.min(upright.height - cropY, ((nb - ny) * upright.height).round()),
      );
      upright = img.copyCrop(
        upright,
        x: cropX,
        y: cropY,
        width: cropW,
        height: cropH,
      );
    }

    if (upright.width > maxDimension || upright.height > maxDimension) {
      upright = upright.width >= upright.height
          ? img.copyResize(upright, width: maxDimension)
          : img.copyResize(upright, height: maxDimension);
    }

    final tempDir = await getTemporaryDirectory();
    final uprightFile = File(
      '${tempDir.path}/${tempPrefix}_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await uprightFile.writeAsBytes(img.encodeJpg(upright, quality: 92));
    return _PreparedImage(image: upright, file: uprightFile);
  }

  Future<File> _saveCroppedFace(img.Image upright, Rect boundingBox) async {
    final padX = boundingBox.width * 0.22;
    final padY = boundingBox.height * 0.25;

    final left = math.max(0, (boundingBox.left - padX).floor());
    final top = math.max(0, (boundingBox.top - padY).floor());
    final right = math.min(upright.width, (boundingBox.right + padX).ceil());
    final bottom = math.min(upright.height, (boundingBox.bottom + padY).ceil());

    final width = math.max(1, right - left);
    final height = math.max(1, bottom - top);

    final cropped = img.copyCrop(
      upright,
      x: left,
      y: top,
      width: width,
      height: height,
    );

    final tempDir = await getTemporaryDirectory();
    final outFile = File(
      '${tempDir.path}/ridewise_id_face_${DateTime.now().microsecondsSinceEpoch}.jpg',
    );
    await outFile.writeAsBytes(img.encodeJpg(cropped, quality: 92));
    return outFile;
  }

  static Offset? toOffset(FaceLandmark? landmark) {
    if (landmark == null) return null;
    return Offset(
      landmark.position.x.toDouble(),
      landmark.position.y.toDouble(),
    );
  }

  Future<void> _safeDelete(File? file) async {
    if (file == null) return;
    try {
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Best-effort temporary file cleanup.
    }
  }
}

class _PreparedImage {
  final img.Image image;
  final File file;

  const _PreparedImage({
    required this.image,
    required this.file,
  });
}

class FaceQualityResult {
  final bool isAcceptable;
  final double laplacianVariance;
  final double contrastStdDev;
  final double glareRatio;
  final String? reason;

  const FaceQualityResult({
    required this.isAcceptable,
    this.laplacianVariance = 0,
    this.contrastStdDev = 0,
    this.glareRatio = 0,
    this.reason,
  });
}

class FaceSelectionResult {
  final Face? face;
  final String? errorMessage;

  const FaceSelectionResult._({this.face, this.errorMessage});

  bool get isSuccess => face != null;

  factory FaceSelectionResult.selected(Face face) =>
      FaceSelectionResult._(face: face);

  factory FaceSelectionResult.failure(String message) =>
      FaceSelectionResult._(errorMessage: message);
}

/// Pure-Dart facial quality validation, primary-face selection, 5-point
/// similarity warping, and deep-embedding cosine comparison engine.
class FaceComparisonEngine {
  FaceComparisonEngine._();

  static const int canonicalSize = 112;
  static const double cosineMatchThreshold = 0.48;
  static const double duplicateFaceCosineThreshold = 0.58;
  static const int duplicateIdDhashMaxDistance = 6;

  /// Standard InsightFace / MobileFaceNet 5-point reference landmarks on a
  /// `112x112` aligned crop in viewer coordinates.
  static const List<Offset> _referenceFivePoints112 = [
    Offset(38.2946, 51.6963), // Viewer-left eye (subject right eye)
    Offset(73.5318, 51.5014), // Viewer-right eye (subject left eye)
    Offset(56.0252, 71.7366), // Nose tip
    Offset(41.5493, 92.3655), // Viewer-left mouth corner (subject right mouth)
    Offset(70.7299, 92.2041), // Viewer-right mouth corner (subject left mouth)
  ];

  /// Selects the primary face from ML Kit detections.
  ///
  /// When [allowSecondarySmallFaces] is true (ID cards), secondary ghost/watermark
  /// portraits smaller than 45% of the primary portrait's area are ignored so
  /// authentic government IDs are not falsely rejected.
  static FaceSelectionResult selectPrimaryFace(
    List<Face> faces, {
    required bool allowSecondarySmallFaces,
  }) {
    if (faces.isEmpty) {
      return FaceSelectionResult.failure(
        allowSecondarySmallFaces
            ? 'No face was detected on the ID photo. Position your whole ID inside the frame in even lighting.'
            : 'No face was detected in your selfie. Look straight at the camera in good lighting and try again.',
      );
    }

    if (faces.length == 1) {
      return FaceSelectionResult.selected(faces.first);
    }

    if (!allowSecondarySmallFaces) {
      return FaceSelectionResult.failure(
        'Multiple faces were detected. Make sure only your face is in the frame.',
      );
    }

    final sorted = [...faces]..sort((a, b) {
        final areaA = a.boundingBox.width * a.boundingBox.height;
        final areaB = b.boundingBox.width * b.boundingBox.height;
        return areaB.compareTo(areaA);
      });

    final primary = sorted.first;
    final primaryArea = primary.boundingBox.width * primary.boundingBox.height;
    final secondArea =
        sorted[1].boundingBox.width * sorted[1].boundingBox.height;

    if (primaryArea <= 0 || secondArea >= primaryArea * 0.45) {
      return FaceSelectionResult.failure(
        'Multiple full-sized faces were detected. Capture only your ID card inside the frame.',
      );
    }

    return FaceSelectionResult.selected(primary);
  }

  /// Checks overall card resolution and contrast before running face detection.
  static FaceQualityResult assessCardImageQuality(img.Image image) {
    final minDim = math.min(image.width, image.height);
    if (minDim < 240) {
      return const FaceQualityResult(
        isAcceptable: false,
        reason:
            'The captured ID photo resolution is too low. Move slightly closer and keep the full ID inside the frame.',
      );
    }

    final stats = _computeLuminanceStats(image);
    if (stats.stdDev < 12.0) {
      return FaceQualityResult(
        isAcceptable: false,
        contrastStdDev: stats.stdDev,
        reason:
            'The ID photo is too dark or washed out. Retake in even lighting without flash glare.',
      );
    }

    return FaceQualityResult(
      isAcceptable: true,
      contrastStdDev: stats.stdDev,
    );
  }

  /// Ensures the detected portrait represents a real ID card photo rather than
  /// a bare face/selfie or a tightly zoomed-in crop of only the ID portrait.
  static FaceQualityResult assessIdFaceProportions({
    required img.Image cardImage,
    required Rect faceBox,
  }) {
    final cardWidth = math.max(1.0, cardImage.width.toDouble());
    final cardHeight = math.max(1.0, cardImage.height.toDouble());
    final widthRatio = faceBox.width / cardWidth;
    final heightRatio = faceBox.height / cardHeight;
    final areaRatio = (faceBox.width * faceBox.height) / (cardWidth * cardHeight);

    if (widthRatio > 0.58 || heightRatio > 0.80 || areaRatio > 0.42) {
      return const FaceQualityResult(
        isAcceptable: false,
        reason:
            'Capture your entire ID card, not just a face or zoomed-in portrait. '
            'Step back so all four corners of a supported ID fit inside the frame.',
      );
    }

    return const FaceQualityResult(isAcceptable: true);
  }

  /// Assesses face bounding box dimensions, glare clipping, contrast, and blur.
  static FaceQualityResult assessFaceQuality({
    required img.Image image,
    required Rect faceBox,
    required bool isIdCard,
  }) {
    final minFaceDim = isIdCard ? 44.0 : 90.0;
    if (faceBox.width < minFaceDim || faceBox.height < minFaceDim) {
      return FaceQualityResult(
        isAcceptable: false,
        reason: isIdCard
            ? 'The portrait on your ID is too small or out of focus. Fill the frame with your ID card and tap to steady.'
            : 'Move closer to the camera so your face fills the oval frame.',
      );
    }

    final left = faceBox.left.clamp(0.0, image.width - 1.0).floor();
    final top = faceBox.top.clamp(0.0, image.height - 1.0).floor();
    final width = math.max(
      1,
      math.min(image.width - left, faceBox.width.round()),
    );
    final height = math.max(
      1,
      math.min(image.height - top, faceBox.height.round()),
    );

    final cropped = img.copyCrop(
      image,
      x: left,
      y: top,
      width: width,
      height: height,
    );
    final normalized = img.copyResize(
      cropped,
      width: 96,
      height: 96,
      interpolation: img.Interpolation.linear,
    );

    final stats = _computeLuminanceStats(normalized);
    if (stats.glareRatio >= 0.28) {
      return FaceQualityResult(
        isAcceptable: false,
        contrastStdDev: stats.stdDev,
        glareRatio: stats.glareRatio,
        reason: isIdCard
            ? 'Glare is covering the face on your ID. Tilt the card slightly or avoid direct overhead light.'
            : 'Bright glare is obscuring your face. Adjust your lighting and try again.',
      );
    }

    if (stats.stdDev < 10.0) {
      return FaceQualityResult(
        isAcceptable: false,
        contrastStdDev: stats.stdDev,
        glareRatio: stats.glareRatio,
        reason:
            'The face photo is too dark or washed out. Retake in brighter, even lighting.',
      );
    }

    final lapVar = _computeInnerLaplacianVariance(normalized);
    final minLapVar = isIdCard ? 16.0 : 24.0;
    if (lapVar < minLapVar) {
      return FaceQualityResult(
        isAcceptable: false,
        laplacianVariance: lapVar,
        contrastStdDev: stats.stdDev,
        glareRatio: stats.glareRatio,
        reason: isIdCard
            ? 'The portrait on your ID looks blurry. Hold your phone steady at normal distance and retake.'
            : 'Your selfie looks blurry. Hold the camera steady and try again.',
      );
    }

    return FaceQualityResult(
      isAcceptable: true,
      laplacianVariance: lapVar,
      contrastStdDev: stats.stdDev,
      glareRatio: stats.glareRatio,
    );
  }

  /// Warps the detected face into a canonical `targetSize x targetSize` RGB crop
  /// using a 5-point 2D similarity transform (Umeyama without reflection).
  static img.Image alignFaceForEmbedding({
    required img.Image image,
    required Rect boundingBox,
    Offset? leftEye,
    Offset? rightEye,
    Offset? noseBase,
    Offset? leftMouth,
    Offset? rightMouth,
    int targetSize = canonicalSize,
  }) {
    final scaleToTarget = targetSize / 112.0;

    // Detect if the source photo itself is horizontally mirrored (common on some
    // front-camera pipelines) using the rotation-invariant 2D cross product.
    var isMirrored = false;
    if (leftEye != null && rightEye != null) {
      final eyeMid = Offset(
        (leftEye.dx + rightEye.dx) * 0.5,
        (leftEye.dy + rightEye.dy) * 0.5,
      );
      final Offset vDown;
      if (noseBase != null) {
        vDown = noseBase - eyeMid;
      } else if (leftMouth != null && rightMouth != null) {
        final mouthMid = Offset(
          (leftMouth.dx + rightMouth.dx) * 0.5,
          (leftMouth.dy + rightMouth.dy) * 0.5,
        );
        vDown = mouthMid - eyeMid;
      } else {
        vDown = const Offset(0, 1);
      }

      final vEye = leftEye - rightEye;
      final cross = vEye.dx * vDown.dy - vEye.dy * vDown.dx;
      isMirrored = cross < 0;
    }

    Offset? unmirror(Offset? p) {
      if (p == null) return null;
      if (!isMirrored) return p;
      return Offset((image.width - 1) - p.dx, p.dy);
    }

    final srcPoints = <Offset>[];
    final dstPoints = <Offset>[];

    void addPair(Offset? src, Offset dst112) {
      final mapped = unmirror(src);
      if (mapped == null) return;
      srcPoints.add(mapped);
      dstPoints.add(dst112 * scaleToTarget);
    }

    // ML Kit names landmarks from the subject's anatomy:
    // subject's rightEye is viewer-left; subject's leftEye is viewer-right.
    addPair(rightEye, _referenceFivePoints112[0]);
    addPair(leftEye, _referenceFivePoints112[1]);
    addPair(noseBase, _referenceFivePoints112[2]);
    addPair(rightMouth, _referenceFivePoints112[3]);
    addPair(leftMouth, _referenceFivePoints112[4]);

    if (srcPoints.length >= 2) {
      final transform = _estimateSimilarityTransform(srcPoints, dstPoints);
      if (transform != null) {
        final out = img.Image(width: targetSize, height: targetSize);
        final a = transform.a;
        final b = transform.b;
        final tx = transform.tx;
        final ty = transform.ty;
        final det = a * a + b * b;

        for (var y = 0; y < targetSize; y++) {
          final uy = y - ty;
          for (var x = 0; x < targetSize; x++) {
            final ux = x - tx;
            final unmirroredSrcX = (a * ux + b * uy) / det;
            final srcY = (-b * ux + a * uy) / det;
            final srcX = isMirrored
                ? (image.width - 1) - unmirroredSrcX
                : unmirroredSrcX;
            _sampleBilinearRgb(image, srcX, srcY, out, x, y);
          }
        }
        return out;
      }
    }

    // Fallback square crop when eye landmarks were unavailable.
    final centerX = boundingBox.center.dx;
    final centerY = boundingBox.center.dy;
    final side = math.max(boundingBox.width, boundingBox.height) * 1.15;
    final left = (centerX - side * 0.5).clamp(0.0, image.width - 1.0).floor();
    final top = (centerY - side * 0.5).clamp(0.0, image.height - 1.0).floor();
    final w = math.max(1, math.min(image.width - left, side.round()));
    final h = math.max(1, math.min(image.height - top, side.round()));

    var cropped = img.copyCrop(image, x: left, y: top, width: w, height: h);
    if (isMirrored) {
      cropped = img.flipHorizontal(cropped);
    }
    return img.copyResize(
      cropped,
      width: targetSize,
      height: targetSize,
      interpolation: img.Interpolation.linear,
    );
  }

  /// Computes a calibrated comparison result from two L2-normalized embeddings.
  static FaceVerificationResult compare({
    required FaceSignature idSignature,
    required FaceSignature liveSignature,
    bool livenessVerified = false,
    File? liveFaceFile,
  }) {
    if (idSignature.embedding.isEmpty ||
        idSignature.embedding.length != liveSignature.embedding.length) {
      return FaceVerificationResult.error(
        'Incompatible facial embedding dimensions.',
      );
    }

    final cosine = cosineSimilarity(
      idSignature.embedding,
      liveSignature.embedding,
    );
    final embeddingScore = cosine.clamp(0.0, 1.0);
    final geometryScore = _landmarkGeometrySimilarity(
      idSignature.landmarkRatios,
      liveSignature.landmarkRatios,
    );

    final hasGeometry = idSignature.landmarkRatios.isNotEmpty &&
        liveSignature.landmarkRatios.isNotEmpty;
    final geometryOk =
        !hasGeometry || geometryScore >= 0.45 || embeddingScore >= 0.62;

    final isMatch = embeddingScore >= cosineMatchThreshold && geometryOk;
    final calibratedScore = _calibrateDisplayScore(embeddingScore);

    if (isMatch) {
      return FaceVerificationResult(
        isMatch: true,
        similarityScore: calibratedScore,
        embeddingScore: embeddingScore,
        geometryScore: geometryScore,
        livenessVerified: livenessVerified,
        liveFaceFile: liveFaceFile,
        liveSignature: liveSignature,
        statusLabel: 'Identity Verified',
        message: 'Your live facial scan matched the captured ID photo.',
      );
    }

    return FaceVerificationResult(
      isMatch: false,
      similarityScore: calibratedScore,
      embeddingScore: embeddingScore,
      geometryScore: geometryScore,
      livenessVerified: livenessVerified,
      liveSignature: liveSignature,
      statusLabel: 'Verification Failed',
      message:
          'The live selfie did not sufficiently match the captured ID photo. Retry in brighter, even lighting or retake your ID photo.',
    );
  }

  /// Computes a 64-bit perceptual difference hash (16-char lowercase hex)
  /// for comparing ID photos across re-encodings or minor framing shifts.
  static String computeImageDhash(img.Image image) {
    final small = img.copyResize(
      image,
      width: 9,
      height: 8,
      interpolation: img.Interpolation.average,
    );
    var hi = 0;
    var lo = 0;
    var bitIndex = 0;
    for (var y = 0; y < 8; y++) {
      for (var x = 0; x < 8; x++) {
        final pLeft = small.getPixel(x, y);
        final pRight = small.getPixel(x + 1, y);
        final lumLeft = 0.299 * pLeft.r + 0.587 * pLeft.g + 0.114 * pLeft.b;
        final lumRight = 0.299 * pRight.r + 0.587 * pRight.g + 0.114 * pRight.b;
        if (lumLeft > lumRight) {
          if (bitIndex < 32) {
            hi |= 1 << (31 - bitIndex);
          } else {
            lo |= 1 << (63 - bitIndex);
          }
        }
        bitIndex++;
      }
    }
    return '${hi.toRadixString(16).padLeft(8, '0')}'
        '${lo.toRadixString(16).padLeft(8, '0')}';
  }

  /// Returns the Hamming distance (0..64) between two 16-char hex dHashes.
  static int dhashHammingDistance(String a, String b) {
    final normA = a.trim().toLowerCase();
    final normB = b.trim().toLowerCase();
    if (normA.length != 16 || normB.length != 16) return 64;
    final hiA = int.tryParse(normA.substring(0, 8), radix: 16);
    final loA = int.tryParse(normA.substring(8, 16), radix: 16);
    final hiB = int.tryParse(normB.substring(0, 8), radix: 16);
    final loB = int.tryParse(normB.substring(8, 16), radix: 16);
    if (hiA == null || loA == null || hiB == null || loB == null) return 64;

    int popcount32(int v) {
      var x = v & 0xffffffff;
      var count = 0;
      while (x != 0) {
        count += x & 1;
        x = x >>> 1;
      }
      return count;
    }

    return popcount32(hiA ^ hiB) + popcount32(loA ^ loB);
  }

  /// Returns true when two face embeddings belong to the same person for
  /// cross-account duplicate prevention.
  static bool isSameFaceEmbedding(List<double> a, List<double> b) {
    final len = math.min(a.length, b.length);
    if (len == 0) return false;
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < len; i++) {
      final va = a[i];
      final vb = b[i];
      dot += va * vb;
      normA += va * va;
      normB += vb * vb;
    }
    if (normA < 1e-12 || normB < 1e-12) return false;
    final cosine = (dot / (math.sqrt(normA) * math.sqrt(normB))).clamp(-1.0, 1.0);
    return cosine >= duplicateFaceCosineThreshold;
  }

  static double _calibrateDisplayScore(double cosine) {
    final c = cosine.clamp(0.0, 1.0);
    if (c <= cosineMatchThreshold) {
      return ((c / cosineMatchThreshold) * 0.69).clamp(0.0, 0.69);
    }
    return (0.70 +
            ((c - cosineMatchThreshold) / (0.82 - cosineMatchThreshold)) * 0.29)
        .clamp(0.70, 0.99);
  }

  static Float32List l2Normalize(List<double> vector) {
    var sqSum = 0.0;
    for (final v in vector) {
      sqSum += v * v;
    }
    final norm = math.sqrt(sqSum);
    final safeNorm = norm < 1e-12 ? 1.0 : norm;
    final out = Float32List(vector.length);
    for (var i = 0; i < vector.length; i++) {
      out[i] = vector[i] / safeNorm;
    }
    return out;
  }

  static double cosineSimilarity(Float32List a, Float32List b) {
    final len = math.min(a.length, b.length);
    if (len == 0) return 0.0;
    var dot = 0.0;
    var normA = 0.0;
    var normB = 0.0;
    for (var i = 0; i < len; i++) {
      final va = a[i];
      final vb = b[i];
      dot += va * vb;
      normA += va * va;
      normB += vb * vb;
    }
    if (normA < 1e-12 || normB < 1e-12) return 0.0;
    return (dot / (math.sqrt(normA) * math.sqrt(normB))).clamp(-1.0, 1.0);
  }

  static List<double> computeLandmarkRatios({
    Offset? leftEye,
    Offset? rightEye,
    Offset? noseBase,
    Offset? leftMouth,
    Offset? rightMouth,
  }) {
    if (leftEye == null || rightEye == null || noseBase == null) {
      return const [];
    }
    final eyeDist = (leftEye - rightEye).distance;
    if (eyeDist < 4.0) return const [];

    final eyeMid = Offset(
      (leftEye.dx + rightEye.dx) * 0.5,
      (leftEye.dy + rightEye.dy) * 0.5,
    );
    final eyeToNose = (noseBase - eyeMid).distance / eyeDist;
    final leftEyeToNose = (noseBase - leftEye).distance / eyeDist;
    final rightEyeToNose = (noseBase - rightEye).distance / eyeDist;
    final noseSymmetry = (leftEyeToNose - rightEyeToNose).abs();

    if (leftMouth != null && rightMouth != null) {
      final mouthMid = Offset(
        (leftMouth.dx + rightMouth.dx) * 0.5,
        (leftMouth.dy + rightMouth.dy) * 0.5,
      );
      final eyeToMouth = (mouthMid - eyeMid).distance / eyeDist;
      final noseToMouth = (mouthMid - noseBase).distance / eyeDist;
      final mouthWidth = (leftMouth - rightMouth).distance / eyeDist;
      return [
        eyeToNose,
        noseSymmetry,
        eyeToMouth,
        noseToMouth,
        mouthWidth,
      ];
    }

    return [eyeToNose, noseSymmetry];
  }

  static double _landmarkGeometrySimilarity(List<double> a, List<double> b) {
    final len = math.min(a.length, b.length);
    if (len == 0) return 0.5;
    var diffSum = 0.0;
    for (var i = 0; i < len; i++) {
      diffSum += (a[i] - b[i]).abs();
    }
    final meanDiff = diffSum / len;
    return (1.0 - meanDiff * 1.4).clamp(0.0, 1.0);
  }

  static _SimilarityTransform2D? _estimateSimilarityTransform(
    List<Offset> src,
    List<Offset> dst,
  ) {
    final n = src.length;
    if (n < 2 || n != dst.length) return null;

    var meanSx = 0.0;
    var meanSy = 0.0;
    var meanDx = 0.0;
    var meanDy = 0.0;
    for (var i = 0; i < n; i++) {
      meanSx += src[i].dx;
      meanSy += src[i].dy;
      meanDx += dst[i].dx;
      meanDy += dst[i].dy;
    }
    meanSx /= n;
    meanSy /= n;
    meanDx /= n;
    meanDy /= n;

    var varS = 0.0;
    var aNum = 0.0;
    var bNum = 0.0;
    for (var i = 0; i < n; i++) {
      final sx = src[i].dx - meanSx;
      final sy = src[i].dy - meanSy;
      final dx = dst[i].dx - meanDx;
      final dy = dst[i].dy - meanDy;
      varS += sx * sx + sy * sy;
      aNum += sx * dx + sy * dy;
      bNum += sx * dy - sy * dx;
    }

    if (varS < 1e-6) return null;

    final a = aNum / varS;
    final b = bNum / varS;
    final det = a * a + b * b;
    if (det < 1e-6) return null;

    final tx = meanDx - (a * meanSx - b * meanSy);
    final ty = meanDy - (b * meanSx + a * meanSy);
    return _SimilarityTransform2D(a: a, b: b, tx: tx, ty: ty);
  }

  static void _sampleBilinearRgb(
    img.Image src,
    double x,
    double y,
    img.Image dst,
    int dstX,
    int dstY,
  ) {
    final cx = x.clamp(0.0, src.width - 1.0);
    final cy = y.clamp(0.0, src.height - 1.0);
    final x0 = cx.floor();
    final y0 = cy.floor();
    final x1 = math.min(src.width - 1, x0 + 1);
    final y1 = math.min(src.height - 1, y0 + 1);
    final fx = cx - x0;
    final fy = cy - y0;

    final p00 = src.getPixel(x0, y0);
    final p10 = src.getPixel(x1, y0);
    final p01 = src.getPixel(x0, y1);
    final p11 = src.getPixel(x1, y1);

    int interp(num c00, num c10, num c01, num c11) {
      final top = c00 + (c10 - c00) * fx;
      final bottom = c01 + (c11 - c01) * fx;
      return (top + (bottom - top) * fy).round().clamp(0, 255);
    }

    dst.setPixelRgb(
      dstX,
      dstY,
      interp(p00.r, p10.r, p01.r, p11.r),
      interp(p00.g, p10.g, p01.g, p11.g),
      interp(p00.b, p10.b, p01.b, p11.b),
    );
  }

  static _LuminanceStats _computeLuminanceStats(img.Image image) {
    final w = image.width;
    final h = image.height;
    final total = w * h;
    if (total == 0) {
      return const _LuminanceStats(stdDev: 0, glareRatio: 0);
    }

    var sum = 0.0;
    var sqSum = 0.0;
    var clippedWhite = 0;

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = image.getPixel(x, y);
        final lum = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
        sum += lum;
        sqSum += lum * lum;
        if (p.r >= 248 && p.g >= 248 && p.b >= 248) {
          clippedWhite++;
        }
      }
    }

    final mean = sum / total;
    final variance = math.max(0.0, (sqSum / total) - (mean * mean));
    return _LuminanceStats(
      stdDev: math.sqrt(variance),
      glareRatio: clippedWhite / total,
    );
  }

  static double _computeInnerLaplacianVariance(img.Image image) {
    final w = image.width;
    final h = image.height;
    if (w < 6 || h < 6) return 0.0;

    final lum = Float64List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = image.getPixel(x, y);
        lum[y * w + x] = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      }
    }

    final x0 = math.max(1, (w * 0.12).floor());
    final x1 = math.min(w - 1, (w * 0.88).ceil());
    final y0 = math.max(1, (h * 0.12).floor());
    final y1 = math.min(h - 1, (h * 0.88).ceil());

    var sum = 0.0;
    var sqSum = 0.0;
    var count = 0;
    for (var y = y0; y < y1; y++) {
      final row = y * w;
      for (var x = x0; x < x1; x++) {
        final lap = 4.0 * lum[row + x] -
            lum[row + x - 1] -
            lum[row + x + 1] -
            lum[row - w + x] -
            lum[row + w + x];
        sum += lap;
        sqSum += lap * lap;
        count++;
      }
    }

    if (count == 0) return 0.0;
    final mean = sum / count;
    return math.max(0.0, (sqSum / count) - (mean * mean));
  }
}

class _SimilarityTransform2D {
  final double a;
  final double b;
  final double tx;
  final double ty;

  const _SimilarityTransform2D({
    required this.a,
    required this.b,
    required this.tx,
    required this.ty,
  });
}

class _LuminanceStats {
  final double stdDev;
  final double glareRatio;

  const _LuminanceStats({
    required this.stdDev,
    required this.glareRatio,
  });
}

/// Stateful tracker for live camera framing, frontal head pose, and active
/// eye-blink anti-spoof liveness verification.
class LivenessChallengeTracker {
  LivenessStep _step = LivenessStep.alignFace;
  DateTime? _lastFaceSeenAt;
  DateTime? _blinkDetectedAt;

  LivenessStep get step => _step;

  void reset() {
    _step = LivenessStep.alignFace;
    _lastFaceSeenAt = null;
    _blinkDetectedAt = null;
  }

  LiveFaceGuidanceState processFrame(LiveFaceFrameSample? sample) {
    final now = sample?.timestamp ?? DateTime.now();

    if (sample == null || sample.faceCount == 0 || sample.boundingBox == null) {
      final lostTooLong = _lastFaceSeenAt != null &&
          now.difference(_lastFaceSeenAt!) > const Duration(milliseconds: 1200);
      if (lostTooLong ||
          _step == LivenessStep.blinkDetected ||
          _step == LivenessStep.readyToCapture) {
        reset();
      }
      return const LiveFaceGuidanceState(
        step: LivenessStep.alignFace,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Center your face',
        instruction: 'Position your face inside the oval frame.',
      );
    }

    _lastFaceSeenAt = now;

    if (sample.faceCount > 1) {
      reset();
      return const LiveFaceGuidanceState(
        step: LivenessStep.alignFace,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Multiple faces detected',
        instruction: 'Make sure only your face is visible in the frame.',
      );
    }

    final box = sample.boundingBox!;
    final imgW = math.max(1.0, sample.imageSize.width);
    final imgH = math.max(1.0, sample.imageSize.height);
    final widthRatio = box.width / imgW;
    final centerX = box.center.dx / imgW;
    final centerY = box.center.dy / imgH;

    if (widthRatio < 0.25) {
      if (_step == LivenessStep.readyToCapture) reset();
      return LiveFaceGuidanceState(
        step: _step,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Move closer',
        instruction: 'Bring your face closer so it fills the oval guide.',
      );
    }

    if (widthRatio > 0.85) {
      if (_step == LivenessStep.readyToCapture) reset();
      return LiveFaceGuidanceState(
        step: _step,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Move slightly back',
        instruction: 'Hold your phone a bit farther from your face.',
      );
    }

    if ((centerX - 0.5).abs() > 0.25 || (centerY - 0.5).abs() > 0.27) {
      if (_step == LivenessStep.readyToCapture) reset();
      return LiveFaceGuidanceState(
        step: _step,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Center your face',
        instruction: 'Keep your face centered inside the oval.',
      );
    }

    final pitch = sample.headEulerAngleX ?? 0.0;
    final yaw = sample.headEulerAngleY ?? 0.0;
    final roll = sample.headEulerAngleZ ?? 0.0;
    if (pitch.abs() > 16 || yaw.abs() > 18 || roll.abs() > 16) {
      if (pitch.abs() > 26 || yaw.abs() > 28 || roll.abs() > 25) {
        reset();
      } else if (_step == LivenessStep.readyToCapture) {
        _step = LivenessStep.awaitingBlink;
      }
      return LiveFaceGuidanceState(
        step: _step,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Look straight ahead',
        instruction: 'Face the camera directly and keep your head level.',
      );
    }

    if (!sample.hasRequiredLandmarks) {
      if (_step == LivenessStep.readyToCapture) reset();
      return LiveFaceGuidanceState(
        step: _step,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Improve lighting',
        instruction:
            'Make sure your eyes and nose are clearly visible and unobstructed.',
      );
    }

    final leftOpen = sample.leftEyeOpenProbability;
    final rightOpen = sample.rightEyeOpenProbability;
    if (leftOpen == null || rightOpen == null) {
      return LiveFaceGuidanceState(
        step: _step,
        isReadyForCapture: false,
        hasValidFace: false,
        headline: 'Show eyes clearly',
        instruction:
            'Ensure your eyes are clearly visible without harsh glasses glare.',
      );
    }

    final bothEyesOpen = leftOpen >= 0.55 && rightOpen >= 0.55;
    final eyesClosed = (leftOpen <= 0.32 && rightOpen <= 0.32) ||
        ((leftOpen + rightOpen) * 0.5 <= 0.30);

    switch (_step) {
      case LivenessStep.alignFace:
        if (bothEyesOpen) {
          _step = LivenessStep.awaitingBlink;
          return const LiveFaceGuidanceState(
            step: LivenessStep.awaitingBlink,
            isReadyForCapture: false,
            hasValidFace: true,
            headline: 'Blink once to verify',
            instruction:
                'Hold steady and blink naturally once to confirm liveness.',
          );
        }
        return const LiveFaceGuidanceState(
          step: LivenessStep.alignFace,
          isReadyForCapture: false,
          hasValidFace: true,
          headline: 'Open both eyes',
          instruction: 'Look at the camera with both eyes open to begin.',
        );

      case LivenessStep.awaitingBlink:
        if (eyesClosed) {
          _step = LivenessStep.blinkDetected;
          _blinkDetectedAt = now;
          return const LiveFaceGuidanceState(
            step: LivenessStep.blinkDetected,
            isReadyForCapture: false,
            hasValidFace: true,
            headline: 'Blink detected',
            instruction: 'Great — open both eyes and hold steady.',
          );
        }
        return const LiveFaceGuidanceState(
          step: LivenessStep.awaitingBlink,
          isReadyForCapture: false,
          hasValidFace: true,
          headline: 'Blink once to verify',
          instruction:
              'Keep your face inside the oval and blink once naturally.',
        );

      case LivenessStep.blinkDetected:
        if (bothEyesOpen) {
          _step = LivenessStep.readyToCapture;
          return const LiveFaceGuidanceState(
            step: LivenessStep.readyToCapture,
            isReadyForCapture: true,
            hasValidFace: true,
            headline: 'Liveness verified',
            instruction: 'Hold still — capturing and comparing your face...',
          );
        }
        if (_blinkDetectedAt != null &&
            now.difference(_blinkDetectedAt!) > const Duration(seconds: 4)) {
          _step = LivenessStep.awaitingBlink;
          _blinkDetectedAt = null;
          return const LiveFaceGuidanceState(
            step: LivenessStep.awaitingBlink,
            isReadyForCapture: false,
            hasValidFace: true,
            headline: 'Blink once to verify',
            instruction: 'Open your eyes and try one natural blink.',
          );
        }
        return const LiveFaceGuidanceState(
          step: LivenessStep.blinkDetected,
          isReadyForCapture: false,
          hasValidFace: true,
          headline: 'Open both eyes',
          instruction: 'Open your eyes and look straight at the camera.',
        );

      case LivenessStep.readyToCapture:
        if (!bothEyesOpen) {
          return const LiveFaceGuidanceState(
            step: LivenessStep.readyToCapture,
            isReadyForCapture: false,
            hasValidFace: true,
            headline: 'Open both eyes',
            instruction: 'Keep both eyes open while we capture your photo.',
          );
        }
        return const LiveFaceGuidanceState(
          step: LivenessStep.readyToCapture,
          isReadyForCapture: true,
          hasValidFace: true,
          headline: 'Liveness verified',
          instruction: 'Hold still — capturing and comparing your face...',
        );
    }
  }
}
