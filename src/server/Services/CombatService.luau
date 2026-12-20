--!strict
-- T005 : coup à la nuque validé par le serveur, lames et décompte des kills.
-- Le client dit seulement « je frappe ce titan » ; le serveur vérifie la portée,
-- la cadence et les lames, puis calcule lui-même les dégâts (selon la vitesse).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local RateLimit = require(script.Parent.Parent.Util.RateLimit)
local Characters = require(script.Parent.Parent.Util.Characters)
local TitanService = require(script.Parent.TitanService)

local CombatService = {}

-- Signal (player, titan, damage, killed, weakPoint) : un coup a porté. Écouté par la mission 01 (précision).
local landedEvent = Instance.new("BindableEvent")
CombatService.SlashLanded = landedEvent.Event

local lastSlash: { [Player]: number } = {}
local lastBladeAction: { [Player]: number } = {}
local rng = Random.new()
local slashResult: RemoteEvent

local function getNumberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

-- Montre ou cache les sabres de l'équipement ODM visuel (ODMGearService).
local function showBlades(player: Player, shown: boolean)
	local character = player.Character
	if character and character:GetAttribute(Tags.ATTR_ODM_BLADES) ~= shown then
		character:SetAttribute(Tags.ATTR_ODM_BLADES, shown)
	end
end

function CombatService.refillBlades(player: Player)
	player:SetAttribute(Tags.ATTR_BLADE_DURABILITY, Config.BLADE_DURABILITY)
	player:SetAttribute(Tags.ATTR_BLADE_SETS, Config.BLADE_SETS)
	showBlades(player, true)
end

-- Use une lame. Renvoie false s'il n'y a plus rien.
local function consumeBlade(player: Player): boolean
	local durability = getNumberAttribute(player, Tags.ATTR_BLADE_DURABILITY)
	local sets = getNumberAttribute(player, Tags.ATTR_BLADE_SETS)
	if durability <= 0 then
		if sets <= 0 then
			return false
		end
		-- Changement de lames automatique.
		sets -= 1
		durability = Config.BLADE_DURABILITY
		player:SetAttribute(Tags.ATTR_BLADE_SETS, sets)
	end
	player:SetAttribute(Tags.ATTR_BLADE_DURABILITY, durability - 1)
	if durability - 1 <= 0 and sets <= 0 then
		showBlades(player, false) -- dernière lame cassée : les sabres disparaissent
	end
	return true
end

-- Lame usée jetée : tombe au sol (visible par tous) puis disparaît.
local function dropBlade(arm: BasePart)
	local blade = Instance.new("Part")
	blade.Name = "DroppedBlade"
	blade.Size = Vector3.new(0.12, 0.35, 3.2)
	blade.Material = Enum.Material.Metal
	blade.Color = Color3.fromRGB(190, 195, 205)
	blade.Reflectance = 0.2
	blade.CanQuery = false
	blade.CanTouch = false
	blade.CFrame = arm.CFrame * CFrame.new(0, -1.2, -1.4)
	blade.Parent = Workspace
	blade.AssemblyLinearVelocity = arm.AssemblyLinearVelocity
		+ arm.CFrame.RightVector * rng:NextNumber(-6, 6)
		+ Vector3.new(0, rng:NextNumber(3, 8), 0)
	blade.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-9, 9), rng:NextNumber(-9, 9), rng:NextNumber(-9, 9))
	if blade:CanSetNetworkOwnership() then
		blade:SetNetworkOwner(nil)
	end
	Debris:AddItem(blade, 8)
end

