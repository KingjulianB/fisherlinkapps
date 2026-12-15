# Fisher Link Capture - app compagnon iOS (LiDAR)

App compagnon pour [ha-addon-peche](https://github.com/KingjulianB/ha-addon-peche) :
capture une photo de poisson, mesure sa longueur réelle via le LiDAR
(sans objet de référence dans le cadre), puis appelle le serveur
existant pour identifier l'espèce et estimer le poids par allométrie
(`W = a × L^b`). Le carnet de pêche (sorties, dépenses, équipe…) reste
dans l'app web - cette app ne fait QUE la capture + mesure.

## Prérequis

- Un Mac avec **Xcode 15+**
- Un **iPhone 12 Pro ou plus récent** (modèle "Pro" - c'est le LiDAR qui
  manque sur les modèles non-Pro, pas la puce) pour tester réellement la
  mesure de profondeur. Le simulateur iOS n'a pas de caméra/LiDAR - vous
  ne pourrez tester que sur un appareil physique.
- Le serveur `ha-addon-peche` déjà déployé et accessible en HTTPS
  (Cloudflare Tunnel, comme documenté dans son propre README).

## Créer le projet Xcode

Ces fichiers `.swift` sont fournis en dehors de tout projet Xcode
généré (pour éviter de committer un `.xcodeproj` fragile écrit à la
main sans avoir pu le tester). Pour démarrer :

1. Xcode → **File → New → Project… → iOS → App**
2. Nom : `FisherLinkCapture` - Interface : **SwiftUI** - Langage : **Swift**
3. Supprimez les fichiers `ContentView.swift` et
   `FisherLinkCaptureApp.swift` générés par défaut
4. Glissez tous les fichiers de ce dossier (`ios/FisherLinkCapture/*.swift`)
   dans le projet Xcode (cochez "Copy items if needed")
5. Dans les réglages de la cible (**Signing & Capabilities**), renseignez
   votre équipe de développement Apple pour pouvoir installer sur un
   appareil physique

## Configuration requise avant de builder

- **`Info.plist`** : ajoutez la clé `NSCameraUsageDescription` (chaîne,
  ex: "Utilisée pour photographier et mesurer les poissons pêchés.") -
  obligatoire, sinon l'app plante à l'ouverture de la caméra.
- **`APIClient.swift`** : remplacez `baseURL` par l'URL réelle de votre
  serveur (le sous-domaine Cloudflare Tunnel de votre add-on, ex.
  `https://peche.votredomaine.com`).
- **Version iOS minimale** : réglez le "Minimum Deployments" du projet
  sur **iOS 15** (le code réseau utilise `async`/`await` sur
  `URLSession`, disponible depuis iOS 15 - ARKit scene depth suffirait
  seul avec iOS 14, mais en pratique n'importe quel iPhone Pro 12+
  tourne largement sous iOS 15+ aujourd'hui).

## Piège ATS (App Transport Security) si vous testez en HTTP local

iOS bloque par défaut les requêtes réseau non-HTTPS. Si vous testez
contre le serveur en HTTP direct sur le réseau local (sans passer par
le tunnel Cloudflare, ex. `http://192.168.1.50:3000`), l'app échouera
silencieusement. Deux options : testez toujours via l'URL HTTPS du
tunnel Cloudflare (recommandé, comportement identique à la prod), ou
ajoutez une exception ATS ciblée dans `Info.plist` pour cette IP
précise le temps du développement local (ne faites pas d'exception
globale `NSAllowsArbitraryLoads`).

## Comment ça mesure la longueur (sans objet de référence)

Voir les commentaires dans `ARDepthMeasurer.swift` pour le détail. En
résumé : ARKit donne, pour chaque pixel de l'image caméra, la distance
réelle (mètres) captée par le LiDAR. En combinant cette profondeur avec
les paramètres intrinsèques de la caméra (focale, centre optique -
fournis par ARKit, propres à chaque appareil), on "déprojette" un point
2D tapé à l'écran en un vrai point 3D dans l'espace. La distance entre
les deux points tapés (museau, queue) donne la longueur réelle, quelle
que soit la distance ou l'angle de prise de vue.

## Flux de l'app

1. Connexion (même compte que l'app web)
2. Viser le poisson, taper museau puis queue → longueur affichée
3. "Identifier l'espèce et estimer le poids" → photo envoyée à
   `/api/identify-photo` (espèce), puis `/api/estimate-weight` (poids
   via la longueur mesurée) sur le serveur existant
4. Résultat affiché : espèce, confiance, poids (marqué "indicatif" tant
   que les coefficients a/b n'auront pas été vérifiés - voir
   `ha-addon-peche/planning/discrepancies.md`)

## Ce qui n'est PAS encore fait

- Pas d'écriture dans le carnet de pêche (`/api/trips`) depuis cette
  app - le résultat est juste affiché à l'écran pour l'instant. À
  ajouter une fois le flux de mesure validé sur le terrain.
- Pas de gestion de session persistante (le token de connexion n'est
  pas sauvegardé - à refaire à chaque lancement de l'app pour l'instant).
- Pas testé sur un appareil réel (rédigé sans accès à Xcode/un iPhone
  LiDAR depuis cette session) - attendez-vous à devoir corriger des
  détails à la première compilation.
