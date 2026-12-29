// The pieces every screen is built from, after the layout of the web SDK and
// the React Native SDK's src/ui/kit.tsx: a top row (back, progress,
// language), a title and one sentence of help, the content, and a pinned
// foot with the action and the "Sécurisé par VerifNer" line. Widgets only:
// no Material or Cupertino, so the flow looks the same in any app.
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../core/theme.dart';
import '../l10n/copy.dart';
import '../native/image_ops.dart';
import '../native/system.dart';
import 'icons.dart';
import 'svg.dart';

/// The flow's font when the app gives none: Figtree (OFL 1.1), bundled
/// with the package in its two weights, 400 and 500. A package's font is
/// named after the package (`TextStyle(fontFamily: 'Figtree', package:
/// 'verifner_flutter')` says the same).
const String defaultFontFamily = 'packages/verifner_flutter/Figtree';

/// What every screen reads: the colours, the language, the fonts and the
/// branding switches.
class FlowScope extends InheritedWidget {
  /// What every screen reads. [fontFamily] null is [defaultFontFamily].
  const FlowScope({
    super.key,
    required this.palette,
    required this.lang,
    required this.ops,
    required this.links,
    String? fontFamily,
    this.headingFontFamily,
    this.showSecured = true,
    this.showProgress = true,
    this.branded = false,
    required super.child,
  }) : fontFamily = fontFamily ?? defaultFontFamily;

  /// The colours.
  final Palette palette;

  /// The language shown.
  final Lang lang;

  /// The native photo work.
  final ImageOps ops;

  /// The settings and links the screens open.
  final SystemLinks links;

  /// The app's font, or [defaultFontFamily].
  final String fontFamily;

  /// The titles' font; [fontFamily] when null.
  final String? headingFontFamily;

  /// The "Sécurisé par VerifNer" line.
  final bool showSecured;

  /// The progress bar.
  final bool showProgress;

  /// An Entreprise branding applies: the progress fill takes its colour.
  final bool branded;

  /// The scope above [context].
  static FlowScope of(BuildContext context) {
    final s = context.dependOnInheritedWidgetOfExactType<FlowScope>();
    assert(s != null, 'VerifNer UI used outside VerifNerFlow');
    return s!;
  }

  /// [c] in the flow's language.
  String t(Copy c) => c.of(lang);

  /// The theme's colours for the drawings' `var(--vn-…)`.
  Map<String, Color> get vars => {
        '--vn-acc': palette.acc,
        '--vn-illo-1': palette.illo1,
        '--vn-illo-2': palette.illo2,
        '--vn-illo-3': palette.illo3,
      };

  @override
  bool updateShouldNotify(FlowScope old) =>
      old.palette != palette ||
      old.lang != lang ||
      old.fontFamily != fontFamily ||
      old.headingFontFamily != headingFontFamily ||
      old.showSecured != showSecured ||
      old.showProgress != showProgress ||
      old.branded != branded;
}

/// Leaving the flow from its first page: a [Screen] with no back button
/// shows a close button in its place.
class FlowExit extends InheritedWidget {
  /// [onExit] null: no close button.
  const FlowExit({super.key, required this.onExit, required super.child});

  /// The app's `onExit`, while the page shown is the first.
  final VoidCallback? onExit;

  /// The close button's action above [context], if any.
  static VoidCallback? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<FlowExit>()?.onExit;

  @override
  bool updateShouldNotify(FlowExit old) => old.onExit != onExit;
}

/// Text in the flow's font, the text colour by default. [header] marks a
/// screen title for screen readers and uses the heading font.
class Txt extends StatelessWidget {
  /// Text in the flow's font.
  const Txt(
    this.text, {
    super.key,
    this.size = 16,
    this.weight = FontWeight.w400,
    this.color,
    this.align,
    this.height,
    this.letterSpacing,
    this.maxLines,
    this.header = false,
    this.underline = false,
  });

  /// What it says.
  final String text;

  /// Font size.
  final double size;

