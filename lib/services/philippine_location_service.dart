import 'dart:convert';
import 'dart:io';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/philippine_address.dart';

/// Exception thrown when PSGC location data cannot be fetched or parsed.
class PhilippineLocationException implements Exception {
  final String message;

  const PhilippineLocationException(this.message);

  @override
  String toString() => message;
}

/// Result of attempting to map raw OCR text to structured PSGC fields.
class MatchedPhilippineAddress {
  final PhilippineLocationItem? province;
  final PhilippineLocationItem? cityMunicipality;
  final PhilippineLocationItem? barangay;
  final String? streetAddress;

  const MatchedPhilippineAddress({
    this.province,
    this.cityMunicipality,
    this.barangay,
    this.streetAddress,
  });

  bool get hasAnyMatch =>
      province != null ||
      cityMunicipality != null ||
      barangay != null ||
      (streetAddress != null && streetAddress!.isNotEmpty);

  bool get isComplete =>
      province != null && cityMunicipality != null && barangay != null;
}

/// Abstract service for retrieving standardized Philippine locations
/// (Provinces + Metro Manila / NCR, Cities/Municipalities, and Barangays).
abstract class PhilippineLocationService {
  static const String ncrRegionCode = '130000000';
  static const String ncrDisplayName = 'Metro Manila';

  static const PhilippineLocationItem metroManilaItem = PhilippineLocationItem(
    code: ncrRegionCode,
    name: ncrDisplayName,
    isRegion: true,
  );

  Future<List<PhilippineLocationItem>> getProvinces();

  Future<List<PhilippineLocationItem>> getCitiesMunicipalities(
    PhilippineLocationItem province,
  );

  Future<List<PhilippineLocationItem>> getBarangays(
    PhilippineLocationItem cityMunicipality,
  );

  /// Best-effort matching of raw address text (e.g., from ID OCR) against
  /// PSGC entries. Never throws; returns whatever levels matched reliably.
  Future<MatchedPhilippineAddress> matchFromRawText(String rawAddress) async {
    final normalizedRaw = normalizeForMatching(rawAddress);
    if (normalizedRaw.isEmpty) {
      return const MatchedPhilippineAddress();
    }

    try {
      final provinces = await getProvinces();
      final matchedProvince = _findBestProvinceMatch(normalizedRaw, provinces);
      if (matchedProvince == null) {
        return const MatchedPhilippineAddress();
      }

      final cities = await getCitiesMunicipalities(matchedProvince);
      final matchedCity = _findBestCityMatch(normalizedRaw, cities);
      if (matchedCity == null) {
        final street = _extractStreetAddress(
          rawAddress,
          province: matchedProvince,
        );
        return MatchedPhilippineAddress(
          province: matchedProvince,
          streetAddress: street,
        );
      }

      final barangays = await getBarangays(matchedCity);
      final matchedBarangay = _findBestBarangayMatch(normalizedRaw, barangays);
      final street = _extractStreetAddress(
        rawAddress,
        province: matchedProvince,
        cityMunicipality: matchedCity,
        barangay: matchedBarangay,
      );
      return MatchedPhilippineAddress(
        province: matchedProvince,
        cityMunicipality: matchedCity,
        barangay: matchedBarangay,
        streetAddress: street,
      );
    } catch (_) {
      return const MatchedPhilippineAddress();
    }
  }

