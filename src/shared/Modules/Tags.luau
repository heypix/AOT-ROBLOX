--!strict
-- Noms des tags CollectionService et des attributs partagés.

return table.freeze({
	TITAN = "Titan",
	SQUAD_MEMBER = "SquadMember",
	SUPPLY = "SupplyCrate",
	ROPE = "GrappleRope",

	-- QG et missions (noms des instances construites par QGService)
	QG_NAME = "QG",
	MISSION_BOARD = "MissionBoard", -- BasePart, la face avant (LookVector) regarde la salle
	MISSION_ZONE = "MissionZone", -- BasePart au sol, porte le ProximityPrompt
	MISSION_NOTES = "MissionNotes", -- Folder de notes (attribut MissionId)
	ATTR_MISSION_ID = "MissionId",

	-- Attributs du joueur (répliqués, lecture seule côté client)
	ATTR_GAS = "Gas",
	ATTR_BLADE_DURABILITY = "BladeDurability",
	ATTR_BLADE_SETS = "BladeSets",
	ATTR_KILLS = "Kills",

	-- Attributs des titans
	ATTR_NAPE_HEALTH = "NapeHealth",
	ATTR_NAPE_MAX_HEALTH = "NapeMaxHealth",
	ATTR_ALIVE = "Alive",

	-- Attributs des membres d'escouade
	ATTR_OWNER = "OwnerUserId",
	ATTR_MEMBER_NAME = "MemberName",
	ATTR_MEMBER_CLASS = "MemberClass",
	ATTR_MEMBER_RARITY = "MemberRarity",
	ATTR_ORDER = "Order",
	ATTR_SIDE = "Side",

	-- Équipement ODM visuel (attributs sur le modèle du personnage, posés par le serveur)
	ATTR_ODM_ENABLED = "ODMEnabled",
	ATTR_ODM_BLADES = "ODMBlades",
	ATTR_ODM_WAIST_FIT = "ODMWaistFit",
	ATTR_ODM_THIGH_FIT = "ODMThighFit",
	-- État du vol, posé par le serveur sur le personnage (pour les effets vus par tous)
	ATTR_ODM_HOOKED = "ODMHooked",
	ATTR_ODM_BOOSTING = "ODMBoosting",
})
