import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/ui/icons.dart';

final all = [
  for (final ios in [false, true])
    for (final passport in [false, true])
      chipIllustration(ios: ios, passport: passport),
];

void main() {
  test(
      'the chip illustration only uses the theme colours, so dark mode follows',
      () {
    for (final xml in all) {
      expect(xml, startsWith('<svg viewBox="0 0 240 150"'));
      expect(xml,
          isNot(matches(RegExp(r'#[0-9a-f]{3,6}\b', caseSensitive: false))));
      expect(xml, contains('var(--vn-acc)'));
    }
  });

  test(
      'the reader is in the middle of an Android phone and at the top of an iPhone',
      () {
    expect(chipIllustration(ios: false, passport: false),
        contains('cx="120" cy="80" r="20"'));
    expect(chipIllustration(ios: true, passport: false),
        contains('cx="120" cy="68" r="12"'));
    expect(chipIllustration(ios: true, passport: false),
        isNot(contains('r="20"')));
  });

  test('a passport is drawn closed, with the chip symbol on its cover', () {
    expect(chipIllustration(ios: false, passport: true), contains('r="3.6"'));
    expect(chipIllustration(ios: false, passport: false),
        isNot(contains('r="3.6"')));
  });

  test(
      'the welcome illustration only uses the theme colours, on the same canvas',
      () {
    expect(welcomeIllustration, startsWith('<svg viewBox="0 0 240 150"'));
    expect(welcomeIllustration,
        isNot(matches(RegExp(r'#[0-9a-f]{3,6}\b', caseSensitive: false))));
    // The scan line and the frame's corners are the accent.
    expect(
        welcomeIllustration,
        contains(
            '<rect x="128" y="93" width="88" height="3.5" rx="1.75" fill="var(--vn-acc)" opacity=".85"/>'));
    expect(welcomeIllustration, endsWith('</g></svg>'));
  });

  test('the illustrations match the React Native SDK, number for number', () {
    // Integer coordinates, as JavaScript prints them.
    expect(documentIllustration(DocumentArt.cni),
        contains('<rect x="44" y="27" width="152" height="96" rx="9"'));
    expect(documentIllustration(DocumentArt.passport),
        contains('<rect x="45" y="22" width="150" height="106" rx="6"'));
    expect(documentIllustration(DocumentArt.cniOld),
        contains('<rect x="72" y="12" width="96" height="126" rx="5"'));
    expect(documentIllustration(DocumentArt.back), isNot(contains('.0"')));
  });
}
