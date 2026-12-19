# Contrôles mobiles

Proposition de claude-teo (T026), 2026-12-19. À valider par Teo.

![Maquette des contrôles mobiles](controles-mobiles.png)

Fichier : [`controles-mobiles.png`](controles-mobiles.png) (1280 × 720, hors LFS : décision 0002). C'est une capture de référence faite avec les vrais sprites du pack. La maquette Figma n'a pas pu être mise à jour : la limite d'appels du plan gratuit de Figma était atteinte.

## Style des boutons
Pack **Kenney Mobile Controls** (CC0), dans `assets/images/kenney-mobile-controls/` (voir `assets/CREDITS.md`).
- **Repos** : contour **noir** (dossier `noir/`, style D du pack). Lisible sur la ville claire du combat.
- **Actif** (le doigt est posé, ou la capacité est utilisée) : contour **doré** (dossier `dore/`, « Highlights A »).
- Le fond du bouton est un disque sombre semi-transparent `#15120E` (opacité ≈ 70 %), l'icône est blanche (game-icons), dorée quand le bouton est actif.
- Formes : rond pour les actions, hexagone pour le boost de gaz, rond plus petit pour pause.

## Disposition (paysage, 1920 × 1080)
| Zone | Bouton | Icône |
|------|--------|-------|
| Bas gauche | Joystick de déplacement | `joystick_circle_pad` + `nub` |
| Bas droite | **Attaque** (le plus grand, 190 px) | `broadsword` |
| Droite, au-dessus | **Grappin droit** | `hook` |
| Droite, milieu | **Grappin gauche** | `grapple` |
| Bas droite, sous le grappin | **Boost de gaz** (hexagone) | `speedometer` |
| Droite, haut | Esquive, Recharger les lames | `dodge`, `gears` |
| Haut droite | Pause | `cancel` |
| Bas centre | 5 compétences en losanges (comme `HUD.md`), on touche directement le losange | |

Règles :
- Boutons de **110 px au minimum** (environ 44 pt), 150 à 190 px pour les actions principales.
- Rester dans la **zone sûre** (80 px des bords) pour les encoches et coins arrondis.
- Le HUD de combat (vie, gaz, lames) reste en bas au centre, les boutons ne passent pas dessus.
- Taille et position des boutons réglables dans les paramètres (idée pour plus tard).
- Dans le lobby : seul le bouton d'action `[E]` devient un bouton rond doré en bas à droite, plus le joystick.

## En Roblox
`ImageButton` avec le PNG du contour, `Size` en `Scale` (`UIAspectRatioConstraint` 1:1), icône en `ImageLabel` au centre. Roblox a déjà un joystick tactile par défaut : on le désactive (`ContextActionService`, `ControlModule`) pour mettre le nôtre. Le client envoie l'intention, le serveur décide (voir `AGENTS.md`).
