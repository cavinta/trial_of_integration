import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/auth_models.dart';
import '../models/face_verification_models.dart';
import '../models/id_document_type.dart';
import '../models/local_account.dart';
import '../models/registration_data.dart';
import '../utils/philippine_phone_utils.dart';
import 'account_repository.dart';
import 'face_verification_service.dart';
import 'password_hasher.dart';

class DuplicateAccountException implements Exception {
  final String message;

  const DuplicateAccountException(this.message);

  @override
  String toString() => message;
}

class DuplicateAccountFields {
  final String? usernameError;
  final String? emailError;
  final String? mobileNumberError;

  const DuplicateAccountFields({
    this.usernameError,
    this.emailError,
    this.mobileNumberError,
  });

  bool get hasAnyConflict =>
      usernameError != null ||
      emailError != null ||
      mobileNumberError != null;
}

class LocalStorageException implements AccountRepositoryException {
  @override
  final String message;

  const LocalStorageException(this.message);

  @override
  String toString() => message;
}

abstract class LocalAccountStore {
  Future<String?> readString(String key);
  Future<bool> writeString(String key, String value);
  Future<bool> remove(String key);
}

class SharedPreferencesLocalAccountStore implements LocalAccountStore {
  SharedPreferences? _prefs;

  Future<SharedPreferences> get _instance async {
    return _prefs ??= await SharedPreferences.getInstance();
  }

  @override
  Future<String?> readString(String key) async {
    final prefs = await _instance;
    return prefs.getString(key);
  }

  @override
  Future<bool> writeString(String key, String value) async {
    final prefs = await _instance;
    return prefs.setString(key, value);
  }

  @override
  Future<bool> remove(String key) async {
    final prefs = await _instance;
    return prefs.remove(key);
  }
}

class InMemoryLocalAccountStore implements LocalAccountStore {
  final Map<String, String> _storage = {};

  Map<String, String> get rawEntries => Map.unmodifiable(_storage);

  @override
  Future<String?> readString(String key) async => _storage[key];

  @override
  Future<bool> writeString(String key, String value) async {
    _storage[key] = value;
    return true;
  }

  @override
  Future<bool> remove(String key) async {
    _storage.remove(key);
    return true;
  }
}

