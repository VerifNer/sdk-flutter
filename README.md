# verifner_flutter

[![pub](https://img.shields.io/pub/v/verifner_flutter?include_prereleases)](https://pub.dev/packages/verifner_flutter)
[![CI](https://github.com/VerifNer/flutter-sdk/actions/workflows/ci.yml/badge.svg)](https://github.com/VerifNer/flutter-sdk/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/license-MIT-blue)](./LICENSE)

**English** · [Français](./README.fr.md)

> **Alpha.** The API may change before 0.1.0: read the
> [changelog](./CHANGELOG.md) before upgrading, and see
> [what the alpha does not do yet](#what-the-alpha-does-not-do-yet).

Guided identity capture for the VerifNer verification API in a Flutter app:
document front (and back for an identity card), selfie with a head-turn
check, live quality hints, compression for slow networks, and the upload, with a
short-lived client token. The Flutter counterpart of the
[React Native SDK](https://github.com/VerifNer/react-native-sdk) and
[`@verifner/web`](https://docs.verifner.com/guides/web-sdk): same session
flow, same screens, same French and English copy.

## How it works

Three parties, and one rule: **the secret key stays on your server**.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="doc/assets/how-it-works-dark.svg">
  <img src="doc/assets/how-it-works.svg" width="640" alt="Your app asks your server for a session; your server opens it with its secret key and gives the app a session id and client token; the app sends the photos, selfie and chip to VerifNer with that token; VerifNer sends the verdict to your server by webhook.">
</picture>

1. Your **server** opens a session with your secret key and gets a session
   `id` and a `client_token`.
2. Your **app** gives those two values to `VerifNerFlow`. The SDK guides the
   person (document, selfie), checks the photos, and uploads them.
3. VerifNer answers with a verdict: `verified`, `review` or `rejected`.
4. Your **server** reads that verdict from the webhook or from
   `GET /v1/sessions/:id`, and decides what happens to the customer.

> **Never decide from the app.** What the app receives is for display only: a
> modified app can show anything. The decision is the one your server reads.

## Requirements

| | Supported | Tested |
|---|---|---|
| Flutter | 3.27 or newer (Dart 3.6) | 3.27 and the latest stable, in CI |
| Android | 7.0 (API 24) or newer | Emulator; phones before 0.1.0 |
| iOS | 13.0 or newer; 15.0 with the NFC reader; CocoaPods or the Swift Package Manager | Builds; not yet run on an iPhone |
| `camera` plugin | 0.11.1 to 0.12 (installed with the SDK) | 0.12 |

No Material or Cupertino dependency: the screens are plain Flutter widgets,
so they fit any app.

## Quick start

**1. Install**

```sh
flutter pub add 'verifner_flutter:^0.1.0-alpha.3'
```

Add the camera permission text on iOS (`ios/Runner/Info.plist`):

```xml
<key>NSCameraUsageDescription</key>
<string>The camera photographs your identity document and your face.</string>
```

and make sure Android's `minSdk` is at least 24. Details:
[step 3](doc/integration.md#step-3-the-camera-permission).

**2. Your server opens a session** with your secret key, and gives the app
only its `id` and `client_token`:

```js
app.post('/kyc/session', async (req, res) => {
  const r = await fetch('https://api.verifner.com/v1/sessions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${process.env.VERIFNER_API_KEY}`, // vn_test_… or vn_live_…
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ reference: req.user.id }),
  });
  const s = await r.json(); // keep s.id with the customer
  res.json({ sessionId: s.id, clientToken: s.client_token });
});
```

**3. Your app shows the flow:**

```dart
import 'package:verifner_flutter/verifner_flutter.dart';

VerifNerFlow(
  sessionId: session.sessionId,
  clientToken: session.clientToken,
  apiUrl: 'https://api.verifner.com',
  lang: Lang.fr,
  onComplete: (_) => context.go('/kyc/pending'), // photos received, not "verified"
  onExit: () => Navigator.of(context).pop(),
)
```

**4. Your server reads the verdict** from the
[webhook](https://docs.verifner.com/guides/webhooks) (or
`GET /v1/sessions/:id`): `verified`, `review` (a person on your team decides,
and `final_verdict` follows) or `rejected`.

The [integration guide](doc/integration.md) walks through each step with
complete code, then testing on a real phone and going live.
[`example/`](example/README.md) is a whole app and server built this way.

## Documentation

- [Integration guide](doc/integration.md): server, app, verdict, testing,
  going live, troubleshooting
- [Reference](doc/reference.md): [parameters](doc/reference.md#parameters),
  [colours and fonts](doc/reference.md#your-colours-and-fonts),
  [errors](doc/reference.md#errors-shown-in-the-app),
  [headless use](doc/reference.md#headless-use)
- [NFC chip reading](doc/nfc.md) (optional: the `verifner_flutter_nfc` package)
- [Security assessment](doc/security/masvs.md) (OWASP MASVS, MAS-L1)
- [Changelog](./CHANGELOG.md)

## Data and privacy

The photos, the selfie (with its liveness frames) and, with NFC, the chip's
files go only to `apiUrl`, with the session's client token. The SDK sends no
analytics, no crash reports and no device identifiers. Every photo it writes
stays in the app's private cache and is deleted as soon as the flow is done
with it. Details: [Data and privacy](doc/reference.md#data-and-privacy).
What VerifNer keeps, and for how long:
[data retention](https://docs.verifner.com/reference/data-retention).

## What the alpha does not do yet

- **Not yet validated on a range of devices**, and not yet run on an
  iPhone: please report a device where the cropped photo is off.
- **Photos are 1080p**, not the sensor's full resolution: the camera plugin
  uses one resolution for the preview, the live checks and the photo. That
  is enough for the API's checks.
- **No console preview mode.**

## Contributing

See [CONTRIBUTING.md](./CONTRIBUTING.md) for the development workflow and
[CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md) for how we work together. Report
security issues privately, as described in [SECURITY.md](./SECURITY.md).
Never put a key, a client token, an identifier or a real identity document in
an issue or a pull request.

```sh
flutter pub get
dart format --set-exit-if-changed .
flutter analyze
flutter test
```

## Licence

MIT. The package bundles the [Figtree](https://github.com/erikdkennedy/figtree)
font (`assets/fonts`, SIL Open Font License 1.1, licence in
`assets/fonts/OFL.txt`) and pico's face cascade (`assets/facefinder`, MIT,
licence in `assets/facefinder.LICENSE`).
