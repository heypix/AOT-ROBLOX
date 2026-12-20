--!strict
-- T028 : missions affichées au tableau du QG. Données seulement, lues par le serveur et le client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

type MissionDefinition = Types.MissionDefinition
type MissionDifficulty = Types.MissionDifficulty

export type DifficultyInfo = {
	label: string,
	rank: string, -- rang conseillé (le rang n'est pas encore codé)
	color: Color3,
	order: number,
}

local DIFFICULTIES: { [MissionDifficulty]: DifficultyInfo } = {
	Easy = { label = "Facile", rank = "E-", color = Color3.fromRGB(120, 190, 110), order = 1 },
	Normal = { label = "Normal", rank = "E+", color = Color3.fromRGB(110, 160, 215), order = 2 },
	Hard = { label = "Difficile", rank = "D+", color = Color3.fromRGB(225, 165, 70), order = 3 },
	Extreme = { label = "Extrême", rank = "B+", color = Color3.fromRGB(215, 90, 60), order = 4 },
	Nightmare = { label = "Cauchemar", rank = "A+", color = Color3.fromRGB(170, 30, 40), order = 5 },
}

local MISSIONS: { MissionDefinition } = {
	{
		id = "rempart_patrouille",
		name = "Le jour où tout bascule",
		zone = "Quartier du Rempart",
		difficulty = "Easy",
		sector = "Rempart",
		taskKind = "Hunt",
		taskCount = 0,
		taskLabel = "",
		briefing = "Mission 01. Une simple reconnaissance des remparts de l'Est avec l'escouade du capitaine Delcourt... Durée : 12 à 18 min.",
		titanCount = 1, -- le boss : le reste des objectifs est géré par le scénario
		maxAlive = 0,
		timeLimit = 40 * 60, -- sécurité seulement : le scénario a ses propres comptes à rebours
		titanStrength = 0.8,
		rewardCoins = 400,
		rewardXp = 250,
		scenario = "Mission01",
	},
	{
		id = "rempart_marche",
		name = "Brèche au marché",
		zone = "Quartier du Rempart",
		difficulty = "Normal",
		sector = "Rempart",
		taskKind = "Aid",
		taskCount = 2,
		taskLabel = "blessés",
		briefing = "Secourez les blessés aux drapeaux du marché et éliminez les titans qui bloquent la sortie.",
		titanCount = 8,
		maxAlive = 3,
		timeLimit = 8 * 60,
		titanStrength = 1,
		rewardCoins = 250,
		rewardXp = 120,
	},
	{
		id = "port_brume",
		name = "Nettoyage du Port de Brume",
		zone = "Port de Brume",
		difficulty = "Normal",
		sector = "Port",
		taskKind = "Cargo",
		taskCount = 3,
		taskLabel = "caisses",
		briefing = "Récupérez les caisses de ravitaillement sur les quais et nettoyez le port.",
		titanCount = 10,
		maxAlive = 4,
		timeLimit = 9 * 60,
		titanStrength = 1.1,
		rewardCoins = 320,
		rewardXp = 150,
	},
	{
		id = "foret_chasse",
		name = "Chasse dans la Forêt des Géants",
		zone = "Forêt des Géants",
		difficulty = "Hard",
		sector = "Foret",
		taskKind = "Beacon",
		taskCount = 3,
		taskLabel = "balises",
		briefing = "Allumez les balises sous les arbres pour guider le convoi. Éliminez les titans sur sa route.",
		titanCount = 12,
		maxAlive = 5,
		timeLimit = 10 * 60,
		titanStrength = 1.5,
		rewardCoins = 520,
		rewardXp = 260,
	},
	{
		id = "cite_dernier_rempart",
		name = "Dernier rempart",
		zone = "Cité basse en ruines",
		difficulty = "Extreme",
		sector = "Ruines",
		taskKind = "Aid",
		taskCount = 4,
		taskLabel = "blessés",
		briefing = "Retrouvez les blessés de la garnison dans les ruines et couvrez leur évacuation.",
		titanCount = 16,
		maxAlive = 6,
		timeLimit = 12 * 60,
		titanStrength = 2.2,
		rewardCoins = 900,
		rewardXp = 450,
	},
	{
		id = "nuit_sans_aube",
		name = "Nuit sans aube",
		zone = "Cité basse en ruines",
		difficulty = "Nightmare",
		sector = "Ruines",
		taskKind = "Beacon",
		taskCount = 4,
		taskLabel = "balises",
		briefing = "Rallumez les balises de la cité basse et anéantissez la dernière vague de titans.",
		titanCount = 20,
		maxAlive = 7,
		timeLimit = 12 * 60,
		titanStrength = 3,
		rewardCoins = 1500,
		rewardXp = 800,
	},
}

local byId: { [string]: MissionDefinition } = {}
for _, mission in MISSIONS do
	byId[mission.id] = mission
end

local MissionData = {}

MissionData.MISSIONS = table.freeze(MISSIONS)
MissionData.DIFFICULTIES = table.freeze(DIFFICULTIES)

function MissionData.get(id: unknown): MissionDefinition?
	if typeof(id) ~= "string" then
		return nil
	end
	return byId[id]
end

function MissionData.formatTime(seconds: number): string
	local total = math.max(0, math.floor(seconds))
	return string.format("%d:%02d", total // 60, total % 60)
end

return MissionData