  /// Font weight.
  final FontWeight weight;

  /// The text colour by default.
  final Color? color;

  /// Alignment.
  final TextAlign? align;

  /// Line height, in pixels.
  final double? height;

  /// Letter spacing.
  final double? letterSpacing;

  /// One line or more, shrunk rather than cut when it is 1.
  final int? maxLines;

  /// A screen title.
  final bool header;

  /// A link.
  final bool underline;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final style = TextStyle(
      inherit: false,
      fontFamily: header ? (f.headingFontFamily ?? f.fontFamily) : f.fontFamily,
      fontSize: size,
      fontWeight: weight,
      color: color ?? f.palette.text,
      height: height == null ? null : height! / size,
      letterSpacing: letterSpacing,
      decoration: underline ? TextDecoration.underline : TextDecoration.none,
      decorationColor: color,
      textBaseline: TextBaseline.alphabetic,
    );
    Widget out = Text(
      text,
      style: style,
      textAlign: align,
      maxLines: maxLines,
      softWrap: maxLines != 1,
      overflow: maxLines == null ? null : TextOverflow.ellipsis,
    );
    if (maxLines == 1) {
      out = FittedBox(
        fit: BoxFit.scaleDown,
        alignment: switch (align) {
          TextAlign.center => Alignment.center,
          TextAlign.right || TextAlign.end => Alignment.centerRight,
          _ => Alignment.centerLeft,
        },
        child: out,
      );
    }
    return header ? Semantics(header: true, child: out) : out;
  }
}

/// A drawing of the SDK in the theme's colours; [color] is `currentColor`.
class Ico extends StatelessWidget {
  /// A drawing of the SDK.
  const Ico(this.xml, {super.key, this.width = 24, this.height, this.color});

  /// The SVG.
  final String xml;

  /// Width of the box.
  final double width;

  /// Height of the box; [width] when null.
  final double? height;

  /// `currentColor`; the text colour when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    return SvgView(xml,
        width: width,
        height: height,
        color: color ?? f.palette.text,
        vars: f.vars);
  }
}

/// Something to tap, with the feedback the other SDKs give: it dims, shrinks
/// or fills while pressed, and screen readers hear a button.
class Tap extends StatefulWidget {
  /// Something to tap.
  const Tap({
    super.key,
    required this.child,
    required this.onTap,
    this.label,
    this.pressedScale = 1,
    this.pressedOpacity = 1,
    this.pressedColor,
    this.borderRadius,
    this.selected,
    this.checked,
    this.link = false,
  });

  /// What is drawn.
  final Widget child;

  /// Null disables it.
  final VoidCallback? onTap;

  /// What a screen reader says, when the child's text is not enough.
  final String? label;

  /// Size while pressed.
  final double pressedScale;

  /// Opacity while pressed.
  final double pressedOpacity;

  /// Background while pressed.
  final Color? pressedColor;

  /// Corners of [pressedColor].
  final BorderRadius? borderRadius;

  /// A choice in a list.
  final bool? selected;

  /// A radio button's state.
  final bool? checked;

  /// A link rather than a button.
  final bool link;

  @override
  State<Tap> createState() => _TapState();
}

class _TapState extends State<Tap> {
  bool _down = false;

  void _set(bool down) {
    if (_down != down && mounted) setState(() => _down = down);
  }

  @override
  Widget build(BuildContext context) {
    final on = widget.onTap != null;
    Widget child = widget.child;
    final pc = widget.pressedColor;
    if (pc != null) {
      child = DecoratedBox(
        decoration: BoxDecoration(
          color: _down ? pc : const Color(0x00000000),
          borderRadius: widget.borderRadius,
        ),
        child: child,
      );
    }
    if (widget.pressedScale != 1) {
      child = AnimatedScale(
        scale: _down ? widget.pressedScale : 1,
        duration: const Duration(milliseconds: 90),
        child: child,
      );
    }
    if (widget.pressedOpacity != 1) {
      child = Opacity(opacity: _down ? widget.pressedOpacity : 1, child: child);
    }
    return Semantics(
      button: !widget.link,
      link: widget.link,
      enabled: on,
      selected: widget.selected,
      checked: widget.checked,
      inMutuallyExclusiveGroup: widget.checked != null ? true : null,
      label: widget.label,
      excludeSemantics: widget.label != null,
      onTap: widget.onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        onTapDown: on ? (_) => _set(true) : null,
        onTapUp: on ? (_) => _set(false) : null,
        onTapCancel: on ? () => _set(false) : null,
        excludeFromSemantics: true,
        child: child,
      ),
    );
  }
}

