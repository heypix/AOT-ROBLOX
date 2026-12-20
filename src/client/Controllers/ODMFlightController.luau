--!strict
-- Sensations de vol façon SNK (client, visuel seulement) :
--  * pose de vol procédurale (buste penché, jambes groupées en arrière, bras en arrière)
--    pour tous les personnages accrochés ou rapides : autres joueurs et PNJ d'escouade compris ;
--  * le joueur local s'oriente dans le sens de sa vitesse ;
--  * fumée de gaz quand un personnage boost (attribut ODMBoosting posé par le serveur) ;
--  * champ de vision qui s'élargit avec la vitesse ;
--  * viseur : vert si le point visé est à portée de grappin, rouge sinon.
-- Les poses passent par Motor6D.Transform après l'animation, donc rien n'est répliqué.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local GrappleController = require(script.Parent.GrappleController)
script.Parent.Parent:WaitForChild("Modules"):WaitForChild("ODMFeedback") -- répliqué à part : on attend
local ODMFeedback = require(script.Parent.Parent.Modules.ODMFeedback)

type Rig = {
	character: Model,
	root: BasePart,
	humanoid: Humanoid,
	motors: { [string]: Motor6D },
	weight: number,
	smoke: ParticleEmitter?,
}

local player = Players.LocalPlayer

-- Pose de vol (R15) : rotation ajoutée à chaque articulation, à poids 1.
local POSE: { [string]: CFrame } = {
	Waist = CFrame.Angles(math.rad(-18), 0, 0),
	LeftHip = CFrame.Angles(math.rad(-35), 0, math.rad(-6)),
	RightHip = CFrame.Angles(math.rad(-20), 0, math.rad(6)),
	LeftKnee = CFrame.Angles(math.rad(-55), 0, 0),
	RightKnee = CFrame.Angles(math.rad(-30), 0, 0),
	LeftShoulder = CFrame.Angles(math.rad(-35), 0, math.rad(-20)),
	RightShoulder = CFrame.Angles(math.rad(-35), 0, math.rad(20)),
}
local POSE_BLEND_SPEED = 6
local TURN_SPEED = 4 -- plus doux : le corps tourne progressivement vers la direction du vol
local FOV_BLEND_SPEED = 4
local RETICLE_SIZE = 10 -- point central
local RETICLE_GAP = 30 -- écart entre les deux crochets ( · )
local RETICLE_IDLE = Color3.fromRGB(240, 226, 196)
local RETICLE_IN_RANGE = Color3.fromRGB(120, 235, 140)
local RETICLE_OUT_OF_RANGE = Color3.fromRGB(235, 95, 80)

local ODMFlightController = {}

local rigs: { [Model]: Rig } = {}
local reticle: Frame
local reticleDot: Frame
local reticleBrackets: { TextLabel } = {}
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local function makeSmoke(root: BasePart): ParticleEmitter
	local attachment = Instance.new("Attachment")
	attachment.Name = "ODMGasVent"
	attachment.Position = Vector3.new(0, -1, 0.9) -- bas du dos, sous le moteur
	attachment.Parent = root
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "ODMGasSmoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(235, 235, 240))
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 3),
	})
	smoke.Lifetime = NumberRange.new(0.4, 0.7)
	smoke.Speed = NumberRange.new(6, 10)
	smoke.SpreadAngle = Vector2.new(15, 15)
	smoke.Rate = 70
	smoke.EmissionDirection = Enum.NormalId.Back
	smoke.Enabled = false
	smoke.Parent = attachment
	return smoke
end

local function track(character: Model)
	if rigs[character] then
		return
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not root or not root:IsA("BasePart") or not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	local motors: { [string]: Motor6D } = {}
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("Motor6D") and POSE[descendant.Name] then
			motors[descendant.Name] = descendant
		end
	end
	rigs[character] = {
		character = character,
		root = root,
		humanoid = humanoid,
		motors = motors,
		weight = 0,
		smoke = nil,
	}
	if Players:GetPlayerFromCharacter(character) == player then
		ODMFeedback.attachCharacter(root)
	end
	character.Destroying:Connect(function()
		rigs[character] = nil
	end)
end

local function untrack(character: Model)
	rigs[character] = nil
end

local function bindPlayer(other: Player)
	other.CharacterAdded:Connect(track)
	other.CharacterRemoving:Connect(untrack)
	if other.Character then
		task.spawn(track, other.Character)
	end
end

local function isFlying(rig: Rig, isLocal: boolean): boolean
	if rig.humanoid.Health <= 0 then
		return false
	end
	local hooked = if isLocal
		then GrappleController.isAttached()
		else rig.character:GetAttribute(Tags.ATTR_ODM_HOOKED) == true
	if hooked then
		return true
	end
	local airborne = rig.humanoid.FloorMaterial == Enum.Material.Air
	return airborne and rig.root.AssemblyLinearVelocity.Magnitude > Config.ODM_POSE_SPEED
end

-- Après l'animation : ajoute la pose de vol aux articulations, selon le poids.
local function applyPoses(dt: number)
	local localCharacter = player.Character
	for character, rig in rigs do
		if not character.Parent then
			continue
		end
		local isLocal = character == localCharacter
		local target = if isFlying(rig, isLocal) then 1 else 0
		rig.weight += (target - rig.weight) * math.clamp(POSE_BLEND_SPEED * dt, 0, 1)
		if rig.weight > 0.01 then
			for name, motor in rig.motors do
				motor.Transform = motor.Transform * CFrame.new():Lerp(POSE[name], rig.weight)
			end
		end
		-- Fumée de gaz quand le serveur dit que ce personnage boost.
		local boostingNow = character:GetAttribute(Tags.ATTR_ODM_BOOSTING) == true
		if boostingNow and not rig.smoke then
			rig.smoke = makeSmoke(rig.root)
		end
		if rig.smoke then
			rig.smoke.Enabled = boostingNow
		end
	end
