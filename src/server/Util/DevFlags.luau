--!strict
-- Réglages de test. Ils n'ont d'effet que dans Roblox Studio : sur un serveur publié, tout est coupé.
-- Pour tester, changer la valeur de gauche (cas Studio) puis relancer la partie dans Studio.
-- MISSION01_AUTOSTART : lance la mission 01 pour le premier joueur, sans passer par le tableau.
-- MISSION01_START_PHASE : 1 = intro, 2 = patrouille, 3 = alerte, 4 = chaos, 5 = boss, 6 = retraite, 7 = fin.
-- LOG_SINK : URL locale qui reçoit la sortie du serveur (débogage), nil pour désactiver.

local RunService = game:GetService("RunService")

local studio = RunService:IsStudio()

return table.freeze({
	MISSION01_AUTOSTART = if studio then false else false,
	MISSION01_START_PHASE = if studio then 1 else 1,
	LOG_SINK = (if studio then nil else nil) :: string?,
})
