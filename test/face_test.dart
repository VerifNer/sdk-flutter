// Kept in step with the React Native SDK's src/__tests__/face.test.ts.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:verifner_flutter/src/core/face.dart';
import 'package:verifner_flutter/src/core/guides.dart';

import 'fake_http.dart';

const w = 180.0;
const h = 240.0;
final oval = Guides.selfie;

Detection face(double r, double c, double s, [double q = faceScore + 10]) =>
    (row: r, col: c, size: s, score: q);

FaceProblem? problem(List<Detection> f) =>
    faceProblem(f, w, h, span: oval.span, ratio: oval.ratio);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('one well-placed face is fine; the rest says what to fix', () {
    final ovalW = w * oval.span;
    expect(problem([face(h / 2, w / 2, ovalW * 0.7)]), isNull);
    expect(problem([]), FaceProblem.noFace);
    expect(problem([face(h / 2, w / 2, ovalW * 0.7, faceScore - 1)]),
        FaceProblem.noFace,
        reason: 'weak hits do not count');
    expect(problem([face(h / 2, w / 2, ovalW * 0.7), face(40, 40, 50)]),
        FaceProblem.manyFaces);
    expect(problem([face(h / 2, w / 2, ovalW * 0.3)]), FaceProblem.faceFar);
    expect(problem([face(h / 2, w / 2, ovalW * 1.2)]), FaceProblem.faceClose);
    expect(problem([face(h / 2, w / 2 + ovalW * 0.3, ovalW * 0.7)]),
        FaceProblem.faceOffCenter);
    expect(problem([face(h / 2 - ovalW, w / 2, ovalW * 0.7)]),
        FaceProblem.faceOffCenter);
  });

  test(
      'clustering merges overlapping hits and sums their scores; memory '
      'spans frames', () {
    final merged = cluster([
      face(100, 100, 50, 10),
      face(102, 101, 52, 12),
      face(30, 30, 20, 5),
    ]);
    expect(merged, hasLength(2));
    expect(merged.first.score, 22);
    final m = DetectionMemory(3);
    m.push([face(1, 1, 1, 1)]);
    m.push([]);
    expect(m.push([face(2, 2, 2, 2)]), hasLength(2));
    expect(m.push([]), hasLength(1), reason: 'the oldest frame drops out');
  });

  test('the face frame is what the person sees of a cover-fitted image', () {
    // A 4:3 portrait photo on a taller stage: the sides are hidden.
    expect(visibleRegion(const Size(300, 500), const Size(960, 1280)),
        const Rect.fromLTWH(96, 0, 768, 1280));
    // A stage of the same shape: everything shows.
    expect(visibleRegion(const Size(300, 400), const Size(960, 1280)),
        const Rect.fromLTWH(0, 0, 960, 1280));
  });

  test('the cascade in the package unpacks and runs, with no download',
      () async {
    final bytes = File('assets/facefinder').readAsBytesSync();
    expect(bytes.length, 239632);
    expect(() => unpackCascade(bytes), returnsNormally);
    final finder = await loadFaceFinder();
    expect(finder, isNotNull, reason: 'the built-in detector loads');
    expect(await loadFaceFinder(), same(finder), reason: 'once');
    // A flat grey frame holds no face.
    expect(
        finder!.detect(
            Uint8List(180 * 240)..fillRange(0, 180 * 240, 128), 180, 240),
        isEmpty);
  });

  test('a download that stalls gives up, and the next selfie tries again',
      () async {
    const url = 'https://example.test/stalled-facefinder';
    final h = FakeHttp([
      Drive((_) => Completer<http.StreamedResponse>().future),
      Drive((_) => Completer<http.StreamedResponse>().future),
    ]);
    const quick = Duration(milliseconds: 20);
    expect(await loadFaceFinder(model: url, timeout: quick, httpClient: h),
        isNull);
    await Future<void>.delayed(Duration.zero);
    expect(h.sent.first.aborted, isTrue, reason: 'the request is aborted');
    expect(await loadFaceFinder(model: url, timeout: quick, httpClient: h),
        isNull);
    expect(h.sent, hasLength(2), reason: 'a failure is not kept');
  });

  test(
      'a downloaded cascade is checked: a page served instead of the file '
      'gives null', () async {
    final h = FakeHttp([Reply(200, '<html>not found</html>')]);
    expect(
        await loadFaceFinder(
            model: 'https://example.test/not-a-cascade', httpClient: h),
        isNull);
  });

  test(
      'every window scores exactly as in the React Native SDK, fractional '
      'sizes included', () {
    // With every early-exit threshold disabled, each window runs through all
    // the trees, so the scores check the whole cascade. The reference was
    // computed by the React Native SDK's face.ts on the same synthetic
    // image (no face, no person).
    final bytes =
        Uint8List.fromList(File('assets/facefinder').readAsBytesSync());
    final v = ByteData.sublistView(bytes);
    final pow2 = 1 << v.getInt32(8, Endian.little);
    var p = 16;
    for (var t = 0; t < v.getInt32(12, Endian.little); t++) {
      p += 4 * pow2 - 4 + 4 * pow2;
      v.setFloat32(p, -1e6, Endian.little);
      p += 4;
    }
    const w = 96, h = 72;
    final g = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        g[y * w + x] = (x * 37 + y * 91 + ((x * y) % 13) * 17) % 256;
      }
    }
    final dets = runCascade(
      g,
      h,
      w,
      unpackCascade(bytes),
      const ScanParams(
          shiftFactor: 0.1, minSize: 11, maxSize: 72, scaleFactor: 1.1),
    );
    final text = dets.map((d) => d.score.toStringAsFixed(4)).join(',');
    var f = 0x811c9dc5;
    for (final ch in text.codeUnits) {
      f = ((f ^ ch) * 0x01000193) & 0xffffffff;
    }
    expect(dets, hasLength(37014));
    expect(text.length, 444167);
    expect(f.toRadixString(16), 'efaa4586');
  });
}
