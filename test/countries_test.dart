// Kept in step with the React Native SDK's src/__tests__/countries.test.ts.
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/countries.dart';
import 'package:verifner_flutter/src/l10n/copy.dart';

void main() {
  test(
      'codes: alpha-3 and alpha-2 both name the country, unknown ones '
      'nothing', () {
    expect(countryOf('ner'), const Country('NER', 'NE'));
    expect(countryOf('SN'), const Country('SEN', 'SN'));
    expect(countryOf('XK'), const Country('RKS', 'XK'));
    expect(countryOf('UTO'), isNull);
    expect(countryOf(''), isNull);
    expect(countryOf(null), isNull);
  });

  test('the list: every code once, alpha-3, and the countries nearby are in it',
      () {
    expect(countryCodes.toSet(), hasLength(countryCodes.length));
    expect(countryCodes.length, greaterThanOrEqualTo(195));
    for (final c in countryCodes) {
      expect(c, matches(RegExp(r'^[A-Z]{3}$')));
    }
    for (final c in nearby) {
      expect(countryCodes, contains(c));
    }
  });

  test(
      'cards: only where the extraction prompt describes one; the paper card '
      'is Niger’s', () {
    expect(cardOf('NER'), CardKind.ner);
    expect(cardOf('MLI'), CardKind.aes);
    expect(cardOf('BFA'), CardKind.aes);
    expect(cardOf('SEN'), CardKind.ecowas);
    expect(cardOf('CIV'), CardKind.ecowas);
    expect(cardOf('GHA'), CardKind.ghana);
    expect(cardOf('NGA'), isNull);
    expect(cardOf('FRA'), isNull);
    expect(hasPaperCard('NER'), isTrue);
    expect(hasPaperCard('MLI'), isFalse);
  });

  test('names come from the generated table, in the flow’s language', () {
    expect(countryName('NER', Lang.fr), 'Niger');
    expect(countryName('DEU', Lang.fr), 'Allemagne');
    expect(countryName('DEU', Lang.en), 'Germany');
    expect(countryName('UTO', Lang.fr), 'UTO');
  });

  test('fold drops accents and apostrophes', () {
    expect(fold('Côte d’Ivoire'), 'cote d ivoire');
    expect(fold('  Émirats  arabes unis '), 'emirats arabes unis');
    expect(fold('Ça été'), 'ca ete');
  });

  test('search: a word start in either language, or the code, sorted by name',
      () {
    expect(searchCountries(countryCodes, 'allem', Lang.fr), ['DEU']);
    expect(searchCountries(countryCodes, 'germ', Lang.fr), ['DEU']);
    expect(searchCountries(countryCodes, 'ivoire', Lang.fr), contains('CIV'));
    expect(searchCountries(countryCodes, 'côte', Lang.fr), contains('CIV'));
    expect(searchCountries(countryCodes, 'sen', Lang.fr), ['SEN']);
    expect(searchCountries(countryCodes, 'ne', Lang.fr), contains('NER'));
    expect(searchCountries(countryCodes, 'zzz', Lang.fr), isEmpty);
    expect(searchCountries(const ['SEN', 'NER', 'BEN'], '', Lang.fr),
        ['BEN', 'NER', 'SEN']);
  });

  test(
      'allowed countries: the option, cleaned; a card flow keeps the '
      'countries whose card is read', () {
    expect(allowedCountries(null, cardOnly: false),
        hasLength(countryCodes.length));
    expect(allowedCountries(const ['sn', 'NER', 'SEN', 'UTO'], cardOnly: false),
        ['SEN', 'NER']);
    expect(allowedCountries(null, cardOnly: true)..sort(),
        ['BFA', 'CIV', 'GHA', 'MLI', 'NER', 'SEN']);
    expect(allowedCountries(const ['FRA', 'SEN'], cardOnly: true), ['SEN']);
    expect(allowedCountries(const ['FRA'], cardOnly: true), ['NER']);
    expect(allowedCountries(const ['UTO'], cardOnly: false), countryCodes);
  });

  test('the generated table names every country in both languages', () {
    for (final c in countryCodes) {
      expect(countryName(c, Lang.fr), isNot(c));
      expect(countryName(c, Lang.en), isNot(c));
    }
  });
}
