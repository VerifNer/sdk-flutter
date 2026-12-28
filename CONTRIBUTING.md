# Contributing

Thank you for helping. Please read the [code of conduct](./CODE_OF_CONDUCT.md)
first; it applies to every interaction with the project.

## Protect private information

Treat this repository as public. Do not include customer, prospect,
organization, or contact names; email addresses; account, session,
verification or key identifiers; client tokens or API keys; private support
details; private tracker keys; or links to private repositories and internal
tools in issues, pull requests, comments, commits, screenshots, logs, fixtures,
or release notes. Never attach a photo of a real identity document or a real
face, or data read from one: use a synthetic image or the ICAO specimen.
Describe a report anonymously; if a maintainer needs more, they will ask for
it by e-mail.

Security issues follow [SECURITY.md](./SECURITY.md), never a public issue.

## Development workflow

This is a single Flutter package:

- The library in `lib/`: `verifner_flutter.dart` is the public API;
  `src/api/` holds the client-token calls, `src/core/` the pure logic
  (retries, the liveness challenge, quality checks, guides, the order of the
  screens, errors, colours, countries, the face finder), `src/l10n/` the
  copy, `src/camera/` the camera frames and the uploads made from them,
  `src/native/` the channel to the native side, `src/nfc/` the chip types.
- The native side in `android/` (Kotlin) and `ios/` (Swift): only the photo
  crop and encoder, the same code as the React Native SDK's.
- Tests in `test/`, one file per module. The native side's own tests run on a
  device, emulator or simulator, from the example app:
  `cd example && flutter test integration_test`. Their photos are synthetic
  (`tool/make_crop_fixtures.py`).
- Generated, never edited by hand: `lib/src/l10n/copy.dart`,
  `lib/src/core/country_data.dart` and `assets/facefinder` (pico's face
  cascade, MIT, with its licence in `assets/facefinder.LICENSE`). They come
  from the React Native SDK: run
  `node tool/sync_from_react_native.mjs <path to react-native-sdk>`, then
  `dart format lib`.

Only what `lib/verifner_flutter.dart` exports is public; everything else may
change in any release. Adding an export is a promise to keep it: discuss it
first.

You need the Flutter SDK (stable channel; the lowest supported version is in
`pubspec.yaml`, and CI runs both). Then:

```sh
flutter pub get
dart format .            # formatting
flutter analyze          # lints and types
flutter test             # unit tests
cd example && flutter test integration_test   # native side, on a device
```

Remember to add tests for your change if possible. Changes that touch the
camera or image processing must be tried on a physical Android and iOS
device: emulators do not exercise the crop or the quality checks.

### Staying in step with the React Native SDK

The React Native SDK is the reference for behaviour: the client's retries and
timeouts, the quality thresholds, the copy (French is the master) and the
order of the screens. Its tests are ported here under the same names, so a
behaviour one SDK has is one the other has. When you change one of them, say
in the pull request whether the React Native SDK needs the same change.

### Commit messages

A short first line saying what changes, in plain words, then the why when it
is not obvious.

### Sending a pull request

- Keep it small and focused on one change.
- Make sure formatting, analysis and tests pass.
- Update the README and the `## [Unreleased]` section of `CHANGELOG.md` when
  the change is visible to integrators.
- Follow the pull request template.
- For a change to the public API or a new dependency, open an issue first.
