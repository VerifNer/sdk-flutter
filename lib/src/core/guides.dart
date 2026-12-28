// The guide frames and the geometry that maps them onto a photo. The camera
// preview fills its stage in "cover" mode, so the photo is larger than what
// the person sees; the crop keeps the region under the guide plus a margin,
// in the photo's own pixels. Same guides and margin as @verifner/web and the
// React Native SDK.
import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

/// The cut-out the camera screen draws.
final class Guide {
  /// The cut-out the camera screen draws.
  const Guide({required this.ratio, required this.span, required this.oval});

  /// Width / height of the cut-out.
  final double ratio;

  /// Fraction of the stage width the cut-out spans.
  final double span;

  /// An oval (the selfie) rather than a rounded rectangle.
  final bool oval;
}

/// The guides, by what is photographed.
abstract final class Guides {
  /// An ID card, ISO/IEC 7810 ID-1.
  static const Guide cni = Guide(ratio: 85.6 / 54, span: 0.9, oval: false);

  /// The paper CNI: one page, taller than wide, photographed open.
  static const Guide cniOld = Guide(ratio: 0.72, span: 0.78, oval: false);

  /// A passport's data page, ID-3.
  static const Guide passport = Guide(ratio: 125 / 88, span: 0.9, oval: false);

  /// The face.
  static const Guide selfie = Guide(ratio: 0.78, span: 0.7, oval: true);
}

/// Fraction of the guide's size kept around it when a document is cropped.
const double cropMargin = 0.08;

/// The cut-out in stage coordinates, centred. A guide too tall for the stage
/// (a landscape phone, a short stage) shrinks to fit the height.
Rect guideRect(Size stage, Guide guide) {
  var width = stage.width * guide.span;
  var height = width / guide.ratio;
  final maxH = stage.height * 0.9;
  if (height > maxH) {
    height = maxH;
    width = height * guide.ratio;
  }
  return Rect.fromLTWH(
      (stage.width - width) / 2, (stage.height - height) / 2, width, height);
}

/// The region of an image shown in "cover" mode on [stage] that sits under
/// the guide, grown by [margin] of the guide's size on every side and
/// clamped to the image. Whole numbers, in image pixels.
Rect cropRegion(Size stage, Size image, Guide guide,
    [double margin = cropMargin]) {
  final scale =
      math.max(stage.width / image.width, stage.height / image.height);
  // Image pixels hidden on each side by the cover fit.
  final hiddenX = (image.width * scale - stage.width) / 2 / scale;
  final hiddenY = (image.height * scale - stage.height) / 2 / scale;
  final g = guideRect(stage, guide);
  final mx = g.width * margin;
  final my = g.height * margin;
  final x0 = math.max(0.0, hiddenX + (g.left - mx) / scale);
  final y0 = math.max(0.0, hiddenY + (g.top - my) / scale);
  final x1 = math.min(image.width, hiddenX + (g.right + mx) / scale);
  final y1 = math.min(image.height, hiddenY + (g.bottom + my) / scale);
  final x = x0.floor();
  final y = y0.floor();
  return Rect.fromLTWH(
    x.toDouble(),
    y.toDouble(),
    math.max(1, x1.floor() - x).toDouble(),
    math.max(1, y1.floor() - y).toDouble(),
  );
}

/// The part of an image shown in "cover" mode on [stage]: what the person
/// sees. Whole numbers, in image pixels.
Rect visibleRegion(Size stage, Size image) {
  final scale =
      math.max(stage.width / image.width, stage.height / image.height);
  final width = math.min(image.width, (stage.width / scale).roundToDouble());
  final height = math.min(image.height, (stage.height / scale).roundToDouble());
  return Rect.fromLTWH(
    ((image.width - width) / 2).floorToDouble(),
    ((image.height - height) / 2).floorToDouble(),
    width,
    height,
  );
}

/// [size] scaled down so its long edge is at most [maxEdge] (never up).
Size fitWithin(Size size, double maxEdge) {
  final scale = math.min(1.0, maxEdge / math.max(size.width, size.height));
  return Size(
    math.max(1, (size.width * scale).round()).toDouble(),
    math.max(1, (size.height * scale).round()).toDouble(),
  );
}
