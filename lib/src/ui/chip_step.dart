// The chip step, as in the React Native SDK's ChipStep.tsx: check that the
// phone can read (NFC on, or a way to turn it on), find the key that opens
// the chip (read from the photo by the API, else typed), then read the chip
// while the person holds the phone on the document. With the optional
// policy the person can always go on without it; with required there is no
// way round, and a phone without a reader says so.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../api/types.dart';
import '../core/flow.dart';
import '../l10n/copy.dart';
import '../nfc/chip_data.dart';
import '../nfc/chip_reader.dart';
import '../nfc/mrz_key.dart';
import 'icons.dart';
import 'kit.dart';

/// How far a reading is, 0 to 1: the portrait (DG2) is nearly all of it.
double chipProgress(ChipReadProgress? p) {
  if (p == null) return 0;
  final f = p.fraction.clamp(0, 1).toDouble();
  return switch (p.step) {
    ChipReadStep.waiting => 0,
    ChipReadStep.access => 0.05 * f,
    ChipReadStep.sod => 0.05 + 0.1 * f,
    ChipReadStep.dg1 => 0.15 + 0.05 * f,
    ChipReadStep.dg2 => 0.2 + 0.8 * f,
    ChipReadStep.done => 1,
  };
}

/// What to tell the person after a failed reading, and whether the key is
/// in doubt.
({Copy? text, bool askKey}) chipFailure(ChipReadError code) => switch (code) {
      ChipReadError.cancelled => (text: null, askKey: false),
      ChipReadError.accessDenied => (text: Copy.chipDenied, askKey: true),
      ChipReadError.tagLost => (text: Copy.chipLost, askKey: false),
      ChipReadError.notADocumentChip => (text: Copy.chipNotDoc, askKey: false),
      _ => (text: Copy.chipFailed, askKey: false),
    };

enum _Phase { checking, enable, blocked, finding, form, ready, reading }

/// The chip step.
class ChipStep extends StatefulWidget {
  /// The chip step.
  const ChipStep({
    super.key,
    required this.share,
    required this.photo,
    required this.passport,
    required this.required,
    required this.findKey,
    required this.onDone,
    required this.onSkip,
    this.onBack,
    this.onExit,
    this.reader = const ChipReader(),
  });

  /// Progress, 0 to 100.
  final int share;

  /// The back button.
  final VoidCallback? onBack;

  /// The photo that shows the MRZ: the passport page, the back of a card.
  final ImageFile? photo;

  /// Where the chip is: a passport's cover, else a card's centre.
  final bool passport;

  /// No way round it.
  final bool required;

  /// Asks the API for the key in [photo].
  final Future<MrzKey?> Function(ImageFile photo) findKey;

  /// Read.
  final ValueChanged<ChipData> onDone;

  /// Go on without the chip.
  final VoidCallback onSkip;

  /// Leave the flow, from the dead end of a required chip on a phone without
  /// a reader.
  final VoidCallback? onExit;

  /// The NFC reader; replaced in tests.
  final ChipReader reader;

  @override
  State<ChipStep> createState() => _ChipStepState();
}

class _ChipStepState extends State<ChipStep> with WidgetsBindingObserver {
  _Phase _phase = _Phase.checking;
  MrzKey? _key;
  final TextEditingController _number = TextEditingController();
  final TextEditingController _birth = TextEditingController();
  final TextEditingController _expiry = TextEditingController();
  Copy? _note;
  ChipReadProgress? _progress;
  int _fails = 0;
  bool _keyAsked = false;

