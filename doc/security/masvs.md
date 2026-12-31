# OWASP MASVS self-assessment

How `verifner_flutter` stands against the
[OWASP Mobile Application Security Verification Standard](https://mas.owasp.org/MASVS/)
(MASVS 2.1), at the **MAS-L1** testing profile. MAS-L1 is the baseline that
every app handling sensitive data should meet.

This is a self-assessment, written from the source code. It is not a
certification, and no third party has audited it. It covers the SDK only:
it does not cover the app that embeds it or the VerifNer API. An app passes
MASVS as a whole, so each control below says what the SDK does and what
remains for the integrating app.

Assessed version: 0.1.0-alpha.1.

## Summary

| Group      | MAS-L1 status for the SDK                          | Left to the integrating app                                         |
| ---------- | -------------------------------------------------- | ------------------------------------------------------------------- |
| STORAGE    | Met                                                | Keep its own backups free of identity data                          |
| CRYPTO     | Met: the SDK does no cryptography of its own       | Nothing                                                             |
| AUTH       | Met                                                | Keep the secret key on its server                                   |
| NETWORK    | Met (HTTPS only in release builds)                 | Do not allow cleartext traffic in release builds                    |
| PLATFORM   | Met                                                | Nothing                                                             |
| CODE       | Met                                                | Keep the SDK and its dependencies up to date                        |
| RESILIENCE | Out of the L1 profile, and out of the SDK's design | Nothing for L1                                                      |
| PRIVACY    | Met                                                | Remove the camera plugin's unused permissions; tell the person why they are verified |

## MASVS-STORAGE

**STORAGE-1: the app securely stores sensitive data.**

The SDK stores nothing durable. It uses no shared preferences, keychain or
database, and it saves no data between sessions.

Photos are the only files it handles: the document shots, the selfie, and
the cropped uploads with their smaller copies for the photo check.

- **Where they live:**
  - **Camera shots:** the official `camera` plugin writes each shot to the
    app's private cache: `cacheDir` on Android, the temporary directory on
    iOS.
  - **Cropped copies:** the SDK's own native code (`VerifNerImage`) writes
    them to `cacheDir/verifner` on Android and to `tmp/verifner` on iOS: the
    internal cache, never external or shared storage, on every Android
    version.
  - **Never on disk:** the camera's live preview frames, read for the
    quality hints and the face checks, and the liveness frames, encoded in
    memory and sent as text.
- **Who can read them:** other apps cannot read these private locations.
- **Backups:** Android Auto Backup leaves out cache directories, and iOS
  leaves the temporary directory out of iCloud and device backups.
- **Deletion:** the flow deletes each file itself, as soon as it is done
  with it (`lib/src/core/scratch.dart`, `lib/src/camera/process.dart`): the
  camera's shot once cropped, a refused photo at once, the photo check's copy
  once answered, the uploads after sending, and everything when the flow
  closes. The SDK's native side also empties its own folder each time the app
  starts. A photo picked from the gallery (`pickImage`) belongs to the app
  and is never deleted; the flow works on a copy.

Other data stays in memory only and is dropped when the flow closes:

- the session id and client token;
- the MRZ key read for the chip;
- the chip's files;
- the result shown to the person.

**STORAGE-2: the app prevents leakage of sensitive data.**

- **Logs:** the SDK writes nothing to the log, in Dart or in its native
  code. It never logs a token, an image, an MRZ or a field read from a
  document, and `toString()` of a key or of chip data shows no values. What
  the chip libraries it calls log (JMRTD on Android, NFCPassportReader on
  iOS) has not been checked yet; see the open items.
- **Clipboard and screenshots:** nothing is copied to the clipboard. The SDK
  does not block screenshots; that is the app's choice (`FLAG_SECURE` on
  Android).
- **Errors:** the errors passed to `onError` carry a code and a message,
  never personal data.

## MASVS-CRYPTO

**CRYPTO-1 and CRYPTO-2: strong cryptography and key management.**

The SDK implements no cryptography and holds no long-lived key.

- **Transport:** TLS comes from Dart's HTTP client and the system's trusted
  certificates.
- **Chip access:** reading the chip uses ICAO 9303 access control (PACE,
  then BAC). It is implemented by JMRTD and Bouncy Castle on Android and by
  NFCPassportReader on iOS. The key is derived from the MRZ for the duration
  of one read.
- **No decision on the phone:** the phone does not verify the chip's
  signatures. It sends the raw files to the API, which does passive
  authentication on the server ([doc/nfc.md](../nfc.md)).

## MASVS-AUTH

**AUTH-1: secure authentication and authorization.**

- **The secret key never reaches the app.** The integrator's server opens
  the session with its secret key. The SDK only ever receives a session id
  and a client token. No parameter of the SDK accepts a secret key.
- **The client token is narrow:** it is valid only for its own session's
  routes, for 15 minutes, and the session closes once a verification is
  accepted.
- **The verdict is not decided in the app.** The result the app shows is for
  display only. The integrator decides from the webhook or from
  `GET /v1/sessions/:id` on its server, so a modified app cannot approve
  itself.

