import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../models/face_verification_models.dart';
import '../../models/local_account.dart';
import '../../services/account_repository.dart';
import '../../services/face_verification_service.dart';
import '../../theme/app_colors.dart';
import '../../theme/app_typography.dart';
import '../../widgets/primary_button.dart';
import '../../widgets/registration_nav_header.dart';
import 'id_face_capture_screen.dart';
import 'live_face_verification_screen.dart';

typedef IdPhotoCaptureLauncher = Future<IdFaceCaptureResult?> Function(
  BuildContext context,
  FaceVerificationService service,
);

typedef LiveFaceVerificationLauncher = Future<FaceVerificationResult?> Function(
  BuildContext context,
  IdFaceCaptureResult idFace,
  FaceVerificationService service,
);

/// Face Verification Screen (Figma node 5-12040)
class FaceVerificationScreen extends StatefulWidget {
  final LocalAccount account;
  final VoidCallback onSkip;
  final VoidCallback? onVerified;
  final VoidCallback? onBack;
  final ValueChanged<LocalAccount>? onAccountUpdated;
  final FaceVerificationService? faceVerificationService;
  final AccountRepository? accountRepository;
  final IdPhotoCaptureLauncher? idPhotoCaptureLauncher;
  final LiveFaceVerificationLauncher? liveFaceVerificationLauncher;

  const FaceVerificationScreen({
    super.key,
    required this.account,
    required this.onSkip,
    this.onVerified,
    this.onBack,
    this.onAccountUpdated,
    this.faceVerificationService,
    this.accountRepository,
    this.idPhotoCaptureLauncher,
    this.liveFaceVerificationLauncher,
  });

  @override
  State<FaceVerificationScreen> createState() => _FaceVerificationScreenState();
}

class _FaceVerificationScreenState extends State<FaceVerificationScreen> {
  late final FaceVerificationService _service;
  late final bool _ownsService;

  IdFaceCaptureResult? _capturedIdFace;
  FaceVerificationResult? _verificationResult;
  String? _warningTitle;
  String? _warningMessage;
  bool _savingIdCapture = false;
  bool _savingVerification = false;
  bool _verificationSaved = false;

  bool get _isBusy => _savingIdCapture || _savingVerification;

  @override
  void initState() {
    super.initState();
    _ownsService = widget.faceVerificationService == null;
    _service =
        widget.faceVerificationService ?? MlKitFaceVerificationService();
  }

  @override
  void dispose() {
    final tempFiles = <File?>[
      ...?_capturedIdFace?.temporaryFiles,
      ...?_verificationResult?.temporaryFiles,
    ];
    if (tempFiles.isNotEmpty) {
      _service.clearTemporaryFiles(tempFiles);
    }
    if (_ownsService) {
      _service.dispose();
    }
    super.dispose();
  }

  List<double>? _toDoubleList(FaceSignature? signature) {
    final emb = signature?.embedding;
    if (emb == null || emb.isEmpty) return null;
    return emb.map((e) => e.toDouble()).toList(growable: false);
  }

