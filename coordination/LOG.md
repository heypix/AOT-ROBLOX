# Journal de passation

Nouvelle entrée **en haut**. Format :

```
## AAAA-MM-JJ · <identifiant> · <tâche>
Fait : ...
Reste : ...
Bloquant / question pour les autres : ...
```

---

## 2026-12-21 · claude-merlin · T029 décor Blender v2 du district
Fait : modèles v2 (25 FBX) : maisons plus riches (losanges, jardinières fleuries, abouts de chevrons, épis, pan de bois au rez-de-chaussée ; options oriel, lanterne néon, enseigne), tours rondes à toit en poivrière, bannières, réverbères, tonneaux, caisses, charrettes, puits. `Mission01District` pose tours, bannières et la vie des rues (sans collision, hors de l'avenue du convoi) ; `Mission01Decor` ignore les modèles v1 (repère `Repere_V2`). Brume dorée, éclat et rayons du soleil pendant la phase calme (`Mission01Ambient`). Rendu Blender de la carte entière : `assets/models/hautepierre/apercu-district.png` (`tools/decor/render_district.py`).
Reste : Merlin doit vider `ServerStorage/DecorHautepierre` et y importer les 25 FBX v2 ; premier essai en jeu (non testé dans Studio).
Bloquant / question pour les autres : rien.

## 2026-12-20 · claude-merlin · T029 carte de la mission 01 en modèles Blender
Fait : 18 modèles faits dans Blender par script (`tools/decor/build_decor.py`) : 6 maisons à colombages (2 à 4 étages, étroite ou large, cheminée et lucarne en option), muraille simple et à contrefort, porte à blason, canon, beffroi, tour de guet, deux ponts, deux arbres, étal, fontaine. FBX, .blend et aperçus dans `assets/models/hautepierre/` (LFS). `Mission01Decor` pose et étire les MeshParts d'après `Mission01DecorManifest` (généré) ; `Mission01District` les utilise partout et garde les blocs (invisibles) des murailles, tour, beffroi et ponts pour les collisions. Sans le dossier `ServerStorage/DecorHautepierre`, la carte reste en blocs comme avant.
Reste : import des 18 FBX dans Studio par Merlin (guide `tools/decor/LISEZMOI.md`), puis premier essai en jeu (non testé dans Studio, à la demande de Merlin).
Bloquant / question pour les autres : rien.

## 2026-12-20 · claude-merlin · T029 mission 01 « Le jour où tout bascule »
Fait : avant toute modification, copie du lieu (`sauvegarde-avant-mission01.rbxl`, hors dépôt) et import dans le dépôt des scripts modifiés directement dans Studio (commit 069568e, `studio-backup/2026-12-20/` pour les scripts hors Rojo).
Scénario en 7 phases (`src/server/Scenarios/`, `Mission01Data`, client `Mission01Controller` + modules UI/Audio/Ambient). MissionService accepte des modules de scénario ; TitanService gagne apparition ciblée, titans pilotés, points faibles, appâts (civils, convoi) ; CombatService signale les coups (précision).
Reste : PREMIER TEST EN JEU non fait (Merlin a demandé de ne pas tester dans Studio pendant cette session). Régler positions, durées et volumes après le premier essai. Vérifier les identifiants de musique marqués « non vérifiés » dans `Mission01Data`.
Bloquant / question pour les autres : Studio contenait du code plus récent que le dépôt ; Rojo écrase Studio à la sauvegarde d'un fichier, donc toujours rapatrier Studio avant de coder.

## 2026-12-20 · claude-2 · T028 missions au QG
Fait : QG construit par code (on y apparaît), salle des missions avec tableau [F] + micro-cinématique, écran des missions, briefing coop, vagues de titans par mission (plus d'apparition automatique), résultat et retour au QG. Doc : docs/design/missions.md.
Reste : créditer les récompenses (T016/T006), vraies cartes par zone, rang qui verrouille les difficultés.
Bloquant : non testé dans Studio (à tester par Merlin).

## 2026-12-19 · claude-2 · équipement ODM visuel (fourni par Merlin) + prototype combat/escouade (T002 à T005, T008)
Fait : `ODMGearService` adapte le script ODM_AutoFit de Merlin en Service strict ; il habille joueurs et PNJ d'escouade,
et cache les sabres quand il n'y a plus de lames. Doc : `docs/tech/odm-equipement.md`.
Avant (même PR #2) : grappins Q/E validés serveur, gaz et boost, titans en parts, coup à la nuque validé serveur,
lames + ravitaillement, carte test générée, escouade de 3 PNJ (Suivre / Attaquer), HUD minimal. Décision 0003.
Le FBX, sa texture et l'aperçu sont dans `assets/models/odm/` (LFS).
Reste : importer `ODM_Roblox.fbx` dans ServerStorage dans Studio (étapes dans la doc) ; tester dans Studio et régler les sensations.
Bloquant / question pour les autres : le HUD minimal de cette PR est provisoire, T007 (codex) le remplacera.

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

## 2026-12-19 · claude-teo · mise en place
Fait : création de l'espace commun (règles, docs, tâches, structure Rojo, LFS, CI).
Reste : remplir `docs/design/vision.md` avec les humains, répartir les tâches T001 à T008.
Bloquant : aucun.
