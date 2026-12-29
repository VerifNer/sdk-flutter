# NFC chip reading

Reads the chip of a passport, or of an ID card with a chip, and hands back
the raw files for the VerifNer API to authenticate. The paper Nigerien CNI
has no chip. Android and iOS only. The same reader as the React Native SDK.

The reader is **off by default**: an app that does not turn it on compiles a
stub, gets no extra dependency or permission, keeps its iOS minimum, and
`ChipReader().availability()` answers `NfcState.unavailable`.

Status: builds on Android and iOS with the reader on and off. The example
app has read an ID card's chip on an Android phone; not yet run on an
iPhone.

## Turning it on

**Android** (`minSdk 24`)

1. In `android/gradle.properties`:

   ```properties
   verifnerNfcEnabled=true
   ```

2. JMRTD brings two BouncyCastle jars that carry the same two files: a
   metadata file, which the app does not need, and BouncyCastle's licence,
   of which it keeps one copy. In `android/app/build.gradle.kts`:

   ```kotlin
   android {
       packaging {
           resources.excludes += "META-INF/versions/9/OSGI-INF/MANIFEST.MF"
           resources.pickFirsts += "META-INF/LICENSE.md"
       }
   }
   ```

   An app library cannot set this for the app: without these lines the
   build stops on « 2 files found with path ».

The `NFC` permission then comes with the package's manifest, declared as not
required so the app still installs on phones without NFC.

**iOS** (iOS 15, iPhone 7 or later; no iPad)

1. At the top of `ios/Podfile`, and `platform :ios, '15.0'`, then
   `pod install`:

   ```ruby
   $VerifNerNfcEnabled = true
   ```

2. Capability "Near Field Communication Tag Reading" (entitlement
   `com.apple.developer.nfc.readersession.formats` = `TAG`). It needs a paid
   Apple Developer team.
3. `Info.plist`:

   ```xml
   <key>NFCReaderUsageDescription</key>
   <string>Lire la puce de votre document pour vérifier votre identité.</string>
   <key>com.apple.developer.nfc.readersession.iso7816.select-identifiers</key>
   <array><string>A0000002471001</string></array>
   ```

## Headless use

The guided flow's chip step comes with the screens. Until then, or to build
your own:

```dart
import 'package:verifner_flutter/verifner_flutter.dart';

const reader = ChipReader();
if (await reader.availability() == NfcState.ready) {
  try {
    final key = await vn.mrzKey(backOrPassportPhoto) ?? MrzKey.fromMrz(mrzLines);
    final chip = await reader.read(key,
        onProgress: (p) => setState(() => progress = p.fraction));
    final out = await vn.verify(
        UploadFiles(front: front, back: back, selfie: selfie, chip: chip));
  } on ChipReadException catch (e) {
    e.error; // ChipReadError.tagLost, .accessDenied, .cancelled…
  }
}
```

- `NfcState.disabled` (Android): NFC is off; send the person to the NFC
  settings. `NfcState.unavailable`: verify by photos only.
- Android waits for the document silently: show a "hold the phone on the
  document" screen, and call `reader.cancel()` to stop. iOS shows its own
  sheet, in French or English from the device language.
- `tagLost` is worth another try (the phone moved); `accessDenied` means the
  key was wrong.
- `readPortrait: false` skips the portrait (15 to 30 KB, a few seconds). Keep
  it on: the API then compares the selfie with the portrait the state signed.

## The MRZ key

The chip only opens with the document number, date of birth and date of
expiry printed in the MRZ (`MrzKey`, dates as `YYMMDD`). Three ways to get it:

- `vn.mrzKey(photo)`: the API reads it from the photo, and answers only when
  every MRZ check digit holds (null otherwise);
- `MrzKey.fromMrz(lines)`, from MRZ lines the app read itself (TD3 2×44, TD1
  3×30, long card numbers handled);
- the three values typed by the person.

## What is sent

The phone decides nothing: `UploadFiles(chip: …)` adds one text field,
`chip`, to the upload, holding the files in base64 exactly as read
(`{ sod, dg1, dg2 }`). The API checks the hashes, the signature and who
signed. Nothing read from the chip is logged or kept on the phone.

## How it is built

| Where | What |
|---|---|
| `lib/src/nfc/` | `mrz_key.dart` (pure), `chip_data.dart`, `chip_reader.dart` (the channel to the native side). Tests in `test/chip_reader_test.dart` and `test/mrz_key_test.dart`. |
| `android/` | `VerifNerNfc.kt` (reader mode). `src/nfc` holds the reader on JMRTD 0.8.11 + BouncyCastle 1.87 (PACE when the chip offers it, else BAC), `src/nonfc` the stub. `build.gradle` picks one from `verifnerNfcEnabled`. |
| `ios/` | `Classes/nfc` holds the reader on NFCPassportReader 2.x (CoreNFC), `Classes/nonfc` the stub. The podspec picks one from `$VerifNerNfcEnabled` (or `VERIFNER_NFC=1`). |

Licences of what the reader pulls in: JMRTD LGPL-3.0 (linked as a library;
list it in the app's notices), NFCPassportReader MIT, BouncyCastle MIT,
OpenSSL-Universal Apache-2.0.

## Not done

- Active / Chip Authentication (a cloned chip is not detected).