end

-- Joueur local : s'orienter dans le sens de la vitesse, et champ de vision dynamique.
local function updateLocal(dt: number)
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local rig = character and rigs[character]
	if not camera or not rig then
		return
	end
	local velocity = rig.root.AssemblyLinearVelocity
	local speed = velocity.Magnitude
	local flying = isFlying(rig, true)
	rig.humanoid.AutoRotate = not flying
	if flying then
		local flat = Vector3.new(velocity.X, 0, velocity.Z)
		if flat.Magnitude > 2 then
			local current = rig.root.CFrame
			local goal = CFrame.lookAt(current.Position, current.Position + flat)
			rig.root.CFrame = current:Lerp(goal, math.clamp(TURN_SPEED * dt, 0, 1))
		end
	end
	local bonus = math.clamp((speed - Config.ODM_FOV_SPEED_START) / 100, 0, 1) * Config.ODM_FOV_MAX_BONUS
	local fov = Config.ODM_FOV_BASE + bonus
	if camera.CameraType ~= Enum.CameraType.Scriptable then -- cinématique en cours (T028) : on ne touche pas au champ
		camera.FieldOfView += (fov - camera.FieldOfView) * math.clamp(FOV_BLEND_SPEED * dt, 0, 1)
	end
	local boosting = rig.character:GetAttribute(Tags.ATTR_ODM_BOOSTING) == true
	ODMFeedback.update(dt, rig.humanoid, if flying then speed else 0, boosting, camera.ViewportSize)

	-- Viseur
	local mouse = UserInputService:GetMouseLocation()
	reticle.Position = UDim2.fromOffset(mouse.X, mouse.Y) -- IgnoreGuiInset : mêmes coordonnées que la souris
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	raycastParams.FilterDescendantsInstances = { rig.character }
	local reach = Config.GRAPPLE_MAX_DISTANCE + (camera.CFrame.Position - rig.root.Position).Magnitude
	local result = Workspace:Raycast(ray.Origin, ray.Direction * reach, raycastParams)
	local inRange = result ~= nil and (result.Position - rig.root.Position).Magnitude <= Config.GRAPPLE_MAX_DISTANCE
	reticleDot.BackgroundColor3 = if inRange then RETICLE_IN_RANGE else RETICLE_OUT_OF_RANGE
	for _, bracket in reticleBrackets do
		bracket.TextColor3 = if inRange then RETICLE_IN_RANGE else RETICLE_IDLE
	end
end

local function buildReticle()
	local gui = Instance.new("ScreenGui")
	gui.Name = "GrappleReticle"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	-- Viseur du HUD (docs/ui/HUD.md) : deux crochets fins et un petit point.
	reticle = Instance.new("Frame")
	reticle.AnchorPoint = Vector2.new(0.5, 0.5)
	reticle.Size = UDim2.fromOffset(RETICLE_GAP * 2, RETICLE_GAP)
	reticle.BackgroundTransparency = 1
	reticleDot = Instance.new("Frame")
	reticleDot.AnchorPoint = Vector2.new(0.5, 0.5)
	reticleDot.Position = UDim2.fromScale(0.5, 0.5)
	reticleDot.Size = UDim2.fromOffset(RETICLE_SIZE / 2, RETICLE_SIZE / 2)
	reticleDot.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = reticleDot
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.4
	stroke.Parent = reticleDot
	reticleDot.Parent = reticle
	for i, glyph in { "(", ")" } do
		local bracket = Instance.new("TextLabel")
		bracket.AnchorPoint = Vector2.new(0.5, 0.5)
		bracket.Position = UDim2.fromScale(if i == 1 then 0.2 else 0.8, 0.45)
		bracket.Size = UDim2.fromOffset(RETICLE_GAP, RETICLE_GAP)
		bracket.BackgroundTransparency = 1
		bracket.Font = Enum.Font.Garamond
		bracket.Text = glyph
		bracket.TextSize = 30
		bracket.TextColor3 = RETICLE_IDLE
		bracket.TextStrokeTransparency = 0.6
		bracket.Visible = false -- arcs retirés (Teo) : on garde le point central + les flèches des grappins
		bracket.Parent = reticle
		table.insert(reticleBrackets, bracket)
	end
	reticle.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
end

function ODMFlightController.Start(_self: any)
	buildReticle()
	ODMFeedback.build(player:WaitForChild("PlayerGui"))
	Players.PlayerAdded:Connect(bindPlayer)
	for _, other in Players:GetPlayers() do
		bindPlayer(other)
	end
	-- Les PNJ d'escouade prennent aussi la pose quand ils volent (attribut ODMHooked).
	CollectionService:GetInstanceAddedSignal(Tags.SQUAD_MEMBER):Connect(function(model: Instance)
		if model:IsA("Model") then
			track(model)
		end
	end)
	for _, model in CollectionService:GetTagged(Tags.SQUAD_MEMBER) do
		if model:IsA("Model") then
			task.spawn(track, model)
		end
	end
	RunService.PreSimulation:Connect(applyPoses)
	RunService.RenderStepped:Connect(updateLocal)
end

return ODMFlightController