class LocalAccountService
    implements RegistrationAvailabilityChecker, AccountRepository {
  static const String _accountsKey = 'ridewise_registered_accounts_v1';
  static const String _credentialsKey = 'ridewise_account_credentials_v1';
  static const String _sessionKey = 'ridewise_auth_session_v1';
  static const String _recoveryChallengesKey =
      'ridewise_recovery_challenges_v1';

  static const Duration defaultSessionDuration = Duration(days: 7);
  static const Duration rememberMeSessionDuration = Duration(days: 30);

  final LocalAccountStore _store;
  final PasswordHasher _passwordHasher;
  final DateTime Function() _clock;
  final Random _random;

  LocalAccountService({
    LocalAccountStore? store,
    PasswordHasher? passwordHasher,
    DateTime Function()? clock,
    Random? random,
  })  : _store = store ?? SharedPreferencesLocalAccountStore(),
        _passwordHasher = passwordHasher ?? Pbkdf2PasswordHasher(),
        _clock = clock ?? DateTime.now,
        _random = random ?? Random.secure();

  PasswordHasher get passwordHasher => _passwordHasher;
  DateTime now() => _clock();

  static String normalizeEmail(String raw) => raw.trim().toLowerCase();

  Future<List<LocalAccount>> getRegisteredAccounts() async {
    try {
      final raw = await _store.readString(_accountsKey);
      if (raw == null || raw.trim().isEmpty) {
        return [];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const LocalStorageException(
          'Saved account data is corrupted. Please try again.',
        );
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(LocalAccount.fromJson)
          .toList();
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Unable to read locally saved accounts.',
      );
    }
  }

  Future<LocalAccount?> findAccountByEmail(String email) async {
    final target = normalizeEmail(email);
    if (target.isEmpty) return null;
    final accounts = await getRegisteredAccounts();
    for (final account in accounts) {
      if (normalizeEmail(account.email) == target) {
        return account;
      }
    }
    return null;
  }

  Future<LocalAccount?> findAccountById(String accountId) async {
    if (accountId.trim().isEmpty) return null;
    final accounts = await getRegisteredAccounts();
    for (final account in accounts) {
      if (account.id == accountId) {
        return account;
      }
    }
    return null;
  }

  @override
  Future<LocalAccount?> fetchAccountById(String accountId) =>
      findAccountById(accountId);

  @override
  Future<void> markFaceVerified(String accountId) async {
    final existingAccounts = await getRegisteredAccounts();
    final index = existingAccounts.indexWhere((a) => a.id == accountId);
    if (index == -1) return;
    final updatedAccounts = [...existingAccounts];
    updatedAccounts[index] = existingAccounts[index].copyWith(
      faceVerifiedAt: _clock(),
    );
    await _store.writeString(
      _accountsKey,
      jsonEncode(updatedAccounts.map((a) => a.toJson()).toList()),
    );
  }

  @override
  Future<DuplicateIdentityCheckResult> checkDuplicateIdentity({
    required String accountId,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
    List<double>? liveFaceEmbedding,
  }) async {
    final normalizedSha = idCardSha256?.trim().toLowerCase();
    final normalizedDhash = idCardDhash?.trim().toLowerCase();
    final existingAccounts = await getRegisteredAccounts();

    var idDup = false;
    var faceDup = false;

    for (final existing in existingAccounts) {
      if (existing.id == accountId) continue;
      final record = existing.identityVerification;
      if (record == null) continue;

      if (!idDup) {
        final existingSha = record.idCardSha256?.trim().toLowerCase();
        final existingDhash = record.idCardDhash?.trim().toLowerCase();
        if (normalizedSha != null &&
            normalizedSha.isNotEmpty &&
            existingSha != null &&
            existingSha.isNotEmpty &&
            existingSha == normalizedSha) {
          idDup = true;
        } else if (normalizedDhash != null &&
            normalizedDhash.isNotEmpty &&
            existingDhash != null &&
            existingDhash.isNotEmpty &&
            FaceComparisonEngine.dhashHammingDistance(
                  existingDhash,
                  normalizedDhash,
                ) <=
                FaceComparisonEngine.duplicateIdDhashMaxDistance) {
          idDup = true;
        }
      }

      if (!faceDup) {
        final existingIdEmb = record.idFaceEmbedding;
        final existingLiveEmb = record.liveFaceEmbedding;

        if (idFaceEmbedding != null && idFaceEmbedding.isNotEmpty) {
          if ((existingIdEmb != null &&
                  FaceComparisonEngine.isSameFaceEmbedding(
                    idFaceEmbedding,
                    existingIdEmb,
                  )) ||
              (existingLiveEmb != null &&
                  FaceComparisonEngine.isSameFaceEmbedding(
                    idFaceEmbedding,
                    existingLiveEmb,
                  ))) {
            faceDup = true;
          }
        }

        if (!faceDup &&
            liveFaceEmbedding != null &&
            liveFaceEmbedding.isNotEmpty) {
          if ((existingLiveEmb != null &&
                  FaceComparisonEngine.isSameFaceEmbedding(
                    liveFaceEmbedding,
                    existingLiveEmb,
                  )) ||
              (existingIdEmb != null &&
                  FaceComparisonEngine.isSameFaceEmbedding(
                    liveFaceEmbedding,
                    existingIdEmb,
                  ))) {
            faceDup = true;
          }
        }
      }

      if (idDup && faceDup) break;
    }

    return DuplicateIdentityCheckResult(
      faceAlreadyRegistered: faceDup,
      idAlreadyRegistered: idDup,
    );
  }

  Future<({String? sha256Hex, String? dhashHex})> _computeIdFingerprints(
    File idCardImage, {
    String? providedSha256,
    String? providedDhash,
  }) async {
    var sha = providedSha256;
    var dhash = providedDhash;
    if ((sha != null && sha.isNotEmpty) && (dhash != null && dhash.isNotEmpty)) {
      return (sha256Hex: sha, dhashHex: dhash);
    }
    try {
      final bytes = await idCardImage.readAsBytes();
      sha ??= sha256.convert(bytes).toString();
      if (dhash == null || dhash.isEmpty) {
        final decoded = img.decodeImage(bytes);
        if (decoded != null) {
          dhash = FaceComparisonEngine.computeImageDhash(decoded);
        }
      }
    } catch (_) {
      // Best-effort fingerprint extraction.
    }
    return (sha256Hex: sha, dhashHex: dhash);
  }

  @override
  Future<LocalAccount> saveIdDocumentCapture({
    required String accountId,
    required IdDocumentType? idDocumentType,
    required File idCardImage,
    File? croppedIdFaceImage,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
  }) async {
    final existingAccounts = await getRegisteredAccounts();
    final index = existingAccounts.indexWhere((a) => a.id == accountId);
    if (index == -1) {
      throw const LocalStorageException(
        'Could not locate the registered account on this device.',
      );
    }

    if (!await idCardImage.exists()) {
      throw const LocalStorageException(
        'Captured ID image could not be found on this device. Please retake it.',
      );
    }

    final fingerprints = await _computeIdFingerprints(
      idCardImage,
      providedSha256: idCardSha256,
      providedDhash: idCardDhash,
    );

    final dupCheck = await checkDuplicateIdentity(
      accountId: accountId,
      idCardSha256: fingerprints.sha256Hex,
      idCardDhash: fingerprints.dhashHex,
      idFaceEmbedding: idFaceEmbedding,
    );
    if (dupCheck.hasAnyConflict) {
      throw DuplicateIdentityException(dupCheck.message);
    }

    final timestamp = _clock().microsecondsSinceEpoch;
    String idCardDestPath = idCardImage.path;
    String? idFaceDestPath =
        (croppedIdFaceImage != null && await croppedIdFaceImage.exists())
            ? croppedIdFaceImage.path
            : null;

    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final targetDir = Directory('${docsDir.path}/ridewise_identity/$accountId');
      await targetDir.create(recursive: true);

      idCardDestPath = '${targetDir.path}/id_card_$timestamp.jpg';
      await idCardImage.copy(idCardDestPath);

      if (croppedIdFaceImage != null && await croppedIdFaceImage.exists()) {
        idFaceDestPath = '${targetDir.path}/id_face_$timestamp.jpg';
        await croppedIdFaceImage.copy(idFaceDestPath);
      }
    } catch (_) {
      // Fallback to keeping existing readable paths in headless test environments.
    }

    final record = IdentityVerificationRecord(
      idDocumentType: idDocumentType,
      idCardStoragePath: idCardDestPath,
      idFaceStoragePath: idFaceDestPath,
      livenessVerified: false,
      idCardSha256: fingerprints.sha256Hex,
      idCardDhash: fingerprints.dhashHex,
      idFaceEmbedding: idFaceEmbedding,
    );

    final updated = existingAccounts[index].copyWith(
      clearFaceVerifiedAt: true,
      identityVerification: record,
    );
    final updatedAccounts = [...existingAccounts];
    updatedAccounts[index] = updated;

    final saved = await _store.writeString(
      _accountsKey,
      jsonEncode(updatedAccounts.map((a) => a.toJson()).toList()),
    );
    if (!saved) {
      throw const LocalStorageException(
        'Could not save your captured ID locally. Please try again.',
      );
    }
    return updated;
  }

  @override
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
  }) async {
    final existingAccounts = await getRegisteredAccounts();
    final index = existingAccounts.indexWhere((a) => a.id == accountId);
    if (index == -1) {
      throw const LocalStorageException(
        'Could not locate the registered account on this device.',
      );
    }

    if (!await idCardImage.exists()) {
      throw const LocalStorageException(
        'Captured ID image could not be found on this device. Please retake it.',
      );
    }
    if (!await liveSelfieImage.exists()) {
      throw const LocalStorageException(
        'Scanned live face image could not be found on this device. Please verify again.',
      );
    }

    final fingerprints = await _computeIdFingerprints(
      idCardImage,
      providedSha256: idCardSha256,
      providedDhash: idCardDhash,
    );

    final dupCheck = await checkDuplicateIdentity(
      accountId: accountId,
      idCardSha256: fingerprints.sha256Hex,
      idCardDhash: fingerprints.dhashHex,
      idFaceEmbedding: idFaceEmbedding,
      liveFaceEmbedding: liveFaceEmbedding,
    );
    if (dupCheck.hasAnyConflict) {
      throw DuplicateIdentityException(dupCheck.message);
    }

    final existingRecord = existingAccounts[index].identityVerification;
    final canReuseSavedIdCard = existingRecord != null &&
        existingRecord.idCardStoragePath.isNotEmpty &&
        existingRecord.idCardSha256 != null &&
        existingRecord.idCardSha256 == fingerprints.sha256Hex &&
        File(existingRecord.idCardStoragePath).existsSync();

    final timestamp = _clock().microsecondsSinceEpoch;
    String idCardDestPath = canReuseSavedIdCard
        ? existingRecord.idCardStoragePath
        : idCardImage.path;
    String? idFaceDestPath = canReuseSavedIdCard &&
            existingRecord.idFaceStoragePath != null &&
            File(existingRecord.idFaceStoragePath!).existsSync()
        ? existingRecord.idFaceStoragePath
        : ((croppedIdFaceImage != null && await croppedIdFaceImage.exists())
            ? croppedIdFaceImage.path
            : null);
    String liveFaceDestPath = liveSelfieImage.path;

    try {
      final docsDir = await getApplicationDocumentsDirectory();
      final targetDir = Directory('${docsDir.path}/ridewise_identity/$accountId');
      await targetDir.create(recursive: true);

      if (!canReuseSavedIdCard) {
        idCardDestPath = '${targetDir.path}/id_card_$timestamp.jpg';
        await idCardImage.copy(idCardDestPath);

        if (croppedIdFaceImage != null && await croppedIdFaceImage.exists()) {
          idFaceDestPath = '${targetDir.path}/id_face_$timestamp.jpg';
          await croppedIdFaceImage.copy(idFaceDestPath);
        }
      }

      liveFaceDestPath = '${targetDir.path}/live_face_$timestamp.jpg';
      await liveSelfieImage.copy(liveFaceDestPath);
    } catch (_) {
      // Fallback to keeping existing readable paths in headless test environments
      // where path_provider method channels are not registered.
    }

    final nowTime = _clock();
    final record = IdentityVerificationRecord(
      idDocumentType: idDocumentType ?? existingRecord?.idDocumentType,
      idCardStoragePath: idCardDestPath,
      idFaceStoragePath: idFaceDestPath,
      liveFaceStoragePath: liveFaceDestPath,
      similarityScore: similarityScore,
      livenessVerified: livenessVerified,
      verifiedAt: nowTime,
      idCardSha256: fingerprints.sha256Hex,
      idCardDhash: fingerprints.dhashHex,
      idFaceEmbedding: idFaceEmbedding ?? existingRecord?.idFaceEmbedding,
      liveFaceEmbedding: liveFaceEmbedding,
    );

    final updated = existingAccounts[index].copyWith(
      faceVerifiedAt: nowTime,
      identityVerification: record,
    );
    final updatedAccounts = [...existingAccounts];
    updatedAccounts[index] = updated;

    final saved = await _store.writeString(
      _accountsKey,
      jsonEncode(updatedAccounts.map((a) => a.toJson()).toList()),
    );
    if (!saved) {
      throw const LocalStorageException(
        'Could not save your identity verification locally. Please try again.',
      );
    }
    return updated;
  }

  Future<List<LocalCredentialRecord>> _getCredentials() async {
    try {
      final raw = await _store.readString(_credentialsKey);
      if (raw == null || raw.trim().isEmpty) {
        return [];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) {
        throw const LocalStorageException(
          'Saved credential metadata is corrupted.',
        );
      }
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(LocalCredentialRecord.fromJson)
          .toList();
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Unable to read locally saved credentials.',
      );
    }
  }

  Future<LocalCredentialRecord?> getCredentialForAccount(
    String accountId,
  ) async {
    final credentials = await _getCredentials();
    for (final record in credentials) {
      if (record.accountId == accountId) {
        return record;
      }
    }
    return null;
  }

  Future<LocalCredentialRecord?> getCredentialByEmail(String email) async {
    final target = normalizeEmail(email);
    if (target.isEmpty) return null;
    final credentials = await _getCredentials();
    for (final record in credentials) {
      if (record.normalizedEmail == target) {
        return record;
      }
    }
    return null;
  }

  Future<AuthSession?> readActiveSession() async {
    try {
      final raw = await _store.readString(_sessionKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final session = AuthSession.fromJson(decoded);
      if (session.sessionId.isEmpty || session.accountId.isEmpty) {
        return null;
      }
      if (session.isExpiredAt(_clock())) {
        await clearSession();
        return null;
      }
      final credential = await getCredentialForAccount(session.accountId);
      if (credential == null || credential.tokenVersion != session.tokenVersion) {
        await clearSession();
        return null;
      }
      final account = await findAccountById(session.accountId);
      if (account == null) {
        await clearSession();
        return null;
      }
      return session;
    } catch (_) {
      return null;
    }
  }

  Future<AuthSession> createSessionForAccount({
    required LocalAccount account,
    required int tokenVersion,
    bool rememberMe = false,
  }) async {
    final currentTime = _clock();
    final ttl =
        rememberMe ? rememberMeSessionDuration : defaultSessionDuration;
    final session = AuthSession(
      sessionId: _generateSecureToken(32),
      accountId: account.id,
      roles: account.roles,
      tokenVersion: tokenVersion,
      rememberMe: rememberMe,
      createdAt: currentTime,
      expiresAt: currentTime.add(ttl),
    );

    try {
      final saved = await _store.writeString(
        _sessionKey,
        jsonEncode(session.toJson()),
      );
      if (!saved) {
        throw const LocalStorageException(
          'Could not save your login session locally.',
        );
      }
      return session;
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Failed to save your login session locally.',
      );
    }
  }

  Future<void> clearSession() async {
    try {
      await _store.remove(_sessionKey);
    } catch (_) {
      throw const LocalStorageException(
        'Unable to clear the active login session.',
      );
    }
  }

  Future<LocalAccount?> getCurrentAccount() async {
    try {
      final session = await readActiveSession();
      if (session == null) return null;
      return await findAccountById(session.accountId);
    } catch (_) {
      return null;
    }
  }

  Future<LocalAccount> registerAccount(RegistrationData data) async {
    final roles = data.roles;
    final dob = data.dateOfBirth;
    final gender = data.gender;

    final normalizedMobile =
        PhilippinePhoneUtils.normalizeForStorage(data.mobileNumber);

    if (roles.isEmpty ||
        data.firstName.trim().isEmpty ||
        data.lastName.trim().isEmpty ||
        data.username.trim().isEmpty ||
        data.email.trim().isEmpty ||
        normalizedMobile.isEmpty ||
        dob == null ||
        gender == null ||
        gender.trim().isEmpty ||
        data.province.trim().isEmpty ||
        data.cityMunicipality.trim().isEmpty ||
        data.barangay.trim().isEmpty ||
        data.streetAddress.trim().isEmpty ||
        data.password.isEmpty) {
      throw const LocalStorageException(
        'Please complete all required registration fields.',
      );
    }

    if (RegExp(r'[0-9]').hasMatch(data.firstName) ||
        RegExp(r'[0-9]').hasMatch(data.lastName)) {
      throw const LocalStorageException(
        'First and last name cannot contain numbers.',
      );
    }

    if (roles.contains(AccountRole.aspirant) && roles.length > 1) {
      throw const LocalStorageException(
        'Aspirant accounts cannot be combined with Cyclist or Bicycle Fitter roles.',
      );
    }

    final mobileError = PhilippinePhoneUtils.validate(normalizedMobile);
    if (mobileError != null) {
      throw LocalStorageException(mobileError);
    }

    final normalizedUsername = _normalizeUsername(data.username);
    final trimmedEmail = data.email.trim();
    final normalizedEmail = normalizeEmail(trimmedEmail);

    final existingAccounts = await getRegisteredAccounts();
    for (final existing in existingAccounts) {
      if (existing.username.toLowerCase() == normalizedUsername.toLowerCase()) {
        throw const DuplicateAccountException(
          'That username is already registered on this device. Please choose another.',
        );
      }
      if (normalizeEmail(existing.email) == normalizedEmail) {
        throw const DuplicateAccountException(
          'An account with this email address already exists on this device.',
        );
      }
      if (PhilippinePhoneUtils.normalizeForStorage(existing.mobileNumber) ==
          normalizedMobile) {
        throw const DuplicateAccountException(
          'An account with this mobile number already exists on this device.',
        );
      }
    }

    final existingCredentials = await _getCredentials();
    final nowTime = _clock();
    final uniqueId =
        'local_${nowTime.microsecondsSinceEpoch}_${_generateSecureToken(6)}';
    final passwordHash = _passwordHasher.hash(data.password);

    final newAccount = LocalAccount(
      id: uniqueId,
      roles: roles,
      firstName: data.firstName.trim().toUpperCase(),
      lastName: data.lastName.trim().toUpperCase(),
      username: normalizedUsername,
      email: trimmedEmail,
      mobileNumber: normalizedMobile,
      dateOfBirth: dob,
      gender: gender.trim(),
      province: data.province.trim(),
      provinceCode: data.provinceCode?.trim(),
      cityMunicipality: data.cityMunicipality.trim(),
      cityMunicipalityCode: data.cityMunicipalityCode?.trim(),
      barangay: data.barangay.trim(),
      barangayCode: data.barangayCode?.trim(),
      streetAddress: data.streetAddress.trim(),
      address: data.address.trim(),
      createdAt: nowTime,
      aspirantProfile: roles.contains(AccountRole.aspirant)
          ? AspirantProfile(createdAt: nowTime)
          : null,
      cyclistProfile: roles.contains(AccountRole.cyclist)
          ? CyclistProfile(createdAt: nowTime)
          : null,
      bicycleFitterProfile: roles.contains(AccountRole.fitter)
          ? const BicycleFitterProfile()
          : null,
    );

    final newCredential = LocalCredentialRecord(
      accountId: uniqueId,
      normalizedEmail: normalizedEmail,
      passwordHash: passwordHash,
      passwordUpdatedAt: nowTime,
      tokenVersion: 1,
    );

    final updatedAccounts = [...existingAccounts, newAccount];
    final updatedCredentials = [...existingCredentials, newCredential];

    try {
      final encodedAccounts = jsonEncode(
        updatedAccounts.map((account) => account.toJson()).toList(),
      );
      final encodedCredentials = jsonEncode(
        updatedCredentials.map((cred) => cred.toJson()).toList(),
      );

      final savedAccounts =
          await _store.writeString(_accountsKey, encodedAccounts);
      final savedCredentials =
          await _store.writeString(_credentialsKey, encodedCredentials);

      if (!savedAccounts || !savedCredentials) {
        throw const LocalStorageException(
          'Could not persist your registration locally. Please try again.',
        );
      }

      await createSessionForAccount(
        account: newAccount,
        tokenVersion: newCredential.tokenVersion,
        rememberMe: true,
      );

      return newAccount;
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Failed to save your account locally. Please check device storage.',
      );
    }
  }

  @override
  Future<DuplicateAccountFields> checkDuplicateRegistrationFields({
    required String username,
    required String email,
    required String mobileNumber,
  }) async {
    final normalizedUsername = _normalizeUsername(username).toLowerCase();
    final normalizedEmail = normalizeEmail(email);
    final normalizedMobile =
        PhilippinePhoneUtils.normalizeForStorage(mobileNumber);

    final existingAccounts = await getRegisteredAccounts();
    String? usernameError;
    String? emailError;
    String? mobileNumberError;

    for (final existing in existingAccounts) {
      if (usernameError == null &&
          normalizedUsername.isNotEmpty &&
          existing.username.toLowerCase() == normalizedUsername) {
        usernameError =
            'That username is already registered on this device. Please choose another.';
      }
      if (emailError == null &&
          normalizedEmail.isNotEmpty &&
          normalizeEmail(existing.email) == normalizedEmail) {
        emailError =
            'An account with this email address already exists on this device.';
      }
      if (mobileNumberError == null &&
          normalizedMobile.isNotEmpty &&
          PhilippinePhoneUtils.normalizeForStorage(existing.mobileNumber) ==
              normalizedMobile) {
        mobileNumberError =
            'An account with this mobile number already exists on this device.';
      }
    }

    return DuplicateAccountFields(
      usernameError: usernameError,
      emailError: emailError,
      mobileNumberError: mobileNumberError,
    );
  }

  Future<LocalAccount> incrementLoginCount(String accountId) async {
    final existingAccounts = await getRegisteredAccounts();
    final index = existingAccounts.indexWhere((a) => a.id == accountId);
    if (index == -1) {
      throw const LocalStorageException(
        'Could not locate the registered account on this device.',
      );
    }

    final existing = existingAccounts[index];
    final updated = existing.copyWith(loginCount: existing.loginCount + 1);
    final updatedAccounts = [...existingAccounts];
    updatedAccounts[index] = updated;

    try {
      final saved = await _store.writeString(
        _accountsKey,
        jsonEncode(updatedAccounts.map((a) => a.toJson()).toList()),
      );
      if (!saved) {
        throw const LocalStorageException(
          'Could not update login count locally.',
        );
      }
      return updated;
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Failed to update login count locally.',
      );
    }
  }

  Future<void> updatePassword({
    required String accountId,
    required String newPassword,
  }) async {
    final credentials = await _getCredentials();
    final index = credentials.indexWhere((c) => c.accountId == accountId);
    if (index == -1) {
      throw const LocalStorageException(
        'Could not locate credentials for this account.',
      );
    }

    final nowTime = _clock();
    final updatedRecord = credentials[index].copyWith(
      passwordHash: _passwordHasher.hash(newPassword),
      passwordUpdatedAt: nowTime,
      tokenVersion: credentials[index].tokenVersion + 1,
    );

    final updatedCredentials = [...credentials];
    updatedCredentials[index] = updatedRecord;

    try {
      final encoded = jsonEncode(
        updatedCredentials.map((c) => c.toJson()).toList(),
      );
      final saved = await _store.writeString(_credentialsKey, encoded);
      if (!saved) {
        throw const LocalStorageException(
          'Could not save your updated password locally.',
        );
      }

      // Invalidate any active session for this account.
      final rawSession = await _store.readString(_sessionKey);
      if (rawSession != null && rawSession.trim().isNotEmpty) {
        final decoded = jsonDecode(rawSession);
        if (decoded is Map<String, dynamic>) {
          final active = AuthSession.fromJson(decoded);
          if (active.accountId == accountId) {
            await clearSession();
          }
        }
      }
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Failed to update your password locally.',
      );
    }
  }

  @override
  Future<LocalAccount> saveProfessionalRegistration({
    required String accountId,
    required RegistrationData data,
  }) async {
    final existingAccounts = await getRegisteredAccounts();
    final index = existingAccounts.indexWhere((a) => a.id == accountId);
    if (index == -1) {
      throw const LocalStorageException(
        'Could not locate the registered account on this device.',
      );
    }

    final existing = existingAccounts[index];
    if (!existing.hasRole(AccountRole.fitter)) {
      throw const LocalStorageException(
        'Only Bicycle Fitter accounts can submit professional registration details.',
      );
    }

    final fitterProfile = (existing.bicycleFitterProfile ??
            const BicycleFitterProfile())
        .copyWith(
      professionalDisplayName: data.professionalDisplayName.trim(),
      shopOrBusinessName: data.shopOrBusinessName.trim(),
      businessAddress: data.businessAddress.trim(),
      businessProvince: data.businessProvince.trim(),
      businessProvinceCode: data.businessProvinceCode?.trim(),
      businessCityMunicipality: data.businessCityMunicipality.trim(),
      businessCityMunicipalityCode: data.businessCityMunicipalityCode?.trim(),
      businessBarangay: data.businessBarangay.trim(),
      businessBarangayCode: data.businessBarangayCode?.trim(),
      businessStreetAddress: data.businessStreetAddress.trim(),
      yearsOfExperience: data.yearsOfExperience,
      specialization: data.specialization,
      certifications: data.certifications,
      supportingDocuments: data.supportingDocuments,
      professionalSubmitted: true,
    );

    final updated = existing.copyWith(
      bicycleFitterProfile: fitterProfile,
      professionalDisplayName: fitterProfile.professionalDisplayName,
      shopOrBusinessName: fitterProfile.shopOrBusinessName,
      businessAddress: fitterProfile.businessAddress,
      businessProvince: fitterProfile.businessProvince,
      businessProvinceCode: fitterProfile.businessProvinceCode,
      businessCityMunicipality: fitterProfile.businessCityMunicipality,
      businessCityMunicipalityCode: fitterProfile.businessCityMunicipalityCode,
      businessBarangay: fitterProfile.businessBarangay,
      businessBarangayCode: fitterProfile.businessBarangayCode,
      businessStreetAddress: fitterProfile.businessStreetAddress,
      yearsOfExperience: fitterProfile.yearsOfExperience,
      specialization: fitterProfile.specialization,
      certifications: fitterProfile.certifications,
      supportingDocuments: fitterProfile.supportingDocuments,
      professionalSubmitted: true,
    );

    final updatedAccounts = [...existingAccounts];
    updatedAccounts[index] = updated;

    try {
      final encoded = jsonEncode(
        updatedAccounts.map((account) => account.toJson()).toList(),
      );
      final saved = await _store.writeString(_accountsKey, encoded);
      if (!saved) {
        throw const LocalStorageException(
          'Could not persist professional details locally. Please try again.',
        );
      }
      return updated;
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Failed to save professional details locally.',
      );
    }
  }

  @override
  Future<LocalAccount> upgradeAccountRoles({
    required String accountId,
    required List<AccountRole> targetRoles,
  }) async {
    if (targetRoles.isEmpty) {
      throw const LocalStorageException(
        'At least one account role must be selected.',
      );
    }
    final uniqueTarget = targetRoles.toSet();
    if (uniqueTarget.contains(AccountRole.aspirant) && uniqueTarget.length > 1) {
      throw const LocalStorageException(
        'Aspirant accounts cannot be combined with Cyclist or Bicycle Fitter roles.',
      );
    }

    final orderedRoles = <AccountRole>[
      if (uniqueTarget.contains(AccountRole.aspirant)) AccountRole.aspirant,
      if (uniqueTarget.contains(AccountRole.cyclist)) AccountRole.cyclist,
      if (uniqueTarget.contains(AccountRole.fitter)) AccountRole.fitter,
    ];

    final existingAccounts = await getRegisteredAccounts();
    final index = existingAccounts.indexWhere((a) => a.id == accountId);
    if (index == -1) {
      throw const LocalStorageException(
        'Could not locate the registered account on this device.',
      );
    }

    final existing = existingAccounts[index];
    final nowTime = _clock();
    final hasAspirant = orderedRoles.contains(AccountRole.aspirant);
    final hasCyclist = orderedRoles.contains(AccountRole.cyclist);
    final hasFitter = orderedRoles.contains(AccountRole.fitter);

    final updated = existing.copyWith(
      roles: orderedRoles,
      aspirantProfile: hasAspirant
          ? (existing.aspirantProfile ?? AspirantProfile(createdAt: nowTime))
          : null,
      clearAspirantProfile: !hasAspirant,
      cyclistProfile: hasCyclist
          ? (existing.cyclistProfile ?? CyclistProfile(createdAt: nowTime))
          : null,
      clearCyclistProfile: !hasCyclist,
      bicycleFitterProfile: hasFitter
          ? (existing.bicycleFitterProfile ?? const BicycleFitterProfile())
          : null,
      clearBicycleFitterProfile: !hasFitter,
    );

    final updatedAccounts = [...existingAccounts];
    updatedAccounts[index] = updated;

    try {
      final encoded = jsonEncode(
        updatedAccounts.map((account) => account.toJson()).toList(),
      );
      final saved = await _store.writeString(_accountsKey, encoded);
      if (!saved) {
        throw const LocalStorageException(
          'Could not persist updated account roles locally.',
        );
      }

      final activeSession = await readActiveSession();
      if (activeSession != null && activeSession.accountId == accountId) {
        final updatedSession = AuthSession(
          sessionId: activeSession.sessionId,
          accountId: activeSession.accountId,
          roles: updated.roles,
          tokenVersion: activeSession.tokenVersion,
          rememberMe: activeSession.rememberMe,
          createdAt: activeSession.createdAt,
          expiresAt: activeSession.expiresAt,
        );
        await _store.writeString(
          _sessionKey,
          jsonEncode(updatedSession.toJson()),
        );
      }

      return updated;
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Failed to update account roles locally.',
      );
    }
  }

  Future<List<LocalRecoveryChallenge>> _getRecoveryChallenges() async {
    try {
      final raw = await _store.readString(_recoveryChallengesKey);
      if (raw == null || raw.trim().isEmpty) {
        return [];
      }
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(LocalRecoveryChallenge.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<LocalRecoveryChallenge?> getRecoveryChallengeForEmail(
    String email,
  ) async {
    final target = normalizeEmail(email);
    if (target.isEmpty) return null;
    final challenges = await _getRecoveryChallenges();
    for (final challenge in challenges) {
      if (challenge.normalizedEmail == target) {
        return challenge;
      }
    }
    return null;
  }

  Future<void> saveRecoveryChallenge(LocalRecoveryChallenge challenge) async {
    final challenges = await _getRecoveryChallenges();
    final filtered = challenges
        .where((c) => c.accountId != challenge.accountId)
        .toList()
      ..add(challenge);

    try {
      final saved = await _store.writeString(
        _recoveryChallengesKey,
        jsonEncode(filtered.map((c) => c.toJson()).toList()),
      );
      if (!saved) {
        throw const LocalStorageException(
          'Could not persist recovery challenge.',
        );
      }
    } on LocalStorageException {
      rethrow;
    } catch (_) {
      throw const LocalStorageException(
        'Failed to persist recovery challenge.',
      );
    }
  }

  Future<void> clearRecoveryChallenge(String accountId) async {
    final challenges = await _getRecoveryChallenges();
    final filtered =
        challenges.where((c) => c.accountId != accountId).toList();
    try {
      if (filtered.isEmpty) {
        await _store.remove(_recoveryChallengesKey);
      } else {
        await _store.writeString(
          _recoveryChallengesKey,
          jsonEncode(filtered.map((c) => c.toJson()).toList()),
        );
      }
    } catch (_) {
      throw const LocalStorageException(
        'Failed to clear recovery challenge.',
      );
    }
  }

  String _generateSecureToken(int byteLength) {
    final bytes = Uint8List(byteLength);
    for (var i = 0; i < byteLength; i++) {
      bytes[i] = _random.nextInt(256);
    }
    return base64UrlEncode(bytes).replaceAll('=', '');
  }

  static String _normalizeUsername(String raw) {
    final trimmed = raw.trim();
    return trimmed.startsWith('@') ? trimmed.substring(1) : trimmed;
  }
}
