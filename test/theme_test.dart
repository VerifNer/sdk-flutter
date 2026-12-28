// Kept in step with the React Native SDK's src/__tests__/theme.test.ts.
import 'dart:ui' show Color;

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/theme.dart';
import 'package:verifner_flutter/verifner_flutter.dart' show Branding;

const ink = Color(0xff0b0c0e);
const white = Color(0xffffffff);
Color hex(String h) => parseHex(h)!;

Palette light({Branding? brand, Appearance? appearance}) =>
    palette(ThemeChoice.light,
        systemDark: false, brand: brand, appearance: appearance);

void main() {
  test('luminance spans black to white', () {
    expect(luminance(const Color(0xff000000)), 0);
    expect(luminance(white), closeTo(1, 1e-9));
  });

  test('text on a colour is whichever of white and ink contrasts more', () {
    // Dark accents keep white, VerifNer's blue included.
    for (final c in ['#2e5bff', '#2563eb', '#7c3aed', '#e11d48', '#000000']) {
      expect(textOn(hex(c)), white, reason: c);
    }
    // Mid tones a fixed 0.55 cut-off gave white at about 2:1 get ink.
    for (final c in [
      '#f59e0b',
      '#f97316',
      '#16a34a',
      '#06b6d4',
      '#84cc16',
      '#ffffff',
    ]) {
      expect(textOn(hex(c)), ink, reason: c);
    }
  });

  test('an orange accent gets ink, from the console or the app', () {
    expect(light(brand: const Branding(color: '#f97316')).onAcc, ink);
    expect(
      light(
              appearance:
                  Appearance(colors: AppearanceColors(accent: hex('#f97316'))))
          .onAcc,
      ink,
    );
  });

  test('the theme follows the option, then the phone; a branding wins', () {
    expect(palette(ThemeChoice.auto, systemDark: true).dark, isTrue);
    expect(palette(ThemeChoice.auto, systemDark: false).dark, isFalse);
    expect(palette(ThemeChoice.light, systemDark: true).dark, isFalse);
    expect(light(brand: const Branding(theme: 'dark')).dark, isTrue);
  });

  test('a brand colour sets the accent and readable text on it', () {
    final yellow = light(brand: const Branding(color: '#ffd400'));
    expect(yellow.acc, hex('#ffd400'));
    expect(yellow.onAcc, ink);
    final deep = light(
        brand:
            const Branding(color: '#123456', radius: 'pill', titleColor: true));
    expect(deep.onAcc, white);
    expect(deep.radius, 999);
    expect(deep.titleColor, hex('#123456'));
    expect(light(brand: const Branding(color: 'red')).acc, hex('#2e5bff'));
  });

  test("the app's colours apply over VerifNer's and the console's, per theme",
      () {
    final a = Appearance(
      colors: AppearanceColors(
          accent: hex('#f5a524'),
          background: hex('#0c0d10'),
          text: hex('#eceef1')),
      darkColors: AppearanceColors(accent: hex('#ffb84d')),
    );
    final l = light(brand: const Branding(color: '#123456'), appearance: a);
    expect(l.acc, hex('#f5a524'), reason: 'the app wins over the console');
    expect(l.onAcc, ink, reason: 'the same contrast rule as the console');
    expect(
      light(
              appearance: Appearance(
                  colors: AppearanceColors(
                      accent: hex('#f5a524'), onAccent: hex('#15120a'))))
          .onAcc,
      hex('#15120a'),
      reason: 'or the app says',
    );
    expect(l.bg, hex('#0c0d10'));
    expect(l.text, hex('#eceef1'));
    expect(l.titleColor, hex('#eceef1'));
    expect(l.surface, hex('#f5f5f7'), reason: 'one left out keeps the default');
    final d = palette(ThemeChoice.dark, systemDark: false, appearance: a);
    expect(d.acc, hex('#ffb84d'), reason: 'darkColors in the dark theme');
    expect(d.bg, hex('#0b0c0e'), reason: 'darkColors replace colors');
    expect(
      palette(ThemeChoice.dark,
              systemDark: false,
              appearance:
                  Appearance(colors: AppearanceColors(accent: hex('#00aa55'))))
          .acc,
      hex('#00aa55'),
      reason: 'colors serve both without darkColors',
    );
  });

  test('only #RRGGBB is read from the API', () {
    expect(parseHex('#0A7C66'), const Color(0xff0a7c66));
    expect(parseHex('teal'), isNull);
    expect(parseHex('#fff'), isNull);
    expect(parseHex(null), isNull);
  });
}
