# verifner_flutter

[![pub](https://img.shields.io/pub/v/verifner_flutter?include_prereleases)](https://pub.dev/packages/verifner_flutter)
[![CI](https://github.com/VerifNer/flutter-sdk/actions/workflows/ci.yml/badge.svg)](https://github.com/VerifNer/flutter-sdk/actions/workflows/ci.yml)
[![Licence : MIT](https://img.shields.io/badge/licence-MIT-blue)](./LICENSE)

[English](./README.md) · **Français**

> **Alpha.** L'API peut encore changer avant la 0.1.0 : lisez le
> [journal des modifications](./CHANGELOG.md) (en anglais) avant de mettre à
> jour, et voyez [ce que l'alpha ne fait pas encore](#ce-que-lalpha-ne-fait-pas-encore).

Capture d'identité guidée pour l'API de vérification VerifNer, dans une
application Flutter : recto du document (et verso pour une carte d'identité),
selfie avec un mouvement de tête, conseils de qualité en direct, compression
pour les réseaux lents, et l'envoi, avec un jeton client de courte durée.
C'est l'équivalent Flutter du
[SDK React Native](https://github.com/VerifNer/react-native-sdk) et de
[`@verifner/web`](https://docs.verifner.com/guides/web-sdk) : même parcours,
mêmes écrans, mêmes textes en français et en anglais.

## Comment ça marche

Trois acteurs, et une règle : **la clé secrète reste sur votre serveur**.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="doc/assets/how-it-works.fr-dark.svg">
  <img src="doc/assets/how-it-works.fr.svg" width="640" alt="Votre application demande une session à votre serveur ; votre serveur l'ouvre avec sa clé secrète et donne à l'application un identifiant de session et un jeton client ; l'application envoie les photos, le selfie et la puce à VerifNer avec ce jeton ; VerifNer envoie le verdict à votre serveur par webhook.">
</picture>

1. Votre **serveur** ouvre une session avec votre clé secrète et reçoit un
   `id` de session et un `client_token`.
2. Votre **application** passe ces deux valeurs à `VerifNerFlow`. Le SDK
   guide la personne (document, selfie), contrôle les photos et les envoie.
3. VerifNer répond par un verdict : `verified`, `review` ou `rejected`.
4. Votre **serveur** lit ce verdict dans le webhook ou avec
   `GET /v1/sessions/:id`, et décide de la suite pour le client.

> **Ne décidez jamais depuis l'application.** Ce que l'application reçoit
> sert à l'affichage : une application modifiée peut afficher n'importe quoi.
> La décision est celle que lit votre serveur.

## Configuration requise

| | Pris en charge | Testé |
|---|---|---|
| Flutter | 3.27 ou plus récent (Dart 3.6) | 3.27 et la dernière stable, en CI |
| Android | 7.0 (API 24) ou plus récent | Émulateur ; téléphones avant la 0.1.0 |
| iOS | 13.0 ou plus récent ; 15.0 avec le lecteur NFC ; CocoaPods ou Swift Package Manager | Compile ; pas encore lancé sur un iPhone |
| Plugin `camera` | 0.11.1 à 0.12 (installé avec le SDK) | 0.12 |

Aucune dépendance à Material ou Cupertino : les écrans sont faits de simples
widgets Flutter, et s'intègrent à toute application.

## Démarrage rapide

**1. Installer**

```sh
flutter pub add 'verifner_flutter:^0.1.0-alpha.2'
```

Ajoutez le texte de l'autorisation caméra sur iOS (`ios/Runner/Info.plist`) :

```xml
<key>NSCameraUsageDescription</key>
<string>Nous utilisons la caméra pour photographier votre pièce d'identité et prendre un selfie.</string>
```

et vérifiez que le `minSdk` d'Android vaut au moins 24. Détails :
[étape 3](doc/integration.fr.md#étape-3--lautorisation-caméra).

**2. Votre serveur ouvre une session** avec votre clé secrète, et ne donne à
l'application que son `id` et son `client_token` :

```js
app.post('/kyc/session', async (req, res) => {
  const r = await fetch('https://api.verifner.com/v1/sessions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${process.env.VERIFNER_API_KEY}`, // vn_test_… ou vn_live_…
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({ reference: req.user.id }),
  });
  const s = await r.json(); // gardez s.id avec le client
  res.json({ sessionId: s.id, clientToken: s.client_token });
});
```

**3. Votre application affiche le parcours :**

```dart
import 'package:verifner_flutter/verifner_flutter.dart';

VerifNerFlow(
  sessionId: session.sessionId,
  clientToken: session.clientToken,
  apiUrl: 'https://api.verifner.com',
  lang: Lang.fr,
  onComplete: (_) => context.go('/kyc/pending'), // photos reçues, pas « vérifié »
  onExit: () => Navigator.of(context).pop(),
)
```

**4. Votre serveur lit le verdict** dans le
[webhook](https://docs.verifner.com/guides/webhooks) (ou avec
`GET /v1/sessions/:id`) : `verified`, `review` (une personne de votre équipe
décide, et `final_verdict` suit) ou `rejected`.

Le [guide d'intégration](doc/integration.fr.md) reprend chaque étape avec
du code complet, puis le test sur un vrai téléphone et le passage en
production. [`example/`](example/README.md) est une application et un serveur
complets construits ainsi.

## Documentation

- [Guide d'intégration](doc/integration.fr.md) : serveur, application,
  verdict, tests, production, dépannage
- [Référence](doc/reference.fr.md) : [paramètres](doc/reference.fr.md#paramètres),
  [couleurs et polices](doc/reference.fr.md#vos-couleurs-et-vos-polices),
  [erreurs](doc/reference.fr.md#erreurs-affichées-dans-lapplication),
  [utilisation sans interface](doc/reference.fr.md#utilisation-sans-interface)
- [Lecture de la puce NFC](doc/nfc.md) (facultative : le paquet `verifner_flutter_nfc` ; en anglais)
- [Évaluation de sécurité](doc/security/masvs.md) (OWASP MASVS, MAS-L1 ; en anglais)
- [Journal des modifications](./CHANGELOG.md) (en anglais)

## Données et vie privée

Les photos, le selfie (avec les images du mouvement de tête) et, avec le
NFC, les fichiers de la puce ne partent que vers `apiUrl`, avec le jeton
client de la session. Le SDK n'envoie ni statistiques, ni rapports de
plantage, ni identifiants de l'appareil. Chaque photo qu'il écrit reste dans
le cache privé de l'application et est supprimée dès que le parcours n'en a
plus besoin. Détails : [Données et vie privée](doc/reference.fr.md#données-et-vie-privée).
Ce que VerifNer conserve, et combien de temps :
[conservation des données](https://docs.verifner.com/reference/data-retention).

## Ce que l'alpha ne fait pas encore

- **Pas encore validé sur un éventail d'appareils**, ni lancé sur un
  iPhone : signalez-nous un appareil où la photo recadrée est décalée.
- **Les photos sont en 1080p**, pas à la pleine résolution du capteur : le
  plugin caméra utilise une seule résolution pour l'aperçu, les contrôles en
  direct et la photo. C'est assez pour les contrôles de l'API.
- **Pas de mode aperçu de la console.**

## Contribuer

Voyez [CONTRIBUTING.md](./CONTRIBUTING.md) pour la façon de travailler et
[CODE_OF_CONDUCT.md](./CODE_OF_CONDUCT.md) pour nos règles de conduite.
Signalez les failles de sécurité en privé, comme l'explique
[SECURITY.md](./SECURITY.md). Ne mettez jamais de clé, de jeton client,
d'identifiant ni de vraie pièce d'identité dans une issue ou une pull
request.

```sh
flutter pub get
dart format --set-exit-if-changed .
flutter analyze
flutter test
```

## Licence

MIT. Le paquet embarque la police
[Figtree](https://github.com/erikdkennedy/figtree) (`assets/fonts`, SIL Open
Font License 1.1, licence dans `assets/fonts/OFL.txt`) et la cascade de
détection de visage de pico (`assets/facefinder`, MIT, licence dans
`assets/facefinder.LICENSE`).
