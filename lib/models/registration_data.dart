import 'package:flutter/foundation.dart';
import '../utils/philippine_phone_utils.dart';
import 'philippine_address.dart';
import 'professional_document.dart';

enum AccountRole {
  aspirant('aspirant', "I'm an Aspirant", 'Aspirant'),
  cyclist('cyclist', "I'm a Cyclist", 'Cyclist'),
  fitter('fitter', "I'm a Bicycle Fitter", 'Bicycle Fitter');

  final String apiValue;
  final String displayName;
  final String shortLabel;

  const AccountRole(this.apiValue, this.displayName, this.shortLabel);
}

class RegistrationData extends ChangeNotifier {
  final List<AccountRole> _roles = [];
  String _firstName = '';
  String _lastName = '';
  String _username = '';
  String _email = '';
  String _mobileNumber = '';
  DateTime? _dateOfBirth;
  String? _gender;
  String _province = '';
  String? _provinceCode;
  String _cityMunicipality = '';
  String? _cityMunicipalityCode;
  String _barangay = '';
  String? _barangayCode;
  String _streetAddress = '';
  String _address = '';
  String _password = '';
  String _confirmPassword = '';
  bool _acceptedTerms = false;

  // Bicycle Fitter professional registration fields
  String _professionalDisplayName = '';
  String _shopOrBusinessName = '';
  String _businessProvince = '';
  String? _businessProvinceCode;
  String _businessCityMunicipality = '';
  String? _businessCityMunicipalityCode;
  String _businessBarangay = '';
  String? _businessBarangayCode;
  String _businessStreetAddress = '';
  String _businessAddress = '';
  String? _yearsOfExperience;
  String? _specialization;
  final List<ProfessionalDocument> _certifications = [];
  final List<ProfessionalDocument> _supportingDocuments = [];
  bool _professionalSubmitted = false;

  static const List<String> genderOptions = [
    'Woman',
    'Man',
    'Non-binary',
    'Prefer not to say',
  ];

  static final List<String> yearsOfExperienceOptions = List<String>.unmodifiable(
    List.generate(
      20,
      (index) {
        if (index == 0) return '1 Year';
        if (index == 19) return '20+ Years';
        return '${index + 1} Years';
      },
    ),
  );

  static const List<String> specializationOptions = [
    'Road & Endurance',
    'Triathlon & Time Trial (Aero)',
    'Off-Road (MTB, Gravel, Cyclocross)',
  ];

  List<AccountRole> get roles => List<AccountRole>.unmodifiable(_roles);
  AccountRole? get role => _roles.isEmpty ? null : _roles.first;
  bool get hasAnyRole => _roles.isNotEmpty;
  bool get hasAspirantRole => _roles.contains(AccountRole.aspirant);
  bool get hasCyclistRole => _roles.contains(AccountRole.cyclist);
  bool get hasFitterRole => _roles.contains(AccountRole.fitter);
  bool get isMultiRole => hasCyclistRole && hasFitterRole;

  bool hasRole(AccountRole target) => _roles.contains(target);

  String get selectedRolesSummary {
    if (_roles.isEmpty) return '';
    if (isMultiRole) return "I'm a Cyclist and a Bicycle Fitter";
    return _roles.first.displayName;
  }

  String get firstName => _firstName;
  String get lastName => _lastName;
  String get username => _username;
  String get email => _email;
  String get mobileNumber => _mobileNumber;
  DateTime? get dateOfBirth => _dateOfBirth;
  String? get gender => _gender;
  String get province => _province;
  String? get provinceCode => _provinceCode;
  String get cityMunicipality => _cityMunicipality;
  String? get cityMunicipalityCode => _cityMunicipalityCode;
  String get barangay => _barangay;
  String? get barangayCode => _barangayCode;
  String get streetAddress => _streetAddress;

  PhilippineAddress get personalAddress => PhilippineAddress(
        province: _province,
        provinceCode: _provinceCode,
        cityMunicipality: _cityMunicipality,
        cityMunicipalityCode: _cityMunicipalityCode,
        barangay: _barangay,
        barangayCode: _barangayCode,
        streetAddress: _streetAddress,
      );

  String get address {
    final composed = personalAddress.formatted;
    return composed.isNotEmpty ? composed : _address;
  }

  String get password => _password;
  String get confirmPassword => _confirmPassword;
  bool get acceptedTerms => _acceptedTerms;

  String get professionalDisplayName => _professionalDisplayName;
  String get shopOrBusinessName => _shopOrBusinessName;
  String get businessProvince => _businessProvince;
  String? get businessProvinceCode => _businessProvinceCode;
  String get businessCityMunicipality => _businessCityMunicipality;
  String? get businessCityMunicipalityCode => _businessCityMunicipalityCode;
  String get businessBarangay => _businessBarangay;
  String? get businessBarangayCode => _businessBarangayCode;
  String get businessStreetAddress => _businessStreetAddress;

