// Face detection for the selfie guide: is there exactly one face, big
// enough, centred in the oval. The same detector as @verifner/web and the
// React Native SDK: a port of pico.js by Nenad Markus (MIT,
// https://github.com/nenadmarkus/picojs) with its `facefinder` cascade (MIT,
// https://github.com/nenadmarkus/pico), shipped in the package as
// assets/facefinder (licence beside it). Pure Dart. If it cannot load, the
// selfie falls back to the sharpness and light checks alone.
import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:http/http.dart' as http;

/// `faceModel`'s default: the cascade that ships in the package, no
/// download.
const String builtinFaceModel = 'builtin';

/// The same cascade on cdn.verifner.com, as @verifner/web loads it.
const String faceModelUrl = 'https://cdn.verifner.com/models/facefinder';

/// How long a download may take before the selfie goes on without face
/// checks.
const Duration faceModelTimeout = Duration(seconds: 10);

const String _asset = 'packages/verifner_flutter/assets/facefinder';

/// One hit: centre row and column, size, score (pico's tuple).
typedef Detection = ({double row, double col, double size, double score});

/// Scores a window centred at (r, c) of size s over a grayscale image whose
/// rows are `ldim` pixels long. Positive: a face.
/// The window size stays fractional, as in pico.js: only each sampled
/// position is truncated.
typedef Classify = double Function(
    int r, int c, double s, Uint8List pixels, int ldim);

/// Builds the classifier from a cascade file. Throws a [FormatException]
/// on anything that is not one.
Classify unpackCascade(Uint8List bytes) {
  if (bytes.length < 16) throw const FormatException('not a pico cascade');
  final view = ByteData.sublistView(bytes);
  // The first 8 bytes are the version and training data.
  var p = 8;
  final tdepth = view.getInt32(p, Endian.little);
  p += 4;
  final ntrees = view.getInt32(p, Endian.little);
  p += 4;
  // A wrong file (an HTML page served for a missing path) must fail here,
  // not detect nonsense.
  if (tdepth < 1 || tdepth > 12 || ntrees < 1 || ntrees > 5000) {
    throw const FormatException('not a pico cascade');
  }
  final pow2 = 1 << tdepth;
  if (bytes.length != 16 + ntrees * (4 * pow2 - 4 + 4 * pow2 + 4)) {
    throw const FormatException('truncated cascade');
  }
  final tcodes = Int8List(ntrees * 4 * pow2);
  final tpreds = Float32List(ntrees * pow2);
  final thresh = Float32List(ntrees);
  for (var t = 0; t < ntrees; t++) {
    // Binary tests of the internal nodes; the first four codes are padding.
    final n = 4 * pow2 - 4;
    tcodes.setRange(t * 4 * pow2 + 4, t * 4 * pow2 + 4 + n,
        Int8List.sublistView(bytes, p, p + n));
    p += n;
    for (var i = 0; i < pow2; i++) {
      tpreds[t * pow2 + i] = view.getFloat32(p, Endian.little);
      p += 4;
    }
    thresh[t] = view.getFloat32(p, Endian.little);
    p += 4;
  }
  return (r, c, s, pixels, ldim) {
    final r8 = r * 256;
    final c8 = c * 256;
    var root = 0;
    var o = 0.0;
    for (var i = 0; i < ntrees; i++) {
      var idx = 1;
      for (var j = 0; j < tdepth; j++) {
        final k = root + 4 * idx;
        final a = pixels[((r8 + tcodes[k] * s).toInt() >> 8) * ldim +
            ((c8 + tcodes[k + 1] * s).toInt() >> 8)];
        final b = pixels[((r8 + tcodes[k + 2] * s).toInt() >> 8) * ldim +
            ((c8 + tcodes[k + 3] * s).toInt() >> 8)];
        idx = 2 * idx + (a <= b ? 1 : 0);
      }
      o += tpreds[pow2 * i + idx - pow2];
      if (o <= thresh[i]) return -1;
      root += 4 * pow2;
    }
    return o - thresh[ntrees - 1];
  };
}

/// How the classifier slides over an image.
final class ScanParams {
  /// How the classifier slides over an image.
  const ScanParams({
    required this.shiftFactor,
    required this.minSize,
    required this.maxSize,
    required this.scaleFactor,
  });

  /// Step between windows, as a share of their size.
  final double shiftFactor;

  /// Smallest window, in pixels.
  final double minSize;

  /// Largest window, in pixels.
  final double maxSize;

  /// Growth from one scale to the next.
  final double scaleFactor;
}

/// Slides the classifier over a grayscale image at growing scales.
List<Detection> runCascade(
  Uint8List gray,
  int rows,
  int cols,
  Classify classify,
  ScanParams p,
) {
  final out = <Detection>[];
  for (var scale = p.minSize; scale <= p.maxSize; scale *= p.scaleFactor) {
    final step = math.max(p.shiftFactor * scale, 1).toInt();
    final offset = (scale / 2 + 1).toInt();
    for (var r = offset; r <= rows - offset; r += step) {
      for (var c = offset; c <= cols - offset; c += step) {
        final q = classify(r, c, scale, gray, cols);
        if (q > 0) {
          out.add((
            row: r.toDouble(),
            col: c.toDouble(),
            size: scale,
            score: q,
          ));
        }
      }
    }
  }
  return out;
}

double _iou(Detection a, Detection b) {
  final overR = math.max(
      0.0,
      math.min(a.row + a.size / 2, b.row + b.size / 2) -
          math.max(a.row - a.size / 2, b.row - b.size / 2));
  final overC = math.max(
      0.0,
      math.min(a.col + a.size / 2, b.col + b.size / 2) -
          math.max(a.col - a.size / 2, b.col - b.size / 2));
  return overR * overC / (a.size * a.size + b.size * b.size - overR * overC);
}

