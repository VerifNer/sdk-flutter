/// The NFC chip reader of `verifner_flutter`.
///
/// Add this package next to `verifner_flutter` and the flow's chip step
/// works: its native side answers the calls of `ChipReader`, which without
/// it says `NfcState.unavailable`. Read chips with
/// `VerifNerFlow(nfc: NfcPolicy.optional)`, or with `ChipReader` for your own
/// screens; both live in `verifner_flutter`, and the chip types are exported
/// here too.
///
/// Kept apart so that apps that never read a chip carry no NFC library, no
/// NFC permission on Android, and keep iOS 13 as their minimum. See
/// [doc/nfc.md](https://github.com/VerifNer/flutter-sdk/blob/main/doc/nfc.md)
/// for the Android and iOS set-up.
library;

export 'package:verifner_flutter/verifner_flutter.dart'
    show
        ChipData,
        ChipReadError,
        ChipReadException,
        ChipReadProgress,
        ChipReadStep,
        ChipReader,
        MrzKey,
        NfcPolicy,
        NfcState;

/// This package's version.
const String nfcReaderVersion = '0.1.0-alpha.1';
