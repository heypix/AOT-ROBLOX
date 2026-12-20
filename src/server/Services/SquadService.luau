--!strict
-- Escouade de PNJ — refonte complète (claude-teo, 2026-12-20).
-- Vraie IA de vol au grappin : chaque membre simule sa propre physique de grappin
-- (balancier en arc, enroulement, alternance gauche/droite, boost au gaz), choisit
-- son titan, tourne autour de la nuque, plonge pour frapper, esquive les prises,
-- va se ravitailler aux caisses. Personnalité selon la classe.
-- Le serveur décide de tout. Les clients ne font que les poses (attributs Bot*,
-- voir Client.Controllers.BotAnimator).
-- Ordres : « Suivre » et « Attaquer » restent prioritaires.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local SquadData = require(ReplicatedStorage.Shared.Modules.SquadData)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local RateLimit = require(script.Parent.Parent.Util.RateLimit)
local Characters = require(script.Parent.Parent.Util.Characters)
local TitanService = require(script.Parent.TitanService)
local ODMGearService = require(script.Parent.ODMGearService)

type SquadOrder = Types.SquadOrder
type SquadMemberData = Types.SquadMember

type Personality = {
	speed: number, -- multiplicateur de vitesse de vol
	aggression: number, -- 0..1 : envie de plonger sur la nuque
	orbitRadius: number, -- distance de rotation autour de la nuque
	dodge: number, -- 0..1 : chance d'esquiver une prise
	think: number, -- secondes entre deux décisions
	support: boolean, -- reste près du joueur, n'attaque que la cible ordonnée
}

type Hook = {
	attach: Attachment,
	beam: Beam,
	length: number,
	since: number,
	releaseAt: number?,
}

type Mode = "Ground" | "Follow" | "Engage" | "Strike" | "Retreat" | "Evade" | "Resupply"

type Member = {
	data: SquadMemberData,
	slot: number,
	personality: Personality,
	model: Model?,
	humanoid: Humanoid?,
	root: BasePart?,
	handL: Attachment?,
	handR: Attachment?,
	downed: boolean,
	connections: { RBXScriptConnection },
	-- vol
	flying: boolean,
	pos: Vector3,
	vel: Vector3,
	hooks: { [string]: Hook },
	nextSide: string,
	hookTimer: number,
	gas: number,
	boosting: boolean,
	-- IA
	mode: Mode,
	modeTime: number,
	target: Model?,
	orbitAngle: number,
	orbitDir: number,
	lastSlash: number,
	thinkIn: number,
	crate: BasePart?,
	attrs: { [string]: any },
	awayT: number?,
	moveT: number?, -- prochain rafraîchissement du MoveTo
	progD: number?, -- meilleure distance au but récente
	progT: number?, -- temps sans se rapprocher du but
	flyStart: number?, -- début du vol (un vol dure au moins un peu)
	wp: Vector3?, -- point de passage au-dessus d'un obstacle
	wpCheck: number?, -- prochaine vérification de la ligne de vue
	perch: any?, -- perchoir sur un mur quand le joueur attend
	stillT: number?, -- depuis combien de temps le joueur ne bouge plus
	perchRetry: number?,
	goalS: Vector3?, -- but lissé (pas de changement de direction brusque)
	lastSay: number?,
	collide: { BasePart }?, -- pièces qui collisionnaient avant le vol
}

type Squad = {
	owner: Player,
	folder: Folder,
	members: { Member },
	order: SquadOrder,
	orderTarget: Model?,
	movePoint: Vector3?, -- zone donnée au clic molette
}

local PERSONALITY: { [string]: Personality } = {
	Scout = { speed = 1.15, aggression = 0.55, orbitRadius = 22, dodge = 0.8, think = 0.18, support = false },
	Blade = { speed = 1.0, aggression = 1.0, orbitRadius = 13, dodge = 0.5, think = 0.22, support = false },
	Veteran = { speed = 1.0, aggression = 0.8, orbitRadius = 16, dodge = 0.95, think = 0.2, support = false },
	Supplier = { speed = 0.95, aggression = 0.4, orbitRadius = 20, dodge = 0.7, think = 0.3, support = true },
	Tactician = { speed = 1.0, aggression = 0.7, orbitRadius = 18, dodge = 0.85, think = 0.2, support = false },
}

-- Formation au sol derrière le joueur : gauche, centre, droite.
local SLOT_OFFSETS = {
	Vector3.new(-6, 0, 7),
	Vector3.new(0, 0, 10),
	Vector3.new(6, 0, 7),
}
-- Formation en vol (plus large, un peu au-dessus).
local AIR_OFFSETS = {
	Vector3.new(-11, 3, 10),
	Vector3.new(0, 7, 15),
	Vector3.new(11, 3, 10),
}

local CLASS_COLORS: { [string]: Color3 } = {
	Scout = Color3.fromRGB(70, 120, 200),
	Blade = Color3.fromRGB(190, 60, 60),
	Veteran = Color3.fromRGB(90, 120, 70),
	Supplier = Color3.fromRGB(200, 160, 60),
	Tactician = Color3.fromRGB(130, 80, 170),
}

local RARITY_COLORS: { [string]: Color3 } = {
	Recruit = Color3.fromRGB(220, 220, 220),
	Soldier = Color3.fromRGB(90, 170, 255),
	Elite = Color3.fromRGB(190, 110, 255),
	Hero = Color3.fromRGB(255, 200, 60),
}

-- Réglages du vol des PNJ
local HOOK_RANGE = 140
local REEL_SPEED = 16
local REEL_BOOST = 34
local GRAVITY_SCALE = 0.75
local BOOST_THRUST = 75
local AIR_THRUST = 24
local GAS_MAX = 100
local GAS_BOOST_PER_SEC = 9
local GAS_HOOK_COST = 1.5
local GAS_LOW = 25
local SUPPLY_TAG = "SupplyCrate"
local FAR_DISTANCE = 150 -- au-delà, le bot revient en volant (plus de téléportation)

-- Angles d'essai pour lancer un grappin : { vers le haut, vers le côté } en degrés.
local HOOK_CANDIDATES = {
	{ 35, 20 },
	{ 50, 28 },
	{ 25, 38 },
	{ 60, 12 },
	{ 20, 55 },
	{ 45, 0 },
	{ 70, 30 },
}

