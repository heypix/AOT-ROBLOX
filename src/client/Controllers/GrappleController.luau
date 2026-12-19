--!strict
-- T002 + T003 côté client : tir des grappins, traction, boost au gaz.
-- Le client simule la traction (fluidité) et demande l'accroche au serveur,
-- qui peut la refuser ou la couper (GrappleBreak).
-- Commandes : Q = grappin gauche, E = grappin droit (maintenir), Espace = boost.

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

type GrappleSide = Types.GrappleSide

type LocalHook = {
	part: BasePart,
	anchor: Attachment,
	rope: Beam,
}

local KEY_TO_SIDE: { [Enum.KeyCode]: GrappleSide } = {
	[Enum.KeyCode.Q] = "Left",
	[Enum.KeyCode.E] = "Right",
}
local BOOST_KEY = Enum.KeyCode.Space
local SIDES: { GrappleSide } = { "Left", "Right" }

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

local function removeHook(side: GrappleSide)
	local hook = hooks[side]
	if hook then
		hook.rope:Destroy()
		hook.anchor:Destroy()
		hooks[side] = nil
	end
	if not hooks.Left and not hooks.Right then
		setBoost(false)
	end
end

local function clearHooks()
	removeHook("Left")
	removeHook("Right")
end

local function handAttachment(root: BasePart, side: GrappleSide): Attachment
	local name = `LocalGrapple{side}`
	local existing = root:FindFirstChild(name)
	if existing and existing:IsA("Attachment") then
		return existing
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Position = Vector3.new(if side == "Left" then -1 else 1, -0.5, 0)
	attachment.Parent = root
	return attachment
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

	removeHook(side)
	local anchor = Instance.new("Attachment")
	anchor.Name = "LocalGrappleAnchor"
	anchor.WorldPosition = result.Position
	anchor.Parent = part
	anchor.WorldPosition = result.Position
	local rope = Instance.new("Beam")
	rope.Attachment0 = handAttachment(root, side)
	rope.Attachment1 = anchor
	rope.Width0 = 0.15
	rope.Width1 = 0.15
	rope.Segments = 1
	rope.FaceCamera = true
	rope.Color = ColorSequence.new(Color3.fromRGB(30, 30, 30))
	rope.Parent = root
	hooks[side] = { part = part, anchor = anchor, rope = rope }

	humanoid:ChangeState(Enum.HumanoidStateType.Freefall)
	grappleFire:FireServer(side, part, result.Position)
end

local function release(side: GrappleSide)
	if hooks[side] then
		removeHook(side)
		grappleRelease:FireServer(side)
	end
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
	local anchorSum = Vector3.zero
	local count = 0
	for _, side in SIDES do
		local hook = hooks[side]
		if hook then
			if not hook.part:IsDescendantOf(Workspace) then
				removeHook(side)
			else
				anchorSum += hook.anchor.WorldPosition
				count += 1
			end
		end
	end
	if count == 0 then
		return
	end
	local anchor = anchorSum / count
	if (anchor - root.Position).Magnitude < Config.GRAPPLE_MIN_ANCHOR_DISTANCE then
		return
	end
	local wantsBoost = UserInputService:IsKeyDown(BOOST_KEY) and getGas() > 0
	setBoost(wantsBoost)
	local speed = if wantsBoost then Config.GRAPPLE_BOOST_SPEED else Config.GRAPPLE_PULL_SPEED
	root.AssemblyLinearVelocity =
		GrappleMath.pullVelocity(root.Position, root.AssemblyLinearVelocity, anchor, speed, Config.GRAPPLE_STEER, dt)
end

-- Les câbles répliqués par le serveur pour notre joueur sont cachés : on dessine les nôtres.
local function onRopeAdded(rope: Instance)
	if rope:IsA("Beam") and rope:GetAttribute(Tags.ATTR_OWNER) == player.UserId then
		rope.Enabled = false
	end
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
			removeHook(side)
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
