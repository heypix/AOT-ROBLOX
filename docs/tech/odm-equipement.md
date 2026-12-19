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

Les fichiers sources (`ODM_Roblox.fbx`, `ODM_Couleurs.png`) doivent aller dans `assets/models/odm/` via Git LFS.
Les sessions Claude cloud ne peuvent pas envoyer de LFS : un humain doit les committer depuis son ordinateur.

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
