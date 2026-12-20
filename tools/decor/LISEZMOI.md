# Décor du district de Hautepierre (modèles Blender)

18 modèles faits dans Blender pour la carte de la mission 01 : 6 maisons à colombages (2, 3 ou
4 étages, étroite ou large), deux tronçons de muraille (simple et à contrefort), la porte (arche à
claveaux et blason), le canon, le beffroi, la tour de guet, deux ponts, deux arbres, l'étal du
marché et la fontaine. Style d'inspiration germanique, dessins originaux.

Aperçus : `assets/models/hautepierre/apercu-*.png`. FBX : `assets/models/hautepierre/fbx/`.
Fichier Blender : `assets/models/hautepierre/hautepierre_decor.blend`.

## Importer dans Studio (une seule fois, à la main)

Rojo ne transporte pas les meshes : il faut les importer dans le lieu.

1. Dans Studio : onglet **Accueil** (ou **Modèle**) > **Importer 3D** (*Import 3D*).
2. Sélectionne **les 18 fichiers** de `assets/models/hautepierre/fbx/` d'un coup : ils arrivent
   dans la file d'import.
3. Réglages : garde **Import Only As Model** coché (un Model par fichier), le reste par défaut.
   L'échelle n'a pas d'importance : le jeu redonne leur taille aux pièces.
4. **Importer**. Les 18 modèles arrivent dans Workspace, chacun nommé comme son fichier
   (`Maison_3E_Large`, `Rempart_Troncon`…). Ne les renomme pas.
5. Dans **ServerStorage**, crée un **Folder** nommé exactement `DecorHautepierre` et glisse-y les
   18 modèles (ils ne doivent plus être dans Workspace).
6. Enregistre le lieu (Fichier > Enregistrer, ou publier).

C'est tout : au lancement de la mission 01, la carte se construit avec ces modèles. La console du
serveur affiche `[Mission01] district de Hautepierre, modèles Blender : … MeshParts`. Un modèle
absent ou mal nommé est listé dans ce message, et cette partie de la carte reste en blocs.

Pour revenir aux blocs : renomme ou supprime le dossier `DecorHautepierre`.

## Ce que fait le code

- `src/server/Scenarios/Mission01Decor.luau` clone les MeshParts des modèles importés, les place et
  les étire d'après `Mission01DecorManifest.luau` (généré par Blender : centre et taille en studs de
  chaque objet). Il retrouve aussi un éventuel quart de tour pris à l'import grâce à l'objet
  `Repere_Avant` (posé à l'avant de chaque modèle, jamais affiché).
- Chaque objet s'appelle `Groupe_Rôle` : le rôle donne la matière et la couleur Roblox (Enduit,
  Toit, Bois, Volet, Pierre, Muraille…), le groupe permet d'ôter une option (`Cheminee`,
  `Lucarne`) selon le plan des maisons.
- `Mission01District.luau` utilise ces modèles pour toutes les maisons (étirées à leur parcelle,
  couleurs du plan), les murailles, la porte, les canons, le beffroi, la tour de guet, les ponts,
  le marché, la fontaine et les arbres. Les murailles, la tour, le beffroi et les ponts gardent
  leurs blocs, invisibles, pour les collisions : les appuis du chemin de ronde et de la mission ne
  changent pas.

## Modifier les modèles

Le script `build_decor.py` construit tout en Python (aucune retouche à la main dans Blender).
Depuis la racine du dépôt :

```
"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe" -b --factory-startup -P tools/decor/build_decor.py -- --fbx assets/models/hautepierre/fbx --manifest src/server/Scenarios/Mission01DecorManifest.luau --renders assets/models/hautepierre --blend assets/models/hautepierre/hautepierre_decor.blend
```

Puis réimporter dans Studio les FBX modifiés (en remplaçant les anciens dans `DecorHautepierre`).
Le manifeste et les FBX doivent toujours venir du même passage du script.
