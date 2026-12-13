import 'account_permissions.dart';
import 'face_verification_models.dart';
import 'philippine_address.dart';
import 'professional_document.dart';
import 'registration_data.dart';

class AspirantProfile {
  final DateTime createdAt;

  const AspirantProfile({
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'createdAt': createdAt.toIso8601String(),
      };

  factory AspirantProfile.fromJson(Map<String, dynamic> json) {
    return AspirantProfile(
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class CyclistProfile {
  final DateTime createdAt;

  const CyclistProfile({
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'createdAt': createdAt.toIso8601String(),
      };

  factory CyclistProfile.fromJson(Map<String, dynamic> json) {
    return CyclistProfile(
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
    );
  }
}

class BicycleFitterProfile {
  final String? professionalDisplayName;
  final String? shopOrBusinessName;
  final String? businessAddress;
  final String? businessProvince;
  final String? businessProvinceCode;
  final String? businessCityMunicipality;
  final String? businessCityMunicipalityCode;
  final String? businessBarangay;
  final String? businessBarangayCode;
  final String? businessStreetAddress;
  final String? yearsOfExperience;
  final String? specialization;
  final List<ProfessionalDocument> certifications;
  final List<ProfessionalDocument> supportingDocuments;
  final bool professionalSubmitted;

  const BicycleFitterProfile({
    this.professionalDisplayName,
    this.shopOrBusinessName,
    this.businessAddress,
    this.businessProvince,
    this.businessProvinceCode,
    this.businessCityMunicipality,
    this.businessCityMunicipalityCode,
    this.businessBarangay,
    this.businessBarangayCode,
    this.businessStreetAddress,
    this.yearsOfExperience,
    this.specialization,
    this.certifications = const [],
    this.supportingDocuments = const [],
    this.professionalSubmitted = false,
  });

  PhilippineAddress get structuredBusinessAddress => PhilippineAddress(
        province: businessProvince ?? '',
        provinceCode: businessProvinceCode,
        cityMunicipality: businessCityMunicipality ?? '',
        cityMunicipalityCode: businessCityMunicipalityCode,
        barangay: businessBarangay ?? '',
        barangayCode: businessBarangayCode,
        streetAddress: businessStreetAddress ?? '',
      );

  BicycleFitterProfile copyWith({
    String? professionalDisplayName,
    String? shopOrBusinessName,
    String? businessAddress,
    String? businessProvince,
    String? businessProvinceCode,
    String? businessCityMunicipality,
    String? businessCityMunicipalityCode,
    String? businessBarangay,
    String? businessBarangayCode,
    String? businessStreetAddress,
    String? yearsOfExperience,
    String? specialization,
    List<ProfessionalDocument>? certifications,
    List<ProfessionalDocument>? supportingDocuments,
    bool? professionalSubmitted,
  }) {
    return BicycleFitterProfile(
      professionalDisplayName:
          professionalDisplayName ?? this.professionalDisplayName,
      shopOrBusinessName: shopOrBusinessName ?? this.shopOrBusinessName,
      businessAddress: businessAddress ?? this.businessAddress,
      businessProvince: businessProvince ?? this.businessProvince,
      businessProvinceCode: businessProvinceCode ?? this.businessProvinceCode,
      businessCityMunicipality:
          businessCityMunicipality ?? this.businessCityMunicipality,
      businessCityMunicipalityCode:
          businessCityMunicipalityCode ?? this.businessCityMunicipalityCode,
      businessBarangay: businessBarangay ?? this.businessBarangay,
      businessBarangayCode: businessBarangayCode ?? this.businessBarangayCode,
      businessStreetAddress:
          businessStreetAddress ?? this.businessStreetAddress,
      yearsOfExperience: yearsOfExperience ?? this.yearsOfExperience,
      specialization: specialization ?? this.specialization,
      certifications: certifications ?? this.certifications,
      supportingDocuments: supportingDocuments ?? this.supportingDocuments,
      professionalSubmitted:
          professionalSubmitted ?? this.professionalSubmitted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'professionalDisplayName': professionalDisplayName,
      'shopOrBusinessName': shopOrBusinessName,
      'businessAddress': businessAddress,
      'businessProvince': businessProvince,
      'businessProvinceCode': businessProvinceCode,
      'businessCityMunicipality': businessCityMunicipality,
      'businessCityMunicipalityCode': businessCityMunicipalityCode,
      'businessBarangay': businessBarangay,
      'businessBarangayCode': businessBarangayCode,
      'businessStreetAddress': businessStreetAddress,
      'yearsOfExperience': yearsOfExperience,
      'specialization': specialization,
      'certifications': certifications.map((c) => c.toJson()).toList(),
      'supportingDocuments':
          supportingDocuments.map((d) => d.toJson()).toList(),
      'professionalSubmitted': professionalSubmitted,
    };
  }

  factory BicycleFitterProfile.fromJson(Map<String, dynamic> json) {
    final rawCerts = json['certifications'];
    final certs = rawCerts is List
        ? rawCerts
            .whereType<Map<String, dynamic>>()
            .map(ProfessionalDocument.fromJson)
            .toList()
        : const <ProfessionalDocument>[];

    final rawSupporting = json['supportingDocuments'];
    final supporting = rawSupporting is List
        ? rawSupporting
            .whereType<Map<String, dynamic>>()
            .map(ProfessionalDocument.fromJson)
            .toList()
        : const <ProfessionalDocument>[];

    return BicycleFitterProfile(
      professionalDisplayName: json['professionalDisplayName'] as String?,
      shopOrBusinessName: json['shopOrBusinessName'] as String?,
      businessAddress: json['businessAddress'] as String?,
      businessProvince: json['businessProvince'] as String?,
      businessProvinceCode: json['businessProvinceCode'] as String?,
      businessCityMunicipality: json['businessCityMunicipality'] as String?,
      businessCityMunicipalityCode:
          json['businessCityMunicipalityCode'] as String?,
      businessBarangay: json['businessBarangay'] as String?,
      businessBarangayCode: json['businessBarangayCode'] as String?,
      businessStreetAddress: json['businessStreetAddress'] as String?,
      yearsOfExperience: json['yearsOfExperience'] as String?,
      specialization: json['specialization'] as String?,
      certifications: certs,
      supportingDocuments: supporting,
      professionalSubmitted: json['professionalSubmitted'] as bool? ?? false,
    );
  }
}

class LocalAccount {
  final String id;
  final List<AccountRole> roles;
  final String firstName;
  final String lastName;
  final String username;
  final String email;
  final String mobileNumber;
  final DateTime dateOfBirth;
  final String gender;
  final String address;
  final String province;
  final String? provinceCode;
  final String cityMunicipality;
  final String? cityMunicipalityCode;
  final String barangay;
  final String? barangayCode;
  final String streetAddress;
  final DateTime createdAt;
  final int loginCount;
  final DateTime? faceVerifiedAt;
  final IdentityVerificationRecord? identityVerification;

  // Role-specific sub-profiles
  final AspirantProfile? aspirantProfile;
  final CyclistProfile? cyclistProfile;
  final BicycleFitterProfile? bicycleFitterProfile;

  // Backward-compatible Bicycle Fitter professional registration details
  final String? professionalDisplayName;
  final String? shopOrBusinessName;
  final String? businessAddress;
  final String? businessProvince;
  final String? businessProvinceCode;
  final String? businessCityMunicipality;
  final String? businessCityMunicipalityCode;
  final String? businessBarangay;
  final String? businessBarangayCode;
  final String? businessStreetAddress;
  final String? yearsOfExperience;
  final String? specialization;
  final List<ProfessionalDocument> certifications;
  final List<ProfessionalDocument> supportingDocuments;
  final bool professionalSubmitted;

  LocalAccount({
    required this.id,
    List<AccountRole>? roles,
    AccountRole? accountType,
    required this.firstName,
    required this.lastName,
    required this.username,
    required this.email,
    required this.mobileNumber,
    required this.dateOfBirth,
    required this.gender,
    this.address = '',
    this.province = '',
    this.provinceCode,
    this.cityMunicipality = '',
    this.cityMunicipalityCode,
    this.barangay = '',
    this.barangayCode,
    this.streetAddress = '',
    required this.createdAt,
    this.loginCount = 0,
    this.faceVerifiedAt,
    this.identityVerification,
    this.aspirantProfile,
    this.cyclistProfile,
    this.bicycleFitterProfile,
    this.professionalDisplayName,
    this.shopOrBusinessName,
    this.businessAddress,
    this.businessProvince,
    this.businessProvinceCode,
    this.businessCityMunicipality,
    this.businessCityMunicipalityCode,
    this.businessBarangay,
    this.businessBarangayCode,
    this.businessStreetAddress,
    this.yearsOfExperience,
    this.specialization,
    this.certifications = const [],
    this.supportingDocuments = const [],
    this.professionalSubmitted = false,
  }) : roles = List<AccountRole>.unmodifiable(
          (roles != null && roles.isNotEmpty)
              ? roles
              : [accountType ?? AccountRole.cyclist],
        );

  AccountRole get accountType => defaultRole;
  AccountRole get defaultRole =>
      roles.isNotEmpty ? roles.first : AccountRole.cyclist;

  PhilippineAddress get structuredAddress => PhilippineAddress(
        province: province,
        provinceCode: provinceCode,
        cityMunicipality: cityMunicipality,
        cityMunicipalityCode: cityMunicipalityCode,
        barangay: barangay,
        barangayCode: barangayCode,
        streetAddress: streetAddress,
      );

  bool get isReturningUser => loginCount > 0;

  bool hasRole(AccountRole role) => roles.contains(role);

  bool get isAspirantOnly =>
      roles.length == 1 && roles.first == AccountRole.aspirant;
  bool get isCyclistOnly =>
      roles.length == 1 && roles.first == AccountRole.cyclist;
  bool get isFitterOnly =>
      roles.length == 1 && roles.first == AccountRole.fitter;
  bool get isMultiRole =>
      hasRole(AccountRole.cyclist) && hasRole(AccountRole.fitter);

  bool hasPermission(AppFeaturePermission permission) =>
      AccountPermissions.hasPermission(roles, permission);

  String get fullName => '$firstName $lastName'.trim();

  LocalAccount copyWith({
    List<AccountRole>? roles,
    String? address,
    String? province,
    String? provinceCode,
    String? cityMunicipality,
    String? cityMunicipalityCode,
    String? barangay,
    String? barangayCode,
    String? streetAddress,
    int? loginCount,
    DateTime? faceVerifiedAt,
    bool clearFaceVerifiedAt = false,
    IdentityVerificationRecord? identityVerification,
    bool clearIdentityVerification = false,
    AspirantProfile? aspirantProfile,
    bool clearAspirantProfile = false,
    CyclistProfile? cyclistProfile,
    bool clearCyclistProfile = false,
    BicycleFitterProfile? bicycleFitterProfile,
    bool clearBicycleFitterProfile = false,
    String? professionalDisplayName,
    String? shopOrBusinessName,
    String? businessAddress,
    String? businessProvince,
    String? businessProvinceCode,
    String? businessCityMunicipality,
    String? businessCityMunicipalityCode,
    String? businessBarangay,
    String? businessBarangayCode,
    String? businessStreetAddress,
    String? yearsOfExperience,
    String? specialization,
    List<ProfessionalDocument>? certifications,
    List<ProfessionalDocument>? supportingDocuments,
    bool? professionalSubmitted,
  }) {
    final nextFitterProfile = clearBicycleFitterProfile
        ? null
        : (bicycleFitterProfile ?? this.bicycleFitterProfile);

    return LocalAccount(
      id: id,
      roles: roles ?? this.roles,
      firstName: firstName,
      lastName: lastName,
      username: username,
      email: email,
      mobileNumber: mobileNumber,
      dateOfBirth: dateOfBirth,
      gender: gender,
      address: address ?? this.address,
      province: province ?? this.province,
      provinceCode: provinceCode ?? this.provinceCode,
      cityMunicipality: cityMunicipality ?? this.cityMunicipality,
      cityMunicipalityCode: cityMunicipalityCode ?? this.cityMunicipalityCode,
      barangay: barangay ?? this.barangay,
      barangayCode: barangayCode ?? this.barangayCode,
      streetAddress: streetAddress ?? this.streetAddress,
      createdAt: createdAt,
      loginCount: loginCount ?? this.loginCount,
      faceVerifiedAt:
          clearFaceVerifiedAt ? null : (faceVerifiedAt ?? this.faceVerifiedAt),
      identityVerification: clearIdentityVerification
          ? null
          : (identityVerification ?? this.identityVerification),
      aspirantProfile: clearAspirantProfile
          ? null
          : (aspirantProfile ?? this.aspirantProfile),
      cyclistProfile: clearCyclistProfile
          ? null
          : (cyclistProfile ?? this.cyclistProfile),
      bicycleFitterProfile: nextFitterProfile,
      professionalDisplayName:
          professionalDisplayName ??
          nextFitterProfile?.professionalDisplayName ??
          this.professionalDisplayName,
      shopOrBusinessName:
          shopOrBusinessName ??
          nextFitterProfile?.shopOrBusinessName ??
          this.shopOrBusinessName,
      businessAddress:
          businessAddress ??
          nextFitterProfile?.businessAddress ??
          this.businessAddress,
      businessProvince:
          businessProvince ??
          nextFitterProfile?.businessProvince ??
          this.businessProvince,
      businessProvinceCode:
          businessProvinceCode ??
          nextFitterProfile?.businessProvinceCode ??
          this.businessProvinceCode,
      businessCityMunicipality:
          businessCityMunicipality ??
          nextFitterProfile?.businessCityMunicipality ??
          this.businessCityMunicipality,
      businessCityMunicipalityCode:
          businessCityMunicipalityCode ??
          nextFitterProfile?.businessCityMunicipalityCode ??
          this.businessCityMunicipalityCode,
      businessBarangay:
          businessBarangay ??
          nextFitterProfile?.businessBarangay ??
          this.businessBarangay,
      businessBarangayCode:
          businessBarangayCode ??
          nextFitterProfile?.businessBarangayCode ??
          this.businessBarangayCode,
      businessStreetAddress:
          businessStreetAddress ??
          nextFitterProfile?.businessStreetAddress ??
          this.businessStreetAddress,
      yearsOfExperience:
          yearsOfExperience ??
          nextFitterProfile?.yearsOfExperience ??
          this.yearsOfExperience,
      specialization:
          specialization ??
          nextFitterProfile?.specialization ??
          this.specialization,
      certifications:
          certifications ??
          nextFitterProfile?.certifications ??
          this.certifications,
      supportingDocuments:
          supportingDocuments ??
          nextFitterProfile?.supportingDocuments ??
          this.supportingDocuments,
      professionalSubmitted:
          professionalSubmitted ??
          nextFitterProfile?.professionalSubmitted ??
          this.professionalSubmitted,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'accountType': defaultRole.apiValue,
      'roles': roles.map((r) => r.apiValue).toList(),
      'firstName': firstName,
      'lastName': lastName,
      'username': username,
      'email': email,
      'mobileNumber': mobileNumber,
      'dateOfBirth': RegistrationData.formatDateForApi(dateOfBirth),
      'gender': gender,
      'address': address,
      'province': province,
      'provinceCode': provinceCode,
      'cityMunicipality': cityMunicipality,
      'cityMunicipalityCode': cityMunicipalityCode,
      'barangay': barangay,
      'barangayCode': barangayCode,
      'streetAddress': streetAddress,
      'createdAt': createdAt.toIso8601String(),
      'loginCount': loginCount,
      if (faceVerifiedAt != null)
        'faceVerifiedAt': faceVerifiedAt!.toIso8601String(),
      if (identityVerification != null)
        'identityVerification': identityVerification!.toJson(),
      if (aspirantProfile != null) 'aspirantProfile': aspirantProfile!.toJson(),
      if (cyclistProfile != null) 'cyclistProfile': cyclistProfile!.toJson(),
      if (bicycleFitterProfile != null)
        'bicycleFitterProfile': bicycleFitterProfile!.toJson(),
      'professionalDisplayName': professionalDisplayName,
      'shopOrBusinessName': shopOrBusinessName,
      'businessAddress': businessAddress,
      'businessProvince': businessProvince,
      'businessProvinceCode': businessProvinceCode,
      'businessCityMunicipality': businessCityMunicipality,
      'businessCityMunicipalityCode': businessCityMunicipalityCode,
      'businessBarangay': businessBarangay,
      'businessBarangayCode': businessBarangayCode,
      'businessStreetAddress': businessStreetAddress,
      'yearsOfExperience': yearsOfExperience,
      'specialization': specialization,
      'certifications': certifications.map((c) => c.toJson()).toList(),
      'supportingDocuments':
          supportingDocuments.map((d) => d.toJson()).toList(),
      'professionalSubmitted': professionalSubmitted,
    };
  }

  factory LocalAccount.fromJson(Map<String, dynamic> json) {
    final parsedRoles = <AccountRole>[];
    final rawRoles = json['roles'];
    if (rawRoles is List) {
      for (final item in rawRoles) {
        if (item is String) {
          for (final role in AccountRole.values) {
            if (role.apiValue == item && !parsedRoles.contains(role)) {
              parsedRoles.add(role);
            }
          }
        }
      }
    }

    if (parsedRoles.isEmpty) {
      final roleValue = json['accountType'] as String?;
      final legacyRole = AccountRole.values.firstWhere(
        (r) => r.apiValue == roleValue,
        orElse: () => AccountRole.cyclist,
      );
      parsedRoles.add(legacyRole);
    }

    final createdAt =
        DateTime.tryParse(json['createdAt'] as String? ?? '') ?? DateTime.now();

    final rawCerts = json['certifications'];
    final certs = rawCerts is List
        ? rawCerts
            .whereType<Map<String, dynamic>>()
            .map(ProfessionalDocument.fromJson)
            .toList()
        : const <ProfessionalDocument>[];

    final rawSupporting = json['supportingDocuments'];
    final supporting = rawSupporting is List
        ? rawSupporting
            .whereType<Map<String, dynamic>>()
            .map(ProfessionalDocument.fromJson)
            .toList()
        : const <ProfessionalDocument>[];

    final rawAspirant = json['aspirantProfile'];
    final aspirantProfile = rawAspirant is Map<String, dynamic>
        ? AspirantProfile.fromJson(rawAspirant)
        : (parsedRoles.contains(AccountRole.aspirant)
            ? AspirantProfile(createdAt: createdAt)
            : null);

    final rawCyclist = json['cyclistProfile'];
    final cyclistProfile = rawCyclist is Map<String, dynamic>
        ? CyclistProfile.fromJson(rawCyclist)
        : (parsedRoles.contains(AccountRole.cyclist)
            ? CyclistProfile(createdAt: createdAt)
            : null);

    final rawFitter = json['bicycleFitterProfile'];
    final BicycleFitterProfile? fitterProfile = rawFitter is Map<String, dynamic>
        ? BicycleFitterProfile.fromJson(rawFitter)
        : (parsedRoles.contains(AccountRole.fitter)
            ? BicycleFitterProfile(
                professionalDisplayName:
                    json['professionalDisplayName'] as String?,
                shopOrBusinessName: json['shopOrBusinessName'] as String?,
                businessAddress: json['businessAddress'] as String?,
                businessProvince: json['businessProvince'] as String?,
                businessProvinceCode: json['businessProvinceCode'] as String?,
                businessCityMunicipality:
                    json['businessCityMunicipality'] as String?,
                businessCityMunicipalityCode:
                    json['businessCityMunicipalityCode'] as String?,
                businessBarangay: json['businessBarangay'] as String?,
                businessBarangayCode: json['businessBarangayCode'] as String?,
                businessStreetAddress: json['businessStreetAddress'] as String?,
                yearsOfExperience: json['yearsOfExperience'] as String?,
                specialization: json['specialization'] as String?,
                certifications: certs,
                supportingDocuments: supporting,
                professionalSubmitted:
                    json['professionalSubmitted'] as bool? ?? false,
              )
            : null);

    final rawIdentity = json['identityVerification'];
    final identityVerification = rawIdentity is Map<String, dynamic>
        ? IdentityVerificationRecord.fromJson(rawIdentity)
        : null;

    return LocalAccount(
      id: json['id'] as String? ?? '',
      roles: parsedRoles,
      firstName: json['firstName'] as String? ?? '',
      lastName: json['lastName'] as String? ?? '',
      username: json['username'] as String? ?? '',
      email: json['email'] as String? ?? '',
      mobileNumber: json['mobileNumber'] as String? ?? '',
      dateOfBirth: DateTime.tryParse(json['dateOfBirth'] as String? ?? '') ??
          DateTime(2000, 1, 1),
      gender: json['gender'] as String? ?? '',
      address: json['address'] as String? ?? '',
      province: json['province'] as String? ?? '',
      provinceCode: json['provinceCode'] as String?,
      cityMunicipality: json['cityMunicipality'] as String? ?? '',
      cityMunicipalityCode: json['cityMunicipalityCode'] as String?,
      barangay: json['barangay'] as String? ?? '',
      barangayCode: json['barangayCode'] as String?,
      streetAddress: json['streetAddress'] as String? ?? '',
      createdAt: createdAt,
      loginCount: json['loginCount'] as int? ?? 0,
      faceVerifiedAt: DateTime.tryParse(json['faceVerifiedAt'] as String? ?? ''),
      identityVerification: identityVerification,
      aspirantProfile: aspirantProfile,
      cyclistProfile: cyclistProfile,
      bicycleFitterProfile: fitterProfile,
      professionalDisplayName:
          json['professionalDisplayName'] as String? ??
          fitterProfile?.professionalDisplayName,
      shopOrBusinessName:
          json['shopOrBusinessName'] as String? ??
          fitterProfile?.shopOrBusinessName,
      businessAddress:
          json['businessAddress'] as String? ??
          fitterProfile?.businessAddress,
      businessProvince:
          json['businessProvince'] as String? ??
          fitterProfile?.businessProvince,
      businessProvinceCode:
          json['businessProvinceCode'] as String? ??
          fitterProfile?.businessProvinceCode,
      businessCityMunicipality:
          json['businessCityMunicipality'] as String? ??
          fitterProfile?.businessCityMunicipality,
      businessCityMunicipalityCode:
          json['businessCityMunicipalityCode'] as String? ??
          fitterProfile?.businessCityMunicipalityCode,
      businessBarangay:
          json['businessBarangay'] as String? ??
          fitterProfile?.businessBarangay,
      businessBarangayCode:
          json['businessBarangayCode'] as String? ??
          fitterProfile?.businessBarangayCode,
      businessStreetAddress:
          json['businessStreetAddress'] as String? ??
          fitterProfile?.businessStreetAddress,
      yearsOfExperience:
          json['yearsOfExperience'] as String? ??
          fitterProfile?.yearsOfExperience,
      specialization:
          json['specialization'] as String? ?? fitterProfile?.specialization,
      certifications:
          certs.isNotEmpty ? certs : (fitterProfile?.certifications ?? const []),
      supportingDocuments: supporting.isNotEmpty
          ? supporting
          : (fitterProfile?.supportingDocuments ?? const []),
      professionalSubmitted:
          json['professionalSubmitted'] as bool? ??
          fitterProfile?.professionalSubmitted ??
          false,
    );
  }
}
