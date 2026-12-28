// Ported from the React Native SDK (and @verifner/web): the gates must agree.
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/quality.dart';

const w = 64;
const h = 48;

Uint8List gray(num Function(int x, int y) fn) {
  final g = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      g[y * w + x] = fn(x, y).round().clamp(0, 255);
    }
  }
  return g;
}

FrameQuality q(FrameProblem? problem) =>
    FrameQuality(sharpness: 50, glare: 0, brightness: 120, problem: problem);

void main() {
  test(
      'a flat frame has no sharpness; a checkerboard has a lot; a soft '
      'gradient is in between', () {
    expect(sharpness(gray((_, __) => 128), w, h), 0);
    expect(sharpness(gray((x, y) => (x + y).isOdd ? 255 : 0), w, h),
        greaterThan(10000));
    final gradient = sharpness(gray((x, _) => x / w * 255), w, h);
    expect(gradient, inInclusiveRange(0, 50));
  });

  test('glare is the fraction of blown-out pixels', () {
    expect(glare(gray((x, _) => x < w / 4 ? 255 : 100)), closeTo(0.25, 0.001));
    expect(glare(gray((_, __) => 200)), 0);
  });

  test('assess names the worst problem, dark first', () {
    expect(assess(gray((_, __) => 10), w, h).problem, FrameProblem.dark);
    expect(assess(gray((x, _) => x < w / 2 ? 255 : 128), w, h).problem,
        FrameProblem.glare);
    expect(assess(gray((_, __) => 128), w, h).problem, FrameProblem.blur);
    final sharp = assess(gray((x, y) => (x + y).isOdd ? 200 : 60), w, h);
    expect(sharp.problem, isNull);
    expect(sharp.brightness, greaterThan(100));
  });

  test('toGray weights RGB like luma', () {
    final g = toGray(
        [255, 0, 0, 255, 0, 255, 0, 255, 0, 0, 255, 255, 255, 255, 255, 255],
        4,
        1);
    expect(g, [76, 149, 28, 255]);
    expect(brightness(g), 127);
  });

  test('stability needs consecutive clean frames', () {
    final s = Stability(3);
    expect(s.push(q(null)), isFalse);
    expect(s.push(q(null)), isFalse);
    expect(s.push(q(FrameProblem.blur)), isFalse);
    expect(s.push(q(null)), isFalse);
    expect(s.push(q(null)), isFalse);
    expect(s.push(q(null)), isTrue);
    expect(s.count, 3);
    s.reset();
    expect(s.count, 0);
  });
}
