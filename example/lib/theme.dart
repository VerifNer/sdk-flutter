// Nafa's look (a fictional fintech), and the same colours handed to the
// VerifNer flow through `appearance`, so it feels like part of the app.
import 'package:flutter/widgets.dart';
import 'package:verifner_flutter/verifner_flutter.dart';

/// Nafa's colours.
abstract final class C {
  static const bg = Color(0xff0c0d10);
  static const surface = Color(0xff16181d);
  static const surface2 = Color(0xff111317);
  static const border = Color(0xff23262e);
  static const line = Color(0xff333842);
  static const text = Color(0xffeceef1);
  static const mid = Color(0xff9aa1ab);
  static const soft = Color(0xff6f7682);
  static const accent = Color(0xfff5a524);
  static const onAccent = Color(0xff15120a);
  static const ok = Color(0xff6fe0a0);
  static const okBg = Color(0xff17301f);
  static const warn = Color(0xfff5a524);
  static const warnBg = Color(0xff33270f);
  static const bad = Color(0xfff26b6b);
  static const badBg = Color(0xff3a1a1c);
  static const info = Color(0xff8fb0ff);
  static const infoBg = Color(0xff1a2340);
  static const code = Color(0xff0a0b0d);
}

/// A monospace face on both platforms, for times and JSON.
const mono = TextStyle(
  fontFamily: 'monospace',
  fontFamilyFallback: ['Menlo', 'Courier'],
);

/// The flow in Nafa's colours. Fonts: the system's (an app passes its own
/// with `fontFamily`, declared in its pubspec).
const flowAppearance = Appearance(
  colors: AppearanceColors(
    accent: C.accent,
    onAccent: C.onAccent,
    background: C.bg,
    surface: C.surface,
    border: C.border,
    text: C.text,
    textSecondary: C.mid,
    textMuted: C.soft,
  ),
);
