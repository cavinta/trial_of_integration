import 'package:flutter_test/flutter_test.dart';
import 'package:ridewise/models/local_account.dart';
import 'package:ridewise/models/philippine_address.dart';
import 'package:ridewise/models/registration_data.dart';
import 'package:ridewise/services/local_account_service.dart';
import 'package:ridewise/services/philippine_location_service.dart';

class _FakeLocationService extends PhilippineLocationService {
  @override
  Future<List<PhilippineLocationItem>> getProvinces() async {
    return const [
      PhilippineLocationItem(
        code: PhilippineLocationService.ncrRegionCode,
        name: 'Metro Manila',
        isRegion: true,
      ),
      PhilippineLocationItem(code: '043400000', name: 'Laguna'),
      PhilippineLocationItem(code: '141100000', name: 'Benguet'),
    ];
  }

  @override
  Future<List<PhilippineLocationItem>> getCitiesMunicipalities(
    PhilippineLocationItem province,
  ) async {
    if (province.code == PhilippineLocationService.ncrRegionCode) {
      return const [
        PhilippineLocationItem(code: '137602000', name: 'City of Makati'),
        PhilippineLocationItem(code: '137404000', name: 'Quezon City'),
      ];
    }
    if (province.code == '141100000') {
      return const [
        PhilippineLocationItem(code: '141102000', name: 'City of Baguio'),
      ];
    }
    return const [
      PhilippineLocationItem(code: '043428000', name: 'City of Santa Rosa'),
    ];
  }

  @override
  Future<List<PhilippineLocationItem>> getBarangays(
    PhilippineLocationItem cityMunicipality,
  ) async {
    if (cityMunicipality.code == '137602000') {
      return const [
        PhilippineLocationItem(code: '137602023', name: 'San Antonio'),
        PhilippineLocationItem(code: '137602020', name: 'Poblacion (Pob.)'),
      ];
    }
    if (cityMunicipality.code == '043428000') {
      return const [
        PhilippineLocationItem(code: '043428001', name: 'Santo Domingo'),
      ];
    }
    if (cityMunicipality.code == '141102000') {
      return const [
        PhilippineLocationItem(code: '141102001', name: 'Session Road Area'),
      ];
    }
    return const [];
  }
}

