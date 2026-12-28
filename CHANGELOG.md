# Changelog

All notable changes to this package are documented here. The format is
based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the
package follows [Semantic Versioning](https://semver.org/) (during the alpha,
any release may break).

## [Unreleased]

## [0.1.0-alpha.1]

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

[Unreleased]: https://github.com/VerifNer/sdk-flutter/compare/v0.1.0-alpha.1...HEAD
[0.1.0-alpha.1]: https://github.com/VerifNer/sdk-flutter/releases/tag/v0.1.0-alpha.1
