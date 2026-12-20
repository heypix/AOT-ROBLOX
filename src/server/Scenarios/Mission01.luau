--!strict
-- MISSION 01 — LE JOUR OÙ TOUT BASCULE (serveur).
-- Scénario en 7 phases, joué dans le secteur « Rempart » avec les systèmes existants :
-- ODM et lames (CombatService), titans (TitanService), escouade (SquadService + acteurs),
-- missions (MissionService : déploiement, récompenses, retour au QG).
--
-- 1. Intro       : cinématique (client), l'escouade se rassemble sur l'avenue.
-- 2. Patrouille  : on suit le capitaine de toit en toit jusqu'à la tour de guet (tutoriel discret).
-- 3. Alerte      : fusée rouge, cloches, explosion de la porte est, titans dans la brume.
-- 4. Chaos       : 5 civils, titans bloqueurs, convoi d'évacuation, Ines coincée (+ objectif secondaire).
-- 5. Boss        : titan anormal (points faibles, attaques annoncées, esquives).
-- 6. Retraite    : nouvelle vague, compte à rebours, effondrements, survivants (risque), herse.
-- 7. Fin         : cinématique sur le rempart, puis résultats (rang S à D).
-- En cas d'échec d'une phase (convoi détruit), on reprend au dernier point de contrôle.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local MissionData = require(ReplicatedStorage.Shared.Modules.MissionData)
local Data = require(ReplicatedStorage.Shared.Modules.Mission01Data)
local Services = script.Parent.Parent.Services
local Characters = require(script.Parent.Parent.Util.Characters)
local RateLimit = require(script.Parent.Parent.Util.RateLimit)
local CombatService = require(Services.CombatService)
local TitanService = require(Services.TitanService)
local Set = require(script.Parent.Mission01Set)
local Cast = require(script.Parent.Mission01Cast)
local Boss = require(script.Parent.Mission01Boss)

local V = Vector3.new
local ABORT = "__mission01_abort"

local Mission = {}

type Objective = {
	key: string,
	text: string,
	count: number?,
	total: number?,
	state: string, -- "active" | "done" | "failed"
	optional: boolean?,
}

-- État ------------------------------------------------------------------------------------
local ctx: any = nil
local token = 0
local scenarioEvent: RemoteEvent? = nil
local requestConn: RBXScriptConnection? = nil
local connections: { RBXScriptConnection } = {}
local phaseName = "Idle"
local objectives: { Objective } = {}
local objectivesTitle = ""
local musicState = "calm"
local checkpoint = CFrame.identity -- point de réapparition (monde)
local checkpointIndex = 0
local cinematicDone: { [Player]: boolean } = {}
local scale = Data.scale(1)
local rng = Random.new()
local phaseTitans: { Model } = {}
local phaseModels: { Instance } = {}
local healthConns: { [Player]: RBXScriptConnection } = {}
local lastHealth: { [Player]: number } = {}

local stats = {
	startedAt = 0,
	civiliansSaved = 0,
	civiliansLost = 0,
	civiliansTotal = 5,
	playerKills = 0,
	allKills = 0,
	slashes = 0,
	slashQuality = 0,
	damageTaken = 0,
	falls = 0,
	inesSaved = false,
	inesResolved = false,
	sideDone = false,
	sideText = "",
	survivorsSaved = 0,
	convoyHealth = 1,
	bossKilled = false,
	lateAtGate = 0,
}

-- Outils ----------------------------------------------------------------------------------

local function participants(): { Player }
	return if ctx then ctx.participants() else {}
end

local function live(my: number): boolean
	return ctx ~= nil and ctx.isRunning() and my == token
end

local function check(my: number)
	if not live(my) then
		error(ABORT, 0)
	end
end

local function sleep(t: number, my: number)
	local deadline = os.clock() + t
	repeat
		task.wait(math.min(0.1, math.max(0, deadline - os.clock())))
		check(my)
	until os.clock() >= deadline
end

-- Attend qu'une condition soit vraie (true) ou la fin du délai (false).
local function waitUntil(pred: () -> boolean, timeout: number, my: number): boolean
	local deadline = os.clock() + timeout
	while os.clock() < deadline do
		check(my)
		if pred() then
			return true
		end
		task.wait(0.2)
	end
	check(my)
	return pred()
end

local function cue(name: string, payload: any?)
	local remote = scenarioEvent
	if not remote then
		return
	end
	for _, player in participants() do
		remote:FireClient(player, name, payload)
	end
end

local function cueTo(player: Player, name: string, payload: any?)
	local remote = scenarioEvent
	if remote then
		remote:FireClient(player, name, payload)
	end
end

local function say(who: string, text: string, duration: number?)
	local cast = (Data.CAST :: any)[who]
	cue("Say", { who = who, name = if cast then cast.name else who, text = text, duration = duration or 3.5 })
	Cast.bubble(who, text)
end

local function sayLine(line: { any }, my: number?, gap: number?)
	say(line[1], line[2], line[3])
	if my then
		sleep((line[3] :: number) + (gap or 0.3), my)
	end
end

local function sayAll(lines: { { any } }, my: number)
	for _, line in lines do
		sayLine(line, my)
	end
end

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function setMusic(state: string)
	musicState = state
	cue("Music", { state = state })
end

local function sendObjectives()
	cue("Objectives", { title = objectivesTitle, list = objectives })
end

local function setObjectives(title: string, list: { Objective })
	objectivesTitle = title
	objectives = list
	sendObjectives()
end

local function objective(key: string): Objective?
	for _, o in objectives do
		if o.key == key then
			return o
		end
	end
	return nil
end

local function updateObjective(key: string, fields: { [string]: any })
	local o = objective(key)
	if o then
		for k, v in fields do
			(o :: any)[k] = v
		end
		sendObjectives()
	end
end

local function hint(text: string, duration: number?)
	cue("Hint", { text = text, duration = duration or 6 })
end

local function playerRoots(): { BasePart }
	local list = {}
	for _, player in participants() do
		local root = Characters.getRoot(player)
		if root and Characters.getAliveHumanoid(player) then
			table.insert(list, root)
		end
	end
	return list
end

local function anyPlayerNear(world: Vector3, radius: number, flat: boolean?): boolean
	for _, root in playerRoots() do
		local d = root.Position - world
		if flat then
			d = V(d.X, 0, d.Z)
		end
		if d.Magnitude <= radius then
			return true
		end
	end
	return false
end

local function setCheckpoint(localPos: Vector3, yaw: number?, text: string?)
	checkpointIndex += 1
	local world = Set.at(localPos)
	checkpoint = CFrame.new(world + V(0, 4, 0)) * CFrame.Angles(0, yaw or Data.START_YAW, 0)
	if text then
		cue("Checkpoint", { text = text })
	end
end

local function track(instance: Instance)
	table.insert(phaseModels, instance)
end

local function spawnTitan(localPos: Vector3, opts: { [string]: any }?): Model
	local o = opts or {}
	local model = TitanService.spawnAt(Set.at(localPos), scale.strength, o :: any)
	model:SetAttribute("Mission01", true)
	table.insert(phaseTitans, model)
	return model
end

