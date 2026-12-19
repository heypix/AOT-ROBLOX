# Tableau de bord du jeu

En ligne : https://heypix.github.io/aot-roblox/ (publié par `.github/workflows/pages.yml` à chaque changement de `site/` sur `main`).

Le site ne contient **aucune donnée** : à chaque visite il lit le dépôt sur GitHub (branche `main` ou celle d'une PR,
au choix dans *Version affichée*). Modifier un fichier du dépôt met donc le site à jour tout seul.

## Ce qu'il lit
| Page | Fichier lu | Format attendu |
|------|------------|----------------|
| Tâches, Équipe | `coordination/TASKS.md` | tableau avec les colonnes ID, Tâche, Domaine, Pris par, État, Branche / PR |
| Équipe | `coordination/ROLES.md` | Markdown libre |
| Journal | `coordination/LOG.md` | entrées `## date · agent · tâche` après la ligne `---`, puis lignes `Clé : valeur` |
| Valeurs du jeu | `src/shared/Config.luau` | `CLE = valeur, -- commentaire` ; une ligne `-- Titre` ouvre un groupe |
| Escouade | `src/shared/Modules/SquadData.luau`, `src/shared/Types.luau` | tables `CLASS_INFO`, `RARITY_INFO`, `FIRST_NAMES` |
| Remotes | `src/shared/Remotes.luau`, `docs/tech/remotes.md` | liste `EVENT_NAMES` et tableau Markdown |
| Documents | tous les `.md` | Markdown |
| Code | tous les `.luau` | — |

## Tester en local
Ouvrir `site/index.html` dans un navigateur suffit (ou `python3 -m http.server` dans `site/`).
Sans connexion GitHub, l'API limite à 60 requêtes par heure ; le site garde les réponses 5 minutes en cache.
