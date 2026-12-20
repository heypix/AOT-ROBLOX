--!strict
-- Escouade de PNJ : chaque joueur reçoit 3 membres qui le suivent et attaquent les titans.
-- Ordres (prototype) : Suivre / Attaquer ma cible. Tout est décidé par le serveur.
-- Les membres « volent » de façon cinématique (root ancrée déplacée par le serveur),
-- ce qui est plus simple et plus fiable qu'une vraie physique de grappin pour des PNJ.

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

type Member = {
	data: SquadMemberData,
	slot: number,
	model: Model?,
	humanoid: Humanoid?,
	root: BasePart?,
	rope: Beam?,
	ropeTarget: Attachment?,
	downed: boolean,
	zipping: boolean,
	target: Model?,
	lastSlash: number,
	thinkIn: number,
	connections: { RBXScriptConnection },
}

type Squad = {
	owner: Player,
	folder: Folder,
	members: { Member },
	order: SquadOrder,
	orderTarget: Model?,
}

-- Formation derrière le joueur : gauche, centre, droite.
local SLOT_OFFSETS = {
	Vector3.new(-6, 0, 7),
	Vector3.new(0, 0, 10),
	Vector3.new(6, 0, 7),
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

local SquadService = {}

local squads: { [Player]: Squad } = {}
local squadsFolder: Folder
local rng = Random.new()

local function zipSpeed(member: Member): number
	return Config.SQUAD_ZIP_BASE_SPEED + member.data.stats.agility * Config.SQUAD_ZIP_AGILITY_FACTOR
end

local function slashDamage(member: Member): number
	return Config.SQUAD_SLASH_BASE_DAMAGE + member.data.stats.attack * Config.SQUAD_SLASH_ATTACK_FACTOR
end

local function setAnchored(member: Member, anchored: boolean)
	local root = member.root
	if not root or root.Anchored == anchored then
		return
	end
	root.Anchored = anchored
	if not anchored and root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil) -- le serveur simule les PNJ
	end
end

local function setRope(member: Member, part: BasePart?)
	local rope = member.rope
	local ropeTarget = member.ropeTarget
	if not rope or not ropeTarget then
		return
	end
	if part then
		ropeTarget.Parent = part
		rope.Enabled = true
	else
		rope.Enabled = false
		ropeTarget.Parent = nil
	end
end

local function makeNameTag(member: Member, head: BasePart)
	local info = SquadData.CLASS_INFO[member.data.class]
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(160, 24)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 120
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextStrokeTransparency = 0.4
	label.TextColor3 = RARITY_COLORS[member.data.rarity]
	label.Text = `{member.data.name} · {info.label}`
	label.Parent = gui
	gui.Parent = head
end

local despawnMember: (member: Member) -> ()
local spawnMember: (squad: Squad, member: Member) -> ()

local function onMemberDied(squad: Squad, member: Member)
	member.downed = true
	setRope(member, nil)
	local model = member.model
	task.delay(3, function()
		if model and member.model == model then
			despawnMember(member)
		end
	end)
	-- Prototype : un membre tombé est « blessé » puis revient après un délai.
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
	if member.ropeTarget then
		member.ropeTarget:Destroy()
	end
	if member.model then
		member.model:Destroy()
	end
	member.model = nil
	member.humanoid = nil
	member.root = nil
	member.rope = nil
	member.ropeTarget = nil
	member.zipping = false
	member.target = nil
end

function spawnMember(squad: Squad, member: Member)
	despawnMember(member)
	local ownerRoot = Characters.getRoot(squad.owner)
	local origin = if ownerRoot then ownerRoot.Position else Vector3.new(0, 5, 0)

	local description = Instance.new("HumanoidDescription")
	local color = CLASS_COLORS[member.data.class]
	description.TorsoColor = color
	description.LeftArmColor = color
	description.RightArmColor = color
	description.LeftLegColor = Color3.fromRGB(60, 50, 40)
	description.RightLegColor = Color3.fromRGB(60, 50, 40)
	description.HeadColor = Color3.fromRGB(230, 190, 160)
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescriptionAsync(description, Enum.HumanoidRigType.R15)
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

	-- Câble visuel quand le membre vole vers un titan.
	local handAttachment = Instance.new("Attachment")
	handAttachment.Name = "RopeOrigin"
	handAttachment.Parent = root
	local ropeTarget = Instance.new("Attachment")
	ropeTarget.Name = `SquadRope{squad.owner.UserId}`
	local rope = Instance.new("Beam")
	rope.Attachment0 = handAttachment
	rope.Attachment1 = ropeTarget
	rope.Width0 = 0.12
	rope.Width1 = 0.12
	rope.Segments = 1
	rope.FaceCamera = true
	rope.Color = ColorSequence.new(Color3.fromRGB(40, 40, 40))
	rope.Enabled = false
	rope.Parent = root

	member.model = model
	member.humanoid = humanoid
	member.root = root
	member.rope = rope
	member.ropeTarget = ropeTarget
	member.downed = false
	member.zipping = false
	member.thinkIn = 0

	local spawnOffset = SLOT_OFFSETS[member.slot] or Vector3.zero
	model:PivotTo(CFrame.new(origin + spawnOffset + Vector3.new(0, 3, 0)))
	CollectionService:AddTag(model, Tags.SQUAD_MEMBER)
	model.Parent = squad.folder
	ODMGearService.equip(model) -- même équipement ODM visuel que les joueurs
	setAnchored(member, false)
	if root:CanSetNetworkOwnership() then
		root:SetNetworkOwner(nil)
	end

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
			downed = false,
			zipping = false,
			lastSlash = 0,
			thinkIn = 0,
			connections = {},
		})
	end
	player:SetAttribute(Tags.ATTR_ORDER, squad.order)
	return squad
