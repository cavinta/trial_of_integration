enum IdDocumentType {
  // Top 5 Philippine IDs
  philsys('PhilSys ID', 'Philippine Identification Card (PhilSys / ePhilID)'),
  driversLicense('Driver\'s License', 'LTO Driver\'s License'),
  passport('Passport', 'Philippine Passport'),
  umid('UMID', 'Unified Multi-Purpose ID'),
  postal('Postal ID', 'Philippine Postal ID'),

  // Other supported Philippine IDs
  prc('PRC ID', 'Professional Regulation Commission ID'),
  philhealth('PhilHealth ID', 'Philippine Health Insurance ID'),
  pagibig('Pag-IBIG ID', 'Pag-IBIG Loyalty Card Plus'),
  voters('Voter\'s ID', 'Commission on Elections Voter\'s ID'),
  tin('TIN ID', 'Bureau of Internal Revenue TIN ID');

  final String shortName;
  final String fullName;

  const IdDocumentType(this.shortName, this.fullName);

  String get apiValue => name;

  static IdDocumentType? fromApiValue(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim().toLowerCase();
    for (final value in IdDocumentType.values) {
      if (value.name.toLowerCase() == normalized ||
          value.shortName.toLowerCase() == normalized) {
        return value;
      }
    }
    return null;
  }

  /// Returns all display-friendly names in order
  static List<String> get displayNames =>
      IdDocumentType.values.map((t) => t.shortName).toList();
}
