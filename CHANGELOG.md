# Changelog

All notable changes to this package are documented here. The format is
based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the
package follows [Semantic Versioning](https://semver.org/) (during the alpha,
any release may break).

## [Unreleased]

## [0.1.0-alpha.3] - 2026-12-31

### Changed

- **The NFC chip reader is now its own package, `verifner_flutter_nfc`.**
  Apps that read chips add it (`flutter pub add verifner_flutter_nfc`) and
  remove `verifnerNfcEnabled=true` from `android/gradle.properties` and
  `$VerifNerNfcEnabled = true` from `ios/Podfile`, which no longer do
  anything; the platform set-up of `doc/nfc.md` (packaging lines, iOS 15,
  capability, `Info.plist`) stays. Without the package, `ChipReader` answers
  unavailable as it did with the reader off. The Dart API does not change.

### Added

- Swift Package Manager support on iOS, beside CocoaPods: apps that have
  turned it on build the plugin through `ios/verifner_flutter/Package.swift`.
  The iOS sources moved there; the podspec builds the same files.

## [0.1.0-alpha.2] - 2026-12-31

### Added

- A close button on the first screen, top left where later screens have
  back, when the app gives `onExit`: until now only Android's back left the
  welcome screen, and on iOS nothing did.
- Figtree, bundled with the package (SIL Open Font License 1.1, licence in
  `assets/fonts/OFL.txt`), is the flow's font when the app gives no
  `appearance.fontFamily`; until now it was the system's. The app's font
  still wins.
- Without branding, the welcome screen shows an illustration (a card and a
  face in the capture frame) where the VerifNer mark was. A branding logo,
  or the initial of the branding's public name, keeps its place; the mark
  stays in « Sécurisé par VerifNer ».

### Changed

- Lighter text, in the app's font too: titles and buttons are drawn at 500
  (were 700), everything else at 400 (was up to 600). An app font needs only
  its 400 and 500 files.
- The repository is now `VerifNer/flutter-sdk` (it was `VerifNer/sdk-flutter`;
  GitHub redirects the old address).
- The Android chip reader moves to JMRTD 0.8.11, SCUBA 0.1.2 and Bouncy
  Castle 1.87, which move together. **Apps with NFC on add one line** to the
  `packaging` block of `android/app/build.gradle.kts`: `resources.pickFirsts
  += "META-INF/LICENSE.md"` (see `doc/nfc.md`). Without it the build stops
  on « 2 files found with path 'META-INF/LICENSE.md' ».

## [0.1.0-alpha.1] - 2026-12-28

A rewrite on the principles of the React Native SDK: the app holds a session
id and a one-time client token, never a secret key.

### Added

- `VerifNerClient`, the headless client of a session's three routes
  (`session`, `precheck`, `verify`) and the chip key (`mrzKey`). Uploads
  retry on 5xx and dropped connections, wait out a busy service (503) for
  about 30 s, give up on a stalled upload but never on a slow one that keeps
  moving, and can be aborted. A release build talks to the API over HTTPS
  only.
- The liveness challenge's pacing (`pickChallenge`, `Burst`, `asSeen`), the
  chip access key (`MrzKey.fromMrz`) and `ChipData`.
- The logic behind the screens, ported from the React Native SDK with its
  tests: the photo quality checks (sharpness, glare, light, steadiness), read
  straight from the camera's luma plane; the guide frames and crop geometry;
  the order of the screens; what each error tells the person; the colours,
  with the console's branding and the app's own; the issuing countries and
  their search; and the face checks on the selfie (pico's face finder, which
  ships in the package: no download). The copy, in French and English, is the
  React Native SDK's.
- The native side, for Android and iOS: a camera shot is cut to its guide as
  displayed (EXIF orientation applied), scaled to 1600 px and re-encoded down
  to about 300 KB, decoding only what the output needs. Files go to the
  app's private cache, are deleted once sent, and what an earlier run left
  is cleared at start. The live checks read the camera's frames as they
  stream, upright whatever the sensor's orientation; liveness frames are
  encoded in memory and never written to disk. Uses the official `camera`
  plugin (from 0.11.1, so Flutter 3.27 still works).
- The NFC chip reader (`ChipReader`): passports and ID cards with a chip,
  opened with PACE or BAC, EF.SOD, EF.DG1 and the portrait read untouched
  for the API to authenticate. The React Native SDK's native code. Off by
  default: an app turns it on with `verifnerNfcEnabled=true` (Android) and
  `$VerifNerNfcEnabled = true` (iOS Podfile); without it the app carries no
  reader, no extra dependency, no NFC permission, and keeps its iOS minimum.
  See [doc/nfc.md](doc/nfc.md).
- `VerifNerFlow`, the guided flow as one widget, the counterpart of the
  React Native SDK's `<VerifNerFlow>`: welcome and consent, the issuing
  country and the document, how to prepare it, the camera with its guide and
  live hints, a check of each photo (`precheck`), the back of a card, the
  chip (`nfc`, off by default), the selfie with its head-turn challenge
  (`liveness`), then sending and the result (`showVerdict`, off by default).
  The console's branding, the app's colours and fonts (`appearance`), light
  and dark, French and English, the back gesture, and `onComplete`,
  `onError`, `onStep` and `onExit`. Plain widgets: no Material dependency.
  The gallery is the app's choice (`pickImage`); the package adds no picker.
- The camera opens at 1080p (`ResolutionPreset.veryHigh`), which both the
  live checks and the photo use, and is released while the app is in the
  background.
- A little native code to open the app's settings (after the camera was
  refused), the NFC settings, and an https link (the privacy policy).
- Documentation in English and French: the README, an integration guide
  from the first session to going live, the reference of every parameter
  and error, and an OWASP MASVS (MAS-L1) self-assessment.
- `example/`: Nafa, a fictional fintech app with its Dart server, the whole
  loop: the server opens the session, the app shows the flow in its own
  colours, the signed webhook updates the account, and a developer panel
  shows each step.

[Unreleased]: https://github.com/VerifNer/flutter-sdk/compare/v0.1.0-alpha.3...HEAD
[0.1.0-alpha.3]: https://github.com/VerifNer/flutter-sdk/compare/v0.1.0-alpha.2...v0.1.0-alpha.3
[0.1.0-alpha.2]: https://github.com/VerifNer/flutter-sdk/compare/v0.1.0-alpha.1...v0.1.0-alpha.2
[0.1.0-alpha.1]: https://github.com/VerifNer/flutter-sdk/releases/tag/v0.1.0-alpha.1
