// The access key printed in the MRZ that unlocks a document's chip (BAC, and
// PACE with the MRZ as password): document number, date of birth and date of
// expiry. The chip refuses a wrong key, which is also what keeps a stranger
// with a phone from reading a passport in a bag.

/// The chip access key.
final class MrzKey {
  /// Throws an [ArgumentError] naming the field that is not in MRZ form.
  MrzKey({
    required this.documentNumber,
    required this.dateOfBirth,
    required this.dateOfExpiry,
  }) {
    if (!RegExp(r'^[A-Z0-9<]+$').hasMatch(documentNumber)) {
      throw ArgumentError.value(
          documentNumber, 'documentNumber', 'must be MRZ characters');
    }
    if (!_date.hasMatch(dateOfBirth)) {
      throw ArgumentError.value(dateOfBirth, 'dateOfBirth', 'must be YYMMDD');
    }
    if (!_date.hasMatch(dateOfExpiry)) {
      throw ArgumentError.value(dateOfExpiry, 'dateOfExpiry', 'must be YYMMDD');
    }
  }

  /// The key from MRZ lines read by the camera or typed by the person: TD3
  /// (passport, 2×44) or TD1 (ID card, 3×30). A TD1 document number longer
  /// than nine characters continues in the optional data (ICAO 9303-5 note
  /// j); the whole number is the key.
  factory MrzKey.fromMrz(List<String> lines) {
    final l = [for (final s in lines) s.trim().toUpperCase()];
    if (l.length == 2 && l.every((s) => s.length == 44)) {
      final two = l[1];
      return MrzKey(
        documentNumber: _trimFiller(two.substring(0, 9)),
        dateOfBirth: two.substring(13, 19),
        dateOfExpiry: two.substring(21, 27),
      );
    }
    if (l.length == 3 && l.every((s) => s.length == 30)) {
      final one = l[0];
      final two = l[1];
      var documentNumber = _trimFiller(one.substring(5, 14));
      if (one[14] == '<') {
        // Long number: the rest is in the optional data up to the first
        // filler, its last character being the check digit.
        final rest = one.substring(15).split('<').first;
        if (rest.length < 2) {
          throw ArgumentError(
              'TD1 long document number without its continuation');
        }
        documentNumber =
            one.substring(5, 14) + rest.substring(0, rest.length - 1);
      }
      return MrzKey(
        documentNumber: documentNumber,
        dateOfBirth: two.substring(0, 6),
        dateOfExpiry: two.substring(8, 14),
      );
    }
    throw ArgumentError('MRZ must be 2×44 (passport) or 3×30 (ID card)');
  }

  /// As printed in the MRZ, without its fillers.
  final String documentNumber;

  /// YYMMDD.
  final String dateOfBirth;

  /// YYMMDD.
  final String dateOfExpiry;

  static final RegExp _date = RegExp(r'^\d{6}$');

  static String _trimFiller(String s) => s.replaceFirst(RegExp(r'<+$'), '');

  @override
  bool operator ==(Object other) =>
      other is MrzKey &&
      other.documentNumber == documentNumber &&
      other.dateOfBirth == dateOfBirth &&
      other.dateOfExpiry == dateOfExpiry;

  @override
  int get hashCode => Object.hash(documentNumber, dateOfBirth, dateOfExpiry);

  /// Never the values: they are personal data.
  @override
  String toString() => 'MrzKey(…)';
}
