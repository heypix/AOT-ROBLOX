--!strict
-- T002 + T003 : équipement de manœuvre côté serveur.
-- Le client simule la traction pour la fluidité ; le serveur valide chaque accroche
-- (distance, ligne de vue, gaz), possède la réserve de gaz et coupe les câbles.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local GrappleMath = require(ReplicatedStorage.Shared.Modules.GrappleMath)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local RateLimit = require(script.Parent.Parent.Util.RateLimit)
local Characters = require(script.Parent.Parent.Util.Characters)
local CombatService = require(script.Parent.CombatService)

type GrappleSide = Types.GrappleSide

type Hook = {
	part: BasePart,
	anchorAttachment: Attachment,
	rope: Beam,
}

type State = {
	gas: number,
	boosting: boolean,
	hooks: { [GrappleSide]: Hook? },
	lastSamplePosition: Vector3?,
	suspicion: number,
}

local SIDES: { GrappleSide } = { "Left", "Right" }
local SUPPLY_CHECK_INTERVAL = 0.5
local SPEED_CHECK_INTERVAL = 1
local MAX_PLAUSIBLE_SPEED = Config.GRAPPLE_MAX_SWING_SPEED * 1.5 + 50

local ODMService = {}

local states: { [Player]: State } = {}
local grappleBreak: RemoteEvent

local function isSide(value: unknown): boolean
	return value == "Left" or value == "Right"
end

local function setGas(player: Player, state: State, gas: number)
	state.gas = math.clamp(gas, 0, Config.GAS_MAX)
	player:SetAttribute(Tags.ATTR_GAS, math.floor(state.gas + 0.5))
end

local function getHandAttachment(root: BasePart, side: GrappleSide): Attachment
	local name = `Grapple{side}`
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

local function destroyHook(hook: Hook)
	hook.rope:Destroy()
	hook.anchorAttachment:Destroy()
end

local function releaseHook(player: Player, state: State, side: GrappleSide, notifyClient: boolean)
	local hook = state.hooks[side]
	if not hook then
		return
	end
	state.hooks[side] = nil
	destroyHook(hook)
	if notifyClient then
		grappleBreak:FireClient(player, side)
	end
end

local function releaseAll(player: Player, state: State, notifyClient: boolean)
	for _, side in SIDES do
		releaseHook(player, state, side, notifyClient)
	end
	state.boosting = false
end

local function hasHook(state: State): boolean
	return state.hooks.Left ~= nil or state.hooks.Right ~= nil
end

local function onGrappleFire(player: Player, side: unknown, part: unknown, worldPoint: unknown)
	if not RateLimit.allow(player, "GrappleFire", Config.GRAPPLE_RATE_PER_SECOND, 4) then
		return
	end
	-- 1. Types
	if not isSide(side) then
		return
	end
	if typeof(part) ~= "Instance" or not part:IsA("BasePart") then
		return
	end
	if typeof(worldPoint) ~= "Vector3" or not GrappleMath.isFiniteVector(worldPoint) then
		return
	end
	local grappleSide = side :: GrappleSide
	-- 2. État du joueur
	local state = states[player]
	local character = player.Character
	local root = Characters.getRoot(player)
	if not state or not character or not root or not Characters.getAliveHumanoid(player) then
		return
	end
	if state.gas <= 0 then
		grappleBreak:FireClient(player, grappleSide)
		return
	end
	-- 3. La cible est dans le monde, pas sur soi
	if not part:IsDescendantOf(Workspace) or part:IsDescendantOf(character) then
		return
	end
	-- 4. Vraisemblance : distance, point sur la part, ligne de vue
	local distance = (worldPoint - root.Position).Magnitude
	if distance > Config.GRAPPLE_MAX_DISTANCE + Config.GRAPPLE_DISTANCE_TOLERANCE then
		grappleBreak:FireClient(player, grappleSide)
		return
	end
	local isTitanPart = part.Parent ~= nil and CollectionService:HasTag(part.Parent, Tags.TITAN)
	local margin = if isTitanPart then 8 else 3
	if not GrappleMath.isPointNearBox(worldPoint, part.CFrame, part.Size, margin) then
		grappleBreak:FireClient(player, grappleSide)
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = Workspace:Raycast(root.Position, worldPoint - root.Position, params)
	if result and result.Instance ~= part and (result.Position - worldPoint).Magnitude > 6 then
		-- Un autre objet bloque le câble.
		grappleBreak:FireClient(player, grappleSide)
		return
	end

	-- Accepté : on (re)place le câble, visible par tout le monde.
	releaseHook(player, state, grappleSide, false)
	local anchorAttachment = Instance.new("Attachment")
	anchorAttachment.Name = `Anchor{player.UserId}{grappleSide}`
	local localPoint = part.CFrame:PointToObjectSpace(worldPoint)
	local half = part.Size / 2
	anchorAttachment.Position = Vector3.new(
		math.clamp(localPoint.X, -half.X, half.X),
		math.clamp(localPoint.Y, -half.Y, half.Y),
		math.clamp(localPoint.Z, -half.Z, half.Z)
	)
	anchorAttachment.Parent = part

	local rope = Instance.new("Beam")
	rope.Name = "GrappleRope"
	rope.Attachment0 = getHandAttachment(root, grappleSide)
	rope.Attachment1 = anchorAttachment
	rope.Width0 = 0.15
	rope.Width1 = 0.15
	rope.Segments = 1
	rope.FaceCamera = true
	rope.Color = ColorSequence.new(Color3.fromRGB(40, 40, 40))
	rope:SetAttribute(Tags.ATTR_OWNER, player.UserId)
	rope:SetAttribute(Tags.ATTR_SIDE, grappleSide)
	CollectionService:AddTag(rope, Tags.ROPE)
	rope.Parent = root

	state.hooks[grappleSide] = { part = part, anchorAttachment = anchorAttachment, rope = rope }