-- Répliques au-dessus de la tête (originales, ton militaire). Affichées par BotAnimator.
local LINES: { [string]: { string } } = {
	-- réponses aux ordres : en anglais, dites à voix haute (synthèse vocale côté client)
	follow = { "Copy that, I've got your back.", "Right behind you!", "Staying close.", "On you, Captain." },
	attack = { "Blades ready!", "Squad, move in!", "Going for the nape!", "Charge!" },
	move = { "Moving to position.", "On my way!", "Holding the area.", "Understood, taking position." },
	spot = { "Géant en vue !", "Cible repérée !", "Je prends celui-là !", "Il est pour moi !" },
	hit = { "Touché !", "Encore un coup !", "Sa nuque cède !", "Il vacille !" },
	kill = { "Il tombe !", "Un de moins !", "Nuque tranchée !", "Au suivant !" },
	dodge = { "Raté, géant !", "Pas aujourd'hui !", "Trop lent !", "Ouf… de justesse." },
	gas = { "Plus de gaz, je recharge !", "Je file au ravitaillement !", "Réservoirs vides !" },
	idle = {
		"Calme… trop calme.",
		"Garde l'œil ouvert.",
		"Mes lames sont affûtées.",
		"Belle journée pour une expédition.",
		"Les murs ne nous protégeront pas toujours.",
	},
}
local CLASS_LINES: { [string]: { [string]: { string } } } = {
	Scout = { spot = { "Je passe par le flanc !", "Je l'occupe, frappez !" }, idle = { "Je vois loin d'ici." } },
	Blade = { kill = { "Trop facile !", "Qui est le suivant ?" }, attack = { "Finally, some action!" } },
	Veteran = { dodge = { "J'en ai vu d'autres." }, idle = { "Reste concentré, recrue." } },
	Supplier = { gas = { "Je refais le plein, couvrez-moi !" }, follow = { "Need gas? I'm right here." } },
	Tactician = { attack = { "Surround it!", "Aim for the nape, not the legs!" }, move = { "Good position." } },
}

local SquadService = {}

local squads: { [Player]: Squad } = {}
local squadsFolder: Folder
local rng = Random.new()
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local filterRefresh = 0

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function refreshFilter()
	local list: { Instance } = { squadsFolder }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	rayParams.FilterDescendantsInstances = list
end

local function zipSpeed(member: Member): number
	return (Config.SQUAD_ZIP_BASE_SPEED + member.data.stats.agility * Config.SQUAD_ZIP_AGILITY_FACTOR)
		* member.personality.speed
end

local function slashDamage(member: Member): number
	return Config.SQUAD_SLASH_BASE_DAMAGE + member.data.stats.attack * Config.SQUAD_SLASH_ATTACK_FACTOR
end

-- N'écrit un attribut que s'il change (moins de réseau).
local function setAttr(member: Member, name: string, value: any)
	if member.attrs[name] == value then
		return
	end
	member.attrs[name] = value
	if member.model then
		member.model:SetAttribute(name, value)
	end
end

local function setMode(member: Member, mode: Mode)
	if member.mode ~= mode then
		member.mode = mode
		member.modeTime = 0
		if member.perch then
			member.perch = nil
			setAttr(member, "BotPerch", false)
		end
	end
end

