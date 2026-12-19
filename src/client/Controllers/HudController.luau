--!strict
-- HUD minimal du prototype : gaz, lames, vie, ordre et état de l'escouade.
-- Affichage seulement : tout vient d'attributs posés par le serveur.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local SquadData = require(ReplicatedStorage.Shared.Modules.SquadData)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)

local REFRESH_INTERVAL = 0.1
local ORDER_LABELS: { [string]: string } = { Follow = "Suivre", Attack = "Attaquer" }
local CONTROLS_TEXT = "Q / E : grappins (maintenir)   Espace : boost   Clic : frapper la nuque\n"
	.. "1 : escouade Suivre   2 : escouade Attaquer   Caisse verte : recharge gaz + lames"

local player = Players.LocalPlayer

local HudController = {}

type Bar = { fill: Frame, label: TextLabel }

local gasBar: Bar
local healthBar: Bar
local bladesLabel: TextLabel
local squadLabel: TextLabel

local function makeText(parent: Instance, position: UDim2, size: UDim2): TextLabel
	local label = Instance.new("TextLabel")
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.Parent = parent
	return label
end

local function makeBar(parent: Instance, y: number, color: Color3): Bar
	local back = Instance.new("Frame")
	back.Position = UDim2.fromOffset(0, y)
	back.Size = UDim2.new(1, 0, 0, 18)
	back.BackgroundColor3 = Color3.fromRGB(25, 25, 25)
	back.BackgroundTransparency = 0.3
	back.BorderSizePixel = 0
	back.Parent = parent
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	local label = makeText(back, UDim2.fromOffset(6, 1), UDim2.new(1, -6, 1, 0))
	label.TextSize = 14
	return { fill = fill, label = label }
end

local function setBar(bar: Bar, text: string, ratio: number)
	bar.fill.Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1)
	bar.label.Text = text
end

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function build()
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	gui.ResetOnSpawn = false

	local panel = Instance.new("Frame")
	panel.Position = UDim2.new(0, 16, 1, -230)
	panel.Size = UDim2.fromOffset(280, 214)
	panel.BackgroundTransparency = 1
	panel.Parent = gui

	healthBar = makeBar(panel, 0, Color3.fromRGB(190, 50, 50))
	gasBar = makeBar(panel, 24, Color3.fromRGB(90, 160, 220))
	bladesLabel = makeText(panel, UDim2.fromOffset(0, 48), UDim2.new(1, 0, 0, 20))
	squadLabel = makeText(panel, UDim2.fromOffset(0, 74), UDim2.new(1, 0, 0, 140))

	local controls = makeText(gui, UDim2.new(0.5, -320, 0, 8), UDim2.fromOffset(640, 40))
	controls.TextSize = 14
	controls.TextXAlignment = Enum.TextXAlignment.Center
	controls.Text = CONTROLS_TEXT

	gui.Parent = player:WaitForChild("PlayerGui")
end

local function refresh()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		setBar(healthBar, `Vie {math.floor(humanoid.Health)}`, humanoid.Health / humanoid.MaxHealth)
	end
	local gas = numberAttribute(player, Tags.ATTR_GAS)
	setBar(gasBar, `Gaz {gas}`, gas / Config.GAS_MAX)
	bladesLabel.Text = `Lames {numberAttribute(player, Tags.ATTR_BLADE_DURABILITY)}/{Config.BLADE_DURABILITY}`
		.. `   Recharges {numberAttribute(player, Tags.ATTR_BLADE_SETS)}`

	local order = player:GetAttribute(Tags.ATTR_ORDER)
	local lines = { `Escouade · ordre : {ORDER_LABELS[order :: any] or "?"}` }
	local squads = Workspace:FindFirstChild("Squads")
	local mine = squads and squads:FindFirstChild(tostring(player.UserId))
	if mine then
		for _, model in mine:GetChildren() do
			local memberHumanoid = model:FindFirstChildOfClass("Humanoid")
			local class = model:GetAttribute(Tags.ATTR_MEMBER_CLASS)
			local info = SquadData.CLASS_INFO[class :: any]
			local classLabel = if info then info.label else "?"
			local status = if memberHumanoid and memberHumanoid.Health > 0
				then `{math.floor(memberHumanoid.Health)} PV`
				else "blessé"
			table.insert(lines, `• {model.Name} ({classLabel}) : {status}`)
		end
	end
	squadLabel.Text = table.concat(lines, "\n")
end

function HudController.Start(_self: any)
	build()
	while true do
		refresh()
		task.wait(REFRESH_INTERVAL)
	end
end

return HudController
