// Image work on the phone, as in the React Native SDK's camera/process.ts:
// crop a document to its guide, scale to 1600 px and re-encode to about
// 300 KB for 3G (the same budget as @verifner/web), and score the preview
// frames the live quality gate and the selfie's face checks read. The
// probes read camera frames directly (frame.dart); only the uploads and the
// liveness JPEGs go through the native side.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Rect, Size;

import '../api/types.dart';
import '../core/face.dart';
import '../core/guides.dart';
import '../core/quality.dart';
import '../native/image_ops.dart';
import 'frame.dart';

/// Long edge of an upload: what the API normalises to, so nothing the model
/// uses is lost.
const double maxEdge = 1600;

/// The weight an upload aims for.
const int targetBytes = 300 * 1024;

/// JPEG qualities tried in turn; 0.6 is the floor below which the MRZ
/// starts to smear.
const List<double> qualitySteps = [0.85, 0.75, 0.65, 0.6];

/// Width of a quality probe; `QualityThresholds.minSharpness` is measured
/// at about this size.
const int probeWidth = 320;

/// Long edge of the photo check's copy: the API shrinks what it gets to
/// 1024 px before asking the model.
const double precheckEdge = 1024;

/// The photo check's copy is re-encoded at the uploads' own floor.
const double precheckQuality = 0.6;

/// Long edge of a liveness frame, as in @verifner/web.
const int livenessEdge = 320;

/// Width of the frame the face finder scans, as in @verifner/web.
const int faceProbeWidth = 180;

/// The guide a document was shot under, and the stage it was drawn on.
typedef CropGuide = ({Size stage, Guide guide});

/// The upload for a capture: the region under the guide when [crop] is
/// given (documents shot with the camera), else the whole image (the
/// selfie, a photo from the gallery). The tries that came out too heavy are
/// discarded, and so is [img] when [ownSource] says the flow made it (a
/// camera shot, never a picture from the person's gallery).
Future<ImageFile> prepareUpload(
  ImageFile img,
  ImageOps ops, {
  CropGuide? crop,
  bool ownSource = false,
}) async {
  try {
    final shown = await ops.size(img.path);
    final region = crop == null
        ? Rect.fromLTWH(0, 0, shown.width, shown.height)
        : cropRegion(crop.stage, shown, crop.guide);
    final output = fitWithin(region.size, maxEdge);
    Cropped? out;
    try {
      for (final quality in qualitySteps) {
        final r = await ops.crop(img.path, region, output, quality);
        if (out != null) await ops.discard(out.path);
        out = r;
        if (r.bytes <= targetBytes) break;
      }
    } catch (_) {
      // A later try failed: the earlier, heavier one is not returned.
      if (out != null) await ops.discard(out.path);
      rethrow;
    }
    return ImageFile(out!.path, width: out.width, height: out.height);
  } finally {
    if (ownSource) await ops.discard(img.path);
  }
}

/// The copy of a reviewed photo sent to the photo check: the whole image,
/// at most 1024 px and at quality 0.6, so a slow connection sends much
/// less. Always re-encoded. Null when it cannot be made; the caller deletes
/// it.
Future<ImageFile?> precheckCopy(ImageFile img, ImageOps ops) async {
  try {
    final shown = await ops.size(img.path);
    final r = await ops.crop(
      img.path,
      Rect.fromLTWH(0, 0, shown.width, shown.height),
      fitWithin(shown, precheckEdge),
      precheckQuality,
    );
    return ImageFile(r.path, width: r.width, height: r.height);
  } catch (_) {
    return null;
  }
}

/// A liveness frame: the whole preview frame, upright, at 320 px, JPEG,
/// base64. Nothing is written to disk. Null when it cannot be made.
Future<String?> livenessFrame(CameraFrame frame, ImageOps ops) async {
  try {
    final f = uprightRgba(frame, maxEdge: livenessEdge);
    return base64Encode(await ops.encodeJpeg(f.rgba, f.width, f.height, 0.7));
  } catch (_) {
    return null;
  }
}

/// Scores a preview frame: the guide's region for a document, the oval's
/// for a selfie, at probe size. Null when the frame cannot be read; the
/// caller then treats it as unknown, never as bad.
FrameQuality? probeQuality(CameraFrame frame, Size stage, Guide guide) {
  try {
    final region = cropRegion(stage, frame.upright, guide, 0);
    final g = uprightGray(frame, region, targetWidth: probeWidth);
    return assess(g.gray, g.width, g.height);
  } catch (_) {
    return null;
  }
}

/// The faces in what the person sees (the whole stage, at 180 px wide) and
/// what to fix about them, given the oval guide; null: one face, well
/// placed. [unreadable] when the frame cannot be read.
({FaceProblem? problem, bool unreadable}) probeFace(
  CameraFrame frame,
  Size stage,
  Guide guide,
  FaceFinder finder,
) {
  try {
    final region = visibleRegion(stage, frame.upright);
    final g = uprightGray(frame, region,
        targetWidth: math.min(faceProbeWidth, region.width.round()));
    // The oval's span is a share of the stage width, as in the frame
    // scanned. Mirroring does not matter: the oval is centred.
    return (
      problem: faceProblem(
        finder.detect(g.gray, g.width, g.height),
        g.width.toDouble(),
        g.height.toDouble(),
        span: guide.span,
        ratio: guide.ratio,
      ),
      unreadable: false,
    );
  } catch (_) {
    return (problem: null, unreadable: true);
  }
}
