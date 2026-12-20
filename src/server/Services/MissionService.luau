--!strict
-- T028 : expéditions lancées depuis le tableau du QG.
-- Une seule expédition à la fois par serveur (coop) : le premier joueur choisit la mission,
-- les autres la rejoignent depuis le tableau pendant le briefing ou en cours de route.
-- Déroulé : Idle -> Briefing (compte à rebours) -> Active (vague de titans) -> Ended (résultat) -> Idle.
-- Le client demande (MissionRequest), le serveur vérifie la distance au tableau, la cadence et l'état.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local MissionData = require(ReplicatedStorage.Shared.Modules.MissionData)
local RateLimit = require(script.Parent.Parent.Util.RateLimit)
local Characters = require(script.Parent.Parent.Util.Characters)
local CombatService = require(script.Parent.CombatService)
local MapService = require(script.Parent.MapService)
local ODMService = require(script.Parent.ODMService)
local QGService = require(script.Parent.QGService)
local SquadService = require(script.Parent.SquadService)
local TitanService = require(script.Parent.TitanService)

type MissionDefinition = Types.MissionDefinition
type MissionPhase = Types.MissionPhase
type MissionStatus = Types.MissionStatus
type MissionResult = Types.MissionResult

local ARRIVAL_SPACING = 8 -- écart entre les joueurs qui arrivent ensemble

local MissionService = {}

local missionEvent: RemoteEvent
local phase: MissionPhase = "Idle"
local current: MissionDefinition? = nil
local participants: { Player } = {}
local deathConnections: { [Player]: RBXScriptConnection } = {}
local kills = 0
local departAt: number? = nil
local startedAt = 0
local endsAt: number? = nil
local runId = 0 -- change à chaque expédition : invalide les task.delay d'une expédition terminée

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function isParticipant(player: Player): boolean
	return table.find(participants, player) ~= nil
end

local function buildStatus(): MissionStatus
	local ids = {}
	local names = {}
	for _, player in participants do
		table.insert(ids, player.UserId)
		table.insert(names, player.DisplayName)
	end
	local mission = current
	return {
		phase = phase,
		missionId = if mission then mission.id else nil,
		participants = ids,
		participantNames = names,
		kills = kills,
		target = if mission then mission.titanCount else 0,
		departAt = departAt,
		endsAt = endsAt,
	}
end

local function broadcast()
	missionEvent:FireAllClients("Status", buildStatus())
end

local function notice(player: Player, text: string)
	missionEvent:FireClient(player, "Notice", text)
end

local function stopWatchingDeath(player: Player)
	local connection = deathConnections[player]
	if connection then
		connection:Disconnect()
		deathConnections[player] = nil
	end
end

local function removeParticipant(player: Player)
	local index = table.find(participants, player)
	if index then
		table.remove(participants, index)
	end
	stopWatchingDeath(player)
end

-- Fondu au noir chez le client, puis téléportation (serveur) au milieu du fondu.
local function travel(player: Player, title: string, subtitle: string, destination: CFrame, id: number)
	missionEvent:FireClient(player, "Travel", { title = title, subtitle = subtitle })
	task.delay(Config.MISSION_TRAVEL_FADE, function()
		if runId ~= id or player.Parent ~= Players then
			return
		end
		local character = player.Character
		if not character or not Characters.getAliveHumanoid(player) then
			return
		end
		ODMService.prepareTeleport(player)
		CombatService.refillBlades(player)
		character:PivotTo(destination)
		local root = Characters.getRoot(player)
		if root then
			root.AssemblyLinearVelocity = Vector3.zero
		end
		SquadService.teleport(player, destination)
	end)
end

local function reset()
	runId += 1
	for _, player in table.clone(participants) do
		removeParticipant(player)
	end
	phase = "Idle"
	current = nil
	kills = 0
	departAt = nil
	endsAt = nil
	TitanService.clear()
	broadcast()
end

local function finish(success: boolean, reason: string)
	local mission = current
	if phase ~= "Active" or not mission then
		return
	end
	phase = "Ended"
	endsAt = nil
	TitanService.stopWave()
	local result: MissionResult = {
		missionId = mission.id,
		success = success,
		reason = reason,
		kills = kills,
		target = mission.titanCount,
		duration = now() - startedAt,
		rewardCoins = if success then mission.rewardCoins else 0,
		rewardXp = if success then mission.rewardXp else math.floor(mission.rewardXp * kills / mission.titanCount),
	}
	-- TODO T016 : créditer les pièces et l'XP dans le profil (pas encore de sauvegarde, T006).
	for _, player in participants do
		missionEvent:FireClient(player, "Result", result)
	end
	broadcast()

	local id = runId
	task.delay(Config.MISSION_RESULT_TIME, function()
		if runId ~= id then
			return
		end
		for _, player in participants do
			travel(player, "Retour au QG", mission.name, QGService.getSpawnCFrame(), id)
		end
		task.delay(Config.MISSION_TRAVEL_FADE + 0.2, function()
			if runId == id then
				reset()
			end
		end)
	end)
end

