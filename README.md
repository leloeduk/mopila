# Mopila — permis de conduire 3D au Congo

Apprendre à conduire et passer un permis B d'entraînement, en français ou en anglais.
Flutter + flutter_scene (3D), installable en PWA.

## Lancer

```sh
flutter run --enable-flutter-gpu -d chrome
# version web optimisée, servie localement
flutter run -d web-server --web-port 8765 --release --enable-flutter-gpu
```

## Déployer (PWA)

En ligne sur **https://mopila-fd7a6.web.app** (Firebase Hosting).

```sh
python tool/deploy_web.py           # build + tampon du service worker + déploiement (hosting + règles)
python tool/deploy_web.py --dry     # build + tampon, sans déployer
```

Ne pas déployer avec `flutter build web` + `firebase deploy` seuls : le script donne à chaque version son propre
cache hors ligne (sinon les téléphones gardent l'ancienne police d'icônes, et des icônes disparaissent) et liste
les fichiers (shaders, polices) téléchargés en arrière-plan dès l'installation.

Installer l'app :
- **Android** (Chrome) et **ordinateur** (Chrome / Edge) : bannière « Installer Mopila », ou menu ⋮ → *Installer l'application*.
- **iPhone / iPad** (Safari) : bouton *Partager* → *Sur l'écran d'accueil*.

Le hors-ligne est géré par `web/sw.js` (le service worker Flutter est désactivé dans `web/flutter_bootstrap.js`).
Connexion Google : popup dans le navigateur, redirection dans la PWA installée sur iOS ; sur le domaine
`*.web.app`, `authDomain` devient le domaine de l'app pour que la redirection fonctionne sous Safari.

## Compte et gamification

