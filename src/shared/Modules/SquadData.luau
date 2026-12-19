--!strict
-- Données de jeu des escouades : classes, raretés, noms, génération de membres.
-- Logique pure (pas d'Instance), pour pouvoir l'équilibrer et la tester facilement.

local Types = require(script.Parent.Parent.Types)

type SquadClass = Types.SquadClass
type Rarity = Types.Rarity
type SquadStats = Types.SquadStats
type SquadMember = Types.SquadMember

local SquadData = {}

SquadData.CLASSES = table.freeze({ "Scout", "Blade", "Veteran", "Supplier", "Tactician" } :: { SquadClass })

-- Nom affiché et stat forte de chaque classe (voir le doc de conception).
SquadData.CLASS_INFO = table.freeze({
	Scout = { label = "Éclaireur", mainStat = "agility" },
	Blade = { label = "Lame", mainStat = "attack" },
	Veteran = { label = "Vétéran", mainStat = "endurance" },
	Supplier = { label = "Ravitailleur", mainStat = "management" },
	Tactician = { label = "Tacticien", mainStat = "support" },
} :: { [SquadClass]: { label: string, mainStat: string } })

-- Total de stats par rareté et chance au recrutement normal.
SquadData.RARITY_INFO =
	table.freeze({
		Recruit = { label = "Recrue", minTotal = 120, maxTotal = 180, weight = 60 },
		Soldier = { label = "Soldat", minTotal = 180, maxTotal = 240, weight = 28 },
		Elite = { label = "Élite", minTotal = 240, maxTotal = 320, weight = 10 },
		Hero = { label = "Héros", minTotal = 320, maxTotal = 420, weight = 2 },
	} :: { [Rarity]: { label: string, minTotal: number, maxTotal: number, weight: number } })

local STAT_KEYS = { "attack", "agility", "endurance", "management", "support" }
local MAIN_STAT_SHARE = 0.3 -- part du total donnée d'office à la stat forte

-- Noms originaux (aucun nom de la série).
local FIRST_NAMES = {
	"Aldric",
	"Brune",
	"Cassian",
	"Della",
	"Eamon",
	"Fiora",
	"Gaspard",
	"Hilde",
	"Ivo",
	"Jessa",
	"Konrad",
	"Lena",
	"Matthis",
	"Noor",
	"Oskar",
	"Pia",
	"Quill",
	"Rosa",
	"Soren",
	"Tilde",
}

local function clampStat(n: number): number
	return math.clamp(math.floor(n + 0.5), 1, 100)
end

-- Répartit `total` points sur les 5 stats, avec un bonus pour la stat forte.
function SquadData.rollStats(class: SquadClass, total: number, rng: Random): SquadStats
	local mainStat = SquadData.CLASS_INFO[class].mainStat
	local values: { [string]: number } = {}
	local mainPoints = total * MAIN_STAT_SHARE
	local rest = total - mainPoints
	local weights: { [string]: number } = {}
	local weightSum = 0
	for _, key in STAT_KEYS do
		local w = rng:NextNumber(0.5, 1.5)
		weights[key] = w
		weightSum += w
	end
	for _, key in STAT_KEYS do
		local share = rest * weights[key] / weightSum
		values[key] = share + (if key == mainStat then mainPoints else 0)
	end
	return {
		attack = clampStat(values.attack),
		agility = clampStat(values.agility),
		endurance = clampStat(values.endurance),
		management = clampStat(values.management),
		support = clampStat(values.support),
	}
end

function SquadData.rollRarity(rng: Random): Rarity
	local order: { Rarity } = { "Recruit", "Soldier", "Elite", "Hero" }
	local sum = 0
	for _, rarity in order do
		sum += SquadData.RARITY_INFO[rarity].weight
	end
	local roll = rng:NextNumber(0, sum)
	for _, rarity in order do
		roll -= SquadData.RARITY_INFO[rarity].weight
		if roll <= 0 then
			return rarity
		end
	end
	return "Recruit"
end

function SquadData.generateMember(id: string, class: SquadClass, rarity: Rarity, rng: Random): SquadMember
	local info = SquadData.RARITY_INFO[rarity]
	local total = rng:NextInteger(info.minTotal, info.maxTotal)
	return {
		id = id,
		name = FIRST_NAMES[rng:NextInteger(1, #FIRST_NAMES)],
		class = class,
		rarity = rarity,
		level = 1,
		stats = SquadData.rollStats(class, total, rng),
	}
end

-- Escouade de départ : 3 Recrues de classes différentes (Lame, Éclaireur, Vétéran).
function SquadData.generateStarterSquad(rng: Random): { SquadMember }
	local classes: { SquadClass } = { "Blade", "Scout", "Veteran" }
	local squad = {}
	for index, class in classes do
		table.insert(squad, SquadData.generateMember(`starter-{index}`, class, "Recruit", rng))
	end
	return squad
end

return SquadData
