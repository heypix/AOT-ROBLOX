--!strict
-- Téléportation vers le terrain d'entraînement et retour (appelée depuis le menu d'expédition).
-- Cible : une Part nommée "TrainingSpawn" dans Workspace si elle existe, sinon "Zone de départ" de ODM_Test_Map.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local services = game:GetService("ServerScriptService").Server.Services
local ODMService = require(services.ODMService)
local SquadService = require(services.SquadService)
local remote = Instance.new("RemoteEvent")
remote.Name = "TeleportRequest"
remote.Parent = ReplicatedStorage

local COOLDOWN = 2
local last: { [Player]: number } = {}

local function trainingTarget(): CFrame?
	local part = Workspace:FindFirstChild("TrainingSpawn", true)
	if not part then
		local map = Workspace:FindFirstChild("ODM_Test_Map")
		part = map and map:FindFirstChild("Zone de départ")
	end
	if part and part:IsA("BasePart") then
		return part.CFrame + Vector3.new(0, part.Size.Y * 0.5 + 4, 0)
	end
	return nil
end

local function hubTarget(): CFrame
	local spawnPart = Workspace:FindFirstChildWhichIsA("SpawnLocation")
	if spawnPart then
		return spawnPart.CFrame + Vector3.new(0, 5, 0)
	end
	return CFrame.new(0, 10, 0)
end

local function boardTarget(): CFrame?
	local qg = Workspace:FindFirstChild("QG_Trost")
	local desk = qg and qg:FindFirstChild("Expeditions")
	local zone = desk and desk:FindFirstChild("MissionZone")
	if zone and zone:IsA("BasePart") then
		return zone.CFrame * CFrame.new(0, 3.8, 1)
	end
	return nil
end
remote.OnServerEvent:Connect(function(player: Player, destination: unknown)
	if destination ~= "training" and destination ~= "hub" and destination ~= "board" then
		return
	end
	if player:GetAttribute("InExpedition") then
		return
	end
	local now = os.clock()
	if now - (last[player] or -COOLDOWN) < COOLDOWN then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if not character or not root or not root:IsA("BasePart") or not hum or hum.Health <= 0 then
		return
	end
	last[player] = now
	local target = if destination == "training"
		then trainingTarget()
		elseif destination == "board" then boardTarget()
		else hubTarget()
	if not target then
		return
	end
	ODMService.prepareTeleport(player)
	character:PivotTo(target)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	SquadService.teleport(player, target)
	player:SetAttribute("AtTraining", destination == "training")
end)
local function track(player: Player)
	player.CharacterAdded:Connect(function()
		player:SetAttribute("AtTraining", false)
	end)
end
Players.PlayerAdded:Connect(track)
for _, player in Players:GetPlayers() do
	track(player)
end
Players.PlayerRemoving:Connect(function(player: Player)
	last[player] = nil
end)
