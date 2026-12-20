--!strict
-- HUD de combat (T025 / T007), d'après docs/ui/HUD.md et la maquette Figma.
-- Affichage seulement : vie, gaz, lames, ordre et kills viennent de l'état posé par le serveur
-- (Humanoid et attributs du joueur). Le HUD ne décide rien.
--
-- Disposition (pensée en 1920 x 1080, mise à l'échelle par UIScale) :
--   haut gauche : objectif + escouade
--   bas centre  : vie en arc, 5 losanges de compétences, gaz à gauche, lames à droite
-- Le viseur est dessiné par ODMFlightController (il suit la souris et sait si le grappin porte).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local SquadData = require(ReplicatedStorage.Shared.Modules.SquadData)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)

local player = Players.LocalPlayer

-- Style ----------------------------------------------------------------------

local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold) -- Garamond n'existe pas en gras
local WHITE = Color3.fromRGB(245, 242, 235)
local MUTED = Color3.fromRGB(175, 170, 160)
local BRASS = Color3.fromRGB(201, 165, 96)
local BRASS_DARK = Color3.fromRGB(110, 84, 42)
local SLOT_DARK = Color3.fromRGB(18, 16, 14)
local EMPTY = Color3.fromRGB(28, 26, 24)
local HEALTH_HIGH = Color3.fromRGB(96, 214, 72)
local HEALTH_LOW = Color3.fromRGB(214, 64, 48)
local GAS_COLOR = Color3.fromRGB(52, 140, 240)
local BLADE_COLOR = Color3.fromRGB(200, 34, 34)
local BLADE_USED = Color3.fromRGB(92, 92, 92)

local DESIGN_HEIGHT = 950 -- un peu plus gros que la maquette 1080p : lisible en fenêtre
local MIN_SCALE = 0.55 -- en dessous, illisible sur mobile
local MAX_SCALE = 1.4

local BAR_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

-- Arc de vie
local ARC_WIDTH = 600
local ARC_RISE = 16 -- le milieu de l'arc est plus haut que les bouts
local ARC_SEGMENTS = 48
local ARC_THICKNESS = 9
local LOW_HEALTH = 0.3

