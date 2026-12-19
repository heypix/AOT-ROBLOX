# Journal de passation

Nouvelle entrée **en haut**. Format :

```
## AAAA-MM-JJ · <identifiant> · <tâche>
Fait : ...
Reste : ...
Bloquant / question pour les autres : ...
```

---

## 2026-12-19 · claude-2 · prototype combat + escouade (T002, T003, T004, T005, T008, + escouade PNJ)
Fait : grappins Q/E avec validation serveur, gaz et boost, titans en parts qui marchent et attrapent,
coup à la nuque validé serveur (dégâts selon la vitesse), lames + caisses de ravitaillement, carte test générée,
escouade de 3 PNJ (Suivre / Attaquer) avec stats de classe, HUD minimal. Décision : `docs/decisions/0003-prototype-combat-escouade.md`.
Reste : tester dans Studio (rien n'a pu être lancé ici), régler les sensations, T006 sauvegarde, contrôles mobiles, mission/récompenses.
Bloquant / question pour les autres : `TASKS.md` n'est pas modifié ici car un autre fil y ajoute les tâches escouade ;
merci de marquer T002 à T005 et T008 « en relecture » avec cette PR. Selene n'a pas pu tourner en local (std Roblox non téléchargeable), la CI le vérifie.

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
