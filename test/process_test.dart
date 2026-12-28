// Kept in step with the React Native SDK's src/__tests__/process.test.ts.
import 'dart:typed_data';
import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/api/types.dart';
import 'package:verifner_flutter/src/camera/frame.dart';
import 'package:verifner_flutter/src/camera/process.dart';
import 'package:verifner_flutter/src/core/guides.dart';
import 'package:verifner_flutter/src/native/image_ops.dart';

/// Native image work stood in for: each crop weighs what [weights] says, in
/// turn, and files are tracked so leaks show.
final class FakeOps implements ImageOps {
  FakeOps({this.shown = const Size(4000, 3000), List<int>? weights})
      : weights = weights ?? [100 * 1024];
  final Size shown;
  final List<int> weights;
  final crops = <({Rect region, Size output, double quality})>[];
  final live = <String>{};
  final discarded = <String>[];
  Object? failOn;
  var n = 0;
  final encoded = <(int, int, double)>[];

  @override
  Future<Cropped> crop(
      String path, Rect region, Size output, double quality) async {
    if (failOn == crops.length) throw StateError('crop failed');
    crops.add((region: region, output: output, quality: quality));
    final p = '/cache/crop${n++}.jpg';
    live.add(p);
    final i = crops.length - 1;
    return Cropped(p, output.width.round(), output.height.round(),
        weights[i < weights.length ? i : weights.length - 1]);
  }

  @override
  Future<Size> size(String path) async {
    if (path == 'unreadable') throw StateError('not an image');
    return shown;
  }

  @override
  Future<Uint8List> encodeJpeg(
      Uint8List rgba, int width, int height, double quality) async {
    expect(rgba.length, width * height * 4);
    encoded.add((width, height, quality));
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> discard(String path) async {
    live.remove(path);
    discarded.add(path);
  }
}

const shot = ImageFile('/camera/shot.jpg');

void main() {
  test('a light enough crop is sent at the first quality', () async {
    final ops = FakeOps();
    final out = await prepareUpload(shot, ops);
    expect(ops.crops.single.quality, 0.85);
    expect(ops.crops.single.region, const Rect.fromLTWH(0, 0, 4000, 3000));
    expect(ops.crops.single.output, const Size(1600, 1200));
    expect([out.width, out.height], [1600, 1200]);
    expect(ops.discarded, isEmpty, reason: 'a gallery photo is never deleted');
  });

  test('heavy tries step down the quality, and each is deleted', () async {
    final ops = FakeOps(weights: [900 * 1024, 500 * 1024, 200 * 1024]);
    final out = await prepareUpload(shot, ops, ownSource: true);
    expect([for (final c in ops.crops) c.quality], [0.85, 0.75, 0.65]);
    expect(ops.live, {out.path}, reason: 'only the upload is left');
    expect(ops.discarded, contains(shot.path), reason: 'the camera shot goes');
  });

  test('the floor is sent even when still heavy', () async {
    final ops = FakeOps(weights: [900 * 1024]);
    final out = await prepareUpload(shot, ops);
    expect(ops.crops.last.quality, 0.6);
    expect(ops.crops, hasLength(4));
    expect(ops.live, {out.path});
  });

  test('a document is cut to its guide, with the margin', () async {
    final ops = FakeOps(shown: const Size(3000, 4000));
    await prepareUpload(shot, ops,
        crop: (stage: const Size(300, 600), guide: Guides.cni));
    final expected =
        cropRegion(const Size(300, 600), const Size(3000, 4000), Guides.cni);
    expect(ops.crops.single.region, expected);
    expect(ops.crops.single.output, fitWithin(expected.size, maxEdge));
  });

  test('a failed try leaves no file behind, the camera shot included',
      () async {
    final ops = FakeOps(weights: [900 * 1024])..failOn = 1;
    await expectLater(
        prepareUpload(shot, ops, ownSource: true), throwsStateError);
    expect(ops.live, isEmpty);
    expect(ops.discarded, contains(shot.path));
  });

  test('the photo check copy is the whole photo at 1024 px and 0.6', () async {
    final ops = FakeOps();
    final c = await precheckCopy(shot, ops);
    expect(ops.crops.single.region, const Rect.fromLTWH(0, 0, 4000, 3000));
    expect(ops.crops.single.output, const Size(1024, 768));
    expect(ops.crops.single.quality, 0.6);
    expect(c!.width, 1024);
    expect(await precheckCopy(const ImageFile('unreadable'), ops), isNull);
  });

  test('a liveness frame is encoded upright at 320 px', () async {
    final f = CameraFrame(
      width: 640,
      height: 480,
      layout: PixelLayout.yuv420,
      planes: [
        FramePlane(Uint8List(640 * 480), 640),
        FramePlane(Uint8List(320 * 240), 320),
        FramePlane(Uint8List(320 * 240), 320),
      ],
      quarterTurns: 1,
    );
    final ops = FakeOps();
    expect(await livenessFrame(f, ops), 'AQID', reason: 'base64 of the JPEG');
    expect(ops.encoded.single, (240, 320, 0.7));
    expect(ops.live, isEmpty, reason: 'nothing written to disk');
  });

  test('a frame that cannot be read is unknown, never bad', () {
    final broken = CameraFrame(
        width: 640,
        height: 480,
        layout: PixelLayout.yuv420,
        planes: [FramePlane(Uint8List(4), 640)]);
    expect(probeQuality(broken, const Size(300, 600), Guides.cni), isNull);
  });

  test('a flat frame is scored, and the dark one says so', () {
    final dark = CameraFrame(
        width: 640,
        height: 480,
        layout: PixelLayout.yuv420,
        planes: [
          FramePlane(Uint8List(640 * 480)..fillRange(0, 640 * 480, 10), 640)
        ],
        quarterTurns: 1);
    final q = probeQuality(dark, const Size(300, 600), Guides.cni)!;
    expect(q.brightness, closeTo(10, 0.01));
  });
}
