import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ridewise/main.dart';
import 'package:ridewise/models/auth_models.dart';
import 'package:ridewise/models/id_document_type.dart';
import 'package:ridewise/models/local_account.dart';
import 'package:ridewise/models/registration_data.dart';
import 'package:ridewise/screens/account_credentials_screen.dart';
import 'package:ridewise/screens/auth/email_link_verified_screen.dart';
import 'package:ridewise/screens/auth/email_verification_screen.dart';
import 'package:ridewise/screens/auth/sign_in_screen.dart';
import 'package:ridewise/services/account_repository.dart';
import 'package:ridewise/services/auth_service.dart';
import 'package:ridewise/services/local_account_service.dart';
import 'package:ridewise/services/registration_service.dart';
import 'package:ridewise/services/supabase/supabase_account_repository.dart';
import 'package:ridewise/services/supabase/supabase_error_mapper.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('SupabaseAccountRepository.hydrateAccountFromRows', () {
    test('hydrates multi-role Cyclist + Fitter account with documents', () {
      final account = SupabaseAccountRepository.hydrateAccountFromRows(
        profile: {
          'id': 'user-123',
          'first_name': 'ALEX',
          'last_name': 'MORGAN',
          'username': 'alexmorgan',
          'email': 'alex@ridewise.app',
          'mobile_number': '+639171234567',
          'date_of_birth': '1995-05-10',
          'gender': 'Woman',
          'province': 'Metro Manila',
          'province_code': '130000000',
          'city_municipality': 'City of Makati',
          'city_municipality_code': '137602000',
          'barangay': 'San Antonio',
          'barangay_code': '137602023',
          'street_address': 'Unit 2A, 456 Mabini St.',
          'address':
              'Unit 2A, 456 Mabini St., Brgy. San Antonio, City of Makati, Metro Manila',
          'login_count': 4,
          'face_verified_at': '2026-12-01T10:00:00Z',
          'created_at': '2026-11-20T08:00:00Z',
        },
        roleRows: [
          {'role': 'fitter'},
          {'role': 'cyclist'},
        ],
        cyclistRow: {'created_at': '2026-11-20T08:00:00Z'},
        fitterRow: {
          'professional_display_name': 'Alex Fit Studio',
          'shop_or_business_name': 'Velodrome Fit Lab',
          'business_province': 'Metro Manila',
          'business_province_code': '130000000',
          'business_city_municipality': 'City of Makati',
          'business_city_municipality_code': '137602000',
          'business_barangay': 'San Antonio',
          'business_barangay_code': '137602023',
          'business_street_address': 'Unit 4B, 123 Rizal St.',
          'business_address':
              'Unit 4B, 123 Rizal St., Brgy. San Antonio, City of Makati, Metro Manila',
          'years_of_experience': '5 Years',
          'specialization': 'Road & Endurance',
          'professional_submitted': true,
        },
        documentRows: [
          {
            'id': 'doc-1',
            'doc_kind': 'certification',
            'file_name': 'ibfi_level3.pdf',
            'storage_path': 'user-123/certification/ibfi_level3.pdf',
            'mime_type': 'application/pdf',
            'size_bytes': 204800,
            'extension': 'pdf',
          },
          {
            'id': 'doc-2',
            'doc_kind': 'supporting',
            'file_name': 'studio_permit.jpg',
            'storage_path': 'user-123/supporting/studio_permit.jpg',
            'mime_type': 'image/jpeg',
            'size_bytes': 102400,
            'extension': 'jpg',
          },
        ],
        identityVerificationRow: {
          'id_document_type': 'driversLicense',
          'id_card_storage_path': 'user-123/id_card_100.jpg',
          'id_face_storage_path': 'user-123/id_face_100.jpg',
          'live_face_storage_path': 'user-123/live_face_100.jpg',
          'similarity_score': 0.89,
          'liveness_verified': true,
          'verified_at': '2026-12-01T10:00:00Z',
        },
      );

      expect(account.id, 'user-123');
      expect(account.firstName, 'ALEX');
      expect(account.lastName, 'MORGAN');
      expect(account.province, 'Metro Manila');
      expect(account.cityMunicipality, 'City of Makati');
      expect(account.barangay, 'San Antonio');
      expect(account.streetAddress, 'Unit 2A, 456 Mabini St.');
      expect(
        account.address,
        'Unit 2A, 456 Mabini St., Brgy. San Antonio, City of Makati, Metro Manila',
      );
      expect(account.businessStreetAddress, 'Unit 4B, 123 Rizal St.');
      expect(account.businessBarangay, 'San Antonio');
      expect(account.roles, [AccountRole.cyclist, AccountRole.fitter]);
      expect(account.isMultiRole, isTrue);
      expect(account.loginCount, 4);
      expect(account.faceVerifiedAt, isNotNull);
      expect(account.identityVerification, isNotNull);
      expect(
        account.identityVerification!.idDocumentType,
        IdDocumentType.driversLicense,
      );
      expect(
        account.identityVerification!.idCardStoragePath,
        'user-123/id_card_100.jpg',
      );
      expect(
        account.identityVerification!.liveFaceStoragePath,
        'user-123/live_face_100.jpg',
      );
      expect(account.identityVerification!.livenessVerified, isTrue);
      expect(account.cyclistProfile, isNotNull);
      expect(account.bicycleFitterProfile, isNotNull);
      expect(account.professionalDisplayName, 'Alex Fit Studio');
      expect(account.professionalSubmitted, isTrue);
      expect(account.certifications.length, 1);
      expect(account.certifications.first.storagePath,
          'user-123/certification/ibfi_level3.pdf');
      expect(account.supportingDocuments.length, 1);
      expect(account.supportingDocuments.first.name, 'studio_permit.jpg');
    });

    test('hydrates partial ID-only capture before live face verification completes',
        () {
      final account = SupabaseAccountRepository.hydrateAccountFromRows(
        profile: {
          'id': 'user-456',
          'first_name': 'Mia',
          'last_name': 'Reyes',
          'username': 'miareyes',
          'email': 'mia@ridewise.app',
          'mobile_number': '+639179998888',
          'date_of_birth': '1997-02-14',
          'gender': 'Woman',
          'login_count': 0,
          'face_verified_at': null,
          'created_at': '2026-12-01T08:00:00Z',
        },
        roleRows: [
          {'role': 'cyclist'},
        ],
        cyclistRow: {'created_at': '2026-12-01T08:00:00Z'},
        identityVerificationRow: {
          'id_document_type': 'philsys',
          'id_card_storage_path': 'user-456/id_card_200.jpg',
          'id_face_storage_path': 'user-456/id_face_200.jpg',
          'live_face_storage_path': null,
          'similarity_score': null,
          'liveness_verified': false,
          'verified_at': null,
          'id_card_sha256': 'abcd1234',
          'id_card_dhash': '0123456789abcdef',
          'id_face_embedding': [0.5, 0.5, 0.5],
          'live_face_embedding': null,
        },
      );

      expect(account.faceVerifiedAt, isNull);
      expect(account.identityVerification, isNotNull);
      final record = account.identityVerification!;
      expect(record.idDocumentType, IdDocumentType.philsys);
      expect(record.idCardStoragePath, 'user-456/id_card_200.jpg');
      expect(record.liveFaceStoragePath, isNull);
      expect(record.similarityScore, isNull);
      expect(record.verifiedAt, isNull);
      expect(record.isFullyVerified, isFalse);
      expect(record.idCardSha256, 'abcd1234');
      expect(record.idCardDhash, '0123456789abcdef');
      expect(record.idFaceEmbedding, [0.5, 0.5, 0.5]);
      expect(record.liveFaceEmbedding, isNull);
    });
  });

  group('SupabaseErrorMapper', () {
    test('detects email_not_confirmed and otp_expired', () {
      const unconfirmed = AuthException(
        'Email not confirmed',
        code: 'email_not_confirmed',
      );
      expect(SupabaseErrorMapper.isEmailNotConfirmed(unconfirmed), isTrue);

      const expiredOtp = AuthException(
        'Token has expired or is invalid',
        code: 'otp_expired',
      );
      expect(SupabaseErrorMapper.isOtpExpired(expiredOtp), isTrue);
      expect(
        SupabaseErrorMapper.mapAuthExceptionMessage(
          expiredOtp,
          isOtpVerification: true,
        ),
        contains('expired'),
      );
    });

    test('maps Postgres 23505 unique violations to DuplicateAccountException',
        () {
      const usernameDup = PostgrestException(
        message:
            'duplicate key value violates unique constraint "profiles_username_lower_uidx"',
        code: '23505',
      );
      expect(
        SupabaseErrorMapper.mapPostgrestException(usernameDup),
        isA<DuplicateAccountException>(),
      );

      const mobileDup = PostgrestException(
        message:
            'duplicate key value violates unique constraint "profiles_mobile_number_uidx"',
        code: '23505',
      );
      expect(
        SupabaseErrorMapper.mapPostgrestException(mobileDup),
        isA<DuplicateAccountException>(),
      );
    });

    test('maps Postgres 42501 permission denied to actionable AccountRepositoryException',
        () {
      const permissionDenied = PostgrestException(
        message: 'permission denied for table profiles',
        code: '42501',
        hint:
            'Grant the required privileges to the current role with: GRANT SELECT ON public.profiles TO authenticated;',
      );
      final mapped = SupabaseErrorMapper.mapPostgrestException(permissionDenied);
      expect(mapped, isA<AccountRepositoryException>());
      expect(
        (mapped as AccountRepositoryException).message,
        contains('002_grant_table_privileges.sql'),
      );
    });

    test('extracts otp_expired callback error from query or hash fragment', () {
      final uri = Uri.parse(
        'http://localhost:51947/?error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired#error=access_denied&error_code=otp_expired&error_description=Email+link+is+invalid+or+has+expired&sb=',
      );
      final message = SupabaseErrorMapper.extractAuthCallbackErrorMessage(uri);
      expect(message, isNotNull);
      expect(message, contains('invalid or has expired'));

      final cleanUri = Uri.parse('http://localhost:51947/');
      expect(
        SupabaseErrorMapper.extractAuthCallbackErrorMessage(cleanUri),
        isNull,
      );
    });

    test('detects email verification callback URIs and excludes recovery or errors', () {
      expect(
        SupabaseErrorMapper.isEmailVerificationCallback(
          Uri.parse('http://localhost:51947/?code=abc-123'),
        ),
        isTrue,
      );
      expect(
        SupabaseErrorMapper.isEmailVerificationCallback(
          Uri.parse('io.ridewise://login-callback#access_token=tok&type=signup'),
        ),
        isTrue,
      );
      expect(
        SupabaseErrorMapper.isEmailVerificationCallback(
          Uri.parse('http://localhost:51947/email-verified'),
        ),
        isTrue,
      );
      expect(
        SupabaseErrorMapper.isEmailVerificationCallback(
          Uri.parse('io.ridewise://login-callback?type=recovery&code=rec-1'),
        ),
        isFalse,
      );
      expect(
        SupabaseErrorMapper.isEmailVerificationCallback(
          Uri.parse(
            'http://localhost:51947/?error=access_denied&error_code=otp_expired',
          ),
        ),
        isFalse,
      );
      expect(
        SupabaseErrorMapper.isEmailVerificationCallback(
          Uri.parse('http://localhost:51947/'),
        ),
        isFalse,
      );
    });
  });

  group('Email link verification UI flows', () {
    testWidgets(
        'EmailVerificationScreen resends link, shows error if unconfirmed, and auto-advances on deep-link session',
        (WidgetTester tester) async {
      var resendCalls = 0;
      var confirmed = false;
      LocalAccount? verified;
      final controller = StreamController<LocalAccount>();
      addTearDown(controller.close);

      final sampleAccount = LocalAccount(
        id: 'u1',
        roles: const [AccountRole.cyclist],
        firstName: 'Alex',
        lastName: 'Morgan',
        username: 'alex',
        email: 'alex@ridewise.app',
        mobileNumber: '+639171234567',
        dateOfBirth: DateTime(1995, 5, 10),
        gender: 'Woman',
        createdAt: DateTime(2026, 12, 1),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: EmailVerificationScreen(
            email: 'alex@ridewise.app',
            onSessionStream: controller.stream,
            onCheckConfirmation: () async {
              if (!confirmed) {
                return AuthResult.failure(
                  'Your email is not confirmed yet. Tap the confirmation link in your inbox first.',
                );
              }
              return AuthResult.authenticated(
                account: sampleAccount,
                session: AuthSession(
                  sessionId: 'sess',
                  accountId: 'u1',
                  roles: const [AccountRole.cyclist],
                  tokenVersion: 1,
                  rememberMe: true,
                  createdAt: DateTime(2026, 12, 1),
                  expiresAt: DateTime(2026, 12, 8),
                ),
              );
            },
            onResendLink: () async {
              resendCalls++;
            },
            onVerified: (acc) => verified = acc,
          ),
        ),
      );

      // Checking before confirming shows friendly error banner
      await tester.tap(find.byKey(const Key('email_verification_submit_button')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const Key('email_verification_error_banner')),
        findsOneWidget,
      );
      expect(verified, isNull);

      // Resending shows confirmation banner
      await tester.tap(find.byKey(const Key('email_verification_resend_button')));
      await tester.pumpAndSettle();
      expect(resendCalls, 1);
      expect(
        find.byKey(const Key('email_verification_status_banner')),
        findsOneWidget,
      );

      // Deep link arrives via stream -> advances automatically
      confirmed = true;
      controller.add(sampleAccount);
      await tester.pumpAndSettle();
      expect(verified?.id, 'u1');
    });

    testWidgets(
        'AccountCredentialsScreen routes to onEmailVerificationRequired when confirmation is needed',
        (WidgetTester tester) async {
      final registrationData = RegistrationData()
        ..setRole(AccountRole.fitter)
        ..updatePersonalInfo(
          firstName: 'Sam',
          lastName: 'Reyes',
          username: 'samfit',
          email: 'sam@ridewise.app',
          mobileNumber: '09171234567',
          dateOfBirth: DateTime(1992, 4, 15),
          gender: 'Man',
          address: '45 Bonifacio St., Taguig',
        )
        ..updateCredentials(
          password: 'StrongPassword1!',
          confirmPassword: 'StrongPassword1!',
          acceptedTerms: true,
        );

      RegistrationSubmissionResult? pendingResult;
      LocalAccount? directAccount;

      await tester.pumpWidget(
        MaterialApp(
          home: AccountCredentialsScreen(
            registrationData: registrationData,
            registrationService: _FakePendingRegistrationService(),
            onEmailVerificationRequired: (res) => pendingResult = res,
            onRegistrationSuccess: (acc) => directAccount = acc,
          ),
        ),
      );

      await tester.tap(find.text('Create Account'));
      await tester.pumpAndSettle();

      expect(pendingResult, isNotNull);
      expect(pendingResult!.requiresEmailVerification, isTrue);
      expect(pendingResult!.pendingEmail, 'sam@ridewise.app');
      expect(directAccount, isNull);
    });

    testWidgets(
        'SignInScreen lets unconfirmed user complete email link confirmation and sign in',
        (WidgetTester tester) async {
      final fakeAuth = _FakeUnconfirmedAuthService();
      LocalAccount? signedInAccount;

      await tester.pumpWidget(
        MaterialApp(
          home: SignInScreen(
            authService: fakeAuth,
            onAuthenticated: (acc) => signedInAccount = acc,
          ),
        ),
      );

      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('sign_in_email_field')),
          matching: find.byType(TextField),
        ),
        'unconfirmed@ridewise.app',
      );
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('sign_in_password_field')),
          matching: find.byType(TextField),
        ),
        'StrongPassword1!',
      );
      await tester.tap(find.byKey(const Key('sign_in_submit_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sign_in_verify_email_button')), findsOneWidget);
      await tester.tap(find.byKey(const Key('sign_in_verify_email_button')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('email_verification_link_card')), findsOneWidget);
      await tester.tap(find.byKey(const Key('email_verification_submit_button')));
      await tester.pumpAndSettle();

      expect(signedInAccount?.email, 'unconfirmed@ridewise.app');
    });

    testWidgets(
        'EmailLinkVerifiedScreen shows verified status, go-back-to-app prompt, and triggers onContinue',
        (WidgetTester tester) async {
      var continued = false;

      await tester.pumpWidget(
        MaterialApp(
          home: EmailLinkVerifiedScreen(
            email: 'alex@ridewise.app',
            onContinue: () => continued = true,
          ),
        ),
      );

      expect(find.byKey(const Key('email_link_verified_badge')), findsOneWidget);
      expect(find.text('Your email has been verified!'), findsOneWidget);
      expect(find.text('Go back to the app'), findsOneWidget);
      expect(find.textContaining('alex@ridewise.app'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('email_link_verified_continue_button')),
      );
      await tester.pumpAndSettle();

      expect(continued, isTrue);
    });

    testWidgets(
        'RideWiseApp shows EmailLinkVerifiedScreen when launched directly from a verification callback link',
        (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final localService = LocalAccountService();

      await tester.pumpWidget(
        RideWiseApp(
          localAccountService: localService,
          initialUri: Uri.parse('http://localhost:51947/?code=verify-123'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your email has been verified!'), findsOneWidget);
      expect(find.text('Go back to the app'), findsOneWidget);

      await tester.tap(
        find.byKey(const Key('email_link_verified_continue_button')),
      );
      await tester.pumpAndSettle();

      expect(find.text('Your email has been verified!'), findsNothing);
    });
  });
}