  static String normalizeForMatching(String input) {
    return input
        .toLowerCase()
        .replaceAll('ñ', 'n')
        .replaceAll(RegExp(r'\(\s*pob\.?\s*\)|\(\s*poblacion\s*\)'), ' ')
        .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
        .replaceAll(RegExp(r'\bsto\b'), 'santo')
        .replaceAll(RegExp(r'\bsta\b'), 'santa')
        .replaceAll(RegExp(r'\bgen\b'), 'general')
        .replaceAll(RegExp(r'\bpob\b'), 'poblacion')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static PhilippineLocationItem? _findBestProvinceMatch(
    String normalizedRaw,
    List<PhilippineLocationItem> provinces,
  ) {
    final padded = ' $normalizedRaw ';

    // Check explicit province names first (longest name wins to avoid
    // partial overlaps such as "Camarines Norte" vs "Norte").
    final sorted = [...provinces]
      ..sort((a, b) => b.name.length.compareTo(a.name.length));

    for (final prov in sorted) {
      final key = normalizeForMatching(prov.name);
      if (key.isNotEmpty && padded.contains(' $key ')) {
        return prov;
      }
    }

    // Check NCR / Metro Manila indicators and common NCR city names.
    final ncrItem = provinces.firstWhere(
      (p) => p.code == ncrRegionCode,
      orElse: () => metroManilaItem,
    );
    const ncrHints = [
      'metro manila',
      'ncr',
      'national capital region',
      'makati',
      'quezon city',
      'taguig',
      'pasig',
      'mandaluyong',
      'marikina',
      'san juan',
      'caloocan',
      'malabon',
      'navotas',
      'valenzuela',
      'las pinas',
      'muntinlupa',
      'paranaque',
      'pasay',
      'pateros',
      'manila',
    ];
    for (final hint in ncrHints) {
      if (padded.contains(' $hint ')) {
        return ncrItem;
      }
    }

    // Fallback for major non-NCR cities when the ID omits the province name.
    const cityToProvinceHints = <String, String>{
      'baguio': 'benguet',
      'davao': 'davao del sur',
      'bacolod': 'negros occidental',
      'zamboanga': 'zamboanga del sur',
      'angeles': 'pampanga',
      'olongapo': 'zambales',
      'general santos': 'south cotabato',
      'butuan': 'agusan del norte',
      'tacloban': 'leyte',
      'puerto princesa': 'palawan',
      'naga': 'camarines sur',
      'cagayan de oro': 'misamis oriental',
      'dagupan': 'pangasinan',
      'santiago': 'isabela',
      'lucena': 'quezon',
      'ormoc': 'leyte',
    };
    for (final entry in cityToProvinceHints.entries) {
      if (padded.contains(' ${entry.key} ')) {
        for (final prov in sorted) {
          if (normalizeForMatching(prov.name) == entry.value) {
            return prov;
          }
        }
      }
    }

    return null;
  }

  static PhilippineLocationItem? _findBestCityMatch(
    String normalizedRaw,
    List<PhilippineLocationItem> cities,
  ) {
    final padded = ' $normalizedRaw ';
    final candidates = <_MatchCandidate>[];

    for (final city in cities) {
      final full = normalizeForMatching(city.name);
      if (full.isNotEmpty) {
        candidates.add(_MatchCandidate(city, full));
      }
      final stripped = full
          .replaceFirst(RegExp(r'^city of\s+'), '')
          .replaceFirst(RegExp(r'\s+city$'), '')
          .trim();
      if (stripped.isNotEmpty && stripped != full) {
        candidates.add(_MatchCandidate(city, stripped));
      }
    }

    candidates.sort((a, b) => b.key.length.compareTo(a.key.length));
    for (final candidate in candidates) {
      if (padded.contains(' ${candidate.key} ')) {
        return candidate.item;
      }
    }
    return null;
  }

  static PhilippineLocationItem? _findBestBarangayMatch(
    String normalizedRaw,
    List<PhilippineLocationItem> barangays,
  ) {
    final padded = ' $normalizedRaw ';
    final sorted = [...barangays]
      ..sort((a, b) => b.name.length.compareTo(a.name.length));

    // Prefer explicit "brgy <name>" / "barangay <name>" matches first.
    for (final brgy in sorted) {
      final key = normalizeForMatching(brgy.name);
      if (key.isEmpty) continue;
      if (padded.contains(' brgy $key ') ||
          padded.contains(' barangay $key ') ||
          padded.contains(' bgy $key ')) {
        return brgy;
      }
    }

    for (final brgy in sorted) {
      final key = normalizeForMatching(brgy.name);
      if (key.length >= 4 && padded.contains(' $key ')) {
        return brgy;
      }
    }
    return null;
  }

  static String _phraseToFlexiblePattern(String normalizedPhrase) {
    final tokens = normalizedPhrase
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .map((token) {
      if (token == 'santo') return r'(?:santo|sto\.?)';
      if (token == 'santa') return r'(?:santa|sta\.?)';
      if (token == 'general') return r'(?:general|gen\.?)';
      if (token == 'poblacion') return r'(?:poblacion|pob\.?)';
      return RegExp.escape(token).replaceAll('n', '[nñ]');
    }).toList();
    return tokens.join(r'[\s.\-]+');
  }

  static String? _extractStreetAddress(
    String rawAddress, {
    PhilippineLocationItem? province,
    PhilippineLocationItem? cityMunicipality,
    PhilippineLocationItem? barangay,
  }) {
    var working = rawAddress.trim();
    if (working.isEmpty) return null;

    // 1. Collect all matched administrative phrases (longest first) so we can
    //    strip them even when the ID omits commas between levels.
    final patterns = <String>[];

    if (barangay != null) {
      final brgyNorm = normalizeForMatching(barangay.name);
      if (brgyNorm.isNotEmpty) {
        final brgyFlex = _phraseToFlexiblePattern(brgyNorm);
        patterns.add(r'(?:brgy\.?|barangay|bgy\.?)[\s,]+' + brgyFlex);
        patterns.add(brgyFlex);
      }
    }

    if (cityMunicipality != null) {
      final full = normalizeForMatching(cityMunicipality.name);
      final stripped = full
          .replaceFirst(RegExp(r'^city of\s+'), '')
          .replaceFirst(RegExp(r'\s+city$'), '')
          .trim();
      final cityVariants = <String>{
        if (full.isNotEmpty) full,
        if (stripped.isNotEmpty) ...[
          '$stripped city',
          'city of $stripped',
          stripped,
        ],
      }.toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final variant in cityVariants) {
        patterns.add(_phraseToFlexiblePattern(variant));
      }
    }

    if (province != null) {
      final provVariants = <String>{
        normalizeForMatching(province.name),
        if (province.code == ncrRegionCode) ...[
          'national capital region',
          'metro manila',
          'ncr',
        ],
      }.where((v) => v.isNotEmpty).toList()
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final variant in provVariants) {
        patterns.add(_phraseToFlexiblePattern(variant));
      }
    }