/// A 44-point icon button: back, close.
class IconBtn extends StatelessWidget {
  /// A 44-point icon button.
  const IconBtn(
      {super.key,
      required this.xml,
      required this.label,
      required this.onTap,
      this.color});

  /// The icon.
  final String xml;

  /// What a screen reader says.
  final String label;

  /// Tapped.
  final VoidCallback onTap;

  /// The text colour when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = FlowScope.of(context).palette;
    return Transform.translate(
      offset: const Offset(-10, 0),
      child: Tap(
        onTap: onTap,
        label: label,
        pressedColor: p.surface,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(child: Ico(xml, width: 26, color: color ?? p.text)),
        ),
      ),
    );
  }
}

/// The flow's button: the accent when [primary], a quiet surface otherwise.
class Button extends StatelessWidget {
  /// The flow's button.
  const Button({
    super.key,
    required this.label,
    required this.onTap,
    this.primary = true,
    this.icon,
    this.disabled = false,
  });

  /// What it says.
  final String label;

  /// Tapped.
  final VoidCallback onTap;

  /// The main action of the screen.
  final bool primary;

  /// An icon before the label.
  final String? icon;

  /// Shown, not tappable.
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final p = FlowScope.of(context).palette;
    final fg = primary ? p.onAcc : p.text;
    return Tap(
      onTap: disabled ? null : onTap,
      pressedScale: 0.985,
      child: Opacity(
        opacity: disabled ? 0.5 : 1,
        child: Container(
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
          decoration: BoxDecoration(
            color: primary ? p.acc : p.surface,
            borderRadius: BorderRadius.circular(p.radius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 10,
            children: [
              if (icon != null) Ico(icon!, width: 21, color: fg),
              Flexible(
                child: Txt(label,
                    size: 17.5,
                    weight: FontWeight.w500,
                    color: fg,
                    align: TextAlign.center),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// « Sécurisé par VerifNer », with the mark.
class Secured extends StatelessWidget {
  /// « Sécurisé par VerifNer ».
  const Secured({super.key});

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    if (!f.showSecured) return const SizedBox.shrink();
    final p = f.palette;
    // One line that shrinks a little rather than wrap on a narrow screen or
    // with a large system font.
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 6,
        children: [
          Txt(f.t(Copy.secured), size: 14, color: p.soft),
          Ico(mark, width: 14, height: 16, color: p.text),
          const Txt('VerifNer', size: 14, weight: FontWeight.w500),
        ],
      ),
    );
  }
}

/// The privacy line under a choice: what the photos are for.
class Privacy extends StatelessWidget {
  /// The privacy line.
  const Privacy({super.key, required this.training});

  /// The organisation lets VerifNer keep photos to improve its models.
  final bool training;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      spacing: 8,
      children: [
        Ico(VnIcons.shield, width: 17, color: f.palette.ok),
        Flexible(
          child: Txt(f.t(training ? Copy.privacyTraining : Copy.privacy),
              size: 14, color: f.palette.mid, align: TextAlign.center),
        ),
      ],
    );
  }
}

/// A list of tips with their icons; `remind` is the quieter list of a
/// photo's checks.
class Tips extends StatelessWidget {
  /// A list of tips.
  const Tips({super.key, required this.items, this.remind = false});

  /// Icon and line.
  final List<(String, Copy)> items;

  /// The quieter list.
  final bool remind;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          for (final (icon, line) in items)
            Row(
              spacing: 14,
              children: [
                Container(
                  width: remind ? 32 : 40,
                  height: remind ? 32 : 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: p.surface,
                    borderRadius: BorderRadius.circular(remind ? 16 : 12),
                  ),
                  child: Ico(icon,
                      width: remind ? 18 : 21, color: remind ? p.soft : p.acc),
                ),
                Expanded(
                  child: Txt(
                    f.t(line),
                    size: remind ? 16.5 : 17,
                    weight: FontWeight.w400,
                    color: remind ? p.mid : p.text,
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

/// An illustration on its tinted card.
class Illustration extends StatelessWidget {
  /// An illustration on its card.
  const Illustration(this.xml, {super.key});

  /// The drawing.
  final String xml;

  @override
  Widget build(BuildContext context) {
    final p = FlowScope.of(context).palette;
    return Container(
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.all(10),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(p.radius == 4 ? 4 : 18),
      ),
      child: ExcludeSemantics(child: Ico(xml, width: 250, height: 156)),
    );
  }
}

/// A small capitalised heading above a group.
class Label extends StatelessWidget {
  /// A small heading.
  const Label(this.text, {super.key});

  /// What it says.
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 28, bottom: 10),
        child: Txt(text.toUpperCase(),
            size: 13,
            weight: FontWeight.w500,
            letterSpacing: 0.9,
            color: FlowScope.of(context).palette.soft),
      );
}

/// The progress bar: [share] of the path done, 0 to 100.
class Bar extends StatelessWidget {
  /// The progress bar.
  const Bar({super.key, required this.share});

  /// Done, 0 to 100.
  final num share;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    return Opacity(
      opacity: f.showProgress ? 1 : 0,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(999),
        child: Container(
          height: 4,
          color: p.border,
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: (share / 100).clamp(0, 1).toDouble(),
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: f.branded ? p.acc : p.text,
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A screen: the top row, a scrolling body with the title and help, and
/// the pinned foot.
class Screen extends StatelessWidget {
  /// A screen.
  const Screen({
    super.key,
    required this.share,
    this.onBack,
    this.end,
    this.hideBar = false,
    this.title,
    this.help,
    this.center = false,
    this.middle = false,
    this.children = const [],
    this.foot = const [],
    this.scroll,
  });

  /// Progress, 0 to 100.
  final num share;

  /// The back button; none when null, or close on the first page (see
  /// [FlowExit]).
  final VoidCallback? onBack;

  /// Replaces the progress bar (the welcome screen's language switch).
  final Widget? end;

  /// No progress bar.
  final bool hideBar;

  /// The title.
  final String? title;

  /// One sentence of help.
  final String? help;

  /// Everything centred (the welcome screen).
  final bool center;

  /// Kept vertically centred (sending, result, errors).
  final bool middle;

  /// The content.
  final List<Widget> children;

  /// The actions, above the "secured" line.
  final List<Widget> foot;

  /// The body's scroll controller (the country list fetches the flags on
  /// screen).
  final ScrollController? scroll;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final centred = center || middle;
    final exit = onBack == null ? FlowExit.of(context) : null;
    return ColoredBox(
      color: p.bg,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 60,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                spacing: 12,
                children: [
                  ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    child: onBack != null
                        ? IconBtn(
                            xml: VnIcons.back,
                            label: f.t(Copy.back),
                            onTap: onBack!)
                        : exit != null
                            ? IconBtn(
                                xml: VnIcons.close,
                                label: f.t(Copy.close),
                                onTap: exit)
                            : null,
                  ),
                  Expanded(
                    child: end != null || hideBar
                        ? const SizedBox.shrink()
                        : Bar(share: share),
                  ),
                  ConstrainedBox(
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.end,
                      spacing: 8,
                      children: [if (end != null) end!],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                      minHeight: math.max(0, box.maxHeight - 32)),
                  child: Column(
                    mainAxisAlignment: middle
                        ? MainAxisAlignment.center
                        : MainAxisAlignment.start,
                    crossAxisAlignment: centred
                        ? CrossAxisAlignment.center
                        : CrossAxisAlignment.stretch,
                    children: [
                      if (title != null)
                        Txt(title!,
                            size: 27,
                            height: 32,
                            weight: FontWeight.w500,
                            letterSpacing: -0.6,
                            color: p.titleColor,
                            align: centred ? TextAlign.center : null,
                            header: true),
                      if (help != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Txt(help!,
                              size: 17,
                              height: 25,
                              weight: FontWeight.w400,
                              color: p.mid,
                              align: centred ? TextAlign.center : null),
                        ),
                      ...children,
                    ],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [...foot, const Secured()],
            ),
          ),
        ],
      ),
    );
  }
}

/// A title and its help, centred: the result and error screens.
class Headline extends StatelessWidget {
  /// A centred title and help.
  const Headline({super.key, required this.title, required this.help});

  /// The title.
  final String title;

  /// One sentence.
  final String help;

  @override
  Widget build(BuildContext context) {
    final p = FlowScope.of(context).palette;
    return Column(
      children: [
        Txt(title,
            size: 27,
            height: 32,
            weight: FontWeight.w500,
            letterSpacing: -0.6,
            color: p.titleColor,
            align: TextAlign.center,
            header: true),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Txt(help,
              size: 17,
              height: 25,
              weight: FontWeight.w400,
              color: p.mid,
              align: TextAlign.center),
        ),
      ],
    );
  }
}

/// How a [Disc] reads.
enum Tone {
  /// Good.
  ok,

  /// Needs a look.
  warn,

  /// Failed.
  bad,
}

/// A coloured disc with an icon: the result and error screens.
class Disc extends StatelessWidget {
  /// A coloured disc.
  const Disc({super.key, required this.xml, required this.tone});

  /// The icon.
  final String xml;

  /// Its colours.
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final p = FlowScope.of(context).palette;
    final (bg, fg) = switch (tone) {
      Tone.ok => (p.okTint, p.ok),
      Tone.warn => (p.warnTint, p.warn),
      Tone.bad => (p.badTint, p.bad),
    };
    return Container(
      width: 72,
      height: 72,
      margin: const EdgeInsets.only(bottom: 24),
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      child: Ico(xml, width: 34, color: fg),
    );
  }
}

/// A turning arc in the accent, the size of a large activity indicator.
class Spinner extends StatefulWidget {
  /// A turning arc.
  const Spinner({super.key, this.size = 36, this.color});

