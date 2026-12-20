--!strict
-- Mission 01 : personnages joués par le serveur.
-- - Acteurs d'escouade (capitaine, sergent, soldate, guetteur) : même modèle R6, même tenue et même
--   équipement ODM que les bots du joueur ; animés par BotAnimator (tag SquadMember, attributs Bot*).
--   Ils volent de toit en toit avec de vrais câbles (AlignPosition : mouvement fluide chez les clients).
-- - Civils : PNJ qui fuient, appellent à l'aide, suivent le joueur jusqu'au convoi (Pathfinding).
-- Les titans poursuivent les civils (tag TitanBait) mais ignorent les acteurs (attribut NoTitanTarget).

local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local Services = script.Parent.Parent.Services
local ODMGearService = require(Services.ODMGearService)
local UniformService = require(Services.UniformService)
local TitanService = require(Services.TitanService)
local Set = require(script.Parent.Mission01Set)

local V = Vector3.new

local Cast = {}

export type Actor = {
	key: string,
	name: string,
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	align: AlignPosition,
	orient: AlignOrientation,
	target: Attachment,
	rope: Beam,
	ropeEnd: Attachment,
	flying: boolean,
	moveToken: number,
	available: boolean, -- false = blessé / indisponible (conséquence)
	busy: boolean,
	escortTarget: Model?,
}

local actors: { [string]: Actor } = {}
local civilians: { Model } = {}
local folder: Folder? = nil
local heartbeat: RBXScriptConnection? = nil
local rng = Random.new()

-- Animations R6 par défaut de Roblox (appartiennent à Roblox, utilisables partout).
local ANIM = {
	idle = "rbxassetid://180435571",
	run = "rbxassetid://180426354",
	wave = "rbxassetid://128777973",
	point = "rbxassetid://128853357",
	fall = "rbxassetid://180436148",
}

local SKIN = {
	Color3.fromRGB(234, 192, 160),
	Color3.fromRGB(205, 160, 125),
	Color3.fromRGB(160, 115, 85),
	Color3.fromRGB(225, 175, 150),
}
local CIVIL_CLOTHES = {
	Color3.fromRGB(134, 78, 63),
	Color3.fromRGB(89, 68, 52),
	Color3.fromRGB(104, 120, 137),
	Color3.fromRGB(150, 130, 90),
	Color3.fromRGB(120, 60, 70),
	Color3.fromRGB(80, 100, 70),
}

local function getFolder(): Folder
	local f = folder
	if not f or not f.Parent then
		local created = Instance.new("Folder")
		created.Name = "Mission01_Personnages"
		created.Parent = Workspace
		folder = created
		return created
	end
	return f
end

local function playAnim(humanoid: Humanoid, id: string, looped: boolean, speed: number?): AnimationTrack?
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = id
	local ok, track = pcall(function()
		return (animator :: Animator):LoadAnimation(anim)
	end)
	if ok and track then
		track.Looped = looped
		track:Play(0.2, 1, speed or 1)
		return track
	end
	return nil
end

local function buildRig(description: HumanoidDescription, name: string): Model?
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R6)
	end)
	if not ok then
		warn(`[Mission01] PNJ « {name} » impossible à créer : {result}`)
		return nil
	end
	local model = result :: Model
	model.Name = name
	local animate = model:FindFirstChild("Animate")
	if animate then
		animate:Destroy()
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		if not humanoid:FindFirstChildOfClass("Animator") then
			Instance.new("Animator").Parent = humanoid
		end
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		model.PrimaryPart = root
	end
	return model
end

local function nameTag(model: Model, text: string, color: Color3)
	local head = model:FindFirstChild("Head")
	if not head then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "NomMission"
	gui.Size = UDim2.fromOffset(180, 22)
	gui.StudsOffset = V(0, 2.4, 0)
	gui.MaxDistance = 140
	gui.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextStrokeTransparency = 0.4
	label.TextColor3 = color
	label.Text = text
	label.Parent = gui
end

-- Acteurs d'escouade -------------------------------------------------------------------

