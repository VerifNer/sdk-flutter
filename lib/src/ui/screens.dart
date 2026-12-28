// The flow's screens, as in the React Native SDK's VerifNerFlow.tsx and
// @verifner/web: welcome, which document, how to prepare it, the check of
// each photo, sending and the result. Every screen says what to do in one
// sentence, and every error says what to do next.
import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';

import '../api/types.dart';
import '../core/countries.dart';
import '../core/outcome.dart';
import '../core/retry.dart';
import '../l10n/copy.dart';
import 'country.dart';
import 'icons.dart';
import 'kit.dart';

// ── 1. Welcome ────────────────────────────────────────────────────────────

/// The first screen: what is about to happen, the consent, and the
/// language switch.
class Welcome extends StatelessWidget {
  /// The first screen.
  const Welcome({
    super.key,
    required this.mode,
    required this.training,
    required this.brand,
    required this.selfie,
    required this.onLang,
    required this.onStart,
  });

  /// The session's mode, once known; test shows a badge.
  final SessionMode? mode;

  /// The organisation lets VerifNer keep photos to improve its models.
  final bool training;

  /// The console's branding (Entreprise).
  final Branding? brand;

  /// A selfie is part of it.
  final bool selfie;

  /// Switch between French and English.
  final VoidCallback onLang;

  /// Go.
  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final fr = f.lang == Lang.fr;
    final end = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (mode == SessionMode.test)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
                color: p.warnTint, borderRadius: BorderRadius.circular(999)),
            child: Txt(f.t(Copy.testMode).toUpperCase(),
                size: 12,
                weight: FontWeight.w700,
                letterSpacing: 0.7,
                color: p.warn),
          ),
        Tap(
          onTap: onLang,
          label: fr ? 'English' : 'Français',
          pressedScale: 0.97,
          child: Container(
            height: 36,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: p.bg,
              border: Border.all(color: p.border),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                Ico(VnIcons.globe, width: 17),
                Txt(fr ? 'FR' : 'EN', size: 14, weight: FontWeight.w600),
              ],
            ),
          ),
        ),
      ],
    );
    Widget step(String icon, Copy title, Copy sub, {required bool last}) =>
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Column(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: p.accTint,
                        borderRadius: BorderRadius.circular(14)),
                    child: Ico(icon, width: 24, color: p.acc),
                  ),
                  if (!last)
                    Expanded(
                      child: Container(
                        width: 2,
                        margin: const EdgeInsets.only(top: 2, bottom: 4),
                        decoration: BoxDecoration(
                            color: p.border,
                            borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 2, bottom: last ? 0 : 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Txt(f.t(title), size: 18, weight: FontWeight.w700),
                      Txt(f.t(sub), size: 15.5, color: p.mid),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
    final tx = brand;
    String or(String? mine, Copy fallback) =>
        mine != null && mine.trim().isNotEmpty ? mine : f.t(fallback);
    return Screen(
      share: 0,
      end: end,
      center: true,
      foot: [
        Consent(training: training, brand: brand),
        Button(label: or(tx?.start, Copy.start), onTap: onStart),
      ],
      children: [
        Logo(uri: brand?.logo, name: brand?.appName),
        Headline(
          title: or(tx?.welcomeTitle, Copy.welcomeTitle),
          help: or(tx?.welcomeHelp, Copy.welcomeHelp),
        ),
        Container(
          height: 36,
          margin: const EdgeInsets.only(top: 18),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            border: Border.all(color: p.border),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 8,
            children: [
              Ico(VnIcons.clock, width: 17, color: p.mid),
              Txt(f.t(Copy.duration),
                  size: 15, weight: FontWeight.w600, color: p.mid),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              step(VnIcons.card, Copy.stepDoc, Copy.stepDocSub, last: !selfie),
              if (selfie)
                step(VnIcons.face, Copy.stepSelfie, Copy.stepSelfieSub,
                    last: true),
            ],
          ),
        ),
      ],
    );
  }
}

