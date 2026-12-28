// From a camera frame to the small grayscale image `quality.dart` and the
// face finder score. The camera streams YUV (Android) or BGRA (iOS) frames:
// the Y plane is already luma, so nothing is decoded. Each function reads a
// region of the frame and samples it down to about `targetWidth` pixels
// wide, nearest neighbour, which is all a sharpness score needs.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

/// A small grayscale image.
final class GrayImage {
  /// A small grayscale image.
  const GrayImage(this.gray, this.width, this.height);

  /// One byte per pixel, row-major.
  final Uint8List gray;

  /// In pixels.
  final int width;

  /// In pixels.
  final int height;
}

/// The size [region] is sampled down to: [targetWidth] wide at most, never
/// up.
Size sampledSize(Rect region, int targetWidth) {
  final w = region.width.round();
  final h = region.height.round();
  if (w <= targetWidth) return Size(w.toDouble(), h.toDouble());
  final scale = targetWidth / w;
  return Size(
      targetWidth.toDouble(), math.max(1, (h * scale).round()).toDouble());
}

/// Samples [region] of a one-byte-per-pixel plane (a YUV frame's Y plane)
/// whose rows are [rowStride] bytes apart.
GrayImage lumaFromPlane(
  Uint8List plane,
  int rowStride,
  Rect region, {
  int targetWidth = 320,
}) =>
    _sample(region, targetWidth, (x, y) => plane[y * rowStride + x]);

/// Samples [region] of a four-bytes-per-pixel frame: `bgra` on iOS, `rgba`
/// otherwise.
GrayImage lumaFromColor(
  Uint8List bytes,
  int rowStride,
  Rect region, {
  required bool bgra,
  int targetWidth = 320,
}) {
  final r = bgra ? 2 : 0;
  final b = bgra ? 0 : 2;
  return _sample(region, targetWidth, (x, y) {
    final p = y * rowStride + x * 4;
    return (bytes[p + r] * 77 + bytes[p + 1] * 150 + bytes[p + b] * 29) >> 8;
  });
}

GrayImage _sample(Rect region, int targetWidth, int Function(int, int) at) {
  final size = sampledSize(region, targetWidth);
  final w = size.width.toInt();
  final h = size.height.toInt();
  final out = Uint8List(w * h);
  final x0 = region.left.floor();
  final y0 = region.top.floor();
  final sx = region.width / w;
  final sy = region.height / h;
  for (var y = 0; y < h; y++) {
    final py = y0 + (y * sy).floor();
    for (var x = 0; x < w; x++) {
      out[y * w + x] = at(x0 + (x * sx).floor(), py);
    }
  }
  return GrayImage(out, w, h);
}
