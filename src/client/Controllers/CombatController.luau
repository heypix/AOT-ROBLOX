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

local player = Players.LocalPlayer

local CombatController = {}

local requestSlash: RemoteEvent
local squadOrder: RemoteEvent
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
			local nape = titan:FindFirstChild("Nape")
			if nape and nape:IsA("BasePart") then
				local distance = (nape.Position - root.Position).Magnitude
				if distance <= bestDistance then
					best = titan :: Model
					bestDistance = distance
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

local function showFeedback(text: string, color: Color3)
	feedbackToken += 1
	local token = feedbackToken
	feedbackLabel.Text = text
	feedbackLabel.TextColor3 = color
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
	feedbackLabel.Position = UDim2.fromScale(0.5, 0.38)
	feedbackLabel.Size = UDim2.fromOffset(400, 50)
	feedbackLabel.BackgroundTransparency = 1
	feedbackLabel.Font = Enum.Font.GothamBlack
	feedbackLabel.TextScaled = true
	feedbackLabel.TextStrokeTransparency = 0.3
	feedbackLabel.Visible = false
	feedbackLabel.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
end

function CombatController.Init(_self: any)
	requestSlash = Remotes.get("RequestSlash")
	squadOrder = Remotes.get("SquadOrder")
end

function CombatController.Start(_self: any)
	buildFeedbackGui()
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			slash()
		elseif input.KeyCode == Enum.KeyCode.One then
			squadOrder:FireServer("Follow")
			showFeedback("Escouade : suivez-moi !", Color3.fromRGB(200, 230, 255))
		elseif input.KeyCode == Enum.KeyCode.Two then
			squadOrder:FireServer("Attack", titanUnderMouse())
			showFeedback("Escouade : à l'attaque !", Color3.fromRGB(255, 200, 120))
		end
	end)
	Remotes.get("SlashResult").OnClientEvent:Connect(function(damage: unknown, killed: unknown)
		if typeof(damage) ~= "number" then
			return
		end
		if killed == true then
			showFeedback("Titan abattu !", Color3.fromRGB(255, 220, 80))
		elseif damage > 0 then
			showFeedback(`-{damage}`, Color3.fromRGB(255, 90, 70))
		else
			showFeedback("Plus de lames !", Color3.fromRGB(180, 180, 180))
		end
	end)
end

return CombatController
