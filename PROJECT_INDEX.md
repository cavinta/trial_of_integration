# RideWise Project Index

## 1. Project Structure
- Entry point: `lib/main.dart` (app root, DI wiring, imperative routing).
- `lib/config/` — Supabase environment config.
- `lib/models/` — Account, role, permission, auth, registration, ID, and face models.
- `lib/services/` — Abstract interfaces, offline services, OCR, face verification, and pickers.
- `lib/services/supabase/` — Supabase auth, registration, repository, and error mapping.
- `lib/screens/` — Welcome, registration, `auth/`, `onboarding/`, and `home/` screens.
- `lib/widgets/` — Shared UI widgets, illustrations, and `home/` components.
- `lib/theme/` — `app_colors.dart`, `app_typography.dart`.
- `lib/utils/` — `philippine_phone_utils.dart`.
- `assets/` — `svg/`, `images/`, `icon/`, `models/mobilefacenet.tflite`.
- `supabase/` — `supabase/README.md` and SQL `supabase/migrations/` (`001`–`006`; `006_structured_address.sql` adds Province/City/Barangay + street/unit columns for personal and fitter profiles and updates the signup trigger).
- `test/` — `widget_test.dart`, `supabase_integration_test.dart`, `aspirant_and_multirole_test.dart`.
- Run with Supabase: `--dart-define-from-file=.env.json` (template: `.env.example.json`); without it, the app uses offline local mode.

## 2. Feature-to-File Directory
- **Entry & Routing**: `lib/main.dart` — Imperative slide routes plus `/email-verified`; no router package.
- **Auth & Recovery**: `lib/services/auth_service.dart`; `lib/services/supabase/supabase_auth_service.dart`, `lib/screens/auth/sign_in_screen.dart`, `lib/screens/auth/forgot_password_screen.dart`, `lib/screens/auth/email_verification_screen.dart`, `lib/screens/auth/email_link_verified_screen.dart` — Sign-in, recovery, and email-link verification.
- **Registration & Multi-Role**: `lib/services/registration_service.dart`; `lib/services/supabase/supabase_registration_service.dart`, `lib/models/registration_data.dart` (internals `unknown`), `lib/models/philippine_address.dart`, `lib/services/philippine_location_service.dart`, `lib/widgets/searchable_location_field.dart`, `lib/widgets/philippine_address_picker.dart`, `lib/screens/welcome_screen.dart`, `lib/screens/choose_account_screen.dart`, `lib/screens/personal_info_screen.dart`, `lib/screens/account_credentials_screen.dart`, `lib/screens/onboarding/registration_success_screen.dart`, `lib/screens/onboarding/professional_registration_screen.dart`, `lib/screens/onboarding/professional_details_screen.dart`, `lib/screens/onboarding/professional_submission_success_screen.dart`, `lib/screens/onboarding/next_onboarding_screen.dart` — Role selection, signup, PSGC cascading address picker, and fitter onboarding.
- **State Management**: `lib/main.dart` — `StatefulWidget` state and constructor-injected services; no state package.
- **Offline Storage**: `lib/services/local_account_service.dart`; `lib/services/password_hasher.dart`, `lib/models/local_account.dart` — Local persistence/auth fallback (internals `unknown`).
- **Supabase Backend**: `lib/config/supabase_config.dart`; `lib/services/account_repository.dart`, `lib/services/supabase/supabase_account_repository.dart`, `lib/services/supabase/supabase_error_mapper.dart`, `supabase/README.md`, `supabase/migrations/001_initial_schema.sql`, `supabase/migrations/002_grant_table_privileges.sql`, `supabase/migrations/003_identity_verification_storage.sql`, `supabase/migrations/004_identity_dedup_and_id_capture.sql`, `supabase/migrations/005_profile_address.sql`, `supabase/migrations/006_structured_address.sql` — Schema, RLS, storage, dedup, and structured address.
- **ID OCR & Face Verification**: `lib/services/face_verification_service.dart`; `lib/services/ocr_service.dart`, `lib/services/document_picker_service.dart`, `lib/services/professional_document_picker_service.dart`, `lib/models/face_verification_models.dart`, `lib/models/extracted_id_data.dart`, `lib/models/id_document_type.dart`, `assets/models/mobilefacenet.tflite`, `lib/screens/onboarding/id_selection_screen.dart`, `lib/screens/onboarding/document_capture_screen.dart`, `lib/screens/onboarding/document_processing_screen.dart`, `lib/screens/onboarding/id_face_capture_screen.dart`, `lib/screens/onboarding/face_verification_screen.dart`, `lib/screens/onboarding/live_face_verification_screen.dart` — On-device ML Kit OCR/detection and TFLite embeddings.
- **Core Home & Permissions**: `lib/screens/home/landing_screen.dart`; `lib/models/account_permissions.dart`, `lib/models/onboarding_option.dart`, `lib/widgets/home/landing_sidebar.dart`, `lib/widgets/home/landing_option_card.dart` — Role-gated home options.
- **External APIs**: Supabase; PSGC API (`https://psgc.gitlab.io/api`, cached via `SharedPreferences` in `PsgcLocationService`).
- **Unclassified Files**: `lib/screens/home/main.txt`, `lib/screens/blank_landing_screen.dart` — Purpose `unknown`.

## 3. Key Relationships
- `lib/main.dart` wires Supabase or local implementations for `AuthService`, `RegistrationService`, `AccountRepository`, and `RegistrationAvailabilityChecker` from `SupabaseConfig`.
- `RegistrationData` flows through registration and fitter route hosts in `lib/main.dart` into `LocalAccount`.
- `AccountRepository` persists profiles, roles, fitter documents, and identity verification across both backends.
- `OcrService` and `FaceVerificationService` run on-device and supply verification outputs to `AccountRepository`.
- `AccountPermissions` maps roles to permissions consumed by `LandingScreen`.

## 4. Future Agent Rules
- Read `PROJECT_INDEX.md` before searching the codebase, and inspect only files needed for the task.
- Treat source code as authoritative; if a path is missing or refactored, search directly.
- Update only affected entries when major files, features, or architecture change—skip minor UI, text, or bug fixes, and never regenerate the whole file.