/// The consent line, with the organisation's privacy policy when branded,
/// or VerifNer's note on training.
class Consent extends StatelessWidget {
  /// The consent line.
  const Consent({super.key, required this.training, required this.brand});

  /// The organisation lets VerifNer keep photos to improve its models.
  final bool training;

  /// The console's branding (Entreprise).
  final Branding? brand;

  /// VerifNer's note on what the training copy keeps.
  static const String trainingUrl =
      'https://docs.verifner.com/reference/data-retention';

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final app = brand?.appName?.trim();
    final branded = app != null && app.isNotEmpty;
    final text = branded
        ? f.t(Copy.consentBrand).replaceAll('{app}', app) +
            (training ? ' ${f.t(Copy.trainingExtra)}' : '')
        : f.t(training ? Copy.consentTraining : Copy.consent);
    // Only an https:// link is opened: the URL comes from the network.
    final privacy = brand?.privacyUrl;
    final url = branded
        ? (privacy != null && privacy.toLowerCase().startsWith('https://')
            ? privacy
            : null)
        : training
            ? trainingUrl
            : null;
    return Column(
      spacing: 2,
      children: [
        Txt(text, size: 14, height: 20, color: p.mid, align: TextAlign.center),
        if (url != null)
          Tap(
            link: true,
            onTap: () => unawaited(f.links.openUrl(url)),
            pressedOpacity: 0.6,
            child: Txt(f.t(branded ? Copy.privacyPolicy : Copy.learnMore),
                size: 14,
                height: 20,
                weight: FontWeight.w500,
                color: p.acc,
                underline: true,
                align: TextAlign.center),
          ),
      ],
    );
  }
}

// ── 2. Which document ─────────────────────────────────────────────────────

/// The card's description: what this country's card is called, and that
/// both sides are photographed.
Copy cardSub(CardKind? kind) => switch (kind) {
      CardKind.aes => Copy.cniSubAes,
      CardKind.ecowas => Copy.cniSubEcowas,
      CardKind.ghana => Copy.cniSubGhana,
      CardKind.ner || null => Copy.cniSub,
    };

/// The issuing country and the document.
class ChooseDocument extends StatelessWidget {
  /// The issuing country and the document.
  const ChooseDocument({
    super.key,
    required this.share,
    required this.doc,
    required this.docs,
    required this.country,
    required this.flags,
    required this.passportOnly,
    required this.training,
    required this.onPick,
    required this.onContinue,
    this.onCountry,
    this.onBack,
  });

  /// Progress, 0 to 100.
  final int share;

  /// The back button.
  final VoidCallback? onBack;

  /// The document chosen.
  final DocumentType doc;

  /// The documents offered for the country, in order.
  final List<DocumentType> docs;

  /// Alpha-3.
  final String country;

  /// Base URL of the flags, or null.
  final String? flags;

  /// Opens the country list; null when there is only one country.
  final VoidCallback? onCountry;

  /// The country's card is not read yet: say so.
  final bool passportOnly;

  /// The privacy line mentions training.
  final bool training;

  /// A document was tapped.
  final ValueChanged<DocumentType> onPick;

