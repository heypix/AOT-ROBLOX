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

return {}