-- Compétences : 1 et 2 sont les ordres d'escouade actuels, 3 à 5 les actions d'équipe à venir
-- (vision : Diversion, Ravitaillement d'urgence, Assaut combiné).
-- icon = rbxassetid de l'icône game-icons une fois uploadée (assets/ASSETS.md) ; sinon glyph.
type SkillDef = { key: Enum.KeyCode, label: string, glyph: string, icon: string, order: string?, locked: boolean }
local SKILLS: { SkillDef } = {
	{ key = Enum.KeyCode.One, label = "Suivre", glyph = "»", icon = "", order = "Follow", locked = false },
	{ key = Enum.KeyCode.Two, label = "Attaquer", glyph = "X", icon = "", order = "Attack", locked = false },
	{ key = Enum.KeyCode.Three, label = "Diversion", glyph = "!", icon = "", locked = true },
	{ key = Enum.KeyCode.Four, label = "Ravitaillement", glyph = "+", icon = "", locked = true },
	{ key = Enum.KeyCode.Five, label = "Assaut combiné", glyph = "*", icon = "", locked = true },
}
local SLOT_SIZE = 46 -- côté du carré tourné à 45° (diagonale ~65 px)
local SLOT_SPACING = 84

local GAS_TANKS = 2
local GAUGE_HEIGHT = 80
local BLADE_PAIRS = Config.BLADE_SETS + 1 -- la paire en main + celles en réserve

local OBJECTIVE_TEXT = "Éliminer les titans"
local CONTROLS_TEXT = "Q / E : grappins (maintenir)   Espace : boost   Clic : frapper la nuque   "
	.. "1 / 2 : ordres d'escouade   Caisse verte : recharge"
local CONTROLS_VISIBLE_TIME = 12
local SQUAD_REFRESH = 0.5
local ORDER_LABELS: { [string]: string } = { Follow = "Suivre", Attack = "Attaquer" }

-- État -----------------------------------------------------------------------

type Slot = {
	def: SkillDef,
	diamond: Frame,
	stroke: UIStroke,
	cooldown: Frame,
	cooldownGradient: UIGradient,
	glyph: TextLabel,
	keyLabel: TextLabel,
}
type Gauge = { fill: Frame }

local HudController = {}

local arcFill: { Frame } = {}
local healthLabel: TextLabel
local gasTanks: { Gauge } = {}
local gasLabel: TextLabel
local blades: { Gauge } = {}
local bladesLabel: TextLabel
local slots: { Slot } = {}
local killsLabel: TextLabel
local objectiveLabel: TextLabel
local objectiveTitle = OBJECTIVE_TEXT
local objectiveDetail: string? = nil -- texte posé par MissionController (remplace le compteur de kills)
local hudGui: ScreenGui? = nil
local squadLabel: TextLabel
local scales: { UIScale } = {}

local shownHealth = Instance.new("NumberValue")
local shownGas = Instance.new("NumberValue")
local healthConnections: { RBXScriptConnection } = {}

-- Briques --------------------------------------------------------------------

local function numberAttribute(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function makeText(parent: Instance, text: string, size: number, color: Color3?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.Text = text
	label.TextSize = size
	label.TextColor3 = color or WHITE
	label.TextStrokeColor3 = Color3.new(0, 0, 0)
	label.TextStrokeTransparency = 0.4 -- ombre légère, pas de cadre (HUD.md)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Size = UDim2.fromOffset(200, size + 6)
	label.Parent = parent
	return label
end

local function makeFrame(parent: Instance, size: Vector2, position: Vector2, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size.X, size.Y)
	frame.Position = UDim2.fromOffset(position.X, position.Y)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function brassGradient(parent: Instance)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(240, 214, 150)),
		ColorSequenceKeypoint.new(0.5, BRASS),
		ColorSequenceKeypoint.new(1, BRASS_DARK),
	})
	gradient.Rotation = 90
	gradient.Parent = parent
end

-- Petit losange laiton (embouts, pointes des jauges).
local function brassDiamond(parent: Instance, size: number, position: Vector2, rotation: number?): Frame
	local diamond = makeFrame(parent, Vector2.new(size, size), position, Color3.new(1, 1, 1))
	diamond.Rotation = 45 + (rotation or 0)
	brassGradient(diamond)
	return diamond
end

local function addScale(gui: GuiObject)
	local scale = Instance.new("UIScale")
	scale.Parent = gui
	table.insert(scales, scale)
end

local function updateScale()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local value = math.clamp(camera.ViewportSize.Y / DESIGN_HEIGHT, MIN_SCALE, MAX_SCALE)
	for _, scale in scales do
		scale.Scale = value
	end
end

-- Vie : arc fait de petits segments --------------------------------------------

local function arcPoint(t: number): (Vector2, number)
	local u = 2 * t - 1 -- -1 à gauche, 1 à droite
	local x = (t - 0.5) * ARC_WIDTH
	local y = -ARC_RISE * (1 - u * u)
	local slope = 4 * ARC_RISE * u / ARC_WIDTH -- dy/dx
	return Vector2.new(x, y), math.deg(math.atan(slope))
end