/// Non-maximum suppression: overlapping hits become one detection, their
/// scores summed.
List<Detection> cluster(List<Detection> dets, [double threshold = 0.2]) {
  final sorted = [...dets]..sort((a, b) => b.score.compareTo(a.score));
  final taken = List<bool>.filled(sorted.length, false);
  final out = <Detection>[];
  for (var i = 0; i < sorted.length; i++) {
    if (taken[i]) continue;
    var r = 0.0, c = 0.0, s = 0.0, q = 0.0;
    var n = 0;
    for (var j = i; j < sorted.length; j++) {
      if (_iou(sorted[i], sorted[j]) > threshold) {
        taken[j] = true;
        r += sorted[j].row;
        c += sorted[j].col;
        s += sorted[j].size;
        q += sorted[j].score;
        n++;
      }
    }
    out.add((row: r / n, col: c / n, size: s / n, score: q));
  }
  return out;
}

/// Keeps the last few frames' detections, so one missed frame does not
/// flip the message.
class DetectionMemory {
  /// Remembers [size] frames.
  DetectionMemory([int size = 5])
      : _frames = List.generate(size, (_) => <Detection>[]);

  final List<List<Detection>> _frames;
  int _i = 0;

  /// Adds a frame's hits and returns those of the frames remembered.
  List<Detection> push(List<Detection> dets) {
    _frames[_i] = dets;
    _i = (_i + 1) % _frames.length;
    return [for (final f in _frames) ...f];
  }
}

/// Above this clustered score a detection counts as a face (pico's webcam
/// demo uses 50).
const double faceScore = 50;

/// What the person should fix.
enum FaceProblem {
  /// No face in the frame.
  noFace,

  /// More than one.
  manyFaces,

  /// Too far: come closer.
  faceFar,

  /// Too close: move back.
  faceClose,

  /// Not in the oval.
  faceOffCenter,
}

/// What the person should fix, from the faces found in a frame of the whole
/// stage ([width] × [height]), given the oval guide centred in it. Null:
/// one face, the right size, in the oval.
FaceProblem? faceProblem(
  List<Detection> faces,
  double width,
  double height, {
  required double span,
  required double ratio,
}) {
  final real = [
    for (final f in faces)
      if (f.score >= faceScore) f,
  ];
  if (real.isEmpty) return FaceProblem.noFace;
  if (real.length > 1) return FaceProblem.manyFaces;
  final f = real.single;
  final ovalW = width * span;
  final ovalH = ovalW / ratio;
  // pico's box is the face itself, a little narrower than the head the oval
  // frames.
  if (f.size < ovalW * 0.42) return FaceProblem.faceFar;
  if (f.size > ovalW * 1.05) return FaceProblem.faceClose;
  if ((f.col - width / 2).abs() > ovalW * 0.18 ||
      (f.row - height / 2).abs() > ovalH * 0.16) {
    return FaceProblem.faceOffCenter;
  }
  return null;
}

/// Finds faces in grayscale frames.
class FaceFinder {
  /// A finder from a cascade file; throws a [FormatException] if it is not
  /// one.
  FaceFinder.fromBytes(Uint8List bytes) : _classify = unpackCascade(bytes);

  final Classify _classify;
  final DetectionMemory _memory = DetectionMemory();

  /// Faces in a grayscale frame, clustered and smoothed over the last
  /// frames.
  List<Detection> detect(Uint8List gray, int width, int height) {
    final small = math.min(width, height).toDouble();
    final dets = runCascade(
      gray,
      height,
      width,
      _classify,
      ScanParams(
        shiftFactor: 0.1,
        minSize: (small * 0.15).roundToDouble(),
        maxSize: small,
        scaleFactor: 1.1,
      ),
    );
    // As in pico's own demo: merge the raw hits of the last frames, then
    // cluster, then threshold.
    return cluster(_memory.push(dets), 0.2);
  }
}

final Map<String, Future<FaceFinder?>> _loads = {};

/// The detector: [builtinFaceModel] reads the cascade in the package, a URL
/// downloads one (within [timeout]). Loaded once; null when it cannot, and
/// the selfie goes on without it. A failure is forgotten, so the next selfie
/// tries again.
Future<FaceFinder?> loadFaceFinder({
  String model = builtinFaceModel,
  Duration timeout = faceModelTimeout,
  http.Client? httpClient,
}) =>
    _loads[model] ??= () async {
      try {
        final Uint8List bytes;
        if (model == builtinFaceModel) {
          final data = await rootBundle.load(_asset);
          bytes = Uint8List.sublistView(data);
        } else {
          bytes = await _download(model, timeout, httpClient);
        }
        return FaceFinder.fromBytes(bytes);
      } catch (_) {
        unawaited(_loads.remove(model));
        return null;
      }
    }();

Future<Uint8List> _download(
    String url, Duration timeout, http.Client? given) async {
  final client = given ?? http.Client();
  final stop = Completer<void>();
  try {
    final req =
        http.AbortableRequest('GET', Uri.parse(url), abortTrigger: stop.future);
    // The limit covers the whole exchange: a server that never answers must
    // not hold the selfie.
    final r =
        await client.send(req).then(http.Response.fromStream).timeout(timeout);
    if (r.statusCode != 200) throw http.ClientException('${r.statusCode}');
    return r.bodyBytes;
  } finally {
    if (!stop.isCompleted) stop.complete();
    if (given == null) client.close();
  }
}