-- Touche R : sortir/rentrer les lames ("toggle") ou jeter les usées et en mettre des neuves ("eject").
local function onBladeAction(player: Player, action: unknown)
	if action ~= "toggle" and action ~= "eject" then
		return
	end
	if not RateLimit.allow(player, "BladeAction", 4, 2) then
		return
	end
	local character = player.Character
	if not character or not Characters.getAliveHumanoid(player) then
		return
	end
	local now = os.clock()
	if now - (lastBladeAction[player] or 0) < 0.6 then
		return
	end
	lastBladeAction[player] = now
	local durability = getNumberAttribute(player, Tags.ATTR_BLADE_DURABILITY)
	local sets = getNumberAttribute(player, Tags.ATTR_BLADE_SETS)
	local shown = character:GetAttribute(Tags.ATTR_ODM_BLADES) ~= false
	if action == "toggle" then
		if durability <= 0 and sets <= 0 then
			return -- plus aucune lame
		end
		-- les lames apparaissent / disparaissent quand les mains arrivent aux fourreaux (synchro avec l'anim client)
		task.delay(0.28, function()
			if player.Character == character then
				showBlades(player, not shown)
			end
		end)
		return
	end
	if sets <= 0 then
		return -- pas de paire de rechange
	end
	player:SetAttribute(Tags.ATTR_BLADE_SETS, sets - 1)
	player:SetAttribute(Tags.ATTR_BLADE_DURABILITY, Config.BLADE_DURABILITY)
	-- 0,12 s : coup sec, les lames usées tombent ; 0,5 s : mains aux fourreaux, lames neuves
	task.delay(0.12, function()
		if player.Character ~= character then
			return
		end
		if shown then
			for _, side in { "Left", "Right" } do
				local arm = character:FindFirstChild(side .. " Arm") or character:FindFirstChild(side .. "Hand")
				if arm and arm:IsA("BasePart") then
					dropBlade(arm)
				end
			end
		end
		showBlades(player, false)
	end)
	task.delay(0.5, function()
		if player.Character == character then
			showBlades(player, true) -- nouvelles lames sorties des fourreaux
		end
	end)
end

local function addKill(player: Player)
	player:SetAttribute(Tags.ATTR_KILLS, getNumberAttribute(player, Tags.ATTR_KILLS) + 1)
	local leaderstats = player:FindFirstChild("leaderstats")
	local titans = leaderstats and leaderstats:FindFirstChild("Titans")
	if titans and titans:IsA("IntValue") then
		titans.Value += 1
	end
end

local function onRequestSlash(player: Player, titan: unknown)
	if not RateLimit.allow(player, "RequestSlash", 6, 4) then
		return
	end
	if typeof(titan) ~= "Instance" or not titan:IsA("Model") then
		return
	end
	if not TitanService.isAlive(titan) then
		return
	end
	local root = Characters.getRoot(player)
	if not root or not Characters.getAliveHumanoid(player) then
		return
	end
	local character = player.Character
	if character and character:GetAttribute(Tags.ATTR_ODM_BLADES) == false then
		return -- lames rangées : pas de coup
	end
	local now = os.clock()
	if now - (lastSlash[player] or 0) < Config.SLASH_COOLDOWN then
		return
	end
	local nape = TitanService.getNape(titan)
	if not nape then
		return
	end
	local distance = (nape.Position - root.Position).Magnitude
	-- Mission 01 : certains titans ont des points faibles en plus de la nuque (parts « WeakPoint »).
	local weakPoint: BasePart? = nil
	for _, child in titan:GetChildren() do
		if child:IsA("BasePart") and child.Name == "WeakPoint" and child.Transparency < 1 then
			local d = (child.Position - root.Position).Magnitude
			if d < distance then
				distance = d
				weakPoint = child
			end
		end
	end
	if distance > Config.SLASH_RANGE + Config.SLASH_RANGE_TOLERANCE then
		return
	end
	lastSlash[player] = now
	if not consumeBlade(player) then
		slashResult:FireClient(player, 0, false)
		return
	end
	-- Dégâts calculés côté serveur, bornés : plus on arrive vite, plus ça coupe.
	local speed = math.min(root.AssemblyLinearVelocity.Magnitude, Config.SLASH_SPEED_CAP)
	local damage = math.min(Config.SLASH_BASE_DAMAGE + speed * Config.SLASH_SPEED_FACTOR, Config.SLASH_MAX_DAMAGE)
	damage = math.floor(damage * Config.TITAN_NAPE_DAMAGE_MULTIPLIER)
	if weakPoint then
		TitanService.damageWeakPoint(titan, weakPoint, damage)
		landedEvent:Fire(player, titan, damage, false, true)
		slashResult:FireClient(player, damage, false)
		return
	end
	local killed = TitanService.damageNape(titan, damage)
	if killed then
		addKill(player)
	end
	landedEvent:Fire(player, titan, damage, killed, false)
	slashResult:FireClient(player, damage, killed)
end

local function onPlayerAdded(player: Player)
	CombatService.refillBlades(player)
	player:SetAttribute(Tags.ATTR_KILLS, 0)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	local titans = Instance.new("IntValue")
	titans.Name = "Titans"
	titans.Parent = leaderstats
	leaderstats.Parent = player
	player.CharacterAdded:Connect(function()
		CombatService.refillBlades(player)
	end)
end

function CombatService.Init(_self: any)
	slashResult = Remotes.get("SlashResult")
end

function CombatService.Start(_self: any)
	Remotes.get("RequestSlash").OnServerEvent:Connect(onRequestSlash)
	Remotes.get("BladeAction").OnServerEvent:Connect(onBladeAction)
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastSlash[player] = nil
		lastBladeAction[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return CombatService
