--!strict
-- T002 + T003 côté client : tir des grappins, traction, boost au gaz.
-- Façon SNK : le crochet part du lanceur à la taille, file jusqu'au point visé avec le câble
-- qui se tend, la traction commence à l'impact, et le crochet se rembobine au relâchement.
-- Le client simule la traction (fluidité) ; le serveur valide l'accroche et peut la couper.
-- Commandes : Q = grappin gauche, E = grappin droit (maintenir), Espace = boost.
-- Balancier : le câble garde sa longueur et s'enroule peu à peu ; on tourne autour du point
-- d'accroche, les touches de déplacement orientent le swing, et l'élan est gardé au relâchement.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local GrappleMath = require(ReplicatedStorage.Shared.Modules.GrappleMath)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
script.Parent.Parent:WaitForChild("Modules"):WaitForChild("ODMFeedback") -- répliqué à part : on attend
local ODMFeedback = require(script.Parent.Parent.Modules.ODMFeedback)

type GrappleSide = Types.GrappleSide
type HookState = "Flying" | "Attached" | "Retracting"

type LocalHook = {
	state: HookState,
	part: BasePart, -- part touchée
	anchor: Attachment, -- point d'accroche, soudé à la part touchée
	projectile: BasePart, -- crochet visible qui vole
	projectileTip: Attachment,
	rope: Beam,
	sourceHook: BasePart?, -- crochet de l'équipement caché pendant le vol
	rotationOffset: CFrame,
	elapsed: number,
	duration: number,
	retractFrom: Vector3,
	length: number, -- longueur actuelle du câble (fixée à l'impact, puis enroulée)
	bend: Vector3?, -- courbure souple du câble (ressort)
	bendVel: Vector3?,
}

local KEY_TO_SIDE: { [Enum.KeyCode]: GrappleSide } = {
	[Enum.KeyCode.Q] = "Left",
	[Enum.KeyCode.E] = "Right",
}
local BOOST_KEY = Enum.KeyCode.Space
local SIDES: { GrappleSide } = { "Left", "Right" }
-- Position des lanceurs (devant la taille) par rapport à la racine du personnage.
local LAUNCHER_OFFSET = Vector3.new(0.9, -0.9, -1.1)

local player = Players.LocalPlayer

local GrappleController = {}

local hooks: { [GrappleSide]: LocalHook? } = {}
local boosting = false
local grappleFire: RemoteEvent
local grappleRelease: RemoteEvent
local boostState: RemoteEvent
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local whipT = 0
local WHIP_ACCEL = 120
local snapAt: { [string]: number? } = {}
local pendingFire: { [string]: number? } = {} -- coyote time : on réessaie un court instant si rien n'est visé
local attachKick = false

-- Aide à la visée : si le rayon ne touche rien, on essaie des rayons de plus en plus écartés autour.
local function assistRaycast(camera: Camera, origin: Vector3, direction: Vector3, reach: number): RaycastResult?
	local cf = camera.CFrame
	for _, deg in { 1.5, 3.5, 6, 9 } do
		local spread = math.tan(math.rad(deg))
		for i = 0, 7 do
			local a = i / 8 * math.pi * 2
			local dir = (direction.Unit + (cf.RightVector * math.cos(a) + cf.UpVector * math.sin(a)) * spread).Unit
			local r = Workspace:Raycast(origin, dir * reach, raycastParams)
			if r and r.Instance:IsA("BasePart") then
				return r
			end
		end
	end
	return nil
end

-- Chaque grappin vise un peu de son côté (gauche / droite du centre), comme sur les jeux AOT.
local SIDE_SPREAD_DEG = 5
local function sideDirection(side: string, camera: Camera, direction: Vector3): Vector3
	local sign = if side == "Left" then 1 else -1
	return CFrame.fromAxisAngle(camera.CFrame.UpVector, math.rad(SIDE_SPREAD_DEG * sign)):VectorToWorldSpace(direction)
end

local function getCharacterParts(): (Model?, BasePart?, Humanoid?)
	local character = player.Character
	if not character then
		return nil, nil, nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not root:IsA("BasePart") or not humanoid or humanoid.Health <= 0 then
		return character, nil, nil
	end
	return character, root, humanoid
end

local function getGas(): number
	local gas = player:GetAttribute(Tags.ATTR_GAS)
	return if typeof(gas) == "number" then gas else 0
end

local function setBoost(active: boolean)
	if boosting == active then
		return
	end
	boosting = active
	boostState:FireServer(active)
end

local function launcherAttachment(root: BasePart, side: GrappleSide): Attachment
	local name = `LocalGrapple{side}`
	local existing = root:FindFirstChild(name)
	if existing and existing:IsA("Attachment") then
		return existing
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	local sign = if side == "Left" then -1 else 1
	attachment.Position = Vector3.new(LAUNCHER_OFFSET.X * sign, LAUNCHER_OFFSET.Y, LAUNCHER_OFFSET.Z)
	attachment.Parent = root
	return attachment
end

-- Crochet de l'équipement ODM visuel (ODMGearService), s'il existe.
local function findGearHook(character: Model, side: GrappleSide): BasePart?
	local gear = character:FindFirstChild("ODM_Equipped")
	local hook = gear and gear:FindFirstChild(if side == "Left" then "ODM_Hook_L" else "ODM_Hook_R")
	return if hook and hook:IsA("BasePart") then hook else nil
end

local function makeProjectile(character: Model, root: BasePart, side: GrappleSide): (BasePart, BasePart?, CFrame)
	local source = findGearHook(character, side)
	local projectile: BasePart
	local rotationOffset = CFrame.identity
	if source then
		projectile = source:Clone()
		for _, child in projectile:GetChildren() do
			if child:IsA("JointInstance") or child:IsA("WeldConstraint") then
				child:Destroy()
			end
		end
		-- Garde l'orientation du crochet par rapport au corps : il vole « pointe en avant ».
		rotationOffset = root.CFrame.Rotation:Inverse() * source.CFrame.Rotation
		source.LocalTransparencyModifier = 1
	else
		local spike = Instance.new("Part")
		spike.Size = Vector3.new(0.25, 0.25, 0.7)
		spike.Material = Enum.Material.Metal
		spike.Color = Color3.fromRGB(180, 185, 195)
		projectile = spike
	end
	projectile.Name = `GrappleHook{side}`
	projectile.Anchored = true
	projectile.CanCollide = false
	projectile.CanQuery = false
	projectile.CanTouch = false
	projectile.Massless = true
	return projectile, source, rotationOffset
end

local function destroyHook(hook: LocalHook)
	hook.rope:Destroy()
	hook.projectile:Destroy()
	hook.anchor:Destroy()
	if hook.sourceHook then
		hook.sourceHook.LocalTransparencyModifier = 0
	end
end

-- Lance le rembobinage visuel (le crochet revient au lanceur puis disparaît).
local function retract(side: GrappleSide)
	local hook = hooks[side]
	if not hook or hook.state == "Retracting" then
		return
	end
	hook.state = "Retracting"
	ODMFeedback.play("Release", hook.projectile)
	hook.elapsed = 0
	hook.duration = Config.GRAPPLE_RETRACT_TIME
	hook.retractFrom = hook.projectile.Position
	hook.rope.CurveSize0 = Config.GRAPPLE_ROPE_SLACK * 0.5
	hook.rope.CurveSize1 = -Config.GRAPPLE_ROPE_SLACK * 0.5
	local stillHooked = false
	for _, other in SIDES do
		local h = hooks[other]
		if h and h.state ~= "Retracting" then
			stillHooked = true
		end
	end
	if not stillHooked then
		setBoost(false)
	end
end

local function clearHooks()
	for _, side in SIDES do
		local hook = hooks[side]
		if hook then
			destroyHook(hook)
			hooks[side] = nil
		end
	end
	setBoost(false)
end

local function fire(side: GrappleSide, forced: RaycastResult?)
	local character, root, humanoid = getCharacterParts()
	if not character or not root or not humanoid or getGas() <= 0 then
		return
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local excluded: { Instance } = { character }
	local squads = Workspace:FindFirstChild("Squads")
	if squads then
		table.insert(excluded, squads)
	end
	raycastParams.FilterDescendantsInstances = excluded
	local reach = Config.GRAPPLE_MAX_DISTANCE + (camera.CFrame.Position - root.Position).Magnitude
	local aimDir = sideDirection(side, camera, ray.Direction)
	local result = forced or Workspace:Raycast(ray.Origin, aimDir * reach, raycastParams)
	if not result or not result.Instance:IsA("BasePart") then
		result = assistRaycast(camera, ray.Origin, aimDir, reach)
	end
	if not result or not result.Instance:IsA("BasePart") then
		return
	end
	if (result.Position - root.Position).Magnitude > Config.GRAPPLE_MAX_DISTANCE then
		return
	end
	local part = result.Instance :: BasePart

	-- Un ancien câble de ce côté disparaît tout de suite.
	local previous = hooks[side]
	if previous then
		destroyHook(previous)
		hooks[side] = nil
	end

	local anchor = Instance.new("Attachment")
	anchor.Name = "LocalGrappleAnchor"
	anchor.Parent = part
	anchor.WorldPosition = result.Position

	local launcher = launcherAttachment(root, side)
	local projectile, sourceHook, rotationOffset = makeProjectile(character, root, side)
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Parent = projectile
	projectile.CFrame = CFrame.lookAt(launcher.WorldPosition, result.Position) * rotationOffset
	projectile.Parent = Workspace

	local rope = Instance.new("Beam")
	rope.Attachment0 = launcher
	rope.Attachment1 = tip
	rope.Width0 = 0.12
	rope.Width1 = 0.12
	rope.Segments = 12
	rope.CurveSize0 = Config.GRAPPLE_ROPE_SLACK
	rope.CurveSize1 = -Config.GRAPPLE_ROPE_SLACK
	rope.FaceCamera = true
	rope.Color = ColorSequence.new(Color3.fromRGB(30, 30, 30))
	rope.Parent = root

	local distance = (result.Position - launcher.WorldPosition).Magnitude
	hooks[side] = {
		state = "Flying",
		part = part,
		anchor = anchor,
		projectile = projectile,
		projectileTip = tip,
		rope = rope,
		sourceHook = sourceHook,
		rotationOffset = rotationOffset,
		elapsed = 0,
		duration = math.max(distance / Config.GRAPPLE_HOOK_SPEED, 0.03),
		retractFrom = Vector3.zero,
		length = 0,
	}
	ODMFeedback.play("Fire", root)
	grappleFire:FireServer(side, part, result.Position)
end

local function release(side: GrappleSide)
	if hooks[side] then
		retract(side)
		grappleRelease:FireServer(side)
	end
end

local function updateVisual(side: GrappleSide, hook: LocalHook, root: BasePart, dt: number): boolean
	hook.elapsed += dt
	local launcherPos = launcherAttachment(root, side).WorldPosition
	if hook.state == "Retracting" then
		local alpha = math.clamp(hook.elapsed / hook.duration, 0, 1)
		local position = hook.retractFrom:Lerp(launcherPos, alpha)
		local away = hook.retractFrom - launcherPos
		local facing = if away.Magnitude > 1e-3 then away.Unit else root.CFrame.LookVector
		hook.projectile.CFrame = CFrame.lookAt(position, position + facing) * hook.rotationOffset
		if alpha >= 1 then
			destroyHook(hook)
			hooks[side] = nil
		end
		return false
	end
	if not hook.part:IsDescendantOf(Workspace) or hook.anchor.Parent == nil then
		retract(side)
		return false
	end
	local target = hook.anchor.WorldPosition
	if hook.state == "Flying" then
		local alpha = math.clamp(hook.elapsed / hook.duration, 0, 1)
		local position = launcherPos:Lerp(target, alpha)
		if (target - position).Magnitude > 1e-3 then
			hook.projectile.CFrame = CFrame.lookAt(position, target) * hook.rotationOffset
		end
		-- Le câble se tend à mesure que le crochet avance.
		-- câble vivant : il ondule en S pendant que le crochet file, puis se tend
		local wave = 11 * (1 - alpha) ^ 2 * math.sin(hook.elapsed * 55)
		hook.rope.CurveSize0 = Config.GRAPPLE_ROPE_SLACK * (1 - alpha) + wave
		hook.rope.CurveSize1 = -Config.GRAPPLE_ROPE_SLACK * (1 - alpha) + wave * 0.6
		if alpha >= 1 then
			hook.state = "Attached"
			hook.length = (target - root.Position).Magnitude
			ODMFeedback.play("Impact", hook.projectile)
			ODMFeedback.shake(0.75)
			whipT = 0.2
			attachKick = true
			player:SetAttribute("ODMKick", os.clock())
			hook.rope.CurveSize0 = 0
			hook.rope.CurveSize1 = 0
			snapAt[side] = os.clock()
			pcall(function()
				require(script.Parent.ODMExtras).Flash(target, Color3.fromRGB(255, 240, 210), 5, 12, 0.18)
			end)
		end
		return false
	end
	-- Accroché : le crochet reste planté, même si la cible bouge (titan).
	local toTarget = target - launcherPos
	if toTarget.Magnitude > 1e-3 then
		hook.projectile.CFrame = CFrame.lookAt(target - toTarget.Unit * 0.2, target) * hook.rotationOffset
	end
	-- claquement du câble qui se tend à l'accroche (petite vibration qui s'amortit)
	local snapA = 0
	local snap = snapAt[side]
	if snap then
		local t = os.clock() - snap
		if t < 0.2 then
			snapA = 3 * math.exp(-t * 18) * math.sin(t * 90)
		else
			snapAt[side] = nil
		end
	end
	-- câble souple : il traîne derrière quand on tourne et prend du mou quand on se rapproche du point
	local len = toTarget.Magnitude
	if len > 1e-3 then
		local ropeDir = toTarget / len
		local v = root.AssemblyLinearVelocity
		local want = -(v - ropeDir * v:Dot(ropeDir)) * 0.07
		local downPerp = Vector3.new(0, -1, 0) + ropeDir * ropeDir.Y
		local slack = math.max(0, hook.length - len)
		want += downPerp * math.min(slack * 0.7, len * 0.25)
		local maxBend = len * 0.18
		if want.Magnitude > maxBend then
			want = want.Unit * maxBend
		end
		local b = hook.bend or Vector3.zero
		local bv = hook.bendVel or Vector3.zero
		local sdt = math.min(dt, 1 / 30)
		bv += ((want - b) * 90 - bv * 9) * sdt -- ressort un peu sous-amorti : le câble ondule légèrement
		b += bv * sdt
		b -= ropeDir * b:Dot(ropeDir)
		hook.bend = b
		hook.bendVel = bv
		local mag = b.Magnitude
		local n = if mag > 1e-3 then b / mag else ropeDir:Cross(Vector3.yAxis)
		if n.Magnitude < 1e-3 then
			n = Vector3.xAxis
		end
		n = n.Unit
		-- on oriente les deux attaches pour que la courbe du Beam parte dans la direction n
		local start = hook.rope.Attachment0
		if start then
			start.WorldCFrame = CFrame.fromMatrix(start.WorldPosition, n, ropeDir)
		end
		hook.projectileTip.WorldCFrame = CFrame.fromMatrix(target, n, ropeDir)
		local c = mag * 1.33
		hook.rope.CurveSize0 = c + snapA
		hook.rope.CurveSize1 = -c - snapA
	end
	return true
