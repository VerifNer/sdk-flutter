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
  `src/native/` the channels to the native side, `src/nfc/` the chip reader,
  and `src/ui/` the screens (plain `widgets.dart`, never Material or
  Cupertino) with `VerifNerFlow` in `verifner_flow.dart`.
- The native side in `android/` (Kotlin) and `ios/verifner_flutter/`
  (Swift, a Swift package whose sources the podspec builds too): the photo
  crop and encoder and the system links (the app's settings, the NFC
  settings, an https link).
- `nfc/`, the `verifner_flutter_nfc` package: the NFC chip reader, the same
  code as the React Native SDK's, answering the channels of
  `lib/src/nfc/chip_reader.dart`. Released with its own tag (see
  Releasing).
- The documentation in `doc/`, in English and French (`*.fr.md`): change
  both together. `doc/security/masvs.md` is written from the code; a change
  to storage, logging, network or permissions updates it.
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

## Releasing

Maintainers only. A version is a tag; CI does the rest.

1. In a pull request, set the version in `pubspec.yaml` and
   `lib/src/version.dart`, and turn `## [Unreleased]` in `CHANGELOG.md` into
   `## [x.y.z] - YYYY-MM-DD` (with its link at the bottom). Before a release,
   run the native tests and the example's flow on a physical Android phone
   and an iPhone.
2. Once it is merged, tag the merge commit and push the tag:
   `git tag vX.Y.Z && git push origin vX.Y.Z`.
3. `.github/workflows/release.yml` runs the checks again, creates the GitHub
   Release from the changelog (a prerelease for `-alpha.N` and the like),
   and publishes to pub.dev through GitHub's OpenID Connect: no token is
   stored anywhere.

`verifner_flutter_nfc` (`nfc/`) is released the same way, right after the
`verifner_flutter` release it goes with: its version in `nfc/pubspec.yaml`,
`nfc/lib/verifner_flutter_nfc.dart` and the podspec, a section in
`nfc/CHANGELOG.md`, then the tag `verifner_flutter_nfc-vX.Y.Z`, which
`.github/workflows/release-nfc.yml` checks, releases and publishes. Raise its
`verifner_flutter` constraint when the channels between the two change.
Pub reads ignore files from the top of the repository, and the top
`.pubignore` leaves `nfc/` out of `verifner_flutter`: to publish
`verifner_flutter_nfc` by hand (its first version), drop that line and its
`pubspec_overrides.yaml` first, once the `verifner_flutter` it needs is on
pub.dev, then put them back:

```sh
sed -i '' '/^\/nfc\/$/d' .pubignore && rm nfc/pubspec_overrides.yaml
(cd nfc && flutter pub publish)
git checkout -- .pubignore nfc/pubspec_overrides.yaml
```

The first version of the package was published by hand
(`flutter pub publish`), since pub.dev turns on automated publishing only
for a package that exists. The repository variable `PUB_DEV_PUBLISHING`
turns the publishing job on, and the `pub.dev` environment can require a
maintainer's approval for each release.
