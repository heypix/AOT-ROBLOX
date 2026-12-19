# Architecture

## Arborescence (Rojo)
```
src/
  server/            -> ServerScriptService.Server
    init.server.luau   amorce : charge les Services, appelle Init puis Start
    Services/          un ModuleScript par système serveur (TitanService, GrappleService...)
  client/            -> StarterPlayer.StarterPlayerScripts.Client
    init.client.luau   amorce : charge les Controllers
    Controllers/       un ModuleScript par système client (GrappleController, HudController...)
  shared/            -> ReplicatedStorage.Shared
    Remotes.luau       déclaration unique de tous les RemoteEvents / RemoteFunctions
    Types.luau         types partagés
    Config.luau        constantes de gameplay (vitesses, dégâts, portée...)
    Modules/           logique pure réutilisable (maths du grappin, etc.)
```

## Cycle de vie
Chaque Service/Controller expose `Init()` (préparer, sans dépendre des autres) puis `Start()` (connecter les événements).
Les amorces appellent tous les `Init` puis tous les `Start`.

## Réseau
- Le client envoie des **intentions** (`RequestGrapple(target)`, `RequestSlash(titan)`).
- Le serveur vérifie distance, ligne de vue, cadence, état du joueur, puis applique.
- Le mouvement au grappin peut être simulé côté client pour la fluidité, mais le serveur vérifie la vraisemblance (vitesse max, téléportations).

## Données sauvegardées
Décrites dans `docs/tech/data.md` (à créer avec T006). Tout changement de format = nouvelle version de schéma + migration.