  PhilippineAddress get businessStructuredAddress => PhilippineAddress(
        province: _businessProvince,
        provinceCode: _businessProvinceCode,
        cityMunicipality: _businessCityMunicipality,
        cityMunicipalityCode: _businessCityMunicipalityCode,
        barangay: _businessBarangay,
        barangayCode: _businessBarangayCode,
        streetAddress: _businessStreetAddress,
      );

  String get businessAddress {
    final composed = businessStructuredAddress.formatted;
    return composed.isNotEmpty ? composed : _businessAddress;
  }

  String? get yearsOfExperience => _yearsOfExperience;
  String? get specialization => _specialization;
  List<ProfessionalDocument> get certifications =>
      List<ProfessionalDocument>.unmodifiable(_certifications);
  List<ProfessionalDocument> get supportingDocuments =>
      List<ProfessionalDocument>.unmodifiable(_supportingDocuments);
  bool get professionalSubmitted => _professionalSubmitted;

  void setRole(AccountRole? value) {
    setRoles(value == null ? const [] : [value]);
  }

  void setRoles(Iterable<AccountRole> value) {
    final normalized = _normalizeRoles(value);
    if (listEquals(_roles, normalized)) return;
    _roles
      ..clear()
      ..addAll(normalized);
    notifyListeners();
  }

  void toggleRole(AccountRole value) {
    if (value == AccountRole.aspirant) {
      if (hasAspirantRole) {
        setRoles(const []);
      } else {
        setRoles(const [AccountRole.aspirant]);
      }
      return;
    }

    final next = _roles
        .where((existing) => existing != AccountRole.aspirant)
        .toList();
    if (next.contains(value)) {
      next.remove(value);
    } else {
      next.add(value);
    }
    setRoles(next);
  }

  static List<AccountRole> _normalizeRoles(Iterable<AccountRole> value) {
    final unique = value.toSet();
    if (unique.isEmpty) return const [];
    if (unique.contains(AccountRole.aspirant)) {
      return const [AccountRole.aspirant];
    }
    final ordered = <AccountRole>[];
    if (unique.contains(AccountRole.cyclist)) {
      ordered.add(AccountRole.cyclist);
    }
    if (unique.contains(AccountRole.fitter)) {
      ordered.add(AccountRole.fitter);
    }
    return ordered;
  }

