# Remotes

Liste tenue à jour à chaque ajout dans `src/shared/Remotes.luau`.
Tous les handlers serveur passent d'abord par `src/server/Util/RateLimit.luau`.

| Nom | Sens | Arguments | Validation serveur | Propriétaire |
|-----|------|-----------|--------------------|--------------|
| `GrappleFire` | client → serveur | `side: "Left"\|"Right"`, `part: BasePart`, `worldPoint: Vector3` | cadence 8/s ; types ; vecteur fini ; joueur vivant ; gaz > 0 ; part dans Workspace et hors de son perso ; distance ≤ `GRAPPLE_MAX_DISTANCE` + marge ; point sur la part ; ligne de vue (raycast). Refus → `GrappleBreak` | ODMService |
| `GrappleRelease` | client → serveur | `side` | cadence ; type | ODMService |
| `GrappleBreak` | serveur → client | `side` | — (le serveur coupe : refus, gaz vide, cible disparue, trop loin) | ODMService |
| `BoostState` | client → serveur | `active: boolean` | cadence 10/s ; type ; le gaz n'est consommé que si un câble est accroché | ODMService |
| `RequestSlash` | client → serveur | `titan: Model` | cadence 6/s ; titan vivant connu du serveur ; nuque à ≤ `SLASH_RANGE` + marge ; délai `SLASH_COOLDOWN` ; lames restantes. Dégâts calculés par le serveur (vitesse bornée) | CombatService |
| `SlashResult` | serveur → client | `damage: number`, `killed: boolean` | — (retour visuel) | CombatService |
| `SquadOrder` | client → serveur | `order: "Follow"\|"Attack"`, `titan: Model?` | cadence 4/s ; ordre connu ; titan vivant à ≤ `SQUAD_ATTACK_SEARCH_RANGE` du joueur, sinon le serveur choisit le plus proche | SquadService |

## Attributs répliqués (lecture seule côté client)
Noms dans `src/shared/Modules/Tags.luau`.
- Joueur : `Gas`, `BladeDurability`, `BladeSets`, `Kills`, `Order`.
- Personnage (modèle) : `ODMEnabled`, `ODMBlades`, `ODMWaistFit`, `ODMThighFit` (voir `docs/tech/odm-equipement.md`), `ODMHooked` et `ODMBoosting` (état du vol, posés par le serveur ; aussi `ODMHooked` sur les PNJ qui volent), lus par `ODMFlightController` pour la pose de vol et la fumée de gaz.
- Titan (tag `Titan`) : `NapeHealth`, `NapeMaxHealth`, `Alive`.
- Membre d'escouade (tag `SquadMember`, dans `Workspace.Squads.<UserId>`) : `OwnerUserId`, `MemberName`, `MemberClass`, `MemberRarity`, `Order`.