class _FakePendingRegistrationService implements RegistrationService {
  @override
  Future<void> resendSignUpConfirmation({required String email}) async {}

  @override
  Stream<LocalAccount> watchEmailConfirmation({required String email}) =>
      const Stream.empty();

  @override
  Future<RegistrationSubmissionResult> submitRegistration(
    RegistrationData data,
  ) async {
    return RegistrationSubmissionResult(
      account: LocalAccount(
        id: 'pending-1',
        roles: data.roles,
        firstName: data.firstName,
        lastName: data.lastName,
        username: data.username,
        email: data.email,
        mobileNumber: data.mobileNumber,
        dateOfBirth: data.dateOfBirth!,
        gender: data.gender!,
        createdAt: DateTime(2026, 12, 1),
      ),
      isLocalOnly: false,
      requiresEmailVerification: true,
      pendingEmail: data.email.trim(),
    );
  }

  @override
  Future<AuthResult> completeEmailConfirmation({
    required String email,
    String? password,
  }) async {
    return AuthResult.failure('Unused');
  }
}

class _FakeUnconfirmedAuthService implements AuthService {
  @override
  Future<void> dispose() async {}

  @override
  Future<AuthSession?> getActiveSession() async => null;

  @override
  Future<bool> hasRegisteredAccounts() async => true;

