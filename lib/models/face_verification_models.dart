import 'dart:io';
import 'dart:typed_data';
import 'dart:ui';

import 'id_document_type.dart';

/// L2-normalized deep facial embedding and geometric metadata extracted on-device.
class FaceSignature {
  /// L2-normalized embedding vector produced by MobileFaceNet (typically 192-D).
  final Float32List embedding;

  /// Scale-invariant facial landmark ratios normalized by inter-ocular distance.
  /// Empty if key landmarks were unavailable.
  final List<double> landmarkRatios;

  final double? headEulerAngleX;
  final double? headEulerAngleY;
  final double? headEulerAngleZ;

  const FaceSignature({
    required this.embedding,
    required this.landmarkRatios,
    this.headEulerAngleX,
    this.headEulerAngleY,
    this.headEulerAngleZ,
  });

  int get dimensions => embedding.length;
}

/// Result of capturing an ID photo and extracting the face photo printed on it.
class IdFaceCaptureResult {
  final bool success;

  /// Whole upright ID card image for display on the verification summary screen
  /// and persistence in the verification database.
  final File? idCardFile;

  /// Tight cropped portrait extracted from the ID card.
  final File? croppedFaceFile;

  /// SHA-256 hex digest of the captured whole ID card image bytes.
  final String? idCardSha256;

  /// 64-bit perceptual difference hash (16-char hex) of the captured ID card.
  final String? idCardDhash;

  final FaceSignature? signature;
  final IdDocumentType? detectedIdType;
  final String? errorMessage;

  const IdFaceCaptureResult._({
    required this.success,
    this.idCardFile,
    this.croppedFaceFile,
    this.idCardSha256,
    this.idCardDhash,
    this.signature,
    this.detectedIdType,
    this.errorMessage,
  });

  /// Preferred preview file: shows the whole captured ID card when available,
  /// falling back to [croppedFaceFile].
  File? get displayImageFile => idCardFile ?? croppedFaceFile;

  /// All temporary files held by this capture result.
  List<File?> get temporaryFiles => [idCardFile, croppedFaceFile];

  factory IdFaceCaptureResult.success({
    required File croppedFaceFile,
    File? idCardFile,
    String? idCardSha256,
    String? idCardDhash,
    required FaceSignature signature,
    IdDocumentType? detectedIdType,
  }) {
    return IdFaceCaptureResult._(
      success: true,
      idCardFile: idCardFile,
      croppedFaceFile: croppedFaceFile,
      idCardSha256: idCardSha256,
      idCardDhash: idCardDhash,
      signature: signature,
      detectedIdType: detectedIdType,
    );
  }

  factory IdFaceCaptureResult.failure(String message) {
    return IdFaceCaptureResult._(
      success: false,
      errorMessage: message,
    );
  }
}

/// Result of comparing a live front-camera face against the captured ID face.
class FaceVerificationResult {
  final bool isMatch;
  final double similarityScore;
  final double embeddingScore;
  final double geometryScore;
  final bool livenessVerified;
  final File? liveFaceFile;
  final FaceSignature? liveSignature;
  final String statusLabel;
  final String message;
  final String? errorMessage;

  const FaceVerificationResult({
    required this.isMatch,
    required this.similarityScore,
    this.embeddingScore = 0.0,
    this.geometryScore = 0.0,
    this.livenessVerified = false,
    this.liveFaceFile,
    this.liveSignature,
    required this.statusLabel,
    required this.message,
    this.errorMessage,
  });

  int get similarityPercent => (similarityScore * 100).round().clamp(0, 100);

  List<File?> get temporaryFiles => [liveFaceFile];

  factory FaceVerificationResult.error(String message) {
    return FaceVerificationResult(
      isMatch: false,
      similarityScore: 0.0,
      statusLabel: 'Verification Incomplete',
      message: message,
      errorMessage: message,
    );
  }
}

/// Result of checking whether a face or ID photo already belongs to another
/// registered account.
class DuplicateIdentityCheckResult {
  final bool faceAlreadyRegistered;
  final bool idAlreadyRegistered;

  const DuplicateIdentityCheckResult({
    this.faceAlreadyRegistered = false,
    this.idAlreadyRegistered = false,
  });

  bool get hasAnyConflict => faceAlreadyRegistered || idAlreadyRegistered;

  String get message {
    if (faceAlreadyRegistered && idAlreadyRegistered) {
      return 'This face and ID photo have already been registered before. '
          'Each face and ID can only be registered to one RideWise account.';
    }
    if (faceAlreadyRegistered) {
      return 'This face has already been registered before. '
          'Please sign in to your existing account or use a different account.';
    }
    if (idAlreadyRegistered) {
      return 'This ID photo has already been registered before. '
          'Please sign in to your existing account or capture a different ID.';
    }
    return '';
  }
}

/// Persisted metadata for an account's verified ID document and live face scan.
class IdentityVerificationRecord {
  final IdDocumentType? idDocumentType;
  final String idCardStoragePath;
  final String? idFaceStoragePath;
  final String? liveFaceStoragePath;
  final double? similarityScore;
  final bool livenessVerified;
  final DateTime? verifiedAt;
  final String? idCardSha256;
  final String? idCardDhash;
  final List<double>? idFaceEmbedding;
  final List<double>? liveFaceEmbedding;