  Future<void> _handleCaptureIdPhoto() async {
    if (_isBusy) return;
    final launcher = widget.idPhotoCaptureLauncher ??
        (ctx, service) => Navigator.of(ctx).push<IdFaceCaptureResult>(
              MaterialPageRoute(
                builder: (_) => IdFaceCaptureScreen(
                  faceVerificationService: service,
                ),
              ),
            );

    final result = await launcher(context, _service);
    if (!mounted || result == null) return;

    if (!result.success) {
      await _service.clearTemporaryFiles(result.temporaryFiles);
      if (!mounted) return;
      if (result.errorMessage != null) {
        setState(() {
          _warningTitle = 'ID Photo Required';
          _warningMessage = result.errorMessage;
        });
      }
      return;
    }

    final repo = widget.accountRepository;
    final idFaceEmbedding = _toDoubleList(result.signature);
    String? nonBlockingWarningTitle;
    String? nonBlockingWarningMessage;

    if (repo != null) {
      if (mounted) {
        setState(() {
          _savingIdCapture = true;
          _warningTitle = null;
          _warningMessage = null;
        });
      }
      try {
        final dupCheck = await repo.checkDuplicateIdentity(
          accountId: widget.account.id,
          idCardSha256: result.idCardSha256,
          idCardDhash: result.idCardDhash,
          idFaceEmbedding: idFaceEmbedding,
        );
        if (dupCheck.hasAnyConflict) {
          await _service.clearTemporaryFiles(result.temporaryFiles);
          if (!mounted) return;
          setState(() {
            _savingIdCapture = false;
            _warningTitle = 'Already Registered';
            _warningMessage = dupCheck.message;
          });
          return;
        }

        final idCardFile = result.idCardFile ?? result.croppedFaceFile;
        if (idCardFile != null && await idCardFile.exists()) {
          final updatedAccount = await repo.saveIdDocumentCapture(
            accountId: widget.account.id,
            idDocumentType: result.detectedIdType,
            idCardImage: idCardFile,
            croppedIdFaceImage: result.croppedFaceFile,
            idCardSha256: result.idCardSha256,
            idCardDhash: result.idCardDhash,
            idFaceEmbedding: idFaceEmbedding,
          );
          widget.onAccountUpdated?.call(updatedAccount);
        }
      } on DuplicateIdentityException catch (e) {
        await _service.clearTemporaryFiles(result.temporaryFiles);
        if (!mounted) return;
        setState(() {
          _savingIdCapture = false;
          _warningTitle = 'Already Registered';
          _warningMessage = e.message;
        });
        return;
      } on AccountRepositoryException catch (e) {
        nonBlockingWarningTitle = 'Could Not Save ID Photo';
        nonBlockingWarningMessage = e.message;
      } catch (_) {
        nonBlockingWarningTitle = 'Could Not Save ID Photo';
        nonBlockingWarningMessage =
            'Could not upload your captured ID photo right now. You can still retry or continue verification.';
      }
    }

    final newPaths = result.temporaryFiles
        .whereType<File>()
        .map((f) => f.path)
        .toSet();
    final staleFiles = <File?>[
      ...(_capturedIdFace?.temporaryFiles ?? const []),
      ...(_verificationResult?.temporaryFiles ?? const []),
    ].where((f) => f != null && !newPaths.contains(f.path)).toList();
    if (staleFiles.isNotEmpty) {
      await _service.clearTemporaryFiles(staleFiles);
    }

    if (!mounted) return;
    setState(() {
      _savingIdCapture = false;
      _capturedIdFace = result;
      _verificationResult = null;
      _verificationSaved = false;
      _warningTitle = nonBlockingWarningTitle;
      _warningMessage = nonBlockingWarningMessage;
    });
  }

