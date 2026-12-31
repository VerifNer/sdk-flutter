# Guide d'intégration

[← README](../README.fr.md) · [English](integration.md) · **Français**

D'une clé de test aux vérifications réelles : votre serveur ouvre une
session, votre application affiche le parcours, votre serveur lit la
décision. Toutes les options sont dans la [référence](reference.fr.md).

1. [Votre serveur : ouvrir une session](#étape-1--votre-serveur-ouvre-une-session)
2. [Votre application : installer le SDK](#étape-2--installer-le-sdk)
3. [Votre application : l'autorisation caméra](#étape-3--lautorisation-caméra)
4. [Votre application : afficher le parcours](#étape-4--afficher-le-parcours)
5. [Votre serveur : lire la décision](#étape-5--votre-serveur-lit-la-décision)
6. [Tester sur un vrai téléphone](#étape-6--tester-sur-un-vrai-téléphone)
7. [Passer en production](#étape-7--passer-en-production)

[Dépannage](#dépannage)

## Avant de commencer

| Il vous faut | Remarques |
|---|---|
| Un compte VerifNer et une **clé de test** (`vn_test_…`) | Console → Clés API. Les clés de test ne conservent jamais d'images et ne sont jamais facturées |
| Un serveur que vous contrôlez | N'importe quel langage. Il garde la clé secrète et parle à l'API VerifNer |
| Une application Flutter, 3.27 ou plus récent | Android et iOS |
| Un vrai téléphone pour tester | Les émulateurs et simulateurs n'ont pas de caméra utilisable pour les documents |

Versions prises en charge : [configuration requise](../README.fr.md#configuration-requise).

## Étape 1 : votre serveur ouvre une session

Ajoutez une route à votre serveur. Votre application l'appelle quand un
client commence une vérification.

```js
// POST /kyc/session  → { sessionId, clientToken }
app.post('/kyc/session', async (req, res) => {
  const r = await fetch('https://api.verifner.com/v1/sessions', {
    method: 'POST',
    headers: {
      Authorization: `Bearer ${process.env.VERIFNER_API_KEY}`, // vn_test_… ou vn_live_…
      'Content-Type': 'application/json',
    },
    body: JSON.stringify({
      reference: req.user.id, // votre propre identifiant du client, renvoyé tel quel
      // document_type: 'cni' | 'passport'  (facultatif : sinon la personne choisit)
    }),
  });
  if (!r.ok) return res.status(502).json({ error: 'could not open a session' });
  const s = await r.json();
  // Gardez s.id avec le client : c'est ainsi que vous retrouverez le verdict.
  await db.kyc.insert({ userId: req.user.id, sessionId: s.id, status: 'pending' });
  res.json({ sessionId: s.id, clientToken: s.client_token });
});
```

- Protégez cette route comme toutes les autres de votre application (le
  client est connecté).
- Une session dure **15 minutes** et accepte **un seul** envoi réussi.
  Ouvrez-en une nouvelle à chaque tentative ; ne conservez ni ne réutilisez
  jamais un `client_token`.
- N'envoyez à l'application **que** `id` et `client_token`. La clé
  elle-même ne quitte jamais le serveur.

Le serveur de l'exemple ([`example/server`](../example/README.md)) fait la
même chose en Dart.

## Étape 2 : installer le SDK

```sh
flutter pub add 'verifner_flutter:^0.1.0-alpha.3'
```

Il apporte le plugin officiel [`camera`](https://pub.dev/packages/camera) et
`http`. Rien d'autre à ajouter : les icônes, les drapeaux et le détecteur de
visage sont dessinés ou fournis par le paquet lui-même.

## Étape 3 : l'autorisation caméra

**iOS.** Dans `ios/Runner/Info.plist`, la phrase qu'iOS affiche la première
fois que le parcours ouvre la caméra :

```xml
<key>NSCameraUsageDescription</key>
<string>Nous utilisons la caméra pour photographier votre pièce d'identité et prendre un selfie.</string>
```

Sans elle, iOS ferme l'application quand la caméra s'ouvre.

**Android.** Le plugin caméra déclare l'autorisation `CAMERA` pour vous.
Dans `android/app/build.gradle` (ou `.kts`), Android 7.0 ou plus récent :

```kotlin
defaultConfig {
    minSdk = 24
}
```

Dans `android/app/src/main/AndroidManifest.xml`, deux choses. Le modèle de
Flutter n'accorde le réseau qu'aux versions debug : une version release a
besoin d'`INTERNET` pour joindre l'API. Et le plugin caméra déclare aussi le
micro et, jusqu'à Android 9, le stockage partagé, dont le parcours ne se
sert jamais : retirez-les, pour que votre application ne demande pas plus
que nécessaire.

```xml
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:tools="http://schemas.android.com/tools">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" tools:node="remove" />
    <uses-permission android:name="android.permission.WRITE_EXTERNAL_STORAGE" tools:node="remove" />
    <!-- Android la rajoute d'elle-même une fois WRITE retirée. -->
    <uses-permission android:name="android.permission.READ_EXTERNAL_STORAGE" tools:node="remove" />
    …
```

Le SDK demande lui-même l'autorisation à la personne, la première fois que
la caméra s'ouvre. Un refus affiche un écran avec un bouton vers les réglages
du téléphone.

## Étape 4 : afficher le parcours

Un écran : demander une session à votre serveur, puis afficher
`VerifNerFlow` avec elle. Copiez-le, et remplacez l'adresse par votre propre
route et la navigation par celle de votre routeur.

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

  // 1. Demander une session à VOTRE serveur (étape 1).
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

    // 2. La passer au parcours. Le SDK fait le reste.
    return VerifNerFlow(
      key: ValueKey(s.id), // une nouvelle session est un nouveau parcours
      sessionId: s.id,
      clientToken: s.token,
      apiUrl: 'https://api.verifner.com',
      lang: Lang.fr,
      // Les photos sont arrivées. Affichez une attente ; votre serveur a le verdict.
      onComplete: (_) => Navigator.of(context).pushReplacementNamed('/kyc/pending'),
      // La personne s'en va (bouton fermer, retour sur le premier écran).
      onExit: () => Navigator.of(context).pop(),
      // Une erreur a été affichée à la personne : pour vos journaux.
      onError: (e) => debugPrint('kyc ${e.code}'),
    );
  }
}
```

Trois points à soigner :

- **Donnez tout l'écran au parcours.** Affichez-le comme une route à part,
  sans barre d'application, et pas dans une vue qui défile. Il peint son
  propre fond et se tient lui-même à l'écart des barres d'état et de
  navigation.
- **Le geste retour appartient au parcours.** Il remonte les écrans et, sur
  le premier, appelle `onExit`, comme le bouton fermer de cet écran (en haut
  à gauche, à la place du retour des écrans suivants). Sans `onExit`, pas de
  bouton fermer, et la route se ferme comme d'habitude.
- **`onComplete` veut dire « photos reçues », pas « vérifié ».** Par défaut
  la personne voit « Vérification envoyée ». Menez-la vers un écran
  d'attente, et laissez votre serveur dire le résultat à l'application. Le
  résultat est null quand les photos sont passées mais que la réponse s'est
  perdue sur le réseau : ne vous fiez pas à lui.

[`example/`](../example/README.md) est une application complète construite
ainsi : un écran de compte dont le badge suit le serveur, le parcours aux
couleurs de l'application, et un serveur qui ouvre les sessions, vérifie la
signature du webhook et met le compte à jour, avec un panneau développeur
qui montre chaque étape.

## Étape 5 : votre serveur lit la décision

Le verdict arrive sur votre serveur, de l'une de deux façons. En production,
utilisez le webhook ; lire la session suffit pendant le développement.

**A. Webhook (recommandé).** Ajoutez un endpoint dans la console
(Webhooks). À chaque verdict, VerifNer envoie un `POST` signé :

```js
app.post('/webhooks/verifner', express.raw({ type: 'application/json' }), async (req, res) => {
  // Vérifiez d'abord l'en-tête VerifNer-Signature : voyez le guide des webhooks.
  const event = JSON.parse(req.body);
  if (event.type === 'verification.completed') {
    const v = event.data; // { id, verdict, final_verdict, score, document_type, ... }
    await onVerdict(v.final_verdict ?? v.verdict, v);
  }
  res.sendStatus(200);
});
```

Vérifiez la signature avant de vous fier au contenu :
[guide des webhooks](https://docs.verifner.com/guides/webhooks). Le serveur
de l'exemple le fait en Dart (`example/server/lib/signature.dart`).

**B. Lire la session.** Avec l'`id` de session gardé à l'étape 1 :

```js
const r = await fetch(`https://api.verifner.com/v1/sessions/${sessionId}`, {
  headers: { Authorization: `Bearer ${process.env.VERIFNER_API_KEY}` },
});
const s = await r.json();
// s.status : 'pending' | 'completed' | 'expired'
// s.result : null jusqu'à la fin, puis { verdict, final_verdict, score, document_type }
```

**Que faire du verdict :**

| `verdict` | Sens | Ce que vous faites |
|---|---|---|
| `verified` | Tous les contrôles sont passés (score de 0,90 ou plus) | Acceptez le client |
| `review` | Un doute (score de 0,60 à 0,89) | Une personne de votre équipe l'examine dans la console (Sessions). Sa décision arrive en `final_verdict`, dans un second webhook |
| `rejected` | Un contrôle a échoué (score sous 0,60) | Refusez, ou laissez le client réessayer avec une nouvelle session |

Quand `final_verdict` est renseigné, il remplace `verdict`.

## Étape 6 : tester sur un vrai téléphone

Utilisez votre **clé de test**. Rien n'est conservé ni facturé.

1. Lancez votre serveur avec `VERIFNER_API_KEY=vn_test_…`.
2. Lancez l'application sur un téléphone physique (`flutter run`) et ouvrez
   votre écran de vérification. L'écran d'accueil affiche un badge « MODE
   TEST ».
3. Faites le parcours : document, selfie, envoi.
4. Vérifiez que votre serveur a reçu le verdict (étape 5), et que la session
   apparaît dans la console sous Sessions, en mode test.

À vérifier avant de considérer que c'est fini :

- [ ] Sur Android et sur iOS, rien n'est caché sous la barre d'état ni sous
      la barre de navigation, et « Sécurisé par VerifNer » s'affiche sous le
      bouton.
- [ ] Après chaque photo du document, l'image de contrôle montre le
      document qui remplit le cadre.
- [ ] Le selfie est accepté et le parcours arrive à « Vérification
      envoyée ».
- [ ] Refuser l'autorisation caméra affiche un écran avec un bouton vers
      les réglages du téléphone.
- [ ] Couper le réseau pendant l'envoi affiche un nouvel essai, et ce nouvel
      essai marche.
- [ ] Une session laissée ouverte 15 minutes affiche « Session expirée », et
      une nouvelle session marche.
- [ ] Votre serveur décide à partir du webhook ou de la session, jamais à
      partir d'`onComplete`.

## Étape 7 : passer en production

1. Dans la console, acceptez les conditions pour ouvrir le mode réel
   (propriétaire ou administrateur), et vérifiez que le portefeuille prépayé
   a du solde si votre offre en demande.
2. Créez une **clé réelle** (`vn_live_…`) et mettez-la sur votre serveur à
   la place de la clé de test. Rien ne change dans l'application.
3. Faites pointer votre endpoint de webhook de production vers votre serveur
   de production.
4. Faites une vraie vérification de bout en bout avant de l'ouvrir aux
   clients.

En mode réel, une vérification avec un portefeuille vide est refusée avant
tout travail (`insufficient_balance`) ; la personne voit « Service
momentanément indisponible ».

## Dépannage

| Ce que vous voyez | Cause | Solution |
|---|---|---|
| La compilation Android échoue : `minSdkVersion … cannot be smaller than version 24` | Le `minSdk` de l'application est inférieur à celui du SDK | `minSdk = 24` (étape 3) |
| « Pas de connexion » seulement en release (Android) | `INTERNET` manque dans le manifeste principal : le modèle de Flutter ne l'accorde qu'aux versions debug | Étape 3 |
| L'application se ferme quand la caméra s'ouvre (iOS) | `NSCameraUsageDescription` manque dans `Info.plist` | Étape 3, puis recompilez |
| « Caméra inaccessible » tout de suite | L'autorisation a été refusée, ou l'application tourne sur un émulateur sans caméra | Le bouton de l'écran ouvre les réglages ; testez sur un vrai téléphone |
| « Session expirée » dès le premier écran | La session a plus de 15 minutes, ou a déjà servi | Ouvrez une nouvelle session à chaque tentative (étape 1) ; n'en réutilisez jamais |
| `session_invalid` dans `onError` | `sessionId` / `clientToken` erronés, ou `apiUrl` vise un autre environnement que la clé | Envoyez à l'application exactement ce que `POST /v1/sessions` a renvoyé, et utilisez la même API des deux côtés |
| `insecure_api_url` dans `onError` | Une version release a reçu une `apiUrl` en `http://` ; rien n'a été envoyé | Utilisez `https://api.verifner.com`. `http://` ne marche qu'en debug, pour une API locale |
| « Pas de connexion » alors que le téléphone est en ligne | L'application n'atteint pas `apiUrl` (une adresse locale que le téléphone ne voit pas) | Pour une API locale sur un téléphone Android, `adb reverse tcp:3000 tcp:3000` |
| Le verdict n'arrive jamais sur votre serveur | Pas d'endpoint de webhook pour ce mode, ou il répond une erreur | Console → Webhooks : vérifiez l'endpoint et son journal de livraisons. Les endpoints de test et réels sont distincts |
| « Service momentanément indisponible » | Clé réelle et portefeuille vide (`insufficient_balance`) | Rechargez dans la console (Portefeuille) |

Toujours bloqué : la page Journaux de la console liste chaque appel de votre
clé et de vos sessions, avec son code d'erreur.