  /// Its box.
  final double size;

  /// The accent when null.
  final Color? color;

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
  Widget build(BuildContext context) {
    final color = widget.color ?? FlowScope.of(context).palette.acc;
    return Semantics(
      label: FlowScope.of(context).t(Copy.pcChecking),
      child: RotationTransition(
        turns: _turn,
        child: CustomPaint(
          size: Size.square(widget.size),
          painter: _ArcPainter(color),
        ),
      ),
    );
  }
}

class _ArcPainter extends CustomPainter {
  const _ArcPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width / 9;
    final r = Offset.zero & size;
    canvas.drawArc(
      r.deflate(w / 2),
      0,
      math.pi * 1.5,
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = w
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(_ArcPainter old) => old.color != color;
}

/// The organisation's logo (Entreprise branding), its initial, or without
/// branding the welcome illustration (the mark stays in « Sécurisé par
/// VerifNer »).
class Logo extends StatelessWidget {
  /// The top of the welcome screen.
  const Logo({super.key, this.uri, this.name});

  /// An https or data URL.
  final String? uri;

  /// The organisation's public name.
  final String? name;

  @override
  Widget build(BuildContext context) {
    final p = FlowScope.of(context).palette;
    const margin = EdgeInsets.only(top: 12, bottom: 20);
    final image = _image(uri);
    if (image != null) {
      return Padding(
        padding: margin,
        child: Semantics(
          image: true,
          label: name ?? '',
          child: SizedBox(
            width: 200,
            height: 64,
            child: Image(
                image: image,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const SizedBox.shrink()),
          ),
        ),
      );
    }
    final initial = name?.trim();
    if (initial != null && initial.isNotEmpty) {
      return Container(
        width: 56,
        height: 56,
        margin: margin,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: p.acc, shape: BoxShape.circle),
        child: Txt(initial.characters.first.toUpperCase(),
            size: 24, weight: FontWeight.w500, color: p.onAcc),
      );
    }
    // Decorative, the size of the other illustrations, without their card.
    return Padding(
      padding: margin,
      child: ExcludeSemantics(
          child: Ico(welcomeIllustration, width: 250, height: 156)),
    );
  }