- **Connexion** : e-mail / mot de passe ou Google (Firebase Auth), ou « Continuer sans compte » (progression sur l'appareil).
  À la première connexion, la progression invité est reprise dans le compte.
- **XP et niveaux** : de « Piéton » à « Légende de la route ». XP pour chaque bonne réponse, exercice réussi,
  STOP parfait, virage signalé, 100 m parcourus, étape validée.
- **15 badges** (Sans faute 40/40, Roi du créneau, Pro du STOP, Oiseau de nuit, Permis obtenu…).
- **Série quotidienne** 🔥 (bonus d'XP croissant) et **3 défis du jour**, les mêmes pour tous.
- **Classement** en ligne (Firestore), visible des élèves connectés.

### Activer Firebase (une seule fois)

Sans cette étape l'app fonctionne en mode invité.

1. Crée un projet sur https://console.firebase.google.com, active **Authentication** (fournisseurs
   *E-mail/Mot de passe* et *Google*) et **Firestore**.
2. À la racine du projet :
   ```sh
   dart pub global activate flutterfire_cli
   flutterfire configure --platforms=web,android
   ```
   Cela remplace `lib/firebase_options.dart` et ajoute `android/app/google-services.json`.
3. Publie les règles de sécurité : copie `firestore.rules` dans la console (Firestore → Règles)
   ou `firebase deploy --only firestore:rules`.
4. Pour Google sur le web, ajoute ton domaine dans Authentication → Paramètres → Domaines autorisés.
   Pour Android, ajoute l'empreinte SHA-1 de ta clé (`cd android && ./gradlew signingReport`).

## Les trois étapes

1. **Code de la route** : QCM de 40 questions tirées au hasard, 30 s par question, réussite à 35 bonnes réponses.
   Mode révision par thème avec la correction expliquée. Panneaux dessinés en code (convention de Vienne).
2. **Plateau** : démarrage et arrêt de précision, marche arrière en ligne droite, créneau. Plots, trottoir et voitures garées.
3. **Examen en ville** dans les vraies rues de la ville choisie (OpenStreetMap). Un inspecteur virtuel guide jusqu'à un lieu réel
   (gare, palais de justice, banque, école…) et relève les fautes :
   - éliminatoires : feu rouge, STOP sans arrêt complet, sens interdit, collision ;
   - graves (3 points) : refus de priorité, priorité à droite, circulation à gauche, mauvais clignotant, choc contre un mur, grand excès de vitesse ;
   - légères (1 point) : clignotant oublié, feu orange, petit excès de vitesse, trottoir.
   Réussite : aucune faute éliminatoire, 5 points au plus, destination atteinte.

Chaque étape se débloque quand la précédente est réussie ; la progression est enregistrée sur l'appareil.
Une **conduite libre** en ville permet de s'entraîner sans être noté.

Trafic : taxis bleu et blanc, minibus, voitures, camions et motos. Ils suivent leur voie, respectent feux, STOP
et cédez-le-passage, gardent leurs distances et mettent leurs clignotants.

## Commandes

| Action | Clavier | Tactile |
|---|---|---|
| Accélérer / freiner | ↑ / ↓ ou Espace | boutons vert / orange |
| Tourner | ← → (A/Q, D) | flèches |
| Marche arrière / avant | R | bouton D/R |
| Clignotant gauche / droit | J / L | ◀ ▶ |
| Feux de détresse | K | — |
| Caméra (poursuite, capot, dessus) | C ou V | bouton caméra |
| Pause | Échap / P | bouton pause |

Paramètres d'URL (tests) : `?stage=code|plateau|city|free|taxi|trip|map|plan|trips|courses|lesson|pro`,
`&city=brazzaville`, `&autostart`, `&time=dusk|night`, `&cam=aerial`.

## Villes, routes nationales et carte

Villes en 3D (Congo) : Pointe-Noire, Brazzaville, Dolisie, Kinkala (Pool) ; (RDC) : Kinshasa, Matadi, Lubumbashi.
`tool/fetch_city.py` télécharge les données OpenStreetMap (Overpass) et appelle `tool/osm_to_city.py`
(routes, sens uniques, feux, STOP/cédez-le-passage déduits, bâtiments, eau, arbres, lieux) :

```sh
python tool/fetch_city.py             # toutes les villes absentes de assets/city
python tool/fetch_city.py kinshasa    # une ville (re-téléchargée)
```

N'importe quelle ville du monde marche : ajouter une entrée dans `CITIES` (`tool/fetch_city.py`) et dans
`cities` (`lib/world/regions.dart`, avec `hasMap: true`).

**Pointe-Noire en entier.** Toute la commune (Lumumba, Mvoumvou, Tié-Tié, Loandjili, Mongo-Mpoukou, Ngoyo,
environ 18 × 19 km) est téléchargée en plusieurs morceaux puis découpée en tuiles de 400 m :

```sh
pip install shapely mapbox_earcut numpy   # une fois
python tool/fetch_city.py pointe_noire    # environ 20 à 40 min selon les serveurs Overpass
```

`assets/city/pointe_noire.json` garde les routes, feux, STOP, zones, mer et lieux ; les bâtiments et les arbres
vont dans `assets/city/pointe_noire/<x>_<z>.json`. En conduite, `CityWorld.stream()` construit les tuiles à moins
de 650 m de la voiture (une par image) et retire celles au-delà de 900 m ; les examens partent du centre-ville
(`HOME` dans `fetch_city.py`) vers des lieux atteignables. Si le téléchargement s'interrompt, relancer la même
commande : les morceaux déjà reçus sont gardés. Les autres villes restent en un seul fichier.

Routes nationales (`lib/world/regions.dart`, `corridors`) : RN1 Pointe-Noire → Brazzaville, RN2 Brazzaville → Ouesso,
RN1 Kinshasa → Matadi → Boma, Lubumbashi → Likasi → Kolwezi. Chaque étape (ville à ville) est générée en 3D par
`lib/world/road_trip.dart` : ville de départ, route nationale en savane ou en forêt, village à mi-chemin, ville d'arrivée,
limitations 50/80 km/h ; distances réelles raccourcies.

## Modules

- **Carte** (`lib/ui/world_map_page.dart`) : Congo et RDC, villes, routes nationales ; plan 2D de chaque ville
  (`city_plan_page.dart`) avec recherche de lieux et « y aller en voiture ».
- **Cours** (`lib/content/lessons.dart`) : 8 leçons + 5 leçons pro, quiz de vérification, pratique (code ou conduite).
- **Conduite pro** (`lib/ui/pro_page.dart`) : missions taxi, livraison, bus notées sur la sécurité et le confort
  (freinages brusques, virages trop rapides) ; espace entreprise (`lib/services/company.dart`) : une entreprise crée un
  code, ses chauffeurs le rejoignent, elle suit leurs résultats (`companies/{code}/drivers/{uid}` dans Firestore).
- **Panneaux publicitaires** dans la ville 3D (`lib/world/billboards.dart`) : messages de sécurité routière et
  emplacements « Votre pub ici » (`adSlots`) pour des partenaires.

Textures de la ville (`assets/textures/`, JPG 512–1024 px) : sol sableux et pistes en latérite comme à Pointe-Noire,
asphalte, herbe, pavés, océan, façades enduites et toits en tôle ondulée. Chargées par `DriveMaterials.loadTextures()`
(`lib/drive/city_world.dart`) ; si elles manquent, la ville garde ses couleurs unies. Les textures de sol, d'herbe,
de pavés et d'océan sont générées par `python tool/procedural_textures.py` (raccordables, sans licence tierce).
Bouées de sauvetage (`assets/models/lifebuoy.glb`) sur le front de mer des villes côtières.
Sources et licences de chaque fichier : `assets/ASSET_LICENSES.md`.

Données © les contributeurs OpenStreetMap, licence ODbL.

## Structure

- `lib/main.dart`, `lib/app_state.dart` : application, langue, progression.
- `lib/ui/` : accueil, examen du code, écran de conduite (HUD, mini-carte, commandes tactiles), carte, cours, pro.
- `lib/world/` : pays, villes, routes nationales, générateur d'étapes, panneaux publicitaires.
- `lib/services/` : connexion, synchronisation, entreprises, préchargement en arrière-plan.
- `lib/exam/` : banque de questions bilingue, panneaux.
- `lib/drive/` : moteur de conduite (`drive_game.dart`), carte (`city_map.dart`), ville 3D (`city_world.dart`),
  trafic (`traffic.dart`), inspecteur (`city_exam.dart`), plateau (`plateau.dart`).
- `lib/game/builders.dart` : modèles 3D des véhicules.
- `web/sw.js`, `web/manifest.json` : PWA hors ligne.