local function clearPhaseEntities()
	for _, model in phaseTitans do
		if model.Parent then
			TitanService.remove(model)
		end
	end
	table.clear(phaseTitans)
	for _, instance in phaseModels do
		if instance.Parent then
			instance:Destroy()
		end
	end
	table.clear(phaseModels)
	for _, marker in (Workspace:FindFirstChild("ObjectifsExpedition") or Instance.new("Folder")):GetChildren() do
		marker:Destroy()
	end
end

local function marker(localPos: Vector3, caption: string, color: Color3?): Model
	local m = Set.marker(localPos, caption, color)
	track(m)
	return m
end

local function prompt(
	parent: Instance,
	action: string,
	objectText: string,
	hold: number,
	onTrigger: (Player) -> ()
): ProximityPrompt
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = objectText
	p.HoldDuration = hold
	p.MaxActivationDistance = 11
	p.RequiresLineOfSight = false
	p.KeyboardKeyCode = Config.MISSION_PROMPT_KEY
	p.GamepadKeyCode = Enum.KeyCode.ButtonX
	p.Parent = parent
	p.Triggered:Connect(function(player: Player)
		if not ctx or not ctx.isRunning() or not table.find(participants(), player) then
			return
		end
		local root = Characters.getRoot(player)
		local anchor = if parent:IsA("BasePart")
			then parent.Position
			elseif parent:IsA("Attachment") then parent.WorldPosition
			else nil
		if
			not root
			or not Characters.getAliveHumanoid(player)
			or (anchor and (root.Position - anchor).Magnitude > 16)
		then
			return
		end
		onTrigger(player)
	end)
	return p
end

-- Attend la fin d'une cinématique chez tous les joueurs (ou le délai max).
local function waitCinematic(maxTime: number, my: number)
	table.clear(cinematicDone)
	waitUntil(function()
		for _, player in participants() do
			if not cinematicDone[player] then
				return false
			end
		end
		return true
	end, maxTime, my)
end

local function rooftop(xz: Vector2): Vector3
	return Set.at(Set.groundAt(xz))
end

-- Suivi des dégâts subis -------------------------------------------------------------------
local function watchHealth(player: Player)
	local existing = healthConns[player]
	if existing then
		existing:Disconnect()
	end
	local humanoid = Characters.getAliveHumanoid(player)
	if not humanoid then
		return
	end
	lastHealth[player] = humanoid.Health
	healthConns[player] = humanoid.HealthChanged:Connect(function(health: number)
		local before = lastHealth[player] or health
		if health < before then
			stats.damageTaken += before - health
		end
		lastHealth[player] = health
	end)
end

-- PHASE 1 · INTRO --------------------------------------------------------------------------
local function phaseIntro(my: number)
	phaseName = "Intro"
	setMusic("calm")
	setCheckpoint(Data.START, Data.START_YAW)
	-- L'escouade en rang sur l'avenue, face à l'est.
	local start = Data.START
	Cast.place("captain", Set.cf(start + V(14, 0, 0), Data.START_YAW))
	Cast.place("sergeant", Set.cf(start + V(8, 0, -6), Data.START_YAW))
	Cast.place("ines", Set.cf(start + V(8, 0, 6), Data.START_YAW))
	-- Les joueurs sont déposés par MissionService (spawnFor) pendant le fondu.
	sleep(Config.MISSION_TRAVEL_FADE + 0.4, my)
	cue("Intro", {})
	-- Les répliques de l'intro sont jouées par le client (synchronisées avec la caméra).
	waitCinematic(Data.INTRO_MAX, my)
	cue("IntroEnd", {})
end

-- PHASE 2 · PATROUILLE ---------------------------------------------------------------------
local TUTORIAL = {
	"Q / E : lancer le grappin gauche / droit (maintenir pour rester accroché)",
	"Espace : propulsion au gaz · Maj gauche : esquive aérienne",
	"Le gaz se recharge aux caisses de ravitaillement",
	"Clic gauche près d'une nuque : frapper · R : changer de lames",
}

