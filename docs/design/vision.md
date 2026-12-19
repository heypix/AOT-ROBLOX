# Vision du jeu

> Version validée avec Merlin le 2026-12-19. Document de conception complet : https://claude.ai/artifact/QcrVGJeQy7MALncCALLwFn

## Le fantasme
Voler entre les bâtiments au grappin, à toute vitesse, abattre des géants en visant leur point faible,
et **commander sa propre escouade** de soldats qu'on recrute et fait progresser.

## Inspirations
- Jeux Roblox du genre (combat au grappin, raretés de « familles » et perks, difficultés).
- Jeux console du genre (escouade composée par le joueur, ordres aux alliés, missions de reconnaissance, lien d'amitié).

On reprend des mécaniques, jamais des noms, personnages ou visuels (voir *Propriété intellectuelle*).

## Boucle de jeu (10 à 15 min)
1. **Caserne (lobby)** : gérer son escouade, choisir 3 membres actifs, améliorer son équipement, inviter des amis.
2. **Tableau des missions** : choisir une mission et une difficulté ; le chef de groupe lance.
3. **Mission** : le joueur se bat lui-même, ses 3 membres PNJ l'accompagnent et suivent ses ordres. Les escouades des amis sont dans la même partie.
4. **Fin de mission** : note (S, A, B, C), Pièces, XP pour chaque membre, points de lien.
5. **Retour caserne** : recrutement, entraînement, achats, puis mission plus dure.

Un membre tombé au combat est **blessé** et indisponible pour la mission suivante (pas de mort définitive en V1).

## Mécaniques clés
- **Équipement de manœuvre** : deux câbles (gauche / droite), gaz pour accélérer, gestion de la réserve.
- **Lames** : durabilité, rechargement à des points de ravitaillement.
- **Titans** : plusieurs tailles et comportements, ne meurent que par un coup à la nuque.
- **Escouade de PNJ** : voir ci-dessous.

## Escouade
Caserne de 10 places (extensible), 3 membres actifs par mission.

### Stats (1 à 100)
| Stat | Effet en mission |
|------|------------------|
| Attaque | Dégâts à la nuque, vitesse pour tuer un titan |
| Agilité | Vitesse en manœuvre, esquive des attrapes |
| Endurance | Points de vie, résistance aux coups |
| Gestion | Consommation de gaz et de lames |
| Soutien | Efficacité des actions d'équipe (distraire, couper les jambes, soigner) |

### Classes
| Classe | Rôle | Stat forte |
|--------|------|------------|
| Éclaireur | Repère et attire les titans | Agilité |
| Lame | Tue vite à la nuque | Attaque |
| Vétéran | Encaisse, protège le joueur | Endurance |
| Ravitailleur | Recharge gaz et lames des alliés sur place | Gestion |
| Tacticien | Coupe les jambes, immobilise | Soutien |

### Raretés
| Rareté | Total de stats | Traits | Chance (tirage) |
|--------|----------------|--------|-----------------|
| Recrue (commun) | 120 à 180 | 0 | 60 % |
| Soldat (rare) | 180 à 240 | 1 | 28 % |
| Élite (épique) | 240 à 320 | 1 fort | 10 % |
| Héros (légendaire) | 320 à 420 | 2, dont 1 unique | 2 % |

Exemples de traits : *Sang-froid* (+20 % dégâts sous 30 % de vie), *Économe* (-30 % gaz), *Protecteur* (intercepte une attrape visant le joueur, une fois par mission).

### Recrutement
- **Tableau de recrues** : 4 candidats visibles avec leurs stats, renouvelé toutes les 30 min, prix affiché.
- **Tirage aléatoire** : payé en Pièces, chances ci-dessus, Élite garantie tous les 30 tirages.
- **Récompense de mission** : un membre rare peut rejoindre après une mission difficile réussie.

### Progression d'un membre
Niveaux 1 à 30 par l'XP de mission (+2 points de stats par niveau, répartis selon la classe).
Lien avec le joueur de 0 à 5 cœurs : chaque cœur débloque une action d'équipe.

## Coop entre escouades
- Jusqu'à **3 joueurs** par mission, chacun avec ses 3 membres : 12 combattants au maximum.
- Chaque joueur commande seulement sa propre escouade, 4 ordres : Suivre, Attaquer ma cible, Se disperser, Ravitailler.
- **Combo d'escouades** : deux escouades qui frappent le même titan dans un court délai = bonus de dégâts.
- Récompenses complètes pour chacun + 10 % par ami présent.
- Titans multipliés selon le nombre de joueurs : ×1, ×1,6, ×2,2.
- Le solo reste jouable grâce aux 3 membres.
- Budget : 12 combattants et 10 à 20 titans par partie, pour rester fluide sur mobile.

## Missions
| Type | Objectif | Durée visée |
|------|----------|-------------|
| Extermination | Tuer X titans dans une zone | 8 min |
| Escorte | Protéger un convoi jusqu'au mur | 10 min |
| Reconnaissance | Atteindre 3 points et revenir | 10 min |
| Défense | Tenir une porte pendant des vagues | 12 min |
| Chasse | Abattre un titan spécial à capacités | 12 min |

## Difficultés
| Difficulté | Force des titans | Titans spéciaux | Récompense | Déblocage |
|------------|------------------|-----------------|------------|-----------|
| Facile | ×1 | 0 | ×1 | Dès le début |
| Normal | ×1,5 | 1 | ×1,6 | 3 missions en Facile |
| Difficile | ×2,2 | 2 à 3 | ×2,5 | Note A en Normal |
| Extrême | ×3 | 4+ et un boss | ×4 | Note A en Difficile |
| Cauchemar | ×4, pas de ravitaillement auto | Beaucoup | ×6 + chance de recrue Héros | Note S en Extrême |

Note S à C : temps, dégâts subis, membres tombés, combos d'escouades.

## Économie
Une seule monnaie gagnée en jouant : les **Pièces**. Repère : une recrue Soldat ≈ 3 missions en Normal.

| Source | Gain (base Facile) |
|--------|--------------------|
| Mission réussie | 100 × multiplicateur de difficulté |
| Note | S +50 %, A +25 %, B +10 % |
| Groupe | +10 % par ami présent |
| Défi quotidien | 300 |

| Dépense | Prix indicatif |
|---------|----------------|
| Recrue du tableau | Recrue 150, Soldat 450, Élite 1 500, Héros 6 000 |
| Tirage | 250 |
| Entraînement (+1 niveau) | 50 × niveau visé |
| Place de caserne | 1 000, puis +50 % à chaque fois |
| Amélioration d'équipement | 200 à 5 000 |
| Soin immédiat d'un membre | 100 |

Renvoyer un membre rend 30 % de son prix. Achats Robux éventuels : cosmétique ou confort uniquement, jamais de stats.

## Questions ouvertes
- Recrutement : tableau, tirage, ou les deux ?
- Mort définitive des membres en Cauchemar ?
- Nom du jeu (original).

## Hors périmètre pour la première version
Transformation en titan, histoire scénarisée, PvP.

## Propriété intellectuelle
On s'inspire du genre, mais noms, personnages, emblèmes et musiques sont les nôtres.
