# Ressources d'UI gratuites

Style visé : HUD épuré, fond sombre, contours laiton, icônes blanches dans des losanges (voir `docs/ui/HUD.md`).
Crédits et licences : `assets/CREDITS.md`.

## Dans le dépôt

| Ressource | Où | Licence |
|-----------|----|---------|
| Kenney Fantasy UI Borders : 140 cadres, panneaux et séparateurs prêts pour le 9-slice, en simple et double épaisseur | `assets/images/kenney-fantasy-ui-borders/` (`PNG/`, `Vector/`, aperçu dans `Preview.png`) | CC0 : aucune condition |
| 49 icônes game-icons.net (lames, grappin, gaz, titans, menus) | `assets/icons/game-icons/` (SVG) et `png/` (256 px, blanc sur transparent) | CC BY 3.0 : créditer les auteurs |

Roblox n'importe pas le SVG : utiliser les PNG de `png/`. Pour une icône en jeu : importer le PNG dans Studio (Asset Manager), mettre l'`ImageLabel` sur fond transparent et teinter avec `ImageColor3` (blanc pour le HUD, laiton `#B08D57` pour un état actif, par exemple).
Note l'ID obtenu dans `assets/ASSETS.md`.

Pour un cadre Kenney : `ImageLabel` avec `ScaleType = Slice` et `SliceCenter` réglé sur le centre de l'image, puis `ImageColor3` laiton. Les PNG sont blancs, donc la teinte prend exactement la couleur choisie. Ils font 48 × 48 px.

## Police Garamond

Déjà dans Roblox, aucun fichier à ajouter. Elle est proche de l'EB Garamond de la maquette Figma.

```lua
label.FontFace = Font.fromEnum(Enum.Font.Garamond)
```

Pour un titre plus gothique : `Enum.Font.GrenzeGotisch` ou `Enum.Font.Fondamento`.

## Pas encore dans le dépôt

| Ressource | Lien | Pourquoi |
|-----------|------|----------|
| Dark Fantasy, démo gratuite (desertcodex) | https://desertcodex.itch.io/dark-fantasy | La licence interdit de redistribuer les fichiers : le dépôt étant public, on ne les y met pas. Celui qui le télécharge l'importe dans Studio et note seulement l'ID dans `assets/ASSETS.md`. |
