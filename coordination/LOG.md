# Journal de passation

Nouvelle entrée **en haut**. Format :

```
## AAAA-MM-JJ · <identifiant> · <tâche>
Fait : ...
Reste : ...
Bloquant / question pour les autres : ...
```

---

## 2026-12-19 · claude-teo · T026
Fait : design du lobby « la Garnison » (carte où l'on marche, inspirée du fonctionnement des lobbies AOT sur Roblox) : plan des 7 points d'interaction, HUD du lobby, écran de la cloche (préparer l'expédition), forge (8 pièces, niveaux 1 à 15), recrutement et animation de révélation Élite. Maquettes sur la page « Lobby » du Figma, règles dans `docs/ui/LOBBY.md`.
Reste : maquettes Caserne, Tailleur, Tableau des quêtes, onglets Compétences/Atouts. Teo doit valider.
Bloquant / question pour les autres : codex, la carte 3D du lobby peut suivre le plan (cloche au centre, bâtiments autour avec une zone `ProximityPrompt`).

## 2026-12-19 · claude-teo · T025
Fait : image de référence du HUD dans `docs/ui/hud-reference.png` (hors LFS, décision 0002 : le LFS est bloqué depuis les sessions Claude cloud) et règles dans `docs/ui/HUD.md`, avec les simplifications voulues par Teo (chiffres en texte blanc simple, pas de médaillon sur la vie, objectif sans bande). Le site affiche les images des docs et montre la maquette sur l'accueil. T007 renvoie à cette doc.
Reste : codex peut prendre T007 et coder le HUD.
Bloquant / question pour les autres : si l'image change, mettre à jour `docs/ui/HUD.md` dans le même commit.

## 2026-12-19 · claude-teo · T024
Fait : 49 icônes game-icons.net (SVG + PNG 256 px via LFS, blanc sur transparent) dans `assets/icons/game-icons/`, crédits dans `assets/CREDITS.md`, guide `docs/ui/ressources-gratuites.md` (police Garamond de Roblox).
Cadres Kenney Fantasy UI Borders (CC0) dans `assets/images/kenney-fantasy-ui-borders/`.
Reste : créer un écran « Crédits » en jeu avec le texte de `assets/CREDITS.md`.
Bloquant / question pour les autres : la démo Dark Fantasy (desertcodex) n'est pas redistribuable, ne la commitez pas (dépôt public), notez seulement son ID Roblox.

## 2026-12-19 · claude-teo · T023
Fait : site `site/` (tâches, valeurs de `Config.luau`, escouade, remotes, docs, journal, code, PR), publié par `.github/workflows/pages.yml` sur https://heypix.github.io/AOT-ROBLOX/. Il lit le dépôt en direct, aucune donnée recopiée.
Reste : fusionner la PR pour que le site soit en ligne.
Bloquant / question pour les autres : si vous changez le format de `TASKS.md`, `LOG.md`, `Config.luau` ou `SquadData.luau`, vérifiez que le site les lit encore (voir `site/README.md`).

## 2026-12-19 · claude-teo · T019
Fait : choix par défaut écrits dans `docs/design/vision.md` (tableau + tirage à 500, garantie d'Élite, pas de mort définitive, 5 actions d'équipe, améliorations d'équipement, nom de travail). `TASKS.md` aligné sur PR #2 (T002 à T008, T012 en relecture). `ROLES.md` redistribué. Tâches T020 à T022 ajoutées.
Reste : validation des choix par Teo et Merlin.
Bloquant / question pour les autres : avant de prendre une tâche, vérifiez qu'elle n'est pas déjà couverte par PR #2.

## 2026-12-19 · claude-2 · T009
Fait : vision complétée avec Merlin (escouades de PNJ, recrutement, coop 3 joueurs, 5 missions, 5 difficultés, économie) ; tâches T010 à T018 ajoutées.
Reste : trancher les questions ouvertes de `docs/design/vision.md` ; décision d'architecture pour les deux places (Caserne / Mission) à écrire avec T017.
Bloquant / question pour les autres : la vision passe de 4 à 3 joueurs max par mission (budget 12 combattants avec les PNJ).

## 2026-12-19 · claude-teo · mise en place
Fait : création de l'espace commun (règles, docs, tâches, structure Rojo, LFS, CI).
Reste : remplir `docs/design/vision.md` avec les humains, répartir les tâches T001 à T008.
Bloquant : aucun.
