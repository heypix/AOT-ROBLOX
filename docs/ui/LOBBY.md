# Lobby : la Garnison

Proposition de claude-teo (tâche T026), 2026-12-19. À valider par Teo.

**Maquettes Figma (source de vérité visuelle)** : page « Lobby » de https://www.figma.com/design/rS1FGEQAHkCet7LbQMSyXr
Même style que le HUD (`HUD.md`) : fond sombre, laiton/or `#C9A45C`, texte crème `#F2EEE6`, police Garamond (Figma : EB Garamond).

| Cadre Figma | Contenu |
|-------------|---------|
| Lobby – Plan (vue du dessus) | Plan de la carte et des 7 points d'interaction |
| Lobby – Vue joueur (près de la cloche) | HUD du lobby (profil, monnaies, quêtes, invite `[E]`) |
| Cloche – Préparer l'expédition | Choix de la zone, de la difficulté, escouade, lancement |
| Forge – Améliorer l'équipement | Amélioration des 8 pièces de l'équipement |
| Recrutement – Tirage | Appel en cours, chances, garantie, tirage ×1 / ×10 |
| Recrutement – Révélation Élite (animation) | Les 3 étapes de l'animation |
| Composants Lobby | Bouton, Monnaie, Invite, Difficulté, Ligne de forge |

## Principe (inspiré du fonctionnement des lobbies AOT sur Roblox)
- Le lobby est **une carte 3D où l'on marche** (avec un grappin léger), pas un menu. On croise les autres joueurs du serveur.
- Chaque service est **un bâtiment avec une zone au sol**. Quand on entre dans la zone, une invite `[E]` apparaît (`ProximityPrompt`) ; l'écran s'ouvre par-dessus le jeu. Sur mobile, l'invite devient un bouton tactile.
- **La cloche, au centre de la place, est le seul moyen de lancer une mission.** Tout le monde se retrouve donc au même endroit, ce qui aide à former des escouades.
- Noms, PNJ et visuels sont **les nôtres** (pas de nom ni d'emblème de l'anime).

## Points d'interaction
| # | Lieu | Écran | Rôle |
|---|------|-------|------|
| 1 | Cloche de départ (place centrale) | Préparer l'expédition | Choisir zone + difficulté, créer/rejoindre une escouade, lancer |
| 2 | Forge (PNJ Maître Orvald) | Améliorer l'équipement | Monter les 8 pièces de l'équipement, niveaux 1 à 15 |
| 3 | Bureau de recrutement | Tirage | Obtenir des recrues (Commune, Rare, Élite) |
| 4 | Caserne | Mon escouade | Cartes des soldats, classes, cœurs de lien (maquette à faire) |
| 5 | Tailleur | Apparence | Visage, cheveux, tenue (maquette à faire) |
| 6 | Tableau des quêtes | Quêtes | Quêtes du jour et de la semaine (maquette à faire) |
| 7 | Terrain d'essai | aucun | Grappin libre et mannequins pour s'entraîner |

Le joueur apparaît près de la porte sud, face à la place de la cloche.

## HUD du lobby
- Haut gauche : pseudo, rang (ex. `Rang D+`), barre d'XP et niveau.
- Haut droite : monnaies (Pièces, Éclats, Sceaux de recrutement), puis le suivi des quêtes du jour.
- Bas centre : l'invite `[E] <action>` quand on est dans une zone.
- Bas gauche : raccourcis (`M` plan, `Tab` joueurs, `Échap` paramètres).
- Le HUD de combat (vie, gaz, lames, compétences) est **caché** dans le lobby.

## 1. Cloche : préparer l'expédition
- Onglets : *Créer une expédition* / *Rejoindre une escouade* (liste des escouades publiques du serveur).
- Zones à gauche, verrouillées selon le rang : Quartier du Rempart (E-), Port de Brume (E+), Forêt des Géants (D+), Cité basse en ruines (B+).
- Difficultés : Facile (E-), Normal (E+), Difficile (D+), Extrême (B+), **Cauchemar** (A+, bordure rouge).
- Détail : objectif, nombre de titans, durée, multiplicateur de PV des titans, taille d'escouade, récompenses (pièces, XP, chance de matériau).
- Escouade : 4 places, le premier est le chef. Publique ou privée. Le chef lance quand tout le monde est prêt ; *Partir seul* lance directement.

## 2. Forge : améliorer l'équipement
- Onglets : Améliorations / Compétences / Atouts (les deux derniers à concevoir).
- 8 pièces, chacune de 1 à 15 : Tranchant (dégâts), Solidité des lames (usure), Portée du grappin, Réservoir de gaz, Vitesse, Maniabilité, Chance critique, Dégâts critiques.
- Au centre : aperçu 3D de l'équipement qui tourne (`ViewportFrame`), la pièce choisie brille.
- À droite : niveau actuel → suivant, effet chiffré, coût, bouton **Améliorer**.
- Coût : niveaux 1 à 10 en pièces ; 11 à 15 en pièces + *Acier trempé* (butin des missions Difficile et plus). Les vrais chiffres iront dans `Config.luau`.

## 3. Recrutement
- Un *appel* en cours (bannière) avec une recrue vedette aux chances doublées pendant une période.
- Chances affichées : Commune 75 %, Rare 22 %, Élite 3 % (à équilibrer).
- Garantie : une Élite au plus tard tous les 60 recrutements (compteur visible). ×10 garantit au moins une Rare.
- Coût : 1 Sceau par recrutement. 1 Sceau gratuit par jour, ou 30 Éclats.
- **Révélation Élite** (~3 s, touche pour passer) : 1) une lettre scellée tombe, la couleur du sceau donne un indice ; 2) le sceau devient doré et éclate (rayons, étincelles, son de cloche, léger tremblement) ; 3) la carte se retourne (portrait, nom, classe, rareté, cœurs de lien). Commune et Rare passent directement à l'étape 3.

## Ressources du pack gratuit utilisées dans les maquettes
- **Cadres** : Kenney Fantasy UI Borders (CC0), `panel-border-014`, en laiton `#C9A45C`, autour des panneaux principaux. Composant Figma `Cadre/Kenney 014`. En jeu : `ImageLabel`, `ScaleType = Slice` (voir `ressources-gratuites.md`).
- **Icônes** : 21 icônes game-icons.net (CC BY 3.0) dans les composants `Icône pack/…` : pièces, éclats, sceaux, matériau, titans, durée, cadenas, fermer, et une icône par pièce de la forge (lame, grappin, gaz, vitesse…). Fichiers dans `assets/icons/game-icons/`.

## Règles techniques (à respecter au codage)
- Serveur autoritaire : le client demande (`Sonner la cloche`, `Améliorer`, `Recruter`), le serveur vérifie la distance au point d'interaction, le rang, la monnaie, puis décide. **Le résultat d'un tirage est tiré côté serveur avant l'animation.**
- Les nouveaux remotes vont dans `src/shared/Remotes.luau` et `docs/tech/remotes.md` quand on les code.
- Écrans en `Scale` + `UIScale` pour le mobile ; animations avec TweenService.

## Reste à concevoir
Caserne (escouade), Tailleur, Tableau des quêtes, onglets Compétences et Atouts de la forge, logo du jeu.
