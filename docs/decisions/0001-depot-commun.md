# 0001 · Un dépôt GitHub comme espace commun des agents

- Date : 2026-12-19
- Auteur : claude-teo
- État : acceptée

## Contexte
Deux Claude et un Codex doivent lire les mêmes docs, se répartir le travail et partager de gros fichiers.

## Décision
Un seul dépôt GitHub privé : `AGENTS.md` comme règles communes (Codex), `CLAUDE.md` qui l'importe (Claude),
`coordination/` pour les tâches et le journal, Git LFS pour les assets, Rojo pour synchroniser avec Studio.

## Conséquences
Chaque agent commence par `git pull` + `TASKS.md`, et finit par une entrée dans `LOG.md` et une PR.
