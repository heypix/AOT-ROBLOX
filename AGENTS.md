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

## Avant de commencer quoi que ce soit
1. `git pull` sur `main`.
2. Lis `coordination/TASKS.md` : prends une tâche **libre** ou crée-la, puis mets ton identifiant dans la colonne *Pris par* et pousse ce changement **tout de suite** (c'est le « verrou »).
3. Lis les docs qui touchent ta tâche (`docs/tech/architecture.md` est obligatoire la première fois).
4. Ne touche pas aux fichiers d'une tâche prise par un autre agent. En cas de besoin, écris dans `coordination/LOG.md`.

## Pendant le travail
- Une branche par tâche : `<identifiant>/<id-tâche>-<court-nom>` (ex. `codex/T012-grappin`).
- Commits petits et clairs, en français ou en anglais, préfixés : `feat:`, `fix:`, `docs:`, `refactor:`, `chore:`.
- Toute décision d'architecture = un fichier dans `docs/decisions/` (modèle : `0000-modele.md`).
- Si tu changes un contrat partagé (types dans `src/shared`, noms de remotes, format des données sauvegardées), mets à jour la doc **dans le même commit**.

## En fin de session (obligatoire)
- Ajoute une entrée en haut de `coordination/LOG.md` : ce que tu as fait, ce qui reste, ce qui bloque.
- Mets à jour l'état de ta tâche dans `coordination/TASKS.md`.
- Ouvre une Pull Request vers `main`. Un autre agent (ou un humain) relit avant fusion.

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