  /// Go on.
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final radius = BorderRadius.circular(p.radius == 4 ? 4 : 14);
    final name = countryName(country, f.lang);
    Widget option(DocumentType d, String icon, Copy title, Copy sub) {
      final on = doc == d;
      return Tap(
        onTap: () => onPick(d),
        checked: on,
        label: '${f.t(title)}. ${f.t(sub)}',
        pressedScale: 0.99,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            color: on ? p.accTint : p.surface,
            border: Border.all(
                color: on ? p.acc : const Color(0x00000000), width: 1.5),
            borderRadius: radius,
          ),
          child: Row(
            spacing: 14,
            children: [
              Ico(icon, width: 24),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 1,
                  children: [
                    Txt(f.t(title), size: 17, weight: FontWeight.w700),
                    Txt(f.t(sub), size: 14.5, color: p.mid),
                  ],
                ),
              ),
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: on ? p.acc : p.soft, width: 2),
                ),
                child: on
                    ? Container(
                        width: 12,
                        height: 12,
                        decoration:
                            BoxDecoration(color: p.acc, shape: BoxShape.circle))
                    : null,
              ),
            ],
          ),
        ),
      );
    }

    final row = Container(
      constraints: const BoxConstraints(minHeight: 64),
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(color: p.surface, borderRadius: radius),
      child: Row(
        spacing: 14,
        children: [
          Flag(code: country, base: flags, size: 28),
          Expanded(
              child: Txt(name, size: 17, weight: FontWeight.w700, maxLines: 1)),
          if (onCountry != null)
            Txt(f.t(Copy.countryChange),
                size: 15, weight: FontWeight.w600, color: p.acc),
        ],
      ),
    );
    final card = cardOf(country);
    return Screen(
      share: share,
      onBack: onBack,
      title: f.t(Copy.docTitle),
      help: f.t(Copy.docHelp),
      foot: [
        Privacy(training: training),
        Button(label: f.t(Copy.continueLabel), onTap: onContinue),
      ],
      children: [
        Label(f.t(Copy.countryLabel)),
        if (onCountry != null)
          Tap(
            onTap: onCountry,
            label:
                '${f.t(Copy.countryLabel)} : $name. ${f.t(Copy.countryChange)}',
            pressedOpacity: 0.8,
            child: row,
          )
        else
          row,
        Label(f.t(Copy.typeLabel)),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final d in docs)
              switch (d) {
                DocumentType.cni =>
                  option(d, VnIcons.card, Copy.cni, cardSub(card)),
                DocumentType.cniOld =>
                  option(d, VnIcons.passport, Copy.cniOld, Copy.cniOldSub),
                DocumentType.passport =>
                  option(d, VnIcons.passport, Copy.passport, Copy.passportSub),
              },
          ],
        ),
        if (passportOnly)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Txt(f.t(Copy.passportOnly),
                size: 15, color: p.mid, align: TextAlign.center),
          ),
      ],
    );
  }
}

// ── 3. How to prepare the document ────────────────────────────────────────

/// Tips before the document photos.
class Prepare extends StatelessWidget {
  /// Tips before the document photos.
  const Prepare({
    super.key,
    required this.share,
    required this.doc,
    required this.country,
    required this.flags,
    required this.onShoot,
    this.onUpload,
    this.onBack,
  });

  /// Progress, 0 to 100.
  final int share;

  /// The back button.
  final VoidCallback? onBack;

  /// The document.
  final DocumentType doc;

  /// The country chosen; null when a passport was asked for and no country
  /// shown.
  final String? country;

  /// Base URL of the flags, or null.
  final String? flags;

  /// Open the camera.
  final VoidCallback onShoot;

