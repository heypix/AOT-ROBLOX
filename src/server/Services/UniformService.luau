--!strict
-- UniformService : tenue Roblox (vêtements classiques du catalogue) pour les joueurs et les bots.
-- Fonctionne sur le rig R6 (Shirt/Pants classiques ; les vêtements 3D « layered » exigent du R15).

local Players = game:GetService("Players")

local UniformService = {}

-- IDs catalogue (vêtements classiques). Changer ici pour changer la tenue de tout le monde.
UniformService.SHIRT = 133467906025352 -- haut uniforme d'éclaireur
UniformService.PANTS = 111275110616579 -- pantalon assorti

-- Pour les bots : à appeler sur la HumanoidDescription avant de créer le modèle.
function UniformService.dress(description: HumanoidDescription)
	description.Shirt = UniformService.SHIRT
	description.Pants = UniformService.PANTS
end

-- Pour un personnage déjà dans le jeu.
function UniformService.apply(model: Model)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid or not humanoid:IsDescendantOf(workspace) then
		return
	end
	local ok, desc = pcall(function()
		return humanoid:GetAppliedDescription()
	end)
	if not ok or not desc then
		return
	end
	if desc.Shirt == UniformService.SHIRT and desc.Pants == UniformService.PANTS then
		return
	end
	UniformService.dress(desc)
	local applied, err = pcall(function()
		humanoid:ApplyDescription(desc)
	end)
	if not applied then
		warn(`[UniformService] tenue non appliquée : {err}`)
	end
end

-- Nom au-dessus du joueur, dans la police du jeu (remplace le nom Roblox par défaut).
local NAME_FONT = Font.new("rbxasset://fonts/families/Guru.json")
local function nameTag(character: Model)
	local player = Players:GetPlayerFromCharacter(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local head = character:FindFirstChild("Head")
	if not player or not humanoid or not head then
		return
	end
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	local old = head:FindFirstChild("NameTag")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "NameTag"
	gui.Size = UDim2.fromOffset(160, 24)
	gui.StudsOffset = Vector3.new(0, 2.2, 0)
	gui.MaxDistance = 120
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = NAME_FONT
	label.TextScaled = true
	label.TextStrokeTransparency = 0.4
	label.TextColor3 = Color3.fromRGB(242, 238, 230)
	label.Text = player.DisplayName
	label.Parent = gui
	gui.Parent = head
end

local function onCharacter(character: Model)
	if not character:WaitForChild("Humanoid", 10) then
		return
	end
	character:WaitForChild("Head", 10)
	task.wait(0.3)
	if character.Parent then
		UniformService.apply(character)
		nameTag(character)
	end
end

function UniformService.Init(_self: any) end

function UniformService.Start(_self: any)
	local function onPlayer(player: Player)
		player.CharacterAppearanceLoaded:Connect(onCharacter)
		if player.Character then
			task.spawn(onCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, p in Players:GetPlayers() do
		onPlayer(p)
	end
end

return UniformService
