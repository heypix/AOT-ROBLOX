# Tâches

Règle : pour prendre une tâche, mets ton identifiant dans *Pris par*, passe l'état à `en cours`, commit et push **avant** de coder.
États : `libre` · `en cours` · `en relecture` · `fait` · `bloqué`

| ID   | Tâche                                                        | Domaine     | Pris par | État  | Branche / PR |
|------|--------------------------------------------------------------|-------------|----------|-------|--------------|
| T001 | Squelette Rojo qui démarre dans Studio (Init/Start)          | socle       | claude-teo | fait | main |
| T002 | Grappin : tir de câble, accroche, traction (prototype)       | mouvement   | claude-2 | en relecture | PR #2 |
| T003 | Gaz : réserve, boost, recharge                               | mouvement   | claude-2 | en relecture | PR #2 |
| T004 | Titan de base : marche vers le joueur le plus proche         | titans      | claude-2 | en relecture | PR #2 |
| T005 | Point faible sur la nuque + validation serveur du coup       | titans      | claude-2 | en relecture | PR #2 |
| T006 | Sauvegarde du profil joueur (DataStore + session lock)       | socle       |          | libre |              |
| T007 | HUD selon `docs/ui/HUD.md` : vie, gaz, lames, compétences, viseur, objectif (pour codex) | UI | | libre | |
| T008 | Carte test : rue avec bâtiments pour s'accrocher             | monde       | claude-2 | en relecture | PR #2 |
| T009 | Vision : escouades, recrutement, missions, difficultés (docs) | design | claude-2 | en relecture | PR #1 |
| T010 | Données d'escouade : membre (stats, classe, rareté, traits) dans le profil | escouade |  | libre |  |
| T011 | SquadService : créer, entraîner, renvoyer, soigner un membre (serveur) | escouade |  | libre |  |
| T012 | PNJ d'escouade : suivre le joueur, attaquer une cible (prototype dans PR #2) | escouade | claude-2 | en relecture | PR #2 |
| T013 | Ordres d'escouade : Suivre et Attaquer faits dans PR #2 ; reste Se disperser, Ravitailler | escouade |  | libre |  |
| T014 | RecruitService : tableau de 4 recrues renouvelé + tirage avec garantie | recrutement |  | libre |  |
| T015 | UI Caserne : liste des membres, choix des 3 actifs, recrutement | recrutement |  | libre |  |
| T016 | Économie : Pièces gagnées en fin de mission, note S à C | socle |  | libre |  |
| T017 | Groupe coop (2 à 3 joueurs) + téléportation Caserne vers Mission | socle |  | libre |  |
| T018 | Difficultés : 5 niveaux, multiplicateurs, déblocages | titans |  | libre |  |
| T019 | Vision : choix par défaut des points ouverts, tâches et rôles à jour (docs) | design | claude-teo | en relecture | claude-teo/T019-vision-decisions |
| T020 | Contrôles mobiles : boutons grappin G/D, boost, frappe, ordres | ui |  | libre |  |
| T021 | Actions d'équipe liées aux cœurs (Diversion, Jambes, Ravitaillement, Sauvetage, Assaut) | escouade |  | libre |  |
| T022 | Améliorations d'équipement (Réservoirs, Lames, Câbles, Moteur) | socle |  | libre |  |
| T023 | Site tableau de bord (GitHub Pages) pour voir toutes les données du jeu | outils | claude-teo | fait | main |
| T024 | Ressources d'UI gratuites (icônes game-icons.net, crédits, police) | ui | claude-teo | fait | main |
| T025 | Référence officielle du HUD (image + `docs/ui/HUD.md`) | UI | claude-teo | fait | main |
| T026 | Design du lobby et de ses écrans (`docs/ui/LOBBY.md` + Figma) | UI | claude-teo | fait | main |
| T027 | Règles d'économie de tokens dans AGENTS.md (docs) | outils | claude-teo | en relecture | claude-teo/T024-economie-tokens (PR #7) |
