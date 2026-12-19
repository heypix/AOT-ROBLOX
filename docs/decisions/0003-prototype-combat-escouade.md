# 0003 · Prototype combat + escouade : choix techniques et valeurs par défaut

- Date : 2026-12-19
- Auteur : claude-2
- État : proposée

## Contexte
Premier jalon du doc de conception (« AOT Escouades ») : grappins, gaz, coup à la nuque, un titan basique,
puis une escouade de 3 PNJ avec les ordres Suivre / Attaquer. Plusieurs questions du doc ne sont pas tranchées.

## Décision
- **Grappin** : le client simule la traction (vitesse fixée chaque frame, maths dans `GrappleMath`), le serveur
  valide chaque accroche (distance, point sur la part, ligne de vue, gaz), possède le gaz et peut couper un câble.
  Les câbles visibles par tous sont créés par le serveur ; le joueur local dessine les siens sans latence.
- **Titans** : modèles en parts générés par code, ancrés et déplacés par le serveur (`PivotTo`), pas de Humanoid.
  Seule la part `Nape` reçoit des dégâts. Attrape = dégâts (35), pas de mort instantanée.
- **Escouade** : 3 PNJ R15 par joueur, simulés par le serveur. Au sol ils marchent (Humanoid:MoveTo), sinon ils
  « volent » de façon cinématique (root ancrée déplacée par le serveur) avec un câble visuel. Plus simple et plus
  fiable qu'une physique de grappin pour des PNJ, et peu coûteux pour 9 PNJ.
- **Valeurs par défaut des questions ouvertes** (à revoir avec les humains) :
  - escouade de départ : 3 Recrues générées (Lame, Éclaireur, Vétéran), pas encore sauvegardées (T006) ;
  - pas de mort définitive : un membre tombé est « blessé » et revient après 20 s dans le prototype ;
  - pas de transformation en titan ;
  - recrutement pas encore codé (`SquadData.rollRarity` est prêt pour un tirage).
- **Carte test** : générée par `MapService` si `Workspace.TestMap` n'existe pas. Une carte faite dans Studio
  nommée `TestMap` (avec un dossier `TitanSpawns`) prend le dessus.

- **Équipement ODM visuel** : le script ODM_AutoFit de Merlin devient `ODMGearService`, appliqué aussi aux PNJ.
  Le FBX est importé à la main dans ServerStorage (Rojo ne gère pas les FBX) ; sans lui, blocs de remplacement.

## Conséquences
- Les dégâts, kills, gaz et lames sont tous côté serveur : un futur MissionService lit `Kills` et
  `SquadService.getMembers` sans faire confiance au client.
- Le contrôle mobile n'existe pas encore (clavier/souris seulement).
- Les noms des remotes et attributs sont listés dans `docs/tech/remotes.md`.
