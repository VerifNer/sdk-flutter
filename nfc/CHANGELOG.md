# Changelog

All notable changes to this package are documented here. The format is
based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the
package follows [Semantic Versioning](https://semver.org/) (during the alpha,
any release may break).

## [Unreleased]

## [0.1.0-alpha.1]

The NFC chip reader of `verifner_flutter`, which until its 0.1.0-alpha.2
built it in when the app set `verifnerNfcEnabled=true` (Android) or
`$VerifNerNfcEnabled = true` (iOS Podfile). Needs `verifner_flutter`
0.1.0-alpha.3 or later.

### Added

- The reader, unchanged: on Android JMRTD 0.8.11, SCUBA 0.1.2 and Bouncy
  Castle 1.87 (PACE when the chip offers it, else BAC); on iOS
  NFCPassportReader 2.3 over CoreNFC.
- Swift Package Manager support on iOS, beside CocoaPods.

[Unreleased]: https://github.com/VerifNer/flutter-sdk/compare/verifner_flutter_nfc-v0.1.0-alpha.1...HEAD
[0.1.0-alpha.1]: https://github.com/VerifNer/flutter-sdk/releases/tag/verifner_flutter_nfc-v0.1.0-alpha.1