end

local function step(dt: number)
	if not hooks.Left and not hooks.Right then
		return
	end
	local _, root, humanoid = getCharacterParts()
	if not root or not humanoid then
		clearHooks()
		return
	end
	local attached: { LocalHook } = {}
	for _, side in SIDES do
		local hook = hooks[side]
		if hook and updateVisual(side, hook, root, dt) then
			table.insert(attached, hook)
		end
	end
	if #attached == 0 then
		return
	end
	if humanoid:GetState() ~= Enum.HumanoidStateType.Freefall then
		humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	end
	local wantsBoost = UserInputService:IsKeyDown(BOOST_KEY) and getGas() > 0
	setBoost(wantsBoost)

	local position = root.Position
	local velocity = root.AssemblyLinearVelocity
	-- Gravité allégée pendant le swing : les arcs sont plus longs et lisibles.
	velocity += Vector3.yAxis * Workspace.Gravity * (1 - Config.GRAPPLE_GRAVITY_SCALE) * dt

	local anchorSum = Vector3.zero
	for _, hook in attached do
		anchorSum += hook.anchor.WorldPosition
	end
	local anchorDir = anchorSum / #attached - position
	anchorDir = if anchorDir.Magnitude > 1e-3 then anchorDir.Unit else Vector3.zero

	-- Contrôle en l'air : Q/D = côtés (autour du point), Z/S = monter / descendre.
	local camera0 = Workspace.CurrentCamera
	if camera0 then
		local move = humanoid.MoveDirection
		local rightVec = camera0.CFrame.RightVector
		local lateral = move:Dot(rightVec)
		if math.abs(lateral) > 1e-3 then
			local side = rightVec - anchorDir * rightVec:Dot(anchorDir)
			velocity += side * lateral * Config.GRAPPLE_AIR_CONTROL * 2.2 * dt
			-- virage : on fait aussi tourner la vitesse elle-même (sans perdre d'élan)
			local turn = CFrame.fromAxisAngle(Vector3.yAxis, -lateral * 1.7 * dt)
			velocity = turn:VectorToWorldSpace(velocity)
		end
		-- la vitesse suit doucement la direction de la caméra (max ~1,1 rad/s)
		local flatV = Vector3.new(velocity.X, 0, velocity.Z)
		local lk = camera0.CFrame.LookVector
		local flatL = Vector3.new(lk.X, 0, lk.Z)
		if flatV.Magnitude > 8 and flatL.Magnitude > 1e-3 then
			local uv, ul = flatV.Unit, flatL.Unit
			local ang = math.atan2(uv:Cross(ul).Y, uv:Dot(ul))
			if math.abs(ang) < math.rad(100) then
				local stepA = math.clamp(ang, -1.1 * dt, 1.1 * dt)
				velocity = CFrame.fromAxisAngle(Vector3.yAxis, stepA):VectorToWorldSpace(velocity)
			end
		end
		local climb = 0
		if UserInputService:IsKeyDown(Enum.KeyCode.W) then
			climb += 1
		end
		if UserInputService:IsKeyDown(Enum.KeyCode.S) then
			climb -= 1
		end
		if climb ~= 0 then
			velocity += Vector3.yAxis * climb * Config.GRAPPLE_AIR_CONTROL * 0.9 * dt * (if wantsBoost then 1.34 else 1)
		end
	end
	-- Fouet à l'accroche : petite impulsion vers le point.
	if whipT > 0 then
		whipT -= dt
		velocity += anchorDir * WHIP_ACCEL * dt
	end
	-- Démarrage : forte traction quand on va lentement, qui laisse place au balancement une fois lancé.
	local launch = math.clamp(1 - velocity.Magnitude / 95, 0, 1)
	if humanoid.FloorMaterial ~= Enum.Material.Air then
		velocity += Vector3.yAxis * 18 -- décollage net quand on accroche depuis le sol
	end
	if attachKick then
		attachKick = false
		velocity += anchorDir * (25 + 45 * launch) -- à-coup : on est arraché vers le crochet
	end
	if launch > 0 then
		velocity += anchorDir * 420 * launch * dt
	end
	-- Traction de base (sans Espace) : le câble tire franchement vers le crochet, on ne tombe plus
	velocity += anchorDir * 140 * dt
	velocity += Vector3.yAxis * Workspace.Gravity * 0.35 * dt -- compense une partie de la chute
	-- Boost : poussée vers la visée et vers l'ancre.
	local camera = Workspace.CurrentCamera
	if wantsBoost and camera then
		local thrust = camera.CFrame.LookVector * 0.8 + anchorDir * 0.2
		if thrust.Magnitude > 1e-3 then
			velocity += thrust.Unit * Config.GRAPPLE_BOOST_THRUST * dt
		end
	end

	-- Enrouleur + contrainte du câble, crochet par crochet.
	local reel = (if wantsBoost then Config.GRAPPLE_REEL_BOOST_SPEED else Config.GRAPPLE_REEL_SPEED) + 45 * launch
	for _, hook in attached do
		hook.length = math.max(Config.GRAPPLE_MIN_ANCHOR_DISTANCE, hook.length - reel * dt)
		velocity = GrappleMath.ropeConstraint(
			position,
			velocity,
			hook.anchor.WorldPosition,
			hook.length,
			Config.GRAPPLE_ROPE_STIFFNESS
		)
	end
	root.AssemblyLinearVelocity = GrappleMath.clampMagnitude(velocity, Config.GRAPPLE_MAX_SWING_SPEED)
end

-- Les câbles répliqués par le serveur pour notre joueur sont cachés : on dessine les nôtres.
local function onRopeAdded(rope: Instance)
	if rope:IsA("Beam") and rope:GetAttribute(Tags.ATTR_OWNER) == player.UserId then
		rope.Enabled = false
	end
end

-- Vrai si au moins un crochet est planté (utilisé par la pose de vol).
function GrappleController.isAttached(): boolean
	for _, side in SIDES do
		local hook = hooks[side]
		if hook and hook.state == "Attached" then
			return true
		end
	end
	return false
end

-- Côtés accrochés (pour les poses du bras).
function GrappleController.attachedSides(): (boolean, boolean)
	local l, r = hooks.Left, hooks.Right
	return l ~= nil and l.state == "Attached", r ~= nil and r.state == "Attached"
end

function GrappleController.Init(_self: any)
	grappleFire = Remotes.get("GrappleFire")
	grappleRelease = Remotes.get("GrappleRelease")
	boostState = Remotes.get("BoostState")
end

function GrappleController.Start(_self: any)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or player:GetAttribute("MenuOpen") == true then
			return
		end
		local side = KEY_TO_SIDE[input.KeyCode]
		if side then
			fire(side)
			if not hooks[side] then
				pendingFire[side] = os.clock() + 0.25
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local side = KEY_TO_SIDE[input.KeyCode]
		if side then
			release(side)
		end
	end)
	Remotes.get("GrappleBreak").OnClientEvent:Connect(function(side: unknown)
		if side == "Left" or side == "Right" then
			retract(side)
		end
	end)
	CollectionService:GetInstanceAddedSignal(Tags.ROPE):Connect(onRopeAdded)
	for _, rope in CollectionService:GetTagged(Tags.ROPE) do
		onRopeAdded(rope)
	end
	player.CharacterAdded:Connect(clearHooks)
	player:GetAttributeChangedSignal("MenuOpen"):Connect(function()
		if player:GetAttribute("MenuOpen") then
			for _, side in SIDES do
				release(side)
			end
			clearHooks()
		end
	end)
	RunService.PreSimulation:Connect(step)
	-- Petits cercles de visée : où le grappin s'accrocherait maintenant (aide à la visée comprise),
	-- et où sont plantés les crochets gauche (bleu) et droit (orange).
	local aimGui = Instance.new("ScreenGui")
	aimGui.Name = "GrappleAimRings"
	aimGui.IgnoreGuiInset = true
	aimGui.ResetOnSpawn = false
	aimGui.Parent = player:WaitForChild("PlayerGui")
	-- deux pointes de flèche blanches : « > » = grappin gauche, « < » = grappin droit
	local function makeArrow(glyph: string): TextLabel
		local f = Instance.new("TextLabel")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Size = UDim2.fromOffset(18, 18)
		f.BackgroundTransparency = 1
		f.Font = Enum.Font.GothamBold
		f.Text = glyph
		f.TextSize = 18
		f.TextColor3 = Color3.new(1, 1, 1)
		f.TextStrokeTransparency = 0.5
		f.Visible = false
		f.Parent = aimGui
		return f
	end
	local arrows: { [string]: TextLabel } = {
		Left = makeArrow(">"),
		Right = makeArrow("<"),
	}
	local function place(ring: GuiObject, world: Vector3?, camera: Camera)
		if not world then
			ring.Visible = false
			return
		end
		local p, onScreen = camera:WorldToViewportPoint(world)
		ring.Visible = onScreen
		ring.Position = UDim2.fromOffset(p.X, p.Y)
	end
	RunService.RenderStepped:Connect(function()
		local camera = Workspace.CurrentCamera
		local character, root = getCharacterParts()
		if not camera or not character or not root then
			for _, a in arrows do
				a.Visible = false
			end
			return
		end
		local excluded: { Instance } = { character }
		local squads = Workspace:FindFirstChild("Squads")
		if squads then
			table.insert(excluded, squads)
		end
		raycastParams.FilterDescendantsInstances = excluded
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local reach = Config.GRAPPLE_MAX_DISTANCE + (camera.CFrame.Position - root.Position).Magnitude
		for side, arrow in arrows do
			local h = hooks[side :: GrappleSide]
			if h and h.state ~= "Retracting" then
				place(arrow, h.anchor.WorldPosition, camera) -- crochet planté : la flèche reste dessus
			else
				local dir = sideDirection(side, camera, ray.Direction)
				local r = Workspace:Raycast(ray.Origin, dir * reach, raycastParams)
				if not r or not r.Instance:IsA("BasePart") then
					r = assistRaycast(camera, ray.Origin, dir, reach)
				end
				local target = if r and (r.Position - root.Position).Magnitude <= Config.GRAPPLE_MAX_DISTANCE
					then r.Position
					else nil
				place(arrow, target, camera)
			end
		end
	end)
	-- Coyote time : touche gardée enfoncée, on retente le tir pendant 0,25 s (bord de toit, cible juste hors visée)
	RunService.Heartbeat:Connect(function()
		local now = os.clock()
		for key, side in KEY_TO_SIDE do
			local deadline = pendingFire[side]
			if deadline then
				if hooks[side] or now > deadline or not UserInputService:IsKeyDown(key) then
					pendingFire[side] = nil
				else
					fire(side)
				end
			end
		end
	end)
	-- Ctrl maintenu : grappins automatiques, en alternant gauche / droite vers le meilleur point devant.
	local autoNext: GrappleSide = "Left"
	local autoT = 0
	RunService.Heartbeat:Connect(function(dt: number)
		autoT -= dt
		if autoT > 0 or not UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then
			return
		end
		if UserInputService:GetFocusedTextBox() then
			return
		end
		local character, root = getCharacterParts()
		local camera = Workspace.CurrentCamera
		if not character or not root or not camera or getGas() <= 0 then
			return
		end
		local look = camera.CFrame.LookVector
		-- on relance seulement si aucun crochet n'est encore utile devant
		for _, s in SIDES do
			local h = hooks[s]
			if h and h.state ~= "Retracting" then
				local d = h.anchor.WorldPosition - root.Position
				if h.state == "Flying" or (d:Dot(look) > 20 and d.Magnitude > 22) then
					return
				end
			end
		end
		local excluded: { Instance } = { character }
		local squads = Workspace:FindFirstChild("Squads")
		if squads then
			table.insert(excluded, squads)
		end
		raycastParams.FilterDescendantsInstances = excluded
		local yawSign = if autoNext == "Left" then 1 else -1
		local best: RaycastResult? = nil
		local bestScore = -math.huge
		for _, pitch in { 6, 0, 14 } do
			for _, yaw in { 12, 28, 0, 45 } do
				local flatLook = Vector3.new(look.X, 0, look.Z)
				local basis = if flatLook.Magnitude > 0.1 then CFrame.lookAt(Vector3.zero, flatLook) else camera.CFrame.Rotation
				local dir = (basis * CFrame.Angles(math.rad(pitch), math.rad(yaw * yawSign), 0)).LookVector
				local r = Workspace:Raycast(root.Position, dir * Config.GRAPPLE_MAX_DISTANCE, raycastParams)
				if r and r.Instance:IsA("BasePart") then
					local d = r.Position - root.Position
					local score = d:Dot(look) - math.abs(yaw) * 0.3
					if d.Magnitude > 25 and score > bestScore then
						best, bestScore = r, score
					end
				end
			end
		end
		if not best then
			autoT = 0.15
			return
		end
		local side = autoNext
		local other: GrappleSide = if side == "Left" then "Right" else "Left"
		fire(side, best)
		if hooks[other] then
			task.delay(0.12, release, other)
		end
		autoNext = other
		autoT = 0.3
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.LeftControl then
			for _, s in SIDES do
				release(s)
			end
		end
	end)
end

return GrappleController