local function buildHealth(parent: Frame, center: Vector2)
	local segmentLength = ARC_WIDTH / ARC_SEGMENTS
	for layer = 1, 2 do
		for i = 1, ARC_SEGMENTS do
			local point, angle = arcPoint((i - 0.5) / ARC_SEGMENTS)
			local stretch = math.sqrt(1 + math.tan(math.rad(angle)) ^ 2)
			local thickness = if layer == 1 then ARC_THICKNESS + 4 else ARC_THICKNESS
			local segment = makeFrame(
				parent,
				Vector2.new(segmentLength * stretch + 1, thickness),
				center + point,
				if layer == 1 then EMPTY else HEALTH_HIGH
			)
			segment.Rotation = angle
			if layer == 1 then
				segment.BackgroundTransparency = 0.25
			else
				table.insert(arcFill, segment)
			end
		end
	end
	-- Embouts laiton en pointe aux deux bouts.
	for _, side in { -1, 1 } do
		local tip, angle = arcPoint(if side < 0 then 0 else 1)
		local spikeDir = Vector2.new(math.cos(math.rad(angle)), math.sin(math.rad(angle))) * side
		local spike = makeFrame(parent, Vector2.new(26, 4), center + tip + spikeDir * 10, Color3.new(1, 1, 1))
		spike.Rotation = angle
		brassGradient(spike)
		brassDiamond(parent, 13, center + tip)
	end
	healthLabel = makeText(parent, "100", 30)
	healthLabel.Position = UDim2.fromOffset(center.X, center.Y - ARC_RISE - 22)
end

local function renderHealth()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local maxHealth = if humanoid and humanoid.MaxHealth > 0 then humanoid.MaxHealth else 100
	local ratio = math.clamp(shownHealth.Value / maxHealth, 0, 1)
	local color = if ratio <= LOW_HEALTH then HEALTH_LOW:Lerp(HEALTH_HIGH, ratio / LOW_HEALTH * 0.5) else HEALTH_HIGH
	for i, segment in arcFill do
		segment.Visible = (i - 0.5) / ARC_SEGMENTS <= ratio
		segment.BackgroundColor3 = color
	end
	healthLabel.Text = tostring(math.max(0, math.ceil(shownHealth.Value)))
end

-- Jauges verticales (gaz, lames) -------------------------------------------------

local function buildGauge(parent: Frame, position: Vector2, width: number, color: Color3): Gauge
	local back = makeFrame(parent, Vector2.new(width + 4, GAUGE_HEIGHT + 4), position, EMPTY)
	back.BackgroundTransparency = 0.25
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = back
	local fill = Instance.new("Frame")
	fill.AnchorPoint = Vector2.new(0.5, 1)
	fill.Position = UDim2.new(0.5, 0, 1, -2)
	fill.Size = UDim2.new(0, width, 1, -4)
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.35), color:Lerp(Color3.new(0, 0, 0), 0.35))
	gradient.Parent = fill
	local fillCorner = corner:Clone()
	fillCorner.Parent = fill
	-- Pointe laiton au-dessus.
	brassDiamond(parent, width * 0.8, position - Vector2.new(0, GAUGE_HEIGHT / 2 + 4))
	return { fill = fill }
end

local function setGauge(gauge: Gauge, ratio: number, color: Color3?)
	gauge.fill.Size = UDim2.new(gauge.fill.Size.X, UDim.new(math.clamp(ratio, 0, 1), -4))
	if color then
		gauge.fill.BackgroundColor3 = color
	end
end

local function renderGas()
	local ratio = math.clamp(shownGas.Value / Config.GAS_MAX, 0, 1)
	-- La bonbonne de droite se vide d'abord, puis celle de gauche.
	for i, tank in gasTanks do
		local share = 1 / GAS_TANKS
		setGauge(tank, (ratio - (i - 1) * share) / share)
	end
	gasLabel.Text = `{math.floor(ratio * 100 + 0.5)}%`
end

