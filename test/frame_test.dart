import 'dart:ui' show Rect, Size;

import 'package:camera/camera.dart';
import 'package:camera_platform_interface/camera_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/camera/adapter.dart';
import 'package:verifner_flutter/src/camera/frame.dart';

// A 4×2 sensor frame whose luma counts 0..7 row by row, with a row stride
// wider than the row, as cameras pad them.
const w = 4, h = 2, stride = 6;
Uint8List yPlane() {
  final b = Uint8List(stride * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      b[y * stride + x] = y * w + x;
    }
  }
  return b;
}

CameraFrame yuv(int turns, {Uint8List? u, Uint8List? v, int uvStride = 1}) =>
    CameraFrame(
      width: w,
      height: h,
      layout: PixelLayout.yuv420,
      planes: [
        FramePlane(yPlane(), stride),
        FramePlane(
            u ?? Uint8List(8)
              ..fillRange(0, 8, 128),
            4,
            uvStride),
        FramePlane(
            v ?? Uint8List(8)
              ..fillRange(0, 8, 128),
            4,
            uvStride),
      ],
      quarterTurns: turns,
    );

List<int> whole(CameraFrame f) =>
    uprightGray(f, Rect.fromLTWH(0, 0, f.upright.width, f.upright.height))
        .gray
        .toList();

void main() {
  test('frames are read upright, whatever the sensor orientation', () {
    // Sensor:  0 1 2 3
    //          4 5 6 7
    expect(yuv(0).upright, const Size(4, 2));
    expect(whole(yuv(0)), [0, 1, 2, 3, 4, 5, 6, 7]);
    // A quarter turn clockwise: the left column becomes the top row.
    expect(yuv(1).upright, const Size(2, 4));
    expect(whole(yuv(1)), [4, 0, 5, 1, 6, 2, 7, 3]);
    expect(whole(yuv(2)), [7, 6, 5, 4, 3, 2, 1, 0]);
    expect(whole(yuv(3)), [3, 7, 2, 6, 1, 5, 0, 4]);
  });

  test('a region is taken in upright coordinates and sampled down', () {
    expect(uprightGray(yuv(1), const Rect.fromLTWH(1, 1, 1, 2)).gray.toList(),
        [1, 2]);
    final g =
        uprightGray(yuv(0), const Rect.fromLTWH(0, 0, 4, 2), targetWidth: 2);
    expect([g.width, g.height], [2, 1]);
    expect(g.gray.toList(), [0, 2]);
    // A region past the frame is clamped to it.
    expect(uprightGray(yuv(0), const Rect.fromLTWH(2, 1, 9, 9)).gray.toList(),
        [6, 7]);
  });

  test('BGRA frames give the same luma as the platform formula', () {
    final b = Uint8List.fromList([
      0, 0, 255, 255, //   red
      0, 255, 0, 255, //   green
      255, 0, 0, 255, //   blue
      255, 255, 255, 255, // white
    ]);
    final f = CameraFrame(
        width: 4,
        height: 1,
        layout: PixelLayout.bgra8888,
        planes: [FramePlane(b, 16)]);
    expect(whole(f), [76, 149, 28, 255]);
    final rgba = uprightRgba(f);
    expect(rgba.rgba.sublist(0, 4).toList(), [255, 0, 0, 255]);
    expect(rgba.rgba.sublist(8, 12).toList(), [0, 0, 255, 255]);
  });

  test('YUV turns into RGB, with interleaved chroma read by its stride', () {
    // Grey: no chroma.
    final grey = uprightRgba(yuv(0));
    expect(grey.rgba.sublist(0, 4).toList(), [0, 0, 0, 255]);
    expect(grey.rgba.sublist(28, 32).toList(), [7, 7, 7, 255]);
    // Pure red in full-range BT.601 is about Y 76, U 85, V 255. Chroma
    // stored interleaved (pixel stride 2), the way most Android phones do.
    final f = CameraFrame(
      width: 2,
      height: 2,
      layout: PixelLayout.yuv420,
      planes: [
        FramePlane(Uint8List(4)..fillRange(0, 4, 76), 2),
        FramePlane(Uint8List.fromList([85, 255]), 2, 2),
        FramePlane(Uint8List.fromList([255, 85]), 2, 2),
      ],
    );
    final px = uprightRgba(f).rgba.sublist(0, 4).toList();
    expect(px[0], greaterThan(250));
    expect(px[1], lessThan(5));
    expect(px[2], lessThan(5));
  });

  test('a liveness frame is at most 320 px on its long edge', () {
    final big = CameraFrame(
      width: 1280,
      height: 720,
      layout: PixelLayout.yuv420,
      planes: [
        FramePlane(Uint8List(1280 * 720), 1280),
        FramePlane(Uint8List(640 * 360), 640),
        FramePlane(Uint8List(640 * 360), 640),
      ],
      quarterTurns: 1,
    );
    final r = uprightRgba(big);
    expect([r.width, r.height], [180, 320]);
    expect(r.rgba.length, 180 * 320 * 4);
  });

  group('camera plugin frames', () {
    CameraImage image(ImageFormatGroup group, int raw, int planes) =>
        CameraImage.fromPlatformInterface(CameraImageData(
          format: CameraImageFormat(group, raw: raw),
          width: 640,
          height: 480,
          planes: [
            for (var i = 0; i < planes; i++)
              CameraImagePlane(
                  bytes: Uint8List(8), bytesPerRow: 640, bytesPerPixel: 1),
          ],
        ));
    const back = CameraDescription(
        name: '0',
        lensDirection: CameraLensDirection.back,
        sensorOrientation: 90);
    const front = CameraDescription(
        name: '1',
        lensDirection: CameraLensDirection.front,
        sensorOrientation: 270);

    test('Android: turned by the sensor orientation, never mirrored', () {
      final img = image(ImageFormatGroup.yuv420, 35, 3);
      final b = frameOf(img, back, platform: TargetPlatform.android)!;
      expect([b.quarterTurns, b.mirrored], [1, false]);
      expect(b.upright, const Size(480, 640));
      final f = frameOf(img, front, platform: TargetPlatform.android)!;
      expect([f.quarterTurns, f.mirrored], [3, false]);
    });

    test('iOS: already upright, the front camera mirrored', () {
      final img = image(ImageFormatGroup.bgra8888, 1111970369, 1);
      final b = frameOf(img, back, platform: TargetPlatform.iOS)!;
      expect([b.quarterTurns, b.mirrored, b.layout],
          [0, false, PixelLayout.bgra8888]);
      expect(
          frameOf(img, front, platform: TargetPlatform.iOS)!.mirrored, isTrue);
    });

    test('a format the flow does not read gives null', () {
      expect(
          frameOf(image(ImageFormatGroup.jpeg, 256, 1), back,
              platform: TargetPlatform.android),
          isNull);
    });
  });
}
