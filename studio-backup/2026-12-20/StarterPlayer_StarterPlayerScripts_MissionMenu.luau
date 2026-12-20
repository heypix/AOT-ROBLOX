--!strict
-- Accès rapide. Seul le tableau physique permet de choisir et lancer une sortie.
local player = game:GetService("Players").LocalPlayer
local input = game:GetService("UserInputService")
local remote = game:GetService("ReplicatedStorage"):WaitForChild("TeleportRequest") :: RemoteEvent
local gui = Instance.new("ScreenGui")
gui.Name = "AccesTrost"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")
local function route(board: boolean)
	if not gui.Enabled or player:GetAttribute("MenuOpen") or player:GetAttribute("InExpedition") then
		return
	end
	remote:FireServer(if board then "board" elseif player:GetAttribute("AtTraining") then "hub" else "training")
end
local function shortcut(y: number, board: boolean): TextButton
	local b = Instance.new("TextButton")
	b.Name = if board then "Tableau" else "Terrain"
	b.Size = UDim2.fromOffset(156, 34)
	b.AnchorPoint = Vector2.new(1, 0)
	b.Position = UDim2.new(1, -16, 0, y)
	b.BackgroundColor3 = Color3.fromRGB(25, 34, 30)
	b.BackgroundTransparency = 0.12
	b.TextColor3 = Color3.fromRGB(241, 218, 168)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 14
	b.BorderSizePixel = 0
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = Color3.fromRGB(170, 141, 84)
	stroke.Parent = b
	local corners = Instance.new("UICorner")
	corners.CornerRadius = UDim.new(0, 4)
	corners.Parent = b
	b.Activated:Connect(function()
		route(board)
	end)
	b.Parent = gui
	return b
end
local board = shortcut(12, true)
local terrain = shortcut(54, false)
local function refresh()
	gui.Enabled = not player:GetAttribute("MenuOpen") and not player:GetAttribute("InExpedition")
	board.Text = if input.KeyboardEnabled then "[M]   Expéditions" else "Expéditions"
	terrain.Text = (if input.KeyboardEnabled then "[T]   " else "")
		.. (if player:GetAttribute("AtTraining") then "Retour au QG" else "Entraînement")
end
for _, attr in { "InExpedition", "AtTraining", "MenuOpen" } do
	player:GetAttributeChangedSignal(attr):Connect(refresh)
end
refresh()
input.InputBegan:Connect(function(key, used)
	if used or input:GetFocusedTextBox() then
		return
	end
	if key.KeyCode == Enum.KeyCode.M then
		route(true)
	elseif key.KeyCode == Enum.KeyCode.T then
		route(false)
	end
end)
