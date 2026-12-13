import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../models/face_verification_models.dart';
import '../../services/face_verification_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/registration_nav_header.dart';

/// Opens the front-facing camera, guides the user through framing & active
/// blink liveness detection, captures a live selfie, and runs on-device deep
/// facial embedding comparison against the captured ID portrait.
class LiveFaceVerificationScreen extends StatefulWidget {
  final IdFaceCaptureResult idFace;
  final FaceVerificationService faceVerificationService;

  const LiveFaceVerificationScreen({
    super.key,
    required this.idFace,
    required this.faceVerificationService,
  });

  @override
  State<LiveFaceVerificationScreen> createState() =>
      _LiveFaceVerificationScreenState();
}

class _LiveFaceVerificationScreenState extends State<LiveFaceVerificationScreen>
    with WidgetsBindingObserver {
  static const Map<DeviceOrientation, int> _deviceOrientations = {
    DeviceOrientation.portraitUp: 0,
    DeviceOrientation.landscapeLeft: 90,
    DeviceOrientation.portraitDown: 180,
    DeviceOrientation.landscapeRight: 270,
  };

  CameraController? _controller;
  CameraDescription? _frontCamera;
  final LivenessChallengeTracker _livenessTracker = LivenessChallengeTracker();

  LiveFaceGuidanceState _guidanceState = const LiveFaceGuidanceState(
    step: LivenessStep.alignFace,
    isReadyForCapture: false,
    hasValidFace: false,
    headline: 'Center your face',
    instruction: 'Position your face inside the oval frame.',
  );

  bool _initializing = true;
  bool _verifying = false;
  bool _processingFrame = false;
  bool _streamActive = false;
  bool _streamUnavailable = false;
  bool _livenessVerified = false;
  bool _autoCaptureTriggered = false;
  DateTime _lastFrameProcessedAt = DateTime.fromMillisecondsSinceEpoch(0);
  String? _cameraError;
  String? _verificationError;

  FaceDetector? get _guidanceDetector {
    final service = widget.faceVerificationService;
    if (service is MlKitFaceVerificationService) {
      return service.guidanceDetector;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initFrontCamera();
  }

  Future<void> _initFrontCamera() async {
    if (mounted) {
      setState(() {
        _initializing = true;
        _cameraError = null;
        _streamActive = false;
        _streamUnavailable = false;
        _autoCaptureTriggered = false;
        _livenessVerified = false;
      });
    }
    _livenessTracker.reset();

    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() {
          _cameraError =
              'Camera permission is required for live face verification. '
              'Please enable it in your device settings.';
          _initializing = false;
        });
      }
      return;
    }

    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        if (mounted) {
          setState(() {
            _cameraError = 'No front-facing camera found on this device.';
            _initializing = false;
          });
        }
        return;
      }

      final frontCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final previous = _controller;
      _controller = null;
      await _stopImageStreamSafely(previous);
      await previous?.dispose();

      final controller = CameraController(
        frontCamera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: Platform.isIOS
            ? ImageFormatGroup.bgra8888
            : ImageFormatGroup.nv21,
      );
      await controller.initialize();

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _frontCamera = frontCamera;
        _initializing = false;
      });

      await _startImageStreamIfSupported(controller);
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraError = 'Could not initialize front camera: ${e.toString()}';
          _initializing = false;
        });
      }
    }
  }

  Future<void> _startImageStreamIfSupported(CameraController controller) async {
    if (_guidanceDetector == null || !controller.value.isInitialized) {
      if (mounted) {
        setState(() {
          _streamUnavailable = true;
        });
      }
      return;
    }
    if (controller.value.isStreamingImages) {
      _streamActive = true;
      return;
    }

    try {
      await controller.startImageStream(_onCameraFrame);
      if (mounted) {
        setState(() {
          _streamActive = true;
          _streamUnavailable = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _streamActive = false;
          _streamUnavailable = true;
        });
      }
    }
  }

  Future<void> _stopImageStreamSafely(CameraController? controller) async {
    if (controller == null || !controller.value.isInitialized) return;
    if (!controller.value.isStreamingImages) return;
    try {
      await controller.stopImageStream();
    } catch (_) {
      // Ignore stop errors during teardown or device transition.
    }
    _streamActive = false;
  }

  Future<void> _onCameraFrame(CameraImage cameraImage) async {
    final detector = _guidanceDetector;
    final controller = _controller;
    if (!mounted ||
        detector == null ||
        controller == null ||
        _verifying ||
        _autoCaptureTriggered ||
        _processingFrame) {
      return;
    }

    final now = DateTime.now();
    if (now.difference(_lastFrameProcessedAt) <
        const Duration(milliseconds: 220)) {
      return;
    }

    _processingFrame = true;
    _lastFrameProcessedAt = now;

    try {
      final converted = _buildInputImage(cameraImage, controller);
      if (converted == null) return;

      final faces = await detector.processImage(converted.inputImage);
      if (!mounted || _verifying || _autoCaptureTriggered) return;

      final sample = _buildFrameSample(
        faces: faces,
        uprightImageSize: converted.uprightSize,
        timestamp: DateTime.now(),
      );
      final nextGuidance = _livenessTracker.processFrame(sample);

      setState(() {
        _guidanceState = nextGuidance;
        if (nextGuidance.step == LivenessStep.readyToCapture &&
            nextGuidance.isReadyForCapture) {
          _livenessVerified = true;
        }
      });

      if (nextGuidance.step == LivenessStep.readyToCapture &&
          nextGuidance.isReadyForCapture &&
          !_autoCaptureTriggered) {
        _autoCaptureTriggered = true;
        await _captureAndVerify(livenessVerified: true);
      }
    } catch (_) {
      // Ignore occasional frame conversion/detection errors and wait for next frame.
    } finally {
      _processingFrame = false;
    }
  }

  _ConvertedCameraFrame? _buildInputImage(
    CameraImage image,
    CameraController controller,
  ) {
    final frontCamera = _frontCamera;
    if (frontCamera == null) return null;

    final sensorOrientation = frontCamera.sensorOrientation;
    InputImageRotation? rotation;
    if (Platform.isIOS) {
      rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    } else if (Platform.isAndroid) {
      final deviceDegrees =
          _deviceOrientations[controller.value.deviceOrientation] ?? 0;
      final compensated = frontCamera.lensDirection == CameraLensDirection.front
          ? (sensorOrientation + deviceDegrees) % 360
          : (sensorOrientation - deviceDegrees + 360) % 360;
      rotation = InputImageRotationValue.fromRawValue(compensated);
    }
    if (rotation == null) return null;

    final InputImageFormat format;
    final Uint8List bytes;
    final int bytesPerRow;

    if (Platform.isIOS && image.planes.length == 1) {
      format = InputImageFormat.bgra8888;
      bytes = image.planes.first.bytes;
      bytesPerRow = image.planes.first.bytesPerRow;
    } else if (image.format.group == ImageFormatGroup.nv21 &&
        image.planes.length == 1) {
      format = InputImageFormat.nv21;
      bytes = image.planes.first.bytes;
      bytesPerRow = image.planes.first.bytesPerRow;
    } else if (image.format.group == ImageFormatGroup.yuv420 &&
        image.planes.length == 3) {
      format = InputImageFormat.nv21;
      bytes = _yuv420ToNv21(image);
      bytesPerRow = image.width;
    } else {
      return null;
    }

    final inputImage = InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: bytesPerRow,
      ),
    );

    final isRotated = rotation == InputImageRotation.rotation90deg ||
        rotation == InputImageRotation.rotation270deg;
    final uprightSize = isRotated
        ? Size(image.height.toDouble(), image.width.toDouble())
        : Size(image.width.toDouble(), image.height.toDouble());

    return _ConvertedCameraFrame(
      inputImage: inputImage,
      uprightSize: uprightSize,
    );
  }

  Uint8List _yuv420ToNv21(CameraImage image) {
    final width = image.width;
    final height = image.height;
    final yPlane = image.planes[0];
    final uPlane = image.planes[1];
    final vPlane = image.planes[2];

    final out = Uint8List(width * height + (width * height) ~/ 2);
    var dst = 0;

    for (var y = 0; y < height; y++) {
      final rowStart = y * yPlane.bytesPerRow;
      out.setRange(dst, dst + width, yPlane.bytes, rowStart);
      dst += width;
    }

    final uvHeight = height ~/ 2;
    final uvWidth = width ~/ 2;
    final uPixelStride = uPlane.bytesPerPixel ?? 1;
    final vPixelStride = vPlane.bytesPerPixel ?? 1;

    for (var y = 0; y < uvHeight; y++) {
      final uRow = y * uPlane.bytesPerRow;
      final vRow = y * vPlane.bytesPerRow;
      for (var x = 0; x < uvWidth; x++) {
        out[dst++] = vPlane.bytes[vRow + x * vPixelStride];
        out[dst++] = uPlane.bytes[uRow + x * uPixelStride];
      }
    }

    return out;
  }

  LiveFaceFrameSample _buildFrameSample({
    required List<Face> faces,
    required Size uprightImageSize,
    required DateTime timestamp,
  }) {
    if (faces.isEmpty) {
      return LiveFaceFrameSample(
        faceCount: 0,
        imageSize: uprightImageSize,
        timestamp: timestamp,
      );
    }

    if (faces.length > 1) {
      return LiveFaceFrameSample(
        faceCount: faces.length,
        boundingBox: faces.first.boundingBox,
        imageSize: uprightImageSize,
        timestamp: timestamp,
      );
    }

    final face = faces.first;
    final hasRequired =
        face.landmarks[FaceLandmarkType.leftEye] != null &&
            face.landmarks[FaceLandmarkType.rightEye] != null &&
            face.landmarks[FaceLandmarkType.noseBase] != null;

    return LiveFaceFrameSample(
      faceCount: 1,
      boundingBox: face.boundingBox,
      imageSize: uprightImageSize,
      headEulerAngleX: face.headEulerAngleX,
      headEulerAngleY: face.headEulerAngleY,
      headEulerAngleZ: face.headEulerAngleZ,
      leftEyeOpenProbability: face.leftEyeOpenProbability,
      rightEyeOpenProbability: face.rightEyeOpenProbability,
      hasRequiredLandmarks: hasRequired,
      timestamp: timestamp,
    );
  }

  Future<void> _captureAndVerify({bool? livenessVerified}) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _verifying) {
      return;
    }

    final effectiveLiveness = livenessVerified ?? _livenessVerified;

    setState(() {
      _verifying = true;
      _verificationError = null;
    });

    try {
      await _stopImageStreamSafely(controller);
      final xFile = await controller.takePicture();
      final liveFile = File(xFile.path);

      final result = await widget.faceVerificationService.verifyLiveFace(
        idFace: widget.idFace,
        liveSelfieImage: liveFile,
        livenessVerified: effectiveLiveness,
      );

      if (!mounted) return;

      if (result.errorMessage != null) {
        _livenessTracker.reset();
        setState(() {
          _verifying = false;
          _autoCaptureTriggered = false;
          _livenessVerified = false;
          _verificationError = result.errorMessage;
          _guidanceState = const LiveFaceGuidanceState(
            step: LivenessStep.alignFace,
            isReadyForCapture: false,
            hasValidFace: false,
            headline: 'Center your face',
            instruction: 'Position your face inside the oval and blink once.',
          );
        });
        await _startImageStreamIfSupported(controller);
        return;
      }

      Navigator.of(context).pop(result);
    } catch (e) {
      if (mounted) {
        _livenessTracker.reset();
        setState(() {
          _verifying = false;
          _autoCaptureTriggered = false;
          _livenessVerified = false;
          _verificationError =
              'Could not capture live face photo: ${e.toString()}';
        });
        await _startImageStreamIfSupported(controller);
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (controller != null && controller.value.isInitialized) {
        _controller = null;
        _stopImageStreamSafely(controller).whenComplete(controller.dispose);
      }
    } else if (state == AppLifecycleState.resumed) {
      _initFrontCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      _stopImageStreamSafely(controller).whenComplete(controller.dispose);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final canManualCapture =
        !_initializing &&
        _cameraError == null &&
        (_streamUnavailable || !_streamActive || _livenessVerified);

    return Scaffold(
      backgroundColor: AppColors.screenBg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: RegistrationNavHeader(
                title: 'Identity verification',
                currentStep: 5,
                onBack: () => Navigator.of(context).pop(null),
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),
                    Text('LIVE FACE SCAN', style: AppTypography.stepTag),
                    const SizedBox(height: 10),
                    Text(
                      'Look at the camera',
                      style: AppTypography.screenHeadline,
                    ),
                    if (_streamActive) ...[
                      const SizedBox(height: 12),
                      _LivenessProgressBar(step: _guidanceState.step),
                    ],
                    const SizedBox(height: 16),
                    AspectRatio(
                      aspectRatio: 1,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Container(
                          color: AppColors.brandDarkGreen,
                          child: _buildViewport(),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (_verificationError != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.errorBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.errorRed.withValues(alpha: 0.35),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              size: 18,
                              color: AppColors.errorRed,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _verificationError!,
                                style: AppTypography.errorText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    Text(
                      _streamActive
                          ? _guidanceState.instruction
                          : 'Center your face inside the frame and keep a neutral expression while we compare it with your ID photo.',
                      style: AppTypography.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  PrimaryButton(
                    key: const Key('live_face_capture_button'),
                    label: _verifying
                        ? 'Comparing Faces...'
                        : (_streamActive && !_livenessVerified)
                            ? 'Blink Once to Capture'
                            : 'Scan & Verify Face',
                    isEnabled: canManualCapture,
                    isLoading: _verifying,
                    onPressed: _captureAndVerify,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Processed locally on your device · not uploaded to external servers.',
                    style: AppTypography.helperText,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildViewport() {
    if (_cameraError != null) {
      return _FrontCameraErrorOverlay(
        message: _cameraError!,
        onRetry: _initFrontCamera,
      );
    }

    if (_initializing) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.brandLime),
      );
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return _FrontCameraErrorOverlay(
        message: 'Front camera unavailable.',
        onRetry: _initFrontCamera,
      );
    }

    final previewSize = controller.value.previewSize;
    final ovalColor = _guidanceState.step == LivenessStep.blinkDetected ||
            _guidanceState.step == LivenessStep.readyToCapture
        ? AppColors.brandLime
        : _guidanceState.hasValidFace
            ? AppColors.brandLime
            : Colors.white.withValues(alpha: 0.72);

    return Stack(
      children: [
        Positioned.fill(
          child: previewSize != null
              ? FittedBox(
                  fit: BoxFit.cover,
                  clipBehavior: Clip.hardEdge,
                  child: SizedBox(
                    width: previewSize.height,
                    height: previewSize.width,
                    child: CameraPreview(controller),
                  ),
                )
              : CameraPreview(controller),
        ),
        Center(
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: 190,
            height: 235,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(110),
              border: Border.all(
                color: ovalColor,
                width: _guidanceState.hasValidFace ? 3.2 : 2.2,
              ),
            ),
          ),
        ),
        if (_streamActive && !_verifying)
          Positioned(
            bottom: 14,
            left: 16,
            right: 16,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: AppColors.brandDarkGreen.withValues(alpha: 0.90),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _guidanceState.isReadyForCapture
                          ? Icons.verified_rounded
                          : _guidanceState.hasValidFace
                              ? Icons.visibility_outlined
                              : Icons.face_retouching_natural,
                      size: 16,
                      color: _guidanceState.hasValidFace
                          ? AppColors.brandLime
                          : Colors.white70,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _guidanceState.headline,
                        style: AppTypography.badgeText.copyWith(
                          color: Colors.white,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        if (_verifying)
          Container(
            color: Colors.black45,
            child: const Center(
              child: CircularProgressIndicator(color: AppColors.brandLime),
            ),
          ),
      ],
    );
  }
}

class _LivenessProgressBar extends StatelessWidget {
  final LivenessStep step;

  const _LivenessProgressBar({required this.step});

  @override
  Widget build(BuildContext context) {
    final aligned = step != LivenessStep.alignFace;
    final blinked = step == LivenessStep.blinkDetected ||
        step == LivenessStep.readyToCapture;
    final verified = step == LivenessStep.readyToCapture;

    return Row(
      children: [
        _StepChip(label: '1. Align', active: true, completed: aligned),
        const SizedBox(width: 8),
        _StepChip(label: '2. Blink', active: aligned, completed: blinked),
        const SizedBox(width: 8),
        _StepChip(label: '3. Match', active: blinked, completed: verified),
      ],
    );
  }
}

class _StepChip extends StatelessWidget {
  final String label;
  final bool active;
  final bool completed;

  const _StepChip({
    required this.label,
    required this.active,
    required this.completed,
  });

  @override
  Widget build(BuildContext context) {
    final bg = completed
        ? AppColors.brandDarkGreen
        : active
            ? AppColors.badgeBg
            : Colors.white;
    final fg = completed
        ? Colors.white
        : active
            ? AppColors.brandDarkGreen
            : AppColors.textMuted;

    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: completed || active
                ? AppColors.brandDarkGreen.withValues(alpha: 0.35)
                : AppColors.cardBorder,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              completed
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 14,
              color: completed ? AppColors.brandLime : fg,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                style: AppTypography.badgeText.copyWith(color: fg),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ConvertedCameraFrame {
  final InputImage inputImage;
  final Size uprightSize;

  const _ConvertedCameraFrame({
    required this.inputImage,
    required this.uprightSize,
  });
}

class _FrontCameraErrorOverlay extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _FrontCameraErrorOverlay({
    required this.message,
    required this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(
            Icons.camera_front_outlined,
            color: Colors.white54,
            size: 48,
          ),
          const SizedBox(height: 14),
          Text(
            message,
            style: AppTypography.bodySmall.copyWith(color: Colors.white70),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 14),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              GestureDetector(
                onTap: onRetry,
                child: Text(
                  'Retry',
                  style: AppTypography.linkText.copyWith(color: Colors.white),
                ),
              ),
              const SizedBox(width: 20),
              GestureDetector(
                onTap: () => openAppSettings(),
                child: Text(
                  'Open Settings',
                  style: AppTypography.linkText.copyWith(
                    color: AppColors.brandLime,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