-- Fait parler un membre (avec un délai pour ne pas spammer).
local function say(member: Member, event: string, chance: number?, force: boolean?)
	local model = member.model
	if member.downed or not model then
		return
	end
	local t = os.clock()
	if not force and t - (member.lastSay or -100) < 4 then
		return
	end
	if chance and rng:NextNumber() > chance then
		return
	end
	local list = LINES[event]
	local cls = CLASS_LINES[member.data.class]
	if cls and cls[event] and rng:NextNumber() < 0.5 then
		list = cls[event]
	end
	if not list or #list == 0 then
		return
	end
	member.lastSay = t
	model:SetAttribute("BotSay", list[rng:NextInteger(1, #list)])
	model:SetAttribute("BotSayVoice", event == "follow" or event == "attack" or event == "move")
	model:SetAttribute("BotSayT", Workspace:GetServerTimeNow())
end

-- Un seul membre (au hasard) répond à un ordre.
local function sayOne(squad: Squad, event: string)
	local alive = {}
	for _, m in squad.members do
		if m.model and not m.downed then
			table.insert(alive, m)
		end
	end
	if #alive > 0 then
		say(alive[rng:NextInteger(1, #alive)], event, nil, true)
	end
end

---------------------------------------------------------------- grappins

local function releaseHook(member: Member, side: string)
	local hook = member.hooks[side]
	if not hook then
		return
	end
	hook.beam.Enabled = false
	hook.attach:Destroy()
	member.hooks[side] = nil
end

local function releaseAll(member: Member)
	releaseHook(member, "L")
	releaseHook(member, "R")
end

local function hookAttr(member: Member)
	local l = member.hooks.L ~= nil
	local r = member.hooks.R ~= nil
	setAttr(member, "BotHook", if l and r then "LR" elseif l then "L" elseif r then "R" else "")
	setAttr(member, Tags.ATTR_ODM_HOOKED, l or r)
end

-- Lance un grappin côté `side` en direction générale de `toward`. Renvoie true si accroché.
local function fireHook(member: Member, side: string, toward: Vector3): boolean
	local root = member.root
	if not root or member.gas < GAS_HOOK_COST then
		return false
	end
	local pos = member.pos
	local dir = toward - pos
	local flat = Vector3.new(dir.X, 0, dir.Z)
	if flat.Magnitude < 1 then
		local look = root.CFrame.LookVector
		flat = Vector3.new(look.X, 0, look.Z)
	end
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	flat = flat.Unit
	local right = flat:Cross(Vector3.yAxis)
	local sideSign = if side == "R" then 1 else -1
	-- si la cible est très haute, on vise plus haut
	local climb = math.clamp(dir.Y / math.max(dir.Magnitude, 1), -0.3, 0.8)
	local best: RaycastResult? = nil
	for _, c in HOOK_CANDIDATES do
		local up = math.rad(math.clamp(c[1] + climb * 25, 10, 80))
		local d = flat * math.cos(up) + Vector3.yAxis * math.sin(up)
		d = (d + right * sideSign * math.tan(math.rad(c[2]))).Unit
		local result = Workspace:Raycast(pos, d * HOOK_RANGE, rayParams)
		if result and result.Position.Y > pos.Y + 3 then
			best = result
			break
		elseif result and not best then
			best = result
		end
	end
	if not best then
		return false
	end
	local hit = best :: RaycastResult
	local attach = Instance.new("Attachment")
	attach.Name = "SquadHook"
	local inst = hit.Instance
	if inst:IsA("BasePart") and not inst:IsA("Terrain") then
		attach.Parent = inst -- suit la pièce (titan qui bouge)
	else
		attach.Parent = Workspace.Terrain
	end
	attach.WorldPosition = hit.Position
	local hand = if side == "R" then member.handR else member.handL
	local beam = Instance.new("Beam")
	beam.Attachment0 = hand
	beam.Attachment1 = attach
	beam.Width0 = 0.1
	beam.Width1 = 0.1
	beam.Segments = 1
	beam.FaceCamera = true
	beam.Color = ColorSequence.new(Color3.fromRGB(35, 35, 38))
	beam.Parent = attach
	releaseHook(member, side)
	member.hooks[side] = {
		attach = attach,
		beam = beam,
		length = (hit.Position - pos).Magnitude, -- pas raccourci d'un coup (sinon saut de position)
		since = now(),
	}
	member.gas -= GAS_HOOK_COST
	-- l'autre grappin lâche juste après : alternance gauche / droite
	local other = member.hooks[if side == "R" then "L" else "R"]
	if other then
		other.releaseAt = now() + 0.15
	end
	hookAttr(member)
	return true
end

---------------------------------------------------------------- vol

-- Orientation en vol tenue par la physique (pas de téléportation à chaque image = pas de saccades).
local function flyAlign(member: Member): AlignOrientation?
	local root = member.root
	if not root then
		return nil
	end
	local found = root:FindFirstChild("BotAlign")
	if found and found:IsA("AlignOrientation") then
		return found
	end
	local att = Instance.new("Attachment")
	att.Name = "BotAlignAtt"
	att.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Name = "BotAlign"
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = att
	align.RigidityEnabled = true
	align.Enabled = false
	align.Parent = root
	return align
end

local function stopAlign(member: Member)
	local root = member.root
	local found = root and root:FindFirstChild("BotAlign")
	if found and found:IsA("AlignOrientation") then
		found.Enabled = false
	end
end

local function takeOff(member: Member)
	local root = member.root
	if not root or member.flying then
		return
	end
	member.flying = true
	member.flyStart = now()
	member.pos = root.Position
	member.vel = root.AssemblyLinearVelocity + Vector3.new(0, 28, 0)
	-- pas ancré : la physique réplique position + vitesse, donc le mouvement est fluide chez les clients
	root.Anchored = false
	if member.humanoid then
		member.humanoid.PlatformStand = true
	end
	-- en vol, pas de collisions physiques (on gère les murs nous-mêmes) : évite qu'il bascule
	local collide = {}
	if member.model then
		for _, part in member.model:GetDescendants() do
			if part:IsA("BasePart") and part.CanCollide then
				part.CanCollide = false
				table.insert(collide, part)
			end
		end
	end
	member.collide = collide
	setAttr(member, "BotFly", true)
end

local function land(member: Member)
	local root = member.root
	if not root or not member.flying then
		return
	end
	member.flying = false
	releaseAll(member)
	hookAttr(member)
	setAttr(member, "BotFly", false)
	setAttr(member, "BotBoost", false)
	member.boosting = false
	root.Anchored = false
	for _, part in member.collide or {} do
		if part.Parent then
			part.CanCollide = true
		end
	end
	member.collide = nil
	stopAlign(member)
	-- toujours debout en touchant le sol
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	root.CFrame = CFrame.lookAt(root.Position, root.Position + flat)
	root.AssemblyAngularVelocity = Vector3.zero
	if member.humanoid then
		member.humanoid.PlatformStand = false
		member.humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
	-- on garde un peu d'élan, mais limité : sinon il glisse tout droit sans s'arrêter
	local keep = Vector3.new(member.vel.X, 0, member.vel.Z) * 0.85
	if keep.Magnitude > 30 then
		keep = keep.Unit * 30
	end
	root.AssemblyLinearVelocity = keep
	member.moveT = 0
	member.progD = nil
	member.progT = 0
	member.goalS = nil
end

-- Hauteur du sol sous une position (nil si rien dans les 60 studs).
local function groundBelow(pos: Vector3): number?
	local r = Workspace:Raycast(pos, Vector3.new(0, -60, 0), rayParams)
	return if r then r.Position.Y else nil
end

-- Un pas de physique de grappin vers `goal`. `face` : point à regarder (sinon la vitesse).
local function flyStep(member: Member, goal: Vector3, dt: number, wantBoost: boolean, face: Vector3?)
	local root = member.root
	if not root then
		return
	end
	local t = now()
	local pos = member.pos
	local vel = member.vel
	-- obstacle (bâtiment, mur) entre lui et le but : il passe par-dessus, par un point au-dessus du toit
	if t >= (member.wpCheck or 0) then
		member.wpCheck = t + 0.25
		local wp = member.wp
		if wp and ((wp - pos).Magnitude < 8 or pos.Y > wp.Y - 3) then
			wp = nil
		end
		local toG = goal - pos
		local block = if toG.Magnitude > 6 then Workspace:Raycast(pos, toG, rayParams) else nil
		if block and (block.Position - goal).Magnitude > 6 then
			local hp = block.Position
			local top = Workspace:Raycast(
				Vector3.new(hp.X, math.max(pos.Y, goal.Y) + 250, hp.Z),
				Vector3.new(0, -300, 0),
				rayParams
			)
			local roof = if top then top.Position.Y else hp.Y + 30
			local flat = Vector3.new(toG.X, 0, toG.Z)
			flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.zero
			wp = Vector3.new(hp.X, math.max(roof, goal.Y) + 14, hp.Z) - flat * 6
		elseif not block then
			wp = nil
		end
		member.wp = wp
	end
	if member.wp then
		goal = member.wp :: Vector3
	end
	-- but lissé : quand l'IA change d'avis, la trajectoire s'infléchit au lieu de casser
	local gs = member.goalS
	if not gs or (gs - goal).Magnitude > 120 then
		gs = goal
	end
	gs = (gs :: Vector3):Lerp(goal, math.min(1, dt * 4))
	member.goalS = gs
	goal = gs :: Vector3
	local toGoal = goal - pos
	local dist = toGoal.Magnitude
	local dirG = if dist > 0.1 then toGoal / dist else Vector3.zero

	-- 1) gérer les grappins
	member.hookTimer -= dt
	for _, side in { "L", "R" } do
		local hook = member.hooks[side]
		if hook then
			local anchor = hook.attach.WorldPosition
			local toAnchor = anchor - pos
			local behind = toAnchor:Dot(dirG) < -2 and dist > 12
			local tooOld = t - hook.since > 1.6
			local lost = hook.attach.Parent == nil
			if lost or behind or tooOld or (hook.releaseAt and t >= hook.releaseAt) then
				releaseHook(member, side)
				hookAttr(member)
			end
		end
	end
	local hookCount = (if member.hooks.L then 1 else 0) + (if member.hooks.R then 1 else 0)
	if dist > 10 and (hookCount == 0 or member.hookTimer <= 0) then
		local side = member.nextSide
		if fireHook(member, side, goal) then
			member.nextSide = if side == "R" then "L" else "R"
			member.hookTimer = 0.45 + rng:NextNumber() * 0.35
			hookCount = math.max(hookCount, 1)
		else
			member.hookTimer = 0.25
		end
	end

	-- 2) gaz / boost
	-- gaz seulement quand il le faut : sans câble, ou de vraiment loin (sinon il file tout droit, pas naturel)
	local boost = (wantBoost or (hookCount == 0 and dist > 25) or dist > 120) and member.gas > 1
	member.boosting = boost
	if boost then
		member.gas = math.max(member.gas - GAS_BOOST_PER_SEC * dt, 0)
	end
	setAttr(member, "BotBoost", boost)

	-- 3) forces
	vel += Vector3.new(0, -Workspace.Gravity * GRAVITY_SCALE * dt, 0)
	vel += dirG * (if boost then BOOST_THRUST else AIR_THRUST) * dt
	-- près du but : on freine pour ne pas le dépasser
	if dist < 14 then
		local want = dirG * dist * 2.2
		vel = vel:Lerp(want, math.min(dt * 3, 1))
	end
	for _, hook in member.hooks do
		hook.length = math.max(4, hook.length - (if boost then REEL_BOOST else REEL_SPEED) * dt)
		local anchor = hook.attach.WorldPosition
		local off = pos - anchor
		local d = off.Magnitude
		if d > hook.length and d > 1e-3 then
			local n = off / d
			-- câble tendu : on rapproche en douceur (pas de saut de position = pas de micro-TP)
			pos -= n * math.min(d - hook.length, 30 * dt)
			local radial = vel:Dot(n)
			if radial > 0 then
				vel -= n * radial -- câble tendu : balancier
			end
		end
	end
	vel *= 1 - 0.08 * dt
	local maxSpeed = zipSpeed(member) * (if boost then 1.35 else 1)
	if vel.Magnitude > maxSpeed then
		vel = vel.Unit * maxSpeed
	end

	-- 4) collisions : glisse le long des murs au lieu de s'arrêter
	local move = vel * dt
	local probe = if vel.Magnitude > 1e-3 then move + vel.Unit * 2.5 else move
	local newPos = pos + move
	local hit = Workspace:Raycast(pos, probe, rayParams)
	if hit then
		local n = hit.Normal
		newPos = hit.Position + n * 2.6
		local vn = vel:Dot(n)
		if vn < 0 then
			vel -= n * vn
		end
		vel *= 0.94
	end
	local ground = groundBelow(newPos + Vector3.new(0, 2, 0))
	if ground and newPos.Y < ground + 3 then
		newPos = Vector3.new(newPos.X, ground + 3, newPos.Z)
		if vel.Y < 0 then
			vel = Vector3.new(vel.X, 0, vel.Z)
		end
	end
	member.pos = newPos
	member.vel = vel

	-- 5) orientation du corps
	local lookAt = face
	if not lookAt then
		local flatV = Vector3.new(vel.X, 0, vel.Z)
		lookAt = if flatV.Magnitude > 2 then newPos + flatV else newPos + root.CFrame.LookVector
	end
	local lp = lookAt :: Vector3
	local flatLook = Vector3.new(lp.X - newPos.X, 0, lp.Z - newPos.Z)
	if flatLook.Magnitude < 1e-3 then
		flatLook = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	-- le corps tourne progressivement vers sa direction (pas d'un coup)
	local cur = root.CFrame.LookVector
	local curFlat = Vector3.new(cur.X, 0, cur.Z)
	if curFlat.Magnitude < 1e-3 then
		curFlat = flatLook
	end
	local blended = curFlat.Unit:Lerp(flatLook.Unit, math.min(1, dt * 6))
	if blended.Magnitude < 1e-3 then
		blended = flatLook
	end
	-- mouvement fluide : la physique déplace le corps vers sa position (vitesse visée),
	-- au lieu de le téléporter à chaque image (c'est ce qui saccadait à grande vitesse)
	local align = flyAlign(member)
	local err = newPos - root.Position
	if not align or err.Magnitude > 40 then
		root.CFrame = CFrame.lookAt(newPos, newPos + blended)
		root.AssemblyLinearVelocity = vel
		root.AssemblyAngularVelocity = Vector3.zero
	else
		align.CFrame = CFrame.lookAt(Vector3.zero, blended)
		align.Enabled = true
		local fix = err * 6
		if fix.Magnitude > 40 then
			fix = fix.Unit * 40
		end
		root.AssemblyLinearVelocity = vel + fix
	end
end

---------------------------------------------------------------- perchoir
-- Le joueur attend : chaque bot cherche un mur proche et s'y accroche (pose de Teo :
-- de côté contre le mur, bras droit au câble au-dessus, l'autre bras pendant).
local function findPerch(member: Member, center: Vector3): any?
	local base = member.slot * 1.3
	for i = 0, 11 do
		local a = base + i * math.pi / 6
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		local from = center + Vector3.new(0, 12, 0)
		local hit = Workspace:Raycast(from, dir * 45, rayParams)
		if hit and math.abs(hit.Normal.Y) < 0.3 and (hit.Position - from).Magnitude > 8 then
			local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
			local upHit = Workspace:Raycast(hit.Position + n * 2 + Vector3.new(0, 10, 0), -n * 4, rayParams)
			if upHit then
				local inst = upHit.Instance
				return {
					pos = hit.Position + n * 1.4,
					anchor = upHit.Position,
					look = n:Cross(Vector3.yAxis).Unit, -- côté droit contre le mur
					part = if inst:IsA("BasePart") and not inst:IsA("Terrain") then inst else nil,
					arrived = false,
				}
			end
		end
	end
	return nil
end

local function perchHold(member: Member, pr: any)
	local root = member.root
	if not root then
		return
	end
	if not pr.arrived then
		pr.arrived = true
		releaseAll(member)
		local attach = Instance.new("Attachment")
		attach.Name = "SquadHook"
		attach.Parent = pr.part or Workspace.Terrain
		attach.WorldPosition = pr.anchor
		local beam = Instance.new("Beam")
		beam.Attachment0 = member.handR
		beam.Attachment1 = attach
		beam.Width0 = 0.1
		beam.Width1 = 0.1
		beam.Segments = 1
		beam.FaceCamera = true
		beam.Color = ColorSequence.new(Color3.fromRGB(35, 35, 38))
		beam.Parent = attach
		member.hooks.R = { attach = attach, beam = beam, length = (pr.anchor - pr.pos).Magnitude, since = now() }
		hookAttr(member)
		setAttr(member, "BotPerch", true)
		setAttr(member, "BotBoost", false)
		member.boosting = false
	end
	member.pos = pr.pos
	member.vel = Vector3.zero
	local align = flyAlign(member)
	if align then
		align.CFrame = CFrame.lookAt(Vector3.zero, pr.look)
		align.Enabled = true
	end
	root.AssemblyLinearVelocity = (pr.pos - root.Position) * 6
end

---------------------------------------------------------------- IA

local function aliveTitans(): { Model }
	local ok, list = pcall(function()
		return (TitanService :: any).listAlive()
	end)
	return if ok and type(list) == "table" then list else {}
end

local function isGrabbing(titan: Model, root: BasePart): boolean
	local ok, result = pcall(function()
		return (TitanService :: any).isGrabbing(titan, root)
	end)
	return ok and result == true
end

-- Choisit le titan d'un membre : la cible ordonnée d'abord, sinon un titan
-- proche du joueur et pas déjà pris par trop d'équipiers.
local function chooseTarget(squad: Squad, member: Member, ownerRoot: BasePart): Model?
	if squad.order ~= "Attack" then
		return nil
	end
	local ordered = squad.orderTarget
	local list = aliveTitans()
	if ordered and TitanService.isAlive(ordered) then
		-- l'éclaireur prend un titan voisin s'il y en a plusieurs
		if member.data.class ~= "Scout" or #list <= 1 then
			return ordered
		end
	elseif ordered then
		squad.orderTarget = nil
	end
	if member.personality.support and not ordered then
		return nil
	end
	local current = member.target
	if current and TitanService.isAlive(current) and rng:NextNumber() > 0.1 then
		return current
	end
	if #list == 0 then
		return TitanService.findNearest(ownerRoot.Position, Config.SQUAD_ATTACK_SEARCH_RANGE)
	end
	local best: Model? = nil
	local bestScore = math.huge
	for _, titan in list do
		local nape = TitanService.getNape(titan)
		if nape then
			local d = (nape.Position - ownerRoot.Position).Magnitude
			if d <= Config.SQUAD_ATTACK_SEARCH_RANGE then
				local claimed = 0
				for _, other in squad.members do
					if other ~= member and other.target == titan then
						claimed += 1
					end
				end
				local score = d + claimed * 45
				if member.data.class == "Tactician" then
					score = d * 0.5 + claimed * 60 -- protège le joueur : titans proches de lui
				elseif member.data.class == "Blade" then
					score = (nape.Position - member.pos).Magnitude + claimed * 25
				end
				if score < bestScore then
					bestScore = score
					best = titan
				end
			end
		end
	end
	return best
end

local function nearestCrate(pos: Vector3): BasePart?
	local best: BasePart? = nil
	local bestD = 500
	for _, inst in CollectionService:GetTagged(SUPPLY_TAG) do
		local part: BasePart? = nil
		if inst:IsA("BasePart") then
			part = inst
		elseif inst:IsA("Model") then
			part = inst.PrimaryPart or inst:FindFirstChildWhichIsA("BasePart")
		end
		if part then
			local d = (part.Position - pos).Magnitude
			if d < bestD then
				bestD = d
				best = part
			end
		end
	end
	return best
end

local function followGoal(member: Member, ownerRoot: BasePart, inAir: boolean): Vector3
	if inAir then
		local v = ownerRoot.AssemblyLinearVelocity
		local flat = Vector3.new(v.X, 0, v.Z)
		local look = if flat.Magnitude > 5
			then flat.Unit
			else Vector3.new(ownerRoot.CFrame.LookVector.X, 0, ownerRoot.CFrame.LookVector.Z).Unit
		local basis = CFrame.lookAt(Vector3.zero, look)
		local offset = AIR_OFFSETS[member.slot] or Vector3.zero
		-- on vise un peu devant pour suivre le rythme du joueur
		return ownerRoot.Position + basis:VectorToWorldSpace(offset) + v * 0.35
	end
	local _, yaw = ownerRoot.CFrame:ToOrientation()
	local yawOnly = CFrame.new(ownerRoot.Position) * CFrame.Angles(0, yaw, 0)
	return yawOnly:PointToWorldSpace(SLOT_OFFSETS[member.slot] or Vector3.zero)
end

local function think(squad: Squad, member: Member, ownerRoot: BasePart)
	local root = member.root
	if not root then
		return
	end
	-- ravitaillement si presque plus de gaz (sauf en pleine attaque)
	if member.gas < GAS_LOW and member.mode ~= "Strike" and member.mode ~= "Resupply" then
		local crate = nearestCrate(root.Position)
		if crate then
			member.crate = crate
			setMode(member, "Resupply")
			say(member, "gas", 0.9)
			return
		end
	end
	if member.mode == "Resupply" or member.mode == "Strike" or member.mode == "Retreat" or member.mode == "Evade" then
		return
	end
	member.target = chooseTarget(squad, member, ownerRoot)
	local target = member.target
	-- esquive : le titan prépare une prise sur moi
	local danger = target or TitanService.findNearest(root.Position, 40)
	if danger and isGrabbing(danger, root) and rng:NextNumber() < member.personality.dodge then
		if not member.flying then
			takeOff(member)
		end
		setMode(member, "Evade")
		setAttr(member, "BotFlip", now())
		say(member, "dodge", 0.7)
		return
	end
	if target then
		if member.mode ~= "Engage" then
			member.orbitAngle = rng:NextNumber(-1, 1)
			member.orbitDir = if rng:NextNumber() < 0.5 then -1 else 1
			say(member, "spot", 0.4)
		end
		setMode(member, "Engage")
		return
	end
	setMode(member, "Follow")
	if not member.flying then
		say(member, "idle", 0.004) -- petite phrase de temps en temps
	end
end

local function updateMember(squad: Squad, member: Member, ownerRoot: BasePart, ownerHumanoid: Humanoid, dt: number)
	local root = member.root
	local humanoid = member.humanoid
	if member.downed or not root or not humanoid then
		return
	end
	member.modeTime += dt
	member.thinkIn -= dt
	if member.thinkIn <= 0 then
		member.thinkIn = member.personality.think * (0.8 + rng:NextNumber() * 0.4)
		think(squad, member, ownerRoot)
	end
	if not member.flying and member.gas < GAS_MAX then
		member.gas = math.min(member.gas + 4 * dt, GAS_MAX) -- recharge lente au sol
	end

	local here = if member.flying then member.pos else root.Position
	-- très loin : pas de téléportation, il revient tout seul au grappin (gaz plein pour le trajet)
	local far = (here - ownerRoot.Position).Magnitude > FAR_DISTANCE
	if far then
		member.gas = GAS_MAX
	end

	-- garde-fous au sol : jamais coincé en « physique », jamais d'élan qui l'emporte tout droit
	if not member.flying then
		stopAlign(member)
		if humanoid.PlatformStand then
			humanoid.PlatformStand = false
		end
		local st = humanoid:GetState()
		if st == Enum.HumanoidStateType.Physics or st == Enum.HumanoidStateType.PlatformStanding then
			humanoid:ChangeState(Enum.HumanoidStateType.Running)
		end
		if humanoid.FloorMaterial ~= Enum.Material.Air then
			local v = root.AssemblyLinearVelocity
			local flatV = Vector3.new(v.X, 0, v.Z)
			local maxV = humanoid.WalkSpeed + 6
			if flatV.Magnitude > maxV then
				flatV = flatV.Unit * humanoid.WalkSpeed
				root.AssemblyLinearVelocity = Vector3.new(flatV.X, v.Y, flatV.Z)
			end
		end
	end

	-- garde-fou : un bot au sol qui s'est couché se relève tout de suite
	if not member.flying and root.CFrame.UpVector.Y < 0.6 then
		local look = root.CFrame.LookVector
		local flat = Vector3.new(look.X, 0, look.Z)
		if flat.Magnitude < 1e-3 then
			flat = Vector3.new(0, 0, -1)
		end
		root.CFrame =
			CFrame.lookAt(root.Position + Vector3.new(0, 1.5, 0), root.Position + Vector3.new(0, 1.5, 0) + flat)
		root.AssemblyAngularVelocity = Vector3.zero
		humanoid.PlatformStand = false
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end

	local mode = member.mode
	local ownerInAir = ownerHumanoid.FloorMaterial == Enum.Material.Air

	if mode == "Resupply" then
		local crate = member.crate
		if not crate or not crate.Parent then
			setMode(member, "Follow")
			return
		end
		local goal = crate.Position + Vector3.new(0, 4, 0)
		if (here - goal).Magnitude < (Config.SUPPLY_RANGE or 12) then
			member.gas = GAS_MAX
			setMode(member, "Follow")
			return
		end
		takeOff(member)
		flyStep(member, goal, dt, false, nil)
		return
	end

	local target = member.target
	local nape = if target then TitanService.getNape(target) else nil
	local titanAlive = target ~= nil and TitanService.isAlive(target)

	if (mode == "Engage" or mode == "Strike" or mode == "Retreat") and not (nape and titanAlive) then
		setAttr(member, "BotCharge", false)
		setMode(member, "Follow")
		mode = "Follow"
	end

	if mode == "Evade" then
		takeOff(member)
		local away = if nape then (here - nape.Position) else root.CFrame.LookVector * -1
		away = Vector3.new(away.X, 0, away.Z)
		away = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
		local side = away:Cross(Vector3.yAxis) * (if member.orbitDir > 0 then 1 else -1)
		flyStep(member, here + away * 25 + side * 20 + Vector3.new(0, 22, 0), dt, true, nil)
		if member.modeTime > 0.7 then
			setMode(member, if nape and titanAlive then "Engage" else "Follow")
		end
		return
	end

	if (mode == "Engage" or mode == "Strike" or mode == "Retreat") and nape and target then
		takeOff(member)
		local p = member.personality
		local napePos = nape.Position
		local back = nape.CFrame.LookVector * -1 -- derrière la nuque
		local attackPoint = nape.CFrame:PointToWorldSpace(Vector3.new(0, 1, nape.Size.Z / 2 + 2.5))
		if mode == "Engage" then
			-- tourne autour de la nuque, de préférence dans le dos du titan
			member.orbitAngle += member.orbitDir * (zipSpeed(member) / p.orbitRadius) * 0.45 * dt
			if math.abs(member.orbitAngle) > 1.3 then
				member.orbitDir = -member.orbitDir
			end
			local dirOrbit = CFrame.fromAxisAngle(Vector3.yAxis, member.orbitAngle):VectorToWorldSpace(back)
			local bob = math.sin(os.clock() * 1.7 + member.slot) * 3
			local goal = napePos + dirOrbit * p.orbitRadius + Vector3.new(0, 5 + bob, 0)
			flyStep(member, goal, dt, false, napePos)
			local cooldown = Config.SQUAD_SLASH_COOLDOWN * (1.2 - member.data.stats.agility / 250)
			local ready = os.clock() - member.lastSlash >= cooldown
			if
				ready
				and math.abs(member.orbitAngle) < 0.9
				and (here - goal).Magnitude < 10
				and rng:NextNumber() < p.aggression * dt * 3
			then
				setMode(member, "Strike")
				setAttr(member, "BotCharge", true)
			end
		elseif mode == "Strike" then
			-- plongée sur la nuque, lames chargées
			flyStep(member, attackPoint, dt, true, napePos)
			if (member.pos - napePos).Magnitude <= Config.SQUAD_SLASH_RANGE + nape.Size.Magnitude * 0.25 then
				member.lastSlash = os.clock()
				local killed = TitanService.damageNape(target, slashDamage(member))
				say(member, if killed then "kill" else "hit", if killed then 1 else 0.35, killed)
				setAttr(member, "BotCharge", false)
				setAttr(member, "BotSpin", now())
				setMode(member, "Retreat")
			elseif member.modeTime > 2.5 then
				setAttr(member, "BotCharge", false)
				setMode(member, "Engage")
			end
		else -- Retreat : on se dégage vers le haut et l'arrière
			local away = Vector3.new(back.X, 0, back.Z)
			away = if away.Magnitude > 1e-3 then away.Unit else Vector3.xAxis
			flyStep(member, napePos + away * (p.orbitRadius + 8) + Vector3.new(0, 14, 0), dt, true, nil)
			if member.modeTime > 0.8 then
				member.orbitAngle = rng:NextNumber(-1, 1)
				setMode(member, "Engage")
			end
		end
		return
	end

	-- Suivre le joueur, ou tenir la zone donnée au clic molette
	local hold = squad.movePoint
	local wantAir = if hold then false else ownerInAir
	local goal = if hold
		then hold + (SLOT_OFFSETS[member.slot] or Vector3.zero) * 1.4 + Vector3.new(0, 3, 0)
		else followGoal(member, ownerRoot, ownerInAir)
	local distance = (goal - here).Magnitude
	-- perchoir : le joueur attend au sol -> le bot s'accroche à un mur proche
	if not hold and not ownerInAir and ownerRoot.AssemblyLinearVelocity.Magnitude < 2 then
		member.stillT = (member.stillT or 0) + dt
	else
		member.stillT = 0
	end
	if member.perch then
		local pr = member.perch
		if (member.stillT or 0) == 0 or (pr.pos - ownerRoot.Position).Magnitude > 60 then
			member.perch = nil
			releaseAll(member)
			hookAttr(member)
			setAttr(member, "BotPerch", false)
		else
			takeOff(member)
			if not pr.arrived and (member.pos - pr.pos).Magnitude > 3 then
				flyStep(member, pr.pos, dt, false, nil)
			else
				perchHold(member, pr)
			end
			return
		end
	elseif (member.stillT or 0) > 3 + member.slot * 0.4 and now() >= (member.perchRetry or 0) then
		member.perchRetry = now() + 4
		member.perch = findPerch(member, ownerRoot.Position)
	end
	-- suivi de progression : s'il ne se rapproche plus du but, il change de méthode
	if not member.progD or distance < (member.progD :: number) - 1 or distance > (member.progD :: number) + 30 then
		member.progD = distance
		member.progT = 0
	else
		member.progT = (member.progT or 0) + dt
	end
	if far and not member.flying then
		takeOff(member)
	end
	if member.flying then
		-- bloqué en vol (gorge, mur) : il monte pour passer par-dessus
		local flyGoal = goal
		if (member.progT or 0) > 2.5 and distance > 25 then
			flyGoal = goal + Vector3.new(0, 45, 0)
			if (member.progT or 0) > 6 then
				member.progD = nil
			end
		end
		flyStep(member, flyGoal, dt, distance > 150, nil)
		-- on se pose quand on est arrivé près du sol (joueur au sol, ou zone)
		-- pas de micro-vol : il reste en l'air au moins 1,5 s
		if not wantAir and distance < 14 and now() - (member.flyStart or 0) > 1.5 then
			local ground = groundBelow(member.pos)
			if ground and member.pos.Y - ground < 7 then
				land(member)
				humanoid.WalkSpeed = 34
				humanoid:MoveTo(goal) -- enchaîne la course vers sa place
			end
		end
	elseif
		distance > math.max(Config.SQUAD_FOLLOW_ZIP_DISTANCE, 70)
		or (wantAir and distance > 45)
		or (goal.Y - here.Y > 10 and distance > 4)
	then
		-- (but en hauteur : toit, rebord... il monte au grappin)
		-- grappin seulement pour une vraie distance : sinon il court
		takeOff(member)
	elseif distance < 2.5 then
		member.awayT = 0
		member.progT = 0
		-- arrivé : on s'arrête net (efface la destination et l'élan)
		humanoid:MoveTo(root.Position)
		local v = root.AssemblyLinearVelocity
		if Vector3.new(v.X, 0, v.Z).Magnitude > 3 then
			root.AssemblyLinearVelocity = Vector3.new(v.X * 0.5, v.Y, v.Z * 0.5)
		end
	else
		-- garde-fou : s'il ne va pas vers son but (de côté, à l'envers, ou il l'a dépassé), il corrige
		local v = root.AssemblyLinearVelocity
		local flatV = Vector3.new(v.X, 0, v.Z)
		local toGoal = Vector3.new(goal.X - here.X, 0, goal.Z - here.Z)
		if flatV.Magnitude > 4 and toGoal.Magnitude > 1 and flatV.Unit:Dot(toGoal.Unit) < 0.3 then
			member.awayT = (member.awayT or 0) + dt
		else
			member.awayT = 0
		end
		if (member.awayT or 0) > 2.5 or ((member.progT or 0) > 3 and distance > 10 and flatV.Magnitude < 4) then
			-- vraiment bloqué (mur, trou) : là seulement il s'envole
			member.awayT = 0
			member.progT = 0
			member.progD = nil
			takeOff(member)
		else
			-- destination rafraîchie 4 fois par seconde : jamais de vieux point de marche
			member.moveT = (member.moveT or 0) - dt
			if (member.moveT :: number) <= 0 or (member.awayT or 0) > 0 then
				member.moveT = 0.25
				-- loin = il court, proche = il marche
				humanoid.WalkSpeed = math.clamp(distance * 2, Config.SQUAD_WALK_SPEED * 0.6, 34)
				humanoid:MoveTo(goal)
			end
		end
	end
end

---------------------------------------------------------------- apparition

local function makeNameTag(member: Member, head: BasePart)
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(160, 24)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 120
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Font.new("rbxasset://fonts/families/Guru.json")
	label.TextScaled = true
	label.TextStrokeTransparency = 0.4
	label.TextColor3 = RARITY_COLORS[member.data.rarity] or Color3.new(1, 1, 1)
	label.Text = member.data.name -- juste le nom (demande de Teo)
	label.Parent = gui
	gui.Parent = head
end

local despawnMember: (member: Member) -> ()
local spawnMember: (squad: Squad, member: Member) -> ()

local function onMemberDied(squad: Squad, member: Member)
	member.downed = true
	releaseAll(member)
	stopAlign(member)
	local model = member.model
	task.delay(3, function()
		if model and member.model == model then
			despawnMember(member)
		end
	end)
	task.delay(Config.SQUAD_RESPAWN_TIME, function()
		if squads[squad.owner] == squad and member.downed then
			spawnMember(squad, member)
		end
	end)
end

function despawnMember(member: Member)
	for _, connection in member.connections do
		connection:Disconnect()
	end
	table.clear(member.connections)
	releaseAll(member)
	if member.model then
		member.model:Destroy()
	end
	member.model = nil
	member.humanoid = nil
	member.root = nil
	member.handL = nil
	member.handR = nil
	member.flying = false
	member.target = nil
	table.clear(member.attrs)
end

function spawnMember(squad: Squad, member: Member)
	despawnMember(member)
	local ownerRoot = Characters.getRoot(squad.owner)
	local origin = if ownerRoot then ownerRoot.Position else Vector3.new(0, 5, 0)

	local description = Instance.new("HumanoidDescription")
	local color = CLASS_COLORS[member.data.class] or Color3.fromRGB(120, 120, 120)
	description.TorsoColor = color
	description.LeftArmColor = color
	description.RightArmColor = color
	description.LeftLegColor = Color3.fromRGB(60, 50, 40)
	description.RightLegColor = Color3.fromRGB(60, 50, 40)
	description.HeadColor = Color3.fromRGB(230, 190, 160)
	pcall(function()
		require(script.Parent.UniformService).dress(description)
	end)
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R6)
	end)
	if not ok or squads[squad.owner] ~= squad then
		if not ok then
			warn(`[SquadService] création du PNJ impossible : {result}`)
		end
		return
	end
	local model = result :: Model
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model:FindFirstChild("HumanoidRootPart")
	local head = model:FindFirstChild("Head")
	if not humanoid or not root or not root:IsA("BasePart") then
		model:Destroy()
		return
	end
	-- pas de script d'animation par défaut : c'est BotAnimator (client) qui anime
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	if not humanoid:FindFirstChildOfClass("Animator") then
		Instance.new("Animator").Parent = humanoid
	end
	model.Name = member.data.name
	model.PrimaryPart = root
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.MaxHealth = Config.SQUAD_BASE_HEALTH + member.data.stats.endurance
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = Config.SQUAD_WALK_SPEED
	model:SetAttribute(Tags.ATTR_OWNER, squad.owner.UserId)
	model:SetAttribute(Tags.ATTR_MEMBER_NAME, member.data.name)
	model:SetAttribute(Tags.ATTR_MEMBER_CLASS, member.data.class)
	model:SetAttribute(Tags.ATTR_MEMBER_RARITY, member.data.rarity)
	model:SetAttribute(Tags.ATTR_ORDER, squad.order)
	if head and head:IsA("BasePart") then
		makeNameTag(member, head)
	end

	local function hand(armName: string, attName: string): Attachment
		local arm = model:FindFirstChild(armName)
		local existing = arm and arm:FindFirstChild(attName)
		if existing and existing:IsA("Attachment") then
			return existing
		end
		local att = Instance.new("Attachment")
		att.Name = attName
		att.Position = Vector3.new(0, -1, 0)
		att.Parent = if arm then arm else root
		return att
	end

	member.model = model
	member.humanoid = humanoid
	member.root = root
	member.handL = hand("Left Arm", "LeftGripAttachment")
	member.handR = hand("Right Arm", "RightGripAttachment")
	member.downed = false
	member.flying = false
	member.hooks = {}
	member.gas = GAS_MAX
	member.mode = "Follow"
	member.modeTime = 0
	member.thinkIn = rng:NextNumber() * 0.3
	member.attrs = {}

	local spawnOffset = SLOT_OFFSETS[member.slot] or Vector3.zero
	model:PivotTo(CFrame.new(origin + spawnOffset + Vector3.new(0, 3, 0)))
	member.pos = root.Position
	member.vel = Vector3.zero
	CollectionService:AddTag(model, Tags.SQUAD_MEMBER)
	model.Parent = squad.folder
	pcall(ODMGearService.equip, model) -- même équipement ODM visuel que les joueurs
	root.Anchored = false
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
	setAttr(member, "BotFly", false)
	setAttr(member, "BotHook", "")

	table.insert(
		member.connections,
		humanoid.Died:Connect(function()
			onMemberDied(squad, member)
		end)
	)
