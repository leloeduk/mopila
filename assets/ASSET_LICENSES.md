# Textures et modèles 3D de Mopila — sources et licences

Vérifié le 8 décembre 2026. Tous les fichiers ci-dessous peuvent être livrés dans l'application
(web, Android, PWA), y compris en usage commercial. Aucune attribution n'est obligatoire ; les crédits
sont donnés par courtoisie.

## assets/textures/

| Fichier | Rôle dans la ville | Source | Licence |
|---|---|---|---|
| `asphalte.jpg` | routes goudronnées | Free Stylized — *Asphalt_01* (zone sans marquage, rendue raccordable, 1024 px) | Custom CC0 Free Stylized |
| `toit_tole.jpg` | toits en tôle ondulée (teintés par bâtiment) | *corrugated_metal_01_4k.zip* — même format que les packs Free Stylized, mais absent de leur liste publique : à confirmer sur freestylized.com (désaturée, 512 px) | Custom CC0 Free Stylized |
| `facade.jpg` | façades enduites avec fenêtre (teintées par bâtiment) | Free Stylized — *Plaster_Wall_04* + fenêtre dessinée par Mopila | Custom CC0 Free Stylized |
| `sol_sable.jpg`, `plage.jpg` | sol sableux, plages | généré par Mopila (`tool/procedural_textures.py`) | création originale du projet |
| `piste_laterite.jpg` | rues non goudronnées | généré par Mopila | création originale du projet |
| `herbe.jpg`, `parc.jpg`, `terrain_sport.jpg` | herbe, parcs, terrains de sport | généré par Mopila | création originale du projet |
| `paves.jpg` | parkings, places | généré par Mopila | création originale du projet |
| `ocean.jpg` | mer, plans d'eau | généré par Mopila | création originale du projet |

## assets/models/

| Fichier | Rôle | Source | Licence |
|---|---|---|---|
| `lifebuoy.glb` | bouées sur poteaux le long du front de mer (villes côtières : Pointe-Noire) | Poly Haven — *Lifebuoy*, par Hank Kaamura (converti du .blend 4K, textures 512 px) | CC0 |
| `lelo.glb` | personnage | voir `MODEL_LICENSE.txt` | CC0 |
| `palmier.glb` | cocotiers des rues (instanciés à la place des palmiers en boules) | modélisé par Mopila dans Blender (`tool/blender/make_props.py`), palmes découpées dans une texture générée | création originale du projet |
| `lampadaire.glb` | lampadaires à double crosse le long des grands axes | modélisé par Mopila dans Blender (`tool/blender/make_props.py`) | création originale du projet |
| `obelisque.glb` | obélisque noir et son bassin, rond-point de la gare CFCO (Pointe-Noire) | modélisé par Mopila dans Blender (`tool/blender/make_props.py`), d'après photos | création originale du projet |

| `immeuble_courbe.glb`, `tour_mayombe.glb`, `tour_verre_bleue.glb`, `immeuble_verre_vert.glb` | grands immeubles du centre-ville, posés sur les emprises OSM des bâtiments hauts | modélisés par Mopila dans Blender (`tool/blender/make_city_models.py`), d'après photos, sans logo ni marque | création originale du projet |
| `bus_ligne.glb`, `camion_conteneur.glb`, `moto_taxi.glb`, `velo.glb` | autocars, camions porte-conteneurs, motos et vélos du trafic | modélisés par Mopila dans Blender (`tool/blender/make_city_models.py`), sans logo ni marque | création originale du projet |
| `voiture_auto_ecole.glb` | voiture d'auto-école du joueur (caisse ; roues, feux et panneau ajoutés par le jeu) | modélisée par Mopila dans Blender (`tool/blender/make_school_car.py`), sans logo ni marque | création originale du projet |
| `hotel_balcons.glb`, `immeuble_turquoise.glb`, `mairie.glb`, `train_cfco.glb` | grand hôtel à balcons, bureaux en verre turquoise, hôtel de ville, train CFCO derrière la gare | modélisés par Mopila dans Blender (`tool/blender/make_monuments.py`), d'après photos, sans logo ni marque | création originale du projet |

`assets/textures/bordure_rouge_blanc.png` (bordures rouge et blanc des îlots de ronds-points) est générée
par le même script : création originale du projet.

## Ce que disent les licences

- **Free Stylized** (freestylized.com) : licence « Custom CC0 ». Usage commercial et non commercial
  libre, attribution appréciée mais non obligatoire. Interdit : redistribuer les textures elles-mêmes
  sous un autre nom ou dans un kit / pack d'assets.
- **Poly Haven** (polyhaven.com/license) : CC0. Usage libre, y compris dans un produit vendu.
- **Textures générées** : créées par le script du projet, sans source extérieure.

## Vérifiés, utilisables, mais pas ajoutés

- Free Stylized *Bricks_Wall_13*, *Bricks_Wall_17*, *Stones_Wall_06*, *rubber_floor_01* : style cartoon
  (pierres avec cactus, briques en bois, marquage « L33 »), ne collent pas au rendu réaliste de la ville.
- TextureCan *Asphalt 0004* (CC0, 1K + .sbsar) : lignes jaunes peintes intégrées. Le .sbsar permet de
  régler les marquages dans Substance Player / Painter si besoin un jour.
- ambientCG *OfficeCeiling002* (CC0) : plafond de bureau, sans usage dans une ville vue de la route.

## Écartés (ne pas mettre dans l'application)

- Textures **aiTextured** (fichiers `*_8k_tile.png`, `aitexture-stone-*`) : la licence aiTextured FCL v1.1
  n'autorise les jeux et apps que si les textures y sont intégrées sans pouvoir être extraites comme
  fichiers. Une app web livre ses images comme fichiers téléchargeables : ces textures ont donc été
  remplacées par des textures générées.
- Photos de routes (`asphalt-with-different-arrows.jpg`, `high-view-motorway-...jpg`, etc.) : photos en
  perspective, inutilisables comme textures, et licence non établie.

## Modèles générés (Higgsfield, Hyper3D Rodin Gen-2.5 Fast)

Générés pour Mopila le 11/12/2026 à partir de descriptions écrites (aucune photo tierce utilisée comme texture).
Chargés par `lib/drive/glb_models.dart` ; facultatifs (sans eux, le jeu garde ses modèles en primitives).

| Fichier | Contenu |
|---|---|
| `assets/models/taxi_berline_pointe_noire.glb` | Taxi berline bleu ciel et blanc de Pointe-Noire (~20 000 triangles, PBR) |
| `assets/models/foula_foula_pointe_noire.glb` | Minibus « foula-foula » bleu à bande jaune (~20 000 triangles, PBR) |
| `assets/models/gare_cfco.glb` | Gare CFCO de Pointe-Noire, interprétation (~20 000 triangles, PBR) |
