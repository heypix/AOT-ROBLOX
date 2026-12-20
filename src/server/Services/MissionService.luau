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

-- Missions scénarisées (claude, mission 01) : un module par scénario, chargé à la demande.
-- Interface : begin(ctx), spawnFor(player) -> CFrame, onJoined(player), onDied(player),
-- onTitanKilled(model), stop().
type Scenario = {
	begin: (ctx: any) -> (),
	spawnFor: (player: Player) -> CFrame,
	onJoined: (player: Player) -> (),
	onDied: (player: Player) -> (),
	onTitanKilled: (model: Model) -> (),
	stop: () -> (),
}
local SCENARIOS: { [string]: ModuleScript? } = {
	Mission01 = script.Parent.Parent:FindFirstChild("Scenarios")
		and script.Parent.Parent.Scenarios:FindFirstChild("Mission01") :: ModuleScript?,
}
local scenario: Scenario? = nil
local respawnConnections: { [Player]: RBXScriptConnection } = {}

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
local secured = 0
local objectives: Model? = nil
local function clearPosts()
	if objectives then
		objectives:Destroy()
		objectives = nil
	end
end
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
		secured = secured,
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
		player:SetAttribute("InExpedition", false)
	end
	stopWatchingDeath(player)
	local respawn = respawnConnections[player]
	if respawn then
		respawn:Disconnect()
		respawnConnections[player] = nil
	end
end

-- Fondu au noir chez le client, puis téléportation (serveur) au milieu du fondu.
local function moveTo(player: Player, destination: CFrame)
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
		root.AssemblyAngularVelocity = Vector3.zero
	end
	SquadService.teleport(player, destination)
end

local function travel(player: Player, title: string, subtitle: string, destination: CFrame, id: number)
	local leavingPhase = phase
	local traveler = player.Character
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(destination.Position, 2)
		end)
	end)
	local scripted = current ~= nil and (current :: MissionDefinition).scenario ~= nil and leavingPhase == "Active"
	missionEvent:FireClient(player, "Travel", {
		title = title,
		subtitle = subtitle,
		landing = if leavingPhase == "Active" and not scripted then destination.Position else nil,
		scenario = if scripted then (current :: MissionDefinition).scenario else nil,
	})
	task.delay(Config.MISSION_TRAVEL_FADE, function()
		if
			runId ~= id
			or phase ~= leavingPhase
			or player.Parent ~= Players
			or not isParticipant(player)
			or traveler ~= player.Character
		then
			return
		end
		moveTo(player, destination)
	end)
end

local function stopScenario()
	local running = scenario
	scenario = nil
	if running then
		local ok, err = pcall(running.stop)
		if not ok then
			warn(`[MissionService] arrêt du scénario : {err}`)
		end
	end
end

local function reset()
	runId += 1
	stopScenario()
	for _, player in table.clone(participants) do
		removeParticipant(player)
	end
	phase = "Idle"
	current = nil
	kills = 0
	secured = 0
	clearPosts()
	departAt = nil
	endsAt = nil
	TitanService.clear()
	broadcast()
end

