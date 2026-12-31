# Integration guide

[← README](../README.md) · **English** · [Français](integration.fr.md)

From a test key to live verifications: your server opens a session, your app
shows the flow, your server reads the decision. Every option is in the
[reference](reference.md).

1. [Your server: open a session](#step-1-your-server-opens-a-session)
2. [Your app: install the SDK](#step-2-install-the-sdk)
3. [Your app: the camera permission](#step-3-the-camera-permission)
4. [Your app: show the flow](#step-4-show-the-flow)
5. [Your server: read the decision](#step-5-your-server-reads-the-decision)
6. [Test on a real phone](#step-6-test-on-a-real-phone)
7. [Go live](#step-7-go-live)

[Troubleshooting](#troubleshooting)

## Before you start

| You need | Notes |
|---|---|
| A VerifNer account and a **test key** (`vn_test_…`) | Console → Clés API. Test keys never store images and are never billed |
| A server you control | Any language. It holds the secret key and talks to the VerifNer API |
| A Flutter app, 3.27 or newer | Android and iOS |
| A real phone for testing | Emulators and simulators have no usable camera for documents |

Supported versions: [requirements](../README.md#requirements).

## Step 1: your server opens a session

Add one route to your server. It is called by your app when a customer starts
a verification.

```js
// POST /kyc/session  → { sessionId, clientToken }
app.post('/kyc/session', async (req, res) => {
  const r = await fetch('https://api.verifner.com/v1/sessions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${process.env.VERIFNER_API_KEY}`, // vn_test_… or vn_live_…
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      reference: req.user.id, // your own id for this customer, returned to you as is
      // document_type: 'cni' | 'passport'  (optional: otherwise the person chooses)
    }),
  });
  if (!r.ok) return res.status(502).json({ error: 'could not open a session' });
  const s = await r.json();
  // Keep s.id with the customer: it is how you find the verdict later.
  await db.kyc.insert({ userId: req.user.id, sessionId: s.id, status: 'pending' });
  res.json({ sessionId: s.id, clientToken: s.client_token });
});
```

- Protect this route like any other in your app (the customer is signed in).
- A session lasts **15 minutes** and accepts **one** successful upload. Open a
  new one for each attempt; never store or reuse a `client_token`.
- Send **only** `id` and `client_token` to the app. The key itself never
  leaves the server.

The example's server ([`example/server`](../example/README.md)) does the
same in Dart.

## Step 2: install the SDK

```sh
flutter pub add 'verifner_flutter:^0.1.0-alpha.2'
```

It brings the official [`camera`](https://pub.dev/packages/camera) plugin
and `http`. Nothing else to add: the icons, flags and face detector are drawn
or shipped by the package itself.

## Step 3: the camera permission

**iOS.** In `ios/Runner/Info.plist`, the sentence iOS shows the first time
the flow opens the camera:

```xml
<key>NSCameraUsageDescription</key>
<string>Nous utilisons la caméra pour photographier votre pièce d'identité et prendre un selfie.</string>
```

Without it iOS closes the app when the camera opens.

**Android.** The camera plugin declares the `CAMERA` permission for you. In
`android/app/build.gradle` (or `.kts`), Android 7.0 or newer:

```kotlin
defaultConfig {
    minSdk = 24
}
```

In `android/app/src/main/AndroidManifest.xml`, two things. Flutter's
template grants the network to debug builds only: a release build needs
`INTERNET` to reach the API. And the camera plugin also declares the
microphone and, up to Android 9, the shared storage, which the flow never
uses: remove them, so your app does not ask for more than it needs.

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" tools:node="remove" />
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" tools:node="remove" />
    <!-- Android adds it back on its own once WRITE is gone. -->
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" tools:node="remove" />
    …
```

The SDK asks the person for the permission itself, the first time the camera
opens. A refusal shows a screen with a button to the phone's settings.

## Step 4: show the flow

One screen: ask your server for a session, then show `VerifNerFlow` with
it. Copy it and replace the URL with your own route, and the navigation with
your router's.

```dart
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:verifner_flutter/verifner_flutter.dart';

class KycScreen extends StatefulWidget {
  const KycScreen({super.key});

  @override
  State<KycScreen> createState() => _KycScreenState();
}

class _KycScreenState extends State<KycScreen> {
  ({String id, String token})? _session;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _open();
  }

  // 1. Ask YOUR server for a session (step 1).
  Future<void> _open() async {
    try {
      final r = await http.post(Uri.parse('https://your.server/kyc/session'),
          headers: {'authorization': 'Bearer $yourOwnUserToken'});
      final j = jsonDecode(r.body) as Map<String, dynamic>;
      setState(() => _session =
          (id: j['sessionId'] as String, token: j['clientToken'] as String));
    } catch (_) {
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _session;
    if (_failed) {
      return const Center(child: Text('Impossible de démarrer la vérification.'));
    }
    if (s == null) return const Center(child: CircularProgressIndicator());

    // 2. Hand it to the flow. The SDK does the rest.
    return VerifNerFlow(
      key: ValueKey(s.id), // a new session is a new flow
      sessionId: s.id,
      clientToken: s.token,
      apiUrl: 'https://api.verifner.com',
      lang: Lang.fr,
      // The photos are in. Show a waiting screen; your server has the verdict.
      onComplete: (_) => Navigator.of(context).pushReplacementNamed('/kyc/pending'),
      // The person leaves (close button, back on the first screen).
      onExit: () => Navigator.of(context).pop(),
      // An error was shown to the person: for your logs.
      onError: (e) => debugPrint('kyc ${e.code}'),
    );
  }
}
```

Three things to get right:

- **Give the flow the whole screen.** Push it as its own route, without an
  app bar, and not inside a scroll view. It paints its own background and
  keeps clear of the status and navigation bars itself.
- **The back gesture is the flow's.** It walks back through the screens, and
  on the first one calls `onExit`, as does that screen's close button (top
  left, where later screens have back). Without `onExit` there is no close
  button and the route pops as usual.
- **`onComplete` means "photos received", not "verified".** By default the
  person sees « Vérification envoyée ». Move them to a waiting screen and let
  your server tell the app the outcome. The result is null when the photos
  went through but the answer was lost on the network; don't rely on it.

[`example/`](../example/README.md) is a whole app built this way: an account
screen whose badge follows the server, the flow in the app's colours, and a
server that opens sessions, checks the webhook's signature and updates the
account, with a developer panel showing each step.

## Step 5: your server reads the decision

The verdict arrives on your server, in one of two ways. Use the webhook in
production; reading the session is fine while you build.

**A. Webhook (recommended).** Add an endpoint in the console (Webhooks). At
each verdict VerifNer sends a signed `POST`:

```js
app.post('/webhooks/verifner', express.raw({ type: 'application/json' }), async (req, res) => {
  // Verify the VerifNer-Signature header first: see the webhook guide below.
  const event = JSON.parse(req.body);
  if (event.type === 'verification.completed') {
    const v = event.data; // { id, verdict, final_verdict, score, document_type, ... }
    await onVerdict(v.final_verdict ?? v.verdict, v);
  }
  res.sendStatus(200);
});
```

Check the signature before trusting the body:
[webhook guide](https://docs.verifner.com/guides/webhooks). The example's
server does it in Dart (`example/server/lib/signature.dart`).

**B. Read the session.** With the session `id` you kept in step 1:

```js
const r = await fetch(`https://api.verifner.com/v1/sessions/${sessionId}`, {
  headers: { Authorization: `Bearer ${process.env.VERIFNER_API_KEY}` },
});
const s = await r.json();
// s.status: 'pending' | 'completed' | 'expired'
// s.result: null until completed, then { verdict, final_verdict, score, document_type }
```

**What to do with the verdict:**

| `verdict` | Meaning | What you do |
|---|---|---|
| `verified` | Every check passed (score 0.90 or more) | Accept the customer |
| `review` | A doubt (score 0.60 to 0.89) | A person on your team looks at it in the console (Sessions). Their decision arrives as `final_verdict`, in a second webhook |
| `rejected` | A check failed (score under 0.60) | Refuse, or let the customer try again with a new session |

When `final_verdict` is set, it replaces `verdict`.

## Step 6: test on a real phone

Use your **test key**. Nothing is stored or billed.

1. Start your server with `VERIFNER_API_KEY=vn_test_…`.
2. Run the app on a physical phone (`flutter run`) and open your KYC screen.
   The welcome screen shows a « MODE TEST » badge.
3. Go through the flow: document, selfie, sending.
4. Check that your server received the verdict (step 5), and that the session
   appears in the console under Sessions, in test mode.

Check these before you call it done:

- [ ] On Android and on iOS, nothing sits under the status bar or the
      navigation bar, and « Sécurisé par VerifNer » shows under the button.
- [ ] After each document photo, the review picture shows the document
      filling the frame.
- [ ] The selfie is accepted and the flow reaches « Vérification envoyée ».
- [ ] Refusing the camera permission shows a screen with a button to the
      phone's settings.
- [ ] Turning the network off during sending shows a retry, and the retry
      works.
- [ ] A session left open for 15 minutes shows « Session expirée », and a new
      session works.
- [ ] Your server decides from the webhook or the session, never from
      `onComplete`.

## Step 7: go live

1. In the console, accept the terms to open live mode (owner or admin), and
   make sure the prepaid wallet has a balance if your plan needs one.
2. Create a **live key** (`vn_live_…`) and put it on your server in place of
   the test key. Nothing changes in the app.
3. Point your production webhook endpoint at your production server.
4. Run one real verification end to end before opening it to customers.

In live mode a verification with an empty wallet is refused before any work
(`insufficient_balance`); the person sees « Service momentanément
indisponible ».

## Troubleshooting

| What you see | Cause | Fix |
|---|---|---|
| The Android build fails: `minSdkVersion … cannot be smaller than version 24` | The app's `minSdk` is below the SDK's | `minSdk = 24` (step 3) |
| « Pas de connexion » in a release build only (Android) | `INTERNET` missing from the main manifest: Flutter's template grants it to debug builds only | Step 3 |
| The app closes when the camera opens (iOS) | `NSCameraUsageDescription` missing from `Info.plist` | Step 3, then rebuild |
| « Caméra inaccessible » straight away | The permission was refused, or the app runs on an emulator without a camera | The screen's button opens the settings; test on a real phone |
| « Session expirée » on the first screen | The session is older than 15 minutes, or was already used | Open a new session for each attempt (step 1); never reuse one |
| `session_invalid` in `onError` | Wrong `sessionId` / `clientToken`, or `apiUrl` points at another environment than the key | Send the app exactly what `POST /v1/sessions` returned, and use the same API in both places |
| `insecure_api_url` in `onError` | A release build was given an `http://` `apiUrl`; nothing was sent | Use `https://api.verifner.com`. `http://` works in debug builds only, for a local API |
| « Pas de connexion » although the phone is online | The app cannot reach `apiUrl` (a local address the phone cannot see) | For a local API on an Android phone, `adb reverse tcp:3000 tcp:3000` |
| The verdict never reaches your server | No webhook endpoint for that mode, or it answers an error | Console → Webhooks: check the endpoint and its delivery log. Test and live endpoints are separate |
| « Service momentanément indisponible » | Live key and empty wallet (`insufficient_balance`) | Top up in the console (Portefeuille) |

Still stuck: the console's Journaux page lists every call your key and
sessions made, with its error code.