  Future<void> _handleStartFaceVerification() async {
    if (_isBusy) return;
    final idFace = _capturedIdFace;
    if (idFace == null || !idFace.success || idFace.signature == null) {
      const prompt =
          'Please capture your ID photo first before starting face verification.';
      setState(() {
        _warningTitle = 'ID Photo Required';
        _warningMessage = prompt;
      });
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(prompt),
            backgroundColor: AppColors.errorRed,
          ),
        );
      return;
    }

    setState(() {
      _warningTitle = null;
      _warningMessage = null;
    });

    final launcher = widget.liveFaceVerificationLauncher ??
        (ctx, capturedId, service) =>
            Navigator.of(ctx).push<FaceVerificationResult>(
              MaterialPageRoute(
                builder: (_) => LiveFaceVerificationScreen(
                  idFace: capturedId,
                  faceVerificationService: service,
                ),
              ),
            );

    final result = await launcher(context, idFace, _service);
    if (!mounted || result == null) return;

    final staleLive = _verificationResult?.liveFaceFile;
    if (staleLive != null && staleLive.path != result.liveFaceFile?.path) {
      await _service.clearTemporaryFiles([staleLive]);
    }

    if (!mounted) return;
    if (!result.isMatch) {
      setState(() {
        _verificationResult = result;
        _verificationSaved = false;
        _warningTitle = null;
        _warningMessage = null;
      });
      return;
    }

    final repo = widget.accountRepository;
    if (repo != null) {
      setState(() {
        _savingVerification = true;
        _warningTitle = null;
        _warningMessage = null;
      });
      try {
        final dupCheck = await repo.checkDuplicateIdentity(
          accountId: widget.account.id,
          idCardSha256: idFace.idCardSha256,
          idCardDhash: idFace.idCardDhash,
          idFaceEmbedding: _toDoubleList(idFace.signature),
          liveFaceEmbedding: _toDoubleList(result.liveSignature),
        );
        if (dupCheck.hasAnyConflict) {
          await _service.clearTemporaryFiles(result.temporaryFiles);
          if (!mounted) return;
          setState(() {
            _savingVerification = false;
            _verificationResult = null;
            _verificationSaved = false;
            _warningTitle = 'Already Registered';
            _warningMessage = dupCheck.message;
          });
          return;
        }
      } on AccountRepositoryException catch (e) {
        if (!mounted) return;
        setState(() {
          _savingVerification = false;
          _verificationResult = result;
          _verificationSaved = false;
          _warningTitle = 'Could Not Save';
          _warningMessage = e.message;
        });
        return;
      } catch (_) {
        // Proceed to _persistVerificationResult which surfaces connection errors.
      }
    }

    if (!mounted) return;
    setState(() {
      _verificationResult = result;
      _verificationSaved = false;
      _warningTitle = null;
      _warningMessage = null;
    });

    await _persistVerificationResult(idFace, result);
  }

  Future<bool> _persistVerificationResult(
    IdFaceCaptureResult idFace,
    FaceVerificationResult result,
  ) async {
    final repo = widget.accountRepository;
    if (repo == null) {
      if (mounted) {
        setState(() {
          _savingVerification = false;
          _verificationSaved = true;
        });
      }
      return true;
    }

    final idCardFile = idFace.idCardFile ?? idFace.croppedFaceFile;
    final liveFaceFile = result.liveFaceFile;
    final hasRealFiles = idCardFile != null &&
        liveFaceFile != null &&
        await idCardFile.exists() &&
        await liveFaceFile.exists();

    if (!hasRealFiles) {
      await repo.markFaceVerified(widget.account.id);
      if (mounted) {
        setState(() {
          _savingVerification = false;
          _verificationSaved = true;
          _warningTitle = null;
          _warningMessage = null;
        });
      }
      return true;
    }

    if (mounted) {
      setState(() {
        _savingVerification = true;
        _warningTitle = null;
        _warningMessage = null;
      });
    }

    try {
      final updatedAccount = await repo.saveIdentityVerification(
        accountId: widget.account.id,
        idDocumentType: idFace.detectedIdType,
        idCardImage: idCardFile,
        croppedIdFaceImage: idFace.croppedFaceFile,
        liveSelfieImage: liveFaceFile,
        similarityScore: result.similarityScore,
        livenessVerified: result.livenessVerified,
        idCardSha256: idFace.idCardSha256,
        idCardDhash: idFace.idCardDhash,
        idFaceEmbedding: _toDoubleList(idFace.signature),
        liveFaceEmbedding: _toDoubleList(result.liveSignature),
      );
      widget.onAccountUpdated?.call(updatedAccount);
      if (mounted) {
        setState(() {
          _savingVerification = false;
          _verificationSaved = true;
          _warningTitle = null;
          _warningMessage = null;
        });
      }
      return true;
    } on DuplicateIdentityException catch (e) {
      await _service.clearTemporaryFiles(result.temporaryFiles);
      if (mounted) {
        setState(() {
          _savingVerification = false;
          _verificationResult = null;
          _verificationSaved = false;
          _warningTitle = 'Already Registered';
          _warningMessage = e.message;
        });
      }
      return false;
    } on AccountRepositoryException catch (e) {
      if (mounted) {
        setState(() {
          _savingVerification = false;
          _verificationSaved = false;
          _warningTitle = 'Could Not Save';
          _warningMessage = e.message;
        });
      }
      return false;
    } catch (_) {
      if (mounted) {
        setState(() {
          _savingVerification = false;
          _verificationSaved = false;
          _warningTitle = 'Could Not Save';
          _warningMessage =
              'Could not save your verified ID and face photo to the database. Please check your connection and try again.';
        });
      }
      return false;
    }
  }

  Future<void> _handleSkip() async {
    if (_isBusy) return;
    await _cleanupCapturedFile();
    if (!mounted) return;
    widget.onSkip();
  }

  Future<void> _handleContinueAfterVerify() async {
    if (_isBusy) return;
    final idFace = _capturedIdFace;
    final result = _verificationResult;
    if (result != null &&
        result.isMatch &&
        !_verificationSaved &&
        idFace != null) {
      final saved = await _persistVerificationResult(idFace, result);
      if (!saved || !mounted) return;
    }
    await _cleanupCapturedFile();
    if (!mounted) return;
    (widget.onVerified ?? widget.onSkip)();
  }

  Future<void> _cleanupCapturedFile() async {
    final files = <File?>[
      ...?_capturedIdFace?.temporaryFiles,
      ...?_verificationResult?.temporaryFiles,
    ];
    if (files.isNotEmpty) {
      await _service.clearTemporaryFiles(files);
    }
    if (mounted) {
      setState(() {
        _capturedIdFace = null;
        _verificationResult = null;
        _verificationSaved = false;
        _warningTitle = null;
        _warningMessage = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasIdPhoto = _capturedIdFace != null && _capturedIdFace!.success;
    final isVerified = _verificationResult?.isMatch == true;
    final detectedIdName = _capturedIdFace?.detectedIdType?.shortName;

    return Scaffold(
      backgroundColor: AppColors.screenBg,
      body: SafeArea(
        child: Column(
          children: [
            // Navigation Header & Step 5 of 6 Progress
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24.0),
              child: RegistrationNavHeader(
                title: 'Create your account',
                currentStep: 5,
                onBack: _isBusy ? null : widget.onBack,
              ),
            ),
            const SizedBox(height: 12),

            // Scrollable Content Body
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const SizedBox(height: 8),

                    Text(
                      'OPTIONAL / VERIFY NOW OR LATER',
                      style: AppTypography.stepTag,
                    ),
                    const SizedBox(height: 10),

                    Text(
                      'Verify Your Identity',
                      style: AppTypography.screenHeadline,
                    ),
                    const SizedBox(height: 10),

                    Text(
                      'First capture a photo of your supported Philippine ID card, then scan your live face to compare and save your verification.',
                      style: AppTypography.bodyMedium,
                    ),
                    const SizedBox(height: 20),

                    Text(
                      hasIdPhoto
                          ? (detectedIdName != null
                              ? '$detectedIdName captured. Start face verification when ready.'
                              : 'ID photo captured. Start face verification when ready.')
                          : 'Capture your ID photo first, then scan your face.',
                      style: AppTypography.inputLabel.copyWith(
                        color: AppColors.brandDarkGreen,
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Preview Card (SVG placeholder or captured temporary ID photo)
                    _buildPreviewCard(hasIdPhoto: hasIdPhoto),

                    if (_warningMessage != null) ...[
                      const SizedBox(height: 14),
                      _StatusBanner(
                        key: const Key('face_verification_warning_banner'),
                        isSuccess: false,
                        title: _warningTitle ??
                            (isVerified ? 'Could Not Save' : 'ID Photo Required'),
                        message: _warningMessage!,
                      ),
                    ],

                    if (_verificationResult != null) ...[
                      const SizedBox(height: 14),
                      _StatusBanner(
                        key: const Key('face_verification_result_banner'),
                        isSuccess: _verificationResult!.isMatch,
                        title: _verificationResult!.statusLabel,
                        message: _verificationResult!.message,
                      ),
                    ],

                    const SizedBox(height: 14),

                    // Privacy & storage notice
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.badgeBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        'Your ID photo and live face scan are verified on-device first, then stored privately in your account for identity verification.',
                        style: AppTypography.helperText,
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),

            // Bottom Action Dock
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton.icon(
                      key: const Key('capture_id_photo_button'),
                      onPressed: _isBusy ? null : _handleCaptureIdPhoto,
                      icon: Icon(
                        hasIdPhoto
                            ? Icons.refresh_rounded
                            : Icons.badge_outlined,
                        size: 20,
                      ),
                      label: Text(
                        _savingIdCapture
                            ? 'Saving ID Photo...'
                            : (hasIdPhoto
                                ? 'Retake ID Photo'
                                : 'Capture ID Photo'),
                        style: AppTypography.buttonText.copyWith(
                          color: AppColors.brandDarkGreen,
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        backgroundColor: AppColors.badgeBg,
                        foregroundColor: AppColors.brandDarkGreen,
                        side: const BorderSide(
                          color: AppColors.brandDarkGreen,
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  if (isVerified)
                    PrimaryButton(
                      key: const Key('face_verification_continue_button'),
                      label: _savingVerification
                          ? 'Saving Verification...'
                          : (!_verificationSaved &&
                                  widget.accountRepository != null
                              ? 'Retry Save & Continue'
                              : 'Continue'),
                      isLoading: _savingVerification,
                      isEnabled: !_isBusy,
                      onPressed: _handleContinueAfterVerify,
                    )
                  else
                    PrimaryButton(
                      key: const Key('start_face_verification_button'),
                      label: _savingVerification
                          ? 'Checking Identity...'
                          : 'Start Face Verification',
                      isLoading: _savingVerification,
                      isEnabled: !_isBusy,
                      onPressed: _handleStartFaceVerification,
                    ),
                  const SizedBox(height: 10),

                  // Functional Skip Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: OutlinedButton(
                      key: const Key('skip_face_verification_button'),
                      onPressed: _isBusy ? null : _handleSkip,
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
                        'Skip for Now',
                        style: AppTypography.buttonText.copyWith(
                          color: AppColors.brandDarkGreen,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPreviewCard({required bool hasIdPhoto}) {
    final previewFile = _capturedIdFace?.displayImageFile;
    final hasIdCardPreview = _capturedIdFace?.idCardFile != null;
    final hasValidFile =
        hasIdPhoto && previewFile != null && previewFile.existsSync();

    String badgeLabel = 'FACE VERIFICATION';
    Color badgeBg = AppColors.brandDarkGreen;
    if (_verificationResult != null) {
      if (_verificationResult!.isMatch) {
        badgeLabel = 'IDENTITY VERIFIED';
        badgeBg = AppColors.brandDarkGreen;
      } else {
        badgeLabel = 'NOT MATCHED';
        badgeBg = AppColors.errorRed;
      }
    } else if (hasIdPhoto) {
      badgeLabel = 'ID PHOTO CAPTURED';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.badgeBg,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Stack(
        alignment: Alignment.bottomCenter,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: AspectRatio(
              aspectRatio: hasIdPhoto && hasIdCardPreview ? 1.586 : 240 / 260,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: hasIdPhoto
                    ? (hasValidFile
                        ? Image.file(
                            previewFile,
                            key: ValueKey(previewFile.path),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _capturedFallback(),
                          )
                        : _capturedFallback())
                    : SvgPicture.asset(
                        'assets/svg/face_verification_preview.svg',
                        fit: BoxFit.cover,
                      ),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            child: Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 14,
                vertical: 6,
              ),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                badgeLabel,
                style: AppTypography.badgeText.copyWith(
                  color: Colors.white,
                  letterSpacing: 0.6,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _capturedFallback() {
    return Container(
      color: AppColors.sageGreen,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.badge_outlined,
              size: 56,
              color: AppColors.brandDarkGreen,
            ),
            const SizedBox(height: 8),
            Text(
              'ID Photo Ready',
              style: AppTypography.inputLabel.copyWith(
                color: AppColors.brandDarkGreen,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final bool isSuccess;
  final String title;
  final String message;

  const _StatusBanner({
    super.key,
    required this.isSuccess,
    required this.title,
    required this.message,
  });

  @override
  Widget build(BuildContext context) {
    final bgColor = isSuccess ? AppColors.badgeBg : AppColors.errorBg;
    final accentColor =
        isSuccess ? AppColors.brandDarkGreen : AppColors.errorRed;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: accentColor.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isSuccess
                ? Icons.verified_user_outlined
                : Icons.error_outline_rounded,
            size: 20,
            color: accentColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.inputLabel.copyWith(
                    color: accentColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  style: isSuccess
                      ? AppTypography.bodySmall
                      : AppTypography.errorText,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
