# Ressources d'UI gratuites

Style visé : HUD épuré, fond sombre, contours laiton, icônes blanches dans des losanges (voir `docs/ui/HUD.md`).
Crédits et licences : `assets/CREDITS.md`.

## Dans le dépôt

| Ressource | Où | Licence |
|-----------|----|---------|
| 49 icônes game-icons.net (lames, grappin, gaz, titans, menus) | `assets/icons/game-icons/` (SVG, blanc sur transparent) | CC BY 3.0 : créditer les auteurs |

Roblox n'importe pas le SVG : utiliser les PNG 256 px du zip `ui-gratuit/icones-game-icons-png.zip` (fichiers du projet Claude), ou exporter le SVG en PNG. Pour une icône en jeu : importer le PNG dans Studio (Asset Manager), mettre l'`ImageLabel` sur fond transparent et teinter avec `ImageColor3` (blanc pour le HUD, laiton `#B08D57` pour un état actif, par exemple).
Note l'ID obtenu dans `assets/ASSETS.md`.

## Police Garamond

Déjà dans Roblox, aucun fichier à ajouter. Elle est proche de l'EB Garamond de la maquette Figma.

```lua
label.FontFace = Font.fromEnum(Enum.Font.Garamond)
```

Pour un titre plus gothique : `Enum.Font.GrenzeGotisch` ou `Enum.Font.Fondamento`.

## Pas encore dans le dépôt

| Ressource | Lien | Pourquoi |
|-----------|------|----------|
| Kenney Fantasy UI Borders (130+ cadres 9-slice, CC0) | https://kenney-assets.itch.io/fantasy-ui-borders | Le site de Kenney n'est pas joignable depuis la session cloud de Claude. À ajouter dans `assets/images/kenney-fantasy-ui-borders/` (CC0, aucune condition). |
| Dark Fantasy, démo gratuite (desertcodex) | https://desertcodex.itch.io/dark-fantasy | La licence interdit de redistribuer les fichiers : le dépôt étant public, on ne les y met pas. Celui qui le télécharge l'importe dans Studio et note seulement l'ID dans `assets/ASSETS.md`. |