  @override
  Stream<bool> get onPasswordRecoveryReady => const Stream.empty();

  @override
  Future<bool> hasActivePasswordRecoverySession() async => false;

  @override
  Future<void> resendEmailConfirmation({required String email}) async {}

  @override
  Stream<LocalAccount> watchEmailConfirmation({required String email}) =>
      const Stream.empty();

  @override
  Future<PasswordResetResult> resetPassword({
    required String email,
    required String newPassword,
    required String confirmPassword,
  }) async =>
      PasswordResetResult.failure('Unused');

  @override
  Future<LocalAccount?> restoreAuthenticatedAccount() async => null;

  @override
  Future<AuthResult> signIn({
    required String email,
    required String password,
    bool rememberMe = false,
  }) async {
    return AuthResult.emailVerificationRequired(email: email);
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<PasswordRecoveryChallengeResult> startLocalPasswordRecovery({
    required String email,
  }) async =>
      PasswordRecoveryChallengeResult.failure('Unused');

  @override
  Future<AuthResult> completeEmailConfirmation({
    required String email,
    String? password,
    bool rememberMe = true,
  }) async {
    final account = LocalAccount(
      id: 'verified-1',
      roles: const [AccountRole.cyclist],
      firstName: 'Unconfirmed',
      lastName: 'Rider',
      username: 'unconfirmed',
      email: email,
      mobileNumber: '+639171234567',
      dateOfBirth: DateTime(1995, 5, 10),
      gender: 'Woman',
      createdAt: DateTime(2026, 12, 1),
    );
    return AuthResult.authenticated(
      account: account,
      session: AuthSession(
        sessionId: 'sess-1',
        accountId: account.id,
        roles: account.roles,
        tokenVersion: 1,
        rememberMe: rememberMe,
        createdAt: DateTime(2026, 12, 1),
        expiresAt: DateTime(2026, 12, 8),
      ),
    );
  }

  @override
  Future<RecoveryVerificationResult> verifyRecoveryCode({
    required String email,
    required String code,
  }) async =>
      RecoveryVerificationResult.failure('Unused');
}
