# Pack audio Mopila — guide d’intégration IA

## Objectif

Intégrer automatiquement tous les sons et musiques de l’application **Mopila**, jeu éducatif pour apprendre la conduite et le code de la route au Congo, notamment à Pointe-Noire et Brazzaville.

Slogan de l’application : **Mopila — Mayele na nzila, kimia na bomoi !**

## Installation

Copier le dossier `assets/` à la racine du projet du jeu. Conserver exactement cette arborescence :

```text
assets/audio/music/
assets/audio/ui/
assets/audio/driving/
assets/audio/road_safety/
```

Le fichier `audio_manifest_mopila.json` contient les noms, chemins, événements et volumes recommandés.

## Règles générales pour l’IA

1. Charger les six musiques comme une catégorie `Music` et les effets WAV comme une catégorie `SFX`.
2. Ne jouer qu’une seule musique de fond à la fois.
3. Faire un fondu de 800 ms lors du changement de musique.
4. Boucler `main_menu`, `navigation`, `mission_selection` et `driving_gameplay`.
5. Ne pas boucler `victory` ni `mopila_theme` : la chanson Mopila dure 2 minutes et doit être jouée une fois.
6. Les effets sonores doivent être joués sans interrompre la musique.
7. Ne pas empiler plusieurs fois le même avertissement en moins de 500 ms, sauf pour le compte à rebours.
8. Le fichier `countdown.wav` contient le compte à rebours complet **30 → 0** sur 31 secondes. Le jeu doit afficher `30` au lancement du son, diminuer l’affichage chaque seconde et démarrer la conduite au signal final de `0`.
9. Respecter les volumes du manifeste ; le volume général doit rester réglable par l’utilisateur.
10. Précharger les effets courts UI et sécurité pour éviter un délai au moment du clic ou de l’alerte.
11. Pour une poursuite, boucler `police_pursuit.wav` uniquement entre les événements de début et de fin de poursuite.

## Événements à connecter

### Écrans et musique

- Ouverture du menu principal → arrêter la musique actuelle, lancer `music/main_menu.mp3` en boucle.
- Ouverture de la navigation → lancer `music/navigation.mp3` en boucle.
- Ouverture de la sélection des missions → lancer `music/mission_selection.mp3` en boucle.
- Authentification réussie → lancer `music/mopila.mp3` une fois, à volume 0,60.
- Ouverture de l’accueil après authentification → lancer `music/mopila.mp3` une fois si la chanson n’a pas déjà été jouée.
- Ouverture de la présentation de l’application ou d’une campagne spéciale → lancer `music/mopila.mp3` une fois.
- Démarrage d’une conduite → lancer `music/driving_gameplay.mp3` en boucle et jouer `driving/engine_start.wav` une fois.
- Pour certaines conduites spéciales ou missions de campagne → utiliser `music/mopila.mp3` comme musique de conduite alternative, sans jouer `driving_gameplay.mp3` en même temps.
- Mission réussie → arrêter ou baisser la musique de conduite, jouer `ui/mission_complete.wav`, puis jouer `music/victory.mp3` une fois.

### Interface

- Clic sur un bouton actif → `ui/button_click.wav`.
- Action impossible, mission verrouillée ou choix refusé → `ui/refusal.wav`.
- Bonne réponse au quiz → `ui/correct_answer.wav`, puis éventuellement `road_safety/reward_points.wav`.
- Mauvaise réponse au quiz → `ui/wrong_answer.wav`.
- Montée de niveau → `ui/level_up.wav`.
- Début d’une mission chronométrée → `ui/countdown.wav`.

### Conduite

- Démarrage du véhicule → `driving/engine_start.wav`.
- Passage d’un checkpoint → `driving/checkpoint.wav`.
- Collision → `driving/collision.wav`.

### Sécurité routière

- Feu rouge détecté ou enfreint → `road_safety/traffic_red.wav`.
- Feu vert → `road_safety/traffic_green.wav`.
- Vitesse excessive → `road_safety/speed_warning.wav`.
- Ceinture non attachée → `road_safety/seatbelt_alert.wav`.
- Piéton proche ou traversée → `road_safety/pedestrian_warning.wav`.
- Panneau reconnu → `road_safety/traffic_sign.wav`.
- Véhicule de police ou contrôle → `road_safety/police_siren.wav`.
- Début d’une poursuite de police → lancer `road_safety/police_pursuit.wav` en boucle ; arrêter immédiatement à la fin de la poursuite.
- Points de récompense → `road_safety/reward_points.wav`.

## Séquence recommandée après une mission

```text
mission.completed
  → jouer ui/mission_complete.wav
  → ajouter les points
  → jouer road_safety/reward_points.wav
  → jouer ui/level_up.wav uniquement si le niveau augmente
  → lancer music/victory.mp3
```

## Séquence recommandée pour un quiz

```text
quiz.answer.correct
  → jouer ui/correct_answer.wav
  → ajouter les points
  → jouer road_safety/reward_points.wav

quiz.answer.wrong
  → jouer ui/wrong_answer.wav
  → afficher une explication pédagogique

ui.action.refused
  → jouer ui/refusal.wav
```

## Contrôle qualité à effectuer par l’IA

Après intégration, vérifier que chaque événement déclenche le bon fichier, que `mopila.mp3` dure 2 minutes, qu’il ne se superpose pas à une autre musique, que le son de refus ne se confond pas avec la mauvaise réponse, que la bonne réponse ressemble à une réussite festive, et que le compte à rebours affiche bien 30 jusqu’à 0 sans décalage.
