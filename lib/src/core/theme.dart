// Colours of the flow: the tokens of @verifner/web and the React Native SDK
// (light and dark), with an Entreprise branding laid on top, then the app's
// own colours.
import 'dart:math' as math;
import 'dart:ui' show Color;

import '../api/types.dart';

/// Every colour the screens use.
final class Palette {
  /// Every colour the screens use.
  const Palette({
    required this.dark,
    required this.bg,
    required this.surface,
    required this.border,
    required this.text,
    required this.mid,
    required this.soft,
    required this.acc,
    required this.accTint,
    required this.onAcc,
    required this.ok,
    required this.okDot,
    required this.okTint,
    required this.warn,
    required this.warnTint,
    required this.bad,
    required this.badTint,
    required this.illo1,
    required this.illo2,
    required this.illo3,
    required this.radius,
    required this.titleColor,
  });

  /// The dark theme.
  final bool dark;

  /// The screen.
  final Color bg;

  /// Cards, tips, fields.
  final Color surface;

  /// Lines around cards and fields.
  final Color border;

  /// Titles and body text.
  final Color text;

  /// Help text under titles.
  final Color mid;

  /// Hints, captions.
  final Color soft;

  /// Buttons, progress, selection, the camera guides.
  final Color acc;

  /// A light wash of the accent.
  final Color accTint;

  /// Text and icons on the accent.
  final Color onAcc;

  /// Success text.
  final Color ok;

  /// Success dot.
  final Color okDot;

  /// Success wash.
  final Color okTint;

  /// Warning text.
  final Color warn;

  /// Warning wash.
  final Color warnTint;

  /// Error text.
  final Color bad;

  /// Error wash.
  final Color badTint;

  /// Illustrations, lightest.
  final Color illo1;

  /// Illustrations, middle.
  final Color illo2;

  /// Illustrations, darkest.
  final Color illo3;

  /// Button corner radius.
  final double radius;

  /// Screen titles.
  final Color titleColor;

  Palette _with({
    Color? bg,
    Color? surface,
    Color? border,
    Color? text,
    Color? mid,
    Color? soft,
    Color? acc,
    Color? accTint,
    Color? onAcc,
    Color? titleColor,
    double? radius,
  }) =>
      Palette(
        dark: dark,
        bg: bg ?? this.bg,
        surface: surface ?? this.surface,
        border: border ?? this.border,
        text: text ?? this.text,
        mid: mid ?? this.mid,
        soft: soft ?? this.soft,
        acc: acc ?? this.acc,
        accTint: accTint ?? this.accTint,
        onAcc: onAcc ?? this.onAcc,
        ok: ok,
        okDot: okDot,
        okTint: okTint,
        warn: warn,
        warnTint: warnTint,
        bad: bad,
        badTint: badTint,
        illo1: illo1,
        illo2: illo2,
        illo3: illo3,
        radius: radius ?? this.radius,
        titleColor: titleColor ?? this.titleColor,
      );
}

const Color _ink = Color(0xff0b0c0e);
const Color _white = Color(0xffffffff);

const Palette _light = Palette(
  dark: false,
  bg: Color(0xffffffff),
  surface: Color(0xfff5f5f7),
  border: Color(0xffe3e3e5),
  text: Color(0xff1d1d1f),
  mid: Color(0xff5f6168),
  soft: Color(0xff8b8e94),
  acc: Color(0xff2e5bff),
  accTint: Color(0xffe9effd),
  onAcc: _white,
  ok: Color(0xff3b7e52),
  okDot: Color(0xff22a052),
  okTint: Color(0xffe2f5e3),
  warn: Color(0xffc25a1f),
  warnTint: Color(0xfffbe7d8),
  bad: Color(0xffd93f37),
  badTint: Color(0xfff8d9d9),
  illo1: Color(0xffffffff),
  illo2: Color(0xffdfe3ea),
  illo3: Color(0xffb9c1ce),
  radius: 12,
  titleColor: Color(0xff1d1d1f),
);

const Palette _dark = Palette(
  dark: true,
  bg: Color(0xff0b0c0e),
  surface: Color(0xff16181d),
  border: Color(0xff262930),
  text: Color(0xffeceef1),
  mid: Color(0xffa4a9b3),
  soft: Color(0xff7c828d),
  acc: Color(0xff4d74ff),
  accTint: Color.fromRGBO(77, 116, 255, 0.16),
  onAcc: _white,
  ok: Color(0xff4cc382),
  okDot: Color(0xff2fbf7a),
  okTint: Color.fromRGBO(47, 191, 122, 0.16),
  warn: Color(0xfff09a5f),
  warnTint: Color.fromRGBO(238, 123, 61, 0.18),
  bad: Color(0xfff26b6b),
  badTint: Color.fromRGBO(242, 107, 107, 0.2),
  illo1: Color(0xff1d2026),
  illo2: Color(0xff2e323a),
  illo3: Color(0xff4a505b),
  radius: 12,
  titleColor: Color(0xffeceef1),
);

