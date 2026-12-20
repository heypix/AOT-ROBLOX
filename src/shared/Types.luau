--!strict
-- Types partagés entre client et serveur.

export type GrappleSide = "Left" | "Right"

export type SquadOrder = "Follow" | "Attack"

export type SquadClass = "Scout" | "Blade" | "Veteran" | "Supplier" | "Tactician"

export type Rarity = "Recruit" | "Soldier" | "Elite" | "Hero"

export type SquadStats = {
	attack: number,
	agility: number,
	endurance: number,
	management: number,
	support: number,
}

-- Un membre d'escouade tel qu'il sera sauvegardé (voir T006 pour la persistance).
export type SquadMember = {
	id: string,
	name: string,
	class: SquadClass,
	rarity: Rarity,
	level: number,
	stats: SquadStats,
}

-- Missions (T028) ------------------------------------------------------------

export type MissionDifficulty = "Easy" | "Normal" | "Hard" | "Extreme" | "Nightmare"

export type MissionDefinition = {
	id: string,
	name: string,
	zone: string,
	difficulty: MissionDifficulty,
	briefing: string,
	sector: string,
	taskKind: string,
	taskCount: number,
	taskLabel: string,
	titanCount: number, -- titans à abattre pour réussir
	maxAlive: number, -- titans présents en même temps
	timeLimit: number, -- secondes
	titanStrength: number, -- multiplie la vie de la nuque et les dégâts des titans
	rewardCoins: number,
	rewardXp: number,
	scenario: string?, -- mission scénarisée (ex. « Mission01 ») : remplace la vague par défaut
}

export type MissionPhase = "Idle" | "Briefing" | "Active" | "Ended"

-- État de l'expédition du serveur, envoyé à tous les clients.
export type MissionStatus = {
	phase: MissionPhase,
	missionId: string?,
	participants: { number }, -- UserId
	participantNames: { string },
	kills: number,
	secured: number,
	target: number,
	departAt: number?, -- Workspace:GetServerTimeNow()
	endsAt: number?,
}

export type MissionResult = {
	missionId: string,
	success: boolean,
	reason: string,
	kills: number,
	secured: number,
	target: number,
	duration: number,
	rewardCoins: number,
	rewardXp: number,
	scenario: string?, -- présent pour une mission scénarisée : l'écran de résultat détaillé s'en charge
	report: { [string]: any }?, -- bilan détaillé (rang, civils, soldats, précision...)
}

-- MissionEvent (serveur -> client) : (kind, payload)
export type MissionEventKind = "Status" | "Travel" | "Result" | "Notice"

-- MissionRequest (client -> serveur) : (action, missionId?)
export type MissionAction = "Start" | "Join" | "Leave" | "Sync"

return {}
