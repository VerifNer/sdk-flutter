# Example: Nafa, a whole integration

A small fintech app, Nafa (fictional), that verifies its users with VerifNer,
and the server behind it. It shows the complete loop a Flutter team builds:

1. **Your server opens a session** with the secret key and gives the app the
   session id and its client token, never the key (`server/bin/server.dart`,
   `POST /api/session`). The user's id rides in `metadata`.
2. **The app shows `VerifNerFlow`** with that session, in the app's own
   colours (`appearance`, `lib/theme.dart`).
3. **VerifNer calls your webhook** with `verification.completed`. The server
   checks the `VerifNer-Signature` HMAC (`server/lib/signature.dart`), finds
   the user from `metadata`, and updates the account.
4. **The app follows the account live** and its badge turns to « Identité
   vérifiée », « En cours d'examen » or « Non confirmée ». The app never
   decides: it shows what the server holds.

A developer panel (« Mode test · Panneau développeur ») shows each step as it
happens (App → VerifNer → Webhook → Compte), the timeline, the last event
received, and lets you pick a **test scenario** for the next verification:
with a test key any photo will do and the verdict is set (`verified`,
`review`, `rejected`, `expired`, `face_mismatch`). Real photos are analysed
for real: use a specimen, never a real person's document.

```
example/
  lib/main.dart          the app: the account screen, the panel, the flow
  lib/theme.dart         Nafa's colours, and the flow's appearance
  lib/api.dart           calls to the demo server
  lib/server_state.dart  follows the account live (long polling)
  lib/home.dart          the account screen and its states
  lib/dev_panel.dart     the developer panel
  lib/ui.dart            text, buttons, badge, icons
  server/bin/server.dart the server: session, webhook, account (Dart, dart:io)
  server/lib/signature.dart  the webhook signature check, with its tests
  integration_test/      the native side's on-device tests
```

The app uses plain Flutter widgets, like the SDK: no Material.

## Run it

You need Flutter 3.27 or newer, a **test** key (console → Clés API; test keys
never store images and never draw on the wallet), and a phone with a camera.
Simulators and emulators have no usable camera for documents.

**1. The server**

```sh
cd example/server
dart pub get
VERIFNER_API_KEY=vn_test_… dart run bin/server.dart
```

It refuses a live key. `VERIFNER_API_URL` points it at another API
(default `https://api.verifner.com`), `PORT` at another port (default 3000).

**2. Webhooks to your machine.** In another terminal, the VerifNer CLI
forwards your test events to the server and signs them like real webhooks:

```sh
VERIFNER_API_KEY=vn_test_… npx @verifner/cli listen --forward localhost:3000/webhooks/verifner
```

It prints a signing secret: restart the server with it.

```sh
VERIFNER_API_KEY=vn_test_… VERIFNER_WEBHOOK_SECRET=whsec_… dart run bin/server.dart
```

With a public https address instead (a tunnel, a deployed copy), set
`PUBLIC_URL=https://…` and the server registers its own endpoint with
`POST /v1/webhooks` at start, keeping the secret in `server/.webhook.json`
(ignored by git, readable by you only). That is what your production server
does once. If no webhook arrives within 20 s, the server reads
`GET /v1/sessions/:id` instead, and says so in the panel.

**3. The app**

```sh
cd example
flutter run --dart-define=SERVER_URL=http://localhost:3000
```

`SERVER_URL` is the server's address as the phone sees it. On an Android
phone over USB or wireless debugging, `adb reverse tcp:3000 tcp:3000` and keep
`http://localhost:3000`; otherwise use your computer's address on the local
network. Plain `http://` is allowed in this example's debug builds only
(`android/app/src/debug/AndroidManifest.xml`); your app talks to its server
over https.

## The chip (NFC)

The panel's « Lecture de la puce (NFC) » sets the flow's `nfc` policy: off,
optional (the default here) or required. The reader is the
`verifner_flutter_nfc` package, which this example leaves out, so the step
only appears once you add it from this folder:

```sh
flutter pub add 'verifner_flutter_nfc:{"path":"../nfc"}'
```

plus the few steps of [doc/nfc.md](../doc/nfc.md) (two packaging lines on
Android; iOS 15 and the NFC capability, which needs a paid Apple Developer
team, on iOS). Leave that change out of your commits.

With a test key the chip is read and checked for real. On a local API that
does not have the issuing state's signers on file, `chip_authenticity` warns
that the root authority is unknown.

## From here to your app

- Add `verifner_flutter` to your app (see the main README), the camera usage
  description on iOS, and the INTERNET permission in your **main** Android
  manifest: Flutter's template grants it to debug builds only.
- The camera plugin also asks for `RECORD_AUDIO` and external storage, which
  the flow never uses. This example removes them
  (`android/app/src/main/AndroidManifest.xml`); do the same in yours.
- Keep the secret key and the decision on your server. The webhook is the
  source of truth; `GET /v1/sessions/:id` is the fallback.
- `appearance` takes your colours and fonts on every plan. The logo, texts
  and button shape are set in the console (Personnalisation, Entreprise
  plan) and arrive with the session.
- The panel shows the decision, never what was read on the document: keep
  personal data out of logs and screens that don't need it.

## On-device tests

The native side's tests run here too:

```sh
flutter test integration_test   # with a device, emulator or simulator attached
```

The photos they cut are synthetic (`../tool/make_crop_fixtures.py`).