local function renderBlades()
	local durability = numberAttribute(player, Tags.ATTR_BLADE_DURABILITY)
	local reserve = numberAttribute(player, Tags.ATTR_BLADE_SETS)
	local inHand = if durability > 0 then 1 else 0
	local pairsLeft = reserve + inHand
	for i, blade in blades do
		if i < pairsLeft then
			setGauge(blade, 1, Color3.new(1, 1, 1))
		elseif i == pairsLeft and inHand == 1 then
			setGauge(blade, durability / Config.BLADE_DURABILITY, Color3.new(1, 1, 1)) -- paire en main, s'use
		else
			setGauge(blade, 1, BLADE_USED) -- cassée
		end
		local gradient = blade.fill:FindFirstChildOfClass("UIGradient")
		if gradient then
			gradient.Enabled = i <= pairsLeft
		end
	end
	bladesLabel.Text = `{pairsLeft}/{BLADE_PAIRS}`
end

-- Compétences ------------------------------------------------------------------

local function buildSlot(parent: Frame, def: SkillDef, position: Vector2): Slot
	local diamond = makeFrame(parent, Vector2.new(SLOT_SIZE, SLOT_SIZE), position, SLOT_DARK)
	diamond.Rotation = 45
	diamond.BackgroundTransparency = 0.2
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = BRASS
	stroke.Parent = diamond

	-- Recharge : voile sombre qui se retire de bas en haut.
	local cooldown = Instance.new("Frame")
	cooldown.Size = UDim2.fromScale(1, 1)
	cooldown.BackgroundColor3 = Color3.new(0, 0, 0)
	cooldown.BackgroundTransparency = 0.35
	cooldown.BorderSizePixel = 0
	cooldown.Visible = false
	cooldown.Parent = diamond
	local cooldownGradient = Instance.new("UIGradient")
	cooldownGradient.Rotation = -135 -- compense les 45° du losange : vertical à l'écran
	cooldownGradient.Parent = cooldown

	local glyph: TextLabel
	if def.icon ~= "" then
		local image = Instance.new("ImageLabel")
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromOffset(position.X, position.Y)
		image.Size = UDim2.fromOffset(34, 34)
		image.BackgroundTransparency = 1
		image.Image = def.icon
		image.Parent = parent
		glyph = makeText(parent, "", 1)
	else
		glyph = makeText(parent, def.glyph, 30)
		glyph.Position = UDim2.fromOffset(position.X, position.Y)
	end

	local keyLabel = makeText(parent, tostring(table.find(SKILLS, def)), 20)
	keyLabel.Position = UDim2.fromOffset(position.X, position.Y + SLOT_SIZE * 0.71 + 14)

	if def.locked then
		diamond.BackgroundTransparency = 0.5
		stroke.Color = BRASS_DARK
		glyph.TextTransparency = 0.6
		keyLabel.TextColor3 = MUTED
		keyLabel.TextTransparency = 0.4
	end
	return {
		def = def,
		diamond = diamond,
		stroke = stroke,
		cooldown = cooldown,
		cooldownGradient = cooldownGradient,
		glyph = glyph,
		keyLabel = keyLabel,
	}
end

local function renderOrder()
	local order = player:GetAttribute(Tags.ATTR_ORDER)
	for _, slot in slots do
		if not slot.def.locked then
			local active = slot.def.order == order
			slot.stroke.Color = if active then Color3.fromRGB(255, 226, 150) else BRASS
			slot.stroke.Thickness = if active then 3 else 2
		end
	end
end

local function pulse(slot: Slot)
	if slot.def.locked then
		return
	end
	slot.glyph.TextSize = 36
	TweenService:Create(slot.glyph, BAR_TWEEN, { TextSize = 30 }):Play()
end