  /// Pick a photo instead; null hides the tile.
  final VoidCallback? onUpload;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final passport = doc == DocumentType.passport;
    final old = doc == DocumentType.cniOld;
    Widget pill(Widget icon, String label) => Expanded(
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: p.surface,
              borderRadius: BorderRadius.circular(p.radius == 4 ? 4 : 12),
            ),
            child: Row(
              spacing: 10,
              children: [
                icon,
                Flexible(
                  child: Txt(label,
                      size: 15.5, weight: FontWeight.w600, maxLines: 1),
                ),
              ],
            ),
          ),
        );
    return Screen(
      share: share,
      onBack: onBack,
      title: f.t(Copy.prepTitle),
      help: f.t(passport
          ? Copy.prepHelpPassport
          : old
              ? Copy.prepHelpOld
              : Copy.prepHelpCni),
      foot: [
        Button(
          label: f.t(passport
              ? Copy.shootPassport
              : old
                  ? Copy.shootOld
                  : Copy.shootFront),
          icon: VnIcons.camera,
          onTap: onShoot,
        ),
      ],
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 22),
          child: Row(
            spacing: 10,
            children: [
              if (country != null)
                pill(Flag(code: country!, base: flags, size: 22),
                    countryName(country!, f.lang)),
              pill(
                Ico(passport || old ? VnIcons.passport : VnIcons.card,
                    width: 22),
                f.t(passport
                    ? Copy.passport
                    : old
                        ? Copy.cniOld
                        : Copy.cni),
              ),
            ],
          ),
        ),
        Illustration(documentIllustration(passport
            ? DocumentArt.passport
            : old
                ? DocumentArt.cniOld
                : DocumentArt.cni)),
        Tips(items: [
          (VnIcons.sun, Copy.tipLight),
          // A passport or the paper card folds and is held in the hand.
          (VnIcons.flat, passport || old ? Copy.tipHold : Copy.tipFlat),
          (VnIcons.corners, Copy.tipCorners),
          (VnIcons.sparkle, Copy.tipGlare),
        ]),
        if (onUpload != null) UploadTile(onTap: onUpload!),
      ],
    );
  }
}

/// « Importer une photo » instead of the camera.
class UploadTile extends StatelessWidget {
  /// The gallery tile.
  const UploadTile({super.key, required this.onTap});

  /// Pick a photo.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final radius = p.radius == 4 ? 4.0 : 14.0;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Tap(
        onTap: onTap,
        pressedScale: 0.99,
        child: CustomPaint(
          painter: _DashedBorder(
              color: p.dark ? const Color(0xff4a505b) : const Color(0xffb7b7b7),
              radius: radius),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              spacing: 14,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(12)),
                  child: Ico(VnIcons.upload, width: 22),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 1,
                    children: [
                      Txt(f.t(Copy.uploadTile),
                          size: 17, weight: FontWeight.w700),
                      Txt(f.t(Copy.uploadSub), size: 14.5, color: p.mid),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  const _DashedBorder({required this.color, required this.radius});
  final Color color;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    final path = Path()
      ..addRRect(RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(0.75), Radius.circular(radius)));
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) =>
      old.color != color || old.radius != radius;
}

// ── 5. Check the photo ────────────────────────────────────────────────────

/// The photo just taken, what the photo check said about it, retake or
/// confirm.
class Review extends StatefulWidget {
  /// The photo just taken.
  const Review({
    super.key,
    required this.share,
    required this.side,
    required this.image,
    required this.moved,
    required this.precheck,
    required this.onRetake,
    required this.onConfirm,
  });

  /// Progress, 0 to 100.
  final int share;

  /// The document side; null for the selfie.
  final Side? side;

  /// The photo.
  final ImageFile image;

  /// The selfie came with the head-turn challenge.
  final bool moved;

  /// The photo check, once per photo; null skips it.
  final Future<PrecheckAnswer?> Function()? precheck;

  /// Take it again.
  final VoidCallback onRetake;

  /// Keep it.
  final VoidCallback onConfirm;

  @override
  State<Review> createState() => _ReviewState();
}

class _ReviewState extends State<Review> {
  /// Waiting for the photo check.
  late bool _waiting = widget.precheck != null && widget.side != null;

  /// What it said; null: nothing to say.
  PrecheckAnswer? _check;

