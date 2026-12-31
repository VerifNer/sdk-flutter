# Example

The repository's example app
([`example/`](https://github.com/VerifNer/flutter-sdk/tree/main/example))
runs the whole flow; its README says how to add this package to it.

In your app, with both packages added and the platform set-up of
[doc/nfc.md](https://github.com/VerifNer/flutter-sdk/blob/main/doc/nfc.md)
done:

```dart
import 'package:verifner_flutter/verifner_flutter.dart';

// The guided flow reads the chip when the phone can.
VerifNerFlow(
  sessionId: session.sessionId,
  clientToken: session.clientToken,
  apiUrl: 'https://api.verifner.com',
  nfc: NfcPolicy.optional,
  onComplete: (_) => showPending(),
);

// Or on your own screens.
const reader = ChipReader();
if (await reader.availability() == NfcState.ready) {
  final key = await client.mrzKey(passportPhoto);
  if (key != null) {
    final chip = await reader.read(key,
        onProgress: (p) => setState(() => progress = p.fraction));
    await client.verify(UploadFiles(front: passportPhoto, selfie: selfie, chip: chip));
  }
}
```

Without this package, `ChipReader().availability()` answers
`NfcState.unavailable` and the flow verifies by photos only.
