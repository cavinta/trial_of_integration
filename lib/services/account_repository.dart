import 'dart:io';

import '../models/face_verification_models.dart';
import '../models/id_document_type.dart';
import '../models/local_account.dart';
import '../models/registration_data.dart';
import 'local_account_service.dart';

class AccountRepositoryException implements Exception {
  final String message;

  const AccountRepositoryException(this.message);

  @override
  String toString() => message;
}

class DuplicateIdentityException extends AccountRepositoryException {
  const DuplicateIdentityException(super.message);
}

abstract class RegistrationAvailabilityChecker {
  Future<DuplicateAccountFields> checkDuplicateRegistrationFields({
    required String username,
    required String email,
    required String mobileNumber,
  });
}

abstract class AccountRepository {
  Future<LocalAccount?> fetchAccountById(String accountId);

  Future<LocalAccount> saveProfessionalRegistration({
    required String accountId,
    required RegistrationData data,
  });

  Future<LocalAccount> upgradeAccountRoles({
    required String accountId,
    required List<AccountRole> targetRoles,
  });

  Future<void> markFaceVerified(String accountId);

  Future<DuplicateIdentityCheckResult> checkDuplicateIdentity({
    required String accountId,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
    List<double>? liveFaceEmbedding,
  });

  Future<LocalAccount> saveIdDocumentCapture({
    required String accountId,
    required IdDocumentType? idDocumentType,
    required File idCardImage,
    File? croppedIdFaceImage,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
  });

  Future<LocalAccount> saveIdentityVerification({
    required String accountId,
    required IdDocumentType? idDocumentType,
    required File idCardImage,
    File? croppedIdFaceImage,
    required File liveSelfieImage,
    required double similarityScore,
    required bool livenessVerified,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
    List<double>? liveFaceEmbedding,
  });
}