  @override
  void initState() {
    super.initState();
    final run = widget.precheck;
    if (run != null && widget.side != null) {
      unawaited(run().then((r) {
        if (mounted) {
          setState(() {
            _waiting = false;
            _check = r;
          });
        }
      }));
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final side = widget.side;
    final warn = !_waiting && _check != null && _check != PrecheckAnswer.ok;
    final img = widget.image;
    final ratio = (img.width ?? 0) > 0 && (img.height ?? 0) > 0
        ? img.width! / img.height!
        : 4 / 3;
    final checks = side == null
        ? [
            (VnIcons.check, Copy.chkFace),
            (VnIcons.check, Copy.chkAlone),
            if (widget.moved) (VnIcons.check, Copy.chkMoved),
          ]
        : [
            (VnIcons.check, Copy.chkSharp),
            (VnIcons.check, Copy.chkCorners),
            (VnIcons.check, Copy.chkGlare),
          ];
    Widget? note;
    if (_waiting) {
      note = _Note(
        color: p.surface,
        icon: const Spinner(size: 24),
        text: f.t(Copy.pcChecking),
        textColor: p.mid,
      );
    } else if (_check != null && side != null) {
      final ok = _check == PrecheckAnswer.ok;
      note = _Note(
        color: ok ? p.okTint : p.warnTint,
        icon: Container(
          width: 28,
          height: 28,
          alignment: Alignment.center,
          decoration:
              BoxDecoration(color: ok ? p.ok : p.warn, shape: BoxShape.circle),
          child: Ico(ok ? VnIcons.check : VnIcons.alert,
              width: 16, color: const Color(0xffffffff)),
        ),
        text: f.t(ok ? Copy.pcOk : precheckMessage(_check!, side)!),
        textColor: ok ? p.ok : p.warn,
      );
    }
    return Screen(
      share: widget.share,
      title: f.t(Copy.reviewTitle),
      help: f.t(Copy.reviewHelp),
      foot: [
        Row(
          spacing: 12,
          children: [
            // A warning makes retaking the suggested action; confirming
            // still works.
            Expanded(
              child: Button(
                  label: f.t(Copy.retake),
                  onTap: widget.onRetake,
                  primary: warn),
            ),
            Expanded(
              child: Button(
                  label: f.t(Copy.confirm),
                  onTap: widget.onConfirm,
                  primary: !warn),
            ),
          ],
        ),
      ],
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 20),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(p.radius == 4 ? 4 : 16),
            child: ColoredBox(
              color: const Color(0xff000000),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 300),
                child: AspectRatio(
                  aspectRatio: ratio,
                  child: Image.file(File(img.path),
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      semanticLabel: f.t(Copy.reviewTitle)),
                ),
              ),
            ),
          ),
        ),
        if (note != null) Semantics(liveRegion: true, child: note),
        Tips(items: checks, remind: true),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({
    required this.color,
    required this.icon,
    required this.text,
    required this.textColor,
  });
  final Color color;
  final Widget icon;
  final String text;
  final Color textColor;

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(14)),
        child: Row(
          spacing: 12,
          children: [
            icon,
            Expanded(
              child: Txt(text,
                  size: 15.5,
                  height: 21,
                  weight: FontWeight.w600,
                  color: textColor),
            ),
          ],
        ),
      );
}

// ── 8. Sending ────────────────────────────────────────────────────────────

/// The photos on their way: the share sent, then the analysis.
class Sending extends StatelessWidget {
  /// The photos on their way.
  const Sending({super.key, required this.progress, this.retrying});

  /// Share sent, 0 to 1.
  final double progress;

  /// Waiting before another try, and why.
  final RetryReason? retrying;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final sent = progress >= 1;
    Widget row(Copy label, String state) => Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: state == 'done' ? p.ok : const Color(0x00000000),
                border: Border.all(
                  width: 2,
                  color: switch (state) {
                    'todo' => p.border,
                    'now' => p.acc,
                    _ => p.ok,
                  },
                ),
              ),
              child: state == 'done'
                  ? Ico(VnIcons.check,
                      width: 14, color: const Color(0xffffffff))
                  : null,
            ),
            Flexible(
              child: Txt(f.t(label),
                  size: 16,
                  weight: FontWeight.w600,
                  color: state == 'todo' ? p.soft : p.text),
            ),
          ],
        );
    return Screen(
      share: 100,
      hideBar: true,
      middle: true,
      children: [
        const Spinner(),
        const SizedBox(height: 24),
        Headline(title: f.t(Copy.sending), help: f.t(Copy.sendingHelp)),
        Container(
          height: 6,
          margin: const EdgeInsets.only(top: 28),
          constraints: const BoxConstraints(maxWidth: 320),
          decoration: BoxDecoration(
              color: p.border, borderRadius: BorderRadius.circular(999)),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: progress.clamp(0, 1),
            heightFactor: 1,
            child: DecoratedBox(
              decoration: BoxDecoration(
                  color: p.acc, borderRadius: BorderRadius.circular(999)),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              row(Copy.sendPhotos, sent ? 'done' : 'now'),
              row(Copy.analyse, sent ? 'now' : 'todo'),
            ],
          ),
        ),
        if (retrying != null)
          Padding(
            padding: const EdgeInsets.only(top: 18),
            child: Txt(
                f.t(retrying == RetryReason.busy ? Copy.busy : Copy.network),
                size: 15,
                color: p.warn,
                align: TextAlign.center),
          ),
      ],
    );
  }
}

