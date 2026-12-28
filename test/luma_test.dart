import 'dart:typed_data';
import 'dart:ui' show Rect;

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/luma.dart';

void main() {
  test('a Y plane is read through its row stride, in the region asked', () {
    // 4×3 image stored with 6-byte rows: the last two bytes of each row are
    // padding that must never be read.
    final plane = Uint8List.fromList([
      1, 2, 3, 4, 99, 99, //
      5, 6, 7, 8, 99, 99,
      9, 10, 11, 12, 99, 99,
    ]);
    final g = lumaFromPlane(plane, 6, const Rect.fromLTWH(1, 1, 3, 2));
    expect([g.width, g.height], [3, 2]);
    expect(g.gray, [6, 7, 8, 10, 11, 12]);
  });

  test('a large region is sampled down to the target width, never up', () {
    final plane = Uint8List(2000 * 1000);
    for (var i = 0; i < plane.length; i++) {
      plane[i] = (i % 2000) ~/ 8;
    }
    final g = lumaFromPlane(plane, 2000, const Rect.fromLTWH(0, 0, 2000, 1000),
        targetWidth: 200);
    expect([g.width, g.height], [200, 100]);
    expect(g.gray.first, 0);
    expect(g.gray[199], (1990 ~/ 8));
    final small = lumaFromPlane(plane, 2000, const Rect.fromLTWH(0, 0, 100, 50),
        targetWidth: 200);
    expect([small.width, small.height], [100, 50]);
  });

  test('colour frames weigh RGB like luma, in BGRA or RGBA order', () {
    final red = Uint8List.fromList([255, 0, 0, 255]);
    final blue = Uint8List.fromList([0, 0, 255, 255]);
    const one = Rect.fromLTWH(0, 0, 1, 1);
    expect(lumaFromColor(red, 4, one, bgra: false).gray, [76]);
    // The same bytes read as BGRA are blue.
    expect(lumaFromColor(red, 4, one, bgra: true).gray, [28]);
    expect(lumaFromColor(blue, 4, one, bgra: true).gray, [76]);
  });
}
