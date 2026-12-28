// The order of the screens, kept apart from the UI so it can be tested: the
// same path as @verifner/web and the React Native SDK (welcome, document,
// prepare, front, flip + back for a card, chip, selfie tips + selfie,
// sending).
import 'dart:math' as math;

import '../api/types.dart';

/// What is photographed.
enum Kind {
  /// The side with the portrait, or a passport's data page.
  front,

  /// A card's other side.
  back,

  /// The person's face.
  selfie,
}

/// Steps reported to `onStep`, the same names as the other SDKs.
enum FlowStep {
  /// The welcome screen.
  intro,

  /// The document picker.
  document,

  /// The tips before the document photos.
  prepare,

  /// The front photo.
  front,

  /// The back photo.
  back,

  /// The chip reading.
  chip,

  /// The selfie.
  selfie,

  /// Checking a photo before going on.
  review,

  /// Sending the photos.
  uploading,

  /// The last screen.
  result,

  /// An error screen.
  error,
}

/// The screens, in the order they may come.
enum ScreenKey {
  /// The welcome screen.
  welcome,

  /// The document picker.
  document,

  /// The tips before the document photos.
  prepare,

  /// The front photo.
  front,

  /// « Turn the card over ».
  flip,

  /// The back photo.
  back,

  /// The chip reading.
  chip,

  /// The tips before the selfie.
  selfiePrep,

  /// The selfie.
  selfie,

  /// Sending the photos.
  sending,
}

/// What decides the path.
final class PathOptions {
  /// What decides the path.
  const PathOptions({
    required this.showWelcome,
    required this.doc,
    required this.selfie,
    this.documentType,
    this.chip = false,
  });

  /// The welcome screen comes first.
  final bool showWelcome;

  /// The document the session or the options fixed, if any.
  final DocumentType? documentType;

  /// The document the person picked.
  final DocumentType doc;

  /// A selfie is taken.
  final bool selfie;

  /// The chip is read over NFC after the document photos.
  final bool chip;
}

/// The paper CNI has no chip.
bool hasChip(DocumentType doc) => doc != DocumentType.cniOld;

/// The screens, in order.
List<ScreenKey> path(PathOptions o) => [
      if (o.showWelcome) ScreenKey.welcome,
      if (o.documentType != DocumentType.passport) ScreenKey.document,
      ScreenKey.prepare,
      ScreenKey.front,
      if (o.doc == DocumentType.cni) ...[ScreenKey.flip, ScreenKey.back],
      if (o.chip && hasChip(o.doc)) ScreenKey.chip,
      if (o.selfie) ...[ScreenKey.selfiePrep, ScreenKey.selfie],
      ScreenKey.sending,
    ];

/// Share of the path done when [key] shows, 0 to 100.
int share(PathOptions o, ScreenKey key) {
  final p = path(o);
  final i = math.max(0, p.indexOf(key));
  return (i / (p.length - 1) * 100).round();
}

/// The screen after the welcome: the document picker, or the passport tips
/// when a passport is asked for.
ScreenKey firstScreen(DocumentType? documentType) =>
    documentType == DocumentType.passport
        ? ScreenKey.prepare
        : ScreenKey.document;

/// Where a confirmed photo leads.
enum NextAfterPhoto {
  /// « Turn the card over ».
  flip,

  /// The chip reading.
  chip,

  /// The tips before the selfie.
  selfiePrep,

  /// Sending.
  send,
}

/// Where a confirmed photo of [kind] leads.
NextAfterPhoto nextAfter(
  Kind kind,
  DocumentType doc, {
  required bool selfie,
  bool chip = false,
}) {
  if (kind == Kind.front && doc == DocumentType.cni) return NextAfterPhoto.flip;
  if (kind != Kind.selfie && chip && hasChip(doc)) return NextAfterPhoto.chip;
  if (kind != Kind.selfie && selfie) return NextAfterPhoto.selfiePrep;
  return NextAfterPhoto.send;
}

/// Where the chip step leads, read or skipped.
NextAfterPhoto afterChip({required bool selfie}) =>
    selfie ? NextAfterPhoto.selfiePrep : NextAfterPhoto.send;

// ── NFC ───────────────────────────────────────────────────────────────────

/// Whether the chip is read.
enum NfcPolicy {
  /// No chip step.
  off,

  /// The chip is read when the phone can, and the person may go on without
  /// it.
  optional,

  /// No way round it; a phone that cannot read a chip cannot finish.
  required,
}

/// What the phone said.
enum NfcState {
  /// NFC is there and on.
  ready,

  /// It is there but turned off (Android).
  disabled,

  /// No reader.
  unavailable,
}

/// Whether the chip step is on the path. A phone known to have no reader
/// skips it, unless the chip is required: then the step says why the
/// verification cannot go on. Before the phone answers (null), it is kept.
bool wantsChipStep(NfcPolicy policy, NfcState? state) {
  if (policy == NfcPolicy.off) return false;
  return policy == NfcPolicy.required || state != NfcState.unavailable;
}

/// The chip step's first screen.
enum ChipEntry {
  /// Read the chip.
  read,

  /// Ask the person to turn NFC on.
  enable,

  /// The chip is required and the phone cannot read it.
  blocked,

  /// Go on without the chip.
  skip,
}

/// The chip step's first screen, from the policy and the phone.
ChipEntry chipEntry(NfcPolicy policy, NfcState state) {
  if (policy == NfcPolicy.off) return ChipEntry.skip;
  if (state == NfcState.ready) return ChipEntry.read;
  if (state == NfcState.disabled) return ChipEntry.enable;
  return policy == NfcPolicy.required ? ChipEntry.blocked : ChipEntry.skip;
}

/// Failed readings after which going on without the chip is offered first.
const int chipTries = 3;
