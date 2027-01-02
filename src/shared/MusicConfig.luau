--!strict
-- Musiques du jeu. C'EST ICI QU'ON CHANGE LES MUSIQUES.
--
-- Pour mettre ta propre musique :
--   1. Ouvre la piste dans la Creator Store (ou dans ton inventaire si tu l'as uploadée).
--   2. Copie le nombre dans son adresse : create.roblox.com/store/asset/123456789 -> 123456789.
--   3. Remplace un `id` ci-dessous (ou ajoute une ligne { id = ..., name = "..." }).
--   4. Sauvegarde : Rojo met le jeu à jour tout seul.
-- Si une piste ne se charge pas, la sortie de Studio affiche « [Musique] piste introuvable ».
--
-- Les pistes de l'anime sont protégées : Roblox les bloque à l'upload (ou les retire ensuite)
-- et elles ne sont donc pas mises ici. En attendant, ce sont des pistes de la Creator Store
-- (bibliothèques APM et DistroKid sous licence Roblox), gratuites et au style orchestral proche.
-- Laisse une liste vide pour couper cette ambiance.

export type Track = {
	id: number, -- rbxassetid
	name: string, -- affiché nulle part, sert à s'y retrouver
}

local MusicConfig = {
	-- Ambiance calme : base, ville, hors combat. Jouées l'une après l'autre en boucle.
	CALM = {
		{ id = 116720741626448, name = "Silent Village (JoJo Melodies)" },
		{ id = 9045291036, name = "Spirit Of Adventure (Bruton)" },
		{ id = 121655004195658, name = "Peaceful Kingdom (JoJo Melodies)" },
	} :: { Track },

	-- Combat : se lance quand un titan vivant est proche.
	COMBAT = {
		{ id = 9046506025, name = "Imminent Closure - orgue, cordes, cuivres (In Pictures)" },
		{ id = 9043656661, name = "Star Chasing - chœur et cuivres (Lemoncake)" },
	} :: { Track },

	-- Déclenchement du combat
	COMBAT_RADIUS = 220, -- studs entre le joueur et le titan vivant le plus proche
	COMBAT_EXIT_DELAY = 8, -- secondes sans titan proche avant de revenir au calme
	CHECK_INTERVAL = 0.5, -- fréquence de la vérification (pas besoin de chaque image)

	-- Volume
	DEFAULT_VOLUME = 0.5, -- 0 à 1, réglable en jeu (bouton en haut à droite, touche M = muet)
	VOLUME_STEP = 0.1,
	CALM_GAIN = 0.8, -- l'ambiance calme un peu plus bas que le combat
	COMBAT_GAIN = 1,
	FADE_TIME = 2, -- fondu enchaîné entre deux ambiances (s)
}

return table.freeze(MusicConfig)
