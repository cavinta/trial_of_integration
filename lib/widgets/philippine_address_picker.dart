import 'package:flutter/material.dart';

import '../models/philippine_address.dart';
import '../services/philippine_location_service.dart';
import 'custom_text_field.dart';
import 'searchable_location_field.dart';

/// Cascading Philippine address picker:
/// `Province` (includes Metro Manila / NCR) -> `City / Municipality` -> `Barangay`,
/// with an optional free-text `Street / Building / Unit` field for fitter shops.
class PhilippineAddressPicker extends StatelessWidget {
  final PhilippineAddress address;
  final ValueChanged<PhilippineAddress> onChanged;
  final PhilippineLocationService? locationService;
  final String keyPrefix;

  final bool includeStreetField;
  final TextEditingController? streetController;
  final String streetLabel;
  final String streetHint;
  final String? streetError;
  final ValueChanged<String>? onStreetChanged;

  final String provinceLabel;
  final String cityLabel;
  final String barangayLabel;
  final String? provinceError;
  final String? cityError;
  final String? barangayError;
  final double fieldSpacing;

  const PhilippineAddressPicker({
    super.key,
    required this.address,
    required this.onChanged,
    this.locationService,
    this.keyPrefix = 'address',
    this.includeStreetField = false,
    this.streetController,
    this.streetLabel = 'Street / Building / Unit',
    this.streetHint = 'Unit 4B, 123 Rizal St., Ayala Bldg.',
    this.streetError,
    this.onStreetChanged,
    this.provinceLabel = 'Province',
    this.cityLabel = 'City / Municipality',
    this.barangayLabel = 'Barangay',
    this.provinceError,
    this.cityError,
    this.barangayError,
    this.fieldSpacing = 14,
  });

  PhilippineLocationService get _service =>
      locationService ?? PsgcLocationService.shared;

  @override
  Widget build(BuildContext context) {
    final provinceItem = address.hasProvince &&
            address.provinceCode != null &&
            address.provinceCode!.isNotEmpty
        ? PhilippineLocationItem(
            code: address.provinceCode!,
            name: address.province,
            isRegion: address.provinceCode ==
                PhilippineLocationService.ncrRegionCode,
          )
        : null;

    final cityItem = address.hasCityMunicipality &&
            address.cityMunicipalityCode != null &&
            address.cityMunicipalityCode!.isNotEmpty
        ? PhilippineLocationItem(
            code: address.cityMunicipalityCode!,
            name: address.cityMunicipality,
          )
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SearchableLocationField(
          key: Key('${keyPrefix}_province_field'),
          label: provinceLabel,
          hint: 'Select province (or Metro Manila)',
          sheetTitle: 'Select province',
          searchHint: 'Search province or Metro Manila...',
          value: address.hasProvince ? address.province : null,
          selectedCode: address.provinceCode,
          errorText: provinceError,
          loadItems: () => _service.getProvinces(),
          onSelected: (selectedProvince) {
            final changed = selectedProvince.code != address.provinceCode ||
                selectedProvince.name != address.province;
            onChanged(
              PhilippineAddress(
                province: selectedProvince.name,
                provinceCode: selectedProvince.code,
                cityMunicipality: changed ? '' : address.cityMunicipality,
                cityMunicipalityCode:
                    changed ? null : address.cityMunicipalityCode,
                barangay: changed ? '' : address.barangay,
                barangayCode: changed ? null : address.barangayCode,
                streetAddress: address.streetAddress,
              ),
            );
          },
        ),
        SizedBox(height: fieldSpacing),
        SearchableLocationField(
          key: Key('${keyPrefix}_city_field'),
          label: cityLabel,
          hint: 'Select city / municipality',
          disabledHint: 'Select a province first',
          sheetTitle: 'Select city / municipality',
          searchHint: 'Search city or municipality...',
          enabled: provinceItem != null,
          value: address.hasCityMunicipality ? address.cityMunicipality : null,
          selectedCode: address.cityMunicipalityCode,
          errorText: cityError,
          loadItems: () => _service.getCitiesMunicipalities(provinceItem!),
          onSelected: (selectedCity) {
            final changed =
                selectedCity.code != address.cityMunicipalityCode ||
                    selectedCity.name != address.cityMunicipality;
            onChanged(
              address.copyWith(
                cityMunicipality: selectedCity.name,
                cityMunicipalityCode: selectedCity.code,
                barangay: changed ? '' : address.barangay,
                barangayCode: changed ? null : address.barangayCode,
                clearBarangayCode: changed,
              ),
            );
          },
        ),
        SizedBox(height: fieldSpacing),
        SearchableLocationField(
          key: Key('${keyPrefix}_barangay_field'),
          label: barangayLabel,
          hint: 'Select barangay',
          disabledHint: 'Select a city / municipality first',
          sheetTitle: 'Select barangay',
          searchHint: 'Search barangay...',
          enabled: cityItem != null,
          value: address.hasBarangay ? address.barangay : null,
          selectedCode: address.barangayCode,
          errorText: barangayError,
          loadItems: () => _service.getBarangays(cityItem!),
          onSelected: (selectedBarangay) {
            onChanged(
              address.copyWith(
                barangay: selectedBarangay.name,
                barangayCode: selectedBarangay.code,
              ),
            );
          },
        ),
        if (includeStreetField) ...[
          SizedBox(height: fieldSpacing),
          CustomTextField(
            key: Key('${keyPrefix}_street_field'),
            label: streetLabel,
            hint: streetHint,
            controller: streetController,
            keyboardType: TextInputType.streetAddress,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            errorText: streetError,
            onChanged: (value) {
              if (onStreetChanged != null) {
                onStreetChanged!(value);
              } else {
                onChanged(address.copyWith(streetAddress: value));
              }
            },
          ),
        ],
      ],
    );
  }
}
