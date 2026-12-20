--!strict
-- Coups à la nuque et ordres d'escouade côté client. Le client ne fait que demander.
-- Commandes : clic gauche = frapper la nuque la plus proche,
-- 1 = escouade : Suivre, 2 = escouade : Attaquer le titan visé (ou le plus proche).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)

local ODMExtras = require(script.Parent.ODMExtras)

local player = Players.LocalPlayer

local CombatController = {}

local requestSlash: RemoteEvent
local squadOrder: RemoteEvent
local bladeAction: RemoteEvent
local rDown: number? = nil -- touche R enfoncée depuis
local feedbackLabel: TextLabel
local feedbackToken = 0
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isAliveTitan(model: Instance): boolean
	return model:IsA("Model") and model:GetAttribute(Tags.ATTR_ALIVE) == true
end

local function nearestNapeInReach(root: BasePart): Model?
	local best: Model? = nil
	local bestDistance = Config.SLASH_RANGE
	for _, titan in CollectionService:GetTagged(Tags.TITAN) do
		if isAliveTitan(titan) then
			for _, part in titan:GetChildren() do
				-- La nuque, et les points faibles de certains titans (mission 01).
				if part:IsA("BasePart") and (part.Name == "Nape" or (part.Name == "WeakPoint" and part.Transparency < 1)) then
					local distance = (part.Position - root.Position).Magnitude
					if distance <= bestDistance then
						best = titan :: Model
						bestDistance = distance
					end
				end
			end
		end
	end
	return best
end

local function titanUnderMouse(): Model?
	local camera = Workspace.CurrentCamera
	if not camera then
		return nil
	end
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local excluded: { Instance } = {}
	if player.Character then
		table.insert(excluded, player.Character)
	end
	raycastParams.FilterDescendantsInstances = excluded
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 600, raycastParams)
	local model = result and result.Instance.Parent
	if model and CollectionService:HasTag(model, Tags.TITAN) and isAliveTitan(model) then
		return model :: Model
	end
	return nil
end

-- Zone affichée au sol là où l'escouade doit aller (clic molette). Visible seulement par soi.
local function showZone(position: Vector3, color: Color3)
	local ring = Instance.new("Part")
	ring.Name = "SquadZone"
	ring.Shape = Enum.PartType.Cylinder
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = color
	ring.Transparency = 0.55
	ring.Size = Vector3.new(0.15, 4, 4)
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Parent = Workspace
	local pillar = Instance.new("Part")
	pillar.Anchored = true
	pillar.CanCollide = false
	pillar.CanQuery = false
	pillar.CanTouch = false
	pillar.CastShadow = false
	pillar.Material = Enum.Material.Neon
	pillar.Color = color
	pillar.Transparency = 0.5
	pillar.Size = Vector3.new(0.3, 14, 0.3)
	pillar.CFrame = CFrame.new(position + Vector3.new(0, 7, 0))
	pillar.Parent = Workspace
	local TweenService = game:GetService("TweenService")
	TweenService:Create(ring, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.15, 16, 16),
	}):Play()
	TweenService:Create(ring, TweenInfo.new(2.5), { Transparency = 1 }):Play()
	TweenService:Create(pillar, TweenInfo.new(2.5), { Transparency = 1 }):Play()
	game:GetService("Debris"):AddItem(ring, 2.6)
	game:GetService("Debris"):AddItem(pillar, 2.6)
end

local showFeedback: (text: string, color: Color3) -> ()

-- Clic molette : on vise un titan = l'escouade l'attaque ; on vise le sol = elle va tenir la zone.
local function commandAtCursor()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local mouse = UserInputService:GetMouseLocation()
	local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
	local excluded: { Instance } = {}
	if player.Character then
		table.insert(excluded, player.Character)
	end
	local squadsFolder = Workspace:FindFirstChild("Squads")
	if squadsFolder then
		table.insert(excluded, squadsFolder)
	end
	raycastParams.FilterDescendantsInstances = excluded
	local result = Workspace:Raycast(ray.Origin, ray.Direction * 600, raycastParams)
	if not result then
		return
	end
	local node: Instance? = result.Instance
	while node and node ~= Workspace do
		if CollectionService:HasTag(node, Tags.TITAN) and isAliveTitan(node) then
			squadOrder:FireServer("Attack", node)
			showFeedback("Squad: attack that titan!", Color3.fromRGB(255, 140, 110))
			local nape = node:FindFirstChild("Nape")
			showZone(if nape and nape:IsA("BasePart") then nape.Position else result.Position, Color3.fromRGB(255, 90, 70))
			return
		end
		node = node.Parent
	end
	squadOrder:FireServer("Move", result.Position)
	showFeedback("Squad: move to position!", Color3.fromRGB(170, 230, 255))
	showZone(result.Position, Color3.fromRGB(120, 200, 255))