  static ImageProvider? _image(String? uri) {
    if (uri == null || uri.isEmpty) return null;
    if (uri.startsWith('data:image/')) {
      final comma = uri.indexOf(',');
      if (comma < 0 || !uri.substring(0, comma).endsWith(';base64')) {
        return null;
      }
      try {
        return MemoryImage(base64Decode(uri.substring(comma + 1)));
      } on FormatException {
        return null;
      }
    }
    return isHttps(uri) ? NetworkImage(uri) : null;
  }
}

/// A one-line text field on the surface colour, with a placeholder. Built
/// on [EditableText], so no Material is needed.
class Field extends StatefulWidget {
  /// A one-line text field.
  const Field({
    super.key,
    required this.controller,
    this.placeholder,
    this.label,
    this.digits = false,
    this.capitals = false,
    this.maxLength,
    this.size = 16.5,
    this.letterSpacing,
    this.onChanged,
    this.search = false,
  });

  /// The text.
  final TextEditingController controller;

  /// Shown while empty.
  final String? placeholder;

  /// What a screen reader says.
  final String? label;

  /// The number pad.
  final bool digits;

  /// Capital letters.
  final bool capitals;

  /// The most characters.
  final int? maxLength;

  /// Font size.
  final double size;

  /// Letter spacing.
  final double? letterSpacing;