  bool get _optional => !widget.required;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_check());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(widget.reader.cancel().catchError((Object _) {}));
    _number.dispose();
    _birth.dispose();
    _expiry.dispose();
    super.dispose();
  }

  // Back from the settings: NFC may be on now.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _phase == _Phase.enable) {
      unawaited(_check());
    }
  }

  void _set(_Phase p) {
    if (mounted) setState(() => _phase = p);
  }

  Future<void> _check() async {
    final state = await widget.reader.availability();
    if (!mounted) return;
    switch (chipEntry(
        widget.required ? NfcPolicy.required : NfcPolicy.optional, state)) {
      case ChipEntry.skip:
        widget.onSkip();
      case ChipEntry.blocked:
        _set(_Phase.blocked);
      case ChipEntry.enable:
        _set(_Phase.enable);
      case ChipEntry.read:
        await _askKey();
    }
  }

  Future<void> _askKey() async {
    if (_keyAsked) return;
    _keyAsked = true;
    _set(_Phase.finding);
    final photo = widget.photo;
    final found = photo == null ? null : await widget.findKey(photo);
    if (!mounted) return;
    if (found != null) {
      _key = found;
      _number.text = found.documentNumber;
      _birth.text = found.dateOfBirth;
      _expiry.text = found.dateOfExpiry;
      _set(_Phase.ready);
    } else {
      _set(_Phase.form);
    }
  }

  Future<void> _read() async {
    final key = _key;
    if (key == null) return;
    setState(() {
      _note = null;
      _progress = const ChipReadProgress(ChipReadStep.waiting, 0);
      _phase = _Phase.reading;
    });
    try {
      final chip = await widget.reader.read(key, onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      });
      if (mounted) widget.onDone(chip);
    } on ChipReadException catch (e) {
      if (!mounted) return;
      if (e.error == ChipReadError.unavailable) {
        return _optional ? widget.onSkip() : _set(_Phase.blocked);
      }
      final f = chipFailure(e.error);
      final n = e.error == ChipReadError.cancelled ? _fails : _fails + 1;
      setState(() {
        _fails = n;
        _note = n >= chipTries && !f.askKey
            ? (_optional ? Copy.chipGiveUp : Copy.chipGiveUpRequired)
            : f.text;
        _phase = f.askKey ? _Phase.form : _Phase.ready;
      });
    }
  }

  void _submit() {
    try {
      _key = MrzKey(
        documentNumber: _number.text.trim().toUpperCase(),
        dateOfBirth: _birth.text.trim(),
        dateOfExpiry: _expiry.text.trim(),
      );
      setState(() {
        _note = null;
        _phase = _Phase.ready;
      });
    } on ArgumentError {
      setState(() => _note = Copy.chipKeyBad);
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = FlowScope.of(context);
    final p = f.palette;
    final giveUp = _optional && _fails >= chipTries;
    final skip = _optional
        ? Button(
            label: f.t(Copy.chipSkip), primary: giveUp, onTap: widget.onSkip)
        : null;
    final noteLine = _note == null
        ? null
        : Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Semantics(
              liveRegion: true,
              child: Txt(f.t(_note!),
                  size: 17, height: 25, weight: FontWeight.w400, color: p.bad),
            ),
          );
    final ios = defaultTargetPlatform == TargetPlatform.iOS;

    switch (_phase) {
      case _Phase.checking:
      case _Phase.finding:
        return Screen(
          share: widget.share,
          onBack: widget.onBack,
          middle: true,
          children: [
            const Spinner(),
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Txt(f.t(Copy.chipFinding),
                  size: 17, color: p.mid, align: TextAlign.center),
            ),
          ],
        );
      case _Phase.enable:
        return Screen(
          share: widget.share,
          onBack: widget.onBack,
          title: f.t(Copy.nfcOffTitle),
          help: f.t(Copy.nfcOffHelp),
          middle: true,
          foot: [
            Button(
              label: f.t(Copy.nfcOpenSettings),
              onTap: () => unawaited(f.links
                  .openNfcSettings()
                  .then((opened) => opened ? true : f.links.openAppSettings())),
            ),
            if (skip != null) skip,
          ],
          children: [Disc(xml: VnIcons.scan, tone: Tone.warn)],
        );
      case _Phase.blocked:
        return Screen(
          share: widget.share,
          onBack: widget.onBack,
          title: f.t(Copy.nfcBlockedTitle),
          help: f.t(Copy.nfcBlockedHelp),
          middle: true,
          foot: [
            if (widget.onExit != null)
              Button(
                  label: f.t(Copy.close),
                  primary: false,
                  onTap: widget.onExit!),
          ],
          children: [Disc(xml: VnIcons.alert, tone: Tone.bad)],
        );
      case _Phase.form:
        Widget field(Copy label, TextEditingController c,
                {required bool digits}) =>
            Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 6,
                children: [
                  Txt(f.t(label), size: 14, color: p.mid),
                  Field(
                    controller: c,
                    label: f.t(label),
                    digits: digits,
                    capitals: !digits,
                    maxLength: digits ? 6 : 24,
                    size: 18,
                    letterSpacing: 1,
                  ),
                ],
              ),
            );
        return Screen(
          share: widget.share,
          onBack: widget.onBack,
          title: f.t(Copy.chipKeyTitle),
          help: f.t(Copy.chipKeyHelp),
          foot: [
            Button(label: f.t(Copy.chipContinue), onTap: _submit),
            if (skip != null) skip,
          ],
          children: [
            if (noteLine != null) noteLine,
            field(Copy.chipNumber, _number, digits: false),
            field(Copy.chipBirth, _birth, digits: true),
            field(Copy.chipExpiry, _expiry, digits: true),
          ],
        );
      case _Phase.ready:
      case _Phase.reading:
        final reading = _phase == _Phase.reading;
        final waiting = reading &&
            (_progress?.step ?? ChipReadStep.waiting) == ChipReadStep.waiting;
        return Screen(
          share: widget.share,
          onBack: reading ? null : widget.onBack,
          title: f.t(Copy.chipTitle),
          help: f.t(Copy.chipHelp),
          middle: true,
          foot: reading
              ? [
                  // iOS shows its own sheet, with its own Cancel.
                  if (!ios)
                    Button(
                      label: f.t(Copy.chipCancel),
                      primary: false,
                      onTap: () => unawaited(
                          widget.reader.cancel().catchError((Object _) {})),
                    ),
                ]
              : [
                  if (giveUp && skip != null) skip,
                  Button(
                    label: f.t(_note != null ? Copy.retry : Copy.chipStart),
                    icon: VnIcons.scan,
                    primary: !giveUp,
                    onTap: () => unawaited(_read()),
                  ),
                  if (!giveUp && skip != null) skip,
                ],
          children: [
            Illustration(chipIllustration(ios: ios, passport: widget.passport)),
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Txt(
                '${f.t(ios ? Copy.chipWhereIos : Copy.chipWhereAndroid)} '
                '${f.t(widget.passport ? Copy.chipWherePassport : Copy.chipWhereCard)}',
                size: 14,
                color: p.mid,
                align: TextAlign.center,
              ),
            ),
            if (reading) ...[
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Txt(f.t(waiting ? Copy.chipWaiting : Copy.chipReading),
                    size: 17, color: p.mid, align: TextAlign.center),
              ),
              Semantics(
                value: '${(chipProgress(_progress) * 100).round()} %',
                child: Container(
                  height: 6,
                  margin: const EdgeInsets.only(top: 20),
                  decoration: BoxDecoration(
                      color: p.border, borderRadius: BorderRadius.circular(3)),
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: chipProgress(_progress),
                    heightFactor: 1,
                    child: ColoredBox(color: p.acc),
                  ),
                ),
              ),
            ] else if (noteLine != null)
              noteLine,
          ],
        );
    }
  }
}
