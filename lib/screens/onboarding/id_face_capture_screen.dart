import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../models/face_verification_models.dart';
import '../../services/face_verification_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/registration_nav_header.dart';

/// Captures the user's entire ID card using the rear camera at normal focus
/// distance, displays a review screen with Retake / Confirm options, and
/// extracts the temporary ID card image + face embedding on-device.
class IdFaceCaptureScreen extends StatefulWidget {
  final FaceVerificationService faceVerificationService;

  const IdFaceCaptureScreen({
    super.key,
    required this.faceVerificationService,
  });

  @override
  State<IdFaceCaptureScreen> createState() => _IdFaceCaptureScreenState();
}

class _IdFaceCaptureScreenState extends State<IdFaceCaptureScreen>
    with WidgetsBindingObserver {
  /// ISO/IEC 7810 ID-1 card aspect ratio (width / height).
  static const double _idCardAspectRatio = 1.586;
  static const double _cardGuideWidthFraction = 0.88;

  CameraController? _controller;
  File? _capturedFile;
  bool _initializing = true;
  bool _extracting = false;
  String? _cameraError;
  String? _extractionError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initCamera();
  }

  Future<void> _initCamera() async {
    if (mounted) {
      setState(() {
        _initializing = true;
        _cameraError = null;
      });
    }

    final status = await Permission.camera.request();
    if (!status.isGranted) {
      if (mounted) {
        setState(() {
          _cameraError =
              'Camera permission is required to capture your ID photo. '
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
            _cameraError = 'No camera found on this device.';
            _initializing = false;
          });
        }
        return;
      }

      final backCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final previous = _controller;
      _controller = null;
      await previous?.dispose();

      final controller = CameraController(
        backCamera,
        ResolutionPreset.high,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      await controller.initialize();
      try {
        await controller.setFocusMode(FocusMode.auto);
      } catch (_) {
        // Ignore if device does not support explicit focus mode changes.
      }

      if (!mounted) {
        await controller.dispose();
        return;
      }

      setState(() {
        _controller = controller;
        _initializing = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _cameraError = 'Could not initialize camera: ${e.toString()}';
          _initializing = false;
        });
      }
    }
  }

  Future<void> _handleTapToFocus(
    TapDownDetails details,
    BoxConstraints constraints,
  ) async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;
    if (!controller.value.focusPointSupported) return;

    final dx = (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0);
    final dy =
        (details.localPosition.dy / constraints.maxHeight).clamp(0.0, 1.0);
    try {
      await controller.setFocusPoint(Offset(dx, dy));
      if (controller.value.exposurePointSupported) {
        await controller.setExposurePoint(Offset(dx, dy));
      }
    } catch (_) {
      // Best-effort focus/exposure metering.
    }
  }

  Future<void> _takePicture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) return;

    try {
      final xFile = await controller.takePicture();
      if (mounted) {
        setState(() {
          _capturedFile = File(xFile.path);
          _extractionError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to capture photo: ${e.toString()}'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _retake() async {
    final fileToDelete = _capturedFile;
    setState(() {
      _capturedFile = null;
      _extractionError = null;
    });
    if (fileToDelete != null) {
      await widget.faceVerificationService.clearTemporaryFiles([fileToDelete]);
    }
  }

  Future<void> _confirm() async {
    final captured = _capturedFile;
    if (captured == null || _extracting) return;

    setState(() {
      _extracting = true;
      _extractionError = null;
    });

    final result = await widget.faceVerificationService.extractIdFace(
      captured,
    );
    if (!mounted) {
      if (result.success) {
        await widget.faceVerificationService
            .clearTemporaryFiles(result.temporaryFiles);
      }
      return;
    }

    if (result.success) {
      _capturedFile = null;
      Navigator.of(context).pop(result);
      return;
    }

    setState(() {
      _extracting = false;
      _capturedFile = null;
      _extractionError = result.errorMessage ??
          'Could not locate a clear portrait on your ID card. Please retake.';
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (controller != null && controller.value.isInitialized) {
        _controller = null;
        controller.dispose();
      }
    } else if (state == AppLifecycleState.resumed && _capturedFile == null) {
      _initCamera();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    if (_capturedFile != null) {
      widget.faceVerificationService.clearTemporaryFiles([_capturedFile]);
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inReview = _capturedFile != null;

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
                    Text('ID PHOTO CAPTURE', style: AppTypography.stepTag),
                    const SizedBox(height: 10),
                    Text(
                      inReview ? 'Review ID photo' : 'Capture ID photo',
                      style: AppTypography.screenHeadline,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      inReview
                          ? 'Confirm your entire ID card and printed portrait are sharp, well-lit, and free of glare.'
                          : 'Position your entire ID card inside the frame at a comfortable focus distance.',
                      style: AppTypography.bodyMedium,
                    ),
                    const SizedBox(height: 18),
                    if (_extractionError != null) ...[
                      Container(
                        width: double.infinity,
                        margin: const EdgeInsets.only(bottom: 14),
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
                                _extractionError!,
                                style: AppTypography.errorText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
                    if (inReview) ...[
                      const SizedBox(height: 18),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: const Column(
                          children: [
                            _CheckItem(
                              'All four corners of your ID card are visible',
                            ),
                            SizedBox(height: 10),
                            _CheckItem(
                              'Your portrait photo on the ID is sharp with no glare',
                            ),
                            SizedBox(height: 10),
                            _CheckItem(
                              'Whole ID photo is saved privately for verification',
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      const SizedBox(height: 10),
                      Center(
                        child: Text(
                          'Hold steady at normal distance · tap preview to focus.',
                          style: AppTypography.helperText,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ],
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
                  if (inReview) ...[
                    Row(
                      children: [
                        Expanded(
                          child: SizedBox(
                            height: 54,
                            child: OutlinedButton(
                              key: const Key('id_face_retake_button'),
                              onPressed: _extracting ? null : _retake,
                              style: OutlinedButton.styleFrom(
                                backgroundColor: Colors.white,
                                foregroundColor: AppColors.brandDarkGreen,
                                side: const BorderSide(
                                  color: AppColors.cardBorder,
                                  width: 1.0,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                'Retake',
                                style: AppTypography.buttonText.copyWith(
                                  color: AppColors.brandDarkGreen,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: PrimaryButton(
                            key: const Key('id_face_confirm_button'),
                            label: _extracting
                                ? 'Analyzing ID...'
                                : 'Confirm',
                            isLoading: _extracting,
                            onPressed: _confirm,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Supported Philippine IDs are verified on-device first. Verified ID and selfie photos are saved securely to your account.',
                      style: AppTypography.helperText,
                      textAlign: TextAlign.center,
                    ),
                  ] else ...[
                    PrimaryButton(
                      key: const Key('id_face_take_picture_button'),
                      label: 'Take Picture',
                      isEnabled: !_initializing && _cameraError == null,
                      onPressed: _takePicture,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Capturing your ID card lets us extract your reference photo automatically.',
                      style: AppTypography.helperText,
                      textAlign: TextAlign.center,
                    ),
                  ],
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
      return _CameraErrorOverlay(
        message: _cameraError!,
        onRetry: _initCamera,
      );
    }

    if (_capturedFile != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          Image.file(_capturedFile!, fit: BoxFit.cover),
          _CardFrameOverlay(
            widthFraction: _cardGuideWidthFraction,
            aspectRatio: _idCardAspectRatio,
            showScrim: false,
          ),
          if (_extracting)
            Container(
              color: Colors.black45,
              child: const Center(
                child: CircularProgressIndicator(color: AppColors.brandLime),
              ),
            ),
        ],
      );
    }

    if (_initializing) {
      return const Center(
        child: CircularProgressIndicator(color: AppColors.brandLime),
      );
    }

    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      return _CameraErrorOverlay(
        message: 'Camera unavailable.',
        onRetry: _initCamera,
      );
    }

    final previewSize = controller.value.previewSize;
    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (details) => _handleTapToFocus(details, constraints),
          child: Stack(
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
              const _CardFrameOverlay(
                widthFraction: _cardGuideWidthFraction,
                aspectRatio: _idCardAspectRatio,
                showScrim: true,
              ),
              Positioned(
                bottom: 14,
                left: 16,
                right: 16,
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandDarkGreen.withValues(alpha: 0.88),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      'Fit entire ID card inside frame',
                      style:
                          AppTypography.badgeText.copyWith(color: Colors.white),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CardFrameOverlay extends StatelessWidget {
  final double widthFraction;
  final double aspectRatio;
  final bool showScrim;

  const _CardFrameOverlay({
    required this.widthFraction,
    required this.aspectRatio,
    required this.showScrim,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final frameW = constraints.maxWidth * widthFraction;
        final frameH = frameW / aspectRatio;
        final left = (constraints.maxWidth - frameW) * 0.5;
        final top = (constraints.maxHeight - frameH) * 0.5;
        final cardRect = Rect.fromLTWH(left, top, frameW, frameH);

        return Stack(
          children: [
            if (showScrim)
              Positioned.fill(
                child: CustomPaint(
                  painter: _CardMaskPainter(cardRect: cardRect),
                ),
              ),
            Positioned.fromRect(
              rect: cardRect,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.45),
                    width: 1.2,
                  ),
                ),
                child: Stack(
                  children: _cornerBrackets(),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _cornerBrackets() {
    const len = 22.0;
    const thick = 3.2;
    const color = AppColors.brandLime;

    return [
      Positioned(
        left: 0,
        top: 0,
        child: Container(width: len, height: thick, color: color),
      ),
      Positioned(
        left: 0,
        top: 0,
        child: Container(width: thick, height: len, color: color),
      ),
      Positioned(
        right: 0,
        top: 0,
        child: Container(width: len, height: thick, color: color),
      ),
      Positioned(
        right: 0,
        top: 0,
        child: Container(width: thick, height: len, color: color),
      ),
      Positioned(
        left: 0,
        bottom: 0,
        child: Container(width: len, height: thick, color: color),
      ),
      Positioned(
        left: 0,
        bottom: 0,
        child: Container(width: thick, height: len, color: color),
      ),
      Positioned(
        right: 0,
        bottom: 0,
        child: Container(width: len, height: thick, color: color),
      ),
      Positioned(
        right: 0,
        bottom: 0,
        child: Container(width: thick, height: len, color: color),
      ),
    ];
  }
}

class _CardMaskPainter extends CustomPainter {
  final Rect cardRect;

  const _CardMaskPainter({required this.cardRect});

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final hole = Path()
      ..addRRect(
        RRect.fromRectAndRadius(cardRect, const Radius.circular(14)),
      );
    final masked = Path.combine(PathOperation.difference, full, hole);
    canvas.drawPath(
      masked,
      Paint()..color = Colors.black.withValues(alpha: 0.42),
    );
  }

  @override
  bool shouldRepaint(covariant _CardMaskPainter oldDelegate) {
    return oldDelegate.cardRect != cardRect;
  }
}

class _CheckItem extends StatelessWidget {
  final String label;
  const _CheckItem(this.label);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.check_rounded,
          size: 16,
          color: AppColors.brandDarkGreen,
        ),
        const SizedBox(width: 10),
        Expanded(child: Text(label, style: AppTypography.bodySmall)),
      ],
    );
  }
}

class _CameraErrorOverlay extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _CameraErrorOverlay({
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
            Icons.camera_alt_outlined,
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
