import 'dart:ui' show Rect, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/guides.dart';

void main() {
  test('the guide is centred and spans its share of the stage width', () {
    final g = guideRect(const Size(300, 400), Guides.cni);
    expect(g.width, 270);
    expect(g.height, closeTo(270 / (85.6 / 54), 1e-9));
    expect(g.left, 15);
    expect(g.center.dy, closeTo(200, 1e-9));
  });

  test('a guide too tall for the stage shrinks to fit its height', () {
    final g = guideRect(const Size(400, 200), Guides.cniOld);
    expect(g.height, lessThanOrEqualTo(180 + 1e-9));
    expect(g.width / g.height, closeTo(Guides.cniOld.ratio, 1e-9));
  });

  test('a photo with the stage aspect maps by plain scaling', () {
    // 3:4 stage, 3:4 photo four times larger: no hidden band.
    const stage = Size(300, 400);
    final r = cropRegion(stage, const Size(1200, 1600), Guides.cni, 0);
    final g = guideRect(stage, Guides.cni);
    expect(r.left, (g.left * 4).floorToDouble());
    expect(r.top, (g.top * 4).floorToDouble());
    expect((r.width - g.width * 4).abs(), lessThanOrEqualTo(1));
    expect((r.height - g.height * 4).abs(), lessThanOrEqualTo(1));
  });

  test(
      'a taller photo is cropped by the cover fit: the hidden top band is '
      'skipped', () {
    // Stage 300×300, photo 1000×2000: scale 0.3, 500 px hidden above and
    // below.
    const stage = Size(300, 300);
    final r = cropRegion(stage, const Size(1000, 2000), Guides.cni, 0);
    final g = guideRect(stage, Guides.cni);
    expect(r.left, (g.left / 0.3).floorToDouble());
    expect(r.top, (500 + g.top / 0.3).floorToDouble());
  });

  test('the margin grows the crop and never leaves the image', () {
    const stage = Size(300, 400);
    const img = Size(1200, 1600);
    // The paper card's guide is narrow enough for the full margin on every
    // side.
    final tight = cropRegion(stage, img, Guides.cniOld, 0);
    final loose = cropRegion(stage, img, Guides.cniOld);
    expect((loose.width - tight.width * (1 + 2 * cropMargin)).abs(),
        lessThanOrEqualTo(2));
    expect((loose.height - tight.height * (1 + 2 * cropMargin)).abs(),
        lessThanOrEqualTo(2));
    // The CNI spans 90 % of the width: the side margin stops at the image
    // edge.
    final card = cropRegion(stage, img, Guides.cni);
    expect(card.left, 0);
    expect(card.width, 1200);
    final huge = cropRegion(stage, img, Guides.cni, 1);
    expect(huge.left, 0);
    expect(huge.width, 1200);
    expect(huge.top, greaterThanOrEqualTo(0));
    expect(huge.bottom, lessThanOrEqualTo(1600));
  });

  test('the visible region is what the cover fit shows', () {
    expect(visibleRegion(const Size(300, 300), const Size(1000, 2000)),
        const Rect.fromLTWH(0, 500, 1000, 1000));
  });

  test('fitWithin scales the long edge down, never up', () {
    expect(fitWithin(const Size(4000, 3000), 1600), const Size(1600, 1200));
    expect(fitWithin(const Size(800, 600), 1600), const Size(800, 600));
  });
}
