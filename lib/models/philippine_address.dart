/// Lightweight representation of a Philippine Standard Geographic Code (PSGC)
/// entry (Province/NCR Region, City/Municipality, or Barangay).
class PhilippineLocationItem {
  final String code;
  final String name;
  final bool isRegion;

  const PhilippineLocationItem({
    required this.code,
    required this.name,
    this.isRegion = false,
  });

  factory PhilippineLocationItem.fromJson(
    Map<String, dynamic> json, {
    bool isRegion = false,
  }) {
    return PhilippineLocationItem(
      code: (json['code'] as String? ?? '').trim(),
      name: (json['name'] as String? ?? '').trim(),
      isRegion: isRegion || json['isRegion'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        if (isRegion) 'isRegion': true,
      };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PhilippineLocationItem &&
        other.code == code &&
        other.name == name &&
        other.isRegion == isRegion;
  }

  @override
  int get hashCode => Object.hash(code, name, isRegion);

  @override
  String toString() => name;
}

/// Standardized Philippine address composed from PSGC levels
/// (`Province` -> `City / Municipality` -> `Barangay`), plus an optional
/// free-text `streetAddress` line for bicycle fitter business locations.
class PhilippineAddress {
  final String province;
  final String? provinceCode;
  final String cityMunicipality;
  final String? cityMunicipalityCode;
  final String barangay;
  final String? barangayCode;
  final String streetAddress;

  const PhilippineAddress({
    this.province = '',
    this.provinceCode,
    this.cityMunicipality = '',
    this.cityMunicipalityCode,
    this.barangay = '',
    this.barangayCode,
    this.streetAddress = '',
  });

  static const PhilippineAddress empty = PhilippineAddress();

  bool get hasProvince => province.trim().isNotEmpty;
  bool get hasCityMunicipality => cityMunicipality.trim().isNotEmpty;
  bool get hasBarangay => barangay.trim().isNotEmpty;
  bool get hasStreetAddress => streetAddress.trim().isNotEmpty;

  bool get isComplete => hasProvince && hasCityMunicipality && hasBarangay;

  bool get isCompleteWithStreet => isComplete && hasStreetAddress;

  String get formatted => format(
        province: province,
        cityMunicipality: cityMunicipality,
        barangay: barangay,
        streetAddress: streetAddress,
      );

  static String format({
    String? streetAddress,
    String? barangay,
    String? cityMunicipality,
    String? province,
  }) {
    final street = streetAddress?.trim() ?? '';
    final brgy = _stripBarangayPrefix(barangay?.trim() ?? '');
    final city = cityMunicipality?.trim() ?? '';
    final prov = province?.trim() ?? '';

    final parts = <String>[
      if (street.isNotEmpty) street,
      if (brgy.isNotEmpty) 'Brgy. $brgy',
      if (city.isNotEmpty) city,
      if (prov.isNotEmpty) prov,
    ];
    return parts.join(', ');
  }

  static String _stripBarangayPrefix(String raw) {
    return raw
        .replaceFirst(
          RegExp(r'^(barangay|brgy\.?|bgy\.?)\s+', caseSensitive: false),
          '',
        )
        .trim();
  }

  PhilippineAddress copyWith({
    String? province,
    String? provinceCode,
    bool clearProvinceCode = false,
    String? cityMunicipality,
    String? cityMunicipalityCode,
    bool clearCityMunicipalityCode = false,
    String? barangay,
    String? barangayCode,
    bool clearBarangayCode = false,
    String? streetAddress,
  }) {
    return PhilippineAddress(
      province: province ?? this.province,
      provinceCode:
          clearProvinceCode ? null : (provinceCode ?? this.provinceCode),
      cityMunicipality: cityMunicipality ?? this.cityMunicipality,
      cityMunicipalityCode: clearCityMunicipalityCode
          ? null
          : (cityMunicipalityCode ?? this.cityMunicipalityCode),
      barangay: barangay ?? this.barangay,
      barangayCode:
          clearBarangayCode ? null : (barangayCode ?? this.barangayCode),
      streetAddress: streetAddress ?? this.streetAddress,
    );
  }

  Map<String, dynamic> toJson() => {
        'province': province.trim(),
        'provinceCode': provinceCode,
        'cityMunicipality': cityMunicipality.trim(),
        'cityMunicipalityCode': cityMunicipalityCode,
        'barangay': barangay.trim(),
        'barangayCode': barangayCode,
        if (streetAddress.trim().isNotEmpty)
          'streetAddress': streetAddress.trim(),
      };

  factory PhilippineAddress.fromJson(Map<String, dynamic> json) {
    return PhilippineAddress(
      province: (json['province'] as String? ?? '').trim(),
      provinceCode: json['provinceCode'] as String?,
      cityMunicipality: (json['cityMunicipality'] as String? ?? '').trim(),
      cityMunicipalityCode: json['cityMunicipalityCode'] as String?,
      barangay: (json['barangay'] as String? ?? '').trim(),
      barangayCode: json['barangayCode'] as String?,
      streetAddress: (json['streetAddress'] as String? ?? '').trim(),
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is PhilippineAddress &&
        other.province == province &&
        other.provinceCode == provinceCode &&
        other.cityMunicipality == cityMunicipality &&
        other.cityMunicipalityCode == cityMunicipalityCode &&
        other.barangay == barangay &&
        other.barangayCode == barangayCode &&
        other.streetAddress == streetAddress;
  }

  @override
  int get hashCode => Object.hash(
        province,
        provinceCode,
        cityMunicipality,
        cityMunicipalityCode,
        barangay,
        barangayCode,
        streetAddress,
      );

  @override
  String toString() => formatted;
}