-- Recharge d'une compétence (pour les actions d'équipe à venir) : remaining/total en secondes.
function HudController.setSkillCooldown(index: number, remaining: number, total: number)
	local slot = slots[index]
	if not slot then
		return
	end
	local ratio = if total > 0 then math.clamp(remaining / total, 0, 1) else 0
	slot.cooldown.Visible = ratio > 0
	if ratio > 0 then
		local edge = math.clamp(ratio, 0.001, 0.998)
		slot.cooldownGradient.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(edge, 0),
			NumberSequenceKeypoint.new(edge + 0.001, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
end

-- Objectif + escouade ----------------------------------------------------------------

local function buildObjective(gui: ScreenGui)
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.Position = UDim2.fromOffset(24, 20)
	root.Size = UDim2.fromOffset(420, 220)
	root.Parent = gui
	addScale(root)

	local icon = makeFrame(root, Vector2.new(26, 26), Vector2.new(22, 22), Color3.fromRGB(70, 16, 14))
	icon.Rotation = 45
	local stroke = Instance.new("UIStroke")
	stroke.Color = BRASS
	stroke.Thickness = 2
	stroke.Parent = icon
	local mark = makeText(root, "!", 22)
	mark.Position = UDim2.fromOffset(22, 22)

	local title = makeText(root, objectiveTitle, 26)
	objectiveLabel = title
	title.AnchorPoint = Vector2.new(0, 0.5)
	title.Position = UDim2.fromOffset(50, 20)
	title.Size = UDim2.fromOffset(360, 30)
	title.TextXAlignment = Enum.TextXAlignment.Left

	killsLabel = makeText(root, "", 19, MUTED)
	killsLabel.AnchorPoint = Vector2.new(0, 0.5)
	killsLabel.Position = UDim2.fromOffset(50, 44)
	killsLabel.Size = UDim2.fromOffset(360, 22)
	killsLabel.TextXAlignment = Enum.TextXAlignment.Left

	squadLabel = makeText(root, "", 17, WHITE)
	squadLabel.AnchorPoint = Vector2.new(0, 0)
	squadLabel.Position = UDim2.fromOffset(50, 64)
	squadLabel.Size = UDim2.fromOffset(360, 140)
	squadLabel.TextXAlignment = Enum.TextXAlignment.Left
	squadLabel.TextYAlignment = Enum.TextYAlignment.Top
	squadLabel.LineHeight = 1.1
end

local function renderKills()
	killsLabel.Text = objectiveDetail or `Titans abattus : {numberAttribute(player, Tags.ATTR_KILLS)}`
end

-- Objectif affiché en haut à gauche (T028 : posé par MissionController).
function HudController.setObjective(title: string, detail: string?)
	objectiveTitle = title
	objectiveDetail = detail
	if objectiveLabel then
		objectiveLabel.Text = title
		renderKills()
	end
end

-- Cache le HUD de combat (cinématiques, écrans du QG).
function HudController.setVisible(visible: boolean)
	if hudGui then
		hudGui.Enabled = visible
	end
end

local function renderSquad()
	local order = player:GetAttribute(Tags.ATTR_ORDER)
	local lines = { `Escouade · {ORDER_LABELS[order :: any] or "—"}` }
	local squads = Workspace:FindFirstChild("Squads")
	local mine = squads and squads:FindFirstChild(tostring(player.UserId))
	if mine then
		for _, model in mine:GetChildren() do
			local humanoid = model:FindFirstChildOfClass("Humanoid")
			local info = SquadData.CLASS_INFO[model:GetAttribute(Tags.ATTR_MEMBER_CLASS) :: any]
			local classLabel = if info then info.label else "?"
			local status = if humanoid and humanoid.Health > 0 then `{math.floor(humanoid.Health)}` else "blessé"
			table.insert(lines, `{model.Name} · {classLabel} · {status}`)
		end
	end
	squadLabel.Text = table.concat(lines, "\n")
end

-- Construction ------------------------------------------------------------------

local function buildBottom(gui: ScreenGui)
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -20)
	root.Size = UDim2.fromOffset(1000, 190)
	root.Parent = gui
	addScale(root)

	local midX = 500
	buildHealth(root, Vector2.new(midX, 56))

	local skillsY = 112
	for i, def in SKILLS do
		table.insert(slots, buildSlot(root, def, Vector2.new(midX + (i - 3) * SLOT_SPACING, skillsY)))
	end

	local sideOffset = 2 * SLOT_SPACING + 96
	local gaugeY = skillsY + 2
	local labelY = gaugeY + GAUGE_HEIGHT / 2 + 18

	local gasX = midX - sideOffset
	for i = 1, GAS_TANKS do
		local x = gasX + (i - (GAS_TANKS + 1) / 2) * 18
		table.insert(gasTanks, buildGauge(root, Vector2.new(x, gaugeY), 11, GAS_COLOR))
	end
	gasLabel = makeText(root, "100%", 22)
	gasLabel.Position = UDim2.fromOffset(gasX, labelY)

	local bladeX = midX + sideOffset
	for i = 1, BLADE_PAIRS do
		local x = bladeX + (i - (BLADE_PAIRS + 1) / 2) * 15
		table.insert(blades, buildGauge(root, Vector2.new(x, gaugeY), 8, BLADE_COLOR))
	end
	bladesLabel = makeText(root, "", 22)
	bladesLabel.Position = UDim2.fromOffset(bladeX, labelY)
