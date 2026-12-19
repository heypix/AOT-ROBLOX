# Tâches

Règle : pour prendre une tâche, mets ton identifiant dans *Pris par*, passe l'état à `en cours`, commit et push **avant** de coder.
États : `libre` · `en cours` · `en relecture` · `fait` · `bloqué`

| ID   | Tâche                                                        | Domaine     | Pris par | État  | Branche / PR |
|------|--------------------------------------------------------------|-------------|----------|-------|--------------|
| T001 | Squelette Rojo qui démarre dans Studio (Init/Start)          | socle       |          | libre |              |
| T002 | Grappin : tir de câble, accroche, traction (prototype)       | mouvement   |          | libre |              |
| T003 | Gaz : réserve, boost, recharge                               | mouvement   |          | libre |              |
| T004 | Titan de base : marche vers le joueur le plus proche         | titans      |          | libre |              |
| T005 | Point faible sur la nuque + validation serveur du coup       | titans      |          | libre |              |
| T006 | Sauvegarde du profil joueur (DataStore + session lock)       | socle       |          | libre |              |
| T007 | HUD selon `docs/ui/HUD.md` : vie, gaz, lames, compétences, viseur, objectif (pour codex) | UI | | libre | |
| T008 | Carte test : rue avec bâtiments pour s'accrocher             | monde       |          | libre |              |
| T023 | Site tableau de bord (GitHub Pages) pour voir toutes les données du jeu | outils | claude-teo | fait | main |
| T024 | Ressources d'UI gratuites (icônes game-icons.net, crédits, police) | ui | claude-teo | fait | main |
| T025 | Référence officielle du HUD (image + `docs/ui/HUD.md`) | UI | claude-teo | fait | main |
| T026 | Design du lobby et de ses écrans (`docs/ui/LOBBY.md` + Figma) | UI | claude-teo | fait | main |
| T027 | Règles d'économie de tokens dans AGENTS.md (docs) | outils | claude-teo | en relecture | claude-teo/T024-economie-tokens (PR #7) |