function Cast.spawnActor(key: string, name: string, color: Color3, at: CFrame): Actor?
	local description = Instance.new("HumanoidDescription")
	description.TorsoColor = color
	description.LeftArmColor = color
	description.RightArmColor = color
	description.LeftLegColor = Color3.fromRGB(60, 50, 40)
	description.RightLegColor = Color3.fromRGB(60, 50, 40)
	description.HeadColor = SKIN[rng:NextInteger(1, #SKIN)]
	pcall(UniformService.dress, description)
	local model = buildRig(description, name)
	if not model then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model.PrimaryPart :: BasePart
	humanoid.MaxHealth = 5000
	humanoid.Health = 5000
	humanoid.WalkSpeed = 22
	model:SetAttribute("NoTitanTarget", true)
	model:SetAttribute("Mission01Actor", key)
	model:SetAttribute(Tags.ATTR_MEMBER_NAME, name)
	nameTag(model, name, Color3.fromRGB(247, 210, 140))

	-- Vol : AlignPosition + AlignOrientation (fluide côté clients, contrairement à une part ancrée).
	local a0 = Instance.new("Attachment")
	a0.Name = "Mission01Att"
	a0.Parent = root
	local target = Instance.new("Attachment")
	target.Name = "Mission01Target_" .. key
	target.Parent = Workspace.Terrain
	local align = Instance.new("AlignPosition")
	align.Attachment0 = a0
	align.Attachment1 = target
	align.MaxForce = 1e7
	align.MaxVelocity = 140
	align.Responsiveness = 35
	align.Enabled = false
	align.Parent = root
	local orient = Instance.new("AlignOrientation")
	orient.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orient.Attachment0 = a0
	orient.MaxTorque = 1e7
	orient.Responsiveness = 25
	orient.Enabled = false
	orient.Parent = root

	local hand = model:FindFirstChild("Right Arm")
	local handAtt = Instance.new("Attachment")
	handAtt.Position = V(0, -1, 0)
	handAtt.Parent = if hand then hand else root
	local ropeEnd = Instance.new("Attachment")
	ropeEnd.Name = "Mission01Rope_" .. key
	ropeEnd.Parent = Workspace.Terrain
	local rope = Instance.new("Beam")
	rope.Attachment0 = handAtt
	rope.Attachment1 = ropeEnd
	rope.Width0 = 0.12
	rope.Width1 = 0.12
	rope.FaceCamera = true
	rope.Segments = 1
	rope.Color = ColorSequence.new(Color3.fromRGB(40, 40, 40))
	rope.Enabled = false
	rope.Parent = root

	model:PivotTo(at)
	CollectionService:AddTag(model, "Mission01")
	model.Parent = getFolder()
	CollectionService:AddTag(model, Tags.SQUAD_MEMBER) -- poses de vol et bulles de BotAnimator
	pcall(ODMGearService.equip, model)
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end
	playAnim(humanoid, ANIM.idle, true)

	local actor: Actor = {
		key = key,
		name = name,
		model = model,
		humanoid = humanoid,
		root = root,
		align = align,
		orient = orient,
		target = target,
		rope = rope,
		ropeEnd = ropeEnd,
		flying = false,
		moveToken = 0,
		available = true,
		busy = false,
		escortTarget = nil,
	}
	actors[key] = actor
	CollectionService:AddTag(target, "Mission01")
	CollectionService:AddTag(ropeEnd, "Mission01")
	return actor
end

function Cast.get(key: string): Actor?
	return actors[key]
end

function Cast.all(): { [string]: Actor }
	return actors
end

-- Réplique en bulle au-dessus de la tête (BotAnimator l'affiche ; les sous-titres sont envoyés à part).
function Cast.bubble(key: string, text: string)
	local actor = actors[key]
	if actor then
		actor.model:SetAttribute("BotSayVoice", false)
		actor.model:SetAttribute("BotSay", text)
		actor.model:SetAttribute("BotSayT", Workspace:GetServerTimeNow())
	end
end

function Cast.gesture(key: string, kind: "wave" | "point")
	local actor = actors[key]
	if actor and not actor.flying then
		playAnim(actor.humanoid, ANIM[kind], false)
	end
end

local function setFlying(actor: Actor, flying: boolean)
	if actor.flying == flying then
		return
	end
	actor.flying = flying
	actor.humanoid.PlatformStand = flying
	actor.align.Enabled = flying
	actor.orient.Enabled = flying
	actor.model:SetAttribute("BotFly", flying)
	actor.model:SetAttribute(Tags.ATTR_ODM_HOOKED, flying)
	if not flying then
		actor.rope.Enabled = false
		actor.model:SetAttribute("BotHook", "")
		actor.model:SetAttribute("BotBoost", false)
		local look = actor.root.CFrame.LookVector
		local flat = V(look.X, 0, look.Z)
		if flat.Magnitude < 0.01 then
			flat = V(0, 0, -1)
		end
		actor.root.CFrame = CFrame.lookAt(actor.root.Position, actor.root.Position + flat)
		actor.root.AssemblyLinearVelocity = Vector3.zero
		actor.humanoid:ChangeState(Enum.HumanoidStateType.Running)
	end
end

-- Vol au grappin vers un point (monde) : arc de balancier, câble accroché au-dessus du trajet.
-- Bloquant (à appeler dans une tâche). Renvoie false si interrompu.
function Cast.flyTo(key: string, goal: Vector3, speed: number?): boolean
	local actor = actors[key]
	if not actor or not actor.available then
		return false
	end
	actor.moveToken += 1
	local token = actor.moveToken
	local start = actor.root.Position
	local distance = (goal - start).Magnitude
	if distance < 3 then
		return true
	end
	setFlying(actor, true)
	local v = speed or 75
	local duration = math.clamp(distance / v, 0.6, 8)
	local apex = math.max(start.Y, goal.Y) + math.clamp(distance * 0.25, 10, 45)
	local side = if rng:NextNumber() < 0.5 then "L" else "R"
	actor.model:SetAttribute("BotHook", side)
	actor.model:SetAttribute("BotBoost", true)
	actor.rope.Enabled = true
	local t = 0
	local lastRopeSwap = 0
	while t < duration do
		local dt = RunService.Heartbeat:Wait()
		if actor.moveToken ~= token or not actor.model.Parent then
			return false
		end
		t += dt
		local k = math.clamp(t / duration, 0, 1)
		local e = k * k * (3 - 2 * k)
		local flat = start:Lerp(goal, e)
		local y = start.Y + (goal.Y - start.Y) * e + (apex - math.max(start.Y, goal.Y)) * math.sin(math.pi * k)
		local pos = V(flat.X, y, flat.Z)
		actor.target.WorldPosition = pos
		local dir = goal - start
		local flatDir = V(dir.X, 0, dir.Z)
		if flatDir.Magnitude > 0.1 then
			actor.orient.CFrame = CFrame.lookAt(Vector3.zero, flatDir) * CFrame.Angles(math.rad(-25), 0, 0)
		end
		-- Le câble est accroché devant, en hauteur ; on change de main à mi-parcours.
		if t - lastRopeSwap > duration / 2 then
			lastRopeSwap = t
			side = if side == "L" then "R" else "L"
			actor.model:SetAttribute("BotHook", side)
		end
		actor.ropeEnd.WorldPosition = pos + flatDir.Unit * 30 + V(0, 35, 0)
		if k > 0.85 then
			actor.rope.Enabled = false
			actor.model:SetAttribute("BotBoost", false)
		end
	end
	actor.target.WorldPosition = goal
	task.wait(0.15)
	if actor.moveToken ~= token then
		return false
	end
	setFlying(actor, false)
	actor.root.CFrame = CFrame.new(goal + V(0, 3, 0)) * actor.root.CFrame.Rotation
	return true
end

-- Téléporte sans animation (début de phase, checkpoint).
function Cast.place(key: string, cf: CFrame)
	local actor = actors[key]
	if not actor then
		return
	end
	actor.moveToken += 1
	setFlying(actor, false)
	actor.model:PivotTo(cf + V(0, 3, 0))
	actor.root.AssemblyLinearVelocity = Vector3.zero
end

-- Regarde un point (au sol).
function Cast.face(key: string, point: Vector3)
	local actor = actors[key]
	if not actor or actor.flying then
		return
	end
	local p = actor.root.Position
	actor.root.CFrame = CFrame.lookAt(p, V(point.X, p.Y, point.Z))
end

-- Projeté par le titan anormal : vol plané puis chute, devient indisponible.
function Cast.knockOut(key: string, push: Vector3)
	local actor = actors[key]
	if not actor then
		return
	end
	actor.moveToken += 1
	setFlying(actor, false)
	actor.available = false
	actor.humanoid.PlatformStand = true
	actor.root.AssemblyLinearVelocity = push
	actor.root.AssemblyAngularVelocity = V(rng:NextNumber(-8, 8), rng:NextNumber(-8, 8), rng:NextNumber(-8, 8))
	actor.model:SetAttribute("BotSay", "Argh... !")
	actor.model:SetAttribute("BotSayT", Workspace:GetServerTimeNow())
end

-- Blessé au sol (coincé sous une charrette) : allongé, appelle à l'aide.
function Cast.setDowned(key: string, downed: boolean)
	local actor = actors[key]
	if not actor then
		return
	end
	actor.moveToken += 1
	setFlying(actor, false)
	actor.humanoid.PlatformStand = downed
	if downed then
		local p = actor.root.Position
		actor.root.CFrame = CFrame.new(p.X, p.Y - 1.6, p.Z) * CFrame.Angles(math.rad(-90), 0, 0)
		actor.root.Anchored = true
	else
		actor.root.Anchored = false
		actor.humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

function Cast.setAvailable(key: string, available: boolean)
	local actor = actors[key]
	if actor then
		actor.available = available
	end
end

-- Couverture : l'acteur va frapper un titan proche (comme les bots), tant que la tâche est active.
function Cast.engage(key: string, titan: Model): boolean
	local actor = actors[key]
	if not actor or not actor.available or actor.busy then
		return false
	end
	actor.busy = true
	task.spawn(function()
		for _ = 1, 4 do
			if not TitanService.isAlive(titan) or not actor.available then
				break
			end
			local nape = TitanService.getNape(titan)
			if not nape then
				break
			end
			local behind = nape.CFrame:PointToWorldSpace(V(0, 2, nape.Size.Z / 2 + 4))
			if not Cast.flyTo(key, behind, 95) then
				break
			end
			setFlying(actor, true)
			actor.target.WorldPosition = behind
			actor.model:SetAttribute("BotSpin", Workspace:GetServerTimeNow())
			task.wait(0.35)
			if TitanService.isAlive(titan) then
				TitanService.damageNape(titan, 38)
			end
			task.wait(0.6)
		end
		if actor.model.Parent and actor.flying then
			-- Retour sur un toit proche du titan.
			local p = actor.root.Position
			local ground = Set.groundAt(
				Vector2.new(Set.origin():PointToObjectSpace(p).X + 20, Set.origin():PointToObjectSpace(p).Z)
			)
			Cast.flyTo(key, Set.at(ground), 80)
		end
		actor.busy = false
	end)
	return true
end

-- Civils ---------------------------------------------------------------------------------

export type CivilianOpts = {
	name: string?,
	child: boolean?,
	health: number?,
	bait: boolean?,
	priority: number?,
}

function Cast.spawnCivilian(at: CFrame, opts: CivilianOpts?): Model?
	local o: CivilianOpts = opts or {}
	local description = Instance.new("HumanoidDescription")
	local cloth = CIVIL_CLOTHES[rng:NextInteger(1, #CIVIL_CLOTHES)]
	local skin = SKIN[rng:NextInteger(1, #SKIN)]
	description.TorsoColor = cloth
	description.LeftArmColor = skin
	description.RightArmColor = skin
	description.LeftLegColor = Color3.fromRGB(70, 55, 45)
	description.RightLegColor = Color3.fromRGB(70, 55, 45)
	description.HeadColor = skin
	if o.child then
		description.HeightScale = 0.7
		description.WidthScale = 0.8
		description.HeadScale = 1
	end
	local model = buildRig(description, o.name or "Civil")
	if not model then
		return nil
	end
	if o.child then
		pcall(function()
			model:ScaleTo(0.7)
		end)
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.MaxHealth = o.health or 30
	humanoid.Health = humanoid.MaxHealth
	humanoid.WalkSpeed = 17
	humanoid.BreakJointsOnDeath = false
	model:PivotTo(at + V(0, 3, 0))
	CollectionService:AddTag(model, "Mission01")
	model.Parent = getFolder()
	if model.PrimaryPart and model.PrimaryPart:CanSetNetworkOwnership() then
		model.PrimaryPart:SetNetworkOwner(nil)
	end
	if o.bait ~= false then
		model:SetAttribute("BaitPriority", o.priority or 0.8)
		CollectionService:AddTag(model, "TitanBait")
	end
	model:SetAttribute("Mission01Civilian", true)
	playAnim(humanoid, ANIM.idle, true)
	table.insert(civilians, model)
	return model
end

-- Fait courir un PNJ vers un point (Pathfinding, avec repli en ligne droite). Bloquant.
-- Renvoie true si arrivé à moins de `near` studs.
function Cast.runTo(model: Model, goal: Vector3, near: number?, maxTime: number?): boolean
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	local root = model.PrimaryPart
	if not humanoid or not root then
		return false
	end
	local reach = near or 6
	local deadline = os.clock() + (maxTime or 60)
	local runTrack = playAnim(humanoid, ANIM.run, true, 1.2)
	local waypoints: { Vector3 } = { goal }
	local path =
		PathfindingService:CreatePath({ AgentRadius = 2.5, AgentHeight = 5, AgentCanJump = true, WaypointSpacing = 8 })
	local ok = pcall(function()
		path:ComputeAsync(root.Position, goal)
	end)
	if ok and path.Status == Enum.PathStatus.Success then
		waypoints = {}
		for _, w in path:GetWaypoints() do
			table.insert(waypoints, w.Position)
		end
	end
	local arrived = false
	for _, w in waypoints do
		local stuckSince = os.clock()
		local lastPos = root.Position
		humanoid:MoveTo(w)
		while (root.Position - w).Magnitude > 4 do
			if not model.Parent or humanoid.Health <= 0 or os.clock() > deadline then
				if runTrack then
					runTrack:Stop()
				end
				return false
			end
			task.wait(0.2)
			humanoid:MoveTo(w)
			if (root.Position - lastPos).Magnitude > 1 then
				lastPos = root.Position
				stuckSince = os.clock()
			elseif os.clock() - stuckSince > 2.5 then
				-- Coincé : petit saut, puis on passe au point suivant.
				humanoid.Jump = true
				if os.clock() - stuckSince > 4 then
					model:PivotTo(CFrame.new(w + V(0, 3, 0)))
					break
				end
			end
		end
		if (root.Position - goal).Magnitude <= reach then
			arrived = true
			break
		end
	end
	if not arrived and (root.Position - goal).Magnitude <= reach * 2 then
		arrived = true
	end
	if runTrack then
		runTrack:Stop()
	end
	return arrived
end

-- Foule qui fuit (ambiance) : civils qui courent vers un point puis disparaissent.
function Cast.fleeingCrowd(count: number, fromLocal: Vector3, toLocal: Vector3, radius: number)
	for _ = 1, count do
		local start = Set.findOpenGround(fromLocal, radius, 2)
		local civ = Cast.spawnCivilian(Set.cf(start, rng:NextNumber(0, math.pi * 2)), {
			name = "Habitant",
			child = rng:NextNumber() < 0.2,
			priority = 1.3,
		})
		if civ then
			task.spawn(function()
				task.wait(rng:NextNumber(0, 2))
				local goal = Set.at(toLocal + V(rng:NextNumber(-12, 12), 0, rng:NextNumber(-12, 12)))
				Cast.runTo(civ, goal, 10, 50)
				if civ.Parent then
					civ:Destroy()
				end
			end)
		end
	end
end

-- Soldat blessé assis contre un mur qui appelle à l'aide (ambiance de la phase 3).
function Cast.woundedSoldier(at: CFrame, line: string): Model?
	local description = Instance.new("HumanoidDescription")
	local color = Color3.fromRGB(73, 86, 103)
	description.TorsoColor = color
	description.LeftArmColor = color
	description.RightArmColor = color
	description.HeadColor = SKIN[rng:NextInteger(1, #SKIN)]
	pcall(UniformService.dress, description)
	local model = buildRig(description, "Soldat blessé")
	if not model then
		return nil
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	model:PivotTo(at * CFrame.new(0, 1.2, 0) * CFrame.Angles(math.rad(-60), 0, 0))
	model.PrimaryPart.Anchored = true
	humanoid.PlatformStand = true
	model:SetAttribute("NoTitanTarget", true)
	CollectionService:AddTag(model, "Mission01")
	model.Parent = getFolder()
	nameTag(model, "Soldat blessé", Color3.fromRGB(230, 120, 100))
	local head = model:FindFirstChild("Head")
	if head then
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromOffset(200, 30)
		gui.StudsOffset = V(0, 4, 0)
		gui.MaxDistance = 90
		gui.Parent = head
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundColor3 = Color3.fromRGB(20, 17, 14)
		label.BackgroundTransparency = 0.25
		label.TextColor3 = Color3.fromRGB(242, 238, 230)
		label.Font = Enum.Font.GothamMedium
		label.TextScaled = true
		label.Text = line
		label.Parent = gui
	end
	return model
end

function Cast.cleanup()
	for _, actor in actors do
		if actor.model then
			actor.model:Destroy()
		end
		actor.target:Destroy()
		actor.ropeEnd:Destroy()
	end
	table.clear(actors)
	for _, civ in civilians do
		if civ.Parent then
			civ:Destroy()
		end
	end
	table.clear(civilians)
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
end

return Cast
