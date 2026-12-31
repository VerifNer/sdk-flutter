# Référence

[← README](../README.fr.md) · [English](reference.md) · **Français**

- [Paramètres](#paramètres) : [vos couleurs et vos polices](#vos-couleurs-et-vos-polices), [galerie](#galerie)
- [Erreurs affichées dans l'application](#erreurs-affichées-dans-lapplication)
- [Utilisation sans interface](#utilisation-sans-interface)
- [Lecture de la puce NFC](#lecture-de-la-puce-nfc-facultatif)
- [Données et vie privée](#données-et-vie-privée)
- [Ce que le SDK fait pour vous](#ce-que-le-sdk-fait-pour-vous)

## Paramètres

Les paramètres de `VerifNerFlow` :

| Paramètre | Type | Défaut | Description |
|---|---|---|---|
| `sessionId` | `String` | obligatoire | L'`id` de la session |
| `clientToken` | `String` | obligatoire | Le `client_token` de la session |
| `apiUrl` | `String` | obligatoire | `https://api.verifner.com` |
| `lang` | `Lang` | `Lang.fr` | `Lang.fr` ou `Lang.en`. L'écran d'accueil a aussi un sélecteur |
| `documentType` | `DocumentType?` | | `DocumentType.cni` ou `.passport` : saute le choix du document |
| `selfie` | `bool` | `true` | Demander un selfie |
| `theme` | `ThemeChoice` | `.auto` | `.light`, `.dark` ou `.auto`, qui suit le téléphone |
| `appearance` | `Appearance?` | celles de VerifNer | Vos couleurs et vos polices, sur toutes les offres : voyez [Vos couleurs et vos polices](#vos-couleurs-et-vos-polices) |
| `autoCapture` | `bool` | `false` | Les photos du document se prennent seules une fois nettes et stables. Par défaut la personne appuie sur un déclencheur qui s'allume quand la vue est bonne |
| `precheck` | `bool` | `true` | Sur « Vérifiez la photo », le modèle de vision de VerifNer dit quoi corriger (mauvais côté, document coupé, reflet…). Un conseil, jamais bloquant. Il reçoit une copie allégée de la photo (1024 px au plus, qualité 0,6), et dès qu'un contrôle reste sans réponse 7 s les suivants sont sautés, pour qu'une connexion lente garde sa bande passante pour l'envoi |
| `liveness` | `bool` | `true` | Après le selfie, la personne tourne la tête à gauche et à droite dans un ordre au hasard (environ 6 s) pendant que la caméra prend de petites images, envoyées avec le selfie pour le contrôle de présence de l'API : une photo imprimée ou un écran ne peut pas suivre. Demande le selfie |
| `faceModel` | `String?` | `builtinFaceModel` | Le détecteur de visage du selfie : la caméra demande un seul visage, assez près, centré dans l'ovale. `builtinFaceModel` utilise la cascade fournie dans le paquet (aucun téléchargement) ; une URL en charge une autre (abandonnée après 10 s) ; `null` ne garde que les contrôles de netteté et de lumière. Une cascade qui ne se charge pas retire simplement les contrôles du visage |
| `country` | `String?` | Niger | Le pays émetteur choisi au départ, en alpha-3 (`'SEN'`) ou alpha-2 |
| `countries` | `List<String>?` | tous les pays | Les pays parmi lesquels la personne choisit. Le passeport est proposé pour chacun, la carte d'identité seulement là où VerifNer la lit (Niger, Mali, Burkina Faso, Sénégal, Côte d'Ivoire, Ghana). Avec un seul pays, le choix n'est pas affiché |
| `flags` | `String?` | `defaultFlagsUrl` | Adresse de base des drapeaux ronds (`<url>/sn.svg`, cdn.verifner.com par défaut), ou `null` pour le code du pays dans un disque |
| `nfc` | `NfcPolicy` | `.off` | Après les photos du document, lire sa puce en NFC et l'envoyer avec elles : `.optional` ou `.required`. Demande le paquet `verifner_flutter_nfc` ([doc/nfc.md](nfc.md), en anglais). Voyez [Lecture de la puce NFC](#lecture-de-la-puce-nfc-facultatif) |
| `showVerdict` | `bool` | `false` | Afficher le verdict (vérifié, en cours d'examen, non confirmé), jamais ses raisons. Par défaut : « Vérification envoyée » |
| `pickImage` | `Future<ImageFile?> Function()?` | | Proposer la galerie pour les photos du document (jamais le selfie). Voyez [Galerie](#galerie) |
| `onComplete` | `ValueChanged<VerificationResult?>?` | | `id`, `verdict`, `score`, `documentType`, `latency`, `createdAt` ; ou null quand les photos sont passées mais que la réponse s'est perdue |
| `onError` | `ValueChanged<VerifNerFlowError>?` | | Une erreur affichée à la personne : `code` et le `message` qu'elle a lu |
| `onStep` | `ValueChanged<FlowStep>?` | | `intro`, `document`, `prepare`, `front`, `back`, `chip`, `selfie`, `review`, `uploading`, `result`, `error` |
| `onExit` | `VoidCallback?` | | Ajoute un bouton fermer sur le premier écran (en haut à gauche, à la place du retour des écrans suivants), sur le dernier écran et sur les erreurs, et gère le retour sur le premier écran |

Le parcours lit la session une fois. Pour une autre session, construisez un
nouveau parcours, par exemple avec `key: ValueKey(sessionId)`. Il remplit la
place qu'on lui donne et se tient lui-même à l'écart des barres système :
affichez-le comme une route à part, comme à
l'[étape 4](integration.fr.md#étape-4--afficher-le-parcours).

### Vos couleurs et vos polices

`appearance` met le parcours aux couleurs et aux polices de votre
application. Toute couleur omise garde celle de VerifNer ; `darkColors`
remplace `colors` dans le thème sombre.

```dart
VerifNerFlow(
  // …
  theme: ThemeChoice.dark,
  appearance: const Appearance(
    colors: AppearanceColors(
      accent: Color(0xfff5a524),        // boutons, progression, sélection, guides de la caméra
      onAccent: Color(0xff15120a),      // texte sur l'accent ; omis, blanc ou presque noir, le plus lisible
      background: Color(0xff0c0d10),
      surface: Color(0xff16181d),       // cartes, conseils
      border: Color(0xff23262e),
      text: Color(0xffeceef1),
      textSecondary: Color(0xff9aa1ab),
      textMuted: Color(0xff6f7682),
    ),
    fontFamily: 'Inter',                // une famille déclarée dans votre pubspec.yaml
    headingFontFamily: 'Space Grotesk', // titres des écrans ; fontFamily si omise
  ),
)
```

Sans `fontFamily`, le parcours est en Figtree, livrée avec le paquet
(SIL Open Font License 1.1). Il dessine deux graisses : 500 pour les titres
et les boutons, 400 pour tout le reste. Flutter choisit chaque graisse
parmi les fichiers de la famille : déclarez 400 et 500 sous une seule
famille dans `pubspec.yaml`. Le logo, les textes et la forme des boutons
viennent de la personnalisation de la console (offre Entreprise), envoyée
avec la session ; vos couleurs s'appliquent par-dessus sa couleur. Sans logo
ni nom public de personnalisation, l'écran d'accueil montre une
illustration en haut.

### Galerie

Le paquet n'ajoute aucun sélecteur de photos : proposez la galerie avec
celui de votre application, par exemple
[`image_picker`](https://pub.dev/packages/image_picker) :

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

Le parcours recadre et compresse une copie de la photo choisie ; il ne
supprime jamais le fichier donné par le sélecteur.

## Erreurs affichées dans l'application

| `code` | Cause | Ce que voit la personne |
|---|---|---|
| `unreadable`, `not_an_image`, `extraction_failed` | Photo trop floue ou illisible (422) | Un bouton pour reprendre la photo. La session reste utilisable |
| `session_expired`, `session_completed`, `session_invalid` | Session plus vieille que sa durée de vie, déjà utilisée, ou jeton invalide | Recommencer : ouvrez une nouvelle session |
| `insufficient_balance` | Clé réelle, le portefeuille prépayé est vide (402) | Réessayer plus tard |
| `network` | Pas de connexion après trois essais | Un bouton pour renvoyer (les mêmes photos) |
| `camera_denied`, `camera_unavailable` | Pas d'autorisation ou pas de caméra | Réessayer, et un bouton vers les réglages du téléphone |
| `capture_failed`, `file_unreadable` | La photo n'a pas pu être prise, ou le fichier choisi lu | Réessayer |
| `service_busy` | VerifNer est surchargé (503) ; le SDK a déjà attendu environ 30 s | Un bouton pour renvoyer (les mêmes photos) |
| `business_verification_required` | La vérification de l'organisation elle-même n'est pas terminée (mode réel) | Réessayer plus tard |
| `unauthorized` | Le jeton client ne correspond pas à la session | Recommencer : ouvrez une nouvelle session |
| `insecure_api_url` | Une version release a reçu une `apiUrl` en `http://` ; rien n'a été envoyé | Utilisez l'adresse `https://` (`http://` ne marche qu'en debug) |
| `http_<status>` | Toute autre erreur de l'API sans code propre | Un bouton pour renvoyer |

De nouveaux codes peuvent s'ajouter : gardez un cas par défaut quand vous
testez `code`.

## Utilisation sans interface

Le client de l'API marche sans les écrans, pour les applications qui
construisent les leurs :

```dart
final vn = VerifNerClient(
    apiUrl: apiUrl, sessionId: sessionId, clientToken: clientToken);

final session = await vn.session();       // mode, statut, personnalisation, entraînement
final issue = await vn.precheck(          // PrecheckAnswer.ok, un problème, ou null
    front, DocumentType.cni, Side.front);
final key = await vn.mrzKey(back);        // la clé de la puce lue dans la MRZ, ou null

final stop = Completer<void>();
final out = await vn.verify(
  UploadFiles(front: front, back: back, selfie: selfie), // ImageFile, JPEG sur le disque
  options: UploadOptions(
    onProgress: (f) {},                   // de 0 à 1
    onRetry: (attempt, reason) {},        // RetryReason.network ou .busy
    abortTrigger: stop.future,            // le compléter arrête l'envoi et ses nouveaux essais
  ),
);
switch (out) {
  case VerifySent(:final result): result?.verdict;
  case VerifyFailed(:final error): error.code;
}
vn.close();
```

`precheck` répond null quand il abandonne après 7 s ; passez `onTimeout`
pour savoir que la liaison est lente. Tant que VerifNer répond 503, `verify`
attend et réessaie (`busyAttempts`, 6 par défaut, `busyWait`, 5 s par
défaut) : environ 30 s en tout.

`verify` réessaie après une réponse 5xx ou une connexion coupée (1 s, 2 s ;
trois essais en tout) et ne réessaie jamais après une 4xx. Il n'a pas de
limite de temps fixe, car une connexion lente peut mettre des minutes et
arriver quand même : un essai est abandonné quand il n'envoie plus rien
pendant 30 s (`stallTimeout`) ou après 5 minutes en tout (`maxUploadTime`).
Une fois la progression à 100 %, seules les 5 minutes comptent, car les
octets peuvent encore attendre dans les tampons du téléphone ;
`responseTimeout` fixe une attente plus courte de la réponse si vous le
souhaitez. Si un nouvel essai trouve la session déjà terminée, l'essai
précédent est passé et seule sa réponse s'est perdue : `verify` renvoie
`VerifySent` avec un résultat null. Compléter `abortTrigger` arrête un envoi
et ses nouveaux essais ; `verify` lève alors `VerifNerAbortedException`.
`session()` lève `VerifNerApiException` (`code`, `status`) sur une erreur de
l'API et `VerifNerNetworkException` quand l'API est injoignable. Envoyez des
JPEG d'environ 1600 px sur le grand côté : le parcours recadre et compresse
ses propres photos de la même façon.

## Lecture de la puce NFC (facultatif)

Les passeports et les cartes d'identité à puce portent une copie de leurs
données signée par l'État émetteur. Avec le paquet `verifner_flutter_nfc`
dans l'app, ajoutez un paramètre :

```dart
VerifNerFlow(/* … */ nfc: NfcPolicy.optional) // ou NfcPolicy.required
```

Après les photos du document, le parcours demande alors à la personne de
poser le téléphone sur le document, lit la puce et l'envoie avec les photos ;
l'API vérifie la signature de l'État. Jamais pour l'ancienne CNI en papier,
qui n'a pas de puce. Le parcours examine le téléphone lui-même : on ne
demande jamais à la personne s'il a le NFC.

| Téléphone | `.optional` | `.required` |
|---|---|---|
| NFC activé | étape de la puce ; la personne peut continuer sans la puce | étape de la puce, sans contournement |
| NFC désactivé (Android) | « Activez le NFC », un bouton vers les réglages ; l'étape continue d'elle-même une fois le NFC activé ; ou continuer sans | la même chose, sans pouvoir continuer |
| Pas de lecteur NFC | pas d'étape de la puce : photos seules | « Ce téléphone ne peut pas lire la puce », avec un bouton fermer quand `onExit` est donné |

L'étape de la puce dit où le téléphone lit (le milieu du dos sur Android, le
haut d'un iPhone) et où se trouve la puce (la couverture d'un passeport, le
centre de la carte). Après trois lectures ratées, continuer sans la puce
devient le bouton principal (`.optional`), ou un conseil de faire glisser le
téléphone ou de retirer sa coque s'affiche (`.required`). Une puce qui
refuse la clé rouvre la clé pour vérification.

Le choix de la personne n'est pas la décision : avec `.optional`, votre
serveur ou une règle Flux décide de ce que vaut une vérification sans
`chip_authenticity`.

Le lecteur est un paquet à part, `verifner_flutter_nfc` : une app qui ne
l'ajoute pas n'a ni bibliothèque NFC ni permission NFC. Son ajout (plus
quelques lignes par plateforme et la capacité NFC sur iOS), l'utilisation
sans interface et son état sont dans [doc/nfc.md](nfc.md) (en anglais).

## Données et vie privée

Ce qui quitte le téléphone, et seulement vers `apiUrl`, avec le jeton client
de la session :

- les photos du document (recto, et verso pour une carte), recadrées et
  compressées ;
- le selfie et, avec `liveness`, jusqu'à douze petites images (320 px) du
  mouvement de tête ;
- avec `nfc`, les fichiers lus dans la puce (EF.SOD, DG1, DG2), tels quels ;
- avec `precheck`, une copie plus petite de chaque photo du document, que
  VerifNer contrôle et ne conserve pas.

Ce qui reste sur le téléphone : les photos que le parcours écrit dans le
cache privé de l'application (les clichés de la caméra, les envois
recadrés, les copies du contrôle). Il supprime chacune dès qu'il n'en a plus
besoin, et tout à la fermeture du parcours ; les copies recadrées laissées
par une application tuée sont supprimées au démarrage suivant. Les images du
mouvement de tête et l'aperçu de la caméra ne touchent jamais le disque.
Aucune autre application ne peut lire le cache privé.
L'[évaluation de sécurité](security/masvs.md) (en anglais) donne les détails.

Le SDK n'envoie ni statistiques, ni rapports de plantage, ni identifiants de
l'appareil, et n'appelle aucun autre serveur. Les drapeaux du choix du pays
viennent de cdn.verifner.com sauf si `flags` dit autre chose, et
`faceModel` ne télécharge rien sauf si vous lui donnez une URL. La ligne de
consentement renvoie vers votre politique de confidentialité quand la
personnalisation de la console en fixe une. Ce que VerifNer conserve, et
combien de temps, est dans la
[référence sur la conservation des données](https://docs.verifner.com/reference/data-retention).

## Ce que le SDK fait pour vous

- **Conseils de qualité en direct**, plusieurs fois par seconde : la zone
  sous le guide est notée pour la netteté (variance du laplacien), les
  reflets et l'obscurité, avec les mêmes seuils que le SDK web et le contrôle
  de flou de l'API, lus directement dans les images de la caméra. Le
  déclencheur s'allume en vert quand la vue est propre et stable ; il marche
  de toute façon après 8 s, pour qu'aucun téléphone ne soit jamais bloqué.
- **Contrôle de la photo** sur l'écran de vérification : le modèle de vision
  de VerifNer dit ce qui ne va pas (« C'est le verso : photographiez le
  recto »). Environ 2 s, jamais bloquant, ni conservé ni facturé.
- **Recadrage** sur le guide avec une petite marge, **redimensionnement** à
  1600 px sur le grand côté, **JPEG** de qualité 0,85 descendue jusqu'à 0,6
  pour tenir dans environ 300 Ko, avec les bibliothèques d'images natives du
  téléphone.
- **Nouveaux essais** sur les mauvais réseaux, avec la progression pendant
  l'envoi.
- **Le retour** remonte les écrans.