  const IdentityVerificationRecord({
    this.idDocumentType,
    required this.idCardStoragePath,
    this.idFaceStoragePath,
    this.liveFaceStoragePath,
    this.similarityScore,
    this.livenessVerified = false,
    this.verifiedAt,
    this.idCardSha256,
    this.idCardDhash,
    this.idFaceEmbedding,
    this.liveFaceEmbedding,
  });

  bool get isFullyVerified =>
      liveFaceStoragePath != null &&
      liveFaceStoragePath!.trim().isNotEmpty &&
      verifiedAt != null;

  IdentityVerificationRecord copyWith({
    IdDocumentType? idDocumentType,
    String? idCardStoragePath,
    String? idFaceStoragePath,
    String? liveFaceStoragePath,
    double? similarityScore,
    bool? livenessVerified,
    DateTime? verifiedAt,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
    List<double>? liveFaceEmbedding,
  }) {
    return IdentityVerificationRecord(
      idDocumentType: idDocumentType ?? this.idDocumentType,
      idCardStoragePath: idCardStoragePath ?? this.idCardStoragePath,
      idFaceStoragePath: idFaceStoragePath ?? this.idFaceStoragePath,
      liveFaceStoragePath: liveFaceStoragePath ?? this.liveFaceStoragePath,
      similarityScore: similarityScore ?? this.similarityScore,
      livenessVerified: livenessVerified ?? this.livenessVerified,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      idCardSha256: idCardSha256 ?? this.idCardSha256,
      idCardDhash: idCardDhash ?? this.idCardDhash,
      idFaceEmbedding: idFaceEmbedding ?? this.idFaceEmbedding,
      liveFaceEmbedding: liveFaceEmbedding ?? this.liveFaceEmbedding,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      if (idDocumentType != null) 'idDocumentType': idDocumentType!.apiValue,
      'idCardStoragePath': idCardStoragePath,
      if (idFaceStoragePath != null) 'idFaceStoragePath': idFaceStoragePath,
      if (liveFaceStoragePath != null)
        'liveFaceStoragePath': liveFaceStoragePath,
      if (similarityScore != null) 'similarityScore': similarityScore,
      'livenessVerified': livenessVerified,
      if (verifiedAt != null) 'verifiedAt': verifiedAt!.toIso8601String(),
      if (idCardSha256 != null) 'idCardSha256': idCardSha256,
      if (idCardDhash != null) 'idCardDhash': idCardDhash,
      if (idFaceEmbedding != null) 'idFaceEmbedding': idFaceEmbedding,
      if (liveFaceEmbedding != null) 'liveFaceEmbedding': liveFaceEmbedding,
    };
  }

  factory IdentityVerificationRecord.fromJson(Map<String, dynamic> json) {
    List<double>? parseEmbedding(dynamic raw) {
      if (raw is! List) return null;
      return raw
          .whereType<num>()
          .map((e) => e.toDouble())
          .toList(growable: false);
    }

    return IdentityVerificationRecord(
      idDocumentType: IdDocumentType.fromApiValue(
        json['idDocumentType'] as String?,
      ),
      idCardStoragePath: json['idCardStoragePath'] as String? ?? '',
      idFaceStoragePath: json['idFaceStoragePath'] as String?,
      liveFaceStoragePath: json['liveFaceStoragePath'] as String?,
      similarityScore: (json['similarityScore'] as num?)?.toDouble(),
      livenessVerified: json['livenessVerified'] as bool? ?? false,
      verifiedAt: DateTime.tryParse(json['verifiedAt'] as String? ?? ''),
      idCardSha256: json['idCardSha256'] as String?,
      idCardDhash: json['idCardDhash'] as String?,
      idFaceEmbedding: parseEmbedding(json['idFaceEmbedding']),
      liveFaceEmbedding: parseEmbedding(json['liveFaceEmbedding']),
    );
  }
}

/// Stages of the active on-device blink liveness check.
enum LivenessStep {
  alignFace,
  awaitingBlink,
  blinkDetected,
  readyToCapture,
}

/// Real-time guidance emitted for the live selfie viewport.
class LiveFaceGuidanceState {
  final LivenessStep step;
  final bool isReadyForCapture;
  final bool hasValidFace;
  final String headline;
  final String instruction;

  const LiveFaceGuidanceState({
    required this.step,
    required this.isReadyForCapture,
    required this.hasValidFace,
    required this.headline,
    required this.instruction,
  });
}

/// Lightweight per-frame face detection summary consumed by [LivenessChallengeTracker].
class LiveFaceFrameSample {
  final int faceCount;
  final Rect? boundingBox;
  final Size imageSize;
  final double? headEulerAngleX;
  final double? headEulerAngleY;
  final double? headEulerAngleZ;
  final double? leftEyeOpenProbability;
  final double? rightEyeOpenProbability;
  final bool hasRequiredLandmarks;
  final DateTime timestamp;

  const LiveFaceFrameSample({
    required this.faceCount,
    this.boundingBox,
    required this.imageSize,
    this.headEulerAngleX,
    this.headEulerAngleY,
    this.headEulerAngleZ,
    this.leftEyeOpenProbability,
    this.rightEyeOpenProbability,
    this.hasRequiredLandmarks = false,
    required this.timestamp,
  });
}
