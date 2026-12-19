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
| T007 | HUD : gaz, lames, vie                                        | socle       |          | libre |              |
| T008 | Carte test : rue avec bâtiments pour s'accrocher             | monde       |          | libre |              |
| T009 | Vision : escouades, recrutement, missions, difficultés (docs) | design | claude-2 | en relecture | claude-2/T009-vision-escouades |
| T010 | Données d'escouade : membre (stats, classe, rareté, traits) dans le profil | escouade |  | libre |  |
| T011 | SquadService : créer, entraîner, renvoyer, soigner un membre (serveur) | escouade |  | libre |  |
| T012 | PNJ d'escouade : suivre le joueur, attaquer une cible (prototype) | escouade |  | libre |  |
| T013 | Ordres d'escouade : Suivre, Attaquer ma cible, Se disperser, Ravitailler | escouade |  | libre |  |
| T014 | RecruitService : tableau de 4 recrues renouvelé + tirage avec garantie | recrutement |  | libre |  |
| T015 | UI Caserne : liste des membres, choix des 3 actifs, recrutement | recrutement |  | libre |  |
| T016 | Économie : Pièces gagnées en fin de mission, note S à C | socle |  | libre |  |
| T017 | Groupe coop (2 à 3 joueurs) + téléportation Caserne vers Mission | socle |  | libre |  |
| T018 | Difficultés : 5 niveaux, multiplicateurs, déblocages | titans |  | libre |  |
