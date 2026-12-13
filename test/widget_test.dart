import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:image/image.dart' as img;
import 'package:ridewise/main.dart';
import 'package:ridewise/models/auth_models.dart';
import 'package:ridewise/models/extracted_id_data.dart';
import 'package:ridewise/models/face_verification_models.dart';
import 'package:ridewise/models/id_document_type.dart';
import 'package:ridewise/models/local_account.dart';
import 'package:ridewise/models/professional_document.dart';
import 'package:ridewise/models/registration_data.dart';
import 'package:ridewise/screens/account_credentials_screen.dart';
import 'package:ridewise/screens/auth/forgot_password_screen.dart';
import 'package:ridewise/screens/auth/sign_in_screen.dart';
import 'package:ridewise/screens/choose_account_screen.dart';
import 'package:ridewise/screens/home/landing_screen.dart';
import 'package:ridewise/screens/onboarding/face_verification_screen.dart';
import 'package:ridewise/screens/onboarding/id_selection_screen.dart';
import 'package:ridewise/screens/onboarding/next_onboarding_screen.dart';
import 'package:ridewise/screens/onboarding/professional_details_screen.dart';
import 'package:ridewise/screens/onboarding/professional_registration_screen.dart';
import 'package:ridewise/screens/onboarding/professional_submission_success_screen.dart';
import 'package:ridewise/screens/onboarding/registration_success_screen.dart';
import 'package:ridewise/screens/personal_info_screen.dart';
import 'package:ridewise/screens/welcome_screen.dart';
import 'package:ridewise/services/account_repository.dart';
import 'package:ridewise/services/auth_service.dart';
import 'package:ridewise/services/face_verification_service.dart';
import 'package:ridewise/services/local_account_service.dart';
import 'package:ridewise/services/ocr_service.dart';
import 'package:ridewise/services/password_hasher.dart';
import 'package:ridewise/services/professional_document_picker_service.dart';
import 'package:ridewise/services/registration_service.dart';
import 'package:ridewise/utils/philippine_phone_utils.dart';
import 'package:ridewise/widgets/cyclist_illustration.dart';
import 'package:ridewise/widgets/fitter_illustration.dart';

RegistrationData _buildValidRegistrationData({
  AccountRole role = AccountRole.cyclist,
  String username = 'alexrides',
  String email = 'alex.morgan@example.com',
  String mobileNumber = '0917 123 4567',
  String address = '123 Rizal St., Makati City',
}) {
  return RegistrationData()
    ..setRole(role)
    ..updatePersonalInfo(
      firstName: 'Alex',
      lastName: 'Morgan',
      username: username,
      email: email,
      mobileNumber: mobileNumber,
      dateOfBirth: DateTime(1995, 5, 10),
      gender: 'Woman',
      address: address,
    )
    ..updateCredentials(
      password: 'RiderPass12!',
      confirmPassword: 'RiderPass12!',
      acceptedTerms: true,
    );
}