local function phasePatrol(my: number)
	phaseName = "Patrol"
	setObjectives("PATROUILLE DU REMPART", {
		{ key = "follow", text = "Suivre le capitaine Delcourt sur les toits", state = "active" },
		{ key = "tower", text = "Rejoindre la tour de guet", state = "active" },
	})
	hint(TUTORIAL[1], 7)
	-- Le guetteur attend sur le bastion.
	Cast.place("watch", CFrame.new(Set.at(Data.WATCHTOWER) + V(-3, 0, 6)) * CFrame.Angles(0, -math.pi / 2, 0))
	local points: { Vector3 } = {}
	for _, p in Data.PATROL do
		table.insert(points, rooftop(p.xz))
	end
	table.insert(points, Set.at(Data.WATCHTOWER))
	local labels = {}
	for _, p in Data.PATROL do
		table.insert(labels, p.label)
	end
	table.insert(labels, "Tour de guet")

	for i, point in points do
		check(my)
		-- Le capitaine part devant, l'escouade suit en décalé.
		task.spawn(Cast.flyTo, "captain", point + V(0, 0, 0), 70)
		task.delay(0.5, Cast.flyTo, "sergeant", point + V(-6, 0, 6), 70)
		task.delay(0.9, Cast.flyTo, "ines", point + V(-6, 0, -6), 70)
		local localPoint = Set.origin():PointToObjectSpace(point)
		local m = marker(localPoint, labels[i], Color3.fromRGB(247, 210, 140))
		local lines = (Data.LINES.patrol :: any)[i]
		if lines then
			task.spawn(function()
				for _, line in lines do
					if not live(my) then
						return
					end
					sayLine(line)
					task.wait(line[3] + 0.4)
				end
			end)
		end
		if TUTORIAL[i + 1] then
			task.delay(4, function()
				if live(my) then
					hint(TUTORIAL[i + 1], 7)
				end
			end)
		end
		-- Petit événement de rue entre deux toits (côté client : charrette de pommes, enfants, cloches).
		if i == 2 or i == 3 then
			cue("StreetEvent", { index = i, at = point })
			task.delay(6, function()
				if live(my) then
					local line = Data.LINES.patrolEvents[i - 1]
					sayLine(line)
				end
			end)
		end
		local reached = waitUntil(function()
			return anyPlayerNear(point, if i == #points then 30 else 45)
		end, 150, my)
		if not reached then
			-- Joueur perdu : le capitaine attend et l'indique.
			say("captain", "Par ici, soldat ! Suis le repère doré.", 3)
			waitUntil(function()
				return anyPlayerNear(point, 45)
			end, 120, my)
		end
		m:Destroy()
		if i < #points then
			setCheckpoint(Set.origin():PointToObjectSpace(point), Data.START_YAW)
		end
	end
	updateObjective("follow", { state = "done" })
	updateObjective("tower", { state = "done" })
end

-- PHASE 3 · ALERTE -------------------------------------------------------------------------
local mistTitans: { Model } = {}

local function phaseAlert(my: number)
	phaseName = "Alert"
	-- Les titans attendent dans la brume, immobiles.
	table.clear(mistTitans)
	local count = math.max(3, math.floor(4 * scale.titans + 0.5))
	for i = 1, count do
		local z = -60 + (i - 1) * (120 / math.max(1, count - 1))
		local t = spawnTitan(V(620 + rng:NextNumber(0, 60), 0, z), {
			detectRange = 1,
			holdPosition = true,
			yaw = -math.pi / 2,
			height = rng:NextNumber(14, 24),
		})
		table.insert(mistTitans, t)
	end
	setCheckpoint(Data.PATROL[4].xz and Set.groundAt(Data.PATROL[4].xz) or Data.START, Data.START_YAW)
	local gate = Set.at(V(Data.EAST_WALL_X, 0, 0))
	local watch = Cast.get("watch")
	local captain = Cast.get("captain")
	cue("Alert", {
		gate = gate,
		watch = if watch then watch.model else nil,
		captain = if captain then captain.model else nil,
		flare = Set.at(Data.WATCHTOWER) + V(0, 10, 0),
	})
	setMusic("none")
	-- Le client joue la séquence (silence, oiseaux, grondement, fusée, cloches, explosion, gros plans).
	-- Le serveur fait arriver les événements réels aux mêmes instants.
	sleep(2.2, my)
	cue("Shake", { intensity = 0.4, duration = 1.5 })
	sleep(1.6, my)
	sayLine(Data.LINES.alert[1])
	sleep(1.6, my)
	cue("Flare", { from = Set.at(Data.WATCHTOWER) + V(0, 4, 0) })
	sleep(1.6, my)
	cue("Sfx", { name = "bell" })
	sleep(1.4, my)
	-- Explosion de la porte est.
	Set.blowOuterGate()
	cue("Explosion", { at = gate + V(0, 20, 0) })
	cue("Shake", { intensity = 1.6, duration = 2.2 })
	for _ = 1, 3 do
		Set.smokeColumn(V(Data.EAST_WALL_X - rng:NextNumber(10, 40), 0, rng:NextNumber(-30, 30)))
	end
	sleep(1.8, my)
	-- Les titans sortent de la brume et entrent dans le quartier.
	for i, t in mistTitans do
		local record = TitanService.getRecord(t)
		if record then
			record.holdPosition = false
			record.detectRange = 160
			record.speedMul = 1.1
			TitanService.setWander(t, Set.at(V(380 - i * 25, 0, rng:NextNumber(-60, 60))))
		end
	end
	sleep(2, my)
	sayLine(Data.LINES.alert[2])
	sleep(2.5, my)
	cue("Banner", { top = "OBJECTIF MIS À JOUR", main = "ÉVACUEZ LE QUARTIER EST" })
	waitCinematic(Data.ALERT_MAX - 13, my)
end

-- PHASE 4 · CHAOS --------------------------------------------------------------------------
local convoyModel: Model? = nil
local convoyIndex = 0
local convoyMoving = false
local blockers: { Model } = {}
local barricadeModel: Model? = nil

local function convoyHumanoid(): Humanoid?
	local c = convoyModel
	return if c then c:FindFirstChildOfClass("Humanoid") else nil
end

local function buildConvoy()
	local health = 650 * scale.titans
	local c = Set.buildConvoy(Data.CONVOY_START, health)
	c:SetAttribute("BaitPriority", 0.9)
	CollectionService:AddTag(c, "TitanBait")
	convoyModel = c
	convoyIndex = 0
	convoyMoving = false
	track(c)
	local h = c:FindFirstChildOfClass("Humanoid") :: Humanoid
	local lastShout = 0
	h.HealthChanged:Connect(function(health: number)
		stats.convoyHealth = math.clamp(health / h.MaxHealth, 0, 1)
		cue("Convoy", { ratio = stats.convoyHealth })
		if os.clock() - lastShout > 8 and health > 0 then
			lastShout = os.clock()
			say("captain", pick(Data.LINES.convoyHit), 2.5)
		end
	end)
end

-- Avance le convoi sur l'avenue (déplacement réel, ancré).
local function convoyStep(dt: number)
	local c = convoyModel
	if not c or not c.Parent or not convoyMoving or not c.PrimaryPart then
		return
	end
	local h = convoyHumanoid()
	if not h or h.Health <= 0 then
		return
	end
	local nextIndex = convoyIndex + 1
	local goalLocal = Data.CONVOY_PATH[nextIndex]
	if not goalLocal then
		convoyMoving = false
		return
	end
	-- Il s'arrête si un titan lui barre la route (juste devant).
	local pos = c:GetPivot().Position
	local goal = Set.at(goalLocal) + V(0, pos.Y - Set.origin().Y, 0)
	local to = V(goal.X - pos.X, 0, goal.Z - pos.Z)
	for _, model in TitanService.listAlive() do
		local nape = TitanService.getNape(model)
		if nape then
			local d = V(nape.Position.X - pos.X, 0, nape.Position.Z - pos.Z)
			if d.Magnitude < 26 and to.Magnitude > 0.1 and d.Unit:Dot(to.Unit) > 0.5 then
				return
			end
		end
	end
	local speed = 10
	if to.Magnitude <= speed * dt then
		convoyIndex = nextIndex
		c:PivotTo(CFrame.lookAt(goal, goal + (if to.Magnitude > 0.1 then to.Unit else V(-1, 0, 0))))
		return
	end
	local step = to.Unit * speed * dt
	c:PivotTo(CFrame.lookAt(pos + step, pos + step + to.Unit))
end

local function spawnCivilians(my: number)
	stats.civiliansSaved = 0
	stats.civiliansLost = 0
	local total = stats.civiliansTotal
	local zone = Data.CIVILIAN_ZONE
	local names =
		{ "Mère et son fils", "Vieux forgeron", "Marchande de pommes", "Apprenti boulanger", "Fillette perdue" }
	for i = 1, total do
		local angle = (i / total) * math.pi * 2 + rng:NextNumber(-0.3, 0.3)
		local guess = zone.center + V(math.cos(angle) * zone.radius * 0.7, 0, math.sin(angle) * zone.radius * 0.6)
		local spot = Set.findOpenGround(guess, 40, 3)
		local civ = Cast.spawnCivilian(Set.cf(spot, rng:NextNumber(0, 6.28)), {
			name = names[i],
			child = i == 5,
			health = 40,
			priority = 1.6, -- moins attirant qu'un soldat, mais un titan proche le prendra
		})
		if not civ then
			continue
		end
		track(civ)
		civ:SetAttribute("Mission01Rescue", true)
		local root = civ.PrimaryPart :: BasePart
		local m = marker(spot, "CIVIL EN DANGER", Color3.fromRGB(255, 120, 100))
		local resolved = false
		local escorted = false
		local humanoid = civ:FindFirstChildOfClass("Humanoid") :: Humanoid
		local function lost()
			if resolved then
				return
			end
			resolved = true
			m:Destroy()
			stats.civiliansLost += 1
			updateObjective("civilians", { count = stats.civiliansSaved, lost = stats.civiliansLost })
			say("sergeant", pick(Data.LINES.civilianLost), 2.5)
			cue("Sfx", { name = "hit" })
		end
		humanoid.HealthChanged:Connect(function(health: number)
			if health <= 0 then
				lost()
			end
		end)
		-- Appel à l'aide.
		task.spawn(function()
			local wave = 0
			while live(my) and not resolved and not escorted do
				wave += 1
				if wave % 4 == 1 then
					civ:SetAttribute("BotSay", "À l'aide !")
				end
				-- Danger : un titan approche.
				local near = TitanService.findNearest(root.Position, 60)
				if near then
					cue("Danger", { at = root.Position })
				end
				task.wait(2.5)
			end
		end)
		prompt(root, "Évacuer", names[i], 0.6, function(player: Player)
			if resolved or escorted then
				return
			end
			escorted = true
			m:Destroy()
			say("captain", pick(Data.LINES.civilianSaved), 2.5)
			task.spawn(function()
				-- Le civil court rejoindre le convoi (ou la porte ouest si le convoi est loin).
				local arrived = false
				local tries = 0
				while live(my) and civ.Parent and humanoid.Health > 0 and not arrived and tries < 6 do
					tries += 1
					local c = convoyModel
					local goal = if c and c.Parent then c:GetPivot().Position + V(0, 0, 10) else Set.at(V(-300, 0, 0))
					arrived = Cast.runTo(civ, goal, 14, 25)
				end
				if live(my) and civ.Parent and humanoid.Health > 0 then
					resolved = true
					stats.civiliansSaved += 1
					updateObjective("civilians", { count = stats.civiliansSaved })
					cueTo(player, "Toast", { text = "Civil évacué", color = "good" })
					CollectionService:RemoveTag(civ, "TitanBait")
					task.delay(1, function()
						if civ.Parent then
							civ:Destroy()
						end
					end)
				end
			end)
		end)
	end
end

local function spawnInes(my: number)
	stats.inesResolved = false
	stats.inesSaved = false
	local spot = Set.findOpenGround(Data.INES_SPOT, 30, 6)
	local cart = Set.buildCart(spot + V(2, 0, 0), 0.4, true)
	track(cart)
	Cast.setAvailable("ines", true)
	Cast.place("ines", Set.cf(spot, 0))
	Cast.setDowned("ines", true)
	local ines = Cast.get("ines")
	if not ines then
		stats.inesResolved = true
		return
	end
	local m = marker(spot, "INES EST COINCÉE", Color3.fromRGB(120, 170, 255))
	-- Un titan s'approche lentement d'elle.
	local stalker = spawnTitan(spot + V(110, 0, 40), { height = 17, speed = 0.45, detectRange = 70 })
	TitanService.setWander(stalker, Set.at(spot))
	task.delay(2, function()
		if live(my) then
			sayLine(Data.LINES.inesTrapped)
		end
	end)
	local deadline = os.clock() + Data.INES_TIME_LIMIT
	cue("Timer", { key = "ines", label = "Ines", endsAt = Workspace:GetServerTimeNow() + Data.INES_TIME_LIMIT })
	local p: ProximityPrompt? = nil
	p = prompt(ines.root, "Soulever la charrette", "Soldate Ines", 2.2, function(_player: Player)
		if stats.inesResolved then
			return
		end
		stats.inesResolved = true
		stats.inesSaved = true
		if p then
			p:Destroy()
		end
		m:Destroy()
		cue("Timer", { key = "ines" })
		Cast.setDowned("ines", false)
		Cast.setAvailable("ines", true)
		updateObjective("ines", { state = "done" })
		sayLine(Data.LINES.inesFreed)
		cart:Destroy()
	end)
	task.spawn(function()
		while live(my) and not stats.inesResolved do
			local stalkerNear = TitanService.isAlive(stalker)
				and (TitanService.getRecord(stalker).position - ines.root.Position).Magnitude < 14
			if os.clock() > deadline or stalkerNear then
				stats.inesResolved = true
				stats.inesSaved = false
				if p then
					p:Destroy()
				end
				m:Destroy()
				cue("Timer", { key = "ines" })
				Cast.setDowned("ines", false)
				Cast.setAvailable("ines", false)
				-- Elle est évacuée blessée : indisponible pour la suite.
				Cast.place("ines", Set.cf(V(-560, 0, 40), 0))
				Cast.setDowned("ines", true)
				updateObjective("ines", { state = "failed" })
				sayLine(Data.LINES.inesLost)
				break
			end
			task.wait(0.5)
		end
	end)
end

local function spawnSideObjective(my: number)
	local def = Data.SIDE_OBJECTIVES[rng:NextInteger(1, #Data.SIDE_OBJECTIVES)]
	stats.sideText = def.text
	local spot = Set.findOpenGround(def.spots[rng:NextInteger(1, #def.spots)], 25, 3)
	local holder = Set.model("Objectif secondaire")
	track(holder)
	local base = Set.cf(spot)
	local anchor: Part
	if def.id == "bell" then
		Set.part(
			holder,
			"Potence",
			base * CFrame.new(0, 6, 0),
			V(1, 12, 1),
			Color3.fromRGB(70, 46, 30),
			Enum.Material.Wood
		)
		Set.part(
			holder,
			"Traverse",
			base * CFrame.new(1.5, 11.5, 0),
			V(4, 0.8, 0.8),
			Color3.fromRGB(70, 46, 30),
			Enum.Material.Wood
		)
		anchor = Set.part(
			holder,
			"Cloche",
			base * CFrame.new(3, 9.8, 0),
			V(2.4, 2.6, 2.4),
			Color3.fromRGB(181, 140, 70),
			Enum.Material.Metal
		)
	elseif def.id == "registers" then
		Set.part(
			holder,
			"Table",
			base * CFrame.new(0, 2, 0),
			V(5, 0.4, 3),
			Color3.fromRGB(110, 72, 44),
			Enum.Material.WoodPlanks
		)
		anchor = Set.part(
			holder,
			"Registres",
			base * CFrame.new(0, 2.7, 0),
			V(2.2, 1, 1.6),
			Color3.fromRGB(120, 40, 40),
			Enum.Material.Fabric
		)
	else
		anchor = Set.part(
			holder,
			"Bonbonnes",
			base * CFrame.new(0, 1.8, 0),
			V(4, 3.6, 3),
			Color3.fromRGB(58, 60, 64),
			Enum.Material.Metal
		)
	end
	local m = marker(spot, "OBJECTIF SECONDAIRE", Color3.fromRGB(160, 220, 160))
	local p: ProximityPrompt? = nil
	p = prompt(anchor, def.prompt, def.text, 1.5, function(player: Player)
		if stats.sideDone then
			return
		end
		stats.sideDone = true
		if p then
			p:Destroy()
		end
		m:Destroy()
		updateObjective("side", { state = "done" })
		cueTo(player, "Toast", { text = "Objectif secondaire accompli", color = "good" })
		if def.id == "bell" then
			cue("Sfx", { name = "bell", at = anchor.Position })
		end
	end)
	return def
end

local function decorateChaos()
	-- Incendies, charrettes renversées, fumée, soldats blessés, barricade de la grand-rue.
	for _ = 1, 9 do
		local spot = Set.findOpenGround(V(rng:NextNumber(150, 470), 0, rng:NextNumber(-150, 150)), 30, 3)
		track(Set.fire(spot + V(0, 1, 0), rng:NextNumber(6, 12)))
	end
	for _ = 1, 4 do
		Set.smokeColumn(V(rng:NextNumber(200, 470), rng:NextNumber(30, 50), rng:NextNumber(-200, 200)))
	end
	for _ = 1, 5 do
		local spot = Set.findOpenGround(V(rng:NextNumber(120, 450), 0, rng:NextNumber(-120, 120)), 30, 4)
		track(Set.buildCart(spot, rng:NextNumber(0, 6.28), true))
	end
	local lines =
		{ "Aidez-moi... mes câbles sont coupés...", "Ils sont trop nombreux...", "Laissez-moi, sauvez les civils !" }
	for i = 1, 3 do
		local spot = Set.findOpenGround(V(rng:NextNumber(120, 400), 0, rng:NextNumber(-90, 90)), 30, 3)
		local w = Cast.woundedSoldier(Set.cf(spot, rng:NextNumber(0, 6.28)), lines[i])
		if w then
			track(w)
		end
	end
	local barricade = Set.buildBarricade(Data.BOSS_BARRICADE, math.rad(90), "Barricade de la grand-rue")
	barricadeModel = barricade
	track(barricade)
	-- Ravitaillement près du point de départ du convoi.
	track(Set.supply(Data.CONVOY_START + V(-10, 0, -18)))
end

local function phaseChaos(my: number)
	phaseName = "Chaos"
	setMusic("combat")
	setCheckpoint(Data.CONVOY_START + V(-20, 0, 0), Data.START_YAW, "Point de contrôle · Quartier Est")
	decorateChaos()
	buildConvoy()
	setObjectives("ÉVACUEZ LE QUARTIER EST", {
		{ key = "civilians", text = "Sauver les civils", count = 0, total = stats.civiliansTotal, state = "active" },
		{
			key = "blockers",
			text = "Abattre les titans qui bloquent la grand-rue",
			count = 0,
			total = #Data.BLOCKERS,
			state = "active",
		},
		{ key = "convoy", text = "Protéger le convoi d'évacuation", state = "active" },
		{ key = "ines", text = "Secourir Ines", state = "active" },
		{ key = "side", text = "", state = "active", optional = true },
	})
	local def = spawnSideObjective(my)
	updateObjective("side", { text = def.text })
	spawnCivilians(my)
	spawnInes(my)
	-- Les bloqueurs tiennent la grand-rue.
	table.clear(blockers)
	for _, pos in Data.BLOCKERS do
		local b = spawnTitan(
			pos,
			{ holdPosition = true, detectRange = 45, height = rng:NextNumber(16, 22), name = "Titan (bloqueur)" }
		)
		table.insert(blockers, b)
	end
	-- Titans errants dans le quartier.
	local roaming = math.floor(3 * scale.titans + 0.5)
	for i = 1, roaming do
		local t = spawnTitan(
			V(470 - rng:NextNumber(0, 60), 0, rng:NextNumber(-140, 140)),
			{ detectRange = 140, height = rng:NextNumber(13, 24) }
		)
		TitanService.setWander(t, Set.at(V(rng:NextNumber(150, 350), 0, rng:NextNumber(-120, 120))))
		local _ = i
	end
	-- Foule qui fuit vers l'ouest (ambiance réelle, que les titans poursuivent).
	Cast.fleeingCrowd(8, V(380, 0, 0), V(-300, 0, 0), 60)
	sayAll(Data.LINES.chaosStart, my)
	hint("Approche-toi d'un civil et maintiens F pour l'évacuer vers le convoi", 7)
	task.delay(10, function()
		if live(my) then
			hint("Clic molette : ordonner à ton escouade de se placer · 2 : attaquer", 6)
		end
	end)

	local started = os.clock()
	local blockersDone = false
	local lastCrowd = os.clock()
	local lastHelp = os.clock()
	local done = false
	while not done do
		sleep(0.5, my)
		-- Bloqueurs.
		local alive = 0
		for _, b in blockers do
			if TitanService.isAlive(b) then
				alive += 1
			end
		end
		updateObjective("blockers", { count = #blockers - alive })
		if alive == 0 and not blockersDone then
			blockersDone = true
			updateObjective("blockers", { state = "done" })
			sayLine(Data.LINES.blockersDone)
			convoyMoving = true
		end
		-- Le convoi détruit : échec de la phase.
		local h = convoyHumanoid()
		if not h or h.Health <= 0 then
			updateObjective("convoy", { state = "failed" })
			return false
		end
		-- Renforts des acteurs : le capitaine et le sergent frappent les titans proches du convoi.
		if os.clock() - lastHelp > 9 then
			lastHelp = os.clock()
			local c = convoyModel
			if c then
				local target = TitanService.findNearest(c:GetPivot().Position, 120)
				if target then
					Cast.engage(if rng:NextNumber() < 0.5 then "captain" else "sergeant", target)
				end
			end
			if stats.inesSaved then
				local p = playerRoots()[1]
				local t = p and TitanService.findNearest(p.Position, 90)
				if t then
					Cast.engage("ines", t)
				end
			end
		end
		if os.clock() - lastCrowd > 35 then
			lastCrowd = os.clock()
			Cast.fleeingCrowd(5, V(rng:NextNumber(250, 420), 0, rng:NextNumber(-100, 100)), V(-300, 0, 0), 40)
		end
		-- Fin de la phase : convoi hors de danger + civils et Ines résolus (ou délai max).
		local civiliansDone = stats.civiliansSaved + stats.civiliansLost >= stats.civiliansTotal
		local convoySafe = convoyIndex >= Data.CONVOY_SAFE_INDEX
		if civiliansDone then
			updateObjective("civilians", { state = if stats.civiliansSaved > 0 then "done" else "failed" })
		end
		if convoySafe then
			updateObjective("convoy", { state = "done" })
		end
		done = (convoySafe and civiliansDone and stats.inesResolved) or os.clock() - started > Data.CHAOS_MAX_TIME
	end
	-- Les civils non secourus à la fin sont perdus.
	if stats.civiliansSaved + stats.civiliansLost < stats.civiliansTotal then
		stats.civiliansLost = stats.civiliansTotal - stats.civiliansSaved
	end
	sayLine(Data.LINES.chaosCalm, my)
	return true
end

-- PHASE 5 · BOSS ---------------------------------------------------------------------------
local function phaseBoss(my: number)
	phaseName = "Boss"
	setCheckpoint(V(40, 0, 20), Data.START_YAW, "Point de contrôle · Grand-rue")
	-- Le convoi continue vers la porte intérieure pendant le combat.
	convoyMoving = true
	local players = math.max(1, #participants())
	local tendonsCut = 0
	local boss = Boss.spawn(Data.BOSS_SPAWN, scale.strength, scale.boss, convoyModel, {
		telegraph = function(kind: string, position: Vector3)
			cue("Telegraph", { kind = kind, at = position })
		end,
		dodge = function()
			say("captain", pick(Data.LINES.bossDodge), 2)
		end,
		stagger = function()
			cue("BossBar", { armored = false, staggered = true })
			sayLine(Data.LINES.bossStagger)
		end,
		recovered = function()
			tendonsCut = 0
			cue("BossBar", { armored = true, staggered = false, tendons = 0 })
		end,
		hitPlayer = function(player: Player, damage: number, push: Vector3)
			local humanoid = Characters.getAliveHumanoid(player)
			if humanoid then
				humanoid:TakeDamage(damage * scale.strength / math.sqrt(players))
				cueTo(player, "Knock", { push = push })
				cue("Shake", { intensity = 0.8, duration = 0.5 })
			end
		end,
		hitConvoy = function(damage: number)
			local h = convoyHumanoid()
			if h then
				h:TakeDamage(damage)
			end
		end,
		tendonCut = function(_index: number)
			tendonsCut += 1
			cue("BossBar", { tendons = tendonsCut })
			cue("Sfx", { name = "hit" })
		end,
	})
	table.insert(phaseTitans, boss)
	cue("BossIntro", { boss = boss, barricade = Set.at(Data.BOSS_BARRICADE) })
	setMusic("boss")
	sayLine(Data.LINES.bossIntro[1])
	Boss.rushTo(Data.BOSS_BARRICADE)
	-- La barricade vole en éclats quand il l'atteint.
	waitUntil(function()
		local p = Boss.getPosition()
		return p ~= nil
			and (V(p.X, 0, p.Z) - V(Set.at(Data.BOSS_BARRICADE).X, 0, Set.at(Data.BOSS_BARRICADE).Z)).Magnitude < 22
	end, 14, my)
	local barricade = barricadeModel
	if barricade and barricade.Parent then
		Set.shatter(barricade, V(-60, 30, 0), 20)
	end
	cue("Shake", { intensity = 1.2, duration = 1 })
	cue("Sfx", { name = "wood" })
	-- Le sergent s'interpose et se fait projeter.
	sayLine(Data.LINES.bossIntro[2])
	local p = Boss.getPosition()
	if p then
		Cast.flyTo("sergeant", p + V(-8, 18, 0), 110)
		cue("Telegraph", { kind = "Swat", at = p })
		sleep(0.4, my)
		Cast.knockOut("sergeant", V(-90, 60, rng:NextNumber(-30, 30)))
		cue("Shake", { intensity = 1, duration = 0.6 })
	end
	waitCinematic(Data.BOSS_INTRO_MAX - 6, my)
	sleep(1, my)
	sayLine(Data.LINES.bossThrow)
	Boss.unleash()
	local record = TitanService.getRecord(boss)
	cue("BossBar", {
		visible = true,
		name = "TITAN ANORMAL",
		ratio = 1,
		armored = true,
		tendons = 0,
	})
	setObjectives("LE TITAN ANORMAL", {
		{ key = "tendons", text = "Trancher les tendons de ses chevilles (points rouges)", state = "active" },
		{ key = "nape", text = "Frapper sa nuque quand il est à genoux", state = "active" },
		{ key = "convoy", text = "Protéger le convoi", state = "active" },
	})
	hint("Ses chevilles brillent en rouge : tranche-les pour le mettre à genoux", 7)
	local lastRatio = 1
	local lastHelp = os.clock()
	local started = os.clock()
	while not Boss.isDead() do
		sleep(0.25, my)
		local maxH = boss:GetAttribute("NapeMaxHealth")
		local h = boss:GetAttribute("NapeHealth")
		if typeof(maxH) == "number" and typeof(h) == "number" and maxH > 0 then
			local ratio = h / maxH
			if math.abs(ratio - lastRatio) > 0.005 then
				lastRatio = ratio
				cue("BossBar", { ratio = ratio })
			end
		end
		if tendonsCut >= 2 then
			updateObjective("tendons", { state = "done" })
		end
		-- Le capitaine harcèle le boss de temps en temps (sans pouvoir le tuer seul).
		if os.clock() - lastHelp > 14 and record then
			lastHelp = os.clock()
			local nape = TitanService.getNape(boss)
			if
				nape
				and boss:GetAttribute("NapeHealth") :: number
					> (boss:GetAttribute("NapeMaxHealth") :: number) * 0.25
			then
				Cast.engage("captain", boss)
			end
		end
		local ch = convoyHumanoid()
		if ch and ch.Health <= 0 then
			updateObjective("convoy", { state = "failed" })
		end
		if os.clock() - started > 600 then
			break -- sécurité
		end
	end
	stats.bossKilled = Boss.isDead()
	updateObjective("nape", { state = "done" })
	local pos = Boss.getPosition() or Set.at(V(0, 0, 0))
	cue("BossBar", { visible = false })
	cue("BossDown", { at = pos + V(0, 12, 0) })
	setMusic("none")
	-- Chute spectaculaire : vapeur.
	local steam = Set.part(
		Workspace:FindFirstChild("Mission01_Decor") or Workspace,
		"Vapeur",
		CFrame.new(pos + V(0, 6, 0)),
		V(10, 4, 10),
		Color3.new(1, 1, 1),
		nil,
		false
	)
	steam.Transparency = 1
	steam.CanQuery = false
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = "rbxasset://textures/particles/smoke_main.dds"
	emitter.Color = ColorSequence.new(Color3.fromRGB(240, 240, 240))
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 8), NumberSequenceKeypoint.new(1, 30) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(3, 5)
	emitter.Rate = 30
	emitter.Speed = NumberRange.new(10, 20)
	emitter.Parent = steam
	task.delay(9, function()
		emitter.Enabled = false
	end)
	sleep(2.2, my)
	sayLine(Data.LINES.bossDead, my)
	-- Bram se relève, sonné : il couvrira la retraite depuis les toits.
	Cast.setAvailable("sergeant", true)
	Cast.place("sergeant", Set.cf(Set.findOpenGround(V(-60, 0, 0), 30, 3), Data.START_YAW))
end

-- PHASE 6 · RETRAITE -----------------------------------------------------------------------
local function phaseRetreat(my: number)
	phaseName = "Retreat"
	setCheckpoint(V(0, 0, 0), Data.START_YAW + math.pi, "Point de contrôle · Retraite")
	setMusic("tension")
	sayAll(Data.LINES.retreat, my)
	setMusic("retreat")
	local endsAt = Workspace:GetServerTimeNow() + Data.RETREAT_TIME
	cue("Countdown", { endsAt = endsAt, label = "FERMETURE DE LA PORTE INTÉRIEURE" })
	setObjectives("RETRAITE !", {
		{ key = "gate", text = "Atteindre la porte intérieure", state = "active" },
		{
			key = "survivors",
			text = "Sortir les survivants de la maison en feu (risqué)",
			state = "active",
			optional = true,
		},
	})
	local gateLocal = V(Data.WEST_WALL_X - 30, 0, 0)
	marker(gateLocal, "PORTE INTÉRIEURE", Color3.fromRGB(247, 195, 103))
	-- Le convoi rejoint la cour de la garnison.
	local c = convoyModel
	if c and c.Parent then
		c:PivotTo(Set.cf(V(-640, 3, 30), math.pi / 2))
		convoyMoving = false
	end
	-- Nouvelle vague par la brèche.
	local count = math.floor(7 * scale.titans + 0.5)
	for i = 1, count do
		task.delay(i * 2.2, function()
			if not live(my) then
				return
			end
			local t = spawnTitan(V(Data.EAST_WALL_X + 40 + rng:NextNumber(0, 60), 0, rng:NextNumber(-30, 30)), {
				detectRange = 200,
				speed = 1.25,
				height = rng:NextNumber(14, 26),
			})
			TitanService.setWander(t, Set.at(V(-420, 0, rng:NextNumber(-40, 40))))
		end)
	end
	-- Les acteurs couvrent depuis les toits le long de l'avenue.
	for i, key in { "captain", "sergeant", "ines", "watch" } do
		local actor = Cast.get(key)
		if actor and actor.available then
			Cast.setAvailable(key, true)
			task.spawn(Cast.flyTo, key, rooftop(Vector2.new(-120 - i * 70, (if i % 2 == 0 then 1 else -1) * 45)), 80)
		end
	end
	-- Maison en feu (survivants).
	local houseSpot = Set.findOpenGround(Data.LAST_SURVIVORS, 60, 12)
	local house = Set.buildBurningHouse(houseSpot, 0)
	track(house)
	local hm = marker(houseSpot, "SURVIVANTS", Color3.fromRGB(255, 160, 90))
	task.delay(8, function()
		if live(my) then
			sayLine(Data.LINES.survivors)
		end
	end)
	local door = Set.part(
		house,
		"Porte",
		Set.cf(houseSpot + V(0, 4, -8)),
		V(5, 8, 1),
		Color3.fromRGB(70, 46, 30),
		Enum.Material.Wood
	)
	local survivorsTaken = false
	local pr: ProximityPrompt? = nil
	pr = prompt(door, "Sortir les survivants", "Maison en feu", 2.5, function(_player: Player)
		if survivorsTaken then
			return
		end
		survivorsTaken = true
		if pr then
			pr:Destroy()
		end
		hm:Destroy()
		sayLine(Data.LINES.survivorsSaved)
		for i = 1, 3 do
			local civ = Cast.spawnCivilian(
				Set.cf(houseSpot + V(i * 2 - 4, 0, -12), 0),
				{ name = "Survivant", child = i == 3, priority = 1.2, health = 40 }
			)
			if civ then
				track(civ)
				task.spawn(function()
					if Cast.runTo(civ, Set.at(V(-600, 0, rng:NextNumber(-20, 20))), 16, 120) then
						stats.survivorsSaved += 1
						updateObjective("survivors", { state = "done" })
					end
				end)
			end
		end
	end)
	-- Effondrements le long de l'avenue.
	local scaffolds = {}
	for _, pos in Data.COLLAPSES do
		local spot = Set.findOpenGround(pos + V(0, 0, if pos.Z > 0 then 14 else -14), 10, 5)
		local s = Set.buildScaffold(spot, rng:NextNumber(-0.3, 0.3))
		track(s)
		table.insert(scaffolds, { model = s, at = spot, fallen = false })
	end
	-- Boucle : effondrements au passage du joueur, joueurs à l'abri, fin du compte à rebours.
	local function safe(root: BasePart): boolean
		return Set.origin():PointToObjectSpace(root.Position).X < Data.WEST_WALL_X - 6
	end
	while Workspace:GetServerTimeNow() < endsAt do
		sleep(0.3, my)
		for _, s in scaffolds do
			if not s.fallen and anyPlayerNear(Set.at(s.at), 70, true) then
				s.fallen = true
				local push = V(0, 0, if s.at.Z > 0 then -50 else 50)
				Set.shatter(s.model, push, 18)
				Set.explosionFx(s.at + V(0, 15, 0), 10)
				cue("Shake", { intensity = 0.9, duration = 0.8 })
				cue("Sfx", { name = "wood", at = Set.at(s.at) })
			end
		end
		local roots = playerRoots()
		local allSafe = #roots > 0
		for _, root in roots do
			if not safe(root) then
				allSafe = false
			end
		end
		if allSafe then
			if survivorsTaken then
				-- On laisse quelques secondes aux survivants qui courent encore.
				waitUntil(function()
					return stats.survivorsSaved >= 3
				end, math.min(15, endsAt - Workspace:GetServerTimeNow()), my)
			end
			break
		end
	end
	-- Fermeture de la herse.
	updateObjective("gate", { state = "done" })
	cue("Countdown", {})
	cue("GateClose", { gate = Set.at(V(Data.WEST_WALL_X, 0, 0)) })
	sayLine(Data.LINES.gateClosing)
	sleep(0.6, my)
	Set.dropPortcullis()
	cue("Sfx", { name = "horn" })
	-- Ceux restés dehors sont ramenés de justesse (comptés en retard).
	for _, player in participants() do
		local root = Characters.getRoot(player)
		if root and not safe(root) then
			stats.lateAtGate += 1
			ctx.moveTo(player, Set.cf(V(-560, 3, 0), math.pi / 2))
		end
	end
	sleep(3, my)
end

-- PHASE 7 · FIN ----------------------------------------------------------------------------
local function computeReport(): { [string]: any }
	local duration = os.clock() - stats.startedAt
	local players = math.max(1, #participants())
	local soldiers = 2 + (if stats.inesSaved then 1 else 0) + 1 -- capitaine, guetteur, Bram (blessé mais vivant), Ines
	local civiliansScore = 30 * stats.civiliansSaved / stats.civiliansTotal
	local soldiersScore = 12 * soldiers / 4
	local expectedKills = 6 * scale.titans
	local killsScore = 14 * math.clamp(stats.playerKills / expectedKills, 0, 1)
	local timeScore = 10 * math.clamp((18 * 60 - duration) / (8 * 60), 0, 1)
	local damageScore = 10 * math.clamp(1 - stats.damageTaken / (350 * players), 0, 1)
	local precision = if stats.slashes > 0 then stats.slashQuality / stats.slashes else 0
	local precisionScore = 10 * math.clamp(precision, 0, 1)
	local bonus = (if stats.sideDone then 5 else 0)
		+ math.min(stats.survivorsSaved, 3) * 2
		+ (if stats.bossKilled then 5 else 0)
	local malus = stats.falls * 3 + stats.lateAtGate * 4
	local score = math.clamp(
		civiliansScore + soldiersScore + killsScore + timeScore + damageScore + precisionScore + bonus - malus,
		0,
		100
	)
	local rank = Data.rank(score)
	local mission = MissionData.get(Data.MISSION_ID)
	local mul = (Data.RANK_REWARD :: any)[rank] or 1
	local baseCoins = if mission then mission.rewardCoins else 400
	local baseXp = if mission then mission.rewardXp else 250
	local precisionBonus = math.floor(precision * 100)
	local nextMission = MissionData.MISSIONS[2]
	return {
		rank = rank,
		score = math.floor(score + 0.5),
		kills = stats.playerKills,
		allKills = stats.allKills,
		civiliansSaved = stats.civiliansSaved,
		civiliansTotal = stats.civiliansTotal,
		soldiersAlive = soldiers,
		soldiersTotal = 4,
		inesSaved = stats.inesSaved,
		duration = duration,
		damageTaken = math.floor(stats.damageTaken),
		precision = precisionBonus,
		sideDone = stats.sideDone,
		sideText = stats.sideText,
		survivorsSaved = stats.survivorsSaved,
		falls = stats.falls,
		rewardCoins = math.floor(baseCoins * mul + precisionBonus),
		rewardXp = math.floor(baseXp * mul + precisionBonus * 0.5),
		unlock = if nextMission then nextMission.id else "mission02",
		nextName = if nextMission then nextMission.name else nil,
		resultTime = Data.RESULT_TIME,
	}
end

local function phaseEnding(my: number)
	phaseName = "Ending"
	setObjectives("", {})
	setMusic("sad")
	-- Tout le monde sur le chemin de ronde de la muraille ouest, face au quartier en feu.
	for _ = 1, 6 do
		Set.smokeColumn(V(rng:NextNumber(100, 450), rng:NextNumber(20, 50), rng:NextNumber(-250, 250)))
	end
	local top = Set.groundAt(Vector2.new(Data.WEST_WALL_X, -70))
	local spot = V(Data.WEST_WALL_X, top.Y, -70)
	-- base : -Z regarde l'est (le quartier), +X longe la muraille (+Z du monde).
	local base = Set.cf(spot, -math.pi / 2)
	for i, player in participants() do
		ctx.moveTo(player, base * CFrame.new(i * 4, 4, 0))
	end
	local offsets = { captain = -5, sergeant = -10, ines = -15, watch = -20 }
	for key, x in offsets do
		Cast.setDowned(key, false)
		Cast.place(key, base * CFrame.new(x, 0, 0))
	end
	sleep(1, my)
	cue("Ending", { spot = Set.at(spot), captain = (Cast.get("captain") or {} :: any).model })
	waitCinematic(Data.ENDING_MAX, my)
	local report = computeReport()
	ctx.finish(true, "Le quartier Est est tombé, mais ses habitants sont vivants grâce à vous.", report)
end

-- Déroulé -------------------------------------------------------------------------------------
local PHASES = { phaseIntro, phasePatrol, phaseAlert, phaseChaos, phaseBoss, phaseRetreat, phaseEnding }
local currentPhase = 1

local function runFrom(index: number)
	token += 1
	local my = token
	task.spawn(function()
		local i = index
		while i <= #PHASES do
			currentPhase = i
			local ok, result = pcall(PHASES[i], my)
			if not ok then
				if result ~= ABORT then
					warn(`[Mission01] phase {i} : {result}`)
				end
				return
			end
			if result == false then
				-- Échec de la phase : on reprend au point de contrôle.
				if not live(my) then
					return
				end
				cue("Fade", { title = "LE CONVOI EST TOMBÉ", subtitle = "Reprise au dernier point de contrôle" })
				say("captain", Data.LINES.failed[2], 3)
				task.wait(2.5)
				clearPhaseEntities()
				TitanService.clear()
				for _, player in participants() do
					ctx.moveTo(player, Mission.spawnFor(player))
				end
				runFrom(i)
				return
			end
			i += 1
		end
	end)
end

-- Interface MissionService -----------------------------------------------------------------
function Mission.begin(context: any)
	ctx = context
	stats.startedAt = os.clock()
	stats.civiliansSaved = 0
	stats.civiliansLost = 0
	stats.playerKills = 0
	stats.allKills = 0
	stats.slashes = 0
	stats.slashQuality = 0
	stats.damageTaken = 0
	stats.falls = 0
	stats.inesSaved = false
	stats.inesResolved = false
	stats.sideDone = false
	stats.survivorsSaved = 0
	stats.bossKilled = false
	stats.lateAtGate = 0
	scale = Data.scale(#context.participants())
	if not Set.setup() then
		error("secteur Rempart introuvable")
	end
	scenarioEvent = Remotes.get("ScenarioEvent")
	-- Décor permanent de la mission.
	-- Chaque élément est protégé : un décor raté ne doit pas empêcher la mission de démarrer.
	local function safely(label: string, fn: () -> ())
		local ok, err = pcall(fn)
		if not ok then
			warn(`[Mission01] décor « {label} » : {err}`)
		end
	end
	-- La carte : le district de Hautepierre (portes déjà percées), sinon le quartier d'origine ouvert.
	local districtReady = false
	if Data.DISTRICT.enabled then
		safely("district de Hautepierre", function()
			districtReady = Set.useDistrict(Data.DISTRICT.wallHeight)
		end)
	end
	if not districtReady then
		safely("porte est (ouverture)", function()
			Set.openWall(V(Data.EAST_WALL_X, 0, 0), Data.GATE_WIDTH, Data.GATE_HEIGHT, 30)
		end)
		safely("porte ouest (ouverture)", function()
			Set.openWall(V(Data.WEST_WALL_X, 0, 0), Data.GATE_WIDTH, Data.GATE_HEIGHT, 30)
		end)
	end
	safely("porte est", function()
		Set.buildGate("Outer", V(Data.EAST_WALL_X, 0, 0), -math.pi / 2)
	end)
	safely("porte intérieure", function()
		Set.buildGate("Inner", V(Data.WEST_WALL_X, 0, 0), math.pi / 2)
	end)
	safely("plaine", Set.buildPlain)
	safely("cour de la garnison", function()
		Set.buildGarrison()
	end)
	safely("ravitaillement", function()
		Set.supply(Data.START + V(0, 0, -16))
		Set.supply(Set.groundAt(Vector2.new(Data.WATCHTOWER.X - 8, Data.WATCHTOWER.Z + 10)))
	end)
	for key, info in Data.CAST do
		safely("acteur " .. key, function()
			Cast.spawnActor(key, info.name, info.color, Set.cf(Data.START, Data.START_YAW))
		end)
	end
	-- Remotes et signaux.
	local request = Remotes.get("ScenarioRequest")
	requestConn = request.OnServerEvent:Connect(function(player: Player, action: unknown, _name: unknown)
		if not RateLimit.allow(player, "ScenarioRequest", 4, 6) then
			return
		end
		if not table.find(participants(), player) then
			return
		end
		if action == "CinematicDone" or action == "Skip" then
			cinematicDone[player] = true
		end
	end)
	table.insert(
		connections,
		CombatService.SlashLanded:Connect(
			function(player: Player, _titan: Model, damage: number, killed: boolean, _weak: boolean)
				if not table.find(participants(), player) then
					return
				end
				stats.slashes += 1
				stats.slashQuality += math.clamp(damage / Config.SLASH_MAX_DAMAGE, 0, 1)
				if killed then
					stats.playerKills += 1
				end
			end
		)
	)
	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			convoyStep(dt)
			Boss.step(dt)
		end)
	)
	for _, player in context.participants() do
		cueTo(player, "Init", { origin = Set.origin(), data = true })
	end
	setCheckpoint(Data.START, Data.START_YAW)
	local DevFlags = require(script.Parent.Parent.Util.DevFlags)
	runFrom(math.clamp(DevFlags.MISSION01_START_PHASE, 1, #PHASES))
end

function Mission.spawnFor(player: Player): CFrame
	local list = participants()
	local i = table.find(list, player) or 1
	local side = if i % 2 == 0 then 1 else -1
	return checkpoint * CFrame.new(0, 0, side * math.ceil((i - 1) / 2) * 7)
end

function Mission.onJoined(player: Player)
	watchHealth(player)
	cueTo(player, "Init", { origin = Set.origin(), data = true })
	cueTo(player, "Sync", {
		phase = phaseName,
		music = musicState,
		objectives = { title = objectivesTitle, list = objectives },
	})
	if phaseName == "Intro" then
		cueTo(player, "Intro", {})
	end
	-- La difficulté s'adapte au nombre de joueurs.
	scale = Data.scale(#participants())
end

function Mission.onDied(player: Player)
	stats.falls += 1
	cueTo(player, "Fade", { title = "TU ES TOMBÉ", subtitle = "Retour au dernier point de contrôle" })
	player.CharacterAdded:Once(function()
		task.wait(1.5)
		if ctx then
			watchHealth(player)
		end
	end)
end

function Mission.onTitanKilled(_model: Model)
	stats.allKills += 1
end

function Mission.stop()
	token += 1
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	if requestConn then
		requestConn:Disconnect()
		requestConn = nil
	end
	for _, c in healthConns do
		c:Disconnect()
	end
	table.clear(healthConns)
	if scenarioEvent then
		cue("Stop", {})
	end
	Boss.cleanup()
	clearPhaseEntities()
	Cast.cleanup()
	Set.cleanup()
	convoyModel = nil
	convoyMoving = false
	phaseName = "Idle"
	objectives = {}
	ctx = nil
	scenarioEvent = nil
	local _ = currentPhase
end

return Mission