const Map<String, double> _radii = {'pill': 999, 'soft': 10, 'square': 4};

double _channel(double c) =>
    c <= 0.03928 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// Relative luminance of a colour, to pick readable text on it.
double luminance(Color c) =>
    0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);

/// The text colour for a background: white or near-black, whichever
/// contrasts more (WCAG ratio). White stays only where it reads, from about
/// 4.6:1.
Color textOn(Color background) {
  final l = luminance(background);
  final white = 1.05 / (l + 0.05);
  final ink = (l + 0.05) / (luminance(_ink) + 0.05);
  return white >= ink ? _white : _ink;
}

/// `#RRGGBB` as a colour; null for anything else.
Color? parseHex(String? hex) {
  if (hex == null || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(hex)) return null;
  return Color(0xff000000 | int.parse(hex.substring(1), radix: 16));
}

/// The colours an app may set; one left out keeps VerifNer's.
final class AppearanceColors {
  /// The colours an app may set.
  const AppearanceColors({
    this.accent,
    this.onAccent,
    this.background,
    this.surface,
    this.border,
    this.text,
    this.textSecondary,
    this.textMuted,
  });

  /// Buttons, progress, selection, the camera guides.
  final Color? accent;

  /// Text and icons on the accent; by default white or near-black from the
  /// accent's lightness.
  final Color? onAccent;

  /// The screen.
  final Color? background;

  /// Cards, tips, fields.
  final Color? surface;

  /// Lines around cards and fields.
  final Color? border;

  /// Titles and body text.
  final Color? text;

  /// Help text under titles.
  final Color? textSecondary;

  /// Hints, captions.
  final Color? textMuted;
}

/// The app's own look for the flow. Logo, texts and button shape come from
/// the console's branding (Entreprise plan).
final class Appearance {
  /// The app's own look for the flow.
  const Appearance({
    this.colors,
    this.darkColors,
    this.fontFamily,
    this.headingFontFamily,
  });

  /// Used in the light theme, and in the dark one when [darkColors] is not
  /// set.
  final AppearanceColors? colors;

  /// Used in the dark theme.
  final AppearanceColors? darkColors;

  /// A font family declared in the app's pubspec, in 400 and 500 (the only
  /// weights the flow draws). Figtree, bundled with the package, when not
  /// set.
  final String? fontFamily;

  /// Screen titles; [fontFamily] when not set.
  final String? headingFontFamily;
}

/// The flow's theme.
enum ThemeChoice {
  /// Light.
  light,

  /// Dark.
  dark,

  /// The phone's.
  auto,
}

Color _tint(Color c, {required bool dark}) =>
    c.withValues(alpha: dark ? 0x33 / 255 : 0x1f / 255);

/// The colours for a theme. [systemDark] is the phone's appearance, used
/// when neither the option nor the branding sets a theme.
Palette palette(
  ThemeChoice theme, {
  required bool systemDark,
  Branding? brand,
  Appearance? appearance,
}) {
  final dark = switch (brand?.theme) {
    'dark' => true,
    'light' => false,
    _ => theme == ThemeChoice.auto ? systemDark : theme == ThemeChoice.dark,
  };
  var out = dark ? _dark : _light;
  final brandColor = parseHex(brand?.color);
  final titleInAccent = brand?.titleColor ?? false;
  if (brandColor != null) {
    out = out._with(
      acc: brandColor,
      accTint: _tint(brandColor, dark: dark),
      onAcc: textOn(brandColor),
    );
  }
  out = out._with(
    radius: _radii[brand?.radius] ?? 12,
    titleColor: titleInAccent ? out.acc : out.text,
  );
  // The app's own colours, the most specific: over VerifNer's and the
  // console's.
  final mine = dark
      ? (appearance?.darkColors ?? appearance?.colors)
      : appearance?.colors;
  if (mine == null) return out;
  final accent = mine.accent;
  out = out._with(
    acc: accent,
    accTint: accent == null ? null : _tint(accent, dark: dark),
    onAcc: mine.onAccent ?? (accent == null ? null : textOn(accent)),
    bg: mine.background,
    surface: mine.surface,
    border: mine.border,
    text: mine.text,
    mid: mine.textSecondary,
    soft: mine.textMuted,
  );
  if (titleInAccent && accent != null) {
    out = out._with(titleColor: accent);
  } else if (!titleInAccent && mine.text != null) {
    out = out._with(titleColor: mine.text);
  }
  return out;
}