end

function showFeedback(text: string, color: Color3)
	feedbackToken += 1
	local token = feedbackToken
	feedbackLabel.Text = text
	feedbackLabel.TextColor3 = Color3.fromRGB(242, 238, 230) -- texte neutre (plus de couleurs vives)
	local _ = color
	feedbackLabel.Visible = true
	task.delay(1.2, function()
		if feedbackToken == token then
			feedbackLabel.Visible = false
		end
	end)
end

local function slash()
	local root = getRoot()
	if not root then
		return
	end
	local titan = nearestNapeInReach(root)
	if titan then
		requestSlash:FireServer(titan)
	end
end

local function buildFeedbackGui()
	local gui = Instance.new("ScreenGui")
	gui.Name = "CombatFeedback"
	gui.ResetOnSpawn = false
	feedbackLabel = Instance.new("TextLabel")
	feedbackLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	feedbackLabel.Position = UDim2.fromScale(0.5, 0.24)
	feedbackLabel.Size = UDim2.fromOffset(600, 28)
	feedbackLabel.BackgroundTransparency = 1
	feedbackLabel.FontFace = Font.new("rbxasset://fonts/families/Guru.json") -- police du jeu
	feedbackLabel.TextScaled = false
	feedbackLabel.TextSize = 22
	feedbackLabel.TextStrokeTransparency = 0.4
	feedbackLabel.Visible = false
	feedbackLabel.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
end

function CombatController.Init(_self: any)
	requestSlash = Remotes.get("RequestSlash")
	squadOrder = Remotes.get("SquadOrder")
	bladeAction = Remotes.get("BladeAction")
end

function CombatController.Start(_self: any)
	buildFeedbackGui()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if player:GetAttribute("MenuOpen") then
			return
		end
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.R then
			-- appui court = sortir/rentrer les lames ; appui long = jeter les lames usées
			local t = os.clock()
			rDown = t
			task.delay(0.45, function()
				if rDown == t then
					rDown = nil
					bladeAction:FireServer("eject")
					ODMExtras.BladeAnim("eject")
				end
			end)
		elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
			if player.Character and player.Character:GetAttribute(Tags.ATTR_ODM_BLADES) == false then
				return -- lames rangées
			end
			ODMExtras.SetCharging(true) -- maintenir = charger, relâcher = toupie + coup
		elseif input.UserInputType == Enum.UserInputType.MouseButton3 then
			commandAtCursor()
		elseif input.KeyCode == Enum.KeyCode.One then
			squadOrder:FireServer("Follow")
			showFeedback("Squad: follow me!", Color3.fromRGB(200, 230, 255))
		elseif input.KeyCode == Enum.KeyCode.Two then
			squadOrder:FireServer("Attack", titanUnderMouse())
			showFeedback("Squad: attack!", Color3.fromRGB(255, 200, 120))
		end
	end)
	UserInputService.InputEnded:Connect(function(input: InputObject)
		if input.KeyCode == Enum.KeyCode.R and rDown then
			rDown = nil
			bladeAction:FireServer("toggle")
			ODMExtras.BladeAnim("toggle")
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 and player:GetAttribute("ODMCharging") == true then
			ODMExtras.SetCharging(false)
			ODMExtras.Spin()
			slash()
		end
	end)
	Remotes.get("SlashResult").OnClientEvent:Connect(function(damage: unknown, killed: unknown)
		if typeof(damage) ~= "number" then
			return
		end
		if damage > 0 or killed == true then
			ODMExtras.PlaySfx("NapeHit", if killed == true then 1 else 0.7)
		end
		if killed == true then
			showFeedback("Titan down!", Color3.fromRGB(255, 220, 80))
		elseif damage > 0 then
			showFeedback(`-{damage}`, Color3.fromRGB(255, 90, 70))
		else
			showFeedback("Out of blades!", Color3.fromRGB(180, 180, 180))
		end
	end)
end

return CombatController