  /// Each change.
  final ValueChanged<String>? onChanged;

  /// The keyboard's action key reads "search".
  final bool search;

  @override
  State<Field> createState() => _FieldState();
}

class _FieldState extends State<Field> {
  final FocusNode _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final style = TextStyle(
      inherit: false,
      fontFamily: f.fontFamily,
      fontSize: widget.size,
      color: p.text,
      letterSpacing: widget.letterSpacing,
      textBaseline: TextBaseline.alphabetic,
    );
    return Semantics(
      textField: true,
      label: widget.label ?? widget.placeholder,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _focus.requestFocus,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: p.surface,
            border: Border.all(color: p.border),
            borderRadius: BorderRadius.circular(p.radius == 4 ? 4 : 12),
          ),
          alignment: Alignment.centerLeft,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: [
              if (widget.placeholder != null)
                ListenableBuilder(
                  listenable: widget.controller,
                  builder: (context, _) => widget.controller.text.isEmpty
                      ? ExcludeSemantics(
                          child: Text(widget.placeholder!,
                              style: style.copyWith(color: p.soft),
                              maxLines: 1),
                        )
                      : const SizedBox.shrink(),
                ),
              EditableText(
                controller: widget.controller,
                focusNode: _focus,
                style: style,
                cursorColor: p.acc,
                backgroundCursorColor: p.soft,
                selectionColor: p.accTint,
                keyboardType:
                    widget.digits ? TextInputType.number : TextInputType.text,
                textCapitalization: widget.capitals
                    ? TextCapitalization.characters
                    : TextCapitalization.none,
                textInputAction: widget.search
                    ? TextInputAction.search
                    : TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                inputFormatters: [
                  if (widget.digits) FilteringTextInputFormatter.digitsOnly,
                  if (widget.maxLength != null)
                    LengthLimitingTextInputFormatter(widget.maxLength),
                ],
                onChanged: widget.onChanged,
                onSubmitted: (_) => _focus.unfocus(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
