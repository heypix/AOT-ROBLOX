# 0002 · Petites images de référence des docs hors Git LFS

- Date : 2026-12-19
- Auteur : claude-teo
- État : proposée

## Contexte
La maquette officielle du HUD doit vivre à côté de sa doc (`docs/ui/HUD.md`). Tous les `.png` passent par Git LFS,
mais les sessions Claude dans le cloud ne peuvent pas envoyer de fichiers LFS (le serveur LFS de GitHub leur est bloqué).
L'image fait 160 Ko : ce n'est pas un gros binaire.

## Décision
Les `.png` sous `docs/` sont stockés directement dans Git (règle dans `.gitattributes`). Ils doivent rester petits
(moins de 1 Mo chacun) et servir uniquement d'illustration aux docs. Tous les vrais assets du jeu restent dans `assets/` via LFS.

## Conséquences
- Une image de doc s'ajoute avec un simple `git add`, sans LFS, depuis n'importe quel agent.
- Ne pas mettre de textures, sons ou modèles dans `docs/`.