local function watchDeath(player: Player)
	stopWatchingDeath(player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	deathConnections[player] = humanoid.Died:Connect(function()
		if phase ~= "Active" or not isParticipant(player) then
			return
		end
		removeParticipant(player)
		notice(player, "Tu es tombé. Retourne au tableau des missions pour rejoindre l'expédition.")
		if #participants == 0 then
			finish(false, "Toute l'expédition est tombée.")
		else
			broadcast()
		end
	end)
end

-- Envoie un joueur sur la carte de la mission en cours.
local function deploy(player: Player)
	local mission = current
	if not mission then
		return
	end
	local index = table.find(participants, player) or 1
	local side = if index % 2 == 0 then 1 else -1
	local offset = Vector3.new(side * math.ceil((index - 1) / 2) * ARRIVAL_SPACING, 0, 0)
	local destination = MapService.getMissionStart() * CFrame.new(offset)
	local difficulty = MissionData.DIFFICULTIES[mission.difficulty]
	travel(player, mission.name, `{mission.zone} · {difficulty.label}`, destination, runId)
	watchDeath(player)
end

local function launch()
	local mission = current
	if phase ~= "Briefing" or not mission then
		return
	end
	-- Les joueurs morts pendant le briefing ne partent pas.
	for _, player in table.clone(participants) do
		if not Characters.getAliveHumanoid(player) then
			removeParticipant(player)
		end
	end
	if #participants == 0 then
		reset()
		return
	end
	phase = "Active"
	kills = 0
	departAt = nil
	startedAt = now() + Config.MISSION_TRAVEL_FADE
	endsAt = startedAt + mission.timeLimit
	for _, player in participants do
		deploy(player)
	end
	local id = runId
	-- Les titans arrivent juste après les joueurs.
	task.delay(Config.MISSION_TRAVEL_FADE + 0.5, function()
		if runId == id and phase == "Active" then
			TitanService.startWave(mission.titanCount, mission.maxAlive, mission.titanStrength)
		end
	end)
	task.delay(Config.MISSION_TRAVEL_FADE + mission.timeLimit, function()
		if runId == id then
			finish(false, "Temps écoulé.")
		end
	end)
	broadcast()
end

local function startBriefing(player: Player, mission: MissionDefinition)
	runId += 1
	phase = "Briefing"
	current = mission
	kills = 0
	participants = { player }
	departAt = now() + Config.MISSION_BRIEFING_TIME
	endsAt = nil
	local id = runId
	task.delay(Config.MISSION_BRIEFING_TIME, function()
		if runId == id then
			launch()
		end
	end)
	broadcast()
end

local function onRequest(player: Player, action: unknown, missionId: unknown)
	if not RateLimit.allow(player, "MissionRequest", Config.MISSION_REQUEST_RATE_PER_SECOND, 3) then
		return
	end
	if action == "Sync" then
		missionEvent:FireClient(player, "Status", buildStatus())
		return
	end
	if action ~= "Start" and action ~= "Join" and action ~= "Leave" then
		return
	end
	local root = Characters.getRoot(player)
	if not root or not Characters.getAliveHumanoid(player) then
		return
	end

	if action == "Leave" then
		if phase == "Briefing" and isParticipant(player) then
			removeParticipant(player)
			if #participants == 0 then
				reset()
			else
				broadcast()
			end
		end
		return
	end

	-- Lancer ou rejoindre : seulement depuis le tableau du QG.
	if not QGService.isNearBoard(root.Position) then
		notice(player, "Approche-toi du tableau des missions.")
		return
	end

	if action == "Start" then
		local mission = MissionData.get(missionId)
		if not mission then
			return
		end
		if phase == "Idle" then
			startBriefing(player, mission)
			return
		end
		local active = current
		if not active or active.id ~= mission.id then
			notice(player, `Une expédition est déjà en cours : {if active then active.name else "?"}.`)
			return
		end
		-- Même mission que celle en cours : on la rejoint.
	end

	if isParticipant(player) then
		return
	end
	if phase == "Briefing" then
		table.insert(participants, player)
		broadcast()
	elseif phase == "Active" then
		table.insert(participants, player)
		deploy(player)
		broadcast()
	else
		notice(player, "Aucune expédition à rejoindre.")
	end
end

local function onTitanKilled()
	local mission = current
	if phase ~= "Active" or not mission then
		return
	end
	kills += 1
	if kills >= mission.titanCount then
		finish(true, "Tous les titans ont été abattus.")
	else
		broadcast()
	end
end

local function onPlayerRemoving(player: Player)
	if not isParticipant(player) then
		return
	end
	removeParticipant(player)
	if #participants > 0 then
		broadcast()
	elseif phase == "Active" then
		finish(false, "Toute l'expédition a quitté la mission.")
	else
		reset()
	end
end

function MissionService.Init(_self: any)
	missionEvent = Remotes.get("MissionEvent")
end

function MissionService.Start(_self: any)
	Remotes.get("MissionRequest").OnServerEvent:Connect(onRequest)
	TitanService.Killed:Connect(onTitanKilled)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

-- Lecture seule pour les autres services (ex. HUD serveur, économie T016).
function MissionService.getPhase(): MissionPhase
	return phase
end

return MissionService