    // 2. Strip trailing country / ZIP code and matched administrative phrases.
    working = working.replaceAll(
      RegExp(r'(?:^|[\s,]+)(?:philippines|pilipinas)(?=$|[\s,])',
          caseSensitive: false),
      ' ',
    );

    for (final pattern in patterns) {
      working = working.replaceAll(
        RegExp(
          r'(?:^|[\s,]+)' + pattern + r'(?=$|[\s,])',
          caseSensitive: false,
        ),
        ', ',
      );
    }

    // Strip any trailing 4-digit Philippine ZIP code and clean up separators
    // while preserving trailing periods in street abbreviations (e.g., "St.").
    working = working
        .replaceAll(RegExp(r'(?:[\s,]+\d{4})+\s*$'), '')
        .replaceAll(RegExp(r'(?:\s*,\s*){2,}'), ', ')
        .replaceAll(RegExp(r'^[,\-\s]+|[,\-\s]+$'), '')
        .trim();

    if (working.length < 3 || !RegExp(r'[A-Za-z]').hasMatch(working)) {
      return null;
    }
    return working;
  }
}

class _MatchCandidate {
  final PhilippineLocationItem item;
  final String key;

  const _MatchCandidate(this.item, this.key);
}

/// Live PSGC API (`https://psgc.gitlab.io/api`) implementation backed by
/// in-memory and `SharedPreferences` caching (30-day TTL with stale fallback).
class PsgcLocationService extends PhilippineLocationService {
  static const String baseUrl = 'https://psgc.gitlab.io/api';
  static const String _cachePrefix = 'ridewise_psgc_cache_v1_';
  static const Duration cacheTtl = Duration(days: 30);
  static const Duration requestTimeout = Duration(seconds: 12);

  static PsgcLocationService shared = PsgcLocationService();

  final Map<String, List<PhilippineLocationItem>> _memoryCache = {};
  final Duration _timeout;
  final HttpClient Function()? _httpClientFactory;

  PsgcLocationService({
    Duration timeout = requestTimeout,
    HttpClient Function()? httpClientFactory,
  })  : _timeout = timeout,
        _httpClientFactory = httpClientFactory;