end

local function onGrappleRelease(player: Player, side: unknown)
	if not RateLimit.allow(player, "GrappleRelease", Config.GRAPPLE_RATE_PER_SECOND, 4) then
		return
	end
	if not isSide(side) then
		return
	end
	local state = states[player]
	if state then
		releaseHook(player, state, side :: GrappleSide, false)
	end
end

local function onBoostState(player: Player, active: unknown)
	if not RateLimit.allow(player, "BoostState", 10, 6) then
		return
	end
	if typeof(active) ~= "boolean" then
		return
	end
	local state = states[player]
	if state then
		state.boosting = active
	end
end

local function onCharacterAdded(player: Player)
	local state = states[player]
	if not state then
		return
	end
	releaseAll(player, state, false)
	setGas(player, state, Config.GAS_MAX)
	state.lastSamplePosition = nil
	state.suspicion = 0
end

local function onPlayerAdded(player: Player)
	local state: State = { gas = Config.GAS_MAX, boosting = false, hooks = {}, suspicion = 0 }
	states[player] = state
	setGas(player, state, Config.GAS_MAX)
	player.CharacterAdded:Connect(function()
		onCharacterAdded(player)
	end)
end

local function onPlayerRemoving(player: Player)
	local state = states[player]
	if state then
		releaseAll(player, state, false)
	end
	states[player] = nil
end

-- Attributs vus par tous les clients (pose de vol, fumée de gaz), mis à jour seulement s'ils changent.
local function publishFlightState(player: Player, state: State)
	local character = player.Character
	if not character then
		return
	end
	local hooked = hasHook(state)
	local boostingNow = hooked and state.boosting and state.gas > 0
	if character:GetAttribute(Tags.ATTR_ODM_HOOKED) ~= hooked then
		character:SetAttribute(Tags.ATTR_ODM_HOOKED, hooked)
	end
	if character:GetAttribute(Tags.ATTR_ODM_BOOSTING) ~= boostingNow then
		character:SetAttribute(Tags.ATTR_ODM_BOOSTING, boostingNow)
	end
end

local function updateHooks(dt: number)
	for player, state in states do
		publishFlightState(player, state)
		if not hasHook(state) then
			continue
		end
		local root = Characters.getRoot(player)
		if not root or not Characters.getAliveHumanoid(player) then
			releaseAll(player, state, true)
			continue
		end
		-- Consommation de gaz
		local cost = Config.GAS_GRAPPLE_COST_PER_SECOND
		if state.boosting then
			cost += Config.GAS_BOOST_COST_PER_SECOND
		end
		setGas(player, state, state.gas - cost * dt)
		if state.gas <= 0 then
			releaseAll(player, state, true)
			continue
		end
		-- Câbles dont la cible a disparu ou est hors de portée
		for _, side in SIDES do
			local hook = state.hooks[side]
			if hook then
				local gone = not hook.part:IsDescendantOf(Workspace) or hook.anchorAttachment.Parent == nil
				local tooFar = not gone
					and (hook.anchorAttachment.WorldPosition - root.Position).Magnitude
						> Config.GRAPPLE_MAX_DISTANCE * 1.5
				if gone or tooFar then
					releaseHook(player, state, side, true)
				end
			end
		end
	end
end

local function supplyLoop()
	while true do
		task.wait(SUPPLY_CHECK_INTERVAL)
		local crates = CollectionService:GetTagged(Tags.SUPPLY)
		for player, state in states do
			local root = Characters.getRoot(player)
			if not root then
				continue
			end
			for _, crate in crates do
				if crate:IsA("BasePart") and (crate.Position - root.Position).Magnitude <= Config.SUPPLY_RANGE then
					setGas(player, state, Config.GAS_MAX)
					CombatService.refillBlades(player)
					break
				end
			end
		end
	end
end

-- Anti-triche léger : on note les déplacements impossibles (on ne punit pas encore).
local function speedCheckLoop()
	while true do
		task.wait(SPEED_CHECK_INTERVAL)
		for player, state in states do
			local root = Characters.getRoot(player)
			if not root then
				continue
			end
			local last = state.lastSamplePosition
			state.lastSamplePosition = root.Position
			if last then
				local speed = (root.Position - last).Magnitude / SPEED_CHECK_INTERVAL
				if speed > MAX_PLAUSIBLE_SPEED then
					state.suspicion += 1
					if state.suspicion % 5 == 0 then
						warn(`[ODMService] vitesse suspecte pour {player.Name} : {math.floor(speed)} studs/s`)
					end
				end
			end
		end
	end
end

-- Avant une téléportation (missions) : coupe les câbles et remplit le gaz.
function ODMService.prepareTeleport(player: Player)
	local state = states[player]
	if not state then
		return
	end
	releaseAll(player, state, true)
	setGas(player, state, Config.GAS_MAX)
	state.lastSamplePosition = nil
end

function ODMService.Init(_self: any)
	grappleBreak = Remotes.get("GrappleBreak")
end

function ODMService.Start(_self: any)
	Remotes.get("GrappleFire").OnServerEvent:Connect(onGrappleFire)
	Remotes.get("GrappleRelease").OnServerEvent:Connect(onGrappleRelease)
	Remotes.get("BoostState").OnServerEvent:Connect(onBoostState)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
		if player.Character then
			onCharacterAdded(player)
		end
	end
	RunService.Heartbeat:Connect(updateHooks)
	task.spawn(supplyLoop)
	task.spawn(speedCheckLoop)
end

return ODMService
