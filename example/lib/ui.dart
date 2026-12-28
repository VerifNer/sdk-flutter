// The few pieces Nafa's screens are made of, in plain widgets.
import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'api.dart';
import 'theme.dart';

/// Text in Nafa's style.
class T extends StatelessWidget {
  const T(this.text,
      {super.key,
      this.size = 15,
      this.weight = FontWeight.w400,
      this.color = C.text,
      this.height,
      this.align,
      this.style});

  final String text;
  final double size;
  final FontWeight weight;
  final Color color;
  final double? height;
  final TextAlign? align;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => Text(
        text,
        textAlign: align,
        style: TextStyle(
          fontSize: size,
          fontWeight: weight,
          color: color,
          height: height == null ? null : height! / size,
        ).merge(style),
      );
}

enum ButtonKind { primary, outline, ghost }

/// A full-width, rounded button.
class Button extends StatefulWidget {
  const Button(this.label,
      {super.key,
      required this.onTap,
      this.kind = ButtonKind.primary,
      this.busy = false,
      this.disabled = false});

  final String label;
  final VoidCallback onTap;
  final ButtonKind kind;
  final bool busy;
  final bool disabled;

  @override
  State<Button> createState() => _ButtonState();
}

class _ButtonState extends State<Button> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final primary = widget.kind == ButtonKind.primary;
    final ghost = widget.kind == ButtonKind.ghost;
    final off = widget.disabled || widget.busy;
    return Semantics(
      button: true,
      enabled: !off,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: off ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: off ? null : widget.onTap,
        child: Opacity(
          opacity: widget.disabled ? 0.4 : (_down ? 0.85 : 1),
          child: Container(
            height: ghost ? 44 : 54,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 20),
            decoration: BoxDecoration(
              color: primary ? C.accent : null,
              border: widget.kind == ButtonKind.outline
                  ? Border.all(color: C.line)
                  : null,
              borderRadius: BorderRadius.circular(999),
            ),
            child: widget.busy
                ? Spinner(color: primary ? C.onAccent : C.text)
                : T(widget.label,
                    size: ghost ? 13 : 16,
                    weight: ghost ? FontWeight.w400 : FontWeight.w600,
                    color: primary
                        ? C.onAccent
                        : ghost
                            ? C.mid
                            : C.text),
          ),
        ),
      ),
    );
  }
}

/// The account's state, as the server holds it. Colour plus icon plus words.
class StatusBadge extends StatelessWidget {
  const StatusBadge(this.status, {super.key});
  final AccountStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, fg, bg, icon) = switch (status) {
      AccountStatus.unverified => (
          'Identité non vérifiée',
          C.warn,
          C.warnBg,
          Ic.alert
        ),
      AccountStatus.pending => (
          'Vérification en cours',
          C.info,
          C.infoBg,
          Ic.clock
        ),
      AccountStatus.review => ('En cours d’examen', C.info, C.infoBg, Ic.clock),
      AccountStatus.verified => ('Identité vérifiée', C.ok, C.okBg, Ic.shield),
      AccountStatus.rejected => ('Non confirmée', C.bad, C.badBg, Ic.alert),
    };
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            Glyph(icon, color: fg, size: 14),
            T(label, size: 13, weight: FontWeight.w600, color: fg),
          ],
        ),
      ),
    );
  }
}

/// A spinning arc.
class Spinner extends StatefulWidget {
  const Spinner({super.key, this.color = C.text, this.size = 20});
  final Color color;
  final double size;

  @override
  State<Spinner> createState() => _SpinnerState();
}

class _SpinnerState extends State<Spinner> with SingleTickerProviderStateMixin {
  late final AnimationController _turn = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 900))
    ..repeat();

  @override
  void dispose() {
    _turn.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RotationTransition(
        turns: _turn,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _Arc(widget.color),
        ),
      );
}

class _Arc extends CustomPainter {
  const _Arc(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) => canvas.drawArc(
      (Offset.zero & size).deflate(1.5),
      0,
      math.pi * 1.5,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeCap = StrokeCap.round);

  @override
  bool shouldRepaint(_Arc old) => old.color != color;
}

/// The icons, drawn on a 24-unit grid with a 2-unit round stroke.
enum Ic {
  shield,
  clock,
  alert,
  check,
  phone,
  arrow,
  user,
  close,
  send,
  cash,
  card,
}

class Glyph extends StatelessWidget {
  const Glyph(this.icon, {super.key, this.color = C.text, this.size = 18});
  final Ic icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _IconPainter(icon, color));
}

class _IconPainter extends CustomPainter {
  const _IconPainter(this.icon, this.color);
  final Ic icon;
  final Color color;

  static Path _lines(List<List<double>> strokes) {
    final p = Path();
    for (final s in strokes) {
      p.moveTo(s[0], s[1]);
      for (var i = 2; i < s.length; i += 2) {
        p.lineTo(s[i], s[i + 1]);
      }
    }
    return p;
  }

  static Path _rrect(double x, double y, double w, double h, double r) => Path()
    ..addRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r)));

  static Path _circle(double x, double y, double r) =>
      Path()..addOval(Rect.fromCircle(center: Offset(x, y), radius: r));

  Path get _path => switch (icon) {
        Ic.shield => Path()
          ..moveTo(12, 3)
          ..lineTo(19, 6)
          ..lineTo(19, 12)
          ..cubicTo(19, 16.2, 16, 19.4, 12, 21)
          ..cubicTo(8, 19.4, 5, 16.2, 5, 12)
          ..lineTo(5, 6)
          ..close()
          ..addPath(
              _lines([
                [8.5, 12, 11, 14.5, 15.5, 9.5]
              ]),
              Offset.zero),
        Ic.clock => _circle(12, 12, 9)
          ..addPath(
              _lines([
                [12, 7, 12, 12, 15, 14]
              ]),
              Offset.zero),
        Ic.alert => _circle(12, 12, 9)
          ..addPath(
              _lines([
                [12, 7, 12, 13],
                [12, 16.5, 12, 17]
              ]),
              Offset.zero),
        Ic.check => _lines([
            [5, 12.5, 9.5, 17, 19, 7.5]
          ]),
        Ic.phone => _rrect(7, 3, 10, 18, 2)
          ..addPath(
              _lines([
                [11, 18, 13, 18]
              ]),
              Offset.zero),
        Ic.arrow => _lines([
            [4, 12, 14, 12],
            [10, 7, 15, 12, 10, 17],
            [18, 5, 18, 19]
          ]),
        Ic.user => _circle(12, 9, 3.5)
          ..moveTo(5.5, 20)
          ..cubicTo(6.5, 16.5, 9.1, 15, 12, 15)
          ..cubicTo(14.9, 15, 17.5, 16.5, 18.5, 20),
        Ic.close => _lines([
            [6, 6, 18, 18],
            [18, 6, 6, 18]
          ]),
        Ic.send => _lines([
            [4, 12, 20, 5, 14, 21, 11, 15, 4, 12]
          ]),
        Ic.cash => _rrect(3, 6, 18, 12, 2)
          ..addPath(_circle(12, 12, 2.5), Offset.zero),
        Ic.card => _rrect(3, 5.5, 18, 13, 2)
          ..addPath(
              _lines([
                [3, 10, 21, 10],
                [7, 15, 10, 15]
              ]),
              Offset.zero),
      };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24, size.height / 24);
    canvas.drawPath(
        _path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = icon == Ic.check ? 2.6 : 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
  }

  @override
  bool shouldRepaint(_IconPainter old) =>
      old.icon != icon || old.color != color;
}
