// A camera preview frame, as the platform streams it: on Android in the
// sensor's own orientation (usually landscape) and never mirrored; on iOS
// already upright, and mirrored for the front camera. Everything the flow
// asks of it is in upright coordinates; these functions read the sensor's
// pixels through that rotation, so no frame is ever rotated or decoded
// whole.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import '../core/luma.dart';

/// How a frame's bytes are laid out.
enum PixelLayout {
  /// Android: a Y plane then U and V planes, each with its strides.
  yuv420,

  /// iOS: one plane, four bytes per pixel, blue first.
  bgra8888,
}

/// One plane of a frame.
final class FramePlane {
  /// One plane of a frame.
  const FramePlane(this.bytes, this.rowStride, [this.pixelStride = 1]);

  /// Its bytes.
  final Uint8List bytes;

  /// Bytes from one row to the next.
  final int rowStride;

  /// Bytes from one pixel to the next (1 or 2 for U and V).
  final int pixelStride;
}

/// A preview frame.
final class CameraFrame {
  /// A preview frame.
  const CameraFrame({
    required this.width,
    required this.height,
    required this.layout,
    required this.planes,
    this.quarterTurns = 0,
    this.mirrored = false,
  });

  /// In the sensor's orientation.
  final int width;

  /// In the sensor's orientation.
  final int height;

  /// How [planes] are laid out.
  final PixelLayout layout;

  /// The frame's bytes.
  final List<FramePlane> planes;

  /// Quarter turns clockwise that make the frame upright (the sensor
  /// orientation divided by 90).
  final int quarterTurns;

  /// Flipped left to right compared with a photo (iOS's front camera): the
  /// liveness challenge is then sent as the frames show it.
  final bool mirrored;

  int get _q => quarterTurns % 4;

  /// The frame as seen upright.
  Size get upright => _q.isOdd
      ? Size(height.toDouble(), width.toDouble())
      : Size(width.toDouble(), height.toDouble());

  /// The sensor pixel behind upright pixel ([u], [v]): `(x, y)`.
  (int, int) sensorPixel(int u, int v) => switch (_q) {
        1 => (v, height - 1 - u),
        2 => (width - 1 - u, height - 1 - v),
        3 => (width - 1 - v, u),
        _ => (u, v),
      };

  int _luma(int x, int y) {
    final p = planes[0];
    if (layout == PixelLayout.bgra8888) {
      final i = y * p.rowStride + x * 4;
      final b = p.bytes;
      return (b[i + 2] * 77 + b[i + 1] * 150 + b[i] * 29) >> 8;
    }
    return p.bytes[y * p.rowStride + x * p.pixelStride];
  }
}

/// [region] of the upright frame, sampled down to [targetWidth] pixels wide
/// at most, in grey: what the quality checks and the face finder read.
GrayImage uprightGray(CameraFrame f, Rect region, {int targetWidth = 320}) {
  final all = Rect.fromLTWH(0, 0, f.upright.width, f.upright.height);
  final r = region.intersect(all);
  final size = sampledSize(r, targetWidth);
  final w = math.max(1, size.width.toInt());
  final h = math.max(1, size.height.toInt());
  final out = Uint8List(w * h);
  final u0 = r.left.floor();
  final v0 = r.top.floor();
  final su = r.width / w;
  final sv = r.height / h;
  for (var y = 0; y < h; y++) {
    final v = v0 + (y * sv).floor();
    for (var x = 0; x < w; x++) {
      final (sx, sy) = f.sensorPixel(u0 + (x * su).floor(), v);
      out[y * w + x] = f._luma(sx, sy);
    }
  }
  return GrayImage(out, w, h);
}

/// The whole frame, upright, at most [maxEdge] pixels on its long edge, as
/// RGBA: a liveness frame before it is encoded.
({Uint8List rgba, int width, int height}) uprightRgba(CameraFrame f,
    {int maxEdge = 320}) {
  final up = f.upright;
  final scale = math.min(1, maxEdge / math.max(up.width, up.height));
  final w = math.max(1, (up.width * scale).round());
  final h = math.max(1, (up.height * scale).round());
  final out = Uint8List(w * h * 4);
  final su = up.width / w;
  final sv = up.height / h;
  for (var y = 0; y < h; y++) {
    final v = (y * sv).floor();
    for (var x = 0; x < w; x++) {
      final (sx, sy) = f.sensorPixel((x * su).floor(), v);
      final o = (y * w + x) * 4;
      if (f.layout == PixelLayout.bgra8888) {
        final p = f.planes[0];
        final i = sy * p.rowStride + sx * 4;
        out[o] = p.bytes[i + 2];
        out[o + 1] = p.bytes[i + 1];
        out[o + 2] = p.bytes[i];
      } else {
        // Full-range BT.601, what Android's YUV_420_888 carries.
        final yy = f._luma(sx, sy);
        final pu = f.planes[1];
        final pv = f.planes[2];
        final cu =
            pu.bytes[(sy >> 1) * pu.rowStride + (sx >> 1) * pu.pixelStride] -
                128;
        final cv =
            pv.bytes[(sy >> 1) * pv.rowStride + (sx >> 1) * pv.pixelStride] -
                128;
        out[o] = (yy + 1.402 * cv).round().clamp(0, 255);
        out[o + 1] = (yy - 0.344136 * cu - 0.714136 * cv).round().clamp(0, 255);
        out[o + 2] = (yy + 1.772 * cu).round().clamp(0, 255);
      }
      out[o + 3] = 255;
    }
  }
  return (rgba: out, width: w, height: h);
}
