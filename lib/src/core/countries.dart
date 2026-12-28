// The issuing country the person picks on the document screen, as in
// @verifner/web and the React Native SDK. Pure: the list, the documents
// read for each country, the search. The table is generated
// (country_data.dart).
//
// What each country offers follows the API's supported documents: a
// passport for every ICAO state; an identity card only where the extraction
// prompt describes it.
import '../l10n/copy.dart';
import 'country_data.dart';

/// A country, by its codes.
final class Country {
  /// A country, by its codes.
  const Country(this.code, this.alpha2);

  /// Alpha-3, as a passport's MRZ writes it: NER, SEN.
  final String code;

  /// Alpha-2, for the name and the flag: NE, SN.
  final String alpha2;

  @override
  bool operator ==(Object other) =>
      other is Country && other.code == code && other.alpha2 == alpha2;

  @override
  int get hashCode => Object.hash(code, alpha2);

  @override
  String toString() => 'Country($code)';
}

final Map<String, String> _alpha2 = {
  for (final e in alpha3.entries) e.value: e.key,
};

/// Every country the picker offers, alpha-3.
final List<String> countryCodes = List.unmodifiable(alpha3.values);

/// Shown first, before the alphabetical list: the countries whose cards are
/// read, and their neighbours.
const List<String> nearby = [
  'NER', 'MLI', 'BFA', 'SEN', 'CIV', 'GHA', 'NGA', 'BEN', 'TGO', 'TCD', //
];

/// Which identity card is read for a country, and how the picker describes
/// it.
enum CardKind {
  /// The AES card (Mali, Burkina Faso).
  aes,

  /// Niger's cards: the AES card and the older plastic one.
  ner,

  /// The ECOWAS biometric card.
  ecowas,

  /// The Ghana Card.
  ghana,
}

const Map<String, CardKind> _cards = {
  'NER': CardKind.ner,
  'MLI': CardKind.aes,
  'BFA': CardKind.aes,
  'SEN': CardKind.ecowas,
  'CIV': CardKind.ecowas,
  'GHA': CardKind.ghana,
};

/// The card read for this country, or null: then only the passport is
/// offered.
CardKind? cardOf(String code) => _cards[code];

/// The paper CNI (one page, no MRZ) exists only in Niger.
bool hasPaperCard(String code) => code == 'NER';

/// NER, ner, NE or ne → the country; anything else → null.
Country? countryOf(String? input) {
  if (input == null) return null;
  final c = input.trim().toUpperCase();
  if (c.length == 3 && _alpha2.containsKey(c)) return Country(c, _alpha2[c]!);
  if (c.length == 2 && alpha3.containsKey(c)) return Country(alpha3[c]!, c);
  return null;
}

/// The country's name in the flow's language; the code when it has none.
String countryName(String code, Lang lang) {
  final c = countryOf(code);
  if (c == null) return code;
  final n = countryNames[c.alpha2];
  if (n == null) return c.code;
  return lang == Lang.fr ? n.$1 : n.$2;
}

final RegExp _punctuation = RegExp(r"[’'`\-.]");
final RegExp _spaces = RegExp(r'\s+');

/// Lower case, without accents or apostrophes: « Côte d’Ivoire » →
/// « cote d ivoire ».
String fold(String s) {
  final b = StringBuffer();
  for (final ch in s.split('')) {
    b.write(accents[ch] ?? ch);
  }
  return b
      .toString()
      .replaceAll(_punctuation, ' ')
      .replaceAll(_spaces, ' ')
      .trim()
      .toLowerCase();
}

/// The countries matching what the person typed: a word of the name starts
/// with it (in either language, so « Allemagne » and « Germany » both find
/// DEU), or it is the code. Sorted by name in the flow's language.
List<String> searchCountries(List<String> codes, String query, Lang lang) {
  final q = fold(query);
  final other = lang == Lang.fr ? Lang.en : Lang.fr;
  // Compared folded, so the order does not depend on a collation.
  int byName(String a, String b) =>
      fold(countryName(a, lang)).compareTo(fold(countryName(b, lang)));
  if (q.isEmpty) return [...codes]..sort(byName);
  bool hit(String name) {
    final f = fold(name);
    return f.startsWith(q) || f.contains(' $q');
  }

  return [
    for (final code in codes)
      if (countryOf(code) case final c?)
        if (hit(countryName(code, lang)) ||
            hit(countryName(code, other)) ||
            q == c.code.toLowerCase() ||
            q == c.alpha2.toLowerCase())
          code,
  ]..sort(byName);
}

/// The countries a flow offers: [option] when given (unknown codes
/// dropped), else all (also when no code given is known); a flow that asks
/// for a card keeps the countries whose card is read.
List<String> allowedCountries(List<String>? option, {required bool cardOnly}) {
  final named = <String>{
    for (final c in option ?? const <String>[])
      if (countryOf(c) case final country?) country.code,
  }.toList();
  // No usable code given: every country, rather than a flow nobody can get
  // through.
  var list = named.isNotEmpty ? named : countryCodes;
  if (cardOnly) {
    list = [
      for (final c in list)
        if (cardOf(c) != null) c,
    ];
  }
  return list.isNotEmpty ? list : const ['NER'];
}