end

local function buildControlsHint(gui: ScreenGui)
	local hint = makeText(gui, CONTROLS_TEXT, 18, WHITE)
	hint.AnchorPoint = Vector2.new(0.5, 0)
	hint.Position = UDim2.new(0.5, 0, 0, 8)
	hint.Size = UDim2.fromOffset(900, 24)
	task.delay(CONTROLS_VISIBLE_TIME, function()
		local fade = TweenInfo.new(1.5)
		TweenService:Create(hint, fade, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	end)
end

-- Branchements ------------------------------------------------------------------

local function tweenTo(value: NumberValue, target: number)
	TweenService:Create(value, BAR_TWEEN, { Value = target }):Play()
end

local function bindCharacter(character: Model)
	for _, connection in healthConnections do
		connection:Disconnect()
	end
	table.clear(healthConnections)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if not (humanoid and humanoid:IsA("Humanoid")) then
		return
	end
	shownHealth.Value = humanoid.Health
	renderHealth()
	table.insert(
		healthConnections,
		humanoid.HealthChanged:Connect(function(health: number)
			tweenTo(shownHealth, health)
		end)
	)
	table.insert(healthConnections, humanoid:GetPropertyChangedSignal("MaxHealth"):Connect(renderHealth))
end

function HudController.Start(_self: any)
	local gui = Instance.new("ScreenGui")
	gui.Name = "Hud"
	hudGui = gui
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	buildObjective(gui)
	buildBottom(gui)
	buildControlsHint(gui)
	gui.Parent = player:WaitForChild("PlayerGui")

	updateScale()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	shownHealth.Changed:Connect(renderHealth)
	shownGas.Changed:Connect(renderGas)
	shownGas.Value = numberAttribute(player, Tags.ATTR_GAS)
	renderGas()
	player:GetAttributeChangedSignal(Tags.ATTR_GAS):Connect(function()
		tweenTo(shownGas, numberAttribute(player, Tags.ATTR_GAS))
	end)
	player:GetAttributeChangedSignal(Tags.ATTR_BLADE_DURABILITY):Connect(renderBlades)
	player:GetAttributeChangedSignal(Tags.ATTR_BLADE_SETS):Connect(renderBlades)
	player:GetAttributeChangedSignal(Tags.ATTR_ORDER):Connect(renderOrder)
	player:GetAttributeChangedSignal(Tags.ATTR_KILLS):Connect(renderKills)
	renderBlades()
	renderOrder()
	renderKills()

	player.CharacterAdded:Connect(bindCharacter)
	if player.Character then
		task.spawn(bindCharacter, player.Character)
	end

	-- Retour visuel quand on appuie sur une touche de compétence (l'envoi au serveur reste
	-- dans CombatController).
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		for _, slot in slots do
			if input.KeyCode == slot.def.key then
				pulse(slot)
			end
		end
	end)

	while true do
		renderSquad()
		task.wait(SQUAD_REFRESH)
	end
end

return HudController
