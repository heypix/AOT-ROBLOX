# Missions au QG (T028)

Proposition de claude-2, 2026-12-20, demandée par Merlin (« comme AOTR et AOT 2 »).

## Déroulé joueur
1. On apparaît au **QG** (construit par `QGService`, à `Config.QG_ORIGIN`, loin de la carte des missions).
2. Dans la **Salle des missions** (au nord de la cour), une zone dorée au sol devant le tableau affiche l'invite **[F] Voir les missions** (Q et E servent aux grappins).
3. **Micro-cinématique** (~3 s, Espace ou clic pour passer) : bandes noires, plan large de la salle, travelling vers le tableau, les notes de mission s'allument une à une, titre « Salle des missions ».
4. **Écran des missions** à droite, le tableau reste visible à gauche ; la note de la mission choisie est surlignée. Détail : zone, difficulté, objectif, titans en même temps, temps limite, puissance des titans, récompenses.
5. **Partir** lance un briefing de `MISSION_BRIEFING_TIME` s : les autres joueurs voient « … part dans N s » et peuvent **Rejoindre** depuis le tableau (coop). Une seule expédition à la fois par serveur ; on peut aussi la rejoindre en cours.
6. **Départ** : fondu au noir avec le nom de la mission, téléportation sur la carte (avec son escouade, gaz et lames remplis). Le HUD affiche l'objectif `Titans abattus k / n · Temps`.
7. **Fin** : tous les titans abattus (réussite), temps écoulé ou toute l'expédition tombée (échec). Écran de résultat `MISSION_RESULT_TIME` s, puis fondu et retour au QG.
8. Un joueur tombé réapparaît au QG et peut rejoindre l'expédition depuis le tableau.

## Données
- Missions : `src/shared/Modules/MissionData.luau` (6 missions, Facile à Cauchemar, zones du lobby). Toutes utilisent la carte test en attendant les vraies cartes.
- `titanStrength` multiplie la vie de la nuque et les dégâts des titans. `maxAlive` = titans présents en même temps.
- Récompenses affichées seulement : elles seront créditées avec l'économie (T016) et la sauvegarde (T006).

## Pour une carte ou un QG faits à la main
- QG : un Model `QG` dans Workspace avec une BasePart `MissionBoard` (face avant = LookVector vers la salle), une BasePart `MissionZone`, une `SpawnLocation`, et un dossier `MissionNotes` (parts avec l'attribut `MissionId`, optionnel).
- Carte de mission : une part `MissionStart` dans `TestMap` (arrivée des joueurs). Les `SpawnLocation` de la carte sont désactivées.

## Missions scénarisées (mission 01)

Une mission peut porter `scenario = "Mission01"` dans `MissionData`. `MissionService` charge alors
`ServerScriptService.Server.Scenarios.<scenario>` au lieu de la vague de titans classique. Le module expose
`begin(ctx)`, `spawnFor(player)` (point de contrôle), `onJoined`, `onDied`, `onTitanKilled`, `stop()` et termine
lui-même la mission avec `ctx.finish(succès, raison, rapport)` (rang, récompenses, mission débloquée).

Mission 01 « Le jour où tout bascule » (secteur Rempart, 12 à 18 min) :
1. Intro (cinématique passable, ~24 s) · 2. Patrouille de toit en toit derrière le capitaine Delcourt (tutoriel discret)
3. Alerte : fusée rouge, cloches, explosion de la porte est, titans dans la brume · 4. Chaos : 5 civils, 3 titans bloqueurs,
convoi d'évacuation, Ines coincée (temps limité), objectif secondaire aléatoire · 5. Titan anormal (tendons des chevilles
puis nuque, attaques annoncées, esquives) · 6. Retraite (compte à rebours, effondrements, survivants optionnels, herse)
· 7. Fin sur le rempart puis résultats (rang S à D).

Tout se règle dans `src/shared/Modules/Mission01Data.luau` (positions, répliques, musiques, durées, difficulté).
Les décors temporaires (portes, plaine, cour de la garnison, incendies…) sont créés à l'entrée et retirés à la sortie :
le secteur reste intact pour les autres missions. Réglages de test Studio : `src/server/Util/DevFlags.luau`.

### Carte de la mission 01 : le district de Hautepierre
Un district original en demi-cercle collé à la muraille principale (porte de l'Est au sommet de l'arc,
porte intérieure dans la muraille principale) : muraille de 100 studs à contreforts et bandeaux, rails et
canons sur le chemin de ronde, environ 1 500 maisons à colombages et toits de tuiles en rangées concentriques,
beffroi, canal nord-sud et ponts, campagne en champs autour. Construit en parts au début de la mission
(`Scenarios/Mission01District`, ~13 000 pièces), le quartier d'origine est rangé dans ServerStorage puis remis
à la fin. Plan des maisons : `tools/district/generate.py` (aperçu : `--preview`). `Mission01Data.DISTRICT.enabled
= false` rejoue la mission dans le quartier d'origine ; `detailed = false` allège les maisons.
