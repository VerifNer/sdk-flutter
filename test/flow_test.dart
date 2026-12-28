// Kept in step with the React Native SDK's src/__tests__/flow.test.ts.
import 'package:flutter_test/flutter_test.dart';
import 'package:verifner_flutter/src/core/flow.dart';
import 'package:verifner_flutter/verifner_flutter.dart' show DocumentType;

const cni = DocumentType.cni;
const cniOld = DocumentType.cniOld;
const passport = DocumentType.passport;

PathOptions opts({
  bool showWelcome = true,
  DocumentType? documentType,
  DocumentType doc = cni,
  bool selfie = true,
  bool chip = false,
}) =>
    PathOptions(
      showWelcome: showWelcome,
      documentType: documentType,
      doc: doc,
      selfie: selfie,
      chip: chip,
    );

void main() {
  test('a CNI with a selfie goes through every screen', () {
    expect(path(opts()), [
      ScreenKey.welcome,
      ScreenKey.document,
      ScreenKey.prepare,
      ScreenKey.front,
      ScreenKey.flip,
      ScreenKey.back,
      ScreenKey.selfiePrep,
      ScreenKey.selfie,
      ScreenKey.sending,
    ]);
  });

  test('a passport asked for skips the picker and the back', () {
    expect(path(opts(documentType: passport, doc: passport)), [
      ScreenKey.welcome,
      ScreenKey.prepare,
      ScreenKey.front,
      ScreenKey.selfiePrep,
      ScreenKey.selfie,
      ScreenKey.sending,
    ]);
  });

  test('the paper card has one side; no selfie, no welcome', () {
    expect(path(opts(doc: cniOld, selfie: false, showWelcome: false)), [
      ScreenKey.document,
      ScreenKey.prepare,
      ScreenKey.front,
      ScreenKey.sending,
    ]);
  });

  test('the progress share runs from 0 to 100', () {
    expect(share(opts(), ScreenKey.welcome), 0);
    expect(share(opts(), ScreenKey.sending), 100);
    expect(share(opts(), ScreenKey.front), 38);
  });

  test('after each photo', () {
    expect(nextAfter(Kind.front, cni, selfie: true), NextAfterPhoto.flip);
    expect(nextAfter(Kind.back, cni, selfie: true), NextAfterPhoto.selfiePrep);
    expect(nextAfter(Kind.front, passport, selfie: true),
        NextAfterPhoto.selfiePrep);
    expect(nextAfter(Kind.front, passport, selfie: false), NextAfterPhoto.send);
    expect(nextAfter(Kind.selfie, cni, selfie: true), NextAfterPhoto.send);
    expect(firstScreen(passport), ScreenKey.prepare);
    expect(firstScreen(cni), ScreenKey.document);
    expect(firstScreen(null), ScreenKey.document);
  });

  test(
      'the chip step sits after the document photos, and never for the paper '
      'CNI', () {
    expect(
      path(opts(
          showWelcome: false,
          chip: true,
          documentType: passport,
          doc: passport)),
      [
        ScreenKey.prepare,
        ScreenKey.front,
        ScreenKey.chip,
        ScreenKey.selfiePrep,
        ScreenKey.selfie,
        ScreenKey.sending,
      ],
    );
    final card = path(opts(showWelcome: false, chip: true));
    expect(
        card.sublist(
            card.indexOf(ScreenKey.flip), card.indexOf(ScreenKey.chip) + 1),
        [ScreenKey.flip, ScreenKey.back, ScreenKey.chip]);
    expect(
        path(opts(chip: true, doc: cniOld)), isNot(contains(ScreenKey.chip)));
    expect(path(opts()), isNot(contains(ScreenKey.chip)));
  });

  test('a confirmed document photo leads to the chip step when it is on', () {
    expect(nextAfter(Kind.front, passport, selfie: true, chip: true),
        NextAfterPhoto.chip);
    expect(nextAfter(Kind.front, cni, selfie: true, chip: true),
        NextAfterPhoto.flip);
    expect(nextAfter(Kind.back, cni, selfie: true, chip: true),
        NextAfterPhoto.chip);
    expect(nextAfter(Kind.front, cniOld, selfie: true, chip: true),
        NextAfterPhoto.selfiePrep);
    expect(nextAfter(Kind.front, passport, selfie: false, chip: true),
        NextAfterPhoto.chip);
    expect(nextAfter(Kind.selfie, passport, selfie: true, chip: true),
        NextAfterPhoto.send);
    expect(afterChip(selfie: true), NextAfterPhoto.selfiePrep);
    expect(afterChip(selfie: false), NextAfterPhoto.send);
  });

  test('the chip step is skipped on a phone with no reader, unless required',
      () {
    expect(wantsChipStep(NfcPolicy.optional, NfcState.unavailable), isFalse);
    expect(wantsChipStep(NfcPolicy.optional, NfcState.disabled), isTrue);
    expect(wantsChipStep(NfcPolicy.optional, null), isTrue);
    expect(wantsChipStep(NfcPolicy.required, NfcState.unavailable), isTrue);
    expect(wantsChipStep(NfcPolicy.off, NfcState.ready), isFalse);
  });

  test('the chip step opens on reading, turning NFC on, or the dead end', () {
    expect(chipEntry(NfcPolicy.optional, NfcState.ready), ChipEntry.read);
    expect(chipEntry(NfcPolicy.optional, NfcState.disabled), ChipEntry.enable);
    expect(chipEntry(NfcPolicy.required, NfcState.disabled), ChipEntry.enable);
    expect(chipEntry(NfcPolicy.optional, NfcState.unavailable), ChipEntry.skip);
    expect(
        chipEntry(NfcPolicy.required, NfcState.unavailable), ChipEntry.blocked);
  });
}