local function finish(success: boolean, reason: string, report: { [string]: any }?)
	local mission = current
	if phase ~= "Active" or not mission then
		return
	end
	phase = "Ended"
	endsAt = nil
	if not report then
		stopScenario()
	end
	TitanService.clear()
	clearPosts()
	local result: MissionResult = {
		missionId = mission.id,
		success = success,
		reason = reason,
		kills = kills,
		secured = secured,
		target = mission.titanCount,
		duration = now() - startedAt,
		rewardCoins = if success then mission.rewardCoins else 0,
		rewardXp = if success
			then mission.rewardXp
			else math.floor(mission.rewardXp * 0.5 * (kills + secured) / (mission.titanCount + mission.taskCount)),
	}
	-- Scénario : le module calcule le rang et les récompenses (bonus de précision, civils, etc.).
	if report then
		result.scenario = mission.scenario
		result.report = report
		if typeof(report.rewardCoins) == "number" then
			result.rewardCoins = math.max(0, math.floor(report.rewardCoins))
		end
		if typeof(report.rewardXp) == "number" then
			result.rewardXp = math.max(0, math.floor(report.rewardXp))
		end
		if typeof(report.kills) == "number" then
			result.kills = report.kills
			result.target = report.kills
		end
	end
	for _, player in participants do
		stopWatchingDeath(player)
		player:SetAttribute("MissionCoins", (player:GetAttribute("MissionCoins") or 0) + result.rewardCoins)
		player:SetAttribute("MissionXP", (player:GetAttribute("MissionXP") or 0) + result.rewardXp)
		if success then
			player:SetAttribute("MissionWins", (player:GetAttribute("MissionWins") or 0) + 1)
			if report and typeof(report.unlock) == "string" then
				player:SetAttribute("Unlocked_" .. report.unlock, true)
			end
		end
		missionEvent:FireClient(player, "Result", result)
	end
	broadcast()

	local id = runId
	local resultTime = if report and typeof(report.resultTime) == "number"
		then report.resultTime
		else Config.MISSION_RESULT_TIME
	task.delay(resultTime, function()
		if runId ~= id then
			return
		end
		stopScenario()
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

local function checkGoals()
	local mission = current
	if not mission or phase ~= "Active" then
		return
	end
	if mission.scenario then
		-- Le scénario décide seul de la fin de mission.
		broadcast()
		return
	end
	if endsAt and now() >= endsAt then
		finish(false, "Temps écoulé.")
	elseif kills >= mission.titanCount and secured >= mission.taskCount then
		finish(true, "Secteur sécurisé. Tous les objectifs sont remplis.")
	else
		broadcast()
	end
end

local function createPosts(mission: MissionDefinition)
	local run = runId
	local sites = Instance.new("Model")
	sites.Name = "ObjectifsExpedition"
	sites.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	objectives = sites
	local aid = mission.taskKind == "Aid"
	local cargo = mission.taskKind == "Cargo"
	local caption = if aid then "BLESSÉ" elseif cargo then "CARGAISON" else "BALISE"
	local action = if aid then "Soigner" elseif cargo then "Récupérer" else "Allumer"
	local gold = Color3.fromRGB(247, 195, 103)
	local oak = Color3.fromRGB(121, 76, 45)
	local metal = Color3.fromRGB(54, 58, 56)
	-- Le fanion de repli reste au point de déploiement.
	do
		local rally = MapService.getMissionStart() * CFrame.new(18, -4, -8)
		local function makeFlagPart(
			name: string,
			offset: CFrame,
			size: Vector3,
			color: Color3,
			material: Enum.Material
		): Part
			local p = Instance.new("Part")
			p.Name = name
			p.CFrame = rally * offset
			p.Size = size
			p.Anchored = true
			p.Color = color
			p.Material = material
			p.CanCollide = false
			p.Parent = sites
			return p
		end
		local pole =
			makeFlagPart("Mât de repli", CFrame.new(0, 6, 0), Vector3.new(0.45, 12, 0.45), oak, Enum.Material.Wood)
		makeFlagPart(
			"Étendard",
			CFrame.new(-2.6, 9, 0),
			Vector3.new(5.2, 4.4, 0.15),
			Color3.fromRGB(29, 74, 60),
			Enum.Material.Fabric
		)
		for _, sign in { -1, 1 } do
			makeFlagPart(
				"Chevron",
				CFrame.new(-2.6 + 0.7 * sign, 9, 0) * CFrame.Angles(0, 0, 0.62 * sign),
				Vector3.new(1.86, 0.34, 0.23),
				gold,
				Enum.Material.Metal
			)
		end
		makeFlagPart("Pommeau", CFrame.new(0, 12, 0), Vector3.new(0.75, 0.75, 0.75), gold, Enum.Material.Metal).Shape =
			Enum.PartType.Ball
		local marker = Instance.new("BillboardGui")
		marker.Name = "Repli"
		marker.Size = UDim2.fromOffset(114, 24)
		marker.StudsOffsetWorldSpace = Vector3.new(0, 8, 0)
		marker.MaxDistance = 960
		marker.AlwaysOnTop = true
		marker.Parent = pole
		local label = Instance.new("TextLabel")
		label.BackgroundColor3 = Color3.fromRGB(22, 54, 46)
		label.BackgroundTransparency = 0.22
		label.Size = UDim2.fromScale(1, 1)
		label.Font = Enum.Font.GothamMedium
		label.TextColor3 = Color3.fromRGB(224, 238, 226)
		label.Text = "REPLI   ·   QG"
		label.TextSize = 13
		label.Parent = marker
		local handle = Instance.new("Attachment")
		handle.Position = Vector3.new(0, -3, 0)
		handle.Parent = pole
		local exit = Instance.new("ProximityPrompt")
		exit.ActionText = "Abandonner et rentrer"
		exit.ObjectText = "Repli sans récompense"
		exit.MaxActivationDistance = 8
		exit.RequiresLineOfSight = false
		exit.HoldDuration = 1.8
		exit.KeyboardKeyCode = Config.MISSION_PROMPT_KEY
		exit.GamepadKeyCode = Enum.KeyCode.ButtonX
		exit.Parent = handle
		exit.Triggered:Connect(function(player: Player)
			if phase ~= "Active" or runId ~= run or not isParticipant(player) then
				return
			end
			local root = Characters.getRoot(player)
			if
				not root
				or not Characters.getAliveHumanoid(player)
				or (root.Position - handle.WorldPosition).Magnitude > 10
			then
				return
			end
			removeParticipant(player)
			moveTo(player, QGService.getSpawnCFrame())
			if #participants == 0 then
				reset()
			else
				broadcast()
			end
			notice(player, "Retour à Trost. Aucune récompense de mission.")
		end)
	end
	for i = 1, mission.taskCount do
		local base = MapService.getPost(i)
		local model = Instance.new("Model")
		model.Name = caption .. " " .. i
		model.Parent = sites
		local function part(name: string, offset: CFrame, size: Vector3, color: Color3, mat: Enum.Material): Part
			local p = Instance.new("Part")
			p.Name = name
			p.Anchored = true
			p.CanCollide = false
			p.Size = size
			p.Color = color
			p.CFrame = base * offset
			p.Material = mat
			p.Parent = model
			return p
		end
		local V = Vector3.new
		local F = CFrame.new
		local anchor: Part
		if aid then
			part("Brancard", F(0, 0.42, 0), V(3, 0.45, 6), Color3.fromRGB(205, 186, 141), Enum.Material.Fabric)
			for _, sign in { -1, 1 } do
				part("Poignée", F(sign * 1.52, 0.41, 0), V(0.18, 0.22, 7), oak, Enum.Material.Wood)
				part("Botte", F(0.46 * sign, 1, 2.38), V(0.76, 0.87, 1.05), metal, Enum.Material.SmoothPlastic)
				part(
					"Bras",
					F(1.05 * sign, 1, 0),
					V(0.48, 0.68, 2.1),
					Color3.fromRGB(134, 88, 54),
					Enum.Material.Fabric
				)
			end
			part(
				"Visage",
				F(0, 1.1, -1.98),
				V(1.18, 1.13, 1.12),
				Color3.fromRGB(207, 155, 115),
				Enum.Material.SmoothPlastic
			)
			part("Cheveux", F(0, 1.16, -2.46), V(1.27, 1.16, 0.45), metal, Enum.Material.SmoothPlastic)
			anchor =
				part("Couverture", F(0, 1, 0.43), V(1.85, 1.05, 3.8), Color3.fromRGB(44, 81, 66), Enum.Material.Fabric)
			part("Secours", F(0, 1.55, 0), V(1.25, 0.04, 0.36), gold, Enum.Material.Neon)
			part("Secours", F(0, 1.55, 0), V(0.36, 0.05, 1.25), gold, Enum.Material.Neon)
		elseif cargo then
			anchor = part("Caisse", F(0, 1.5, 0), V(4.5, 3, 3.5), oak, Enum.Material.WoodPlanks)
			for _, sign in { -1, 1 } do
				part("Cerclage", F(sign * 1.7, 1.5, 0), V(0.32, 3.13, 3.6), metal, Enum.Material.Metal)
				part(
					"Marque",
					F(0, 1.5, sign * 1.77) * CFrame.Angles(0, 0, 0.785),
					V(1.35, 1.35, 0.1),
					gold,
					Enum.Material.Metal
				)
			end
		else
			part("Socle", F(0, 0.25, 0), V(3, 0.5, 3), metal, Enum.Material.Metal)
			part("Mât", F(0, 1.8, 0), V(0.65, 3, 0.65), oak, Enum.Material.Wood)
			anchor =
				part("Lanterne", F(0, 3.85, 0), V(1.42, 1.65, 1.42), Color3.fromRGB(116, 84, 54), Enum.Material.Glass)
			for _, y in { 3, 4.7 } do
				part("Cadre", F(0, y, 0), V(1.85, 0.22, 1.85), metal, Enum.Material.Metal)
			end
		end
		local marker = Instance.new("BillboardGui")
		marker.Name = "Repère"
		marker.Size = UDim2.fromOffset(128, 28)
		marker.StudsOffsetWorldSpace = V(0, 12 - anchor.Position.Y + base.Position.Y, 0)
		marker.MaxDistance = 1100
		marker.AlwaysOnTop = true
		marker.Parent = anchor
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = Color3.fromRGB(26, 35, 32)
		label.BackgroundTransparency = 0.15
		label.TextColor3 = gold
		label.TextSize = 14
		label.Font = Enum.Font.GothamBold
		label.Text = string.format("%02d   %s", i, caption)
		label.Parent = marker
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = action
		prompt.ObjectText = caption .. " " .. i
		prompt.KeyboardKeyCode = Config.MISSION_PROMPT_KEY
		prompt.GamepadKeyCode = Enum.KeyCode.ButtonX
		prompt.HoldDuration = 0.75
		prompt.RequiresLineOfSight = false
		prompt.MaxActivationDistance = 10
		prompt.Parent = anchor
		local done = false
		prompt.Triggered:Connect(function(player: Player)
			if done or phase ~= "Active" or runId ~= run or not isParticipant(player) then
				return
			end
			local root = Characters.getRoot(player)
			if
				not root
				or not Characters.getAliveHumanoid(player)
				or (root.Position - anchor.Position).Magnitude > 12
			then
				return
			end
			done = true
			prompt.Enabled = false
			marker.Enabled = false
			if aid or cargo then
				model:Destroy()
			else
				anchor.Material = Enum.Material.Neon
				anchor.Color = gold
				local light = Instance.new("PointLight")
				light.Color = gold
				light.Range = 25
				light.Brightness = 3
				light.Parent = anchor
				local fire = Instance.new("Fire")
				fire.Size = 6
				fire.Heat = 8
				fire.Parent = anchor
			end
			secured += 1
			checkGoals()
		end)
	end
	sites.Parent = Workspace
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
		local running = scenario
		if running then
			-- Mission scénarisée : on réapparaît au dernier point de contrôle (le scénario compte la chute).
			pcall(running.onDied, player)
			local id = runId
			local respawn = respawnConnections[player]
			if respawn then
				respawn:Disconnect()
			end
			respawnConnections[player] = player.CharacterAdded:Connect(function(character: Model)
				local connection = respawnConnections[player]
				if connection then
					connection:Disconnect()
					respawnConnections[player] = nil
				end
				character:WaitForChild("HumanoidRootPart", 10)
				task.wait(0.4)
				if runId ~= id or phase ~= "Active" or scenario ~= running or not isParticipant(player) then
					return
				end
				moveTo(player, running.spawnFor(player))
				watchDeath(player)
			end)
			return
		end
		if #participants == 1 then
			finish(false, "Toute l'expédition est tombée.")
			return
		end
		removeParticipant(player)
		notice(player, "Tu es tombé. Reviens au tableau pour rejoindre ton groupe.")
		broadcast()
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
	local slot = (index - 1) % 5
	local offset = Vector3.new(side * math.ceil(slot / 2) * ARRIVAL_SPACING, 0, math.floor((index - 1) / 5) * 7)
	local destination = MapService.getMissionStart() * CFrame.new(offset)
	local running = scenario
	if running then
		destination = running.spawnFor(player)
	end
	local difficulty = MissionData.DIFFICULTIES[mission.difficulty]
	travel(player, mission.name, `{mission.zone} · {difficulty.label}`, destination, runId)
	watchDeath(player)
	if running then
		task.delay(Config.MISSION_TRAVEL_FADE + 0.1, function()
			if scenario == running and isParticipant(player) then
				pcall(running.onJoined, player)
			end
		end)
	end
end

-- Lance le module de scénario d'une mission (renvoie false s'il est introuvable ou en erreur).
local function startScenario(mission: MissionDefinition): boolean
	local name = mission.scenario
	local moduleScript = name and SCENARIOS[name]
	if not moduleScript then
		warn(`[MissionService] scénario {name} introuvable dans ServerScriptService.Server.Scenarios`)
		for _, player in participants do
			notice(
				player,
				"Mission scénarisée introuvable (dossier Scenarios absent). Mission classique lancée à la place."
			)
		end
		return false
	end
	local ok, module = pcall(require, moduleScript)
	if not ok then
		warn(`[MissionService] scénario {name} : {module}`)
		for _, player in participants do
			notice(player, `Mission scénarisée indisponible ({module}). Mission classique lancée à la place.`)
		end
		return false
	end
	local running = module :: Scenario
	print(`[MissionService] mission scénarisée « {mission.name} » ({name}) : démarrage`)
	local id = runId
	scenario = running
	local ctx = {
		missionId = mission.id,
		isRunning = function(): boolean
			return runId == id and phase == "Active" and scenario == running
		end,
		participants = function(): { Player }
			return table.clone(participants)
		end,
		finish = function(success: boolean, reason: string, report: { [string]: any })
			if runId == id then
				finish(success, reason, report)
			end
		end,
		moveTo = function(player: Player, destination: CFrame)
			if runId == id and isParticipant(player) then
				moveTo(player, destination)
			end
		end,
		notice = notice,
		getKills = function(): number
			return kills
		end,
	}
	local started, err = pcall(running.begin, ctx)
	if not started then
		warn(`[MissionService] démarrage du scénario {name} : {err}`)
		for _, player in participants do
			notice(player, `Mission scénarisée indisponible ({err}). Mission classique lancée à la place.`)
		end
		scenario = nil
		pcall(running.stop)
		return false
	end
	return true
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
	if mission.scenario and startScenario(mission) then
		startedAt = now() + Config.MISSION_TRAVEL_FADE
		endsAt = nil
		for _, player in participants do
			deploy(player)
		end
		local id = runId
		task.delay(Config.MISSION_TRAVEL_FADE + mission.timeLimit, function()
			if runId == id then
				finish(false, "Temps écoulé.")
			end
		end)
		broadcast()
		return
	end
	createPosts(mission)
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
	if not MapService.selectSector(mission.sector) then
		notice(player, "Secteur indisponible. Choisis une autre sortie.")
		return
	end
	runId += 1
	player:SetAttribute("InExpedition", true)
	secured = 0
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
		player:SetAttribute("InExpedition", true)
		table.insert(participants, player)
		broadcast()
	elseif phase == "Active" then
		player:SetAttribute("InExpedition", true)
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
	checkGoals()