void main() {
  testWidgets('Welcome screen renders and Sign In navigates to SignInScreen',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    await tester.pumpWidget(
      RideWiseApp(
        localAccountService: LocalAccountService(store: store),
      ),
    );

    expect(find.textContaining('Find the Right Bike.'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(find.text('Already Have an Account? Sign In'), findsOneWidget);

    await tester.tap(find.text('Already Have an Account? Sign In'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('WELCOME BACK'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });

  testWidgets(
      'WelcomeScreen carousel displays all 3 slides via swipe, indicator tap, and auto-advance',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: WelcomeScreen(
          autoAdvanceDuration: Duration(seconds: 2),
        ),
      ),
    );

    // Slide 1
    expect(find.text('Find the Right Bike.\nRide with Comfort.'), findsOneWidget);
    expect(find.text('BODY FIT'), findsOneWidget);
    expect(find.text('FRAME MATCH'), findsOneWidget);
    expect(find.text('RIDE COMFORT'), findsOneWidget);

    // Auto-advance to Slide 2 after 2 seconds
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('Connect with Verified Fitters'), findsOneWidget);
    expect(find.text('POSTURE'), findsOneWidget);
    expect(find.text('SADDLE FIT'), findsOneWidget);
    expect(find.text('COCKPIT'), findsOneWidget);

    // Swipe to Slide 3
    await tester.drag(
      find.byKey(const Key('welcome_carousel_page_view')),
      const Offset(-400, 0),
    );
    await tester.pumpAndSettle();
    expect(find.text('A Cycling Community You Can Trust'), findsOneWidget);
    expect(find.text('VERIFIED RIDERS'), findsOneWidget);
    expect(find.text('TRUSTED FITTERS'), findsOneWidget);
    expect(find.text('SAFE CONNECTIONS'), findsOneWidget);

    // Tap first indicator dot to return to Slide 1
    await tester.tap(find.byKey(const Key('welcome_indicator_0')));
    await tester.pumpAndSettle();
    expect(find.text('Find the Right Bike.\nRide with Comfort.'), findsOneWidget);
  });

  testWidgets('WelcomeScreen carousel adapts to small screens without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: WelcomeScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Find the Right Bike.\nRide with Comfort.'), findsOneWidget);
    expect(find.text('Get Started'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Account selection gates Continue and preserves choice',
      (WidgetTester tester) async {
    final registrationData = RegistrationData();
    var continued = false;

    await tester.pumpWidget(
      MaterialApp(
        home: ChooseAccountScreen(
          registrationData: registrationData,
          onContinue: () => continued = true,
        ),
      ),
    );

    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(continued, isFalse);

    await tester.ensureVisible(find.text("I'm a Bicycle Fitter"));
    await tester.tap(find.text("I'm a Bicycle Fitter"));
    await tester.pumpAndSettle();
    expect(registrationData.role, AccountRole.fitter);

    await tester.tap(find.text('Continue'));
    await tester.pump();
    expect(continued, isTrue);
  });

  testWidgets(
      'Personal info validates required fields and Scan ID is visual-only',
      (WidgetTester tester) async {
    final registrationData = RegistrationData();
    var continued = false;

    await tester.pumpWidget(
      MaterialApp(
        home: PersonalInfoScreen(
          registrationData: registrationData,
          onContinue: () => continued = true,
        ),
      ),
    );

    await tester.tap(find.text('Scan ID to Autofill Information'));
    await tester.pump();
    expect(registrationData.firstName, isEmpty);

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(continued, isFalse);
    expect(find.text('First name is required'), findsOneWidget);
    expect(find.text('Last name is required'), findsOneWidget);
    expect(find.text('Username is required'), findsOneWidget);
    expect(find.text('Email address is required'), findsOneWidget);
    expect(find.text('Mobile number is required'), findsOneWidget);
    expect(find.text('Date of birth is required'), findsOneWidget);
    expect(find.text('Please select a gender'), findsOneWidget);
    expect(find.text('Address is required'), findsOneWidget);
  });

  test('LocalAccountService persists without password and rejects duplicates',
      () async {
    final store = InMemoryLocalAccountStore();
    final service = LocalAccountService(store: store);

    final cyclistData = _buildValidRegistrationData(
      role: AccountRole.cyclist,
      username: 'AlexRides',
      email: 'Alex@RideWise.com',
    );
    final saved = await service.registerAccount(cyclistData);

    expect(saved.accountType, AccountRole.cyclist);
    expect(saved.firstName, 'ALEX');
    expect(saved.lastName, 'MORGAN');
    expect(saved.address, '123 Rizal St., Makati City');
    expect(saved.username, 'AlexRides');
    expect(saved.email, 'Alex@RideWise.com');

    // Verify password is never stored in persisted JSON
    final serializedAll = store.rawEntries.values.join(' ');
    expect(serializedAll.contains('RiderPass12!'), isFalse);

    // Verify data persists across a fresh LocalAccountService instance
    final reloadedService = LocalAccountService(store: store);
    final current = await reloadedService.getCurrentAccount();
    expect(current, isNotNull);
    expect(current!.username, 'AlexRides');

    // Reject case-insensitive duplicate username
    expect(
      () => service.registerAccount(
        _buildValidRegistrationData(
          username: 'alexrides',
          email: 'other@ridewise.com',
          mobileNumber: '0918 222 3333',
        ),
      ),
      throwsA(isA<DuplicateAccountException>()),
    );

    // Reject case-insensitive duplicate email
    expect(
      () => service.registerAccount(
        _buildValidRegistrationData(
          username: 'new_rider',
          email: 'ALEX@ridewise.com',
          mobileNumber: '0918 222 4444',
        ),
      ),
      throwsA(isA<DuplicateAccountException>()),
    );

    // Reject duplicate mobile number
    expect(
      () => service.registerAccount(
        _buildValidRegistrationData(
          username: 'another_rider',
          email: 'another@ridewise.com',
          mobileNumber: '09171234567',
        ),
      ),
      throwsA(isA<DuplicateAccountException>()),
    );
  });

  testWidgets(
      'RegistrationSuccessScreen shows dynamic Cyclist vs Fitter illustration',
      (WidgetTester tester) async {
    final cyclistAccount = LocalAccount(
      id: '1',
      accountType: AccountRole.cyclist,
      firstName: 'Alex',
      lastName: 'Morgan',
      username: 'alex',
      email: 'alex@example.com',
      mobileNumber: '09171234567',
      dateOfBirth: DateTime(1995, 5, 10),
      gender: 'Woman',
      createdAt: DateTime(2026, 1, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RegistrationSuccessScreen(
          account: cyclistAccount,
          onContinue: () {},
        ),
      ),
    );
    expect(find.byType(CyclistIllustration), findsOneWidget);
    expect(find.byType(FitterIllustration), findsNothing);
    expect(find.text("You're Ready to Explore!"), findsOneWidget);

    final fitterAccount = LocalAccount(
      id: '2',
      accountType: AccountRole.fitter,
      firstName: 'Sam',
      lastName: 'Lee',
      username: 'samfit',
      email: 'sam@example.com',
      mobileNumber: '09185550199',
      dateOfBirth: DateTime(1990, 3, 20),
      gender: 'Man',
      createdAt: DateTime(2026, 1, 1),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: RegistrationSuccessScreen(
          account: fitterAccount,
          onContinue: () {},
        ),
      ),
    );
    expect(find.byType(FitterIllustration), findsOneWidget);
    expect(find.byType(CyclistIllustration), findsNothing);
    expect(find.text("You're Ready to Explore!"), findsOneWidget);
  });

  testWidgets(
      'Extended flow: Create Account -> Success -> Face Verification -> Skip -> Next Onboarding',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final localAccountService = LocalAccountService(store: store);
    final registrationService =
        LocalRegistrationService(localAccountService: localAccountService);
    final registrationData = _buildValidRegistrationData(
      role: AccountRole.fitter,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => AccountCredentialsScreen(
            registrationData: registrationData,
            registrationService: registrationService,
            onRegistrationSuccess: (account) {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => RegistrationSuccessScreen(
                    account: account,
                    onContinue: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => FaceVerificationScreen(
                            account: account,
                            onSkip: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => NextOnboardingScreen(
                                    account: account,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    // Create Account saves locally and navigates to Registration Success
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    expect(find.text("You're Ready to Explore!"), findsOneWidget);
    expect(find.byType(FitterIllustration), findsOneWidget);

    // Continue goes to Face Verification
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Verify Your Identity'), findsOneWidget);

    // Start Face Verification does nothing
    await tester.tap(find.text('Start Face Verification'));
    await tester.pumpAndSettle();
    expect(find.text('Verify Your Identity'), findsOneWidget);

    // Skip for Now goes directly to Next Onboarding Screen (Fitter role content)
    await tester.tap(find.text('Skip for Now'));
    await tester.pumpAndSettle();
    expect(find.text('Share expertise. Elevate rides.'), findsOneWidget);
    expect(find.text('Practice profile'), findsOneWidget);
    expect(find.text('Credentials & review'), findsOneWidget);
    expect(find.text('Cyclist connections'), findsOneWidget);
  });

  testWidgets(
      'SignInScreen handles inputs, visibility toggle, Remember Me, and Forgot password',
      (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SignInScreen(),
      ),
    );

    expect(find.text('WELCOME BACK'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
    expect(
      find.text('Pick up where you left off with your rides and bike fits.'),
      findsOneWidget,
    );
    expect(find.text('Remember me'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.text('Sign In'), findsOneWidget);
    expect(find.text('Create a RideWise Account'), findsOneWidget);
    expect(find.textContaining('Terms of Service'), findsOneWidget);

    // Email input with email keyboard type
    final emailTextField = tester.widget<TextField>(
      find.descendant(
        of: find.byKey(const Key('sign_in_email_field')),
        matching: find.byType(TextField),
      ),
    );
    expect(emailTextField.keyboardType, TextInputType.emailAddress);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_email_field')),
        matching: find.byType(TextField),
      ),
      'rider@ridewise.app',
    );
    expect(find.text('rider@ridewise.app'), findsOneWidget);

    // Password input & visibility toggle
    final passwordFinder = find.descendant(
      of: find.byKey(const Key('sign_in_password_field')),
      matching: find.byType(TextField),
    );
    await tester.enterText(passwordFinder, 'SecretPass123!');
    expect(tester.widget<TextField>(passwordFinder).obscureText, isTrue);

    await tester.tap(find.byKey(const Key('sign_in_password_visibility_toggle')));
    await tester.pump();
    expect(tester.widget<TextField>(passwordFinder).obscureText, isFalse);

    await tester.tap(find.byKey(const Key('sign_in_password_visibility_toggle')));
    await tester.pump();
    expect(tester.widget<TextField>(passwordFinder).obscureText, isTrue);

    // Remember me toggle (check and uncheck)
    final rememberCheckIcon = find.descendant(
      of: find.byKey(const Key('sign_in_remember_me')),
      matching: find.byIcon(Icons.check_rounded),
    );
    final rememberSemantics =
        find.byKey(const Key('sign_in_remember_me_semantics'));

    expect(rememberCheckIcon, findsNothing);
    expect(
      tester.widget<Semantics>(rememberSemantics).properties.checked,
      isFalse,
    );

    await tester.tap(find.byKey(const Key('sign_in_remember_me')));
    await tester.pumpAndSettle();
    expect(rememberCheckIcon, findsOneWidget);
    expect(
      tester.widget<Semantics>(rememberSemantics).properties.checked,
      isTrue,
    );

    await tester.tap(find.byKey(const Key('sign_in_remember_me')));
    await tester.pumpAndSettle();
    expect(rememberCheckIcon, findsNothing);
    expect(
      tester.widget<Semantics>(rememberSemantics).properties.checked,
      isFalse,
    );

    // Forgot password navigates to ForgotPasswordScreen
    await tester.tap(find.text('Forgot password?'));
    await tester.pumpAndSettle();
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
  });

  testWidgets(
      'SignInScreen navigation: validates empty fields, Sign In -> LandingScreen, Create Account -> ChooseAccountScreen, Log out -> SignInScreen, Close -> WelcomeScreen',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final accountService = LocalAccountService(store: store);
    await tester.pumpWidget(
      RideWiseApp(
        localAccountService: accountService,
      ),
    );

    // Welcome -> Sign In
    await tester.tap(find.text('Already Have an Account? Sign In'));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    // Empty fields trigger validation and block navigation
    await tester.tap(find.byKey(const Key('sign_in_submit_button')));
    await tester.pumpAndSettle();
    expect(find.text('Email address is required'), findsOneWidget);
    expect(find.text('Password is required'), findsOneWidget);
    expect(find.byType(LandingScreen), findsNothing);

    // Close (X) -> Welcome
    await tester.tap(find.byKey(const Key('sign_in_close_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.textContaining('Find the Right Bike.'), findsOneWidget);

    // Welcome -> Sign In -> Create a RideWise Account -> ChooseAccountScreen
    await tester.tap(find.text('Already Have an Account? Sign In'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sign_in_create_account_button')));
    await tester.pumpAndSettle();
    expect(find.byType(ChooseAccountScreen), findsOneWidget);
    expect(find.text("I'm a Cyclist"), findsOneWidget);
    expect(find.text("I'm a Bicycle Fitter"), findsOneWidget);

    // Register an account locally (cleared session so user signs in)
    await accountService.registerAccount(_buildValidRegistrationData());
    await accountService.clearSession();

    // Back from ChooseAccountScreen -> SignInScreen -> Sign In -> LandingScreen
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_email_field')),
        matching: find.byType(TextField),
      ),
      'alex.morgan@example.com',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_password_field')),
        matching: find.byType(TextField),
      ),
      'RiderPass12!',
    );
    await tester.tap(find.byKey(const Key('sign_in_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('YOUR NEXT CHAPTER'), findsOneWidget);
    expect(find.byKey(const Key('landing_dashboard_role_tag')), findsNothing);
    expect(find.text('CYCLIST'), findsNothing);
    expect(find.text('CYCLIST READY'), findsNothing);
    expect(find.byKey(const Key('landing_logout_button')), findsOneWidget);

    // Log out from LandingScreen -> returns to SignInScreen
    await tester.tap(find.byKey(const Key('landing_logout_button')));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);

    // Close (X) from root SignInScreen -> returns to WelcomeScreen
    await tester.tap(find.byKey(const Key('sign_in_close_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsNothing);
    expect(find.textContaining('Find the Right Bike.'), findsOneWidget);
  });

  testWidgets('SignInScreen adapts to small screens and keyboard insets without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: SignInScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.byType(SignInScreen), findsOneWidget);
  });

  testWidgets('LandingScreen mobile layout supports selection, skip, continue, and drawer',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(412, 915);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: LandingScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('ACCOUNT READY'), findsNothing);
    expect(find.byKey(const Key('landing_dashboard_role_tag')), findsNothing);
    expect(find.text('Create or build a bike'), findsOneWidget);
    expect(find.text('Discover communities'), findsOneWidget);
    expect(find.text('Find a professional fitter'), findsOneWidget);
    expect(find.text('Choose an option →'), findsOneWidget);

    // Select first option card
    await tester.tap(find.text('Create or build a bike'));
    await tester.pumpAndSettle();
    expect(find.text('Start building →'), findsOneWidget);

    // Continue triggers snackbar
    await tester.tap(find.text('Start building →'));
    await tester.pumpAndSettle();
    expect(find.text('Proceeding to: Create or build a bike'), findsOneWidget);

    // Skip triggers snackbar
    await tester.tap(find.text('Skip for now'));
    await tester.pumpAndSettle();
    expect(find.text('Skipped onboarding preferences'), findsOneWidget);

    // Open mobile drawer and verify sidebar content
    await tester.tap(find.byTooltip('Open Menu'));
    await tester.pumpAndSettle();
    expect(find.text('Discover Community'), findsOneWidget);
    expect(find.text('Start a Community'), findsOneWidget);
    expect(find.text('RIDE TOGETHER'), findsOneWidget);
  });

  testWidgets('LandingScreen desktop layout renders inline sidebar without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      const MaterialApp(
        home: LandingScreen(),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('Discover Community'), findsOneWidget);
    expect(find.text('ACCOUNT READY'), findsNothing);
    expect(find.byKey(const Key('landing_dashboard_role_tag')), findsNothing);
    expect(find.text('Log out'), findsOneWidget);
    expect(find.text('Create or build a bike'), findsOneWidget);
    expect(find.text('Discover communities'), findsOneWidget);
    expect(find.text('Find a professional fitter'), findsOneWidget);
  });

  testWidgets('LandingScreen header logout button fits narrow 320px screens without overflow',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var loggedOut = false;
    await tester.pumpWidget(
      MaterialApp(
        home: LandingScreen(
          onLogout: () => loggedOut = true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('landing_logout_button')));
    await tester.pump();
    expect(loggedOut, isTrue);
  });

  test('RegistrationData defines exact 20 years and 3 specialization options', () {
    expect(RegistrationData.yearsOfExperienceOptions.length, 20);
    expect(RegistrationData.yearsOfExperienceOptions.first, '1 Year');
    expect(RegistrationData.yearsOfExperienceOptions[1], '2 Years');
    expect(RegistrationData.yearsOfExperienceOptions.last, '20+ Years');
    expect(
      RegistrationData.specializationOptions,
      const [
        'Road & Endurance',
        'Triathlon & Time Trial (Aero)',
        'Off-Road (MTB, Gravel, Cyclocross)',
      ],
    );
  });

  testWidgets(
      'Bicycle Fitter flow: FaceVerification Skip -> ProfessionalRegistration -> ProfessionalDetails -> SubmissionSuccess -> NextOnboardingScreen',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final localAccountService = LocalAccountService(store: store);
    final registrationData = _buildValidRegistrationData(
      role: AccountRole.fitter,
      username: 'cadencefit',
      email: 'fitter@cadence.com',
    );
    final account = await localAccountService.registerAccount(registrationData);
    final fakePicker = _FakeProfessionalDocumentPicker(
      certResults: [
        const DocumentPickResult(
          documents: [
            ProfessionalDocument(
              name: 'BikeFit certification.pdf',
              path: '/tmp/BikeFit certification.pdf',
              sizeBytes: 1887436,
              extension: 'pdf',
            ),
          ],
        ),
      ],
      supportingResults: [
        const DocumentPickResult(
          documents: [
            ProfessionalDocument(
              name: 'BusinessPermit.pdf',
              path: '/tmp/BusinessPermit.pdf',
              sizeBytes: 512000,
              extension: 'pdf',
            ),
            ProfessionalDocument(
              name: 'WorkshopPhoto.jpg',
              path: '/tmp/WorkshopPhoto.jpg',
              sizeBytes: 245760,
              extension: 'jpg',
            ),
          ],
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => FaceVerificationScreen(
            account: account,
            onSkip: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => ProfessionalRegistrationScreen(
                    registrationData: registrationData,
                    onSkip: () {},
                    onContinue: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => ProfessionalDetailsScreen(
                            account: account,
                            registrationData: registrationData,
                            localAccountService: localAccountService,
                            documentPicker: fakePicker,
                            onSubmitSuccess: (updatedAccount) {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) =>
                                      ProfessionalSubmissionSuccessScreen(
                                    account: updatedAccount,
                                    onExploreApp: () {
                                      Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                          builder: (_) => NextOnboardingScreen(
                                            account: updatedAccount,
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );

    // Start Face Verification remains non-functional
    await tester.tap(find.text('Start Face Verification'));
    await tester.pumpAndSettle();
    expect(find.text('Verify Your Identity'), findsOneWidget);

    // Skip on Face Verification opens Professional Registration (1 of 2)
    await tester.tap(find.text('Skip for Now'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfessionalRegistrationScreen), findsOneWidget);
    expect(find.text('PROFESSIONAL / 1 OF 2'), findsOneWidget);
    expect(find.text('Your expertise.\nTheir better ride.'), findsOneWidget);

    // Validates required fields before continuing
    await tester.tap(find.byKey(const Key('pro_registration_continue_button')));
    await tester.pumpAndSettle();
    expect(find.text('Professional display name is required'), findsOneWidget);
    expect(find.text('Shop or business name is required'), findsOneWidget);
    expect(find.text('Business address is required'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('pro_display_name_field')),
      'Alex Morgan · Bicycle Fitter',
    );
    await tester.enterText(
      find.byKey(const Key('pro_shop_name_field')),
      'Cadence Fit Studio',
    );
    await tester.enterText(
      find.byKey(const Key('pro_business_address_field')),
      '1840 Market Street, San Francisco, CA',
    );

    await tester.tap(find.byKey(const Key('pro_registration_continue_button')));
    await tester.pumpAndSettle();

    // Professional Details (2 of 2) with NO Skip button
    expect(find.byType(ProfessionalDetailsScreen), findsOneWidget);
    expect(find.text('PROFESSIONAL / 2 OF 2'), findsOneWidget);
    expect(find.text('Built on experience'), findsOneWidget);
    expect(find.textContaining('Skip'), findsNothing);

    // Select Years of experience
    await tester.tap(find.byKey(const Key('pro_years_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 Years').last);
    await tester.pumpAndSettle();

    // Select Specialization
    await tester.tap(find.byKey(const Key('pro_specialization_dropdown')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Road & Endurance').last);
    await tester.pumpAndSettle();

    // Upload PDF certification
    await tester.ensureVisible(
      find.byKey(const Key('pro_upload_certification_card')),
    );
    await tester.tap(find.byKey(const Key('pro_upload_certification_card')));
    await tester.pumpAndSettle();
    expect(find.text('BikeFit certification.pdf'), findsOneWidget);
    expect(find.textContaining('Ready to submit'), findsOneWidget);

    // Upload supporting documents (PDF + image)
    await tester.ensureVisible(
      find.byKey(const Key('pro_upload_supporting_card')),
    );
    await tester.tap(find.byKey(const Key('pro_upload_supporting_card')));
    await tester.pumpAndSettle();
    expect(find.text('BusinessPermit.pdf'), findsOneWidget);
    expect(find.text('WorkshopPhoto.jpg'), findsOneWidget);

    // Remove one supporting document and verify certification remains preserved
    await tester.ensureVisible(
      find.byKey(const Key('pro_remove_supporting_1')),
    );
    await tester.tap(find.byKey(const Key('pro_remove_supporting_1')));
    await tester.pumpAndSettle();
    expect(find.text('WorkshopPhoto.jpg'), findsNothing);
    expect(find.text('BusinessPermit.pdf'), findsOneWidget);
    expect(find.text('BikeFit certification.pdf'), findsOneWidget);

    // Submit for Review -> Submission Success
    await tester.tap(find.byKey(const Key('pro_submit_for_review_button')));
    await tester.pumpAndSettle();
    expect(find.byType(ProfessionalSubmissionSuccessScreen), findsOneWidget);
    expect(find.text("You're Ready to Explore!"), findsOneWidget);
    expect(find.text('Personal identity'), findsOneWidget);
    expect(find.text('Not Verified'), findsOneWidget);
    expect(find.text('Professional credentials'), findsOneWidget);
    expect(find.text('Pending'), findsOneWidget);
    expect(
      find.text('Professional credentials are under review.'),
      findsOneWidget,
    );

    // Verify local persistence preserved professional data
    final persisted = await localAccountService.getCurrentAccount();
    expect(persisted, isNotNull);
    expect(persisted!.professionalSubmitted, isTrue);
    expect(persisted.yearsOfExperience, '5 Years');
    expect(persisted.specialization, 'Road & Endurance');
    expect(persisted.certifications.single.name, 'BikeFit certification.pdf');
    expect(persisted.supportingDocuments.single.name, 'BusinessPermit.pdf');

    // Explore the App -> Existing final onboarding page (Fitter content)
    await tester.tap(find.byKey(const Key('pro_explore_app_button')));
    await tester.pumpAndSettle();
    expect(find.byType(NextOnboardingScreen), findsOneWidget);
    expect(find.text('Share expertise. Elevate rides.'), findsOneWidget);

    // Continue to the App -> LandingScreen
    await tester.tap(find.text('Continue to the App'));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('YOUR NEXT CHAPTER'), findsOneWidget);
  });

  testWidgets(
      'Cyclist flow skips Face Verification directly to NextOnboardingScreen and continues to LandingScreen',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final localAccountService = LocalAccountService(store: store);
    final registrationService =
        LocalRegistrationService(localAccountService: localAccountService);

    await tester.pumpWidget(
      RideWiseApp(
        localAccountService: localAccountService,
        registrationService: registrationService,
      ),
    );

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text("I'm a Cyclist"));
    await tester.tap(find.text("I'm a Cyclist"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Fill personal info
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Taylor');
    await tester.enterText(textFields.at(1), 'Swift');
    await tester.enterText(textFields.at(2), 'taylortracks');
    await tester.enterText(textFields.at(3), 'taylor@ridewise.app');
    await tester.enterText(textFields.at(4), '09175550101');
    await tester.tap(textFields.at(5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Gender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Woman').last);
    await tester.pumpAndSettle();
    final cyclistAddressField =
        find.byKey(const Key('personal_info_address_field'));
    await tester.ensureVisible(cyclistAddressField);
    await tester.enterText(
      find.descendant(
        of: cyclistAddressField,
        matching: find.byType(TextField),
      ),
      '123 Rizal St., Makati City',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Credentials
    final credFields = find.byType(TextField);
    await tester.enterText(credFields.at(0), 'RiderPass12!');
    await tester.enterText(credFields.at(1), 'RiderPass12!');
    await tester.tap(find.byKey(const Key('credentials_terms_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    // Registration Success -> Face Verification
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.byType(FaceVerificationScreen), findsOneWidget);

    // Cyclist Skip -> NextOnboardingScreen directly
    await tester.tap(find.text('Skip for Now'));
    await tester.pumpAndSettle();
    expect(find.byType(NextOnboardingScreen), findsOneWidget);
    expect(find.byType(ProfessionalRegistrationScreen), findsNothing);

    // Continue to the App -> LandingScreen
    await tester.tap(find.text('Continue to the App'));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('YOUR NEXT CHAPTER'), findsOneWidget);

    // Log out from LandingScreen -> returns to SignInScreen and preserves account
    await tester.tap(find.byKey(const Key('landing_logout_button')));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(await localAccountService.getCurrentAccount(), isNull);
    expect(
      await localAccountService.findAccountByEmail('taylor@ridewise.app'),
      isNotNull,
    );
  });

  testWidgets(
      'Bike Fitter full app flow (via Skip and via Submit) continues to LandingScreen',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final localAccountService = LocalAccountService(store: store);
    final registrationService =
        LocalRegistrationService(localAccountService: localAccountService);

    await tester.pumpWidget(
      RideWiseApp(
        localAccountService: localAccountService,
        registrationService: registrationService,
      ),
    );

    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text("I'm a Bicycle Fitter"));
    await tester.tap(find.text("I'm a Bicycle Fitter"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Fill personal info
    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Jordan');
    await tester.enterText(textFields.at(1), 'Lee');
    await tester.enterText(textFields.at(2), 'jordanfit');
    await tester.enterText(textFields.at(3), 'jordan@fitstudio.app');
    await tester.enterText(textFields.at(4), '09185550199');
    await tester.tap(textFields.at(5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Gender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Man').last);
    await tester.pumpAndSettle();
    final fitterAddressField =
        find.byKey(const Key('personal_info_address_field'));
    await tester.ensureVisible(fitterAddressField);
    await tester.enterText(
      find.descendant(
        of: fitterAddressField,
        matching: find.byType(TextField),
      ),
      '456 Bonifacio Ave., Taguig',
    );
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Continue'));
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    // Credentials
    final credFields = find.byType(TextField);
    await tester.enterText(credFields.at(0), 'FitterPass12!');
    await tester.enterText(credFields.at(1), 'FitterPass12!');
    await tester.tap(find.byKey(const Key('credentials_terms_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    // Registration Success -> Face Verification -> Professional Registration
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip for Now'));
    await tester.pumpAndSettle();
    expect(find.byType(ProfessionalRegistrationScreen), findsOneWidget);

    // Skip Professional Setup -> NextOnboardingScreen -> Continue to the App -> LandingScreen
    await tester.tap(find.byKey(const Key('pro_registration_skip_button')));
    await tester.pumpAndSettle();
    expect(find.byType(NextOnboardingScreen), findsOneWidget);

    await tester.tap(find.text('Continue to the App'));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('YOUR NEXT CHAPTER'), findsOneWidget);

    // Log out from LandingScreen -> returns to SignInScreen and preserves account
    await tester.tap(find.byKey(const Key('landing_logout_button')));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsNothing);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(await localAccountService.getCurrentAccount(), isNull);
    expect(
      await localAccountService.findAccountByEmail('jordan@fitstudio.app'),
      isNotNull,
    );
  });

  test('PhilippinePhoneUtils formats, normalizes, and validates PH numbers only',
      () {
    expect(PhilippinePhoneUtils.formatForDisplay('09171234567'), '0917 123 4567');
    expect(PhilippinePhoneUtils.formatForDisplay('0917123'), '0917 123');
    expect(PhilippinePhoneUtils.formatForDisplay('09171'), '0917 1');
    expect(PhilippinePhoneUtils.formatForDisplay('0917'), '0917');
    expect(
      PhilippinePhoneUtils.normalizeForStorage('0917 123 4567'),
      '09171234567',
    );
    expect(
      PhilippinePhoneUtils.normalizeForStorage('0917123456789'),
      '09171234567',
    );

    expect(PhilippinePhoneUtils.validate('0917 123 4567'), isNull);
    expect(PhilippinePhoneUtils.validate('09171234567'), isNull);
    expect(PhilippinePhoneUtils.validate(''), 'Mobile number is required');
    expect(
      PhilippinePhoneUtils.validate('0917 123 456'),
      'Mobile number must be 11 digits (09XX XXX XXXX)',
    );
    expect(
      PhilippinePhoneUtils.validate('0817 123 4567'),
      'Mobile number must start with 09',
    );
    expect(
      PhilippinePhoneUtils.validate('+639171234567'),
      'Enter a valid Philippine mobile number (09XX XXX XXXX)',
    );
  });

  test('PhilippineMobileNumberFormatter handles typing, pasting, editing, and backspacing',
      () {
    const formatter = PhilippineMobileNumberFormatter();

    // Typing sequentially inserts spaces after 4th and 7th digits and caps at 11
    var value = TextEditingValue.empty;
    for (final ch in '0917123456789'.split('')) {
      final nextText = value.text + ch;
      value = formatter.formatEditUpdate(
        value,
        TextEditingValue(
          text: nextText,
          selection: TextSelection.collapsed(offset: nextText.length),
        ),
      );
    }
    expect(value.text, '0917 123 4567');
    expect(value.selection.baseOffset, 13);

    // Pasting formatted or non-numeric characters strips non-digits & caps at 11
    final pasted = formatter.formatEditUpdate(
      TextEditingValue.empty,
      const TextEditingValue(
        text: '0917-123-456789',
        selection: TextSelection.collapsed(offset: 15),
      ),
    );
    expect(pasted.text, '0917 123 4567');
    expect(pasted.selection.baseOffset, 13);

    // Backspacing right after the first space deletes the 4th digit cleanly
    final backspacedSpace = formatter.formatEditUpdate(
      const TextEditingValue(
        text: '0917 123 4567',
        selection: TextSelection.collapsed(offset: 5),
      ),
      const TextEditingValue(
        text: '0917123 4567',
        selection: TextSelection.collapsed(offset: 4),
      ),
    );
    expect(backspacedSpace.text, '0911 234 567');
    expect(backspacedSpace.selection.baseOffset, 3);
  });

  testWidgets(
      'PersonalInfoScreen formats PH mobile number, rejects invalid/international input, and stores 11 unspaced digits for Cyclist and Fitter',
      (WidgetTester tester) async {
    for (final role in [AccountRole.cyclist, AccountRole.fitter]) {
      final registrationData = RegistrationData()..setRole(role);
      var continued = false;

      await tester.pumpWidget(
        MaterialApp(
          home: PersonalInfoScreen(
            registrationData: registrationData,
            onContinue: () => continued = true,
          ),
        ),
      );

      final textFields = find.byType(TextField);
      final phoneField = tester.widget<TextField>(textFields.at(4));
      expect(phoneField.keyboardType, TextInputType.phone);
      expect(find.text('0917 123 4567'), findsOneWidget);

      await tester.enterText(textFields.at(0), 'Juan');
      await tester.enterText(textFields.at(1), 'Dela Cruz');
      await tester.enterText(textFields.at(2), 'juandelacruz');
      await tester.enterText(textFields.at(3), 'juan@ridewise.ph');

      expect(registrationData.firstName, 'JUAN');
      expect(registrationData.lastName, 'DELA CRUZ');

      // Incomplete number fails validation
      await tester.enterText(textFields.at(4), '0917123');
      await tester.tap(textFields.at(5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Select Gender'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Man').last);
      await tester.pumpAndSettle();
      final addressField =
          find.byKey(const Key('personal_info_address_field'));
      await tester.ensureVisible(addressField);
      await tester.enterText(
        find.descendant(of: addressField, matching: find.byType(TextField)),
        '123 Rizal St., Makati City',
      );
      await tester.pumpAndSettle();

      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(continued, isFalse);
      expect(
        find.text('Mobile number must be 11 digits (09XX XXX XXXX)'),
        findsOneWidget,
      );

      // +63 international format is stripped to digits starting with 63 and rejected
      await tester.ensureVisible(textFields.at(4));
      await tester.enterText(textFields.at(4), '+639171234567');
      await tester.pumpAndSettle();
      expect(find.text('6391 712 3456'), findsOneWidget);
      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(continued, isFalse);
      expect(find.text('Mobile number must start with 09'), findsOneWidget);

      // Valid 11-digit PH mobile number displays with spaces and stores without spaces
      await tester.ensureVisible(textFields.at(4));
      await tester.enterText(textFields.at(4), '09171234567');
      await tester.pumpAndSettle();
      expect(find.text('0917 123 4567'), findsOneWidget);
      expect(registrationData.mobileNumber, '09171234567');
      expect(registrationData.toPayload()['mobileNumber'], '09171234567');

      await tester.ensureVisible(find.text('Continue'));
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(continued, isTrue);
    }
  });

  testWidgets(
      'PersonalInfoScreen navigates directly to document selection without ID type dropdown and defaults Gender to Select Gender',
      (WidgetTester tester) async {
    final registrationData = RegistrationData();

    await tester.pumpWidget(
      MaterialApp(
        home: PersonalInfoScreen(
          registrationData: registrationData,
        ),
      ),
    );

    // Default Gender placeholder is Select Gender; existing options remain unchanged
    expect(find.text('Select Gender'), findsOneWidget);
    expect(
      RegistrationData.genderOptions,
      const ['Woman', 'Man', 'Non-binary', 'Prefer not to say'],
    );

    // Clicking Scan ID goes directly to IdSelectionScreen with no ID type dropdown
    await tester.tap(find.text('Scan ID to Autofill Information'));
    await tester.pumpAndSettle();

    expect(find.byType(IdSelectionScreen), findsOneWidget);
    expect(find.byType(DropdownButtonFormField<String>), findsNothing);
    expect(find.text('National identity card'), findsNothing);
    expect(find.text('Upload from Gallery'), findsOneWidget);
    expect(find.text('Capture Document'), findsOneWidget);
  });

  test('OcrService automatically detects supported Philippine IDs and handles uncertain gender safely',
      () {
    final ocr = OcrService.instance;

    // UMID
    final umid = ocr.extractFieldsFromText(
      'REPUBLIC OF THE PHILIPPINES\n'
      'UNIFIED MULTI-PURPOSE ID\n'
      'SURNAME\nDELA CRUZ\n'
      'FIRST NAME\nJUAN\n'
      'DATE OF BIRTH\n1995/05/10\n'
      'SEX\nM\n'
      'ADDRESS\n789 BONIFACIO ST., PASIG CITY',
    );
    expect(ocr.detectIdType(umid.rawText!), IdDocumentType.umid);
    expect(umid.firstName, 'JUAN');
    expect(umid.lastName, 'DELA CRUZ');
    expect(umid.dateOfBirth, DateTime(1995, 5, 10));
    expect(umid.gender, 'Man');
    expect(umid.address, '789 Bonifacio St., Pasig City');

    // PRC
    final prc = ocr.extractFieldsFromText(
      'REPUBLIC OF THE PHILIPPINES\n'
      'PROFESSIONAL REGULATION COMMISSION\n'
      'MARIA CLARA SANTOS\n'
      'DATE OF BIRTH\n15 JUN 1997',
    );
    expect(ocr.detectIdType(prc.rawText!), IdDocumentType.prc);
    expect(prc.firstName, 'MARIA');
    expect(prc.lastName, 'SANTOS');
    expect(prc.dateOfBirth, DateTime(1997, 6, 15));
    expect(prc.gender, isNull);

    // Postal ID
    final postal = ocr.extractFieldsFromText(
      'PHILIPPINE POSTAL CORPORATION\n'
      'POSTAL ID\n'
      'NAME: ANA REYES\n'
      'BIRTHDATE: 12/03/1992\n'
      'SEX: FEMALE',
    );
    expect(ocr.detectIdType(postal.rawText!), IdDocumentType.postal);
    expect(postal.firstName, 'ANA');
    expect(postal.lastName, 'REYES');
    expect(postal.dateOfBirth, DateTime(1992, 3, 12));
    expect(postal.gender, 'Woman');

    // Voter's ID
    final voters = ocr.extractFieldsFromText(
      'COMMISSION ON ELECTIONS\n'
      'NAME\nRIZAL, JOSE P\n'
      'DATE OF BIRTH\n19-06-1990\n'
      'SEX\nMALE\n'
      'ADDRESS\n12 KALAYAAN AVE., DILIMAN, QUEZON CITY',
    );
    expect(ocr.detectIdType(voters.rawText!), IdDocumentType.voters);
    expect(voters.firstName, 'JOSE');
    expect(voters.lastName, 'RIZAL');
    expect(voters.dateOfBirth, DateTime(1990, 6, 19));
    expect(voters.gender, 'Man');
    expect(voters.address, '12 Kalayaan Ave., Diliman, Quezon City');

    // TIN ID
    final tin = ocr.extractFieldsFromText(
      'BUREAU OF INTERNAL REVENUE\n'
      'TIN: 123-456-789\n'
      'LUNA, ANTONIO\n'
      'DATE OF BIRTH\n1988-10-29',
    );
    expect(ocr.detectIdType(tin.rawText!), IdDocumentType.tin);
    expect(tin.firstName, 'ANTONIO');
    expect(tin.lastName, 'LUNA');
    expect(tin.dateOfBirth, DateTime(1988, 10, 29));
    expect(tin.gender, isNull);

    // Uncertain gender (both Male and Female labels present) must yield null
    final uncertain = ocr.extractFieldsFromText(
      'UNIFIED MULTI-PURPOSE ID\n'
      'SURNAME\nTEST\n'
      'SEX\nMALE / FEMALE',
    );
    expect(uncertain.gender, isNull);
  });

  test('OcrService prioritizes Top 5 PH IDs, supports remaining PH IDs, and rejects unreadable text',
      () {
    final ocr = OcrService.instance;

    // 1. PhilSys National ID / ePhilID
    final philsys = ocr.extractFieldsFromText(
      'REPUBLIKA NG PILIPINAS\n'
      'PAMBANSANG PAGKAKAKILANLAN\n'
      'Philippine Identification Card\n'
      '1234-5678-9012-3456\n'
      'Apelyido/Last Name\nDE LOS SANTOS\n'
      'Mga Pangalan/Given Names\nMARIA CLARA\n'
      'Gitnang Apelyido/Middle Name\nREYES\n'
      'Petsa ng Kapanganakan/Date of Birth\n1998/08/21\n'
      'Kasarian/Sex\nF\n'
      'Tirahan/Address\n'
      '123 RIZAL ST., BRGY. SAN ANTONIO,\n'
      'MAKATI CITY, NCR',
    );
    expect(philsys.wasSuccessful, isTrue);
    expect(philsys.detectedIdType, IdDocumentType.philsys);
    expect(philsys.firstName, 'MARIA CLARA');
    expect(philsys.lastName, 'DE LOS SANTOS');
    expect(philsys.dateOfBirth, DateTime(1998, 8, 21));
    expect(philsys.gender, 'Woman');
    expect(philsys.address, '123 Rizal St., Brgy. San Antonio, Makati City, NCR');

    // 2. LTO Driver's License (must ignore Expiration Date and parse LAST, FIRST MIDDLE)
    final lto = ocr.extractFieldsFromText(
      'REPUBLIC OF THE PHILIPPINES\n'
      'DEPARTMENT OF TRANSPORTATION\n'
      'LAND TRANSPORTATION OFFICE\n'
      "DRIVER'S LICENSE\n"
      'Last Name, First Name, Middle Name\n'
      'DELA CRUZ, JUAN MIGUEL SANTOS\n'
      'Nationality Sex Date of Birth Weight Height\n'
      'PHL M 1994/11/03 68 1.72\n'
      'Address\n'
      'BLK 5 LOT 10 PHASE 2, BRGY. POBLACION\n'
      'QUEZON CITY, METRO MANILA\n'
      'License No. Expiration Date\n'
      'N01-12-345678 2029/11/03',
    );
    expect(lto.wasSuccessful, isTrue);
    expect(lto.detectedIdType, IdDocumentType.driversLicense);
    expect(lto.firstName, 'JUAN MIGUEL');
    expect(lto.lastName, 'DELA CRUZ');
    expect(lto.dateOfBirth, DateTime(1994, 11, 3));
    expect(lto.gender, 'Man');
    expect(
      lto.address,
      'Blk 5 Lot 10 Phase 2, Brgy. Poblacion, Quezon City, Metro Manila',
    );

    // 3. Philippine Passport (ICAO MRZ decoding; Place of birth is NOT residential address)
    final passport = ocr.extractFieldsFromText(
      'REPUBLIKA NG PILIPINAS\n'
      'PASAPORTE / PASSPORT\n'
      'Place of birth\nMANILA\n'
      'P<PHLREYES<<SOFIA<ISABEL<<<<<<<<<<<<<<<<<<<<<\n'
      'P1234567A8PHL9604125F3004129<<<<<<<<<<<<<<02',
    );
    expect(passport.wasSuccessful, isTrue);
    expect(passport.detectedIdType, IdDocumentType.passport);
    expect(passport.firstName, 'SOFIA ISABEL');
    expect(passport.lastName, 'REYES');
    expect(passport.dateOfBirth, DateTime(1996, 4, 12));
    expect(passport.gender, 'Woman');
    expect(passport.address, isNull);

    // 4. Postal ID with multi-word surname
    final postal = ocr.extractFieldsFromText(
      'PHILIPPINE POSTAL CORPORATION\n'
      'POSTAL ID\n'
      'NAME: CARLOS DELA CRUZ\n'
      'ADDRESS: 45 MABINI ST., CEBU CITY\n'
      'BIRTHDATE: 05/07/1991\n'
      'VALID UNTIL: 05/07/2028\n'
      'SEX: MALE',
    );
    expect(postal.wasSuccessful, isTrue);
    expect(postal.detectedIdType, IdDocumentType.postal);
    expect(postal.firstName, 'CARLOS');
    expect(postal.lastName, 'DELA CRUZ');
    expect(postal.dateOfBirth, DateTime(1991, 7, 5));
    expect(postal.gender, 'Man');
    expect(postal.address, '45 Mabini St., Cebu City');

    // 5. PRC ID must NOT treat Date of Registration as Date of Birth
    final prc = ocr.extractFieldsFromText(
      'REPUBLIC OF THE PHILIPPINES\n'
      'PROFESSIONAL REGULATION COMMISSION\n'
      'DELA CRUZ, ELENA\n'
      'PROFESSION: CIVIL ENGINEER\n'
      'DATE OF REGISTRATION: 10 JAN 2018\n'
      'VALID UNTIL: 10 JAN 2027',
    );
    expect(prc.wasSuccessful, isTrue);
    expect(prc.detectedIdType, IdDocumentType.prc);
    expect(prc.firstName, 'ELENA');
    expect(prc.lastName, 'DELA CRUZ');
    expect(prc.dateOfBirth, isNull);

    // 6. PhilHealth ID
    final philhealth = ocr.extractFieldsFromText(
      'PHILIPPINE HEALTH INSURANCE CORPORATION\n'
      'PHILHEALTH\n'
      '12-345678901-2\n'
      'MENDOZA, PAOLO R\n'
      'DATE OF BIRTH\n1993-02-14\n'
      'SEX\nM',
    );
    expect(philhealth.wasSuccessful, isTrue);
    expect(philhealth.detectedIdType, IdDocumentType.philhealth);
    expect(philhealth.firstName, 'PAOLO');
    expect(philhealth.lastName, 'MENDOZA');
    expect(philhealth.dateOfBirth, DateTime(1993, 2, 14));
    expect(philhealth.gender, 'Man');

    // 7. Pag-IBIG Loyalty Card Plus
    final pagibig = ocr.extractFieldsFromText(
      'PAG-IBIG FUND\n'
      'LOYALTY CARD PLUS\n'
      'GARCIA, BEA MARIE T\n'
      'BIRTHDATE: 14 AUG 1999',
    );
    expect(pagibig.wasSuccessful, isTrue);
    expect(pagibig.detectedIdType, IdDocumentType.pagibig);
    expect(pagibig.firstName, 'BEA MARIE');
    expect(pagibig.lastName, 'GARCIA');
    expect(pagibig.dateOfBirth, DateTime(1999, 8, 14));

    // Unreadable gibberish / non-ID text must fail instead of guessing
    final gibberish = ocr.extractFieldsFromText('x q 1 / * ? a');
    expect(gibberish.wasSuccessful, isFalse);
    expect(gibberish.hasAnyField, isFalse);

    final nonIdReceipt = ocr.extractFieldsFromText(
      'COFFEE SHOP RECEIPT\nORDER #1042\nTOTAL PHP 250.00',
    );
    expect(nonIdReceipt.wasSuccessful, isFalse);
    expect(nonIdReceipt.hasAnyField, isFalse);

    final idHeaderWithNoReadableName = ocr.extractFieldsFromText(
      'LAND TRANSPORTATION OFFICE\n'
      "DRIVER'S LICENSE\n"
      'EXPIRATION DATE: 2029/01/01',
    );
    expect(idHeaderWithNoReadableName.wasSuccessful, isFalse);
  });

  test('OcrService extracts proper address depending on the Philippine ID used',
      () {
    final ocr = OcrService.instance;

    // 1. PhilSys with 4-line address (3 continuation lines) stopping before Place of Birth
    final philsys = ocr.extractFieldsFromText(
      'REPUBLIKA NG PILIPINAS\n'
      'Philippine Identification Card\n'
      'Apelyido/Last Name\nSANTOS\n'
      'Mga Pangalan/Given Names\nMARIA\n'
      'Tirahan/Address\n'
      'UNIT 4B, 123 RIZAL ST.\n'
      'GREENBELT VILLAGE\n'
      'BRGY. SAN ANTONIO, MAKATI CITY\n'
      'METRO MANILA 1203\n'
      'Place of Birth\nMANILA',
    );
    expect(
      philsys.address,
      'Unit 4B, 123 Rizal St., Greenbelt Village, Brgy. San Antonio, Makati City, Metro Manila 1203',
    );

    // 2. LTO Driver's License with 4-line address stopping before DL Codes / License No.
    final lto = ocr.extractFieldsFromText(
      'LAND TRANSPORTATION OFFICE\n'
      "DRIVER'S LICENSE\n"
      'DELA CRUZ, JUAN SANTOS\n'
      'Address\n'
      'BLK 5 LOT 10\n'
      'PHASE 2, VILLAGE\n'
      'BRGY. POBLACION\n'
      'QUEZON CITY, METRO MANILA 1100\n'
      'DL Codes\nA, B',
    );
    expect(
      lto.address,
      'Blk 5 Lot 10, Phase 2, Village, Brgy. Poblacion, Quezon City, Metro Manila 1100',
    );

    // 3. UMID ending with ", PHILIPPINES" must keep the city/province line and stop at CRN
    final umid = ocr.extractFieldsFromText(
      'UNIFIED MULTI-PURPOSE ID\n'
      'SURNAME\nREYES\n'
      'FIRST NAME\nANA\n'
      'ADDRESS\n'
      '789 BONIFACIO ST., BRGY. PINAGBUHATAN\n'
      'PASIG CITY, METRO MANILA, PHILIPPINES\n'
      'CRN-0111-2222333-4',
    );
    expect(
      umid.address,
      '789 Bonifacio St., Brgy. Pinagbuhatan, Pasig City, Metro Manila, Philippines',
    );

    // 4. Postal ID stopping before Issuing Post Office
    final postal = ocr.extractFieldsFromText(
      'PHILIPPINE POSTAL CORPORATION\n'
      'POSTAL ID\n'
      'NAME: CARLOS MENDOZA\n'
      'ADDRESS\n'
      '15 MABINI ST., BRGY. SAN JOSE\n'
      'PASAY CITY 1300\n'
      'ISSUING POST OFFICE\nPASAY CPO',
    );
    expect(postal.address, '15 Mabini St., Brgy. San Jose, Pasay City 1300');

    // 5. Voter's ID stopping before PRECINCT and TIN ID stopping before BIRTH DATE
    final voters = ocr.extractFieldsFromText(
      'COMMISSION ON ELECTIONS\n'
      'NAME\nRIZAL, JOSE\n'
      'ADDRESS\n'
      '12 KALAYAAN AVE.\n'
      'DILIMAN, QUEZON CITY\n'
      'PRECINCT NO. 0123A',
    );
    expect(voters.address, '12 Kalayaan Ave., Diliman, Quezon City');

    final tin = ocr.extractFieldsFromText(
      'BUREAU OF INTERNAL REVENUE\n'
      'TIN: 123-456-789\n'
      'LUNA, ANTONIO\n'
      'ADDRESS 88 TAFT AVE., ERMITA, MANILA\n'
      'BIRTH DATE: 1988-10-29',
    );
    expect(tin.address, '88 Taft Ave., Ermita, Manila');

    // 6. PRC ID without explicit residential label must NOT pick up office/header address
    final prc = ocr.extractFieldsFromText(
      'PROFESSIONAL REGULATION COMMISSION\n'
      'MARIA CLARA SANTOS\n'
      'P. PAREDES ST., SAMPALOC, MANILA\n'
      'DATE OF BIRTH\n15 JUN 1997',
    );
    expect(prc.address, isNull);
  });

  test('OcrService sharpness check rejects blurry, blank, and low-res images while accepting sharp text-like images',
      () async {
    // 1. Low-resolution image -> rejected
    final lowRes = img.Image(width: 160, height: 100);
    final lowResResult = OcrService.assessImageSharpness(lowRes);
    expect(lowResResult.isReadable, isFalse);

    // 2. Uniform / washed-out image -> rejected
    final blank = img.Image(width: 640, height: 420);
    img.fill(blank, color: img.ColorRgb8(235, 235, 235));
    final blankResult = OcrService.assessImageSharpness(blank);
    expect(blankResult.isReadable, isFalse);

    // 3. Sharp synthetic ID card with crisp dark lettering strokes -> accepted
    final sharpCard = img.Image(width: 640, height: 420);
    img.fill(sharpCard, color: img.ColorRgb8(242, 244, 240));
    for (var row = 0; row < 6; row++) {
      final yBase = 80 + row * 46;
      for (var x = 80; x < 540; x += 14) {
        img.fillRect(
          sharpCard,
          x1: x,
          y1: yBase,
          x2: x + 7,
          y2: yBase + 16,
          color: img.ColorRgb8(20, 25, 22),
        );
      }
    }
    final sharpResult = OcrService.assessImageSharpness(sharpCard);
    expect(sharpResult.isReadable, isTrue);

    // 4. Heavily blurred version of the same synthetic ID card -> rejected
    final blurryCard = img.gaussianBlur(sharpCard.clone(), radius: 8);
    final blurryResult = OcrService.assessImageSharpness(blurryCard);
    expect(blurryResult.isReadable, isFalse);
    expect(blurryResult.reason, contains('blurry'));

    // 5. processId rejects the blurry file before returning any autofill fields
    final tempDir = await Directory.systemTemp.createTemp('ridewise_ocr_test_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });
    final blurryFile = File('${tempDir.path}/blurry_id.jpg');
    await blurryFile.writeAsBytes(img.encodeJpg(blurryCard, quality: 90));

    final ocrResult = await OcrService.instance.processId(imageFile: blurryFile);
    expect(ocrResult.wasSuccessful, isFalse);
    expect(ocrResult.hasAnyField, isFalse);
    expect(ocrResult.errorMessage, contains('blurry'));
  });

  test(
      'FaceComparisonEngine performs 5-point similarity alignment, cosine comparison, quality gating, primary-face selection, and blink liveness tracking',
      () {
    // 1. 5-point similarity alignment produces a canonical 112x112 RGB crop
    //    and handles normal vs horizontally mirrored faces consistently.
    img.Image buildAsymmetricFace({required bool mirrored}) {
      final image = img.Image(width: 140, height: 140);
      img.fill(image, color: img.ColorRgb8(180, 180, 180));
      // Draw a distinct bright patch near viewer-right eye (x=88) or mirrored (x=52)
      final eyePatchX = mirrored ? 44 : 88;
      img.fillRect(
        image,
        x1: eyePatchX - 6,
        y1: 50,
        x2: eyePatchX + 6,
        y2: 62,
        color: img.ColorRgb8(240, 60, 60),
      );
      return image;
    }

    final normalAligned = FaceComparisonEngine.alignFaceForEmbedding(
      image: buildAsymmetricFace(mirrored: false),
      boundingBox: const Rect.fromLTWH(25, 20, 90, 100),
      rightEye: const Offset(52, 56),
      leftEye: const Offset(88, 56),
      noseBase: const Offset(70, 78),
      rightMouth: const Offset(56, 98),
      leftMouth: const Offset(84, 98),
    );
    final mirroredAligned = FaceComparisonEngine.alignFaceForEmbedding(
      image: buildAsymmetricFace(mirrored: true),
      boundingBox: const Rect.fromLTWH(25, 20, 90, 100),
      // Mirrored selfie swaps viewer X coordinates of anatomical left/right eyes
      rightEye: const Offset(87, 56),
      leftEye: const Offset(51, 56),
      noseBase: const Offset(69, 78),
      rightMouth: const Offset(83, 98),
      leftMouth: const Offset(55, 98),
    );
    expect(normalAligned.width, 112);
    expect(normalAligned.height, 112);
    expect(mirroredAligned.width, 112);
    expect(mirroredAligned.height, 112);
    // Reference viewer-right eye is at ~(73.5, 51.5) in 112x112 space
    final normalRightEyePixel = normalAligned.getPixel(74, 52);
    final mirroredRightEyePixel = mirroredAligned.getPixel(74, 52);
    expect(normalRightEyePixel.r, greaterThan(200));
    expect(mirroredRightEyePixel.r, greaterThan(200));

    // 2. Cosine similarity comparison matches same-identity embeddings and rejects distinct ones
    final baseVec = List<double>.generate(
      192,
      (i) => (i % 2 == 0 ? 1.0 : -0.5) * ((i % 7) + 1),
    );
    final sameVec = List<double>.generate(
      192,
      (i) => baseVec[i] + (i % 5 == 0 ? 0.15 : -0.05),
    );
    final distinctVec = List<double>.generate(
      192,
      (i) => -baseVec[i] * ((i % 3) + 1),
    );

    const ratios = [0.55, 0.02, 1.15, 0.60, 0.72];
    final idSig = FaceSignature(
      embedding: FaceComparisonEngine.l2Normalize(baseVec),
      landmarkRatios: ratios,
    );
    final sameSig = FaceSignature(
      embedding: FaceComparisonEngine.l2Normalize(sameVec),
      landmarkRatios: ratios,
    );
    final diffSig = FaceSignature(
      embedding: FaceComparisonEngine.l2Normalize(distinctVec),
      landmarkRatios: const [0.85, 0.25, 1.55, 0.70, 0.40],
    );

    final matchResult = FaceComparisonEngine.compare(
      idSignature: idSig,
      liveSignature: sameSig,
      livenessVerified: true,
    );
    expect(matchResult.isMatch, isTrue);
    expect(matchResult.livenessVerified, isTrue);
    expect(matchResult.similarityScore, greaterThanOrEqualTo(0.70));

    final mismatchResult = FaceComparisonEngine.compare(
      idSignature: idSig,
      liveSignature: diffSig,
    );
    expect(mismatchResult.isMatch, isFalse);
    expect(mismatchResult.statusLabel, 'Verification Failed');

    // 3. Primary-face selection ignores secondary ghost/watermark portraits on IDs
    Face buildFace(Rect rect) => Face(
          boundingBox: rect,
          landmarks: {
            for (final type in FaceLandmarkType.values) type: null,
          },
          contours: {
            for (final type in FaceContourType.values) type: null,
          },
        );

    final primaryFace = buildFace(const Rect.fromLTWH(40, 60, 200, 240));
    final ghostPortrait = buildFace(const Rect.fromLTWH(340, 200, 70, 80));
    final secondFullFace = buildFace(const Rect.fromLTWH(300, 60, 180, 220));

    final idWithGhost = FaceComparisonEngine.selectPrimaryFace(
      [ghostPortrait, primaryFace],
      allowSecondarySmallFaces: true,
    );
    expect(idWithGhost.isSuccess, isTrue);
    expect(idWithGhost.face, same(primaryFace));

    final idWithTwoFullFaces = FaceComparisonEngine.selectPrimaryFace(
      [primaryFace, secondFullFace],
      allowSecondarySmallFaces: true,
    );
    expect(idWithTwoFullFaces.isSuccess, isFalse);

    final selfieWithTwoFaces = FaceComparisonEngine.selectPrimaryFace(
      [primaryFace, ghostPortrait],
      allowSecondarySmallFaces: false,
    );
    expect(selfieWithTwoFaces.isSuccess, isFalse);

    // 4. Quality gates reject blurry/washed-out portraits and accept sharp ones
    final sharpPortrait = img.Image(width: 240, height: 240);
    img.fill(sharpPortrait, color: img.ColorRgb8(210, 180, 160));
    img.fillRect(
      sharpPortrait,
      x1: 60,
      y1: 70,
      x2: 96,
      y2: 96,
      color: img.ColorRgb8(30, 25, 25),
    );
    img.fillRect(
      sharpPortrait,
      x1: 144,
      y1: 70,
      x2: 180,
      y2: 96,
      color: img.ColorRgb8(30, 25, 25),
    );
    img.fillRect(
      sharpPortrait,
      x1: 84,
      y1: 150,
      x2: 156,
      y2: 170,
      color: img.ColorRgb8(110, 45, 45),
    );
    final sharpQuality = FaceComparisonEngine.assessFaceQuality(
      image: sharpPortrait,
      faceBox: const Rect.fromLTWH(30, 30, 180, 180),
      isIdCard: true,
    );
    expect(sharpQuality.isAcceptable, isTrue);

    final blurryPortrait = img.gaussianBlur(sharpPortrait.clone(), radius: 10);
    final blurryQuality = FaceComparisonEngine.assessFaceQuality(
      image: blurryPortrait,
      faceBox: const Rect.fromLTWH(30, 30, 180, 180),
      isIdCard: true,
    );
    expect(blurryQuality.isAcceptable, isFalse);

    // 5. LivenessChallengeTracker guides alignment -> blink -> readyToCapture
    final tracker = LivenessChallengeTracker();
    final t0 = DateTime(2026, 6, 1, 12, 0, 0);
    LiveFaceFrameSample sampleAt(
      int ms, {
      required double leftOpen,
      required double rightOpen,
      double yaw = 0,
    }) {
      return LiveFaceFrameSample(
        faceCount: 1,
        boundingBox: const Rect.fromLTWH(120, 120, 240, 280),
        imageSize: const Size(480, 640),
        headEulerAngleX: 0,
        headEulerAngleY: yaw,
        headEulerAngleZ: 0,
        leftEyeOpenProbability: leftOpen,
        rightEyeOpenProbability: rightOpen,
        hasRequiredLandmarks: true,
        timestamp: t0.add(Duration(milliseconds: ms)),
      );
    }

    final s1 = tracker.processFrame(sampleAt(0, leftOpen: 0.9, rightOpen: 0.9));
    expect(s1.step, LivenessStep.awaitingBlink);
    expect(s1.isReadyForCapture, isFalse);

    final s2 = tracker.processFrame(sampleAt(250, leftOpen: 0.1, rightOpen: 0.1));
    expect(s2.step, LivenessStep.blinkDetected);
    expect(s2.isReadyForCapture, isFalse);

    final s3 = tracker.processFrame(sampleAt(500, leftOpen: 0.9, rightOpen: 0.9));
    expect(s3.step, LivenessStep.readyToCapture);
    expect(s3.isReadyForCapture, isTrue);
  });

  testWidgets(
      'FaceVerificationScreen requires ID photo first, allows Capture/Retake ID Photo, and displays real comparison result',
      (WidgetTester tester) async {
    final account = LocalAccount(
      id: 'fv-1',
      accountType: AccountRole.cyclist,
      firstName: 'Alex',
      lastName: 'Morgan',
      username: 'alexfv',
      email: 'alex.fv@ridewise.app',
      mobileNumber: '09171234567',
      dateOfBirth: DateTime(1995, 5, 10),
      gender: 'Woman',
      createdAt: DateTime(2026, 1, 1),
    );
    final fakeService = _FakeFaceVerificationService();
    var liveLaunchCount = 0;
    var verifiedAdvanced = false;
    var captureAttempt = 0;
    var verificationAttempt = 0;

    final dummySignature = FaceSignature(
      embedding: Float32List(192),
      landmarkRatios: const [0.42, 0.02],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: FaceVerificationScreen(
          account: account,
          faceVerificationService: fakeService,
          onSkip: () {},
          onVerified: () => verifiedAdvanced = true,
          idPhotoCaptureLauncher: (_, __) async {
            captureAttempt++;
            return IdFaceCaptureResult.success(
              idCardFile: File('/tmp/fake_id_card_$captureAttempt.jpg'),
              croppedFaceFile: File('/tmp/fake_id_face_$captureAttempt.jpg'),
              signature: dummySignature,
            );
          },
          liveFaceVerificationLauncher: (_, __, ___) async {
            liveLaunchCount++;
            verificationAttempt++;
            if (verificationAttempt == 1) {
              return const FaceVerificationResult(
                isMatch: false,
                similarityScore: 0.34,
                statusLabel: 'Verification Failed',
                message: 'Live face did not match ID photo.',
              );
            }
            return const FaceVerificationResult(
              isMatch: true,
              similarityScore: 0.87,
              livenessVerified: true,
              statusLabel: 'Identity Verified',
              message: 'Live face matched ID photo.',
            );
          },
        ),
      ),
    );

    // Capture ID Photo button is rendered alongside Start Face Verification
    expect(find.text('Capture ID Photo'), findsOneWidget);
    expect(find.text('Start Face Verification'), findsOneWidget);
    expect(find.text('Skip for Now'), findsOneWidget);

    // Tapping Start Face Verification without ID photo blocks verification
    await tester.tap(find.byKey(const Key('start_face_verification_button')));
    await tester.pumpAndSettle();
    expect(liveLaunchCount, 0);
    expect(
      find.byKey(const Key('face_verification_warning_banner')),
      findsOneWidget,
    );
    expect(
      find.text(
        'Please capture your ID photo first before starting face verification.',
      ),
      findsWidgets,
    );

    // Capture ID photo -> updates state to ready for verification (NOT verified yet)
    await tester.tap(find.byKey(const Key('capture_id_photo_button')));
    await tester.pumpAndSettle();
    expect(captureAttempt, 1);
    expect(find.text('ID PHOTO CAPTURED'), findsOneWidget);
    expect(find.text('Retake ID Photo'), findsOneWidget);
    expect(find.text('IDENTITY VERIFIED'), findsNothing);
    expect(verifiedAdvanced, isFalse);

    // Retake ID photo -> cleans up previous temporary ID card & cropped face files
    await tester.tap(find.byKey(const Key('capture_id_photo_button')));
    await tester.pumpAndSettle();
    expect(captureAttempt, 2);
    expect(fakeService.clearedPaths, contains('/tmp/fake_id_card_1.jpg'));
    expect(fakeService.clearedPaths, contains('/tmp/fake_id_face_1.jpg'));

    // First live verification attempt fails comparison
    await tester.tap(find.byKey(const Key('start_face_verification_button')));
    await tester.pumpAndSettle();
    expect(liveLaunchCount, 1);
    expect(find.text('NOT MATCHED'), findsOneWidget);
    expect(find.text('Verification Failed'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);
    expect(verifiedAdvanced, isFalse);

    // Second live verification attempt succeeds -> shows Identity Verified and Continue
    await tester.tap(find.byKey(const Key('start_face_verification_button')));
    await tester.pumpAndSettle();
    expect(liveLaunchCount, 2);
    expect(find.text('IDENTITY VERIFIED'), findsOneWidget);
    expect(find.text('Identity Verified'), findsOneWidget);
    expect(find.textContaining('%'), findsNothing);

    await tester.tap(find.byKey(const Key('face_verification_continue_button')));
    await tester.pumpAndSettle();
    expect(verifiedAdvanced, isTrue);
    expect(fakeService.clearedPaths, contains('/tmp/fake_id_card_2.jpg'));
    expect(fakeService.clearedPaths, contains('/tmp/fake_id_face_2.jpg'));
  });

  test(
      'OcrService.validateSupportedIdText and FaceComparisonEngine.assessIdFaceProportions reject bare faces, zoomed portraits, and unsupported IDs',
      () {
    final ocr = OcrService.instance;

    // 1. Bare face / no text / random non-ID text -> rejected
    expect(ocr.validateSupportedIdText('').isValid, isFalse);
    expect(ocr.validateSupportedIdText('smile photo').isValid, isFalse);
    expect(
      ocr.validateSupportedIdText('UNIVERSITY STUDENT ID\nJOHN DOE\nBSCS').isValid,
      isFalse,
    );
    expect(
      ocr.validateSupportedIdText('123-456-789').isValid,
      isFalse,
    );

    // 2. Valid supported Philippine IDs -> accepted with detectedIdType
    final ltoCheck = ocr.validateSupportedIdText(
      'REPUBLIC OF THE PHILIPPINES\n'
      'LAND TRANSPORTATION OFFICE\n'
      "DRIVER'S LICENSE\n"
      'DELA CRUZ, JUAN SANTOS\n'
      '1994/11/03',
    );
    expect(ltoCheck.isValid, isTrue);
    expect(ltoCheck.detectedIdType, IdDocumentType.driversLicense);

    final philsysCheck = ocr.validateSupportedIdText(
      'REPUBLIKA NG PILIPINAS\n'
      'PAMBANSANG PAGKAKAKILANLAN\n'
      'Apelyido/Last Name\nREYES\n'
      'Mga Pangalan/Given Names\nMARIA CLARA',
    );
    expect(philsysCheck.isValid, isTrue);
    expect(philsysCheck.detectedIdType, IdDocumentType.philsys);

    // 3. Portrait-to-card proportion gate rejects full-frame faces / zoomed ID crops
    final cardImage = img.Image(width: 640, height: 400);
    final normalCardPortrait = FaceComparisonEngine.assessIdFaceProportions(
      cardImage: cardImage,
      faceBox: const Rect.fromLTWH(40, 90, 140, 175),
    );
    expect(normalCardPortrait.isAcceptable, isTrue);

    final zoomedPortrait = FaceComparisonEngine.assessIdFaceProportions(
      cardImage: cardImage,
      faceBox: const Rect.fromLTWH(100, 30, 420, 340),
    );
    expect(zoomedPortrait.isAcceptable, isFalse);
    expect(zoomedPortrait.reason, contains('entire ID card'));
  });

  testWidgets(
      'FaceVerificationScreen persists captured ID and scanned live face to AccountRepository and handles save errors',
      (WidgetTester tester) async {
    final tempDir = await Directory.systemTemp.createTemp('ridewise_fv_save_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    final idCardFile = File('${tempDir.path}/id_card.jpg')
      ..writeAsBytesSync([1, 2, 3, 4]);
    final idFaceFile = File('${tempDir.path}/id_face.jpg')
      ..writeAsBytesSync([5, 6, 7, 8]);
    final liveFaceFile = File('${tempDir.path}/live_face.jpg')
      ..writeAsBytesSync([9, 10, 11, 12]);

    final store = InMemoryLocalAccountStore();
    final localService = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
    );
    final registered = await localService.registerAccount(
      _buildValidRegistrationData(
        username: 'fv_persist',
        email: 'fv.persist@ridewise.app',
      ),
    );

    final fakeFaceService = _FakeFaceVerificationService();
    final failingRepo = _FailingIdentityRepo(delegate: localService);
    LocalAccount? latestUpdatedAccount;
    var advanced = false;

    final dummySignature = FaceSignature(
      embedding: Float32List(192),
      landmarkRatios: const [0.42, 0.02],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: FaceVerificationScreen(
          account: registered,
          faceVerificationService: fakeFaceService,
          accountRepository: failingRepo,
          onAccountUpdated: (updated) => latestUpdatedAccount = updated,
          onSkip: () {},
          onVerified: () => advanced = true,
          idPhotoCaptureLauncher: (_, __) async {
            return IdFaceCaptureResult.success(
              idCardFile: idCardFile,
              croppedFaceFile: idFaceFile,
              signature: dummySignature,
              detectedIdType: IdDocumentType.driversLicense,
            );
          },
          liveFaceVerificationLauncher: (_, __, ___) async {
            return FaceVerificationResult(
              isMatch: true,
              similarityScore: 0.91,
              livenessVerified: true,
              liveFaceFile: liveFaceFile,
              statusLabel: 'Identity Verified',
              message: 'Live face matched ID photo.',
            );
          },
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('capture_id_photo_button')));
    await tester.pumpAndSettle();
    expect(find.textContaining("Driver's License captured"), findsOneWidget);

    // Whole ID photo is persisted immediately upon capture (before live scan)
    expect(latestUpdatedAccount, isNotNull);
    expect(latestUpdatedAccount!.faceVerifiedAt, isNull);
    expect(latestUpdatedAccount!.identityVerification, isNotNull);
    expect(
      latestUpdatedAccount!.identityVerification!.idCardStoragePath,
      isNotEmpty,
    );
    expect(
      latestUpdatedAccount!.identityVerification!.liveFaceStoragePath,
      isNull,
    );
    expect(latestUpdatedAccount!.identityVerification!.isFullyVerified, isFalse);

    // First attempt fails repository save -> error banner shown, retry available
    await tester.tap(find.byKey(const Key('start_face_verification_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('face_verification_warning_banner')), findsOneWidget);
    expect(find.text('Could Not Save'), findsOneWidget);
    expect(find.text('Retry Save & Continue'), findsOneWidget);
    expect(advanced, isFalse);

    // Allow save to succeed on retry -> saves ID + live face and advances
    failingRepo.shouldFailSaveIdentity = false;
    await tester.tap(find.byKey(const Key('face_verification_continue_button')));
    await tester.pumpAndSettle();

    expect(advanced, isTrue);
    expect(latestUpdatedAccount, isNotNull);
    expect(latestUpdatedAccount!.faceVerifiedAt, isNotNull);
    expect(latestUpdatedAccount!.identityVerification, isNotNull);
    expect(
      latestUpdatedAccount!.identityVerification!.idDocumentType,
      IdDocumentType.driversLicense,
    );
    expect(
      latestUpdatedAccount!.identityVerification!.idCardStoragePath,
      isNotEmpty,
    );
    expect(
      latestUpdatedAccount!.identityVerification!.liveFaceStoragePath,
      isNotEmpty,
    );
    expect(latestUpdatedAccount!.identityVerification!.isFullyVerified, isTrue);
    expect(fakeFaceService.clearedPaths, contains(idCardFile.path));
    expect(fakeFaceService.clearedPaths, contains(liveFaceFile.path));
  });

  testWidgets(
      'FaceVerificationScreen rejects duplicate ID photo and duplicate face across accounts while allowing same-account re-verification',
      (WidgetTester tester) async {
    final tempDir = await Directory.systemTemp.createTemp('ridewise_fv_dup_');
    addTearDown(() async {
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    img.Image makeCardImage(int seedByte) {
      final card = img.Image(width: 400, height: 250);
      img.fill(card, color: img.ColorRgb8(230, 235, 228));
      img.fillRect(
        card,
        x1: 30,
        y1: 50,
        x2: 140,
        y2: 190,
        color: img.ColorRgb8(seedByte, 90, 120),
      );
      img.fillRect(
        card,
        x1: 170,
        y1: 70,
        x2: 360,
        y2: 100,
        color: img.ColorRgb8(25, 40, 30),
      );
      return card;
    }

    final existingCardImg = makeCardImage(80);
    final existingIdFile = File('${tempDir.path}/existing_id.jpg')
      ..writeAsBytesSync(img.encodeJpg(existingCardImg, quality: 92));
    // Re-encoded copy of the same ID card (different SHA-256, same/near dHash)
    final reencodedSameIdFile = File('${tempDir.path}/reencoded_same_id.jpg')
      ..writeAsBytesSync(img.encodeJpg(existingCardImg, quality: 75));

    final distinctCardImg = img.Image(width: 400, height: 250);
    img.fill(distinctCardImg, color: img.ColorRgb8(40, 60, 80));
    img.fillRect(
      distinctCardImg,
      x1: 220,
      y1: 40,
      x2: 370,
      y2: 210,
      color: img.ColorRgb8(230, 210, 180),
    );
    final distinctIdFile = File('${tempDir.path}/distinct_id.jpg')
      ..writeAsBytesSync(img.encodeJpg(distinctCardImg, quality: 92));

    final existingLiveFile = File('${tempDir.path}/existing_live.jpg')
      ..writeAsBytesSync([1, 2, 3, 4]);
    final newLiveFile = File('${tempDir.path}/new_live.jpg')
      ..writeAsBytesSync([5, 6, 7, 8]);

    final existingVec = FaceComparisonEngine.l2Normalize(
      List<double>.generate(192, (i) => i % 2 == 0 ? 1.0 : -0.4),
    );
    final distinctVec = FaceComparisonEngine.l2Normalize(
      List<double>.generate(192, (i) => i % 3 == 0 ? -1.0 : 0.6),
    );

    final existingSignature = FaceSignature(
      embedding: existingVec,
      landmarkRatios: const [0.50, 0.02],
    );
    final distinctSignature = FaceSignature(
      embedding: distinctVec,
      landmarkRatios: const [0.52, 0.03],
    );

    final store = InMemoryLocalAccountStore();
    final localService = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
    );

    final account1 = await localService.registerAccount(
      _buildValidRegistrationData(
        username: 'first_verified',
        email: 'first.verified@ridewise.app',
        mobileNumber: '09170001111',
      ),
    );
    await localService.saveIdentityVerification(
      accountId: account1.id,
      idDocumentType: IdDocumentType.philsys,
      idCardImage: existingIdFile,
      liveSelfieImage: existingLiveFile,
      similarityScore: 0.92,
      livenessVerified: true,
      idFaceEmbedding: existingVec.map((e) => e.toDouble()).toList(),
      liveFaceEmbedding: existingVec.map((e) => e.toDouble()).toList(),
    );

    final account2 = await localService.registerAccount(
      _buildValidRegistrationData(
        username: 'second_user',
        email: 'second.user@ridewise.app',
        mobileNumber: '09170002222',
      ),
    );

    final fakeFaceService = _FakeFaceVerificationService();
    late IdFaceCaptureResult nextIdCapture;
    late FaceVerificationResult nextLiveResult;

    await tester.pumpWidget(
      MaterialApp(
        home: FaceVerificationScreen(
          account: account2,
          faceVerificationService: fakeFaceService,
          accountRepository: localService,
          onSkip: () {},
          idPhotoCaptureLauncher: (_, __) async => nextIdCapture,
          liveFaceVerificationLauncher: (_, __, ___) async => nextLiveResult,
        ),
      ),
    );

    // 1. Re-encoded duplicate ID photo -> rejected with "Already Registered"
    nextIdCapture = IdFaceCaptureResult.success(
      idCardFile: reencodedSameIdFile,
      croppedFaceFile: reencodedSameIdFile,
      idCardSha256: 'different_sha_due_to_reencode',
      idCardDhash: FaceComparisonEngine.computeImageDhash(existingCardImg),
      signature: distinctSignature,
      detectedIdType: IdDocumentType.philsys,
    );
    await tester.tap(find.byKey(const Key('capture_id_photo_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('face_verification_warning_banner')), findsOneWidget);
    expect(find.text('Already Registered'), findsOneWidget);
    expect(
      find.textContaining('ID photo has already been registered before'),
      findsOneWidget,
    );
    expect(find.text('ID PHOTO CAPTURED'), findsNothing);
    expect((await localService.findAccountById(account2.id))!.identityVerification, isNull);

    // 2. Distinct ID photo but ID face matches existing account -> rejected
    nextIdCapture = IdFaceCaptureResult.success(
      idCardFile: distinctIdFile,
      croppedFaceFile: distinctIdFile,
      idCardDhash: FaceComparisonEngine.computeImageDhash(distinctCardImg),
      signature: existingSignature,
      detectedIdType: IdDocumentType.driversLicense,
    );
    await tester.tap(find.byKey(const Key('capture_id_photo_button')));
    await tester.pumpAndSettle();

    expect(find.text('Already Registered'), findsOneWidget);
    expect(
      find.textContaining('face has already been registered before'),
      findsOneWidget,
    );
    expect(find.text('ID PHOTO CAPTURED'), findsNothing);

    // 3. Distinct ID photo + distinct ID face -> accepted & whole ID saved immediately
    nextIdCapture = IdFaceCaptureResult.success(
      idCardFile: distinctIdFile,
      croppedFaceFile: distinctIdFile,
      idCardDhash: FaceComparisonEngine.computeImageDhash(distinctCardImg),
      signature: distinctSignature,
      detectedIdType: IdDocumentType.driversLicense,
    );
    await tester.tap(find.byKey(const Key('capture_id_photo_button')));
    await tester.pumpAndSettle();

    expect(find.text('ID PHOTO CAPTURED'), findsOneWidget);
    final savedAfterId = await localService.findAccountById(account2.id);
    expect(savedAfterId!.identityVerification, isNotNull);
    expect(savedAfterId.identityVerification!.idCardStoragePath, isNotEmpty);
    expect(savedAfterId.identityVerification!.isFullyVerified, isFalse);

    // 4. Live face scan matches existing account1 -> rejected & not marked verified
    nextLiveResult = FaceVerificationResult(
      isMatch: true,
      similarityScore: 0.90,
      livenessVerified: true,
      liveFaceFile: newLiveFile,
      liveSignature: existingSignature,
      statusLabel: 'Identity Verified',
      message: 'Matched',
    );
    await tester.tap(find.byKey(const Key('start_face_verification_button')));
    await tester.pumpAndSettle();

    expect(find.text('Already Registered'), findsOneWidget);
    expect(
      find.textContaining('face has already been registered before'),
      findsOneWidget,
    );
    expect(find.text('IDENTITY VERIFIED'), findsNothing);
    expect((await localService.findAccountById(account2.id))!.faceVerifiedAt, isNull);

    // 5. Same-account re-verification for account1 succeeds without self-conflict
    final selfCheck = await localService.checkDuplicateIdentity(
      accountId: account1.id,
      idCardSha256: savedAfterId.identityVerification?.idCardSha256 == null
          ? null
          : (await localService.findAccountById(account1.id))!
              .identityVerification!
              .idCardSha256,
      idCardDhash: FaceComparisonEngine.computeImageDhash(existingCardImg),
      idFaceEmbedding: existingVec.map((e) => e.toDouble()).toList(),
      liveFaceEmbedding: existingVec.map((e) => e.toDouble()).toList(),
    );
    expect(selfCheck.hasAnyConflict, isFalse);
  });

  testWidgets(
      'PersonalInfoScreen OCR autofill keeps ID data strictly transient without saving to LocalAccountService',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final localService = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
    );
    final existing = await localService.registerAccount(
      _buildValidRegistrationData(
        username: 'ocr_check',
        email: 'ocr.check@ridewise.app',
      ),
    );
    expect(existing.identityVerification, isNull);

    final registrationData = RegistrationData()..setRole(AccountRole.cyclist);
    await tester.pumpWidget(
      MaterialApp(
        home: PersonalInfoScreen(
          registrationData: registrationData,
          localAccountService: localService,
        ),
      ),
    );

    // Open Scan ID to Autofill -> verify no IdentityVerificationRecord is created
    await tester.tap(find.text('Scan ID to Autofill Information'));
    await tester.pumpAndSettle();
    expect(find.byType(IdSelectionScreen), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();

    final reloaded = await localService.findAccountById(existing.id);
    expect(reloaded!.identityVerification, isNull);
    expect(reloaded.faceVerifiedAt, isNull);
  });

  test('Pbkdf2PasswordHasher uses unique salts, 100k default iterations, and constant-time verify',
      () {
    final hasher = Pbkdf2PasswordHasher();
    expect(hasher.iterations, 100000);

    final hash1 = hasher.hash('RiderPass12!');
    final hash2 = hasher.hash('RiderPass12!');

    expect(hash1, startsWith('pbkdf2_sha256\$100000\$'));
    expect(hash2, startsWith('pbkdf2_sha256\$100000\$'));
    expect(hash1, isNot(equals(hash2)));
    expect(hash1.contains('RiderPass12!'), isFalse);

    expect(hasher.verify('RiderPass12!', hash1), isTrue);
    expect(hasher.verify('RiderPass12!', hash2), isTrue);
    expect(hasher.verify('WrongPass12!', hash1), isFalse);
    expect(hasher.verify('', hash1), isFalse);

    // Tampered or malformed hashes fail safely
    expect(hasher.verify('RiderPass12!', ''), isFalse);
    expect(hasher.verify('RiderPass12!', 'md5\$abc\$def'), isFalse);
    expect(hasher.verify('RiderPass12!', 'pbkdf2_sha256\$0\$aa\$bb'), isFalse);
    expect(
      hasher.verify('RiderPass12!', '${hash1.substring(0, hash1.length - 2)}AA'),
      isFalse,
    );

    // Multi-block derivation produces exact requested key length deterministically
    final derivedA = Pbkdf2PasswordHasher.pbkdf2HmacSha256(
      passwordBytes: 'secret'.codeUnits,
      salt: 'unique_salt'.codeUnits,
      iterations: 1000,
      keyLength: 40,
    );
    final derivedB = Pbkdf2PasswordHasher.pbkdf2HmacSha256(
      passwordBytes: 'secret'.codeUnits,
      salt: 'unique_salt'.codeUnits,
      iterations: 1000,
      keyLength: 40,
    );
    final derivedDifferentSalt = Pbkdf2PasswordHasher.pbkdf2HmacSha256(
      passwordBytes: 'secret'.codeUnits,
      salt: 'other_salt'.codeUnits,
      iterations: 1000,
      keyLength: 40,
    );
    expect(derivedA.length, 40);
    expect(derivedA, orderedEquals(derivedB));
    expect(derivedA, isNot(orderedEquals(derivedDifferentSalt)));
  });

  test('LocalAccountService separates accounts, credentials, and sessions with normalized email deduplication',
      () async {
    final store = InMemoryLocalAccountStore();
    final service = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
    );

    final cyclist = await service.registerAccount(
      _buildValidRegistrationData(
        role: AccountRole.cyclist,
        username: 'cyclist_one',
        email: 'Rider.One@Example.com',
      ),
    );
    final fitter = await service.registerAccount(
      _buildValidRegistrationData(
        role: AccountRole.fitter,
        username: 'fitter_one',
        email: 'Fitter.One@Example.com',
        mobileNumber: '0918 555 0199',
      ),
    );

    expect(cyclist.id, isNot(equals(fitter.id)));
    expect(store.rawEntries.containsKey('ridewise_registered_accounts_v1'), isTrue);
    expect(store.rawEntries.containsKey('ridewise_account_credentials_v1'), isTrue);
    expect(store.rawEntries.containsKey('ridewise_auth_session_v1'), isTrue);

    final accountsJson = store.rawEntries['ridewise_registered_accounts_v1']!;
    expect(accountsJson.contains('passwordHash'), isFalse);
    expect(accountsJson.contains('RiderPass12!'), isFalse);

    final credentialsJson = store.rawEntries['ridewise_account_credentials_v1']!;
    expect(credentialsJson.contains('RiderPass12!'), isFalse);
    expect(credentialsJson.contains('pbkdf2_sha256\$'), isTrue);

    // Normalized email duplicate check rejects whitespace/case variants
    expect(
      () => service.registerAccount(
        _buildValidRegistrationData(
          username: 'another_user',
          email: '  rider.one@example.com  ',
          mobileNumber: '0919 888 7777',
        ),
      ),
      throwsA(isA<DuplicateAccountException>()),
    );

    final found = await service.findAccountByEmail('  RIDER.ONE@example.com ');
    expect(found?.id, cyclist.id);
  });

  test('LocalAuthService verifies credentials, isolates Cyclist & Fitter accounts, and enforces session expiry',
      () async {
    var currentTime = DateTime(2026, 6, 1, 9, 0);
    final store = InMemoryLocalAccountStore();
    final accountService = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
      clock: () => currentTime,
    );
    final authService = LocalAuthService(localAccountService: accountService);

    final cyclist = await accountService.registerAccount(
      _buildValidRegistrationData(
        role: AccountRole.cyclist,
        username: 'cyclist_auth',
        email: 'cyclist.auth@ridewise.app',
      ),
    );
    final fitter = await accountService.registerAccount(
      RegistrationData()
        ..setRole(AccountRole.fitter)
        ..updatePersonalInfo(
          firstName: 'Sam',
          lastName: 'Fitter',
          username: 'fitter_auth',
          email: 'fitter.auth@ridewise.app',
          mobileNumber: '09185550100',
          dateOfBirth: DateTime(1990, 2, 14),
          gender: 'Man',
        )
        ..updateCredentials(
          password: 'FitterSecret1!',
          confirmPassword: 'FitterSecret1!',
          acceptedTerms: true,
        ),
    );
    await authService.signOut();

    // Validation & rejection checks
    expect((await authService.signIn(email: '', password: 'x')).success, isFalse);
    expect(
      (await authService.signIn(email: 'not-an-email', password: 'x')).success,
      isFalse,
    );
    expect(
      (await authService.signIn(
        email: 'cyclist.auth@ridewise.app',
        password: '',
      )).success,
      isFalse,
    );
    expect(
      (await authService.signIn(
        email: 'missing@ridewise.app',
        password: 'RiderPass12!',
      )).success,
      isFalse,
    );
    expect(
      (await authService.signIn(
        email: 'cyclist.auth@ridewise.app',
        password: 'WrongPassword1!',
      )).success,
      isFalse,
    );

    // Valid Cyclist login loads Cyclist profile & session (7d default)
    final cyclistLogin = await authService.signIn(
      email: '  CYCLIST.AUTH@ridewise.app ',
      password: 'RiderPass12!',
      rememberMe: false,
    );
    expect(cyclistLogin.success, isTrue);
    expect(cyclistLogin.account?.id, cyclist.id);
    expect(cyclistLogin.account?.accountType, AccountRole.cyclist);
    expect(
      cyclistLogin.session?.expiresAt,
      currentTime.add(LocalAccountService.defaultSessionDuration),
    );

    // Valid Fitter login loads Fitter profile & rememberMe session (30d)
    final fitterLogin = await authService.signIn(
      email: 'fitter.auth@ridewise.app',
      password: 'FitterSecret1!',
      rememberMe: true,
    );
    expect(fitterLogin.success, isTrue);
    expect(fitterLogin.account?.id, fitter.id);
    expect(fitterLogin.account?.accountType, AccountRole.fitter);
    expect(
      fitterLogin.session?.expiresAt,
      currentTime.add(LocalAccountService.rememberMeSessionDuration),
    );
    expect((await authService.restoreAuthenticatedAccount())?.id, fitter.id);

    // Advance clock past 30 days -> session expires and clears automatically
    currentTime = currentTime.add(const Duration(days: 31));
    expect(await authService.getActiveSession(), isNull);
    expect(await authService.restoreAuthenticatedAccount(), isNull);
  });

  test('LocalAuthService password recovery enforces expiry, attempt lockout, hashed codes, session invalidation, and storage failure checks',
      () async {
    var currentTime = DateTime(2026, 6, 1, 10, 0);
    final failingStore = _FailingWriteStore();
    final accountService = LocalAccountService(
      store: failingStore,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
      clock: () => currentTime,
    );
    final authService = LocalAuthService(localAccountService: accountService);

    final registered = await accountService.registerAccount(
      _buildValidRegistrationData(
        role: AccountRole.cyclist,
        username: 'recovery_rider',
        email: 'recover@ridewise.app',
      ),
    );
    final initialSession = await authService.getActiveSession();
    expect(initialSession, isNotNull);

    // Unregistered email cannot start recovery
    final missingRecovery = await authService.startLocalPasswordRecovery(
      email: 'nobody@ridewise.app',
    );
    expect(missingRecovery.success, isFalse);

    // Start recovery -> code generated and stored ONLY as hash
    final challengeResult = await authService.startLocalPasswordRecovery(
      email: 'RECOVER@ridewise.app',
    );
    expect(challengeResult.success, isTrue);
    final code1 = challengeResult.developmentRecoveryCode!;
    expect(code1.length, 6);
    expect(
      failingStore.rawEntries['ridewise_recovery_challenges_v1']!.contains(code1),
      isFalse,
    );

    // Expiry enforcement
    currentTime = currentTime.add(const Duration(minutes: 6));
    final expiredVerify = await authService.verifyRecoveryCode(
      email: 'recover@ridewise.app',
      code: code1,
    );
    expect(expiredVerify.success, isFalse);
    expect(expiredVerify.isExpired, isTrue);

    // Regenerate fresh challenge and test attempt lockout (5 wrong attempts)
    final challenge2 = await authService.startLocalPasswordRecovery(
      email: 'recover@ridewise.app',
    );
    final code2 = challenge2.developmentRecoveryCode!;
    for (var attempt = 1; attempt <= 5; attempt++) {
      final wrong = await authService.verifyRecoveryCode(
        email: 'recover@ridewise.app',
        code: code2 == '000000' ? '999999' : '000000',
      );
      expect(wrong.success, isFalse);
      if (attempt < 5) {
        expect(wrong.isLockedOut, isFalse);
        expect(wrong.remainingAttempts, 5 - attempt);
      } else {
        expect(wrong.isLockedOut, isTrue);
        expect(wrong.remainingAttempts, 0);
      }
    }

    // Even the real code is rejected after lockout
    final postLockout = await authService.verifyRecoveryCode(
      email: 'recover@ridewise.app',
      code: code2,
    );
    expect(postLockout.success, isFalse);
    expect(postLockout.isLockedOut, isTrue);

    // Generate third challenge and verify cleanly
    final challenge3 = await authService.startLocalPasswordRecovery(
      email: 'recover@ridewise.app',
    );
    final code3 = challenge3.developmentRecoveryCode!;
    final verified = await authService.verifyRecoveryCode(
      email: 'recover@ridewise.app',
      code: code3,
    );
    expect(verified.success, isTrue);

    // Simulate credential write failure -> resetPassword MUST fail, not report success
    failingStore.failWriteKeys.add('ridewise_account_credentials_v1');
    final failedReset = await authService.resetPassword(
      email: 'recover@ridewise.app',
      newPassword: 'NewSecurePass1!',
      confirmPassword: 'NewSecurePass1!',
    );
    expect(failedReset.success, isFalse);
    failingStore.failWriteKeys.clear();

    // Perform actual reset -> succeeds, invalidates existing session, preserves profile
    final succeededReset = await authService.resetPassword(
      email: 'recover@ridewise.app',
      newPassword: 'NewSecurePass1!',
      confirmPassword: 'NewSecurePass1!',
    );
    expect(succeededReset.success, isTrue);
    expect(await authService.getActiveSession(), isNull);

    // Old password rejected; new password accepted; profile intact
    expect(
      (await authService.signIn(
        email: 'recover@ridewise.app',
        password: 'RiderPass12!',
      )).success,
      isFalse,
    );
    final newLogin = await authService.signIn(
      email: 'recover@ridewise.app',
      password: 'NewSecurePass1!',
    );
    expect(newLogin.success, isTrue);
    expect(newLogin.account?.id, registered.id);
    expect(newLogin.account?.firstName, registered.firstName);
    expect(newLogin.account?.lastName, registered.lastName);
    expect(newLogin.account?.username, registered.username);
    expect(newLogin.account?.mobileNumber, registered.mobileNumber);
    expect(newLogin.account?.accountType, AccountRole.cyclist);
  });

  testWidgets(
      'RideWiseApp persists sessions across restarts, isolates Cyclist vs Fitter dashboards, and enforces SignIn validation',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final hasher = Pbkdf2PasswordHasher(iterations: 10000);

    LocalAccountService createAccountService() =>
        LocalAccountService(store: store, passwordHasher: hasher);

    // 1. Register a Cyclist through the UI
    await tester.pumpWidget(
      RideWiseApp(localAccountService: createAccountService()),
    );
    await tester.tap(find.text('Get Started'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text("I'm a Cyclist"));
    await tester.tap(find.text("I'm a Cyclist"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final cyclistPersonalFields = find.byType(TextField);
    await tester.enterText(cyclistPersonalFields.at(0), 'Clara');
    await tester.enterText(cyclistPersonalFields.at(1), 'Reyes');
    await tester.enterText(cyclistPersonalFields.at(2), 'clararides');
    await tester.enterText(cyclistPersonalFields.at(3), 'clara@ridewise.app');
    await tester.enterText(cyclistPersonalFields.at(4), '09171112233');
    await tester.tap(cyclistPersonalFields.at(5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Gender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Woman').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final cyclistCredFields = find.byType(TextField);
    await tester.enterText(cyclistCredFields.at(0), 'ClaraPass12!');
    await tester.enterText(cyclistCredFields.at(1), 'ClaraPass12!');
    await tester.tap(find.byKey(const Key('credentials_terms_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip for Now'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to the App'));
    await tester.pumpAndSettle();

    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('YOUR NEXT CHAPTER'), findsOneWidget);
    expect(find.byKey(const Key('landing_dashboard_role_tag')), findsNothing);
    expect(find.text('CYCLIST'), findsNothing);
    expect(find.text('CYCLIST READY'), findsNothing);
    expect(find.text('Welcome,\nClara Reyes'), findsOneWidget);
    expect(find.text('Create or build a bike'), findsOneWidget);

    // 2. Simulate app restart with active session -> restores Cyclist LandingScreen
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      RideWiseApp(localAccountService: createAccountService()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('Welcome,\nClara Reyes'), findsOneWidget);
    expect(find.byKey(const Key('landing_dashboard_role_tag')), findsNothing);
    expect(find.text('CYCLIST'), findsNothing);

    // 3. Log out -> navigates to SignInScreen; restart opens SignInScreen (not Landing)
    await tester.tap(find.byKey(const Key('landing_logout_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      RideWiseApp(localAccountService: createAccountService()),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byType(LandingScreen), findsNothing);

    // 4. Register a second account (Bicycle Fitter) from SignInScreen
    await tester.tap(find.byKey(const Key('sign_in_create_account_button')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text("I'm a Bicycle Fitter"));
    await tester.tap(find.text("I'm a Bicycle Fitter"));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final fitterPersonalFields = find.byType(TextField);
    await tester.enterText(fitterPersonalFields.at(0), 'Marco');
    await tester.enterText(fitterPersonalFields.at(1), 'Vega');
    await tester.enterText(fitterPersonalFields.at(2), 'marcovega');
    await tester.enterText(fitterPersonalFields.at(3), 'marco@fitlab.app');
    await tester.enterText(fitterPersonalFields.at(4), '09182223344');
    await tester.tap(fitterPersonalFields.at(5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Gender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Man').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    final fitterCredFields = find.byType(TextField);
    await tester.enterText(fitterCredFields.at(0), 'MarcoFit123!');
    await tester.enterText(fitterCredFields.at(1), 'MarcoFit123!');
    await tester.tap(find.byKey(const Key('credentials_terms_checkbox')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip for Now'));
    await tester.pumpAndSettle();

    // Fill studio details (1 of 2) then skip or complete
    await tester.enterText(
      find.byKey(const Key('pro_display_name_field')),
      'Marco Vega · Master Fitter',
    );
    await tester.enterText(
      find.byKey(const Key('pro_shop_name_field')),
      'Vega Biomechanics Lab',
    );
    await tester.enterText(
      find.byKey(const Key('pro_business_address_field')),
      '42 Ayala Ave, Makati',
    );
    await tester.tap(find.byKey(const Key('pro_registration_continue_button')));
    await tester.pumpAndSettle();

    // Submit minimal professional details (2 of 2)
    await tester.tap(find.byKey(const Key('pro_submit_for_review_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('pro_explore_app_button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue to the App'));
    await tester.pumpAndSettle();

    // Fitter dashboard is distinct from Cyclist dashboard
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('YOUR NEXT CHAPTER'), findsOneWidget);
    expect(find.byKey(const Key('landing_dashboard_role_tag')), findsNothing);
    expect(find.text('BICYCLE FITTER'), findsNothing);
    expect(find.text('FITTER READY'), findsNothing);
    expect(find.text('Welcome,\nMarco Vega · Master Fitter'), findsOneWidget);
    expect(find.text('Manage fitting practice'), findsOneWidget);
    expect(find.text('Create or build a bike'), findsNothing);

    // 5. Log out -> test wrong password, unregistered email, then Cyclist login
    await tester.tap(find.byKey(const Key('landing_logout_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_email_field')),
        matching: find.byType(TextField),
      ),
      'unknown@ridewise.app',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_password_field')),
        matching: find.byType(TextField),
      ),
      'ClaraPass12!',
    );
    await tester.tap(find.byKey(const Key('sign_in_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign_in_error_banner')), findsOneWidget);
    expect(find.byType(LandingScreen), findsNothing);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_email_field')),
        matching: find.byType(TextField),
      ),
      'clara@ridewise.app',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_password_field')),
        matching: find.byType(TextField),
      ),
      'WrongPass99!',
    );
    await tester.tap(find.byKey(const Key('sign_in_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign_in_error_banner')), findsOneWidget);
    expect(find.byType(LandingScreen), findsNothing);

    // Sign in as Cyclist -> loads Cyclist dashboard cleanly without Fitter data
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_password_field')),
        matching: find.byType(TextField),
      ),
      'ClaraPass12!',
    );
    await tester.tap(find.byKey(const Key('sign_in_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('YOUR NEXT CHAPTER'), findsOneWidget);
    expect(find.byKey(const Key('landing_dashboard_role_tag')), findsNothing);
    expect(find.text('CYCLIST'), findsNothing);
    expect(find.text('Welcome back,\nClara Reyes'), findsOneWidget);
    expect(find.text('Create or build a bike'), findsOneWidget);
    expect(find.text('Manage fitting practice'), findsNothing);
  });

  testWidgets(
      'ForgotPasswordScreen completes local recovery, rejects old password, accepts new password, and preserves account data',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final accountService = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
    );
    await accountService.registerAccount(
      _buildValidRegistrationData(
        role: AccountRole.cyclist,
        username: 'alex_recovery',
        email: 'alex.recovery@ridewise.app',
      ),
    );
    await accountService.clearSession();

    await tester.pumpWidget(
      RideWiseApp(localAccountService: accountService),
    );
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('sign_in_forgot_password_button')));
    await tester.pumpAndSettle();
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);

    // Invalid email & unregistered email errors
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_email_field')),
        matching: find.byType(TextField),
      ),
      'invalid-email',
    );
    await tester.tap(find.byKey(const Key('forgot_identify_button')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid email address'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_email_field')),
        matching: find.byType(TextField),
      ),
      'notregistered@ridewise.app',
    );
    await tester.tap(find.byKey(const Key('forgot_identify_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forgot_error_banner')), findsOneWidget);

    // Valid registered email -> proceeds to development-only local recovery
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_email_field')),
        matching: find.byType(TextField),
      ),
      'ALEX.RECOVERY@ridewise.app',
    );
    await tester.tap(find.byKey(const Key('forgot_identify_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('forgot_dev_disclaimer_card')), findsOneWidget);
    expect(find.textContaining('No email or OTP was sent'), findsOneWidget);
    expect(
      find.textContaining('does not verify ownership of the email address'),
      findsOneWidget,
    );

    final generatedCodeWidget = tester.widget<SelectableText>(
      find.byKey(const Key('forgot_generated_code_text')),
    );
    final generatedCode = generatedCodeWidget.data!;
    expect(generatedCode.length, 6);

    // Plaintext code is NOT persisted in storage
    expect(
      store.rawEntries.values.join(' ').contains(generatedCode),
      isFalse,
    );

    // Wrong code decrements remaining attempts
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_code_field')),
        matching: find.byType(TextField),
      ),
      generatedCode == '111111' ? '222222' : '111111',
    );
    await tester.tap(find.byKey(const Key('forgot_verify_code_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forgot_error_banner')), findsOneWidget);
    expect(find.textContaining('4 attempts remaining'), findsOneWidget);

    // Enter valid generated code -> New Password step
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_code_field')),
        matching: find.byType(TextField),
      ),
      generatedCode,
    );
    await tester.tap(find.byKey(const Key('forgot_verify_code_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('forgot_new_password_field')), findsOneWidget);

    // Empty / weak / mismatched password validation
    await tester.tap(find.byKey(const Key('forgot_reset_password_button')));
    await tester.pumpAndSettle();
    expect(find.text('Password is required'), findsOneWidget);
    expect(find.text('Please confirm your password'), findsOneWidget);

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_new_password_field')),
        matching: find.byType(TextField),
      ),
      'UpdatedPass99!',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_confirm_password_field')),
        matching: find.byType(TextField),
      ),
      'Mismatch99!',
    );
    await tester.tap(find.byKey(const Key('forgot_reset_password_button')));
    await tester.pumpAndSettle();
    expect(find.text('Passwords do not match'), findsOneWidget);

    // Matching valid password -> completes reset
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_confirm_password_field')),
        matching: find.byType(TextField),
      ),
      'UpdatedPass99!',
    );
    await tester.tap(find.byKey(const Key('forgot_reset_password_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forgot_success_view')), findsOneWidget);

    // Return to SignInScreen
    await tester.tap(find.byKey(const Key('forgot_back_to_signin_button')));
    await tester.pumpAndSettle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.byKey(const Key('sign_in_status_banner')), findsOneWidget);

    // Old password rejected
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_password_field')),
        matching: find.byType(TextField),
      ),
      'RiderPass12!',
    );
    await tester.tap(find.byKey(const Key('sign_in_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sign_in_error_banner')), findsOneWidget);
    expect(find.byType(LandingScreen), findsNothing);

    // New password logs in and preserves original profile
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('sign_in_password_field')),
        matching: find.byType(TextField),
      ),
      'UpdatedPass99!',
    );
    await tester.tap(find.byKey(const Key('sign_in_submit_button')));
    await tester.pumpAndSettle();
    expect(find.byType(LandingScreen), findsOneWidget);
    expect(find.text('Welcome back,\nAlex Morgan'), findsOneWidget);
  });

  testWidgets(
      'ForgotPasswordScreen displays error and avoids success view when local credential save fails',
      (WidgetTester tester) async {
    final store = _FailingWriteStore();
    final accountService = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
    );
    await accountService.registerAccount(
      _buildValidRegistrationData(
        username: 'fail_save_user',
        email: 'failsave@ridewise.app',
      ),
    );
    await accountService.clearSession();
    final authService = LocalAuthService(localAccountService: accountService);

    await tester.pumpWidget(
      MaterialApp(
        home: ForgotPasswordScreen(authService: authService),
      ),
    );

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_email_field')),
        matching: find.byType(TextField),
      ),
      'failsave@ridewise.app',
    );
    await tester.tap(find.byKey(const Key('forgot_identify_button')));
    await tester.pumpAndSettle();

    final code = tester
        .widget<SelectableText>(
          find.byKey(const Key('forgot_generated_code_text')),
        )
        .data!;
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_code_field')),
        matching: find.byType(TextField),
      ),
      code,
    );
    await tester.tap(find.byKey(const Key('forgot_verify_code_button')));
    await tester.pumpAndSettle();

    store.failWriteKeys.add('ridewise_account_credentials_v1');

    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_new_password_field')),
        matching: find.byType(TextField),
      ),
      'NewValidPass1!',
    );
    await tester.enterText(
      find.descendant(
        of: find.byKey(const Key('forgot_confirm_password_field')),
        matching: find.byType(TextField),
      ),
      'NewValidPass1!',
    );
    await tester.tap(find.byKey(const Key('forgot_reset_password_button')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('forgot_success_view')), findsNothing);
    expect(find.byKey(const Key('forgot_error_banner')), findsOneWidget);
  });

  testWidgets(
      'AccountCredentialsScreen highlights only clickable legal links, opens sheets, aligns checkbox, and wraps cleanly',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final registrationService = LocalRegistrationService(
      localAccountService: LocalAccountService(store: store),
    );
    final registrationData = RegistrationData()
      ..setRole(AccountRole.cyclist);

    tester.view.physicalSize = const Size(900, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        home: AccountCredentialsScreen(
          registrationData: registrationData,
          registrationService: registrationService,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final termsRichText = find.byWidgetPredicate(
      (w) =>
          w is RichText &&
          w.text.toPlainText() ==
              'I agree to the Terms and Conditions and have read the Privacy Policy.',
    );
    expect(termsRichText, findsOneWidget);

    final richTextWidget = tester.widget<RichText>(termsRichText);
    final rootSpan = richTextWidget.text as TextSpan;
    final spans = rootSpan.children!.cast<TextSpan>();

    // Only Terms and Conditions and Privacy Policy have recognizers and underline
    expect(spans[0].text, 'I agree to the ');
    expect(spans[0].recognizer, isNull);
    expect(spans[1].text, 'Terms and Conditions');
    expect(spans[1].recognizer, isNotNull);
    expect(spans[1].style?.decoration, TextDecoration.underline);
    expect(spans[2].text, ' and have read the ');
    expect(spans[2].recognizer, isNull);
    expect(spans[3].text, 'Privacy Policy');
    expect(spans[3].recognizer, isNotNull);
    expect(spans[3].style?.decoration, TextDecoration.underline);
    expect(spans[4].text, '.');
    expect(spans[4].recognizer, isNull);

    // Wide screen stays on 1 line; checkbox aligns with first line
    final checkboxRect =
        tester.getRect(find.byKey(const Key('credentials_terms_checkbox')));
    final textRect = tester.getRect(termsRichText);
    expect(textRect.height, lessThanOrEqualTo(24));
    expect((checkboxRect.top - textRect.top).abs(), lessThanOrEqualTo(2.0));

    // Clicking Terms and Conditions opens Terms sheet
    (spans[1].recognizer as dynamic).onTap();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legal_document_sheet')), findsOneWidget);
    expect(find.text('LEGAL · TERMS'), findsOneWidget);
    await tester.tap(find.byKey(const Key('legal_document_done_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legal_document_sheet')), findsNothing);

    // Clicking Privacy Policy opens Privacy sheet
    (spans[3].recognizer as dynamic).onTap();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legal_document_sheet')), findsOneWidget);
    expect(find.text('LEGAL · PRIVACY'), findsOneWidget);
    await tester.tap(find.byKey(const Key('legal_document_close_button')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('legal_document_sheet')), findsNothing);
  });

  testWidgets(
      'PersonalInfoScreen warns on duplicate username, email, and mobile number before advancing',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final accountService = LocalAccountService(
      store: store,
      passwordHasher: Pbkdf2PasswordHasher(iterations: 10000),
    );
    await accountService.registerAccount(
      _buildValidRegistrationData(
        username: 'existinguser',
        email: 'existing@ridewise.app',
        mobileNumber: '09171234567',
      ),
    );
    await accountService.clearSession();

    final registrationData = RegistrationData()..setRole(AccountRole.cyclist);
    var continued = false;

    await tester.pumpWidget(
      MaterialApp(
        home: PersonalInfoScreen(
          registrationData: registrationData,
          localAccountService: accountService,
          onContinue: () => continued = true,
        ),
      ),
    );

    final textFields = find.byType(TextField);
    await tester.enterText(textFields.at(0), 'Jamie');
    await tester.enterText(textFields.at(1), 'Cruz');
    await tester.enterText(textFields.at(2), 'ExistingUser');
    await tester.enterText(textFields.at(3), 'EXISTING@ridewise.app');
    await tester.enterText(textFields.at(4), '09171234567');
    await tester.tap(textFields.at(5));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select Gender'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Woman').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(continued, isFalse);
    expect(
      find.text(
        'That username is already registered on this device. Please choose another.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'An account with this email address already exists on this device.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'An account with this mobile number already exists on this device.',
      ),
      findsOneWidget,
    );

    // Change all three to unique values -> advances cleanly
    await tester.enterText(textFields.at(2), 'freshuser');
    await tester.enterText(textFields.at(3), 'fresh@ridewise.app');
    await tester.enterText(textFields.at(4), '09189998877');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(continued, isTrue);
  });

  testWidgets('AccountCredentialsScreen enforces 12-character password minimum',
      (WidgetTester tester) async {
    final store = InMemoryLocalAccountStore();
    final registrationService = LocalRegistrationService(
      localAccountService: LocalAccountService(store: store),
    );
    final registrationData = RegistrationData()
      ..setRole(AccountRole.cyclist);

    await tester.pumpWidget(
      MaterialApp(
        home: AccountCredentialsScreen(
          registrationData: registrationData,
          registrationService: registrationService,
        ),
      ),
    );

    expect(find.text('At least 12 characters'), findsOneWidget);
    expect(find.text('At least 8 characters'), findsNothing);

    final fields = find.byType(TextField);
    // 11 characters -> rejected
    await tester.enterText(fields.at(0), 'ShortPass1!');
    await tester.enterText(fields.at(1), 'ShortPass1!');
    await tester.tap(find.byKey(const Key('credentials_terms_checkbox')));
    await tester.pumpAndSettle();
    expect(AuthValidation.hasMinLength('ShortPass1!'), isFalse);

    // 12 characters -> accepted
    await tester.enterText(fields.at(0), 'LongerPass1!');
    await tester.enterText(fields.at(1), 'LongerPass1!');
    await tester.pumpAndSettle();
    expect(AuthValidation.hasMinLength('LongerPass1!'), isTrue);
    expect(find.text('Good password'), findsOneWidget);
  });
}

class _FailingWriteStore extends InMemoryLocalAccountStore {
  final Set<String> failWriteKeys = {};

  @override
  Future<bool> writeString(String key, String value) async {
    if (failWriteKeys.contains(key)) {
      return false;
    }
    return super.writeString(key, value);
  }
}

class _FakeFaceVerificationService implements FaceVerificationService {
  final List<String> clearedPaths = [];

  @override
  Future<void> clearTemporaryFiles(List<File?> files) async {
    for (final file in files) {
      if (file != null) {
        clearedPaths.add(file.path);
      }
    }
  }

  @override
  Future<void> dispose() async {}

  @override
  Future<IdFaceCaptureResult> extractIdFace(
    File capturedIdImage, {
    Rect? normalizedCardRect,
  }) async {
    return IdFaceCaptureResult.failure('Not used in launcher test');
  }

  @override
  Future<FaceVerificationResult> verifyLiveFace({
    required IdFaceCaptureResult idFace,
    required File liveSelfieImage,
    bool livenessVerified = false,
  }) async {
    return FaceVerificationResult.error('Not used in launcher test');
  }
}

class _FakeProfessionalDocumentPicker implements ProfessionalDocumentPicker {
  final List<DocumentPickResult> certResults;
  final List<DocumentPickResult> supportingResults;
  int _certCall = 0;
  int _supportingCall = 0;

  _FakeProfessionalDocumentPicker({
    required this.certResults,
    required this.supportingResults,
  });

  @override
  Future<DocumentPickResult> pickCertifications() async {
    if (_certCall >= certResults.length) {
      return const DocumentPickResult(cancelled: true);
    }
    return certResults[_certCall++];
  }

  @override
  Future<DocumentPickResult> pickSupportingDocuments() async {
    if (_supportingCall >= supportingResults.length) {
      return const DocumentPickResult(cancelled: true);
    }
    return supportingResults[_supportingCall++];
  }
}

class _FailingIdentityRepo implements AccountRepository {
  final AccountRepository delegate;
  bool shouldFailSaveIdentity = true;
  bool shouldFailSaveIdCapture = false;

  _FailingIdentityRepo({required this.delegate});

  @override
  Future<LocalAccount?> fetchAccountById(String accountId) =>
      delegate.fetchAccountById(accountId);

  @override
  Future<void> markFaceVerified(String accountId) =>
      delegate.markFaceVerified(accountId);

  @override
  Future<DuplicateIdentityCheckResult> checkDuplicateIdentity({
    required String accountId,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
    List<double>? liveFaceEmbedding,
  }) =>
      delegate.checkDuplicateIdentity(
        accountId: accountId,
        idCardSha256: idCardSha256,
        idCardDhash: idCardDhash,
        idFaceEmbedding: idFaceEmbedding,
        liveFaceEmbedding: liveFaceEmbedding,
      );

  @override
  Future<LocalAccount> saveIdDocumentCapture({
    required String accountId,
    required IdDocumentType? idDocumentType,
    required File idCardImage,
    File? croppedIdFaceImage,
    String? idCardSha256,
    String? idCardDhash,
    List<double>? idFaceEmbedding,
  }) {
    if (shouldFailSaveIdCapture) {
      throw const AccountRepositoryException(
        'Simulated ID capture upload failure.',
      );
    }
    return delegate.saveIdDocumentCapture(
      accountId: accountId,
      idDocumentType: idDocumentType,
      idCardImage: idCardImage,
      croppedIdFaceImage: croppedIdFaceImage,
      idCardSha256: idCardSha256,
      idCardDhash: idCardDhash,
      idFaceEmbedding: idFaceEmbedding,
    );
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
  }) {
    if (shouldFailSaveIdentity) {
      throw const AccountRepositoryException(
        'Simulated database upload failure. Tap Retry Save & Continue.',
      );
    }
    return delegate.saveIdentityVerification(
      accountId: accountId,
      idDocumentType: idDocumentType,
      idCardImage: idCardImage,
      croppedIdFaceImage: croppedIdFaceImage,
      liveSelfieImage: liveSelfieImage,
      similarityScore: similarityScore,
      livenessVerified: livenessVerified,
      idCardSha256: idCardSha256,
      idCardDhash: idCardDhash,
      idFaceEmbedding: idFaceEmbedding,
      liveFaceEmbedding: liveFaceEmbedding,
    );
  }

  @override
  Future<LocalAccount> saveProfessionalRegistration({
    required String accountId,
    required RegistrationData data,
  }) =>
      delegate.saveProfessionalRegistration(accountId: accountId, data: data);

  @override
  Future<LocalAccount> upgradeAccountRoles({
    required String accountId,
    required List<AccountRole> targetRoles,
  }) =>
      delegate.upgradeAccountRoles(
        accountId: accountId,
        targetRoles: targetRoles,
      );
}
