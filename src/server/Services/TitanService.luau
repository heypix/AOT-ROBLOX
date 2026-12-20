--!strict
-- T004 : titans de base. Modèles faits de parts (pas d'asset), déplacés par le serveur.
-- Ils marchent vers la cible la plus proche (joueur ou membre d'escouade) et l'attrapent.
-- Seul un coup à la nuque (part "Nape") les tue.
-- T028 : plus d'apparition automatique. MissionService lance une vague (startWave) et écoute Killed.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local MapService = require(script.Parent.MapService)

type TitanState = "Walk" | "Windup" | "Recover" | "Dead"

type Titan = {
	model: Model,
	nape: BasePart,
	limbs: { [string]: BasePart },
	stride: number,
	grabArm: BasePart,
	armColor: Color3,
	healthBar: Frame,
	height: number,
	position: Vector3, -- position des pieds
	yaw: number,
	state: TitanState,
	stateTime: number,
	target: BasePart?,
	retargetIn: number,
	napeHealth: number,
	napeMaxHealth: number,
	walkPhase: number,
	strength: number, -- multiplicateur de la mission (vie de la nuque, dégâts)
	-- Mission scénarisée (claude, mission 01) : tout est optionnel, les vagues normales n'y touchent pas.
	speedMul: number,
	detectRange: number,
	wanderTo: Vector3?, -- point vers lequel marcher quand aucune cible n'est en vue
	holdPosition: boolean, -- « bloqueur » : ne quitte pas sa place, attrape ce qui passe
	external: boolean, -- piloté par un autre module (boss) : pas d'IA ici, seulement le rendu
	napeArmor: number, -- multiplicateur des dégâts reçus à la nuque (1 = normal)
	tilt: number, -- inclinaison avant (rendu), pour les poses du boss
	reach: number?, -- forcer l'allonge du bras droit (rendu), nil = selon l'état
}

type Wave = {
	remaining: number, -- titans encore à faire apparaître
	maxAlive: number,
	strength: number,
}

local BASE_HEIGHT = 20
local SKIN_TONES = {
	Color3.fromRGB(234, 192, 160),
	Color3.fromRGB(205, 160, 125),
	Color3.fromRGB(160, 115, 85),
	Color3.fromRGB(225, 175, 150),
}

-- Gabarit d'un titan de 20 studs : nom, taille, position (relative aux pieds).
local BODY: { { name: string, size: Vector3, offset: Vector3 } } = {
	{ name = "LeftLeg", size = Vector3.new(2.2, 9, 2.2), offset = Vector3.new(-1.4, 4.5, 0) },
	{ name = "RightLeg", size = Vector3.new(2.2, 9, 2.2), offset = Vector3.new(1.4, 4.5, 0) },
	{ name = "Torso", size = Vector3.new(6, 7, 3.5), offset = Vector3.new(0, 12.5, 0) },
	{ name = "LeftArm", size = Vector3.new(1.8, 8, 1.8), offset = Vector3.new(-4, 12, 0) },
	{ name = "RightArm", size = Vector3.new(1.8, 8, 1.8), offset = Vector3.new(4, 12, 0) },
	{ name = "Head", size = Vector3.new(4, 4, 4), offset = Vector3.new(0, 18, 0) },
}
local NAPE_SIZE = Vector3.new(2.2, 1.8, 0.8)
local NAPE_OFFSET = Vector3.new(0, 16.4, 1.9) -- derrière la nuque (+Z = dos)

local TitanService = {}

local TAG_BAIT = "TitanBait" -- modèle avec Humanoid + PrimaryPart que les titans poursuivent
local TAG_NO_TARGET = "NoTitanTarget" -- attribut : ignoré par les titans (acteurs de cinématique)

local titans: { [Model]: Titan } = {}
local titanFolder: Folder
local rng = Random.new()
local aliveCount = 0
local wave: Wave? = nil

-- Signal (model) : un titan vient de mourir. Écouté par MissionService.
local killedEvent = Instance.new("BindableEvent")
TitanService.Killed = killedEvent.Event
-- Signal (titanModel, victimModel) : une prise a touché sa cible.
local grabbedEvent = Instance.new("BindableEvent")
TitanService.Grabbed = grabbedEvent.Event
-- Signal (titanModel, weakPoint, damage) : un point faible (hors nuque) a été touché.
local weakHitEvent = Instance.new("BindableEvent")
TitanService.WeakPointHit = weakHitEvent.Event

local function makeBodyPart(name: string, size: Vector3, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = true -- on peut s'y accrocher
	part.Parent = parent
	return part
end

local function makeHealthBar(head: BasePart, height: number): Frame
	local gui = Instance.new("BillboardGui")
	gui.Name = "NapeBar"
	gui.Size = UDim2.fromOffset(120, 10)
	gui.StudsOffsetWorldSpace = Vector3.new(0, height * 0.18, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 300
	local back = Instance.new("Frame")
	back.Size = UDim2.fromScale(1, 1)
	back.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	back.BorderSizePixel = 0
	back.Parent = gui
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Color3.fromRGB(200, 50, 40)
	fill.BorderSizePixel = 0
	fill.Parent = back
	gui.Parent = head
	return fill
end

local function pivotFor(titan: Titan, tilt: number): CFrame
	local bob = if titan.state == "Walk" then math.abs(math.sin(titan.walkPhase)) * titan.height * 0.02 else 0
	return CFrame.new(titan.position + Vector3.new(0, bob, 0))
		* CFrame.Angles(0, titan.yaw, 0)
		* CFrame.Angles(tilt - (titan.tilt or 0), 0, 0)
end

export type SpawnOptions = {
	height: number?,
	speed: number?, -- multiplicateur de vitesse de marche
	detectRange: number?,
	wanderTo: Vector3?,
	holdPosition: boolean?,
	external: boolean?,
	yaw: number?,
	name: string?,
	napeHealth: number?, -- vie de nuque imposée (sinon calculée)
	noBar: boolean?,
}

local function spawnTitan(position: Vector3, strength: number, opts: SpawnOptions?): Model
	local o: SpawnOptions = opts or {}
	local height = o.height or rng:NextNumber(Config.TITAN_MIN_HEIGHT, Config.TITAN_MAX_HEIGHT)
	local scale = height / BASE_HEIGHT
	local skin = SKIN_TONES[rng:NextInteger(1, #SKIN_TONES)]

	local model = Instance.new("Model")
	model.Name = o.name or "Titan"
	local root = makeBodyPart("Root", Vector3.new(1, 1, 1), skin, model)
	root.Transparency = 1
	root.CanQuery = false
	model.PrimaryPart = root

	local parts: { [string]: BasePart } = {}
	for _, piece in BODY do
		local part = makeBodyPart(piece.name, piece.size * scale, skin, model)
		part.CFrame = CFrame.new(piece.offset * scale)
		parts[piece.name] = part
	end
	-- Habillage sans collision. Laisser libre la nuque ciblée par les lames.
	local iron = Color3.fromRGB(54, 57, 62)
	local brass = Color3.fromRGB(162, 114, 62)
	local coal = Color3.fromRGB(45, 37, 34)
	local hair = if skin == SKIN_TONES[2] then Color3.fromRGB(94, 57, 38) else coal
	local V = Vector3.new
	local function trim(
		name: string,
		offset: Vector3,
		size: Vector3,
		color: Color3,
		angle: number?,
		mat: Enum.Material?
	)
		local a = makeBodyPart(name, size * scale, color, model)
		a.CFrame = CFrame.new(offset * scale) * CFrame.Angles(0, 0, angle or 0)
		a.Material = mat or Enum.Material.SmoothPlastic
		a.CanQuery = false
		a.CastShadow = false
	end
	parts.Torso.Color = Color3.fromRGB(109, 66, 54)
	parts.LeftLeg.Color = iron
	parts.RightLeg.Color = iron
	trim("Ceinture", V(0, 9.55, 0), V(6.23, 1.05, 3.8), coal)
	trim("Boucle", V(0, 9.55, -1.96), V(1.37, 0.87, 0.25), brass, 0, Enum.Material.Metal)
	trim("Sangle", V(0, 13, -1.84), V(0.74, 7.45, 0.24), coal, 0.77)
	trim("Cheveux", V(0, 19.86, 0), V(4.32, 0.93, 4.22), hair)
	trim("Mâchoire", V(0, 16.75, -1.93), V(2.84, 0.85, 0.39), coal)
	trim("Dents", V(0, 16.82, -2.14), V(2.41, 0.4, 0.1), Color3.fromRGB(216, 194, 163))
	for sign = -1, 1, 2 do
		trim("Tempe", V(sign * 1.94, 18.96, 0.21), V(0.54, 1.75, 3.93), hair)
		trim("Mèche", V(sign * 1.16, 19.59, -2.04), V(1.74, 0.81, 0.41), hair, sign * 0.31)
		trim("Arcade", V(sign * 0.92, 18.24, -2.04), V(1.28, 0.6, 0.18), coal, sign * 0.24)
		trim(
			"Regard",
			V(sign * 0.92, 18.17, -2.15),
			V(0.65, 0.22, 0.11),
			Color3.fromRGB(255, 154, 65),
			sign * 0.2,
			Enum.Material.Neon
		)
		trim("Rivet", V(sign * 2.35, 9.57, -1.97), V(0.3, 0.3, 0.2), brass)
	end
	local nape = makeBodyPart("Nape", NAPE_SIZE * scale, Color3.fromRGB(170, 60, 60), model)
	nape.Material = Enum.Material.Neon
	nape.CFrame = CFrame.new(NAPE_OFFSET * scale)
	root.CFrame = CFrame.new()
	model.WorldPivot = CFrame.new()

	local napeMaxHealth = o.napeHealth
		or Config.TITAN_NAPE_HEALTH * Config.DIFFICULTY_TITAN_STRENGTH * strength * (0.75 + scale * 0.25)
	model:SetAttribute(Tags.ATTR_NAPE_HEALTH, napeMaxHealth)
	model:SetAttribute(Tags.ATTR_NAPE_MAX_HEALTH, napeMaxHealth)
	model:SetAttribute(Tags.ATTR_ALIVE, true)

	local titan: Titan = {
		model = model,
		nape = nape,
		limbs = parts,
		stride = 0,
		grabArm = parts.RightArm,
		armColor = skin,
		healthBar = makeHealthBar(parts.Head, height),
		height = height,
		position = position,
		yaw = o.yaw or rng:NextNumber(0, math.pi * 2),
		state = "Walk",
		stateTime = 0,
		target = nil,
		retargetIn = 0,
		napeHealth = napeMaxHealth,
		napeMaxHealth = napeMaxHealth,
		walkPhase = 0,
		strength = strength,
		speedMul = o.speed or 1,
		detectRange = o.detectRange or Config.TITAN_DETECTION_RANGE,
		wanderTo = o.wanderTo,
		holdPosition = o.holdPosition == true,
		external = o.external == true,
		napeArmor = 1,
		tilt = 0,
		reach = nil,
	}
	if o.noBar then
		local bar = parts.Head:FindFirstChild("NapeBar")
		if bar and bar:IsA("BillboardGui") then
			bar.Enabled = false
		end
	end
	model:PivotTo(pivotFor(titan, 0))
	CollectionService:AddTag(model, Tags.TITAN)
	model.Parent = titanFolder
	titans[model] = titan
	aliveCount += 1
	return model
end

local function findTarget(titan: Titan): BasePart?
	local best: BasePart? = nil
	local bestDistance = titan.detectRange
	local function consider(root: BasePart?, factor: number?)
		if root then
			local distance = (root.Position - titan.position).Magnitude * (factor or 1)
			if distance < bestDistance then
				best = root
				bestDistance = distance
			end
		end
	end
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if character and humanoid and humanoid.Health > 0 then
			consider(character:FindFirstChild("HumanoidRootPart") :: BasePart?)
		end
	end
	for _, member in CollectionService:GetTagged(Tags.SQUAD_MEMBER) do
		if member:IsA("Model") and member:GetAttribute(TAG_NO_TARGET) ~= true then
			local humanoid = member:FindFirstChildOfClass("Humanoid")
			if humanoid and humanoid.Health > 0 then
				consider(member.PrimaryPart)
			end
		end
	end
	-- Mission 01 : civils et convoi attirent aussi les titans (« appâts »).
	for _, bait in CollectionService:GetTagged(TAG_BAIT) do
		if bait:IsA("Model") then
			local humanoid = bait:FindFirstChildOfClass("Humanoid")
			local priority = bait:GetAttribute("BaitPriority")
			if humanoid and humanoid.Health > 0 then
				consider(bait.PrimaryPart, if typeof(priority) == "number" then priority else 1)
			end
		end
	end
	return best
end

local function targetHumanoid(target: BasePart): Humanoid?
	local model = target.Parent
	if not model then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

local function grabRange(titan: Titan): number
	return titan.height * Config.TITAN_GRAB_RANGE_FACTOR
end

local function isInGrabRange(titan: Titan, target: BasePart, factor: number): boolean
	local offset = target.Position - titan.position
	local horizontal = Vector3.new(offset.X, 0, offset.Z).Magnitude
	return horizontal <= grabRange(titan) * factor and offset.Y <= titan.height * 1.1
end

local function setState(titan: Titan, state: TitanState)
	titan.state = state
	titan.stateTime = 0
	titan.grabArm.Color = if state == "Windup" then Color3.fromRGB(255, 90, 60) else titan.armColor
end

-- Les pivots des bras et des jambes suivent le modèle, sans déplacer la nuque.
local function poseLimbs(titan: Titan, dt: number)
	local moving = titan.state == "Walk" and (titan.target ~= nil or titan.wanderTo ~= nil or titan.external)
	titan.stride += ((if moving then 1 else 0) - titan.stride) * math.min(dt * 9, 1)
	local step = math.sin(titan.walkPhase) * titan.stride
	local scale = titan.height / BASE_HEIGHT
	local base = titan.model:GetPivot()
	local reach = 0
	if titan.state == "Windup" then
		local t = math.clamp(titan.stateTime / Config.TITAN_GRAB_WINDUP, 0, 1)
		reach = 1.53 * t ^ 3 - 0.52 * math.sin(t * math.pi)
	elseif titan.state == "Recover" then
		reach = 1.53 * (1 - math.clamp(titan.stateTime / 0.78, 0, 1)) ^ 2
	end
	if titan.reach then
		reach = titan.reach
	end
	for side = -1, 1, 2 do
		local leg = if side == 1 then titan.limbs.RightLeg else titan.limbs.LeftLeg
		local arm = if side == 1 then titan.limbs.RightArm else titan.limbs.LeftArm
		local angle = step * side * 0.39
		local lift = 0.48 * math.max(0, side * math.cos(titan.walkPhase)) * titan.stride
		leg.CFrame = base
			* CFrame.new(1.4 * side * scale, (9 + lift) * scale, 0)
			* CFrame.Angles(angle, 0, 0)
			* CFrame.new(0, -4.5 * scale, 0)
		local swing = -angle * 0.83 + (if side == 1 then reach else -reach * 0.28)
		arm.CFrame = base
			* CFrame.new(4 * side * scale, 16 * scale, 0)
			* CFrame.Angles(swing, 0, side * 0.09)
			* CFrame.new(0, -4 * scale, 0)
	end
end

local function updateTitan(titan: Titan, dt: number)
	titan.stateTime += dt
	if titan.state == "Dead" then
		local tilt = math.min(titan.stateTime / 1.5, 1) * math.rad(80)
		titan.model:PivotTo(pivotFor(titan, -tilt))
		return
	end

	if titan.external then
		titan.model:PivotTo(pivotFor(titan, 0))
		poseLimbs(titan, dt)
		return
	end
	titan.retargetIn -= dt
	if titan.retargetIn <= 0 then
		titan.retargetIn = Config.TITAN_RETARGET_INTERVAL
		if titan.state == "Walk" then
			titan.target = findTarget(titan)
		end
	end
	local target = titan.target
	if target and (not target:IsDescendantOf(Workspace) or not targetHumanoid(target)) then
		titan.target = nil
		target = nil
	end

	if titan.state == "Walk" then
		if target then
			local offset = target.Position - titan.position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude > 0.1 then
				-- Le modèle regarde vers -Z.
				titan.yaw = math.atan2(-flat.X, -flat.Z)
			end
			if isInGrabRange(titan, target, 1) then
				setState(titan, "Windup")
			elseif flat.Magnitude > 0.1 and not titan.holdPosition then
				local speed = Config.TITAN_WALK_SPEED * (titan.height / BASE_HEIGHT) ^ 0.5 * titan.speedMul
				titan.position += flat.Unit * speed * dt
				titan.walkPhase += dt * 3 * math.sqrt(titan.speedMul)
			end
		elseif titan.wanderTo and not titan.holdPosition then
			local offset = titan.wanderTo - titan.position
			local flat = Vector3.new(offset.X, 0, offset.Z)
			if flat.Magnitude > 4 then
				titan.yaw = math.atan2(-flat.X, -flat.Z)
				local speed = Config.TITAN_WALK_SPEED * (titan.height / BASE_HEIGHT) ^ 0.5 * titan.speedMul
				titan.position += flat.Unit * speed * dt
				titan.walkPhase += dt * 3 * math.sqrt(titan.speedMul)
			else
				titan.wanderTo = nil
			end
		end
	elseif titan.state == "Windup" then
		if titan.stateTime >= Config.TITAN_GRAB_WINDUP then
			if target and isInGrabRange(titan, target, 1.2) then
				local humanoid = targetHumanoid(target)
				if humanoid then
					humanoid:TakeDamage(Config.TITAN_GRAB_DAMAGE * Config.DIFFICULTY_TITAN_STRENGTH * titan.strength)
					grabbedEvent:Fire(titan.model, target.Parent)
				end
			end
			setState(titan, "Recover")
		end
	elseif titan.state == "Recover" then
		if titan.stateTime >= Config.TITAN_GRAB_COOLDOWN then
			setState(titan, "Walk")
		end
	end
	titan.model:PivotTo(pivotFor(titan, 0))
	poseLimbs(titan, dt)
end

local function kill(titan: Titan)
	setState(titan, "Dead")
	titan.model:SetAttribute(Tags.ATTR_ALIVE, false)
	titan.nape.Material = Enum.Material.SmoothPlastic
	aliveCount -= 1
	task.delay(Config.TITAN_CORPSE_TIME, function()
		if titans[titan.model] == titan then
			titans[titan.model] = nil
		end
		titan.model:Destroy()
	end)
	task.delay(Config.TITAN_RESPAWN_DELAY, function()
		TitanService.fillWave()
	end)
	killedEvent:Fire(titan.model)
end

-- API pour les autres services ------------------------------------------------

function TitanService.isAlive(model: Model): boolean
	local titan = titans[model]
	return titan ~= nil and titan.state ~= "Dead"
end

function TitanService.getNape(model: Model): BasePart?
	local titan = titans[model]
	return if titan then titan.nape else nil
end

-- Inflige des dégâts à la nuque. Renvoie true si le titan meurt sur ce coup.
function TitanService.damageNape(model: Model, damage: number): boolean
	local titan = titans[model]
	if not titan or titan.state == "Dead" or damage <= 0 then
		return false
	end
	damage *= titan.napeArmor
	titan.napeHealth = math.max(titan.napeHealth - damage, 0)
	model:SetAttribute(Tags.ATTR_NAPE_HEALTH, titan.napeHealth)
	titan.healthBar.Size = UDim2.fromScale(titan.napeHealth / titan.napeMaxHealth, 1)
	if titan.napeHealth <= 0 then
		kill(titan)
		return true
	end
	return false
end

-- Titan vivant le plus proche d'une position, dans un rayon donné.
function TitanService.findNearest(position: Vector3, radius: number): Model?
	local best: Model? = nil
	local bestDistance = radius
	for model, titan in titans do
		if titan.state ~= "Dead" then
			local distance = (titan.nape.Position - position).Magnitude
			if distance < bestDistance then
				best = model
				bestDistance = distance
			end
		end
	end
	return best
end

-- Titans vivants (lecture seule, pour l'IA des escouades).
function TitanService.listAlive(): { Model }
	local list = {}
	for model, titan in titans do
		if titan.state ~= "Dead" then
			table.insert(list, model)
		end
	end
	return list
end

-- Le titan prépare-t-il une prise sur cette cible ? (esquive des PNJ)
function TitanService.isGrabbing(model: Model, target: BasePart): boolean
	local titan = titans[model]
	return titan ~= nil and titan.state == "Windup" and titan.target == target
end

-- Mission scénarisée -----------------------------------------------------------------

-- Fait apparaître un titan à une position précise (hors vague). Renvoie son modèle.
function TitanService.spawnAt(position: Vector3, strength: number, opts: SpawnOptions?): Model
	return spawnTitan(position, strength, opts)
end

-- Fiche interne d'un titan (lecture/écriture) pour un module qui le pilote (external = true).
-- Champs utiles : position, yaw, state, stateTime, walkPhase, tilt, reach, napeArmor, height, target.
function TitanService.getRecord(model: Model): any
	return titans[model]
end

-- Change l'état d'animation (« Walk », « Windup », « Recover ») d'un titan piloté.
function TitanService.setState(model: Model, state: string)
	local titan = titans[model]
	if titan and titan.state ~= "Dead" then
		setState(titan, state :: TitanState)
	end
end

function TitanService.setWander(model: Model, point: Vector3?)
	local titan = titans[model]
	if titan then
		titan.wanderTo = point
	end
end

function TitanService.setHold(model: Model, hold: boolean)
	local titan = titans[model]
	if titan then
		titan.holdPosition = hold
	end
end

-- Inflige des dégâts à un point faible (part nommée « WeakPoint » dans le titan).
-- Le module qui a posé le point faible décide de l'effet (écoute WeakPointHit).
function TitanService.damageWeakPoint(model: Model, part: BasePart, damage: number)
	local titan = titans[model]
	if not titan or titan.state == "Dead" or not part:IsDescendantOf(model) then
		return
	end
	weakHitEvent:Fire(model, part, damage)
end

-- Supprime un titan précis sans compter de kill (nettoyage de mission).
function TitanService.remove(model: Model)
	local titan = titans[model]
	if not titan then
		return
	end
	titans[model] = nil
	if titan.state ~= "Dead" then
		aliveCount -= 1
	end
	model:Destroy()
end

function TitanService.countAlive(): number
	return aliveCount
end

-- Complète la vague en cours jusqu'à maxAlive titans vivants.
local spawnCursor = 0
function TitanService.fillWave()
	local current = wave
	if not current then
		return
	end
	local spawns = MapService.getTitanSpawns()
	while aliveCount < current.maxAlive and current.remaining > 0 do
		current.remaining -= 1
		spawnCursor = (spawnCursor + 5) % #spawns
		spawnTitan(spawns[spawnCursor + 1], current.strength)
	end
end

-- Lance une vague : total titans au plus, maxAlive en même temps. Efface les titans d'avant.
function TitanService.startWave(total: number, maxAlive: number, strength: number)
	TitanService.clear()
	wave = { remaining = total, maxAlive = maxAlive, strength = strength }
	TitanService.fillWave()
end

-- Arrête les apparitions (les titans présents restent).
function TitanService.stopWave()
	wave = nil
end

-- Arrête la vague et supprime tous les titans.
function TitanService.clear()
	wave = nil
	for model in titans do
		model:Destroy()
	end
	table.clear(titans)
	aliveCount = 0
end

function TitanService.Init(_self: any)
	titanFolder = Instance.new("Folder")
	titanFolder.Name = "Titans"
	titanFolder.Parent = Workspace
end

function TitanService.Start(_self: any)
	RunService.Heartbeat:Connect(function(dt: number)
		for _, titan in titans do
			updateTitan(titan, dt)
		end
	end)
end

return TitanService
