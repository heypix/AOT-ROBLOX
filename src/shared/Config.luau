--!strict
-- Valeurs de gameplay. Ne jamais les mettre en dur ailleurs.

local Config = {
	GRAPPLE_MAX_DISTANCE = 120,
	GAS_MAX = 100,
	GAS_BOOST_COST_PER_SECOND = 15,
	BLADE_DURABILITY = 8,
	TITAN_NAPE_DAMAGE_MULTIPLIER = 1,
}

return table.freeze(Config)
