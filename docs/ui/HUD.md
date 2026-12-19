# HUD : référence officielle

Validée par Teo le 2026-12-19. C'est **la** maquette à suivre pour l'interface en jeu (tâche T007 ; doc créée par T025).

![Maquette de référence du HUD](hud-reference.png)

Fichier : [`docs/ui/hud-reference.png`](hud-reference.png) (1024 × 576, 160 Ko, hors LFS : voir la décision 0002).

**Maquette Figma (source de vérité visuelle)** : https://www.figma.com/design/rS1FGEQAHkCet7LbQMSyXr
- Cadre « HUD – Écran de jeu » : l'écran complet.
- Planche « Composants HUD » : chaque élément séparé (barres, losanges, viseur, objectif).

L'image ci-dessus est une capture de référence. En cas d'écart, c'est Figma qui fait foi.

> La maquette a un peu trop de détails dorés autour des chiffres. Les **simplifications** plus bas sont prioritaires sur l'image.

## Règles générales
- **Pas de panneau de fond** : chaque élément flotte directement sur le jeu.
- Style : métal laiton/doré fin, teintes sombres, lisible sur fond clair comme sur fond sombre.
- **Aucun emblème, logo ou symbole de l'anime** (voir `AGENTS.md`, Interdits). Nos propres icônes uniquement.
- Tous les chiffres : texte **blanc**, petit, avec une ombre portée légère (`TextStrokeTransparency` ou ombre douce). **Pas de cadre doré autour.**

## Disposition
| Zone | Élément | Détails |
|------|---------|---------|
| Haut gauche | **Objectif** | Une icône + le texte (ex. « Éliminer le titan »). **Sans la bande dorée derrière.** |
| Centre | **Viseur** | Deux crochets fins `( )` avec un petit point au centre. |
| Bas centre | **Barre de vie** | Verte, légèrement courbée (arc vers le haut), embouts laiton en pointe aux deux bouts. La valeur (ex. `100`) est posée **simplement au-dessus** de la barre, **sans médaillon**. |
| Bas centre, sous la vie | **Compétences** | 5 losanges alignés, une icône blanche dans chacun, touche `1` à `5` en dessous en texte simple (sans cadre). |
| Bas, à gauche des compétences | **Gaz** | 2 barres verticales bleues (une par bonbonne). Le pourcentage (ex. `83%`) en dessous, texte simple. |
| Bas, à droite des compétences | **Lames** | 3 lames verticales rouges ; une lame cassée/usée devient grise. Le compte (ex. `2/3`) en dessous, texte simple. |

## Comportement attendu (à affiner pendant T007)
- Vie, gaz et lames sont **lus depuis l'état envoyé par le serveur** : le HUD affiche, il ne décide rien.
- Les barres s'animent en douceur (TweenService) quand la valeur change.
- Compétence en recharge : losange assombri + remplissage progressif.
- Mise à l'échelle avec `UIScale` / tailles en `Scale` pour rester correct sur mobile.

## Pour modifier cette référence
Modifier d'abord la maquette Figma, puis remplacer l'image au même chemin, mettre à jour ce fichier dans le même commit, et prévenir dans `coordination/LOG.md`.

Icônes et cadres libres de droits à utiliser : voir [ressources-gratuites.md](ressources-gratuites.md).

## Dans le code (T025, claude-teo)
`src/client/Controllers/HudController.luau` (viseur : `ODMFlightController.luau`).
- **Vie** : arc de 48 segments, vire au rouge sous 30 %. Valeur = `Humanoid.Health`.
- **Gaz** : attribut joueur `Gas` sur `Config.GAS_MAX`, réparti sur les 2 bonbonnes.
- **Lames** : une lame par paire (`Config.BLADE_SETS` + celle en main, donc 5 aujourd'hui). La paire en main se vide coup par coup, les paires cassées passent en gris.
- **Compétences** : `1` Suivre et `2` Attaquer (ordres d'escouade, le losange actif brille). `3` à `5` = actions d'équipe à venir, grisées. `HudController.setSkillCooldown(index, restant, total)` affiche une recharge.
- **Objectif** : texte + titans abattus (attribut `Kills`) + état de l'escouade dessous.
- **Icônes** : en attendant leur upload sur Roblox, un caractère simple sert d'icône. Pour mettre les vraies, uploader les PNG de `assets/icons/game-icons/png/`, noter l'id dans `assets/ASSETS.md` et le mettre dans `icon` du tableau `SKILLS`.
