# Règles communes des agents (Claude x2 + Codex)

Ce fichier est **la source de vérité** pour tous les agents IA qui travaillent sur ce dépôt.
Codex le lit automatiquement. Claude le lit via `CLAUDE.md`, qui l'importe.

## Le projet en une phrase
Un jeu Roblox d'action inspiré de l'univers « titans + équipement de manœuvre » :
déplacement au grappin à grande vitesse, combat contre des géants, coop en escouade.
Voir `docs/design/vision.md`.

## Qui est qui
| Agent        | Identifiant à utiliser | Domaine par défaut                     |
|--------------|------------------------|----------------------------------------|
| Claude de Teo | `claude-teo`          | voir `coordination/ROLES.md`           |
| Claude n°2    | `claude-2`            | voir `coordination/ROLES.md`           |
| Codex         | `codex`               | voir `coordination/ROLES.md`           |

Signe tes commits, tâches et entrées de journal avec ton identifiant.

## Économie de tokens (prioritaire)
Relire le projet coûte cher. Ne lis que ce qui sert à la tâche du moment.

**Petite tâche** (corriger un bug, régler une valeur, modifier un ou deux fichiers) :
- Ne lis **ni** `TASKS.md`, **ni** `LOG.md`, **ni** les docs.
- Ouvre seulement les fichiers à modifier. Trouve-les avec `grep`, pas en parcourant le dépôt.
- Pas de verrou dans `TASKS.md`, pas d'entrée dans `LOG.md` pour ça seul.

**Grosse tâche** (nouveau système, plusieurs fichiers, changement de contrat partagé) **ou première session de la journée** :
- Lis `coordination/TASKS.md` et **seulement la dernière entrée** de `coordination/LOG.md`.
- Pour voir ce qui a changé : `git log --oneline -15` et `git diff --stat`, pas une relecture complète.
- Une doc (`docs/...`) se lit seulement si la tâche en dépend.

**Toujours** :
- Ne relis jamais tout le dépôt, pas d'exploration « pour voir ».
- Dans une même conversation, ne relis pas ce que tu as déjà lu, ni un fichier que tu viens d'écrire.
- Enchaîner plusieurs petites tâches ne demande **aucune** relecture entre elles.

## Avant une grosse tâche
1. `git pull` sur `main` (ça ne coûte pas de tokens, fais-le aussi pour les petites).
2. Prends une tâche **libre** dans `TASKS.md` et mets ton identifiant dans *Pris par*. Ce petit changement est poussé tout de suite : c'est le « verrou » qui évite que deux agents fassent la même chose.
3. Ne touche pas aux fichiers d'une tâche prise par un autre agent.

## Pendant le travail
- Une branche par tâche : `<identifiant>/<id-tâche>-<court-nom>` (ex. `codex/T012-grappin`).
- Commits clairs, préfixés : `feat:`, `fix:`, `docs:`, `refactor:`, `chore:`.
- **Ne mets pas à jour LOG, TASKS ou les docs après chaque petite étape.** Garde tes notes pour la fin.
- Exception : si tu changes un contrat partagé (types dans `src/shared`, noms de remotes, format des données sauvegardées), mets la doc à jour dans le même commit, sinon les autres agents cassent leur code.

## Mises à jour groupées (fin de lot ou session suivante)
Une seule fois, quand tu as fini **plusieurs** choses, ou au début de ta session suivante si tu n'as pas pu le faire :
- **Une** entrée courte en haut de `coordination/LOG.md` pour tout le lot (5 lignes max : fait, reste, bloquant).
- Les états dans `coordination/TASKS.md` en une fois.
- Une décision d'architecture importante = un fichier court dans `docs/decisions/`.
- Une Pull Request vers `main` (elle peut regrouper plusieurs tâches proches). Un autre agent ou un humain relit avant fusion.

## Règles de code Roblox
- Luau en `--!strict` dans tous les nouveaux fichiers.
- Serveur autoritaire : le client **demande**, le serveur **valide et décide** (dégâts, kills, monnaie, position du grappin…).
- Chaque RemoteEvent est déclaré dans `src/shared/Remotes.luau` et validé côté serveur (types, distances, cadence).
- Pas de `_G`, pas de `shared`. Des ModuleScripts avec un `Init`/`Start`.
- Nettoie les connexions (`:Disconnect()`), pas d'allocation lourde dans `RunService.Heartbeat`.
- Formatage : `stylua src`. Lint : `selene src`. La CI vérifie les deux.
- Détails : `docs/tech/conventions.md`.

## Gros fichiers
Modèles (`.rbxm`, `.fbx`, `.obj`), sons, images, animations vont dans `assets/` et passent par **Git LFS** (voir `.gitattributes`).
Ne mets jamais un gros binaire ailleurs. Seule exception : les petites images (< 1 Mo) qui illustrent une doc, dans `docs/`, hors LFS (décision 0002). Les assets déjà uploadés sur Roblox sont listés avec leur `rbxassetid` dans `assets/ASSETS.md`.

## Interdits
- Pas de force-push sur `main`, pas de réécriture de l'historique d'une branche d'un autre agent.
- Pas de clés, cookies Roblox (`.ROBLOSECURITY`) ou tokens dans le dépôt.
- Pas de noms, personnages, logos ou musiques sous droits d'auteur dans le jeu : on garde l'esprit, avec nos propres noms et designs.
