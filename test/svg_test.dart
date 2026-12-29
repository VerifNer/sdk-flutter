import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/ui/icons.dart';
import 'package:verifner_flutter/src/ui/svg.dart';

void expectRect(Rect a, Rect b) {
  expect(a.left, closeTo(b.left, 0.01));
  expect(a.top, closeTo(b.top, 0.01));
  expect(a.right, closeTo(b.right, 0.01));
  expect(a.bottom, closeTo(b.bottom, 0.01));
}

// Niger's round flag from Circle Flags (MIT), as the CDN serves it.
const niger =
    '<svg xmlns="http://www.w3.org/2000/svg" width="512" height="512" viewBox="0 0 512 512"><mask id="a"><circle cx="256" cy="256" r="256" fill="#fff"/></mask><g mask="url(#a)"><path fill="#eee" d="m0 144.7 255.3-36.5L512 144.7v222.6L250.5 407 0 367.3z"/><path fill="#ff9811" d="M0 0h512v144.7H0z"/><path fill="#6da544" d="M0 367.3h512V512H0z"/><circle cx="256" cy="256.1" r="89" fill="#ff9811"/></g></svg>';

void main() {
  test('path commands, absolute and relative, with implicit repeats', () {
    expectRect(parsePathData('M0 0H10V10H0Z').getBounds(),
        const Rect.fromLTRB(0, 0, 10, 10));
    expectRect(parsePathData('m2 3 4 0 0 5z').getBounds(),
        const Rect.fromLTRB(2, 3, 6, 8));
    expectRect(parsePathData('M1-1L.5.5l-.5-.5').getBounds(),
        const Rect.fromLTRB(0, -1, 1, 0.5));
    expectRect(parsePathData('M0 0h1e1v1E1').getBounds(),
        const Rect.fromLTRB(0, 0, 10, 10));
  });

  test('arcs, with flags packed against their numbers', () {
    // A full circle of radius 10 around (10, 10), drawn as two half arcs.
    expectRect(
        parsePathData('M0 10a10 10 0 1 0 20 0a10 10 0 1 0-20 0').getBounds(),
        const Rect.fromLTRB(0, 0, 20, 20));
    expectRect(parsePathData('M0 10a10 10 0 1020 0').getBounds(),
        const Rect.fromLTRB(0, 10, 20, 20));
    // sweep 1 goes clockwise on screen: from left to right over the top.
    expectRect(parsePathData('M0 10A10 10 0 0 1 20 10').getBounds(),
        const Rect.fromLTRB(0, 0, 20, 10));
  });

  test('smooth curves reflect the last control point', () {
    final b = parsePathData('M0 0C0 10 10 10 10 0S20-10 20 0').getBounds();
    expect(b.top, lessThan(-5));
    expect(b.bottom, greaterThan(5));
  });

  test('a broken path is refused, never half drawn', () {
    for (final d in ['10 10', 'M0', 'M0 0Z 5 5', 'M0 0A1 1 0 2 0 1 1', 'X1']) {
      expect(() => parsePathData(d), throwsFormatException, reason: d);
    }
  });

  test('colours: hex, rgb, names, theme variables and currentColor', () {
    expect(parseSvgColor('#fff'), const Color(0xffffffff));
    expect(parseSvgColor('#6DA544'), const Color(0xff6da544));
    expect(parseSvgColor('rgba(0, 0, 0, .5)')!.a, closeTo(0.5, 0.01));
    expect(parseSvgColor('white'), const Color(0xffffffff));
    expect(parseSvgColor('nope'), isNull);
    const acc = Color(0xff2e5bff), text = Color(0xff111111);
    expect(SvgInk.parse('var(--vn-acc)').resolve(text, {'--vn-acc': acc}), acc);
    expect(SvgInk.parse('currentColor').resolve(text, {}), text);
    expect(SvgInk.parse('none').resolve(text, {}), isNull);
    expect(() => SvgInk.parse('url(#gradient)'), throwsFormatException);
  });

  test('styles are inherited from the root and groups', () {
    final d = parseSvg(VnIcons.check);
    expect(d.viewBox, const Rect.fromLTWH(0, 0, 24, 24));
    final s = d.shapes.single;
    expect(s.fill, SvgInk.none);
    expect(s.stroke, SvgInk.currentColor);
    expect(s.strokeWidth, 2);
    expect(s.cap, StrokeCap.round);
  });

  test('transforms move the shapes and opacity multiplies down', () {
    final d = parseSvg(
        '<svg viewBox="0 0 10 10"><g transform="translate(5 0)" opacity=".5">'
        '<rect width="2" height="2" opacity=".5" transform="rotate(90 1 1)"/></g></svg>');
    final s = d.shapes.single;
    expectRect(s.path.getBounds(), const Rect.fromLTRB(5, 0, 7, 2));
    expect(s.fillOpacity, closeTo(0.25, 1e-9));
  });

  test('a round flag reads, clipped to its circle', () {
    final d = parseSvg(niger);
    expect(d.viewBox, const Rect.fromLTWH(0, 0, 512, 512));
    expect(d.shapes, hasLength(4));
    for (final s in d.shapes) {
      expectRect(s.clip!.getBounds(), const Rect.fromLTRB(0, 0, 512, 512));
    }
    expect(d.shapes[1].fill.color, const Color(0xffff9811));
  });

  test('what is not an SVG this reader draws throws', () {
    for (final x in [
      '',
      '<html></html>',
      '<svg><g></svg>',
      '<svg viewBox="0 0 0 0"/>'
    ]) {
      expect(() => parseSvg(x), throwsFormatException, reason: x);
    }
  });

  test('every icon and illustration of the SDK reads', () {
    final all = [
      VnIcons.back,
      VnIcons.globe,
      VnIcons.clock,
      VnIcons.card,
      VnIcons.passport,
      VnIcons.face,
      VnIcons.shield,
      VnIcons.sun,
      VnIcons.flat,
      VnIcons.corners,
      VnIcons.sparkle,
      VnIcons.glasses,
      VnIcons.user,
      VnIcons.eye,
      VnIcons.camera,
      VnIcons.upload,
      VnIcons.image,
      VnIcons.check,
      VnIcons.retry,
      VnIcons.flip,
      VnIcons.chevron,
      VnIcons.alert,
      VnIcons.scan,
      VnIcons.hourglass,
      mark,
      selfieIllustration,
      welcomeIllustration,
      flipIllustration,
      for (final k in DocumentArt.values) documentIllustration(k),
      for (final ios in [true, false])
        for (final passport in [true, false])
          chipIllustration(ios: ios, passport: passport),
    ];
    for (final x in all) {
      final d = parseSvg(x);
      expect(d.shapes, isNotEmpty);
      for (final s in d.shapes) {
        expect(s.path.getBounds().isFinite, isTrue);
      }
    }
  });

  test('dashes cut a line into pieces', () {
    final line = Path()
      ..moveTo(0, 0)
      ..lineTo(30, 0);
    final dashes = dashed(line, [8, 7]).computeMetrics().toList();
    expect(dashes, hasLength(2));
    expect(dashes.first.length, closeTo(8, 0.01));
  });
}
