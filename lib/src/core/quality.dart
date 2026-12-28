// Frame quality, pure functions over grayscale bytes. Ported unchanged from
// @verifner/web and the React Native SDK: the thresholds mirror the server's
// blur gate (Laplacian variance), so a frame the SDK accepts is one the API
// will not reject as unreadable.
import 'dart:typed_data';

/// Luma of an RGBA buffer, row-major, one byte per pixel.
Uint8List toGray(List<int> rgba, int width, int height) {
  final out = Uint8List(width * height);
  for (var i = 0, p = 0; i < out.length; i++, p += 4) {
    out[i] = (rgba[p] * 77 + rgba[p + 1] * 150 + rgba[p + 2] * 29) >> 8;
  }
  return out;
}

/// Variance of the 3×3 Laplacian. Higher is sharper; flat images score
/// near 0.
double sharpness(Uint8List gray, int width, int height) {
  if (width < 3 || height < 3) return 0;
  var sum = 0.0;
  var sumSq = 0.0;
  var n = 0;
  for (var y = 1; y < height - 1; y++) {
    final row = y * width;
    for (var x = 1; x < width - 1; x++) {
      final i = row + x;
      final l = 4 * gray[i] -
          gray[i - 1] -
          gray[i + 1] -
          gray[i - width] -
          gray[i + width];
      sum += l;
      sumSq += l * l;
      n++;
    }
  }
  final mean = sum / n;
  return sumSq / n - mean * mean;
}

/// Fraction of pixels blown out to near white: specular glare on a
/// laminated card.
double glare(Uint8List gray, [int threshold = 250]) {
  if (gray.isEmpty) return 0;
  var hot = 0;
  for (final v in gray) {
    if (v >= threshold) hot++;
  }
  return hot / gray.length;
}

/// Mean luma, to refuse frames shot in the dark.
double brightness(Uint8List gray) {
  if (gray.isEmpty) return 0;
  var s = 0;
  for (final v in gray) {
    s += v;
  }
  return s / gray.length;
}

/// What is wrong with a frame.
enum FrameProblem {
  /// Too soft to read.
  blur,

  /// A reflection washes part of it out.
  glare,

  /// Too dark.
  dark,
}

/// A frame's scores, and the problem to show the person.
final class FrameQuality {
  /// A frame's scores.
  const FrameQuality({
    required this.sharpness,
    required this.glare,
    required this.brightness,
    required this.problem,
  });

  /// See [sharpness].
  final double sharpness;

  /// See [glare].
  final double glare;

  /// See [brightness].
  final double brightness;

  /// Null when the frame is good.
  final FrameProblem? problem;
}

/// The gates.
final class QualityThresholds {
  /// The gates.
  const QualityThresholds({
    this.minSharpness = 12,
    this.maxGlare = 0.04,
    this.minBrightness = 40,
  });

  /// Same floor as the API's blur gate, measured on a ~320 px wide crop.
  final double minSharpness;

  /// The most of the frame that may be blown out.
  final double maxGlare;

  /// The least mean luma.
  final double minBrightness;
}

/// The default gates, the same as the other SDKs.
const QualityThresholds quality = QualityThresholds();

/// Scores a grayscale frame and names its worst problem, dark first.
FrameQuality assess(
  Uint8List gray,
  int width,
  int height, [
  QualityThresholds q = quality,
]) {
  final s = sharpness(gray, width, height);
  final g = glare(gray);
  final b = brightness(gray);
  final problem = b < q.minBrightness
      ? FrameProblem.dark
      : g > q.maxGlare
          ? FrameProblem.glare
          : s < q.minSharpness
              ? FrameProblem.blur
              : null;
  return FrameQuality(sharpness: s, glare: g, brightness: b, problem: problem);
}

/// Auto-capture gate: the last [need] assessments must all be clean. A
/// single good frame is luck; several in a row means the phone is held
/// still.
class Stability {
  /// Needs [need] clean frames in a row.
  Stability([this.need = 6]);

  /// Clean frames needed in a row.
  final int need;
  int _streak = 0;

  /// Adds a frame; true once the streak is long enough.
  bool push(FrameQuality q) => pushClean(clean: q.problem == null);

  /// Adds a frame judged by more than its quality (the selfie's face checks
  /// too); true once the streak is long enough.
  bool pushClean({required bool clean}) {
    _streak = clean ? _streak + 1 : 0;
    return _streak >= need;
  }

  /// Clean frames in a row so far.
  int get count => _streak;

  /// Starts again.
  void reset() => _streak = 0;
}