  void updatePersonalInfo({
    String? firstName,
    String? lastName,
    String? username,
    String? email,
    String? mobileNumber,
    DateTime? dateOfBirth,
    String? gender,
    PhilippineAddress? structuredAddress,
    String? province,
    String? provinceCode,
    String? cityMunicipality,
    String? cityMunicipalityCode,
    String? barangay,
    String? barangayCode,
    String? streetAddress,
    String? address,
  }) {
    var changed = false;
    if (firstName != null) {
      final upperFirst = firstName.toUpperCase();
      if (upperFirst != _firstName) {
        _firstName = upperFirst;
        changed = true;
      }
    }
    if (lastName != null) {
      final upperLast = lastName.toUpperCase();
      if (upperLast != _lastName) {
        _lastName = upperLast;
        changed = true;
      }
    }
    if (username != null && username != _username) {
      _username = username;
      changed = true;
    }
    if (email != null && email != _email) {
      _email = email;
      changed = true;
    }
    if (mobileNumber != null) {
      final normalizedMobile =
          PhilippinePhoneUtils.normalizeForStorage(mobileNumber);
      if (normalizedMobile != _mobileNumber) {
        _mobileNumber = normalizedMobile;
        changed = true;
      }
    }
    if (dateOfBirth != null && dateOfBirth != _dateOfBirth) {
      _dateOfBirth = dateOfBirth;
      changed = true;
    }
    if (gender != null && gender != _gender) {
      _gender = gender;
      changed = true;
    }

    if (structuredAddress != null) {
      if (structuredAddress.province != _province ||
          structuredAddress.provinceCode != _provinceCode ||
          structuredAddress.cityMunicipality != _cityMunicipality ||
          structuredAddress.cityMunicipalityCode != _cityMunicipalityCode ||
          structuredAddress.barangay != _barangay ||
          structuredAddress.barangayCode != _barangayCode ||
          structuredAddress.streetAddress != _streetAddress) {
        _province = structuredAddress.province;
        _provinceCode = structuredAddress.provinceCode;
        _cityMunicipality = structuredAddress.cityMunicipality;
        _cityMunicipalityCode = structuredAddress.cityMunicipalityCode;
        _barangay = structuredAddress.barangay;
        _barangayCode = structuredAddress.barangayCode;
        _streetAddress = structuredAddress.streetAddress;
        _address = structuredAddress.formatted;
        changed = true;
      }
    } else {
      var structuredUpdated = false;
      if (province != null && province != _province) {
        _province = province;
        structuredUpdated = true;
        changed = true;
      }
      if (provinceCode != null && provinceCode != _provinceCode) {
        _provinceCode = provinceCode;
        changed = true;
      }
      if (cityMunicipality != null && cityMunicipality != _cityMunicipality) {
        _cityMunicipality = cityMunicipality;
        structuredUpdated = true;
        changed = true;
      }
      if (cityMunicipalityCode != null &&
          cityMunicipalityCode != _cityMunicipalityCode) {
        _cityMunicipalityCode = cityMunicipalityCode;
        changed = true;
      }
      if (barangay != null && barangay != _barangay) {
        _barangay = barangay;
        structuredUpdated = true;
        changed = true;
      }
      if (barangayCode != null && barangayCode != _barangayCode) {
        _barangayCode = barangayCode;
        changed = true;
      }
      if (streetAddress != null && streetAddress != _streetAddress) {
        _streetAddress = streetAddress;
        structuredUpdated = true;
        changed = true;
      }
      if (structuredUpdated) {
        _address = personalAddress.formatted;
      }
    }

    if (address != null && address != _address) {
      _address = address;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void updateCredentials({
    String? password,
    String? confirmPassword,
    bool? acceptedTerms,
  }) {
    var changed = false;
    if (password != null && password != _password) {
      _password = password;
      changed = true;
    }
    if (confirmPassword != null && confirmPassword != _confirmPassword) {
      _confirmPassword = confirmPassword;
      changed = true;
    }
    if (acceptedTerms != null && acceptedTerms != _acceptedTerms) {
      _acceptedTerms = acceptedTerms;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void updateProfessionalPractice({
    String? professionalDisplayName,
    String? shopOrBusinessName,
    PhilippineAddress? structuredBusinessAddress,
    String? businessProvince,
    String? businessProvinceCode,
    String? businessCityMunicipality,
    String? businessCityMunicipalityCode,
    String? businessBarangay,
    String? businessBarangayCode,
    String? businessStreetAddress,
    String? businessAddress,
  }) {
    var changed = false;
    if (professionalDisplayName != null &&
        professionalDisplayName != _professionalDisplayName) {
      _professionalDisplayName = professionalDisplayName;
      changed = true;
    }
    if (shopOrBusinessName != null &&
        shopOrBusinessName != _shopOrBusinessName) {
      _shopOrBusinessName = shopOrBusinessName;
      changed = true;
    }

    if (structuredBusinessAddress != null) {
      if (structuredBusinessAddress.province != _businessProvince ||
          structuredBusinessAddress.provinceCode != _businessProvinceCode ||
          structuredBusinessAddress.cityMunicipality !=
              _businessCityMunicipality ||
          structuredBusinessAddress.cityMunicipalityCode !=
              _businessCityMunicipalityCode ||
          structuredBusinessAddress.barangay != _businessBarangay ||
          structuredBusinessAddress.barangayCode != _businessBarangayCode ||
          structuredBusinessAddress.streetAddress != _businessStreetAddress) {
        _businessProvince = structuredBusinessAddress.province;
        _businessProvinceCode = structuredBusinessAddress.provinceCode;
        _businessCityMunicipality = structuredBusinessAddress.cityMunicipality;
        _businessCityMunicipalityCode =
            structuredBusinessAddress.cityMunicipalityCode;
        _businessBarangay = structuredBusinessAddress.barangay;
        _businessBarangayCode = structuredBusinessAddress.barangayCode;
        _businessStreetAddress = structuredBusinessAddress.streetAddress;
        _businessAddress = structuredBusinessAddress.formatted;
        changed = true;
      }
    } else {
      var structuredUpdated = false;
      if (businessProvince != null && businessProvince != _businessProvince) {
        _businessProvince = businessProvince;
        structuredUpdated = true;
        changed = true;
      }
      if (businessProvinceCode != null &&
          businessProvinceCode != _businessProvinceCode) {
        _businessProvinceCode = businessProvinceCode;
        changed = true;
      }
      if (businessCityMunicipality != null &&
          businessCityMunicipality != _businessCityMunicipality) {
        _businessCityMunicipality = businessCityMunicipality;
        structuredUpdated = true;
        changed = true;
      }
      if (businessCityMunicipalityCode != null &&
          businessCityMunicipalityCode != _businessCityMunicipalityCode) {
        _businessCityMunicipalityCode = businessCityMunicipalityCode;
        changed = true;
      }
      if (businessBarangay != null && businessBarangay != _businessBarangay) {
        _businessBarangay = businessBarangay;
        structuredUpdated = true;
        changed = true;
      }
      if (businessBarangayCode != null &&
          businessBarangayCode != _businessBarangayCode) {
        _businessBarangayCode = businessBarangayCode;
        changed = true;
      }
      if (businessStreetAddress != null &&
          businessStreetAddress != _businessStreetAddress) {
        _businessStreetAddress = businessStreetAddress;
        structuredUpdated = true;
        changed = true;
      }
      if (structuredUpdated) {
        _businessAddress = businessStructuredAddress.formatted;
      }
    }

    if (businessAddress != null && businessAddress != _businessAddress) {
      _businessAddress = businessAddress;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void updateProfessionalDetails({
    String? yearsOfExperience,
    String? specialization,
  }) {
    var changed = false;
    if (yearsOfExperience != null &&
        yearsOfExperience != _yearsOfExperience) {
      _yearsOfExperience = yearsOfExperience;
      changed = true;
    }
    if (specialization != null && specialization != _specialization) {
      _specialization = specialization;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  void addCertification(ProfessionalDocument document) {
    final alreadyExists = _certifications.any(
      (existing) =>
          existing.name == document.name && existing.path == document.path,
    );
    if (alreadyExists) return;
    _certifications.add(document);
    notifyListeners();
  }

  void removeCertificationAt(int index) {
    if (index < 0 || index >= _certifications.length) return;
    _certifications.removeAt(index);
    notifyListeners();
  }

  void addSupportingDocument(ProfessionalDocument document) {
    final alreadyExists = _supportingDocuments.any(
      (existing) =>
          existing.name == document.name && existing.path == document.path,
    );
    if (alreadyExists) return;
    _supportingDocuments.add(document);
    notifyListeners();
  }

  void removeSupportingDocumentAt(int index) {
    if (index < 0 || index >= _supportingDocuments.length) return;
    _supportingDocuments.removeAt(index);
    notifyListeners();
  }

  void markProfessionalSubmitted() {
    if (_professionalSubmitted) return;
    _professionalSubmitted = true;
    notifyListeners();
  }

  static String formatDateForDisplay(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$month / $day / $year';
  }

  static String formatDateForApi(DateTime date) {
    final month = date.month.toString().padLeft(2, '0');
    final day = date.day.toString().padLeft(2, '0');
    final year = date.year.toString();
    return '$year-$month-$day';
  }

  Map<String, dynamic> toPayload() {
    final normalizedUsername = _username.trim().startsWith('@')
        ? _username.trim().substring(1)
        : _username.trim();
    return {
      'accountType': role?.apiValue,
      'roles': _roles.map((r) => r.apiValue).toList(),
      'firstName': _firstName.trim().toUpperCase(),
      'lastName': _lastName.trim().toUpperCase(),
      'username': normalizedUsername,
      'email': _email.trim(),
      'mobileNumber': _mobileNumber.trim(),
      'dateOfBirth':
          _dateOfBirth != null ? formatDateForApi(_dateOfBirth!) : null,
      'gender': _gender,
      'province': _province.trim(),
      'provinceCode': _provinceCode,
      'cityMunicipality': _cityMunicipality.trim(),
      'cityMunicipalityCode': _cityMunicipalityCode,
      'barangay': _barangay.trim(),
      'barangayCode': _barangayCode,
      'streetAddress': _streetAddress.trim(),
      'address': address.trim(),
      'password': _password,
      'acceptedTerms': _acceptedTerms,
      if (hasFitterRole) ...{
        'professionalDisplayName': _professionalDisplayName.trim(),
        'shopOrBusinessName': _shopOrBusinessName.trim(),
        'businessProvince': _businessProvince.trim(),
        'businessProvinceCode': _businessProvinceCode,
        'businessCityMunicipality': _businessCityMunicipality.trim(),
        'businessCityMunicipalityCode': _businessCityMunicipalityCode,
        'businessBarangay': _businessBarangay.trim(),
        'businessBarangayCode': _businessBarangayCode,
        'businessStreetAddress': _businessStreetAddress.trim(),
        'businessAddress': businessAddress.trim(),
        'yearsOfExperience': _yearsOfExperience,
        'specialization': _specialization,
        'certifications': _certifications.map((c) => c.toJson()).toList(),
        'supportingDocuments':
            _supportingDocuments.map((d) => d.toJson()).toList(),
        'professionalSubmitted': _professionalSubmitted,
      },
    };
  }
}