void main() {
  group('PhilippineAddress formatting', () {
    test('formats address and strips duplicate Brgy. prefix', () {
      const addr = PhilippineAddress(
        province: 'Metro Manila',
        provinceCode: '130000000',
        cityMunicipality: 'City of Makati',
        cityMunicipalityCode: '137602000',
        barangay: 'Brgy. San Antonio',
        barangayCode: '137602023',
      );
      expect(addr.isComplete, isTrue);
      expect(
        addr.formatted,
        'Brgy. San Antonio, City of Makati, Metro Manila',
      );
    });

    test('formats full address with street/unit line', () {
      const addr = PhilippineAddress(
        province: 'Metro Manila',
        provinceCode: '130000000',
        cityMunicipality: 'City of Makati',
        cityMunicipalityCode: '137602000',
        barangay: 'San Antonio',
        barangayCode: '137602023',
        streetAddress: 'Unit 4B, 123 Rizal St.',
      );
      expect(addr.isCompleteWithStreet, isTrue);
      expect(
        addr.formatted,
        'Unit 4B, 123 Rizal St., Brgy. San Antonio, City of Makati, Metro Manila',
      );
    });
  });

  group('PhilippineLocationService.matchFromRawText', () {
    test('matches NCR city, barangay, and street from raw ID OCR address',
        () async {
      final service = _FakeLocationService();
      final match = await service.matchFromRawText(
        '123 RIZAL ST., BRGY. SAN ANTONIO, MAKATI CITY',
      );
      expect(match.province?.name, 'Metro Manila');
      expect(match.cityMunicipality?.name, 'City of Makati');
      expect(match.barangay?.name, 'San Antonio');
      expect(match.streetAddress, '123 RIZAL ST.');
      expect(match.isComplete, isTrue);
    });

    test('normalizes Sta./Sto. and (Pob.) and strips ZIP/Philippines from street',
        () async {
      final service = _FakeLocationService();
      final pobMatch = await service.matchFromRawText(
        'Unit 4B, 123 Mabini St., Brgy. Poblacion, Makati City, Metro Manila 1210, Philippines',
      );
      expect(pobMatch.barangay?.name, 'Poblacion (Pob.)');
      expect(pobMatch.streetAddress, 'Unit 4B, 123 Mabini St.');

      final abbrMatch = await service.matchFromRawText(
        'Blk 2 Lot 5, Brgy. Sto. Domingo, Sta. Rosa, Laguna',
      );
      expect(abbrMatch.province?.name, 'Laguna');
      expect(abbrMatch.cityMunicipality?.name, 'City of Santa Rosa');
      expect(abbrMatch.barangay?.name, 'Santo Domingo');
      expect(abbrMatch.streetAddress, 'Blk 2 Lot 5');
    });

    test('infers province for major non-NCR city when province is omitted',
        () async {
      final service = _FakeLocationService();
      final match = await service.matchFromRawText(
        '45 Upper Session Rd., Brgy. Session Road Area, Baguio City 2600',
      );
      expect(match.province?.name, 'Benguet');
      expect(match.cityMunicipality?.name, 'City of Baguio');
      expect(match.barangay?.name, 'Session Road Area');
      expect(match.streetAddress, '45 Upper Session Rd.');
    });

    test('extracts remainder street when commas are omitted or partial',
        () async {
      final service = _FakeLocationService();

      final noCommaMatch = await service.matchFromRawText(
        '123 RIZAL ST. BRGY. SAN ANTONIO MAKATI CITY METRO MANILA 1203',
      );
      expect(noCommaMatch.province?.name, 'Metro Manila');
      expect(noCommaMatch.cityMunicipality?.name, 'City of Makati');
      expect(noCommaMatch.barangay?.name, 'San Antonio');
      expect(noCommaMatch.streetAddress, '123 RIZAL ST.');

      final partialCommaMatch = await service.matchFromRawText(
        'BLK 5 LOT 10 BRGY. POBLACION, MAKATI CITY',
      );
      expect(partialCommaMatch.barangay?.name, 'Poblacion (Pob.)');
      expect(partialCommaMatch.streetAddress, 'BLK 5 LOT 10');

      final noStreetMatch = await service.matchFromRawText(
        'BRGY. SAN ANTONIO, MAKATI CITY, METRO MANILA',
      );
      expect(noStreetMatch.isComplete, isTrue);
      expect(noStreetMatch.streetAddress, isNull);
    });
  });

  group('LocalAccountService structured address persistence', () {
    test('rejects missing street/unit or structured fields and persists both',
        () async {
      final store = InMemoryLocalAccountStore();
      final service = LocalAccountService(store: store);

      final missingStructured = RegistrationData()
        ..setRoles(const [AccountRole.fitter])
        ..updatePersonalInfo(
          firstName: 'Alex',
          lastName: 'Morgan',
          username: 'alexfit',
          email: 'alex@ridewise.app',
          mobileNumber: '09171234567',
          dateOfBirth: DateTime(1995, 5, 10),
          gender: 'Woman',
          address: 'Legacy free text only',
        )
        ..updateCredentials(
          password: 'RiderPass12!',
          confirmPassword: 'RiderPass12!',
          acceptedTerms: true,
        );

      expect(
        () => service.registerAccount(missingStructured),
        throwsA(isA<LocalStorageException>()),
      );

      final missingStreet = RegistrationData()
        ..setRoles(const [AccountRole.aspirant])
        ..updatePersonalInfo(
          firstName: 'Sam',
          lastName: 'Reyes',
          username: 'samrides',
          email: 'sam@ridewise.app',
          mobileNumber: '09181234567',
          dateOfBirth: DateTime(1998, 3, 12),
          gender: 'Man',
          structuredAddress: const PhilippineAddress(
            province: 'Metro Manila',
            provinceCode: '130000000',
            cityMunicipality: 'City of Makati',
            cityMunicipalityCode: '137602000',
            barangay: 'San Antonio',
            barangayCode: '137602023',
          ),
        )
        ..updateCredentials(
          password: 'RiderPass12!',
          confirmPassword: 'RiderPass12!',
          acceptedTerms: true,
        );

      expect(
        () => service.registerAccount(missingStreet),
        throwsA(isA<LocalStorageException>()),
      );

      final complete = RegistrationData()
        ..setRoles(const [AccountRole.fitter])
        ..updatePersonalInfo(
          firstName: 'Alex',
          lastName: 'Morgan',
          username: 'alexfit',
          email: 'alex@ridewise.app',
          mobileNumber: '09171234567',
          dateOfBirth: DateTime(1995, 5, 10),
          gender: 'Woman',
          structuredAddress: const PhilippineAddress(
            province: 'Metro Manila',
            provinceCode: '130000000',
            cityMunicipality: 'City of Makati',
            cityMunicipalityCode: '137602000',
            barangay: 'San Antonio',
            barangayCode: '137602023',
            streetAddress: 'Unit 2A, 456 Mabini St.',
          ),
        )
        ..updateCredentials(
          password: 'RiderPass12!',
          confirmPassword: 'RiderPass12!',
          acceptedTerms: true,
        );

      final account = await service.registerAccount(complete);
      expect(account.province, 'Metro Manila');
      expect(account.cityMunicipality, 'City of Makati');
      expect(account.barangay, 'San Antonio');
      expect(account.streetAddress, 'Unit 2A, 456 Mabini St.');
      expect(
        account.address,
        'Unit 2A, 456 Mabini St., Brgy. San Antonio, City of Makati, Metro Manila',
      );

      complete.updateProfessionalPractice(
        professionalDisplayName: 'Alex · Fitter',
        shopOrBusinessName: 'Cadence Studio',
        structuredBusinessAddress: const PhilippineAddress(
          province: 'Metro Manila',
          provinceCode: '130000000',
          cityMunicipality: 'City of Makati',
          cityMunicipalityCode: '137602000',
          barangay: 'Poblacion',
          barangayCode: '137602020',
          streetAddress: 'Unit 4B, 123 Rizal St.',
        ),
      );

      final updated = await service.saveProfessionalRegistration(
        accountId: account.id,
        data: complete,
      );
      expect(updated.businessProvince, 'Metro Manila');
      expect(updated.businessBarangay, 'Poblacion');
      expect(updated.businessStreetAddress, 'Unit 4B, 123 Rizal St.');
      expect(
        updated.businessAddress,
        'Unit 4B, 123 Rizal St., Brgy. Poblacion, City of Makati, Metro Manila',
      );

      final roundTripped = LocalAccount.fromJson(updated.toJson());
      expect(roundTripped.streetAddress, 'Unit 2A, 456 Mabini St.');
      expect(roundTripped.barangayCode, '137602023');
      expect(roundTripped.businessBarangayCode, '137602020');
      expect(roundTripped.businessStreetAddress, 'Unit 4B, 123 Rizal St.');
    });
  });
}
