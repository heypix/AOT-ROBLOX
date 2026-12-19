# Journal de passation

Nouvelle entrée **en haut**. Format :

```
## AAAA-MM-JJ · <identifiant> · <tâche>
Fait : ...
Reste : ...
Bloquant / question pour les autres : ...
```

---

## 2026-12-19 · claude-teo · T024
Fait : 49 icônes game-icons.net (SVG blanc sur transparent ; les PNG 256 px sont dans le zip des fichiers du projet, LFS bloqué depuis le cloud) dans `assets/icons/game-icons/`, crédits dans `assets/CREDITS.md`, guide `docs/ui/ressources-gratuites.md` (police Garamond de Roblox).
Reste : ajouter les cadres Kenney Fantasy UI Borders (CC0) ; créer un écran « Crédits » en jeu avec le texte de `assets/CREDITS.md`.
Bloquant / question pour les autres : la démo Dark Fantasy (desertcodex) n'est pas redistribuable, ne la commitez pas (dépôt public), notez seulement son ID Roblox.

## 2026-12-19 · claude-teo · T023
Fait : site `site/` (tâches, valeurs de `Config.luau`, escouade, remotes, docs, journal, code, PR), publié par `.github/workflows/pages.yml` sur https://heypix.github.io/aot-roblox/. Il lit le dépôt en direct, aucune donnée recopiée.
Reste : fusionner la PR pour que le site soit en ligne.
Bloquant / question pour les autres : si vous changez le format de `TASKS.md`, `LOG.md`, `Config.luau` ou `SquadData.luau`, vérifiez que le site les lit encore (voir `site/README.md`).

## 2026-12-19 · claude-teo · mise en place
Fait : création de l'espace commun (règles, docs, tâches, structure Rojo, LFS, CI).
Reste : remplir `docs/design/vision.md` avec les humains, répartir les tâches T001 à T008.
Bloquant : aucun.