end

local function createSquad(player: Player): Squad
	local folder = Instance.new("Folder")
	folder.Name = tostring(player.UserId)
	folder.Parent = squadsFolder
	local squad: Squad = { owner = player, folder = folder, members = {}, order = "Follow", orderTarget = nil }
	-- Prototype : escouade de départ générée, pas encore sauvegardée (voir T006).
	for index, data in SquadData.generateStarterSquad(rng) do
		table.insert(squad.members, {
			data = data,
			slot = index,
			personality = PERSONALITY[data.class] or PERSONALITY.Veteran,
			downed = false,
			connections = {},
			flying = false,
			pos = Vector3.zero,
			vel = Vector3.zero,
			hooks = {},
			nextSide = if index % 2 == 0 then "L" else "R",
			hookTimer = 0,
			gas = GAS_MAX,
			boosting = false,
			mode = "Follow",
			modeTime = 0,
			orbitAngle = 0,
			orbitDir = 1,
			lastSlash = 0,
			thinkIn = 0,
			attrs = {},
		})
	end
	player:SetAttribute(Tags.ATTR_ORDER, squad.order)
	return squad
end

---------------------------------------------------------------- ordres

local function onSquadOrder(player: Player, order: unknown, titan: unknown)
	if not RateLimit.allow(player, "SquadOrder", Config.SQUAD_ORDER_RATE_PER_SECOND, 4) then
		return
	end
	if order ~= "Follow" and order ~= "Attack" and order ~= "Move" then
		return
	end
	local squad = squads[player]
	local ownerRoot = Characters.getRoot(player)
	if not squad or not ownerRoot then
		return
	end
	if order == "Move" then
		-- clic molette : l'escouade va tenir une zone
		if typeof(titan) ~= "Vector3" then
			return
		end
		local point = titan :: Vector3
		if point.X ~= point.X or point.Y ~= point.Y or point.Z ~= point.Z then
			return -- NaN
		end
		if (point - ownerRoot.Position).Magnitude > Config.SQUAD_ATTACK_SEARCH_RANGE then
			return
		end
		squad.movePoint = point
		squad.order = "Follow"
		squad.orderTarget = nil
		player:SetAttribute(Tags.ATTR_ORDER, squad.order)
		for _, member in squad.members do
			member.thinkIn = 0
			member.target = nil
			setAttr(member, "BotCharge", false)
			if member.mode ~= "Resupply" then
				setMode(member, "Follow")
			end
		end
		sayOne(squad, "move")
		return
	end
	squad.movePoint = nil
	local target: Model? = nil
	if order == "Attack" then
		if titan ~= nil then
			if typeof(titan) ~= "Instance" or not titan:IsA("Model") or not TitanService.isAlive(titan) then
				return
			end
			local nape = TitanService.getNape(titan)
			if not nape or (nape.Position - ownerRoot.Position).Magnitude > Config.SQUAD_ATTACK_SEARCH_RANGE then
				return
			end
			target = titan
		end
	end
	squad.order = order :: SquadOrder
	squad.orderTarget = target
	player:SetAttribute(Tags.ATTR_ORDER, squad.order)
	sayOne(squad, if order == "Attack" then "attack" else "follow")
	for _, member in squad.members do
		member.thinkIn = 0
		if order == "Follow" then
			-- « Suivre » est prioritaire : on abandonne l'attaque tout de suite
			member.target = nil
			setAttr(member, "BotCharge", false)
			if member.mode ~= "Resupply" then
				setMode(member, "Follow")
			end
		elseif target then
			member.target = target
			if member.mode == "Follow" then
				setMode(member, "Engage")
			end
		end
		if member.model then
			member.model:SetAttribute(Tags.ATTR_ORDER, squad.order)
		end
	end