end

-- Déplacement cinématique vers `goal`. Renvoie true une fois arrivé.
local function zipToward(member: Member, goal: Vector3, dt: number, arriveDistance: number): boolean
	local root = member.root
	if not root then
		return false
	end
	setAnchored(member, true)
	if not member.zipping and member.model then
		member.model:SetAttribute(Tags.ATTR_ODM_HOOKED, true) -- pose de vol côté clients
	end
	member.zipping = true
	local position = root.Position
	local offset = goal - position
	local distance = offset.Magnitude
	if distance <= arriveDistance then
		return true
	end
	local step = math.min(zipSpeed(member) * dt, distance)
	local newPosition = position + offset / distance * step
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local look = if flat.Magnitude > 0.1 then newPosition + flat else newPosition + root.CFrame.LookVector
	root.CFrame = CFrame.lookAt(newPosition, look)
	return false
end

local function pickTarget(squad: Squad, member: Member, ownerRoot: BasePart): Model?
	local ordered = squad.orderTarget
	if ordered and TitanService.isAlive(ordered) then
		return ordered
	end
	squad.orderTarget = nil
	local current = member.target
	if current and TitanService.isAlive(current) then
		return current
	end
	return TitanService.findNearest(ownerRoot.Position, Config.SQUAD_ATTACK_SEARCH_RANGE)
end

local function updateMember(squad: Squad, member: Member, ownerRoot: BasePart, ownerHumanoid: Humanoid, dt: number)
	local root = member.root
	local humanoid = member.humanoid
	if member.downed or not root or not humanoid then
		return
	end

	member.thinkIn -= dt
	local think = member.thinkIn <= 0
	if think then
		member.thinkIn = Config.SQUAD_THINK_INTERVAL
		member.target = if squad.order == "Attack" then pickTarget(squad, member, ownerRoot) else nil
	end

	local target = member.target
	local nape = if target then TitanService.getNape(target) else nil
	if target and nape and TitanService.isAlive(target) then
		-- Attaque : se placer derrière la nuque et frapper.
		local attackPoint = nape.CFrame:PointToWorldSpace(Vector3.new(0, 1, nape.Size.Z / 2 + 2.5))
		setRope(member, nape)
		if zipToward(member, attackPoint, dt, Config.SQUAD_SLASH_RANGE * 0.5) then
			root.CFrame = CFrame.lookAt(root.Position, nape.Position)
			local now = os.clock()
			local cooldown = Config.SQUAD_SLASH_COOLDOWN * (1.2 - member.data.stats.agility / 250)
			if now - member.lastSlash >= cooldown then
				member.lastSlash = now
				TitanService.damageNape(target, slashDamage(member))
			end
		end
		return
	end

	-- Suivre : formation derrière le joueur.
	setRope(member, nil)
	local slotOffset = SLOT_OFFSETS[member.slot] or Vector3.zero
	local _, ownerYaw = ownerRoot.CFrame:ToOrientation()
	local yawOnly = CFrame.new(ownerRoot.Position) * CFrame.Angles(0, ownerYaw, 0)
	local goal = yawOnly:PointToWorldSpace(slotOffset)
	local distance = (goal - root.Position).Magnitude
	local ownerInAir = ownerHumanoid.FloorMaterial == Enum.Material.Air
	if member.zipping then
		local arrived = zipToward(member, goal, dt, 3)
		if arrived and not ownerInAir then
			member.zipping = false
			if member.model then
				member.model:SetAttribute(Tags.ATTR_ODM_HOOKED, false)
			end
			setAnchored(member, false)
		end
	elseif distance > Config.SQUAD_FOLLOW_ZIP_DISTANCE or (ownerInAir and distance > 15) then
		zipToward(member, goal, dt, 3)
	elseif think then
		setAnchored(member, false)
		humanoid:MoveTo(goal)
	end
end

local function onSquadOrder(player: Player, order: unknown, titan: unknown)
	if not RateLimit.allow(player, "SquadOrder", Config.SQUAD_ORDER_RATE_PER_SECOND, 4) then
		return
	end
	if order ~= "Follow" and order ~= "Attack" then
		return
	end
	local squad = squads[player]
	local ownerRoot = Characters.getRoot(player)
	if not squad or not ownerRoot then
		return
	end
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
		else
			target = TitanService.findNearest(ownerRoot.Position, Config.SQUAD_ATTACK_SEARCH_RANGE)
		end
	end
	squad.order = order :: SquadOrder
	squad.orderTarget = target
	player:SetAttribute(Tags.ATTR_ORDER, squad.order)
	for _, member in squad.members do
		member.thinkIn = 0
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
	-- On attend que le personnage soit placé, puis l'escouade (re)apparaît à côté.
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
	RunService.Heartbeat:Connect(function(dt: number)
		for player, squad in squads do
			local ownerRoot = Characters.getRoot(player)
			local ownerHumanoid = Characters.getAliveHumanoid(player)
			if ownerRoot and ownerHumanoid then
				for _, member in squad.members do
					updateMember(squad, member, ownerRoot, ownerHumanoid, dt)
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
			setRope(member, nil)
			member.zipping = false
			member.target = nil
			local offset = SLOT_OFFSETS[member.slot] or Vector3.zero
			model:PivotTo(origin * CFrame.new(offset + Vector3.new(0, 3, 0)))
			if member.root then
				member.root.AssemblyLinearVelocity = Vector3.zero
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
