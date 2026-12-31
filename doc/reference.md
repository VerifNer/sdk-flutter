# Reference

[← README](../README.md) · **English** · [Français](reference.fr.md)

- [Parameters](#parameters): [your colours and fonts](#your-colours-and-fonts), [gallery](#gallery)
- [Errors shown in the app](#errors-shown-in-the-app)
- [Headless use](#headless-use)
- [NFC chip reading](#nfc-chip-reading-optional)
- [Data and privacy](#data-and-privacy)
- [What the SDK does for you](#what-the-sdk-does-for-you)

## Parameters

`VerifNerFlow`'s parameters:

| Parameter | Type | Default | Description |
|---|---|---|---|
| `sessionId` | `String` | required | The session `id` |
| `clientToken` | `String` | required | The session `client_token` |
| `apiUrl` | `String` | required | `https://api.verifner.com` |
| `lang` | `Lang` | `Lang.fr` | `Lang.fr` or `Lang.en`. The welcome screen also has a switch |
| `documentType` | `DocumentType?` | | `DocumentType.cni` or `.passport`: skips the document picker |
| `selfie` | `bool` | `true` | Ask for a selfie |
| `theme` | `ThemeChoice` | `.auto` | `.light`, `.dark` or `.auto`, which follows the phone |
| `appearance` | `Appearance?` | VerifNer's | Your colours and fonts, on every plan: see [Your colours and fonts](#your-colours-and-fonts) |
| `autoCapture` | `bool` | `false` | Document photos take themselves once sharp and steady. By default the person taps a shutter that lights up when the view is right |
| `precheck` | `bool` | `true` | On « Vérifiez la photo », VerifNer's vision model says what to fix (wrong side, cut off, glare…). Advice only, never blocking. It gets a lighter copy of the photo (at most 1024 px, quality 0.6), and once a check has gone unanswered for 7 s the next ones are skipped, so a slow connection keeps its bandwidth for the upload |
| `liveness` | `bool` | `true` | After the selfie, the person turns their head left and right in a random order (about 6 s) while the camera takes small frames, sent with the selfie for the API's liveness check: a printed photo or a screen cannot follow. Needs the selfie |
| `faceModel` | `String?` | `builtinFaceModel` | The selfie's face detector: the camera asks for one face, near enough, centred in the oval. `builtinFaceModel` uses the cascade that ships in the package (no download); a URL loads another one (given up after 10 s); `null` keeps only the sharpness and light checks. A cascade that cannot load just drops the face checks |
| `country` | `String?` | Niger | The issuing country picked at first, alpha-3 (`'SEN'`) or alpha-2 |
| `countries` | `List<String>?` | every country | The countries the person may choose from. A passport is offered for each, an identity card only where VerifNer reads it (Niger, Mali, Burkina Faso, Senegal, Côte d'Ivoire, Ghana). With one country the picker is not shown |
| `flags` | `String?` | `defaultFlagsUrl` | Base URL of the round flags (`<url>/sn.svg`, cdn.verifner.com by default), or `null` for the country code in a disc |
| `nfc` | `NfcPolicy` | `.off` | After the document photos, read the document's chip over NFC and send it with them: `.optional` or `.required`. Needs the `verifner_flutter_nfc` package ([doc/nfc.md](nfc.md)). See [NFC chip reading](#nfc-chip-reading-optional) |
| `showVerdict` | `bool` | `false` | Show the verdict (verified, in review, not confirmed), never its reasons. By default: « Vérification envoyée » |
| `pickImage` | `Future<ImageFile?> Function()?` | | Offer the gallery for document photos (never the selfie). See [Gallery](#gallery) |
| `onComplete` | `ValueChanged<VerificationResult?>?` | | `id`, `verdict`, `score`, `documentType`, `latency`, `createdAt`; or null when the photos went through but the answer was lost |
| `onError` | `ValueChanged<VerifNerFlowError>?` | | An error shown to the person: `code` and the `message` they read |
| `onStep` | `ValueChanged<FlowStep>?` | | `intro`, `document`, `prepare`, `front`, `back`, `chip`, `selfie`, `review`, `uploading`, `result`, `error` |
| `onExit` | `VoidCallback?` | | Adds a close button on the first screen (top left, where later screens have back), on the last screen and on errors, and handles back on the first screen |

The flow reads the session once. For another session, build a new flow, e.g.
with `key: ValueKey(sessionId)`. It fills the space it is given and keeps
clear of the system bars itself: show it as its own route, as in
[step 4](integration.md#step-4-show-the-flow).

### Your colours and fonts

`appearance` puts the flow in your app's colours and fonts. Any colour left
out keeps VerifNer's; `darkColors` replaces `colors` in the dark theme.

```dart
VerifNerFlow(
  // …
  theme: ThemeChoice.dark,
  appearance: const Appearance(
    colors: AppearanceColors(
      accent: Color(0xfff5a524),        // buttons, progress, selection, camera guides
      onAccent: Color(0xff15120a),      // text on the accent; left out, white or near-black, whichever reads better
      background: Color(0xff0c0d10),
      surface: Color(0xff16181d),       // cards, tips
      border: Color(0xff23262e),
      text: Color(0xffeceef1),
      textSecondary: Color(0xff9aa1ab),
      textMuted: Color(0xff6f7682),
    ),
    fontFamily: 'Inter',                // a family declared in your pubspec.yaml
    headingFontFamily: 'Space Grotesk', // screen titles; fontFamily when left out
  ),
)
```

Without `fontFamily`, the flow is in Figtree, bundled with the package
(SIL Open Font License 1.1). It draws two weights: 500 for titles and
buttons, 400 for everything else. Flutter picks each weight from the
family's files, so declare 400 and 500 under one family in `pubspec.yaml`.
The logo, the texts and the button shape are the console's branding
(Entreprise plan), sent with the session; your colours apply over its
colour. Without a branding logo or public name, the welcome screen shows an
illustration at the top.

### Gallery

The package adds no picker: offer the gallery with the one your app uses,
for example [`image_picker`](https://pub.dev/packages/image_picker):

```dart
final picker = ImagePicker();

VerifNerFlow(
  // …
  pickImage: () async {
    final f = await picker.pickImage(source: ImageSource.gallery);
    return f == null ? null : ImageFile(f.path);
  },
)
```

The flow crops and compresses a copy of the picked photo; it never deletes
the file the picker gave it.

## Errors shown in the app

| `code` | Cause | What the person sees |
|---|---|---|
| `unreadable`, `not_an_image`, `extraction_failed` | Photo too blurred or unreadable (422) | A button to retake. The session stays usable |
| `session_expired`, `session_completed`, `session_invalid` | Session older than its TTL, already used, or bad token | Start again: open a new session |
| `insufficient_balance` | Live key, the prepaid wallet is empty (402) | Try later |
| `network` | No connection after three tries | A button to send again (the same photos) |
| `camera_denied`, `camera_unavailable` | No permission or no camera | Retry, and a button to the phone's settings |
| `capture_failed`, `file_unreadable` | The photo could not be taken or the picked file read | Retry |
| `service_busy` | VerifNer is overloaded (503); the SDK already waited about 30 s | A button to send again (the same photos) |
| `business_verification_required` | The organisation's own verification is not finished (live mode) | Try later |
| `unauthorized` | The client token does not match the session | Start again: open a new session |
| `insecure_api_url` | A release build was given an `http://` `apiUrl`; nothing was sent | Use the `https://` address (`http://` works in debug builds only) |
| `http_<status>` | Any other API error without a code of its own | A button to send again |

New codes may be added: keep a default branch when you switch on `code`.

## Headless use

The API client works without the screens, for apps that build their own:

```dart
final vn = VerifNerClient(
    apiUrl: apiUrl, sessionId: sessionId, clientToken: clientToken);

final session = await vn.session();       // mode, status, branding, training
final issue = await vn.precheck(          // PrecheckAnswer.ok, an issue, or null
    front, DocumentType.cni, Side.front);
final key = await vn.mrzKey(back);        // the chip key read from the MRZ, or null

final stop = Completer<void>();
final out = await vn.verify(
  UploadFiles(front: front, back: back, selfie: selfie), // ImageFile, JPEG on disk
  options: UploadOptions(
    onProgress: (f) {},                   // 0 to 1
    onRetry: (attempt, reason) {},        // RetryReason.network or .busy
    abortTrigger: stop.future,            // complete it to stop the upload and its retries
  ),
);
switch (out) {
  case VerifySent(:final result): result?.verdict;
  case VerifyFailed(:final error): error.code;
}
vn.close();
```

`precheck` answers null when it gives up after 7 s; pass `onTimeout` to know
the link is slow. While VerifNer answers 503, `verify` waits and tries again
(`busyAttempts`, default 6, `busyWait`, default 5 s): about 30 s in all.

`verify` retries 5xx answers and dropped connections (1 s, 2 s; three tries
in all) and never retries a 4xx. It has no fixed time limit, since a slow
connection can take minutes and still get there: a try is given up when it
sends nothing for 30 s (`stallTimeout`) or after 5 minutes in all
(`maxUploadTime`). Once the progress reaches 100 % only the 5 minutes count,
since the bytes may still be waiting in the phone's buffers; `responseTimeout`
sets a shorter wait for the answer if you want one. If a retry finds the
session already completed, the try before it went through and only its
answer was lost: `verify` returns `VerifySent` with a null result. Completing
`abortTrigger` stops an upload and its retries; `verify` then throws
`VerifNerAbortedException`. `session()` throws `VerifNerApiException`
(`code`, `status`) on an API error and `VerifNerNetworkException` when the
API cannot be reached. Send JPEGs of about 1600 px on the long edge: the flow
crops and compresses its own photos the same way.

## NFC chip reading (optional)

Passports and ID cards with a chip carry a copy of their data signed by the
issuing state. With the `verifner_flutter_nfc` package in the app, add one
parameter:

```dart
VerifNerFlow(/* … */ nfc: NfcPolicy.optional) // or NfcPolicy.required
```

After the document photos the flow then asks the person to hold the phone on
the document, reads the chip, and sends it with the photos; the API checks
the state's signature. Never for the paper CNI, which has no chip. The flow
checks the phone itself: the person is never asked whether it has NFC.

| Phone | `.optional` | `.required` |
|---|---|---|
| NFC on | chip step; the person may go on without the chip | chip step, no way round it |
| NFC turned off (Android) | « Activez le NFC », a button to the settings; the step goes on by itself once NFC is on; or go on without | the same, without going on |
| No NFC reader | no chip step: photos only | « Ce téléphone ne peut pas lire la puce », with a close button when `onExit` is given |

The chip step says where the phone reads (the middle of the back on
Android, the top of an iPhone) and where the chip is (a passport's cover, the
card's centre). After three failed readings, going on without the chip
becomes the main button (`.optional`), or a tip to slide the phone or take
off its case (`.required`). A chip that refuses the key reopens the key
for checking.

The person's choice is not the decision: with `.optional`, your server or
a Flux rule decides what a verification without `chip_authenticity` is
worth.

The reader is a separate package, `verifner_flutter_nfc`: an app without it
has no NFC library and no NFC permission. Adding it (plus a few platform
lines and the iOS NFC capability), headless use and status are in
[doc/nfc.md](nfc.md).

## Data and privacy

What leaves the phone, and only to `apiUrl`, with the session's client token:

- the document photos (front, and back for a card), cropped and compressed;
- the selfie and, with `liveness`, up to twelve small frames (320 px) of
  the head turning;
- with `nfc`, the files read from the chip (EF.SOD, DG1, DG2), as they are;
- with `precheck`, a smaller copy of each document photo, which VerifNer
  checks and does not store.

What stays on the phone: the photos the flow writes to the app's private
cache (the camera's shots, the cropped uploads, the precheck copies). It
deletes each one as soon as it is done with it, and everything when the flow
closes; the cropped copies left by an app that was killed are deleted the
next time it starts. Liveness frames and the camera's live preview never
touch the disk. No other app can read the private cache. The
[security assessment](security/masvs.md) has the details.

The SDK sends no analytics, no crash reports and no device identifiers, and
calls no other server. The flags of the country picker come from
cdn.verifner.com unless `flags` says otherwise, and `faceModel` downloads
nothing unless you give it a URL. The consent line links to your privacy
notice when the console's branding sets one. What VerifNer keeps, and for
how long, is in the
[data retention reference](https://docs.verifner.com/reference/data-retention).
How the SDK stands against OWASP MASVS (MAS-L1), and what your app must do:
[doc/security/masvs.md](security/masvs.md).

## What the SDK does for you

- **Live quality hints**, a few times a second: the region under the guide
  is scored for sharpness (Laplacian variance), glare and darkness with the
  same thresholds as the web SDK and the API's blur gate, read straight from
  the camera's frames. The shutter lights up green when the view is clean and
  steady; it works anyway after 8 s, so no phone is ever blocked.
- **Photo check** on the review screen: VerifNer's vision model says what is
  wrong (« C'est le verso : photographiez le recto »). About 2 s, never
  blocking, not stored or billed.
- **Crop** to the guide with a small margin, **resize** to 1600 px on the
  long edge, **JPEG** stepped down from 0.85 to 0.6 until it fits about
  300 KB, on the phone's native image libraries.
- **Retries** on bad networks, with progress while uploading.
- **Back** walks back through the screens.