end

local function onCharacterAdded(player: Player)
	local squad = squads[player]
	if not squad then
		return
	end
	task.wait(0.5)
	for _, member in squad.members do
		if squads[player] == squad then
			task.spawn(spawnMember, squad, member)
		end
	end
end

local function onPlayerAdded(player: Player)
	local squad = createSquad(player)
	squads[player] = squad
	player.CharacterAdded:Connect(function()
		onCharacterAdded(player)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player)
	end
end

local function onPlayerRemoving(player: Player)
	local squad = squads[player]
	if not squad then
		return
	end
	squads[player] = nil
	for _, member in squad.members do
		despawnMember(member)
	end
	squad.folder:Destroy()
end

function SquadService.Init(_self: any)
	squadsFolder = Instance.new("Folder")
	squadsFolder.Name = "Squads"
	squadsFolder.Parent = Workspace
end

function SquadService.Start(_self: any)
	Remotes.get("SquadOrder").OnServerEvent:Connect(onSquadOrder)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	local warned = false
	RunService.Heartbeat:Connect(function(dt: number)
		filterRefresh -= dt
		if filterRefresh <= 0 then
			filterRefresh = 1
			refreshFilter()
		end
		dt = math.min(dt, 1 / 20)
		for player, squad in squads do
			local ownerRoot = Characters.getRoot(player)
			local ownerHumanoid = Characters.getAliveHumanoid(player)
			if ownerRoot and ownerHumanoid then
				for _, member in squad.members do
					local ok, err = pcall(updateMember, squad, member, ownerRoot, ownerHumanoid, dt)
					if not ok and not warned then
						warned = true
						warn(`[SquadService] {err}`)
					end
				end
			end
		end
	end)
end

-- Téléporte les membres valides de l'escouade autour d'un point (départ et retour de mission).
function SquadService.teleport(player: Player, origin: CFrame)
	local squad = squads[player]
	if not squad then
		return
	end
	for _, member in squad.members do
		local model = member.model
		if model and not member.downed then
			if member.flying then
				land(member)
			end
			releaseAll(member)
			member.target = nil
			setMode(member, "Follow")
			local offset = SLOT_OFFSETS[member.slot] or Vector3.zero
			model:PivotTo(origin * CFrame.new(offset + Vector3.new(0, 3, 0)))
			member.vel = Vector3.zero
			if member.root then
				member.pos = member.root.Position
				member.root.AssemblyLinearVelocity = Vector3.zero
				if member.humanoid then
					member.humanoid:MoveTo(member.root.Position) -- efface l'ancienne destination
				end
			end
		end
	end
end

-- Membres d'escouade d'un joueur (lecture seule, pour les futurs services : missions, sauvegarde).
function SquadService.getMembers(player: Player): { SquadMemberData }
	local squad = squads[player]
	local list = {}
	if squad then
		for _, member in squad.members do
			table.insert(list, member.data)
		end
	end
	return list
end

return SquadService