// ── 9. Result ─────────────────────────────────────────────────────────────

/// The end: sent, or the verdict without its reasons when the app asks.
class ResultScreen extends StatelessWidget {
  /// The end.
  const ResultScreen({
    super.key,
    required this.result,
    required this.showVerdict,
    this.appName,
    this.foot = const [],
  });

  /// Null when the answer was lost (the photos went through).
  final VerificationResult? result;

  /// Show verified / in review / not confirmed.
  final bool showVerdict;

  /// The organisation's public name.
  final String? appName;

  /// The close button.
  final List<Widget> foot;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final r = result;
    // Without the answer there is no verdict to show, only that it was sent.
    final (tone, icon, title, help) = !showVerdict || r == null
        ? (Tone.ok, VnIcons.check, Copy.doneTitle, Copy.doneHelp)
        : switch (r.verdict) {
            Verdict.verified => (
                Tone.ok,
                VnIcons.check,
                Copy.verified,
                Copy.verifiedHelp
              ),
            Verdict.review => (
                Tone.warn,
                VnIcons.hourglass,
                Copy.review,
                Copy.reviewHint
              ),
            // A verdict this version does not know: only say it was sent.
            Verdict.unknown => (
                Tone.ok,
                VnIcons.check,
                Copy.doneTitle,
                Copy.doneHelp
              ),
            Verdict.rejected => (
                Tone.bad,
                VnIcons.alert,
                Copy.rejected,
                Copy.rejectedHelp
              ),
          };
    final app = appName?.trim();
    final helpText = help == Copy.doneHelp && app != null && app.isNotEmpty
        ? f.t(Copy.doneHelpApp).replaceAll('{app}', app)
        : f.t(help);
    return Screen(
      share: 100,
      hideBar: true,
      middle: true,
      foot: foot,
      children: [
        Disc(xml: icon, tone: tone),
        Headline(title: f.t(title), help: helpText),
      ],
    );
  }
}

/// An error: what happened and what to do next.
class ErrorScreen extends StatelessWidget {
  /// An error.
  const ErrorScreen({
    super.key,
    required this.failure,
    required this.onRetry,
    this.onSettings,
    this.foot = const [],
  });

  /// What happened.
  final Failure failure;

  /// The retry button, when the failure has one.
  final VoidCallback onRetry;

  /// Open the app's settings (the camera was refused).
  final VoidCallback? onSettings;

  /// The close button.
  final List<Widget> foot;

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    return Screen(
      share: 0,
      hideBar: true,
      middle: true,
      foot: [
        if (failure.retry != null)
          Button(label: f.t(Copy.retry), icon: VnIcons.retry, onTap: onRetry),
        if (onSettings != null)
          Button(
              label: f.t(Copy.openSettings),
              primary: false,
              onTap: onSettings!),
        ...foot,
      ],
      children: [
        Disc(
            xml: failure.retry != null ? VnIcons.retry : VnIcons.alert,
            tone: Tone.bad),
        Headline(title: f.t(failure.title), help: f.t(failure.text)),
      ],
    );
  }
}
