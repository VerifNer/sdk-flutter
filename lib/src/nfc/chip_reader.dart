// Reads the chip of a passport or of an ID card with a chip over NFC and
// hands back the raw files (EF.SOD, EF.DG1, EF.DG2) for the VerifNer API to
// authenticate. The phone decides nothing: a modified app cannot vouch for a
// document. The paper Nigerien CNI has no chip. The same contract as the
// React Native SDK's src/nfc/reader.ts.
//
// The native reader is the verifner_flutter_nfc package (see doc/nfc.md):
// without it nobody answers these channels and every call answers
// "unavailable".
import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

import '../core/flow.dart' show NfcState;
import 'chip_data.dart';
import 'mrz_key.dart';

/// Which part of the reading is in progress.
enum ChipReadStep {
  /// Waiting for the document.
  waiting,

  /// Opening the chip with the MRZ key.
  access,

  /// Reading EF.SOD.
  sod,

  /// Reading EF.DG1.
  dg1,

  /// Reading EF.DG2, the portrait.
  dg2,

  /// Read.
  done,
}

/// How far a reading has got.
final class ChipReadProgress {
  /// How far a reading has got.
  const ChipReadProgress(this.step, this.fraction);

  /// The step in progress.
  final ChipReadStep step;

  /// 0 to 1 within [step].
  final double fraction;
}

/// Why a reading stopped.
enum ChipReadError {
  /// The phone moved: worth another try.
  tagLost,

  /// The chip refused the MRZ key: a misread or mistyped number or date.
  accessDenied,

  /// A bank or transit card, not a travel document.
  notADocumentChip,

  /// The person closed the reading, [ChipReader.cancel] was called, or the
  /// iOS sheet timed out.
  cancelled,

  /// No NFC, NFC off, or no verifner_flutter_nfc in the app.
  unavailable,

  /// Another reading is in progress.
  busy,

  /// Anything else.
  failed,
}

/// A reading that stopped.
final class ChipReadException implements Exception {
  /// A reading that stopped.
  const ChipReadException(this.error, this.message);

  /// Why.
  final ChipReadError error;

  /// For logs, in English; never shown to the person as is.
  final String message;

  @override
  String toString() => 'ChipReadException(${error.name}): $message';
}

/// The native NFC reader, which the verifner_flutter_nfc package provides.
/// Android waits silently: show a "hold the phone on
/// the document" screen and call [cancel] to stop. iOS shows its own sheet.
final class ChipReader {
  /// The native NFC reader.
  const ChipReader();

  /// The native side's calls.
  @visibleForTesting
  static const MethodChannel methods =
      MethodChannel('com.verifner.flutter/nfc');

  /// The native side's progress events.
  @visibleForTesting
  static const EventChannel events =
      EventChannel('com.verifner.flutter/nfc/progress');

  /// Whether this phone can read a chip now.
  Future<NfcState> availability() async {
    try {
      final v = await methods.invokeMethod<String>('availability');
      return switch (v) {
        'ready' => NfcState.ready,
        'disabled' => NfcState.disabled,
        _ => NfcState.unavailable,
      };
    } on MissingPluginException {
      return NfcState.unavailable;
    } on PlatformException {
      return NfcState.unavailable;
    }
  }

  /// Waits for the document, opens its chip with [key] (PACE when the chip
  /// offers it, else BAC) and reads it. Throws a [ChipReadException].
  ///
  /// [readPortrait]: also read DG2, the portrait (15 to 30 KB, a few seconds
  /// more), so the selfie is compared with the portrait the issuing state
  /// signed.
  Future<ChipData> read(
    MrzKey key, {
    bool readPortrait = true,
    void Function(ChipReadProgress progress)? onProgress,
  }) async {
    StreamSubscription<Object?>? sub;
    if (onProgress != null) {
      sub = events.receiveBroadcastStream().listen((event) {
        if (event is! Map) return;
        final step = ChipReadStep.values
                .where((s) => s.name == event['step'])
                .firstOrNull ??
            ChipReadStep.waiting;
        final f = event['fraction'];
        onProgress(ChipReadProgress(step, f is num ? f.toDouble() : 0));
      }, onError: (Object _) {});
    }
    try {
      final r = await methods.invokeMapMethod<String, Object?>('read', {
        'documentNumber': key.documentNumber,
        'dateOfBirth': key.dateOfBirth,
        'dateOfExpiry': key.dateOfExpiry,
        'readPortrait': readPortrait,
      });
      final sod = r?['sod'];
      final dg1 = r?['dg1'];
      if (sod is! Uint8List || dg1 is! Uint8List) {
        throw const ChipReadException(
            ChipReadError.failed, 'The chip did not return EF.SOD and EF.DG1');
      }
      final dg2 = r!['dg2'];
      return ChipData(
        sod: base64Encode(sod),
        dg1: base64Encode(dg1),
        dg2: dg2 is Uint8List ? base64Encode(dg2) : null,
        accessProtocol: switch (r['accessProtocol']) {
          'PACE' => AccessProtocol.pace,
          'BAC' => AccessProtocol.bac,
          _ => null,
        },
      );
    } on PlatformException catch (e) {
      throw ChipReadException(
        ChipReadError.values.where((c) => c.name == e.code).firstOrNull ??
            ChipReadError.failed,
        e.message ?? e.code,
      );
    } on MissingPluginException {
      throw const ChipReadException(
          ChipReadError.unavailable,
          'NFC chip reading needs the verifner_flutter_nfc package, '
          'on Android or iOS');
    } finally {
      await sub?.cancel();
    }
  }

  /// Stops a reading in progress (Android); its [read] then throws
  /// [ChipReadError.cancelled]. Does nothing when none is running.
  Future<void> cancel() async {
    try {
      await methods.invokeMethod<void>('cancel');
    } on MissingPluginException {
      // Nothing to cancel off Android and iOS.
    }
  }
}
