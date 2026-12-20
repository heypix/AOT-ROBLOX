# Équipement ODM visuel

Modèle 3D et script d'ajustement fournis par Merlin, intégrés dans `src/server/Services/ODMGearService.luau`.
Il habille **les joueurs et les PNJ d'escouade** avec le même équipement (ceinture, boîtiers, bonbonnes,
lanceurs, poignées et sabres). C'est purement visuel : le grappin, le gaz et les dégâts restent dans
`ODMService` et `CombatService`.

## Installer le modèle dans Studio (une seule fois)
Rojo ne sait pas importer un FBX, donc le modèle vit dans le fichier de place, pas dans `src/`.
1. Importer `ODM_Roblox.fbx` avec l'importateur 3D de Studio : **No Rig**, **Studs**, textures gardées,
   **Merge Meshes désactivé**. Garder les noms des 18 MeshParts.
2. Placer le modèle entier dans **ServerStorage**, nommé **`ODM_Roblox`** (Rojo ne touche pas à ServerStorage).
3. Si la texture est ignorée à l'import, appliquer `ODM_Couleurs.png` comme texture couleur des 18 maillages.
4. Ne pas insérer l'ancien script `ODM_AutoFit` : `ODMGearService` le remplace (sinon double équipement).

Sans le modèle, le jeu marche quand même : des blocs gris aux mêmes tailles et positions le remplacent,
avec un avertissement dans la sortie.

Fichiers sources (Git LFS) : `assets/models/odm/ODM_Roblox.fbx`, `ODM_Couleurs.png` (texture de secours)
et `ODM_Avatar.png` (aperçu du rendu). Faire `git lfs pull` pour les récupérer.

## Attributs (côté serveur, sur le modèle du personnage)
| Attribut | Type | Effet |
|----------|------|-------|
| `ODMEnabled` | booléen | `false` retire tout l'équipement |
| `ODMBlades` | booléen | `false` cache les sabres. `CombatService` le met à `false` quand il n'y a plus de lames, `true` à la recharge |
| `ODMWaistFit` | nombre (0,8 à 1,5) | élargit autour de la taille |
| `ODMThighFit` | nombre (0,8 à 1,5) | élargit autour des cuisses |

Les sabres et poignées disparaissent aussi quand le personnage tient un `Tool`.
Les pièces sont soudées aux membres (`WeldConstraint`), sans masse, sans collision et ignorées par les raycasts
(on ne peut pas s'accrocher à son propre équipement).

## API
`ODMGearService.equip(character: Model)` : équipe un personnage et le suit jusqu'à sa destruction.
Le rappeler sur un personnage déjà suivi force un recalcul. Les joueurs sont équipés automatiquement ;
`SquadService` l'appelle pour chaque PNJ.

## Balancier et ressenti (client)
- `GrappleController` : à l'impact, le câble prend la longueur crochet-joueur puis s'enroule
  (`GRAPPLE_REEL_SPEED`, plus vite au boost). `GrappleMath.ropeConstraint` empêche seulement
  de s'éloigner : la vitesse perpendiculaire est gardée, on tourne autour du point. Gravité allégée
  (`GRAPPLE_GRAVITY_SCALE`), touches de déplacement = contrôle en l'air, boost = poussée vers la visée.
  Vitesse limitée à `GRAPPLE_MAX_SWING_SPEED` ; le contrôle de vitesse serveur s'appuie dessus.
- `src/client/Modules/ODMFeedback.luau` : sons (tir, impact, rembobinage, vent, gaz), secousse de
  caméra (`Humanoid.CameraOffset`) et lignes de vitesse. Les sons sont des sons intégrés à Roblox
  en attendant de vrais sons : remplacer les `ODM_SOUND_*` de `Config` par des `rbxassetid://`.
