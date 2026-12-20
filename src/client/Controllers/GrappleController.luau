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

local function fire(side: GrappleSide)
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
	local result = Workspace:Raycast(ray.Origin, ray.Direction * reach, raycastParams)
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
		hook.rope.CurveSize0 = Config.GRAPPLE_ROPE_SLACK * (1 - alpha)
		hook.rope.CurveSize1 = -Config.GRAPPLE_ROPE_SLACK * (1 - alpha)
		if alpha >= 1 then
			hook.state = "Attached"
			hook.length = (target - root.Position).Magnitude
			ODMFeedback.play("Impact", hook.projectile)
			ODMFeedback.shake(0.35)
			hook.rope.CurveSize0 = 0
			hook.rope.CurveSize1 = 0
		end
		return false
	end
	-- Accroché : le crochet reste planté, même si la cible bouge (titan).
	local toTarget = target - launcherPos
	if toTarget.Magnitude > 1e-3 then
		hook.projectile.CFrame = CFrame.lookAt(target - toTarget.Unit * 0.2, target) * hook.rotationOffset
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

	-- Contrôle en l'air (ZQSD/WASD, relatif à la caméra) : on tourne autour du point.
	local move = humanoid.MoveDirection
	if move.Magnitude > 1e-3 then
		local sideways = move - anchorDir * move:Dot(anchorDir)
		velocity += sideways * Config.GRAPPLE_AIR_CONTROL * dt
	end
	-- Boost : poussée vers la visée et vers l'ancre.
	local camera = Workspace.CurrentCamera
	if wantsBoost and camera then
		local thrust = camera.CFrame.LookVector * 0.5 + anchorDir * 0.5
		if thrust.Magnitude > 1e-3 then
			velocity += thrust.Unit * Config.GRAPPLE_BOOST_THRUST * dt
		end
	end

	-- Enrouleur + contrainte du câble, crochet par crochet.
	local reel = if wantsBoost then Config.GRAPPLE_REEL_BOOST_SPEED else Config.GRAPPLE_REEL_SPEED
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

function GrappleController.Init(_self: any)
	grappleFire = Remotes.get("GrappleFire")
	grappleRelease = Remotes.get("GrappleRelease")
	boostState = Remotes.get("BoostState")
end

function GrappleController.Start(_self: any)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		local side = KEY_TO_SIDE[input.KeyCode]
		if side then
			fire(side)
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
	RunService.PreSimulation:Connect(step)
end

return GrappleController
