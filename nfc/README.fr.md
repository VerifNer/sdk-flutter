# verifner_flutter_nfc

[English](./README.md) · **Français**

> **Alpha**, comme [`verifner_flutter`](https://pub.dev/packages/verifner_flutter).

Le lecteur de puce NFC du SDK Flutter de VerifNer. Ajouté à côté de
`verifner_flutter`, il permet au parcours de lire la puce d'un passeport, ou
d'une carte d'identité à puce, puis d'envoyer les fichiers bruts (EF.SOD,
EF.DG1, EF.DG2) avec les photos. Le téléphone ne décide de rien : l'API
VerifNer vérifie les empreintes, la signature et l'autorité qui a signé. La
CNI nigérienne papier n'a pas de puce.

C'est un paquet à part pour qu'une app qui ne lit jamais de puce n'embarque
aucune bibliothèque NFC, ne demande aucune permission NFC et garde iOS 13
comme minimum.

## Installation

```sh
flutter pub add 'verifner_flutter:^0.1.0-alpha.3' 'verifner_flutter_nfc:^0.1.0-alpha.1'
```

Puis la configuration des plateformes, qu'une bibliothèque ne peut pas faire
à la place de l'app :

- **Android** (API 24) : deux lignes de packaging dans
  `android/app/build.gradle.kts`.
- **iOS** (15.0, iPhone 7 ou plus récent) : `platform :ios, '15.0'` si l'app
  est sur CocoaPods, la capacité « Near Field Communication Tag Reading »
  (compte Apple Developer payant) et deux clés dans `Info.plist`.

Le détail est dans
[doc/nfc.md](https://github.com/VerifNer/flutter-sdk/blob/main/doc/nfc.md).
Les apps sur Swift Package Manager comme sur CocoaPods sont prises en charge.

## Utilisation

```dart
VerifNerFlow(
  sessionId: session.sessionId,
  clientToken: session.clientToken,
  apiUrl: 'https://api.verifner.com',
  nfc: NfcPolicy.optional, // lit la puce quand le téléphone le peut
  onComplete: (_) => context.go('/kyc/pending'),
)
```

`NfcPolicy.required` s'arrête sur les téléphones sans NFC ; `NfcPolicy.off`
ne lit jamais. Pour vos propres écrans, `ChipReader` (exporté ici et par
`verifner_flutter`) lit une puce avec la clé MRZ. Voir
l'[exemple](./example/README.md).

## Ce qu'il embarque

| Plateforme | Bibliothèque | Licence |
|---|---|---|
| Android | JMRTD 0.8.11, SCUBA 0.1.2 | LGPL-3.0, liée comme bibliothèque : à citer dans les mentions de l'app |
| Android | BouncyCastle 1.87 | MIT |
| iOS | NFCPassportReader 2.3 | MIT |
| iOS | OpenSSL (via NFCPassportReader) | Apache-2.0 |

Versions : ce paquet et `verifner_flutter` sortent ensemble ; prenez les
versions d'une même entrée du changelog.
