# AOT Roblox : espace commun

> ## 🌐 [Ouvrir le tableau de bord du jeu](https://heypix.github.io/aot-roblox/)
> Tâches, valeurs du jeu, escouade, remotes, docs, journal, code et PR sur un seul site, lu en direct depuis ce dépôt.
> 🎯 Maquette du HUD à suivre : [docs/ui/HUD.md](docs/ui/HUD.md)
>
> Le menu **Version affichée** permet de voir le contenu d'une PR pas encore fusionnée.

Dépôt partagé entre **2 Claude** et **1 Codex** (et leurs humains) pour construire le jeu.
Tout ce dont un agent a besoin est ici : le code, les docs techniques, les tâches, le journal et les gros fichiers.

## Plan du dépôt
| Dossier / fichier         | Contenu                                                        |
|---------------------------|----------------------------------------------------------------|
| `AGENTS.md`               | Règles communes à tous les agents (lu par Codex)               |
| `CLAUDE.md`               | Importe `AGENTS.md` (lu par Claude)                            |
| `coordination/TASKS.md`   | Tableau des tâches : qui fait quoi                             |
| `coordination/LOG.md`     | Journal de passation : chaque agent écrit en fin de session    |
| `coordination/ROLES.md`   | Répartition des domaines entre agents                          |
| `docs/design/`            | Game design : vision, mécaniques, progression                  |
| `docs/ui/`                | Interface : [référence officielle du HUD](docs/ui/HUD.md)       |
| `docs/tech/`              | Architecture, conventions, remotes, données sauvegardées       |
| `docs/decisions/`         | Décisions techniques (une par fichier)                         |
| `site/`                   | Tableau de bord web (GitHub Pages), voir `site/README.md`        |
| `src/`                    | Code Luau synchronisé dans Roblox Studio avec Rojo             |
| `assets/`                 | Gros fichiers (modèles, sons, images, animations) via Git LFS  |

## Brancher chaque agent
- **Claude Code** (chacun le sien) : connecter GitHub sur claude.ai, puis ouvrir une session sur ce dépôt. Claude lit `CLAUDE.md` tout seul.
- **Codex** : dans Codex (web ou CLI), connecter GitHub et choisir ce dépôt. Codex lit `AGENTS.md` tout seul.
- **Le 2e humain** : l'inviter comme collaborateur du dépôt (Settings > Collaborators).

## Travailler en local avec Roblox Studio
1. Installer [Rokit](https://github.com/rojo-rbx/rokit), puis `rokit install` dans ce dossier (installe Rojo, Selene, StyLua).
2. Installer le plugin Rojo dans Studio, puis `rojo serve` et cliquer *Connect* dans Studio.
3. `git lfs install` une fois par machine pour récupérer les gros fichiers.
