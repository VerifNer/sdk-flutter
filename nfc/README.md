# verifner_flutter_nfc

[![pub](https://img.shields.io/pub/v/verifner_flutter_nfc?include_prereleases)](https://pub.dev/packages/verifner_flutter_nfc)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](./LICENSE)

**English** · [Français](./README.fr.md)

> **Alpha**, like [`verifner_flutter`](https://pub.dev/packages/verifner_flutter).

The NFC chip reader of the VerifNer Flutter SDK. Add it next to
`verifner_flutter` and the flow reads the chip of a passport, or of an ID
card with a chip, then sends the raw files (EF.SOD, EF.DG1, EF.DG2) with the
photos. The phone decides nothing: the VerifNer API checks the hashes, the
signature and who signed. The paper Nigerien CNI has no chip.

It is a separate package so that an app that never reads a chip carries no
NFC library, asks for no NFC permission and keeps iOS 13 as its minimum.

## Install

```sh
flutter pub add 'verifner_flutter:^0.1.0-alpha.3' 'verifner_flutter_nfc:^0.1.0-alpha.1'
```

Then the platform set-up, which an app library cannot do for the app:

- **Android** (API 24): two packaging lines in `android/app/build.gradle.kts`.
- **iOS** (15.0, iPhone 7 or later): `platform :ios, '15.0'` if the app is on
  CocoaPods, the "Near Field Communication Tag Reading" capability (a paid
  Apple Developer team) and two `Info.plist` keys.

Both are spelled out in
[doc/nfc.md](https://github.com/VerifNer/flutter-sdk/blob/main/doc/nfc.md).
Apps on the Swift Package Manager and apps on CocoaPods are both supported.

## Use

```dart
VerifNerFlow(
  sessionId: session.sessionId,
  clientToken: session.clientToken,
  apiUrl: 'https://api.verifner.com',
  nfc: NfcPolicy.optional, // read the chip when the phone can
  onComplete: (_) => context.go('/kyc/pending'),
)
```

`NfcPolicy.required` stops on phones without NFC; `NfcPolicy.off` never
reads. For your own screens, `ChipReader` (exported here and by
`verifner_flutter`) reads a chip with the MRZ key. See the
[example](./example/README.md).

## What it pulls in

| Platform | Library | Licence |
|---|---|---|
| Android | JMRTD 0.8.11, SCUBA 0.1.2 | LGPL-3.0, linked as a library: list it in the app's notices |
| Android | BouncyCastle 1.87 | MIT |
| iOS | NFCPassportReader 2.3 | MIT |
| iOS | OpenSSL (through NFCPassportReader) | Apache-2.0 |

Versions: this package and `verifner_flutter` are released together; take
the versions of the same changelog entry.
