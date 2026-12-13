import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';

import '../models/extracted_id_data.dart';
import '../models/id_document_type.dart';

/// Result of pre-OCR pixel sharpness and exposure checks.
class OcrImageQualityResult {
  final bool isReadable;
  final double laplacianVariance;
  final double strongEdgeRatio;
  final double contrastStdDev;
  final String? reason;

  const OcrImageQualityResult({
    required this.isReadable,
    required this.laplacianVariance,
    required this.strongEdgeRatio,
    required this.contrastStdDev,
    this.reason,
  });
}

/// Result of verifying whether an image/text belongs to a supported Philippine ID.
class IdDocumentValidationResult {
  final bool isValid;
  final IdDocumentType? detectedIdType;
  final String? errorMessage;

  const IdDocumentValidationResult._({
    required this.isValid,
    this.detectedIdType,
    this.errorMessage,
  });

  factory IdDocumentValidationResult.valid(IdDocumentType idType) {
    return IdDocumentValidationResult._(
      isValid: true,
      detectedIdType: idType,
    );
  }

  factory IdDocumentValidationResult.invalid(String message) {
    return IdDocumentValidationResult._(
      isValid: false,
      errorMessage: message,
    );
  }
}

class _OcrLine {
  final String text;
  final Rect? box;
  final double? confidence;

  const _OcrLine(
    this.text, {
    this.box,
    this.confidence,
  });
}

class OcrService {
  OcrService._();

  static final OcrService instance = OcrService._();

  final _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  /// Dispose when the app no longer needs OCR (e.g. on widget dispose).
  Future<void> dispose() => _textRecognizer.close();