  @override
  Future<List<PhilippineLocationItem>> getProvinces() async {
    const cacheKey = 'provinces';
    final items = await _loadList(
      cacheKey: cacheKey,
      url: '$baseUrl/provinces/',
    );

    final hasNcr = items.any(
      (item) => item.code == PhilippineLocationService.ncrRegionCode,
    );
    final merged = <PhilippineLocationItem>[
      if (!hasNcr) PhilippineLocationService.metroManilaItem,
      ...items,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    return List<PhilippineLocationItem>.unmodifiable(merged);
  }

  @override
  Future<List<PhilippineLocationItem>> getCitiesMunicipalities(
    PhilippineLocationItem province,
  ) async {
    final code = province.code.trim();
    if (code.isEmpty) return const [];

    final isNcr =
        province.isRegion || code == PhilippineLocationService.ncrRegionCode;
    final url = isNcr
        ? '$baseUrl/regions/$code/cities-municipalities/'
        : '$baseUrl/provinces/$code/cities-municipalities/';

    final items = await _loadList(
      cacheKey: 'cities_$code',
      url: url,
    );

    final sorted = [...items]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return List<PhilippineLocationItem>.unmodifiable(sorted);
  }

  @override
  Future<List<PhilippineLocationItem>> getBarangays(
    PhilippineLocationItem cityMunicipality,
  ) async {
    final code = cityMunicipality.code.trim();
    if (code.isEmpty) return const [];

    final items = await _loadList(
      cacheKey: 'barangays_$code',
      url: '$baseUrl/cities-municipalities/$code/barangays/',
    );

    final sorted = [...items]
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return List<PhilippineLocationItem>.unmodifiable(sorted);
  }

  Future<List<PhilippineLocationItem>> _loadList({
    required String cacheKey,
    required String url,
  }) async {
    final inMemory = _memoryCache[cacheKey];
    if (inMemory != null && inMemory.isNotEmpty) {
      return inMemory;
    }

    List<PhilippineLocationItem>? staleDiskItems;
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedRaw = prefs.getString('$_cachePrefix$cacheKey');
      if (cachedRaw != null && cachedRaw.isNotEmpty) {
        final decoded = jsonDecode(cachedRaw);
        if (decoded is Map<String, dynamic>) {
          final savedAtMs = (decoded['savedAt'] as num?)?.toInt() ?? 0;
          final rawItems = decoded['items'];
          if (rawItems is List) {
            final parsed = rawItems
                .whereType<Map>()
                .map(
                  (e) => PhilippineLocationItem.fromJson(
                    Map<String, dynamic>.from(e),
                  ),
                )
                .where((item) => item.code.isNotEmpty && item.name.isNotEmpty)
                .toList();
            if (parsed.isNotEmpty) {
              staleDiskItems = parsed;
              final age = DateTime.now().difference(
                DateTime.fromMillisecondsSinceEpoch(savedAtMs),
              );
              if (age <= cacheTtl) {
                _memoryCache[cacheKey] = parsed;
                return parsed;
              }
            }
          }
        }
      }
    } catch (_) {
      // Ignore cache read failures (e.g., headless tests without plugin init).
    }

    try {
      final fetched = await _fetchFromNetwork(url);
      _memoryCache[cacheKey] = fetched;
      _saveToDiskCache(cacheKey, fetched);
      return fetched;
    } on SocketException {
      if (staleDiskItems != null && staleDiskItems.isNotEmpty) {
        _memoryCache[cacheKey] = staleDiskItems;
        return staleDiskItems;
      }
      throw const PhilippineLocationException(
        'No internet connection. Please connect to load Philippine locations.',
      );
    } on PhilippineLocationException {
      if (staleDiskItems != null && staleDiskItems.isNotEmpty) {
        _memoryCache[cacheKey] = staleDiskItems;
        return staleDiskItems;
      }
      rethrow;
    } catch (_) {
      if (staleDiskItems != null && staleDiskItems.isNotEmpty) {
        _memoryCache[cacheKey] = staleDiskItems;
        return staleDiskItems;
      }
      throw const PhilippineLocationException(
        'Unable to load Philippine locations right now. Please try again.',
      );
    }
  }

  Future<List<PhilippineLocationItem>> _fetchFromNetwork(String url) async {
    final client = _httpClientFactory?.call() ?? HttpClient();
    client.connectionTimeout = _timeout;
    try {
      final request = await client.getUrl(Uri.parse(url)).timeout(_timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final response = await request.close().timeout(_timeout);
      if (response.statusCode != HttpStatus.ok) {
        throw const PhilippineLocationException(
          'Location service returned an unexpected response. Please try again.',
        );
      }

      final body = await response.transform(utf8.decoder).join().timeout(_timeout);
      final decoded = jsonDecode(body);
      if (decoded is! List) {
        throw const PhilippineLocationException(
          'Received invalid location data. Please try again.',
        );
      }

      final items = decoded
          .whereType<Map>()
          .map(
            (entry) => PhilippineLocationItem.fromJson(
              Map<String, dynamic>.from(entry),
            ),
          )
          .where((item) => item.code.isNotEmpty && item.name.isNotEmpty)
          .toList();

      return items;
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _saveToDiskCache(
    String cacheKey,
    List<PhilippineLocationItem> items,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode({
        'savedAt': DateTime.now().millisecondsSinceEpoch,
        'items': items.map((item) => item.toJson()).toList(),
      });
      await prefs.setString('$_cachePrefix$cacheKey', payload);
    } catch (_) {
      // Best-effort cache write.
    }
  }
}