end

local function onTitanKilledModel(model: Model)
	local running = scenario
	if running and phase == "Active" then
		local ok, err = pcall(running.onTitanKilled, model)
		if not ok then
			warn(`[MissionService] scénario (titan abattu) : {err}`)
		end
	end
	onTitanKilled()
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
	TitanService.Killed:Connect(onTitanKilledModel)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	-- Tests dans Studio uniquement (voir Util/DevFlags).
	local DevFlags = require(script.Parent.Parent.Util.DevFlags)
	local sink = DevFlags.LOG_SINK
	if sink then
		local HttpService = game:GetService("HttpService")
		local LogService = game:GetService("LogService")
		local buffer: { string } = {}
		local batch = 0
		LogService.MessageOut:Connect(function(message: string, kind: Enum.MessageType)
			table.insert(buffer, `[{kind.Name}] {message}`)
		end)
		task.spawn(function()
			while true do
				task.wait(2)
				if #buffer > 0 then
					batch += 1
					local body = table.concat(buffer, "\n")
					table.clear(buffer)
					pcall(HttpService.PostAsync, HttpService, `{sink}/log{batch}`, body)
				end
			end
		end)
	end
	if DevFlags.MISSION01_AUTOSTART then
		local function autostart(player: Player)
			local character = player.Character or player.CharacterAdded:Wait()
			character:WaitForChild("HumanoidRootPart", 10)
			task.wait(5)
			local mission = MissionData.get("rempart_patrouille")
			if phase == "Idle" and mission and player.Parent then
				startBriefing(player, mission)
			end
		end
		Players.PlayerAdded:Connect(autostart)
		for _, player in Players:GetPlayers() do
			task.spawn(autostart, player)
		end
	end
end

-- Lecture seule pour les autres services (ex. HUD serveur, économie T016).
function MissionService.getPhase(): MissionPhase
	return phase
end

return MissionService
