// A small SVG reader and painter, enough for the SDK's own drawings (the
// icons and illustrations of @verifner/web, unchanged) and the round flags
// (Circle Flags): `svg`, `g`, `path` (every command), `circle`, `ellipse`,
// `rect`, `line`, `polyline`, `polygon`, with fill, stroke, opacity, dashes,
// `rotate`/`translate`/`scale`/`matrix` transforms, and a `mask` or
// `clip-path` taken as a clip. The theme's colours come in as
// `var(--vn-…)` and `currentColor`, resolved when painting. Anything else
// (gradients, text, filters) is not drawn. A flag comes from the network:
// what cannot be read throws a FormatException, and the caller shows the
// country code instead.
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/widgets.dart';

/// A colour as written: none, `currentColor`, a theme variable or a value.
@immutable
final class SvgInk {
  const SvgInk._(this.color, this.variable, {this.current = false});

  /// Paints nothing.
  static const SvgInk none = SvgInk._(null, null);

  /// The colour the widget is given.
  static const SvgInk currentColor = SvgInk._(null, null, current: true);

  /// A fixed colour.
  final Color? color;

  /// `--vn-acc` for `var(--vn-acc)`.
  final String? variable;

  /// `currentColor`.
  final bool current;

  /// The colour to paint, or null for none.
  Color? resolve(Color current, Map<String, Color> vars) => this.current
      ? current
      : variable != null
          ? vars[variable]
          : color;

  @override
  bool operator ==(Object other) =>
      other is SvgInk &&
      other.color == color &&
      other.variable == variable &&
      other.current == current;

  @override
  int get hashCode => Object.hash(color, variable, current);

  /// Reads a `fill` or `stroke` value.
  static SvgInk parse(String raw) {
    final v = raw.trim();
    final lower = v.toLowerCase();
    if (lower == 'none' || lower == 'transparent') return none;
    if (lower == 'currentcolor') return currentColor;
    final variable =
        RegExp(r'^var\(\s*(--[\w-]+)\s*(?:,[^)]*)?\)$').firstMatch(v);
    if (variable != null) return SvgInk._(null, variable.group(1));
    final c = parseSvgColor(v);
    if (c == null) throw FormatException('Unknown colour', raw);
    return SvgInk._(c, null);
  }
}

const Map<String, Color> _named = {
  'black': Color(0xff000000),
  'white': Color(0xffffffff),
  'red': Color(0xffff0000),
  'green': Color(0xff008000),
  'blue': Color(0xff0000ff),
  'yellow': Color(0xffffff00),
  'orange': Color(0xffffa500),
  'gray': Color(0xff808080),
  'grey': Color(0xff808080),
};