  /// Assesses whether [image] is sharp and clear enough for reliable OCR.
  /// Uses multi-tile Laplacian variance, strong-edge ratio, and luminance
  /// contrast inside the document region so blurry, dark, or washed-out photos
  /// are rejected instead of producing garbled autofill data.
  static OcrImageQualityResult assessImageSharpness(img.Image image) {
    final minDim = math.min(image.width, image.height);
    final maxDim = math.max(image.width, image.height);
    if (minDim < 280 || maxDim < 420) {
      return const OcrImageQualityResult(
        isReadable: false,
        laplacianVariance: 0,
        strongEdgeRatio: 0,
        contrastStdDev: 0,
        reason:
            'The photo resolution is too low to read your ID clearly. '
            'Move closer or choose a sharper image.',
      );
    }

    const analysisMaxDim = 640;
    final img.Image scaled;
    if (maxDim > analysisMaxDim) {
      scaled = image.width >= image.height
          ? img.copyResize(
              image,
              width: analysisMaxDim,
              interpolation: img.Interpolation.average,
            )
          : img.copyResize(
              image,
              height: analysisMaxDim,
              interpolation: img.Interpolation.average,
            );
    } else {
      scaled = image;
    }

    final w = scaled.width;
    final h = scaled.height;
    final lum = List<double>.filled(w * h, 0);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final p = scaled.getPixel(x, y);
        lum[y * w + x] = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      }
    }

    // Contrast check in inner 80% region.
    final cX0 = (w * 0.10).floor().clamp(0, w - 1);
    final cX1 = (w * 0.90).ceil().clamp(cX0 + 1, w);
    final cY0 = (h * 0.10).floor().clamp(0, h - 1);
    final cY1 = (h * 0.90).ceil().clamp(cY0 + 1, h);

    double sumLum = 0;
    double sumLumSq = 0;
    var lumCount = 0;
    for (var y = cY0; y < cY1; y++) {
      final rowOffset = y * w;
      for (var x = cX0; x < cX1; x++) {
        final v = lum[rowOffset + x];
        sumLum += v;
        sumLumSq += v * v;
        lumCount++;
      }
    }
    final meanLum = lumCount > 0 ? sumLum / lumCount : 0.0;
    final lumVar = lumCount > 0
        ? math.max(0.0, (sumLumSq / lumCount) - (meanLum * meanLum))
        : 0.0;
    final contrastStdDev = math.sqrt(lumVar);

    if (contrastStdDev < 12.0) {
      return OcrImageQualityResult(
        isReadable: false,
        laplacianVariance: 0,
        strongEdgeRatio: 0,
        contrastStdDev: contrastStdDev,
        reason:
            'The image is too dark, washed out, or blank. '
            'Retake your ID photo in even lighting without flash glare.',
      );
    }

    // Divide inner 85% region into a 4x4 grid so blank card backgrounds don't
    // dilute sharp text regions, while blurry photos remain blurry in every tile.
    final roiX0 = (w * 0.075).floor().clamp(1, w - 3);
    final roiX1 = (w * 0.925).ceil().clamp(roiX0 + 2, w - 1);
    final roiY0 = (h * 0.075).floor().clamp(1, h - 3);
    final roiY1 = (h * 0.925).ceil().clamp(roiY0 + 2, h - 1);

    const grid = 4;
    final tileVariances = <double>[];
    var maxEdgeRatio = 0.0;

    for (var gy = 0; gy < grid; gy++) {
      final ty0 = roiY0 + ((roiY1 - roiY0) * gy) ~/ grid;
      final ty1 = roiY0 + ((roiY1 - roiY0) * (gy + 1)) ~/ grid;
      for (var gx = 0; gx < grid; gx++) {
        final tx0 = roiX0 + ((roiX1 - roiX0) * gx) ~/ grid;
        final tx1 = roiX0 + ((roiX1 - roiX0) * (gx + 1)) ~/ grid;

        double sumLap = 0;
        double sumLapSq = 0;
        var strongEdges = 0;
        var count = 0;

        for (var y = math.max(1, ty0); y < math.min(h - 1, ty1); y++) {
          final row = y * w;
          for (var x = math.max(1, tx0); x < math.min(w - 1, tx1); x++) {
            final lap = 4.0 * lum[row + x] -
                lum[row + x - 1] -
                lum[row + x + 1] -
                lum[row - w + x] -
                lum[row + w + x];
            sumLap += lap;
            sumLapSq += lap * lap;
            if (lap.abs() >= 30.0) {
              strongEdges++;
            }
            count++;
          }
        }

        if (count > 0) {
          final meanLap = sumLap / count;
          final tileVar =
              math.max(0.0, (sumLapSq / count) - (meanLap * meanLap));
          final edgeRatio = strongEdges / count;
          tileVariances.add(tileVar);
          if (edgeRatio > maxEdgeRatio) {
            maxEdgeRatio = edgeRatio;
          }
        }
      }
    }

    tileVariances.sort((a, b) => b.compareTo(a));
    final topCount = math.min(4, tileVariances.length);
    final topLaplacianVar = topCount > 0
        ? tileVariances.take(topCount).reduce((a, b) => a + b) / topCount
        : 0.0;

    final isSharp = topLaplacianVar >= 55.0 &&
        (topLaplacianVar >= 90.0 || maxEdgeRatio >= 0.012);

    if (!isSharp) {
      return OcrImageQualityResult(
        isReadable: false,
        laplacianVariance: topLaplacianVar,
        strongEdgeRatio: maxEdgeRatio,
        contrastStdDev: contrastStdDev,
        reason:
            'This photo looks too blurry to read your ID reliably. '
            'Hold your phone steady, tap to focus, and retake the photo.',
      );
    }

    return OcrImageQualityResult(
      isReadable: true,
      laplacianVariance: topLaplacianVar,
      strongEdgeRatio: maxEdgeRatio,
      contrastStdDev: contrastStdDev,
    );
  }

  /// Processes [imageFile] using on-device blur detection + ML Kit OCR, then
  /// automatically identifies supported Philippine IDs (prioritizing PhilSys,
  /// LTO Driver's License, Passport, UMID, Postal, plus PRC, PhilHealth,
  /// Pag-IBIG, Voter's, and TIN) or uses [idType] if explicitly supplied.
  ///
  /// Rejects blurry or unreadable images instead of guessing.
  Future<ExtractedIdData> processId({
    required File imageFile,
    IdDocumentType? idType,
  }) async {
    File? uprightTempFile;
    try {
      if (!await imageFile.exists()) {
        return ExtractedIdData.failure(
          'Could not find the document image. Please capture or upload it again.',
        );
      }

      final bytes = await imageFile.readAsBytes();
      final decoded = img.decodeImage(bytes);
      if (decoded == null) {
        return ExtractedIdData.failure(
          'Could not read the document image. Please select a clear JPEG or PNG photo.',
        );
      }

      final upright = img.bakeOrientation(decoded);
      final quality = assessImageSharpness(upright);
      if (!quality.isReadable) {
        return ExtractedIdData.failure(
          quality.reason ??
              'This photo is too blurry to read reliably. Please retake a sharper photo.',
        );
      }

      File ocrInputFile = imageFile;
      try {
        final tempDir = await getTemporaryDirectory();
        uprightTempFile = File(
          '${tempDir.path}/ridewise_ocr_${DateTime.now().microsecondsSinceEpoch}.jpg',
        );
        await uprightTempFile.writeAsBytes(img.encodeJpg(upright, quality: 94));
        ocrInputFile = uprightTempFile;
      } catch (_) {
        ocrInputFile = imageFile;
      }

      final inputImage = InputImage.fromFile(ocrInputFile);
      final recognizedText = await _textRecognizer.processImage(inputImage);

      final ocrLines = _extractOrderedLines(recognizedText);
      final confidences = ocrLines
          .where((l) => l.text.length >= 2 && l.confidence != null)
          .map((l) => l.confidence!)
          .toList();
      if (confidences.length >= 3) {
        final avgConfidence =
            confidences.reduce((a, b) => a + b) / confidences.length;
        final clearLines = confidences.where((c) => c >= 0.55).length;
        if (avgConfidence < 0.52 || clearLines < 2) {
          return ExtractedIdData.failure(
            'The text on your ID is too blurry or glared to read accurately. '
            'Please retake a sharper photo in even lighting.',
          );
        }
      }

      final raw = ocrLines.isNotEmpty
          ? ocrLines.map((l) => l.text).join('\n')
          : recognizedText.text;

      if (raw.trim().isEmpty) {
        return ExtractedIdData.failure(
          'No text could be detected on the document. '
          'Make sure all four corners are visible and the image is sharp.',
        );
      }

      if (ocrLines.isNotEmpty) {
        return _extractFieldsFromLines(ocrLines, raw, idType: idType);
      }
      return extractFieldsFromText(raw, idType: idType);
    } on FileSystemException catch (e) {
      return ExtractedIdData.failure(
        'Could not read the document image: ${e.message}',
      );
    } catch (_) {
      return ExtractedIdData.failure(
        'OCR processing failed. Please try again with a clearer image.',
      );
    } finally {
      if (uprightTempFile != null) {
        try {
          if (await uprightTempFile.exists()) {
            await uprightTempFile.delete();
          }
        } catch (_) {
          // Best-effort temp cleanup.
        }
      }
    }
  }

  /// Validates that [imageFile] depicts one of the supported Philippine IDs in
  /// [IdDocumentType] rather than a bare face, zoomed-in portrait, or unrelated
  /// document.
  Future<IdDocumentValidationResult> validateSupportedIdImage(
    File imageFile,
  ) async {
    try {
      if (!await imageFile.exists()) {
        return IdDocumentValidationResult.invalid(
          'Could not read the captured ID image. Please try again.',
        );
      }

      final inputImage = InputImage.fromFile(imageFile);
      final recognizedText = await _textRecognizer.processImage(inputImage);
      final ocrLines = _extractOrderedLines(recognizedText);
      final raw = ocrLines.isNotEmpty
          ? ocrLines.map((l) => l.text).join('\n')
          : recognizedText.text;

      return validateSupportedIdText(raw);
    } catch (_) {
      return IdDocumentValidationResult.invalid(
        'Could not verify the ID document on-device. Please capture a clear, '
        'well-lit photo of your entire supported Philippine ID.',
      );
    }
  }

  /// Pure-Dart validation that [raw] OCR text matches a supported Philippine ID
  /// with recognizable ID markers and card structure (not a bare face, zoomed
  /// portrait, or random text).
  IdDocumentValidationResult validateSupportedIdText(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !_hasReadableTextContent(trimmed)) {
      return IdDocumentValidationResult.invalid(
        'No valid ID card was detected. Capture the entire front of a '
        'supported Philippine ID in clear, even lighting.',
      );
    }

    final detected = detectIdType(trimmed);
    if (detected == null) {
      return IdDocumentValidationResult.invalid(
        'Only supported Philippine government IDs are accepted (PhilSys ID, '
        "Driver's License, Passport, UMID, Postal ID, PRC, PhilHealth, "
        "Pag-IBIG, Voter's, or TIN ID).",
      );
    }

    final upper = trimmed.toUpperCase();
    final hasStrongHeader = _hasStrongIdHeader(upper, detected);
    final hasCardStructure = _hasExplicitIdLabels(trimmed) ||
        upper.contains('REPUBLIC OF THE PHILIPPINES') ||
        upper.contains('REPUBLIKA NG PILIPINAS') ||
        upper.contains('PHL') ||
        _hasIdNumberPattern(upper, detected) ||
        RegExp(r'\b\d{4}[\/\-]\d{1,2}[\/\-]\d{1,2}\b|\b\d{1,2}[\/\-]\d{1,2}[\/\-]\d{4}\b')
            .hasMatch(trimmed);

    final extracted = extractFieldsFromText(trimmed, idType: detected);
    final hasNameOrDob = extracted.firstName != null ||
        extracted.lastName != null ||
        extracted.dateOfBirth != null;

    if (!hasStrongHeader && !hasCardStructure) {
      return IdDocumentValidationResult.invalid(
        'Could not verify a full supported Philippine ID card. Make sure all '
        'four corners and card text are clearly visible.',
      );
    }

    // Require either a strong issuing-agency header + card structure, or
    // readable holder details/labels so stray cropped text cannot pass.
    if (!hasNameOrDob && !(hasStrongHeader && hasCardStructure)) {
      return IdDocumentValidationResult.invalid(
        'The captured photo does not show enough details of a valid '
        '${detected.shortName}. Position the entire ID card inside the frame.',
      );
    }

    return IdDocumentValidationResult.valid(detected);
  }

  bool _hasStrongIdHeader(String upper, IdDocumentType idType) {
    return switch (idType) {
      IdDocumentType.passport => RegExp(r'P<[A-Z0-9<]{3}').hasMatch(upper) ||
          upper.contains('PASAPORTE') ||
          upper.contains('PASSPORT') ||
          upper.contains('DEPARTMENT OF FOREIGN AFFAIRS'),
      IdDocumentType.driversLicense =>
        upper.contains('LAND TRANSPORTATION OFFICE') ||
            upper.contains("DRIVER'S LICENSE") ||
            upper.contains('DRIVERS LICENSE'),
      IdDocumentType.philsys =>
        upper.contains('PAMBANSANG PAGKAKAKILANLAN') ||
            upper.contains('PHILIPPINE IDENTIFICATION') ||
            upper.contains('PHILSYS') ||
            upper.contains('EPHILID'),
      IdDocumentType.umid => upper.contains('UNIFIED MULTI-PURPOSE') ||
          RegExp(r'\bUMID\b').hasMatch(upper) ||
          upper.contains('COMMON REFERENCE NUMBER'),
      IdDocumentType.postal => upper.contains('PHILIPPINE POSTAL') ||
          upper.contains('POSTAL ID') ||
          upper.contains('PHLPOST') ||
          upper.contains('PHILPOST'),
      IdDocumentType.prc => upper.contains('PROFESSIONAL REGULATION') ||
          RegExp(r'\bPRC\b').hasMatch(upper),
      IdDocumentType.philhealth => upper.contains('PHILHEALTH') ||
          upper.contains('PHILIPPINE HEALTH INSURANCE'),
      IdDocumentType.pagibig => upper.contains('PAG-IBIG') ||
          upper.contains('PAGIBIG') ||
          upper.contains('HOME DEVELOPMENT MUTUAL') ||
          upper.contains('LOYALTY CARD PLUS'),
      IdDocumentType.voters => upper.contains('COMMISSION ON ELECTIONS') ||
          upper.contains('COMELEC') ||
          upper.contains("VOTER'S") ||
          upper.contains('VOTERS'),
      IdDocumentType.tin => upper.contains('BUREAU OF INTERNAL REVENUE') ||
          upper.contains('TAXPAYER IDENTIFICATION') ||
          RegExp(r'\bTIN\b').hasMatch(upper),
    };
  }

  bool _hasIdNumberPattern(String upper, IdDocumentType idType) {
    return switch (idType) {
      IdDocumentType.philsys =>
        RegExp(r'\b\d{4}-\d{4}-\d{4}-\d{4}\b').hasMatch(upper),
      IdDocumentType.driversLicense =>
        RegExp(r'\b[A-Z]\d{2}-\d{2}-\d{6}\b').hasMatch(upper),
      IdDocumentType.philhealth =>
        RegExp(r'\b\d{2}-\d{9}-\d\b').hasMatch(upper),
      IdDocumentType.tin => RegExp(r'\b\d{3}-\d{3}-\d{3}\b').hasMatch(upper),
      IdDocumentType.umid =>
        RegExp(r'\bCRN\b|\b\d{4}-\d{7}-\d\b').hasMatch(upper),
      IdDocumentType.passport => RegExp(r'P<[A-Z0-9<]{3}').hasMatch(upper),
      _ => false,
    };
  }

  /// Extracts confidently identifiable personal details from recognized [raw]
  /// OCR text. Automatically detects supported Philippine ID formats when
  /// [idType] is null, and rejects unreadable/ambiguous input instead of
  /// guessing.
  ExtractedIdData extractFieldsFromText(
    String raw, {
    IdDocumentType? idType,
  }) {
    final lines = raw
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .map((l) => _OcrLine(l))
        .toList();
    return _extractFieldsFromLines(lines, raw, idType: idType);
  }

  /// Attempts to identify which supported Philippine ID produced [raw].
  /// Checks Top 5 PH IDs first with specific markers so shared bilingual terms
  /// don't misclassify PhilSys, LTO Driver's License, or Passport as UMID.
  IdDocumentType? detectIdType(String raw) {
    final upper = raw.toUpperCase();

    // 1. Philippine Passport (MRZ or DFA/Passport headers)
    if (RegExp(r'P<[A-Z0-9<]{3}').hasMatch(upper) ||
        upper.contains('PASAPORTE') ||
        upper.contains('PASSPORT') ||
        upper.contains('DEPARTMENT OF FOREIGN AFFAIRS')) {
      return IdDocumentType.passport;
    }

    // 2. LTO Driver's License
    if (upper.contains('LAND TRANSPORTATION OFFICE') ||
        upper.contains("DRIVER'S LICENSE") ||
        upper.contains('DRIVERS LICENSE') ||
        upper.contains('NON-PROFESSIONAL') ||
        upper.contains('PROFESSIONAL DRIVER') ||
        upper.contains('STUDENT PERMIT') ||
        RegExp(r'\bLTO\b').hasMatch(upper) ||
        RegExp(r'\b[A-Z]\d{2}-\d{2}-\d{6}\b').hasMatch(upper)) {
      return IdDocumentType.driversLicense;
    }

    // 3. PhilSys National ID / ePhilID
    if (upper.contains('PAMBANSANG PAGKAKAKILANLAN') ||
        upper.contains('PHILIPPINE IDENTIFICATION') ||
        upper.contains('PHILSYS') ||
        upper.contains('EPHILID') ||
        upper.contains('MGA PANGALAN') ||
        upper.contains('GITNANG APELYIDO') ||
        RegExp(r'\b\d{4}-\d{4}-\d{4}-\d{4}\b').hasMatch(upper)) {
      return IdDocumentType.philsys;
    }

    // 4. UMID
    if (upper.contains('UNIFIED MULTI-PURPOSE') ||
        RegExp(r'\bUMID\b').hasMatch(upper) ||
        upper.contains('COMMON REFERENCE NUMBER') ||
        RegExp(r'\bCRN\b').hasMatch(upper) ||
        RegExp(r'\bSSS\b').hasMatch(upper) ||
        RegExp(r'\bGSIS\b').hasMatch(upper)) {
      return IdDocumentType.umid;
    }

    // 5. Philippine Postal ID
    if (upper.contains('POSTAL') ||
        upper.contains('PHLPOST') ||
        upper.contains('PHILPOST')) {
      return IdDocumentType.postal;
    }

    // 6. PRC ID
    if (upper.contains('PROFESSIONAL REGULATION') ||
        RegExp(r'\bPRC\b').hasMatch(upper) ||
        (upper.contains('DATE OF REGISTRATION') &&
            upper.contains('PROFESSION'))) {
      return IdDocumentType.prc;
    }

    // 7. PhilHealth ID
    if (upper.contains('PHILHEALTH') ||
        upper.contains('PHILIPPINE HEALTH INSURANCE') ||
        upper.contains('PHILIPPINE HEALTH') ||
        RegExp(r'\b\d{2}-\d{9}-\d\b').hasMatch(upper)) {
      return IdDocumentType.philhealth;
    }

    // 8. Pag-IBIG Loyalty Card Plus
    if (upper.contains('PAG-IBIG') ||
        upper.contains('PAGIBIG') ||
        upper.contains('HOME DEVELOPMENT MUTUAL') ||
        RegExp(r'\bHDMF\b').hasMatch(upper) ||
        upper.contains('LOYALTY CARD PLUS')) {
      return IdDocumentType.pagibig;
    }

    // 9. COMELEC Voter's ID
    if (upper.contains('COMMISSION ON ELECTIONS') ||
        upper.contains('COMELEC') ||
        upper.contains('VOTER') ||
        upper.contains('PRECINCT')) {
      return IdDocumentType.voters;
    }

    // 10. BIR TIN ID
    if (upper.contains('BUREAU OF INTERNAL REVENUE') ||
        upper.contains('INTERNAL REVENUE') ||
        RegExp(r'\bBIR\b').hasMatch(upper) ||
        RegExp(r'\bTIN\b').hasMatch(upper) ||
        RegExp(r'\b\d{3}-\d{3}-\d{3}\b').hasMatch(upper)) {
      return IdDocumentType.tin;
    }

    return null;
  }

  // ─── Spatial ordering & readability gating ──────────────────────────────────

  List<_OcrLine> _extractOrderedLines(RecognizedText recognizedText) {
    final lines = <_OcrLine>[];
    for (final block in recognizedText.blocks) {
      for (final line in block.lines) {
        final trimmed = line.text.trim();
        if (trimmed.isNotEmpty) {
          lines.add(_OcrLine(
            trimmed,
            box: line.boundingBox,
            confidence: line.confidence,
          ));
        }
      }
    }

    lines.sort((a, b) {
      final boxA = a.box;
      final boxB = b.box;
      if (boxA == null || boxB == null) return 0;
      final centerYA = boxA.top + boxA.height / 2;
      final centerYB = boxB.top + boxB.height / 2;
      final rowThreshold = math.min(boxA.height, boxB.height) * 0.45;
      if ((centerYA - centerYB).abs() <= rowThreshold) {
        return boxA.left.compareTo(boxB.left);
      }
      return boxA.top.compareTo(boxB.top);
    });

    return lines;
  }

  bool _hasReadableTextContent(String raw) {
    final alnumCount = raw.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '').length;
    if (alnumCount < 8) return false;

    final words = RegExp(r'[A-Za-z]{2,}').allMatches(raw).length;
    if (words < 2) return false;

    final tokens = raw
        .split(RegExp(r'\s+'))
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();
    if (tokens.length >= 6) {
      final noisy = tokens.where((t) {
        final clean = t.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
        if (clean.isEmpty) return true;
        if (clean.length == 1 && !RegExp(r'^[MFmf]$').hasMatch(clean)) {
          return true;
        }
        return false;
      }).length;
      if (noisy / tokens.length > 0.65) {
        return false;
      }
    }
    return true;
  }

  bool _hasExplicitIdLabels(String raw) {
    final upper = raw.toUpperCase();
    const labelMarkers = [
      'SURNAME',
      'LAST NAME',
      'FIRST NAME',
      'GIVEN NAME',
      'GIVEN NAMES',
      'APELYIDO',
      'PANGALAN',
      'DATE OF BIRTH',
      'BIRTHDATE',
      'BIRTH DATE',
      'PETSA NG KAPANGANAKAN',
      'KASARIAN',
    ];
    return labelMarkers.any(upper.contains);
  }

  ExtractedIdData _extractFieldsFromLines(
    List<_OcrLine> lines,
    String raw, {
    IdDocumentType? idType,
  }) {
    if (lines.isEmpty || !_hasReadableTextContent(raw)) {
      return ExtractedIdData.failure(
        'Could not clearly read the text on this photo. '
        'Make sure the image is sharp, well-lit, and shows the full front of your ID.',
      );
    }

    final detected = idType ?? detectIdType(raw);
    if (detected != null) {
      final extracted = _extractForType(lines, raw, detected);
      if (extracted.firstName == null && extracted.lastName == null) {
        return ExtractedIdData.failure(
          'Could not clearly read your name from the ${detected.shortName}. '
          'Please retake a sharper, glare-free photo showing the full front of your ID.',
        );
      }
      return extracted;
    }

    // No known ID header/pattern found: do NOT force sense out of arbitrary
    // or blurry text unless explicit ID field labels are readable.
    if (!_hasExplicitIdLabels(raw)) {
      return ExtractedIdData.failure(
        'Could not recognize a supported Philippine ID. '
        'Make sure the front of your ID is clearly visible, well-lit, and in focus.',
      );
    }

    final candidates = [
      _extractPhilSys(lines, raw),
      _extractDriversLicense(lines, raw),
      _extractUmid(lines, raw),
      _extractPostal(lines, raw),
      _extractVoters(lines, raw),
    ];

    var best = candidates.first;
    var bestScore = _confidenceScore(best);
    for (final candidate in candidates.skip(1)) {
      final score = _confidenceScore(candidate);
      if (score > bestScore) {
        best = candidate;
        bestScore = score;
      }
    }

    final hasName = best.firstName != null || best.lastName != null;
    final hasEnoughFields =
        (best.firstName != null && best.lastName != null) ||
            (hasName && best.dateOfBirth != null);
    if (!hasEnoughFields) {
      return ExtractedIdData.failure(
        'Could not read enough details clearly from this ID. '
        'Please retake a sharper photo showing all four corners.',
      );
    }

    return ExtractedIdData(
      firstName: best.firstName,
      lastName: best.lastName,
      dateOfBirth: best.dateOfBirth,
      gender: best.gender,
      address: best.address,
      rawText: raw,
    );
  }

  int _confidenceScore(ExtractedIdData data) {
    var score = 0;
    if (data.firstName != null && data.firstName!.isNotEmpty) score += 2;
    if (data.lastName != null && data.lastName!.isNotEmpty) score += 2;
    if (data.dateOfBirth != null) score += 2;
    if (data.gender != null && data.gender!.isNotEmpty) score += 1;
    if (data.address != null && data.address!.isNotEmpty) score += 1;
    return score;
  }

  ExtractedIdData _extractForType(
    List<_OcrLine> lines,
    String raw,
    IdDocumentType idType,
  ) {
    return switch (idType) {
      IdDocumentType.philsys => _extractPhilSys(lines, raw),
      IdDocumentType.driversLicense => _extractDriversLicense(lines, raw),
      IdDocumentType.passport => _extractPassport(lines, raw),
      IdDocumentType.umid => _extractUmid(lines, raw),
      IdDocumentType.postal => _extractPostal(lines, raw),
      IdDocumentType.prc => _extractPrc(lines, raw),
      IdDocumentType.philhealth => _extractPhilHealth(lines, raw),
      IdDocumentType.pagibig => _extractPagIbig(lines, raw),
      IdDocumentType.voters => _extractVoters(lines, raw),
      IdDocumentType.tin => _extractTin(lines, raw),
    };
  }

  // ─── Top 5 Philippine IDs ───────────────────────────────────────────────────

  /// 1. PhilSys National ID / ePhilID:
  /// Bilingual labels: "Apelyido/Last Name", "Mga Pangalan/Given Names",
  /// "Petsa ng Kapanganakan/Date of Birth", "Kasarian/Sex", "Tirahan/Address".
  ExtractedIdData _extractPhilSys(List<_OcrLine> lines, String raw) {
    String? lastName;
    String? firstName;
    DateTime? dob;
    String? gender;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();

      if (_matchesLabel(upper, ['APELYIDO', 'LAST NAME', 'SURNAME']) &&
          !upper.contains('GITNANG') &&
          !upper.contains('MIDDLE')) {
        lastName ??= _valueAfterLabel(lines, i);
      } else if (_matchesLabel(
          upper, ['MGA PANGALAN', 'GIVEN NAMES', 'GIVEN NAME', 'FIRST NAME'])) {
        firstName ??= _valueAfterLabel(lines, i);
      } else if (_matchesLabel(
          upper, ['PETSA NG KAPANGANAKAN', 'DATE OF BIRTH', 'BIRTHDATE'])) {
        final candidate = _valueAfterLabel(lines, i) ?? lines[i].text;
        dob ??= _parseDateLine(candidate);
      } else if (_matchesLabel(upper, ['KASARIAN', 'SEX', 'GENDER'])) {
        final candidate = _valueAfterLabel(lines, i) ?? lines[i].text;
        gender ??= _parseGender(candidate);
      }
    }

    lastName ??=
        _extractInline(raw, ['APELYIDO/LAST NAME:', 'LAST NAME:', 'APELYIDO:']);
    firstName ??= _extractInline(
        raw, ['MGA PANGALAN/GIVEN NAMES:', 'GIVEN NAMES:', 'MGA PANGALAN:']);
    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.philsys);

    return ExtractedIdData(
      firstName: _cleanName(firstName),
      lastName: _cleanName(lastName),
      dateOfBirth: dob,
      gender: gender,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.philsys,
      rawText: raw,
    );
  }

  /// 2. LTO Driver's License:
  /// "Last Name, First Name, Middle Name" -> "DELA CRUZ, JUAN SANTOS"
  /// "Sex" ("M"/"F"), "Date of Birth" ("YYYY/MM/DD"), "Address", ignores Expiration Date.
  ExtractedIdData _extractDriversLicense(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? gender;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i].text;
      final upper = line.toUpperCase();

      if (upper.contains('LAST NAME') &&
          (upper.contains('FIRST NAME') || upper.contains('MIDDLE'))) {
        final nameVal = _valueAfterLabel(lines, i);
        if (nameVal != null) {
          final parsed = _parseNameValue(nameVal);
          firstName ??= parsed.$1;
          lastName ??= parsed.$2;
        }
      }

      if (_matchesLabel(upper, ['DATE OF BIRTH', 'BIRTHDATE']) &&
          !_isNonBirthDateLine(upper)) {
        final val = _valueAfterLabel(lines, i) ?? line;
        dob ??= _parseDateLine(val);
      }

      if (_matchesLabel(upper, ['SEX', 'GENDER'])) {
        final val = _valueAfterLabel(lines, i) ?? line;
        gender ??= _parseGender(val);
      }

      // LTO cards often combine "PHL M 1995/05/10 65 1.70" into one row.
      final combinedRow = RegExp(
        r'\b(?:PHL|FILIPINO)\s+([MF])\s+(\d{4}[\/\-]\d{1,2}[\/\-]\d{1,2}|\d{1,2}[\/\-]\d{1,2}[\/\-]\d{4})\b',
        caseSensitive: false,
      ).firstMatch(line);
      if (combinedRow != null) {
        gender ??= _parseGender(combinedRow.group(1)!);
        dob ??= _parseDateLine(combinedRow.group(2)!);
      }
    }

    // Fallback: look for an unlabelled "LASTNAME, FIRSTNAME MIDDLE" line.
    if (firstName == null && lastName == null) {
      for (final ocrLine in lines) {
        final text = ocrLine.text;
        final upper = text.toUpperCase();
        if (text.contains(',') &&
            !_isLabelHeaderLine(upper) &&
            !_isNonNameLine(upper) &&
            !RegExp(r'\d').hasMatch(text)) {
          final parsed = _parseCommaName(text);
          if (parsed.$1 != null || parsed.$2 != null) {
            firstName = parsed.$1;
            lastName = parsed.$2;
            break;
          }
        }
      }
    }

    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.driversLicense);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      gender: gender,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.driversLicense,
      rawText: raw,
    );
  }

  /// 3. Philippine Passport:
  /// Priority 1: ICAO 2-line MRZ ("P<PHLSURNAME<<FIRST<NAME..." + DOB/Sex line).
  /// Priority 2: Visual biodata labels ("Surname", "Given names", "Date of birth", "Sex").
  /// Passports do not print residential address (Place of birth is excluded).
  ExtractedIdData _extractPassport(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? gender;

    // 1. Try Machine Readable Zone (MRZ) first — highest accuracy.
    final mrzLines = lines
        .map((l) => l.text.replaceAll(' ', '').toUpperCase())
        .where((l) => l.length >= 20 && l.contains('<'))
        .toList();

    for (var i = 0; i < mrzLines.length; i++) {
      final line = mrzLines[i];
      if (line.startsWith('P<')) {
        // Format: P<PHLSURNAME<<FIRST<NAME<<<<<
        final afterCountry = line.length > 5 ? line.substring(5) : '';
        final parts = afterCountry.split('<<');
        if (parts.isNotEmpty) {
          lastName ??= _cleanName(parts[0].replaceAll('<', ' '));
        }
        if (parts.length >= 2) {
          firstName ??= _cleanName(parts[1].replaceAll('<', ' '));
        }

        // Check subsequent line for DOB (YYMMDD) + Sex (M/F).
        if (i + 1 < mrzLines.length) {
          final mrz2 = mrzLines[i + 1];
          final mrz2Match = RegExp(
            r'[A-Z0-9<]{9}[0-9<](?:PHL|PH[1IL]|[A-Z]{3})(\d{6})\d([MF<])(\d{6})',
          ).firstMatch(mrz2);
          if (mrz2Match != null) {
            dob ??= _parseMrzDate(mrz2Match.group(1)!);
            final sexChar = mrz2Match.group(2)!;
            if (sexChar == 'M') gender ??= 'Man';
            if (sexChar == 'F') gender ??= 'Woman';
          }
        }
      }
    }

    // 2. Fallback to visual labels if MRZ was partially cropped/glared.
    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();
      if (_matchesLabel(upper, ['SURNAME', 'APELYIDO'])) {
        lastName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(
          upper, ['GIVEN NAMES', 'GIVEN NAME', 'FIRST NAME', 'PANGALAN'])) {
        firstName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(
              upper, ['DATE OF BIRTH', 'PETSA NG KAPANGANAKAN']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      } else if (_matchesLabel(upper, ['SEX', 'KASARIAN'])) {
        gender ??= _parseGender(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
    }

    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      gender: gender,
      detectedIdType: IdDocumentType.passport,
      rawText: raw,
    );
  }

  /// 4. UMID:
  /// "SURNAME", "FIRST NAME", "MIDDLE NAME", "DATE OF BIRTH", "SEX", "ADDRESS".
  ExtractedIdData _extractUmid(List<_OcrLine> lines, String raw) {
    String? lastName;
    String? firstName;
    DateTime? dob;
    String? gender;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();

      if (_matchesLabel(upper, ['SURNAME', 'LAST NAME', 'APELYIDO'])) {
        lastName ??= _valueAfterLabel(lines, i);
      }
      if (_matchesLabel(
          upper, ['FIRST NAME', 'GIVEN NAME', 'GIVEN NAMES', 'PANGALAN'])) {
        firstName ??= _valueAfterLabel(lines, i);
      }
      if (_matchesLabel(
              upper, ['DATE OF BIRTH', 'BIRTHDATE', 'PETSA NG KAPANGANAKAN']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
      if (_matchesLabel(upper, ['SEX', 'GENDER', 'KASARIAN'])) {
        gender ??= _parseGender(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
    }

    lastName ??= _extractInline(raw, ['SURNAME:', 'LAST NAME:']);
    firstName ??= _extractInline(raw, ['FIRST NAME:', 'GIVEN NAME:']);
    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.umid);

    return ExtractedIdData(
      firstName: _cleanName(firstName),
      lastName: _cleanName(lastName),
      dateOfBirth: dob,
      gender: gender,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.umid,
      rawText: raw,
    );
  }

  /// 5. Philippine Postal ID:
  /// Supports both newer Improved Postal ID ("First Name", "Surname")
  /// and standard "NAME:", "ADDRESS:", "BIRTHDATE:", "SEX:" layouts.
  ExtractedIdData _extractPostal(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? gender;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();

      if (_matchesLabel(upper, ['SURNAME', 'LAST NAME'])) {
        lastName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(upper, ['FIRST NAME', 'GIVEN NAME'])) {
        firstName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(upper, ['NAME', 'PANGALAN']) &&
          !upper.contains('MIDDLE')) {
        final nameLine = _valueAfterLabel(lines, i);
        if (nameLine != null) {
          final parsed = _parseNameValue(nameLine);
          firstName ??= parsed.$1;
          lastName ??= parsed.$2;
        }
      }

      if (_matchesLabel(
              upper, ['BIRTHDATE', 'DATE OF BIRTH', 'DATE OF BIRTHDAY']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
      if (_matchesLabel(upper, ['SEX', 'GENDER'])) {
        gender ??= _parseGender(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
    }

    if (firstName == null && lastName == null) {
      final inlineName = _extractInline(raw, ['NAME:']);
      if (inlineName != null) {
        final parsed = _parseNameValue(inlineName);
        firstName = parsed.$1;
        lastName = parsed.$2;
      }
    }
    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.postal);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      gender: gender,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.postal,
      rawText: raw,
    );
  }

  // ─── Other Supported Philippine IDs ─────────────────────────────────────────

  /// 6. PRC ID:
  /// Handles explicit labels if present or prominent top name lines.
  /// Never treats "DATE OF REGISTRATION" or "VALID UNTIL" as DOB.
  ExtractedIdData _extractPrc(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();
      if (_matchesLabel(upper, ['LAST NAME', 'SURNAME'])) {
        lastName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(upper, ['FIRST NAME', 'GIVEN NAME'])) {
        firstName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(upper, ['DATE OF BIRTH', 'BIRTHDATE']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      } else if (_isExplicitResidentialAddressLabel(upper)) {
        address ??= _extractAddressValue(
          lines,
          i,
          maxContinuationLines: 2,
          extraStopKeywords: const ['PROFESSION', 'REGISTRATION'],
        );
      }
    }

    if (firstName == null && lastName == null) {
      final nameLines = _candidateNameLines(lines);
      if (nameLines.isNotEmpty) {
        final parsed = _parseNameValue(nameLines.first);
        firstName = parsed.$1;
        lastName = parsed.$2;
      }
    }

    dob ??= _extractDateAnywhere(lines);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.prc,
      rawText: raw,
    );
  }

  /// 7. PhilHealth ID:
  /// Typically prints "LASTNAME, FIRSTNAME MIDDLE", Date of Birth, Sex, and Address.
  ExtractedIdData _extractPhilHealth(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? gender;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();
      if (_matchesLabel(upper, ['NAME', 'MEMBER NAME']) &&
          !upper.contains('MIDDLE')) {
        final val = _valueAfterLabel(lines, i);
        if (val != null) {
          final parsed = _parseNameValue(val);
          firstName ??= parsed.$1;
          lastName ??= parsed.$2;
        }
      } else if (_matchesLabel(upper, ['DATE OF BIRTH', 'BIRTHDATE']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      } else if (_matchesLabel(upper, ['SEX', 'GENDER'])) {
        gender ??= _parseGender(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
    }

    if (firstName == null && lastName == null) {
      final nameLines = _candidateNameLines(lines);
      if (nameLines.isNotEmpty) {
        final parsed = _parseNameValue(nameLines.first);
        firstName = parsed.$1;
        lastName = parsed.$2;
      }
    }

    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.philhealth);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      gender: gender,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.philhealth,
      rawText: raw,
    );
  }

  /// 8. Pag-IBIG Loyalty Card Plus:
  /// Prints holder name prominently (often "LAST, FIRST MI" or "FIRST MI LAST")
  /// and sometimes DOB/Address depending on card generation.
  ExtractedIdData _extractPagIbig(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? gender;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();
      if (_matchesLabel(upper, ['LAST NAME', 'SURNAME'])) {
        lastName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(upper, ['FIRST NAME', 'GIVEN NAME'])) {
        firstName ??= _cleanName(_valueAfterLabel(lines, i));
      } else if (_matchesLabel(upper, ['NAME', 'CARDHOLDER']) &&
          !upper.contains('MIDDLE')) {
        final val = _valueAfterLabel(lines, i);
        if (val != null) {
          final parsed = _parseNameValue(val);
          firstName ??= parsed.$1;
          lastName ??= parsed.$2;
        }
      } else if (_matchesLabel(upper, ['DATE OF BIRTH', 'BIRTHDATE']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      } else if (_matchesLabel(upper, ['SEX', 'GENDER'])) {
        gender ??= _parseGender(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
    }

    if (firstName == null && lastName == null) {
      final nameLines = _candidateNameLines(lines);
      if (nameLines.isNotEmpty) {
        final parsed = _parseNameValue(nameLines.first);
        firstName = parsed.$1;
        lastName = parsed.$2;
      }
    }

    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.pagibig);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      gender: gender,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.pagibig,
      rawText: raw,
    );
  }

  /// 9. COMELEC Voter's ID:
  /// "NAME" or unlabelled "LASTNAME, FIRSTNAME MI", "SEX", "DATE OF BIRTH", "ADDRESS".
  ExtractedIdData _extractVoters(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? gender;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();

      if (_matchesLabel(upper, ['NAME', 'PANGALAN']) ||
          (upper.startsWith('VOTER') && !upper.contains("VOTER'S ID"))) {
        final nameLine = _valueAfterLabel(lines, i);
        if (nameLine != null) {
          final parsed = _parseNameValue(nameLine);
          firstName ??= parsed.$1;
          lastName ??= parsed.$2;
        }
      }
      if (_matchesLabel(upper, ['SEX', 'GENDER', 'KASARIAN'])) {
        gender ??= _parseGender(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
      if (_matchesLabel(upper, ['DATE OF BIRTH', 'BIRTHDATE', 'BIRTH DATE']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
    }

    if (firstName == null && lastName == null) {
      final nameLines = _candidateNameLines(lines);
      if (nameLines.isNotEmpty) {
        final parsed = _parseNameValue(nameLines.first);
        firstName = parsed.$1;
        lastName = parsed.$2;
      }
    }

    dob ??= _extractDateAnywhere(lines);
    gender ??= _extractGenderAnywhere(raw);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.voters);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      gender: gender,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.voters,
      rawText: raw,
    );
  }

  /// 10. BIR TIN ID:
  /// Name on prominent lines or "NAME:" label, plus "DATE OF BIRTH" and "ADDRESS".
  ExtractedIdData _extractTin(List<_OcrLine> lines, String raw) {
    String? firstName;
    String? lastName;
    DateTime? dob;
    String? address;

    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();
      if (_matchesLabel(upper, ['NAME']) && !upper.contains('MIDDLE')) {
        final val = _valueAfterLabel(lines, i);
        if (val != null) {
          final parsed = _parseNameValue(val);
          firstName ??= parsed.$1;
          lastName ??= parsed.$2;
        }
      } else if (_matchesLabel(upper, ['DATE OF BIRTH', 'BIRTHDATE']) &&
          !_isNonBirthDateLine(upper)) {
        dob ??= _parseDateLine(_valueAfterLabel(lines, i) ?? lines[i].text);
      }
    }

    if (firstName == null && lastName == null) {
      final nameLines = _candidateNameLines(lines);
      if (nameLines.isNotEmpty) {
        final parsed = _parseNameValue(nameLines.first);
        firstName = parsed.$1;
        lastName = parsed.$2;
      }
    }

    dob ??= _extractDateAnywhere(lines);
    address ??= _extractAddressForId(lines, raw, IdDocumentType.tin);

    return ExtractedIdData(
      firstName: firstName,
      lastName: lastName,
      dateOfBirth: dob,
      address: _cleanAddress(address),
      detectedIdType: IdDocumentType.tin,
      rawText: raw,
    );
  }

  // ─── Helpers ────────────────────────────────────────────────────────────────

  List<String> _candidateNameLines(List<_OcrLine> lines) {
    return lines
        .map((l) => l.text.trim())
        .where((l) {
          final upper = l.toUpperCase();
          if (l.length <= 3) return false;
          if (RegExp(r'^\d').hasMatch(l)) return false;
          if (_isLabelHeaderLine(upper)) return false;
          if (_isNonNameLine(upper)) return false;
          if (_parseDateLine(l) != null) return false;
          // Require at least two alphabetic words (or comma-separated name).
          final alphaWords = RegExp(r'[A-Za-z]{2,}').allMatches(l).length;
          return alphaWords >= 2;
        })
        .toList();
  }

  bool _isNonNameLine(String upper) {
    const blockedSubstrings = [
      'REPUBLIC',
      'REPUBLIKA',
      'PHILIPPINES',
      'PILIPINAS',
      'PROFESSIONAL',
      'COMMISSION',
      'BUREAU',
      'INTERNAL REVENUE',
      'REGISTRATION',
      'PHILHEALTH',
      'HEALTH INSURANCE',
      'PAG-IBIG',
      'PAGIBIG',
      'HDMF',
      'MUTUAL FUND',
      'LOYALTY CARD',
      'POSTAL',
      'PHLPOST',
      'PHILPOST',
      'COMELEC',
      'ELECTIONS',
      'PRECINCT',
      'VOTER',
      'IDENTIFICATION',
      'NATIONAL ID',
      'PHILSYS',
      'DRIVER',
      'LICENSE',
      'TRANSPORTATION',
      'PASSPORT',
      'PASAPORTE',
      'FOREIGN AFFAIRS',
      'TAXPAYER',
      'REVENUE',
      'DISTRICT',
      'ADDRESS',
      'TIRAHAN',
      'SIGNATURE',
      'VALID UNTIL',
      'EXPIR',
      'DATE ISSUED',
      'ISSUE DATE',
      'DATE GENERATED',
      'BIRTHDATE',
      'DATE OF BIRTH',
      'KAPANGANAKAN',
      'NATIONALITY',
      'FILIPINO',
      'UNIONBANK',
      'ASIA UNITED',
      'AUB',
      'TIN',
      'PROFESSION',
      'LICENSE NO',
      'REGISTRATION NO',
      'REG. NO',
      'RESTRICTIONS',
      'CONDITIONS',
      'BLOOD TYPE',
      'AGENCY CODE',
      'PLACE OF BIRTH',
      'CARD NO',
      'SERIAL NO',
      'CHAIRPERSON',
      'COMMISSIONER',
      'ADMINISTRATOR',
      'SECRETARY',
    ];
    return blockedSubstrings.any(upper.contains);
  }

  bool _isLabelHeaderLine(String upper) {
    const headerKeywords = [
      'SURNAME',
      'LAST NAME',
      'FIRST NAME',
      'GIVEN NAME',
      'MIDDLE NAME',
      'APELYIDO',
      'PANGALAN',
      'DATE OF BIRTH',
      'BIRTHDATE',
      'BIRTH DATE',
      'PETSA NG KAPANGANAKAN',
      'KASARIAN',
      'SEX',
      'GENDER',
      'NATIONALITY',
      'WEIGHT',
      'HEIGHT',
      'VALID UNTIL',
      'EXPIRATION',
      'DATE ISSUED',
      'DATE OF REGISTRATION',
      'ADDRESS',
      'TIRAHAN',
      'PERMANENT ADDRESS',
      'RESIDENTIAL ADDRESS',
      'PLACE OF BIRTH',
      'LUGAR NG KAPANGANAKAN',
      'TIN',
      'CRN',
      'LICENSE NO',
      'LICENSE NO.',
      'AGENCY CODE',
      'RESTRICTIONS',
      'CONDITIONS',
      'BLOOD TYPE',
      'EYES COLOR',
      'EYE COLOR',
      'CITIZENSHIP',
      'CIVIL STATUS',
      'MARITAL STATUS',
      'PROFESSION',
    ];
    return headerKeywords.any(
          (k) =>
              upper == k ||
              upper.startsWith('$k:') ||
              upper.contains('/$k') ||
              upper.contains('$k/'),
        ) ||
        _isResidentialAddressLabel(upper);
  }

  bool _isExplicitResidentialAddressLabel(String upper) {
    const excludedMarkers = [
      'PLACE OF BIRTH',
      'LUGAR NG KAPANGANAKAN',
      'EMAIL',
      'E-MAIL',
      'BUSINESS ADDRESS',
      'OFFICE ADDRESS',
      'EMPLOYER ADDRESS',
      'WEB',
      'URL',
    ];
    if (excludedMarkers.any(upper.contains)) {
      return false;
    }
    return RegExp(
      r'\b(PERMANENT ADDRESS|RESIDENTIAL ADDRESS|PRESENT ADDRESS|HOME ADDRESS)\b',
    ).hasMatch(upper);
  }

  bool _isResidentialAddressLabel(String upper) {
    const excludedMarkers = [
      'PLACE OF BIRTH',
      'LUGAR NG KAPANGANAKAN',
      'EMAIL',
      'E-MAIL',
      'BUSINESS ADDRESS',
      'OFFICE ADDRESS',
      'EMPLOYER ADDRESS',
      'WEB',
      'URL',
    ];
    if (excludedMarkers.any(upper.contains)) {
      return false;
    }
    return RegExp(
      r'\b(TIRAHAN|PERMANENT ADDRESS|RESIDENTIAL ADDRESS|PRESENT ADDRESS|HOME ADDRESS|ADDRESS)\b',
    ).hasMatch(upper);
  }

  ({int maxContinuationLines, List<String> extraStopKeywords})
      _addressConfigFor(IdDocumentType idType) {
    return switch (idType) {
      IdDocumentType.philsys => (
          maxContinuationLines: 3,
          extraStopKeywords: const [
            'PLACE OF BIRTH',
            'LUGAR NG KAPANGANAKAN',
            'MARITAL STATUS',
            'BLOOD TYPE',
            'PCN',
            'PSN',
          ],
        ),
      IdDocumentType.driversLicense => (
          maxContinuationLines: 3,
          extraStopKeywords: const [
            'DL CODES',
            'CONDITIONS',
            'RESTRICTIONS',
            'AGENCY CODE',
            'LICENSE NO',
            'EXPIRATION',
            'BLOOD TYPE',
            'EYES COLOR',
          ],
        ),
      IdDocumentType.umid => (
          maxContinuationLines: 3,
          extraStopKeywords: const ['CRN', 'SSS', 'GSIS'],
        ),
      IdDocumentType.postal => (
          maxContinuationLines: 3,
          extraStopKeywords: const [
            'ISSUING POST OFFICE',
            'POST OFFICE',
            'POSTAL ID',
            'VALID UNTIL',
            'CITIZENSHIP',
          ],
        ),
      IdDocumentType.philhealth => (
          maxContinuationLines: 2,
          extraStopKeywords: const ['PIN', 'MEMBER', 'CATEGORY', 'PHILHEALTH'],
        ),
      IdDocumentType.pagibig => (
          maxContinuationLines: 2,
          extraStopKeywords: const ['MID NO', 'PAG-IBIG', 'PAGIBIG'],
        ),
      IdDocumentType.voters => (
          maxContinuationLines: 3,
          extraStopKeywords: const [
            'PRECINCT',
            'VIN',
            'CIVIL STATUS',
            'CITIZENSHIP',
          ],
        ),
      IdDocumentType.tin => (
          maxContinuationLines: 3,
          extraStopKeywords: const [
            'RDO',
            'REVENUE DISTRICT',
            'DATE OF ISSUE',
            'ISSUE DATE',
            'BIRTH DATE',
            'TIN',
          ],
        ),
      IdDocumentType.passport || IdDocumentType.prc => (
          maxContinuationLines: 2,
          extraStopKeywords: const [],
        ),
    };
  }

  String? _extractAddressForId(
    List<_OcrLine> lines,
    String raw,
    IdDocumentType idType,
  ) {
    final config = _addressConfigFor(idType);
    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();
      if (_isResidentialAddressLabel(upper)) {
        final candidate = _extractAddressValue(
          lines,
          i,
          maxContinuationLines: config.maxContinuationLines,
          extraStopKeywords: config.extraStopKeywords,
        );
        final cleaned = _cleanAddress(candidate);
        if (cleaned != null) return cleaned;
      }
    }
    return _extractAddressAnywhere(
      lines,
      raw,
      maxContinuationLines: config.maxContinuationLines,
      extraStopKeywords: config.extraStopKeywords,
    );
  }

  String? _extractInlineAddressValue(String current) {
    final colonIdx = current.indexOf(':');
    if (colonIdx >= 0 && colonIdx < current.length - 1) {
      return current.substring(colonIdx + 1).trim();
    }
    final prefixMatch = RegExp(
      r'^(?:PERMANENT\s+ADDRESS|RESIDENTIAL\s+ADDRESS|PRESENT\s+ADDRESS|HOME\s+ADDRESS|TIRAHAN\s*\/\s*ADDRESS|TIRAHAN|ADDRESS)\s+(.+)$',
      caseSensitive: false,
    ).firstMatch(current.trim());
    return prefixMatch?.group(1)?.trim();
  }

  String? _extractAddressValue(
    List<_OcrLine> lines,
    int index, {
    int maxContinuationLines = 2,
    List<String> extraStopKeywords = const [],
  }) {
    final currentLine = lines[index];
    final current = currentLine.text;

    var startIndex = -1;
    final parts = <String>[];

    final inlineVal = _extractInlineAddressValue(current);
    if (inlineVal != null && inlineVal.isNotEmpty) {
      if (_isAddressStopLine(
        inlineVal.toUpperCase(),
        inlineVal,
        extraStopKeywords: extraStopKeywords,
      )) {
        return null;
      }
      parts.add(inlineVal);
      startIndex = index;
    }

    if (startIndex == -1) {
      final box = currentLine.box;
      if (box != null) {
        var bestBelowIdx = -1;
        var bestBelowDist = double.infinity;
        var bestRightIdx = -1;
        var bestRightDist = double.infinity;

        for (var j = 0; j < lines.length; j++) {
          if (j == index) continue;
          final cand = lines[j];
          final cBox = cand.box;
          if (cBox == null) continue;
          final candUpper = cand.text.toUpperCase();
          if (_isLabelHeaderLine(candUpper)) continue;

          final vOverlap =
              math.min(box.bottom, cBox.bottom) - math.max(box.top, cBox.top);
          final minH = math.min(box.height, cBox.height);

          if (vOverlap >= minH * 0.35 && cBox.left >= box.right - 12) {
            final dx = cBox.left - box.right;
            if (dx <= math.max(box.width * 2.5, 160) && dx < bestRightDist) {
              bestRightDist = dx;
              bestRightIdx = j;
            }
          }

          final dy = cBox.top - box.bottom;
          if (cBox.top >= box.top + box.height * 0.35 &&
              dy <= math.max(box.height * 3.0, 24)) {
            final hOverlap =
                math.min(box.right, cBox.right) - math.max(box.left, cBox.left);
            final centerDx = ((box.left + box.right) / 2 -
                    (cBox.left + cBox.right) / 2)
                .abs();
            final maxAlignedWidth = math.max(box.width, cBox.width) * 0.75;
            if (hOverlap > 0 || centerDx <= maxAlignedWidth) {
              final scoreDist = dy.abs() + centerDx * 0.35;
              if (scoreDist < bestBelowDist) {
                bestBelowDist = scoreDist;
                bestBelowIdx = j;
              }
            }
          }
        }

        if (bestBelowIdx != -1) {
          final belowLine = lines[bestBelowIdx].text.trim();
          if (!_isAddressStopLine(
            belowLine.toUpperCase(),
            belowLine,
            extraStopKeywords: extraStopKeywords,
          )) {
            startIndex = bestBelowIdx;
          }
        }
        if (startIndex == -1 && bestRightIdx != -1) {
          startIndex = bestRightIdx;
        }
      } else if (index + 1 < lines.length) {
        startIndex = index + 1;
      }

      if (startIndex != -1 && startIndex < lines.length) {
        final firstLine = lines[startIndex].text.trim();
        if (_isAddressStopLine(
          firstLine.toUpperCase(),
          firstLine,
          extraStopKeywords: extraStopKeywords,
        )) {
          return null;
        }
        parts.add(firstLine);
      }
    }

    if (parts.isEmpty || startIndex == -1) {
      return null;
    }

    // Collect continuation lines for multi-line Philippine addresses,
    // skipping any adjacent right-column non-address lines when boxes exist.
    var prevIdx = startIndex;
    var collected = 0;
    final anchorBox = lines[startIndex].box;
    for (var offset = 1;
        offset <= maxContinuationLines + 2 && collected < maxContinuationLines;
        offset++) {
      final nextIdx = startIndex + offset;
      if (nextIdx >= lines.length) break;

      final nextLine = lines[nextIdx];
      final nextTrimmed = nextLine.text.trim();
      final nextUpper = nextTrimmed.toUpperCase();

      final prevBox = lines[prevIdx].box;
      final nextBox = nextLine.box;
      if (anchorBox != null && nextBox != null) {
        final vOverlapWithAnchor = math.min(anchorBox.bottom, nextBox.bottom) -
            math.max(anchorBox.top, nextBox.top);
        final isSeparateRightColumn = vOverlapWithAnchor > 0 &&
            nextBox.left > anchorBox.right + 16;
        if (isSeparateRightColumn) {
          continue;
        }
      }
      if (prevBox != null && nextBox != null) {
        final dy = nextBox.top - prevBox.bottom;
        if (dy > math.max(prevBox.height * 2.5, 28)) {
          break;
        }
      }

      if (_isAddressStopLine(
        nextUpper,
        nextTrimmed,
        extraStopKeywords: extraStopKeywords,
      )) {
        break;
      }

      parts.add(nextTrimmed);
      prevIdx = nextIdx;
      collected++;
    }

    final buffer = StringBuffer();
    for (final part in parts) {
      final p = part.trim();
      if (p.isEmpty) continue;
      if (buffer.isEmpty) {
        buffer.write(p);
      } else {
        final currentBuf = buffer.toString();
        if (currentBuf.endsWith(',') || currentBuf.endsWith('-')) {
          buffer.write(' $p');
        } else {
          buffer.write(', $p');
        }
      }
    }

    return buffer.isEmpty ? null : buffer.toString();
  }

  String? _extractAddressAnywhere(
    List<_OcrLine> lines,
    String raw, {
    int maxContinuationLines = 2,
    List<String> extraStopKeywords = const [],
  }) {
    for (var i = 0; i < lines.length; i++) {
      final upper = lines[i].text.toUpperCase();
      if (_isResidentialAddressLabel(upper)) {
        final candidate = _extractAddressValue(
          lines,
          i,
          maxContinuationLines: maxContinuationLines,
          extraStopKeywords: extraStopKeywords,
        );
        final cleaned = _cleanAddress(candidate);
        if (cleaned != null) return cleaned;
      }
    }

    final inlinePattern = RegExp(
      r'^(?:PERMANENT\s+ADDRESS|RESIDENTIAL\s+ADDRESS|PRESENT\s+ADDRESS|HOME\s+ADDRESS|TIRAHAN\s*\/\s*ADDRESS|TIRAHAN|ADDRESS)\s*:\s*(.+)$',
      caseSensitive: false,
      multiLine: true,
    );
    for (final match in inlinePattern.allMatches(raw)) {
      final fullLine = match.group(0)?.toUpperCase() ?? '';
      if (!_isResidentialAddressLabel(fullLine)) continue;
      final val = match.group(1)?.trim();
      final cleaned = _cleanAddress(val);
      if (cleaned != null) return cleaned;
    }
    return null;
  }

  bool _isAddressStopLine(
    String upper,
    String trimmed, {
    List<String> extraStopKeywords = const [],
  }) {
    if (trimmed.isEmpty) return true;
    if (_isLabelHeaderLine(upper)) return true;

    const nonResidentialMarkers = [
      'PLACE OF BIRTH',
      'LUGAR NG KAPANGANAKAN',
      'EMAIL',
      'E-MAIL',
      'BUSINESS ADDRESS',
      'OFFICE ADDRESS',
      'EMPLOYER ADDRESS',
    ];
    if (nonResidentialMarkers.any(upper.contains)) return true;

    if (_parseDateLine(trimmed) != null &&
        !RegExp(r'[A-Za-z]{4,}').hasMatch(
          trimmed.replaceAll(
            RegExp(
              r'\b(?:JAN(?:UARY)?|FEB(?:RUARY)?|MAR(?:CH)?|APR(?:IL)?|MAY|JUN(?:E)?|JUL(?:Y)?|AUG(?:UST)?|SEP(?:TEMBER)?|OCT(?:OBER)?|NOV(?:EMBER)?|DEC(?:EMBER)?)\b',
              caseSensitive: false,
            ),
            '',
          ),
        )) {
      return true;
    }

    if (RegExp(r'\b\d{4}-\d{4}-\d{4}-\d{4}\b').hasMatch(upper) ||
        RegExp(r'\b[A-Z]\d{2}-\d{2}-\d{6}\b').hasMatch(upper) ||
        RegExp(r'\b\d{2}-\d{9}-\d\b').hasMatch(upper) ||
        RegExp(r'\b\d{4}-\d{7}-\d\b').hasMatch(upper) ||
        RegExp(r'\b\d{3}-\d{3}-\d{3}\b').hasMatch(upper)) {
      return true;
    }

    if (RegExp(r'^(?:PHILIPPINES|PILIPINAS)$').hasMatch(upper)) {
      return true;
    }

    const stopKeywords = [
      'REPUBLIC',
      'REPUBLIKA',
      'SIGNATURE',
      'VALID UNTIL',
      'EXPIR',
      'DATE ISSUED',
      'ISSUE DATE',
      'DATE OF ISSUE',
      'DATE OF REGISTRATION',
      'LICENSE NO',
      'AGENCY CODE',
      'RESTRICTIONS',
      'CONDITIONS',
      'BLOOD TYPE',
      'EYES COLOR',
      'EYE COLOR',
      'WEIGHT',
      'HEIGHT',
      'PRECINCT',
      'CARD NO',
      'SERIAL NO',
      'PSN',
      'CRN',
      'PHILSYS',
      'COMELEC',
      'PHLPOST',
      'PHILPOST',
      'PHILHEALTH',
      'PAG-IBIG',
      'PAGIBIG',
      'FILIPINO',
      'CITIZENSHIP',
      'SINGLE',
      'MARRIED',
      'WIDOWED',
      'SEPARATED',
    ];
    if (stopKeywords.any(upper.contains) ||
        extraStopKeywords.any(upper.contains)) {
      return true;
    }

    if (RegExp(r'^(?:M|F|MALE|FEMALE|LALAKI|BABAE|PHL)$').hasMatch(upper)) {
      return true;
    }

    return false;
  }

  String? _cleanAddress(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    var cleaned = raw
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[:\-\/,.\s]+|[:\-\/,\s]+$'), '')
        .trim();

    if (cleaned.length < 5) return null;
    final alphaCount = RegExp(r'[A-Za-z]').allMatches(cleaned).length;
    if (alphaCount < 2) return null;

    final upper = cleaned.toUpperCase();
    const blockedValues = {
      'ADDRESS',
      'TIRAHAN',
      'NA',
      'N/A',
      'NONE',
      'NOT APPLICABLE',
    };
    if (blockedValues.contains(upper)) return null;

    // Physical Philippine IDs print addresses in ALL CAPS; format all-caps OCR
    // output to readable normal Title Case while preserving mixed-case text.
    if (!RegExp(r'[a-z]').hasMatch(cleaned)) {
      cleaned = _formatAddressCasing(cleaned);
    }
    return cleaned;
  }

  String _formatAddressCasing(String value) {
    const keepUpperTokens = {
      'NCR',
      'BGC',
      'CBD',
      'II',
      'III',
      'IV',
      'VI',
      'VII',
      'VIII',
      'IX',
      'XI',
      'XII',
    };
    const lowercaseMiddleTokens = {'of', 'ng'};

    final words = value.split(' ');
    final formatted = <String>[];
    for (var i = 0; i < words.length; i++) {
      final word = words[i];
      if (word.isEmpty) continue;
      final bareUpper =
          word.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
      if (keepUpperTokens.contains(bareUpper)) {
        formatted.add(word.toUpperCase());
        continue;
      }
      if (i > 0 && lowercaseMiddleTokens.contains(bareUpper.toLowerCase())) {
        formatted.add(word.toLowerCase());
        continue;
      }

      // Capitalize the first letter of each alphabetic run inside the token
      // (handles "ST.,", "BLK.", "LAS-PINAS", "(METRO)", "123-A").
      final converted = word.toLowerCase().replaceAllMapped(
        RegExp(r'[a-z]+'),
        (m) {
          final seg = m.group(0)!;
          return '${seg[0].toUpperCase()}${seg.substring(1)}';
        },
      );
      formatted.add(converted);
    }
    return formatted.join(' ');
  }

  bool _isNonBirthDateLine(String upper) {
    const nonDobMarkers = [
      'EXPIR',
      'VALID',
      'ISSUED',
      'ISSUE DATE',
      'DATE OF ISSUE',
      'REGISTRATION',
      'GENERATED',
      'RELEASE',
      'PRINTED',
      'RENEWAL',
      'PAGKALOOB',
      'PAGKAWALANG',
    ];
    return nonDobMarkers.any(upper.contains);
  }

  bool _matchesLabel(String upper, List<String> labels) {
    return labels.any(
      (l) => upper.startsWith(l) || upper == l || upper.contains(l),
    );
  }

  /// Returns the value from inline colon text, spatially aligned right/below
  /// neighbor (when ML Kit bounding boxes exist), or the next non-label line.
  String? _valueAfterLabel(List<_OcrLine> lines, int index) {
    final currentLine = lines[index];
    final current = currentLine.text;

    final colonIdx = current.indexOf(':');
    if (colonIdx >= 0 && colonIdx < current.length - 1) {
      final val = current.substring(colonIdx + 1).trim();
      if (val.isNotEmpty) return val;
    }

    final box = currentLine.box;
    if (box != null) {
      // 1. Check directly below within horizontal column alignment.
      _OcrLine? bestBelow;
      var bestBelowDist = double.infinity;

      // 2. Check immediately to the right on the same row.
      _OcrLine? bestRight;
      var bestRightDist = double.infinity;

      for (var j = 0; j < lines.length; j++) {
        if (j == index) continue;
        final cand = lines[j];
        final cBox = cand.box;
        if (cBox == null) continue;
        final candUpper = cand.text.toUpperCase();
        if (_isLabelHeaderLine(candUpper)) continue;

        final vOverlap =
            math.min(box.bottom, cBox.bottom) - math.max(box.top, cBox.top);
        final minH = math.min(box.height, cBox.height);

        // Same row to the right
        if (vOverlap >= minH * 0.35 && cBox.left >= box.right - 12) {
          final dx = cBox.left - box.right;
          if (dx <= math.max(box.width * 2.5, 160) && dx < bestRightDist) {
            bestRightDist = dx;
            bestRight = cand;
          }
        }

        // Directly below in same column
        final dy = cBox.top - box.bottom;
        if (cBox.top >= box.top + box.height * 0.35 &&
            dy <= math.max(box.height * 3.0, 24)) {
          final hOverlap =
              math.min(box.right, cBox.right) - math.max(box.left, cBox.left);
          final centerDx = ((box.left + box.right) / 2 -
                  (cBox.left + cBox.right) / 2)
              .abs();
          final maxAlignedWidth = math.max(box.width, cBox.width) * 0.75;
          if (hOverlap > 0 || centerDx <= maxAlignedWidth) {
            final scoreDist = dy.abs() + centerDx * 0.35;
            if (scoreDist < bestBelowDist) {
              bestBelowDist = scoreDist;
              bestBelow = cand;
            }
          }
        }
      }

      if (bestBelow != null) return bestBelow.text;
      if (bestRight != null) return bestRight.text;
    }

    if (index + 1 < lines.length) {
      final next = lines[index + 1].text.trim();
      if (!_isLabelHeaderLine(next.toUpperCase())) {
        return next;
      }
    }
    return null;
  }

  String? _extractInline(String raw, List<String> prefixes) {
    for (final prefix in prefixes) {
      final pattern = RegExp(
        '${RegExp.escape(prefix)}\\s*(.+)',
        caseSensitive: false,
      );
      final match = pattern.firstMatch(raw);
      if (match != null) {
        final val = match.group(1)?.trim();
        if (val != null && val.isNotEmpty && !_isLabelHeaderLine(val.toUpperCase())) {
          return val;
        }
      }
    }
    return null;
  }

  /// Parses either "LAST, FIRST [MIDDLE]" or "FIRST [MIDDLE] LAST".
  (String?, String?) _parseNameValue(String rawName) {
    if (rawName.contains(',')) {
      return _parseCommaName(rawName);
    }
    return _parseSpaceName(rawName);
  }

  (String?, String?) _parseCommaName(String rawName) {
    final commaIdx = rawName.indexOf(',');
    if (commaIdx < 0) return _parseSpaceName(rawName);

    final lastPart = rawName.substring(0, commaIdx);
    final givenPart = rawName.substring(commaIdx + 1);
    final lastName = _cleanName(lastPart);

    final givenTokens = givenPart
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) {
          final up = t.toUpperCase().replaceAll('.', '');
          return up.isNotEmpty && up != 'NA' && up != 'N/A' && up != '-';
        })
        .toList();

    String? firstName;
    if (givenTokens.length == 1) {
      firstName = _cleanName(givenTokens.first);
    } else if (givenTokens.length >= 2) {
      // On PH "LAST, FIRST MIDDLE" / "LAST, FIRST MI", drop the trailing middle name/initial
      // while preserving multi-word given names like "MARIA CLARA".
      firstName =
          _cleanName(givenTokens.sublist(0, givenTokens.length - 1).join(' '));
      firstName ??= _cleanName(givenTokens.first);
    }

    return (firstName, lastName);
  }

  (String?, String?) _parseSpaceName(String rawName) {
    final tokens = rawName
        .trim()
        .split(RegExp(r'\s+'))
        .where((t) => t.replaceAll(RegExp(r'[^A-Za-z]'), '').isNotEmpty)
        .toList();
    if (tokens.length < 2) return (null, null);

    // Strip suffixes like JR, SR, II, III for surname particle detection? Keep suffix out of particle check.
    const twoWordParticles = {
      'DE LA',
      'DE LOS',
      'DE LAS',
      'DELA',
      'DELOS',
    };
    const oneWordParticles = {
      'DE',
      'DEL',
      'DELA',
      'DELOS',
      'SAN',
      'SANTA',
      'SANTO',
      'MC',
      'MAC',
      'VON',
      'VAN',
      'ST',
      'ST.',
    };

    var lastStart = tokens.length - 1;
    if (tokens.length >= 4) {
      final two = '${tokens[tokens.length - 3].toUpperCase()} '
          '${tokens[tokens.length - 2].toUpperCase()}';
      if (twoWordParticles.contains(two)) {
        lastStart = tokens.length - 3;
      }
    }
    if (lastStart == tokens.length - 1 && tokens.length >= 3) {
      final one = tokens[tokens.length - 2].toUpperCase();
      if (oneWordParticles.contains(one)) {
        lastStart = tokens.length - 2;
      }
    }

    final firstName = _cleanName(tokens.first);
    final lastName = _cleanName(tokens.sublist(lastStart).join(' '));
    return (firstName, lastName);
  }

  /// Parses an ICAO MRZ 6-digit YYMMDD birth date.
  DateTime? _parseMrzDate(String yymmdd) {
    if (yymmdd.length != 6) return null;
    final yy = int.tryParse(yymmdd.substring(0, 2));
    final mm = int.tryParse(yymmdd.substring(2, 4));
    final dd = int.tryParse(yymmdd.substring(4, 6));
    if (yy == null || mm == null || dd == null) return null;
    final currentTwoDigit = DateTime.now().year % 100;
    final year = yy > currentTwoDigit ? 1900 + yy : 2000 + yy;
    return _tryDate(year, mm, dd);
  }

  /// Attempts to parse a date string using common Philippine ID date formats.
  DateTime? _parseDateLine(String text) {
    final cleaned = text.trim().replaceAll(RegExp(r'\s+'), ' ');

    // ISO 8601 / YYYY/MM/DD (used on UMID, LTO, PhilSys)
    final iso = RegExp(r'(\d{4})[\/\-](\d{1,2})[\/\-](\d{1,2})').firstMatch(cleaned);
    if (iso != null) {
      return _tryDate(
        int.tryParse(iso.group(1)!),
        int.tryParse(iso.group(2)!),
        int.tryParse(iso.group(3)!),
      );
    }

    // DD/MM/YYYY or MM/DD/YYYY
    final slashDmy = RegExp(r'(\d{1,2})/(\d{1,2})/(\d{4})').firstMatch(cleaned);
    if (slashDmy != null) {
      final a = int.tryParse(slashDmy.group(1)!);
      final b = int.tryParse(slashDmy.group(2)!);
      final y = int.tryParse(slashDmy.group(3)!);
      final d1 = _tryDate(y, b, a);
      if (d1 != null) return d1;
      return _tryDate(y, a, b);
    }

    final monthNames = {
      'JAN': 1, 'FEB': 2, 'MAR': 3, 'APR': 4,
      'MAY': 5, 'JUN': 6, 'JUL': 7, 'AUG': 8,
      'SEP': 9, 'OCT': 10, 'NOV': 11, 'DEC': 12,
    };

    final wordDate = RegExp(
      r'(\d{1,2})\s+([A-Za-z]{3,9}),?\s+(\d{4})|([A-Za-z]{3,9})\s+(\d{1,2}),?\s+(\d{4})',
    ).firstMatch(cleaned);

    if (wordDate != null) {
      if (wordDate.group(1) != null) {
        final d = int.tryParse(wordDate.group(1)!);
        final mStr = wordDate.group(2)!.toUpperCase().substring(0, 3);
        final y = int.tryParse(wordDate.group(3)!);
        return _tryDate(y, monthNames[mStr], d);
      } else {
        final mStr = wordDate.group(4)!.toUpperCase().substring(0, 3);
        final d = int.tryParse(wordDate.group(5)!);
        final y = int.tryParse(wordDate.group(6)!);
        return _tryDate(y, monthNames[mStr], d);
      }
    }

    // "DD-MM-YYYY"
    final dashDmy = RegExp(r'(\d{1,2})-(\d{1,2})-(\d{4})').firstMatch(cleaned);
    if (dashDmy != null) {
      final a = int.tryParse(dashDmy.group(1)!);
      final b = int.tryParse(dashDmy.group(2)!);
      final y = int.tryParse(dashDmy.group(3)!);
      return _tryDate(y, b, a) ?? _tryDate(y, a, b);
    }

    return null;
  }

  /// Scans lines for a date while excluding expiration, issue, and registration
  /// dates and enforcing a plausible birth year range.
  DateTime? _extractDateAnywhere(List<_OcrLine> lines) {
    final maxBirthYear = DateTime.now().year - 12;
    final datePattern = RegExp(
      r'\b(\d{1,2})\s+([A-Za-z]{3,9}),?\s+(\d{4})\b|'
      r'\b([A-Za-z]{3,9})\s+(\d{1,2}),?\s+(\d{4})\b|'
      r'\b(\d{4})[\/\-](\d{1,2})[\/\-](\d{1,2})\b|'
      r'\b(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})\b',
    );

    for (var i = 0; i < lines.length; i++) {
      final lineText = lines[i].text;
      final upper = lineText.toUpperCase();
      if (_isNonBirthDateLine(upper)) continue;

      if (i > 0) {
        final prevUpper = lines[i - 1].text.toUpperCase();
        // If previous line was an expiry/issue/registration header and this line
        // is just its date value, skip it.
        if (_isNonBirthDateLine(prevUpper) &&
            !_matchesLabel(upper, ['DATE OF BIRTH', 'BIRTHDATE', 'KAPANGANAKAN'])) {
          continue;
        }
      }

      for (final match in datePattern.allMatches(lineText)) {
        final d = _parseDateLine(match.group(0)!);
        if (d != null && d.year >= 1920 && d.year <= maxBirthYear) {
          return d;
        }
      }
    }
    return null;
  }

  String? _parseGender(String text) {
    final upper = text.toUpperCase().trim();
    final hasFemale = RegExp(r'\bFEMALE\b|\bBABAE\b').hasMatch(upper);
    final hasMale = RegExp(r'\bMALE\b|\bLALAKI\b').hasMatch(upper);
    if (hasFemale && !hasMale) return 'Woman';
    if (hasMale && !hasFemale) return 'Man';
    if (!hasFemale && !hasMale) {
      if (upper == 'M' || RegExp(r'\bM\b').hasMatch(upper)) {
        return 'Man';
      }
      if (upper == 'F' || RegExp(r'\bF\b').hasMatch(upper)) {
        return 'Woman';
      }
    }
    return null;
  }

  String? _extractGenderAnywhere(String raw) {
    final upper = raw.toUpperCase();
    final hasFemale = RegExp(r'\bFEMALE\b|\bBABAE\b').hasMatch(upper);
    final hasMale = RegExp(r'\bMALE\b|\bLALAKI\b').hasMatch(upper);
    if (hasFemale && !hasMale) return 'Woman';
    if (hasMale && !hasFemale) return 'Man';
    return null;
  }

  String? _cleanName(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final cleaned = raw
        .replaceAll(RegExp(r'[^a-zA-Z\s\-\.]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (cleaned.length < 2) return null;
    final upper = cleaned.toUpperCase().trim();
    const blockedLabels = {
      'NAME',
      'SURNAME',
      'FIRST NAME',
      'LAST NAME',
      'MIDDLE NAME',
      'GIVEN NAME',
      'GIVEN NAMES',
      'APELYIDO',
      'PANGALAN',
      'MGA PANGALAN',
      'GITNANG APELYIDO',
      'GENDER',
      'SEX',
      'KASARIAN',
      'ADDRESS',
      'TIRAHAN',
      'BIRTHDATE',
      'DATE OF BIRTH',
      'BIRTH DATE',
      'PETSA NG KAPANGANAKAN',
      'PLACE OF BIRTH',
      'NATIONALITY',
      'FILIPINO',
      'PHL',
      'PROFESSION',
      'REPUBLIC OF THE PHILIPPINES',
      'REPUBLIKA NG PILIPINAS',
      'PHILIPPINES',
      'CIVIL STATUS',
      'MARITAL STATUS',
      'SINGLE',
      'MARRIED',
      'MALE',
      'FEMALE',
      'SAMPLE',
      'RIDEWISE',
      'VALID UNTIL',
      'DATE ISSUED',
      'DATE OF REGISTRATION',
      'DOCUMENT NO',
      'SIGNATURE',
      'ID',
      'NO',
      'NA',
    };
    if (blockedLabels.contains(upper)) {
      return null;
    }
    return upper;
  }

  DateTime? _tryDate(int? year, int? month, int? day) {
    if (year == null || month == null || day == null) return null;
    if (year < 1920 || year > DateTime.now().year) return null;
    if (month < 1 || month > 12) return null;
    if (day < 1 || day > 31) return null;
    try {
      final d = DateTime(year, month, day);
      if (d.year != year || d.month != month || d.day != day) return null;
      if (d.isAfter(DateTime.now())) return null;
      return d;
    } catch (_) {
      return null;
    }
  }
}