AUTH-2 (local authentication) and AUTH-3 (step-up authentication) do not
apply: the SDK has no local sign-in, and AUTH-3 is outside MAS-L1.

## MASVS-NETWORK

**NETWORK-1: the app secures all network traffic.**

- **HTTPS only:** a release build sends nothing to an `apiUrl` that does not
  start with `https://`. Every call fails with `insecure_api_url` before any
  photo or token is sent (`insecureApiUrl` in `lib/src/api/client.dart`).
  Debug builds also accept `http://`, for a local API.
- **Few destinations:** API calls go only to `apiUrl`. The country picker's
  flag images load over HTTPS from cdn.verifner.com unless the `flags`
  parameter points elsewhere, and `faceModel` downloads nothing unless the
  app gives it a URL. There are no analytics, no crash reporting and no
  other endpoints.

**NETWORK-2 (certificate pinning) is outside MAS-L1.** The SDK does not pin
certificates: pinning in a library breaks every app that embeds it whenever
the API's certificate rotates.

## MASVS-PLATFORM

**PLATFORM-1: secure use of IPC mechanisms.**

- **No IPC surface:** the SDK registers no activity, service, broadcast
  receiver, content provider or deep link. Its Android manifest is empty,
  except for the NFC permission when the app turns the chip reader on.
- **Links opened** (`VerifNerSystem`, on Android and iOS):
  - the app's settings, after the camera was refused;
  - the NFC settings (Android);
  - the organisation's privacy policy, from the session's branding, which is
    opened only when it is an `https://` link. The native side refuses any
    other scheme too.

**PLATFORM-2: secure use of WebViews.** The SDK uses no WebView.

**PLATFORM-3: secure use of the user interface.** Nothing sensitive is
shown beyond what the person is photographing. The result screen never
shows the reasons for a verdict.

## MASVS-CODE

**CODE-1: up-to-date platform.** Flutter 3.27 or newer; Android 7.0 (API 24)
or newer; iOS 13.0 or newer, 15.0 with the NFC reader (`verifner_flutter_nfc`).

**CODE-2 (forced updates) is outside MAS-L1.** It belongs to the app in any
case.

**CODE-3: no components with known vulnerabilities.**

- **Dependencies:** `camera`, `http`, `http_parser` and `meta`, all
  published by the Dart and Flutter teams. With `verifner_flutter_nfc`,
  JMRTD, SCUBA and Bouncy Castle on Android and NFCPassportReader on iOS.
- **Checks:** Dependabot watches the pub packages, the Gradle dependencies
  and the GitHub Actions, and CI runs on every change, on the oldest and the
  newest supported Flutter.
- **Releases:** packages are published from CI to pub.dev through GitHub's
  OpenID Connect (no stored token), after formatting, analysis and tests.

**CODE-4: untrusted input is validated.** Everything the API returns is
read defensively:

- unknown fields are ignored and unknown error codes fall back to a generic
  error;
- a branding colour that is not a `#RRGGBB` value is ignored;
- the privacy link must be `https://`;
- SVG flags are read by the package's own small reader, which draws paths
  and nothing else (no scripts, no external references);
- chip files are passed through untouched to the API and never parsed on
  the phone beyond what the reader needs.

## MASVS-RESILIENCE

Out of the MAS-L1 profile (it is the separate MAS-R profile), and out of the
SDK's design on purpose. Every decision is made on the server:

- the face match, liveness and document checks run in the API;
- the chip's signatures are verified by the API;
- the verdict is read by the integrator's server.

A tampered app can at most send other photos, which the API then judges like
any others. It cannot change a verdict.

## MASVS-PRIVACY

- **PRIVACY-1, minimal access:** the camera, and NFC only when the app turns
  the chip reader on. The camera plugin's Android manifest also declares the
  microphone and, up to Android 9, the shared storage (read and write); the
  flow never asks for them, and the app should remove them from its manifest
  ([step 3](../integration.md#step-3-the-camera-permission)). No location or
  contacts.
- **PRIVACY-2, no identification beyond the purpose:**
  - no advertising identifiers;
  - no device fingerprinting;
  - no analytics.
- **PRIVACY-3, transparency:** the welcome screen's consent line says what
  the photos are used for, and links the organisation's privacy policy when
  it has one. When the organisation allows model training, the line says so.
  An organisation that turns the welcome screen off in the console takes on
  that notice in its own app.
- **PRIVACY-4, user control:** the person can stop at any step. A photo goes
  to the API only once they have taken it: the photo check on the review
  screen, then the upload. Deletion and access requests go to the
  organisation that asked for the verification, under its own policy.

## Open items

- **A killed app:** a camera shot taken just before the app is killed stays
  in the cache until the system clears it (the SDK's own folder is emptied at
  the next start, the camera plugin's files are not).
- **Chip library logging:** what JMRTD (Android) and NFCPassportReader (iOS)
  write to the system log during a read has not yet been checked on a
  device.
- **Device testing:** run on emulators so far; not yet run on a range of
  phones, nor on an iPhone.
- **Penetration testing:** an independent penetration test belongs to the
  MAS-L2 profile and has not been done.