/// `#rgb`, `#rrggbb`, `#rrggbbaa`, `rgb(…)`, `rgba(…)` or a few names.
Color? parseSvgColor(String raw) {
  final v = raw.trim().toLowerCase();
  if (v.startsWith('#')) {
    var hex = v.substring(1);
    if (hex.length == 3 || hex.length == 4) {
      hex = [for (final c in hex.split('')) '$c$c'].join();
    }
    if (!RegExp(r'^[0-9a-f]{6}([0-9a-f]{2})?$').hasMatch(hex)) return null;
    final rgb = int.parse(hex.substring(0, 6), radix: 16);
    final a = hex.length == 8 ? int.parse(hex.substring(6), radix: 16) : 255;
    return Color((a << 24) | rgb);
  }
  final fn = RegExp(r'^rgba?\(([^)]*)\)$').firstMatch(v);
  if (fn != null) {
    final parts = fn
        .group(1)!
        .split(RegExp(r'[\s,/]+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.length < 3) return null;
    int channel(String p) => p.endsWith('%')
        ? (double.parse(p.substring(0, p.length - 1)) * 2.55)
            .round()
            .clamp(0, 255)
        : double.parse(p).round().clamp(0, 255);
    final a = parts.length > 3
        ? (parts[3].endsWith('%')
            ? double.parse(parts[3].substring(0, parts[3].length - 1)) / 100
            : double.parse(parts[3]))
        : 1.0;
    return Color.fromRGBO(channel(parts[0]), channel(parts[1]),
        channel(parts[2]), a.clamp(0, 1).toDouble());
  }
  return _named[v];
}

/// One shape, in the drawing's own coordinates, with what it inherited.
final class SvgShape {
  /// One shape.
  const SvgShape({
    required this.path,
    required this.fill,
    required this.stroke,
    required this.strokeWidth,
    required this.cap,
    required this.join,
    required this.fillOpacity,
    required this.strokeOpacity,
    required this.dashes,
    required this.clip,
  });

  /// The outline, transforms applied.
  final Path path;

  /// Fill colour.
  final SvgInk fill;

  /// Stroke colour.
  final SvgInk stroke;

  /// Stroke width, transforms applied.
  final double strokeWidth;

  /// Line ends.
  final StrokeCap cap;

  /// Line joins.
  final StrokeJoin join;

  /// Fill opacity, the element's and its groups' opacity included.
  final double fillOpacity;

  /// Stroke opacity, the element's and its groups' opacity included.
  final double strokeOpacity;

  /// Dash lengths, or null for a solid line.
  final List<double>? dashes;

  /// The area the shape is clipped to (a mask or a clip-path), if any.
  final Path? clip;
}

/// A parsed drawing.
final class SvgDrawing {
  /// A parsed drawing.
  const SvgDrawing(this.viewBox, this.shapes);

  /// The drawing's coordinate box.
  final Rect viewBox;

  /// Its shapes, in painting order.
  final List<SvgShape> shapes;

  /// Width / height.
  double get aspect => viewBox.width / viewBox.height;
}

// ── XML ───────────────────────────────────────────────────────────────────

final class _Element {
  _Element(this.name, this.attrs);
  final String name;
  final Map<String, String> attrs;
  final List<_Element> children = [];
}

final RegExp _tag = RegExp(
    r'<(/?)([A-Za-z][\w:.-]*)((?:[^>"\x27]|"[^"]*"|\x27[^\x27]*\x27)*?)(/?)>');
final RegExp _attr =
    RegExp(r'([\w:.-]+)\s*=\s*(?:"([^"]*)"|\x27([^\x27]*)\x27)');

_Element _parseXml(String xml) {
  final text = xml
      .replaceAll(RegExp(r'<!--.*?-->', dotAll: true), '')
      .replaceAll(RegExp(r'<\?.*?\?>', dotAll: true), '')
      .replaceAll(RegExp(r'<!\[CDATA\[.*?\]\]>', dotAll: true), '')
      .replaceAll(RegExp(r'<![^>]*>'), '');
  final root = _Element('#root', const {});
  final stack = [root];
  for (final m in _tag.allMatches(text)) {
    final name = m.group(2)!.toLowerCase();
    if (m.group(1) == '/') {
      if (stack.length < 2 || stack.last.name != name) {
        throw FormatException('Unbalanced </$name>');
      }
      stack.removeLast();
      continue;
    }
    final attrs = <String, String>{};
    for (final a in _attr.allMatches(m.group(3)!)) {
      attrs[a.group(1)!.toLowerCase()] =
          _unescape(a.group(2) ?? a.group(3) ?? '');
    }
    final style = attrs.remove('style');
    if (style != null) {
      for (final decl in style.split(';')) {
        final i = decl.indexOf(':');
        if (i > 0) {
          attrs[decl.substring(0, i).trim().toLowerCase()] =
              decl.substring(i + 1).trim();
        }
      }
    }
    final e = _Element(name, attrs);
    stack.last.children.add(e);
    if (m.group(4) != '/') stack.add(e);
  }
  if (stack.length != 1) throw const FormatException('Unclosed element');
  final svg = root.children.where((e) => e.name == 'svg').firstOrNull;
  if (svg == null) throw const FormatException('No <svg> element');
  return svg;
}

String _unescape(String s) => s
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&amp;', '&');

// ── Numbers and paths ─────────────────────────────────────────────────────

final class _Scanner {
  _Scanner(this.s);
  final String s;
  int i = 0;

  bool get done => i >= s.length;

  void skipSep() {
    while (i < s.length) {
      final c = s.codeUnitAt(i);
      if (c == 0x20 || c == 0x2c || c == 0x09 || c == 0x0a || c == 0x0d) {
        i++;
      } else {
        break;
      }
    }
  }

  bool get atNumber {
    skipSep();
    if (done) return false;
    final c = s.codeUnitAt(i);
    return (c >= 0x30 && c <= 0x39) || c == 0x2d || c == 0x2b || c == 0x2e;
  }

  double number() {
    skipSep();
    final m = _num.matchAsPrefix(s, i);
    if (m == null || m.end == i) {
      throw FormatException('Number expected', s, i);
    }
    i = m.end;
    return double.parse(m.group(0)!);
  }

  /// An arc flag: one character, 0 or 1, which may touch the next number.
  bool flag() {
    skipSep();
    if (done) throw FormatException('Flag expected', s, i);
    final c = s[i++];
    if (c == '0') return false;
    if (c == '1') return true;
    throw FormatException('Flag expected', s, i - 1);
  }
}

final RegExp _letter = RegExp(r'[A-Za-z]');
final RegExp _num = RegExp(r'[+-]?(?:\d+\.?\d*|\.\d+)(?:[eE][+-]?\d+)?');

/// The outline described by a path's `d`.
Path parsePathData(String d) {
  final s = _Scanner(d);
  final p = Path();
  var x = 0.0, y = 0.0; // current point
  var sx = 0.0, sy = 0.0; // start of the subpath
  // The last control point of a cubic (for S) or a quadratic (for T).
  double? cx, cy, qx, qy;
  String? cmd;
  while (true) {
    s.skipSep();
    if (s.done) break;
    final ch = s.s[s.i];
    if (_letter.hasMatch(ch)) {
      cmd = ch;
      s.i++;
    } else if (cmd == null || !s.atNumber) {
      throw FormatException('Command expected', d, s.i);
    }
    final rel = cmd.toLowerCase() == cmd;
    final ox = rel ? x : 0.0, oy = rel ? y : 0.0;
    double? ncx, ncy, nqx, nqy;
    switch (cmd.toUpperCase()) {
      case 'M':
        x = ox + s.number();
        y = oy + s.number();
        p.moveTo(x, y);
        sx = x;
        sy = y;
        // Pairs after a moveto are linetos.
        cmd = rel ? 'l' : 'L';
      case 'L':
        x = ox + s.number();
        y = oy + s.number();
        p.lineTo(x, y);
      case 'H':
        x = ox + s.number();
        p.lineTo(x, y);
      case 'V':
        y = oy + s.number();
        p.lineTo(x, y);
      case 'C':
        final x1 = ox + s.number(), y1 = oy + s.number();
        final x2 = ox + s.number(), y2 = oy + s.number();
        x = ox + s.number();
        y = oy + s.number();
        p.cubicTo(x1, y1, x2, y2, x, y);
        ncx = x2;
        ncy = y2;
      case 'S':
        final x1 = cx == null ? x : 2 * x - cx;
        final y1 = cy == null ? y : 2 * y - cy;
        final x2 = ox + s.number(), y2 = oy + s.number();
        x = ox + s.number();
        y = oy + s.number();
        p.cubicTo(x1, y1, x2, y2, x, y);
        ncx = x2;
        ncy = y2;
      case 'Q':
        final x1 = ox + s.number(), y1 = oy + s.number();
        x = ox + s.number();
        y = oy + s.number();
        p.quadraticBezierTo(x1, y1, x, y);
        nqx = x1;
        nqy = y1;
      case 'T':
        final x1 = qx == null ? x : 2 * x - qx;
        final y1 = qy == null ? y : 2 * y - qy;
        x = ox + s.number();
        y = oy + s.number();
        p.quadraticBezierTo(x1, y1, x, y);
        nqx = x1;
        nqy = y1;
      case 'A':
        final rx = s.number().abs(), ry = s.number().abs();
        final rotation = s.number();
        final large = s.flag(), sweep = s.flag();
        x = ox + s.number();
        y = oy + s.number();
        if (rx == 0 || ry == 0) {
          p.lineTo(x, y);
        } else {
          p.arcToPoint(Offset(x, y),
              radius: Radius.elliptical(rx, ry),
              rotation: rotation,
              largeArc: large,
              clockwise: sweep);
        }
      case 'Z':
        p.close();
        x = sx;
        y = sy;
        // Numbers cannot follow a closepath.
        cmd = null;
      default:
        throw FormatException('Unknown command $cmd', d, s.i);
    }
    cx = ncx;
    cy = ncy;
    qx = nqx;
    qy = nqy;
  }
  return p;
}

List<double> _numbers(String s) {
  final sc = _Scanner(s);
  return [for (; sc.atNumber;) sc.number()];
}

// ── Transforms ────────────────────────────────────────────────────────────

/// A 2D affine transform `[a, b, c, d, e, f]`, as SVG writes it.
typedef _Affine = List<double>;

const _Affine _identity = [1, 0, 0, 1, 0, 0];

_Affine _mul(_Affine m, _Affine n) => [
      m[0] * n[0] + m[2] * n[1],
      m[1] * n[0] + m[3] * n[1],
      m[0] * n[2] + m[2] * n[3],
      m[1] * n[2] + m[3] * n[3],
      m[0] * n[4] + m[2] * n[5] + m[4],
      m[1] * n[4] + m[3] * n[5] + m[5],
    ];

_Affine _parseTransform(String raw) {
  var m = _identity;
  for (final t in RegExp(r'(\w+)\s*\(([^)]*)\)').allMatches(raw)) {
    final a = _numbers(t.group(2)!);
    double at(int i, [double or = 0]) => i < a.length ? a[i] : or;
    final _Affine n;
    switch (t.group(1)) {
      case 'translate':
        n = [1, 0, 0, 1, at(0), at(1)];
      case 'scale':
        n = [at(0, 1), 0, 0, at(1, at(0, 1)), 0, 0];
      case 'rotate':
        final r = at(0) * math.pi / 180;
        final cos = math.cos(r), sin = math.sin(r);
        final px = at(1), py = at(2);
        n = _mul(_mul([1, 0, 0, 1, px, py], [cos, sin, -sin, cos, 0, 0]),
            [1, 0, 0, 1, -px, -py]);
      case 'matrix' when a.length == 6:
        n = a;
      case 'skewX':
        n = [1, 0, math.tan(at(0) * math.pi / 180), 1, 0, 0];
      case 'skewY':
        n = [1, math.tan(at(0) * math.pi / 180), 0, 1, 0, 0];
      default:
        throw FormatException('Unknown transform', raw);
    }
    m = _mul(m, n);
  }
  return m;
}

Float64List _matrix4(_Affine m) => Float64List.fromList([
      m[0], m[1], 0, 0, //
      m[2], m[3], 0, 0, //
      0, 0, 1, 0, //
      m[4], m[5], 0, 1, //
    ]);

// ── Styles ────────────────────────────────────────────────────────────────

final class _Style {
  const _Style({
    this.fill = const SvgInk._(Color(0xff000000), null),
    this.stroke = SvgInk.none,
    this.strokeWidth = 1,
    this.cap = StrokeCap.butt,
    this.join = StrokeJoin.miter,
    this.fillOpacity = 1,
    this.strokeOpacity = 1,
    this.dashes,
  });

  final SvgInk fill;
  final SvgInk stroke;
  final double strokeWidth;
  final StrokeCap cap;
  final StrokeJoin join;
  final double fillOpacity;
  final double strokeOpacity;
  final List<double>? dashes;

  _Style apply(Map<String, String> a) {
    double? num(String k) =>
        a[k] == null ? null : double.parse(a[k]!.replaceAll('px', ''));
    final dash = a['stroke-dasharray'];
    return _Style(
      fill: a['fill'] == null ? fill : SvgInk.parse(a['fill']!),
      stroke: a['stroke'] == null ? stroke : SvgInk.parse(a['stroke']!),
      strokeWidth: num('stroke-width') ?? strokeWidth,
      cap: switch (a['stroke-linecap']) {
        'round' => StrokeCap.round,
        'square' => StrokeCap.square,
        'butt' => StrokeCap.butt,
        _ => cap,
      },
      join: switch (a['stroke-linejoin']) {
        'round' => StrokeJoin.round,
        'bevel' => StrokeJoin.bevel,
        'miter' => StrokeJoin.miter,
        _ => join,
      },
      fillOpacity: num('fill-opacity') ?? fillOpacity,
      strokeOpacity: num('stroke-opacity') ?? strokeOpacity,
      dashes: dash == null
          ? dashes
          : dash.trim() == 'none'
              ? null
              : _numbers(dash),
    );
  }
}

// ── The drawing ───────────────────────────────────────────────────────────

/// Reads an SVG document. Throws a [FormatException] when it is not one this
/// reader can draw.
SvgDrawing parseSvg(String xml) {
  final svg = _parseXml(xml);
  final vb = svg.attrs['viewbox'];
  Rect box;
  if (vb != null) {
    final n = _numbers(vb);
    if (n.length != 4 || n[2] <= 0 || n[3] <= 0) {
      throw FormatException('Bad viewBox', vb);
    }
    box = Rect.fromLTWH(n[0], n[1], n[2], n[3]);
  } else {
    double size(String k) =>
        double.tryParse((svg.attrs[k] ?? '').replaceAll('px', '')) ?? 0;
    final w = size('width'), h = size('height');
    if (w <= 0 || h <= 0) throw const FormatException('No size');
    box = Rect.fromLTWH(0, 0, w, h);
  }
  // Masks and clip paths, by id, wherever they are defined.
  final defs = <String, _Element>{};
  void collect(_Element e) {
    for (final c in e.children) {
      final id = c.attrs['id'];
      if (id != null && (c.name == 'mask' || c.name == 'clippath')) {
        defs[id] = c;
      }
      collect(c);
    }
  }

  collect(svg);
  final shapes = <SvgShape>[];
  final clips = <String, Path?>{};

  Path? clipOf(String? ref) {
    if (ref == null) return null;
    final id = RegExp(r'url\(\s*#([^)\s]+)\s*\)').firstMatch(ref)?.group(1);
    if (id == null) return null;
    return clips.putIfAbsent(id, () {
      final def = defs[id];
      if (def == null) return null;
      final out = <SvgShape>[];
      _walk(def, const _Style(), _identity, 1, null, out, clipOf);
      if (out.isEmpty) return null;
      var union = out.first.path;
      for (final s in out.skip(1)) {
        union = Path.combine(PathOperation.union, union, s.path);
      }
      return union;
    });
  }

  // The root's own presentation attributes (an icon's `fill="none"
  // stroke="currentColor"`) are inherited like a group's.
  _walk(
      svg, const _Style().apply(svg.attrs), _identity, 1, null, shapes, clipOf);
  return SvgDrawing(box, shapes);
}

/// Draws [e]'s children into [out].
void _walk(
  _Element e,
  _Style style,
  _Affine m,
  double opacity,
  Path? clip,
  List<SvgShape> out,
  Path? Function(String?) clipOf,
) {
  for (final c in e.children) {
    switch (c.name) {
      case 'defs':
      case 'mask':
      case 'clippath':
      case 'title':
      case 'desc':
      case 'metadata':
      case 'lineargradient':
      case 'radialgradient':
      case 'style':
      case 'symbol':
        continue;
    }
    final a = c.attrs;
    final s = style.apply(a);
    final t = a['transform'];
    final cm = t == null ? m : _mul(m, _parseTransform(t));
    final o = opacity * (double.tryParse(a['opacity'] ?? '') ?? 1);
    var k = clip;
    final own = clipOf(a['mask'] ?? a['clip-path']);
    if (own != null) {
      final placed = own.transform(_matrix4(cm));
      k = k == null ? placed : Path.combine(PathOperation.intersect, k, placed);
    }
    if (c.name == 'g' || c.name == 'svg' || c.name == 'a') {
      _walk(c, s, cm, o, k, out, clipOf);
      continue;
    }
    final path = _shapePath(c);
    if (path == null) continue;
    final scale = math.sqrt((cm[0] * cm[3] - cm[1] * cm[2]).abs());
    out.add(SvgShape(
      path: path.transform(_matrix4(cm)),
      // A line has no inside to fill.
      fill: c.name == 'line' ? SvgInk.none : s.fill,
      stroke: s.stroke,
      strokeWidth: s.strokeWidth * scale,
      cap: s.cap,
      join: s.join,
      fillOpacity: s.fillOpacity * o,
      strokeOpacity: s.strokeOpacity * o,
      dashes: s.dashes?.map((d) => d * scale).toList(),
      clip: k,
    ));
  }
}

Path? _shapePath(_Element e) {
  final a = e.attrs;
  double n(String k) =>
      double.tryParse((a[k] ?? '0').replaceAll('px', '')) ?? 0;
  switch (e.name) {
    case 'path':
      final d = a['d'];
      return d == null ? null : parsePathData(d);
    case 'circle':
      final r = n('r');
      if (r <= 0) return null;
      return Path()
        ..addOval(Rect.fromCircle(center: Offset(n('cx'), n('cy')), radius: r));
    case 'ellipse':
      final rx = n('rx'), ry = n('ry');
      if (rx <= 0 || ry <= 0) return null;
      return Path()
        ..addOval(Rect.fromCenter(
            center: Offset(n('cx'), n('cy')), width: rx * 2, height: ry * 2));
    case 'rect':
      final w = n('width'), h = n('height');
      if (w <= 0 || h <= 0) return null;
      var rx = a['rx'] == null ? null : n('rx');
      var ry = a['ry'] == null ? null : n('ry');
      rx ??= ry ?? 0;
      ry ??= rx;
      final r = Rect.fromLTWH(n('x'), n('y'), w, h);
      return Path()
        ..addRRect(
            RRect.fromRectXY(r, math.min(rx, w / 2), math.min(ry, h / 2)));
    case 'line':
      return Path()
        ..moveTo(n('x1'), n('y1'))
        ..lineTo(n('x2'), n('y2'));
    case 'polyline':
    case 'polygon':
      final pts = _numbers(a['points'] ?? '');
      if (pts.length < 4) return null;
      final p = Path()..moveTo(pts[0], pts[1]);
      for (var i = 2; i + 1 < pts.length; i += 2) {
        p.lineTo(pts[i], pts[i + 1]);
      }
      if (e.name == 'polygon') p.close();
      return p;
    default:
      return null;
  }
}

// ── Painting ──────────────────────────────────────────────────────────────

final Map<String, SvgDrawing> _cache = {};

/// [xml] read once and kept: the SDK draws the same few drawings again and
/// again.
SvgDrawing drawingOf(String xml) {
  final hit = _cache[xml];
  if (hit != null) return hit;
  if (_cache.length > 600) _cache.clear();
  return _cache[xml] = parseSvg(xml);
}

/// Paints [drawing] into a box, centred and scaled to fit.
class SvgPainter extends CustomPainter {
  /// Paints [drawing] with [color] for `currentColor` and [vars] for the
  /// theme's `var(--vn-…)`.
  const SvgPainter(this.drawing, {required this.color, this.vars = const {}});

  /// What to paint.
  final SvgDrawing drawing;

  /// `currentColor`.
  final Color color;

  /// `var(--name)` → colour, keyed by `--name`.
  final Map<String, Color> vars;

  @override
  void paint(Canvas canvas, Size size) {
    final vb = drawing.viewBox;
    final scale = math.min(size.width / vb.width, size.height / vb.height);
    canvas.save();
    canvas.translate((size.width - vb.width * scale) / 2,
        (size.height - vb.height * scale) / 2);
    canvas.scale(scale);
    canvas.translate(-vb.left, -vb.top);
    for (final s in drawing.shapes) {
      final clip = s.clip;
      if (clip != null) {
        canvas.save();
        canvas.clipPath(clip);
      }
      final fill = s.fill.resolve(color, vars);
      if (fill != null && s.fillOpacity > 0) {
        canvas.drawPath(
          s.path,
          Paint()
            ..isAntiAlias = true
            ..color = fill.withValues(alpha: fill.a * s.fillOpacity),
        );
      }
      final stroke = s.stroke.resolve(color, vars);
      if (stroke != null && s.strokeOpacity > 0 && s.strokeWidth > 0) {
        final paint = Paint()
          ..isAntiAlias = true
          ..style = PaintingStyle.stroke
          ..strokeWidth = s.strokeWidth
          ..strokeCap = s.cap
          ..strokeJoin = s.join
          ..color = stroke.withValues(alpha: stroke.a * s.strokeOpacity);
        final dashes = s.dashes;
        canvas.drawPath(
            dashes == null || dashes.every((d) => d <= 0)
                ? s.path
                : dashed(s.path, dashes),
            paint);
      }
      if (clip != null) canvas.restore();
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(SvgPainter old) =>
      old.drawing != drawing ||
      old.color != color ||
      !_sameVars(old.vars, vars);

  static bool _sameVars(Map<String, Color> a, Map<String, Color> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
}

/// [path] cut into dashes of the given lengths (on, off, on, off…).
Path dashed(Path path, List<double> pattern) {
  final lengths = pattern.length.isOdd ? [...pattern, ...pattern] : pattern;
  final out = Path();
  for (final metric in path.computeMetrics()) {
    var d = 0.0;
    var i = 0;
    while (d < metric.length) {
      final len = lengths[i % lengths.length];
      if (i.isEven) out.addPath(metric.extractPath(d, d + len), Offset.zero);
      d += math.max(len, 0.01);
      i++;
    }
  }
  return out;
}

/// An SVG drawing as a widget, [width] × [height] (square when [height] is
/// left out).
class SvgView extends StatelessWidget {
  /// Draws [xml].
  const SvgView(
    this.xml, {
    super.key,
    required this.width,
    this.height,
    required this.color,
    this.vars = const {},
  });

  /// The SVG document.
  final String xml;

  /// Width of the box.
  final double width;

  /// Height of the box; [width] when null.
  final double? height;

  /// `currentColor`.
  final Color color;

  /// The theme's `var(--…)` colours.
  final Map<String, Color> vars;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: width,
        height: height ?? width,
        child: CustomPaint(
          painter: SvgPainter(drawingOf(xml), color: color, vars: vars),
        ),
      );
}
