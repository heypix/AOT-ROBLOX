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
	{ key = Enum.KeyCode.One, label = "Suivre", glyph = "»", icon = "rbxassetid://78889955380359", order = "Follow", locked = false },
	{ key = Enum.KeyCode.Two, label = "Attaquer", glyph = "X", icon = "rbxassetid://71502580511168", order = "Attack", locked = false },
	{ key = Enum.KeyCode.Three, label = "Diversion", glyph = "!", icon = "rbxassetid://128894856867613", locked = true },
	{ key = Enum.KeyCode.Four, label = "Ravitaillement", glyph = "+", icon = "rbxassetid://76971201629579", locked = true },
	{ key = Enum.KeyCode.Five, label = "Assaut combiné", glyph = "*", icon = "rbxassetid://116910352800074", locked = true },
}
local SLOT_SIZE = 50 -- côté du carré tourné à 45° (diagonale ~65 px)
local SLOT_SPACING = 70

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

local HudController = {}

local healthLabel: TextLabel
local gasLabel: TextLabel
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

-- Vie : barre rouge fine, bouts biseautés, petit losange au-dessus ---------------------

local OUTLINE = Color3.fromRGB(20, 21, 26)
local TRACK = Color3.fromRGB(48, 20, 22)
local RED_TOP = Color3.fromRGB(255, 96, 86)
local RED_MID = Color3.fromRGB(226, 38, 38)
local RED_LOW = Color3.fromRGB(168, 20, 26)
local GOLD = Color3.fromRGB(245, 190, 70)
local BOTTLE = Color3.fromRGB(242, 245, 250)
local METAL = Color3.fromRGB(226, 229, 236)
local BAR_W = 560
local BAR_H = 16

local healthFill: Frame
local healthTipL: Frame
local healthTipR: Frame
local gasFill: Frame

local function addStroke(gui: GuiObject, color: Color3, thickness: number): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = gui
	return stroke
end

local function addCorner(gui: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = gui
end

local function addGradient(gui: GuiObject, colors: { Color3 }, rotation: number)
	local keys = {}
	for i, c in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / math.max(#colors - 1, 1), c))
	end
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(keys)
	gradient.Rotation = rotation
	gradient.Parent = gui
end

local function softShadow(parent: Instance, size: Vector2, position: Vector2, radius: number)
	for k = 3, 1, -1 do
		local sh = makeFrame(parent, size + Vector2.new(k * 4, k * 4), position + Vector2.new(0, 3 + k), Color3.new(0, 0, 0))
		sh.BackgroundTransparency = 0.6 + k * 0.1
		addCorner(sh, radius + k * 2)
	end
end

local SILVER = Color3.fromRGB(196, 202, 212)

-- Contour argenté épais avec reflet qui varie le long du bord.
local function silverFrame(parent: Instance, size: Vector2, position: Vector2, radius: number, thickness: number): Frame
	local f = makeFrame(parent, size, position, Color3.new(1, 1, 1))
	f.BackgroundTransparency = 1
	addCorner(f, radius)
	local st = addStroke(f, Color3.new(1, 1, 1), thickness)
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(150, 156, 168)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(245, 247, 252)),
		ColorSequenceKeypoint.new(0.55, SILVER),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(130, 136, 148)),
	})
	g.Rotation = 20
	g.Parent = st
	return f
end

-- Éclat blanc qui balaie un cadre (le parent doit couper ses enfants).
local function addSweep(parent: GuiObject, period: number, delay: number)
	local band = Instance.new("Frame")
	band.Size = UDim2.new(0, 46, 1, 0)
	band.Position = UDim2.new(0, -60, 0, 0)
	band.BackgroundColor3 = Color3.new(1, 1, 1)
	band.BorderSizePixel = 0
	band.ZIndex = parent.ZIndex + 5
	band.Parent = parent
	local g = Instance.new("UIGradient")
	g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(1, 1) })
	g.Parent = band
	task.spawn(function()
		task.wait(delay)
		while band.Parent do
			band.Position = UDim2.new(0, -60, 0, 0)
			local tw = TweenService:Create(band, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Position = UDim2.new(1, 14, 0, 0) })
			tw:Play()
			tw.Completed:Wait()
			task.wait(period)
		end
	end)
end

local function buildHealth(parent: Frame, center: Vector2)
	softShadow(parent, Vector2.new(BAR_W + 8, BAR_H + 8), center, 6)
	-- filets dorés de part et d'autre du losange
	for _, side in { -1, 1 } do
		local line = makeFrame(parent, Vector2.new(90, 2), center + Vector2.new(side * 62, -(BAR_H / 2 + 13)), GOLD)
		line.BackgroundTransparency = 0.15
		local grad = Instance.new("UIGradient")
		grad.Transparency = NumberSequence.new(if side < 0 then 1 else 0, if side < 0 then 0 else 1)
		grad.Parent = line
		local dot = makeFrame(parent, Vector2.new(5, 5), center + Vector2.new(side * 112, -(BAR_H / 2 + 13)), GOLD)
		dot.Rotation = 45
	end
	-- fins traits d'encadrement sous la barre
	local under = makeFrame(parent, Vector2.new(BAR_W * 0.7, 2), center + Vector2.new(0, BAR_H / 2 + 9), GOLD)
	under.BackgroundTransparency = 0.45
	local ug = Instance.new("UIGradient")
	ug.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0), NumberSequenceKeypoint.new(1, 1) })
	ug.Parent = under
	-- liseré argenté qui suit la forme (pointes comprises)
	local silverTip = (BAR_H + 11) * 0.72
	for _, side in { -1, 1 } do
		local st = makeFrame(parent, Vector2.new(silverTip, silverTip), center + Vector2.new(side * (BAR_W / 2 + 1), 0), SILVER)
		st.Rotation = 45
	end
	local silverBar = makeFrame(parent, Vector2.new(BAR_W + 2, BAR_H + 11), center, Color3.new(1, 1, 1))
	addGradient(silverBar, { Color3.fromRGB(240, 243, 248), SILVER, Color3.fromRGB(140, 146, 158) }, 90)
	-- contour sombre avec bouts en pointe
	local tipSize = (BAR_H + 6) * 0.72
	for _, side in { -1, 1 } do
		local tip = makeFrame(parent, Vector2.new(tipSize, tipSize), center + Vector2.new(side * BAR_W / 2, 0), OUTLINE)
		tip.Rotation = 45
	end
	makeFrame(parent, Vector2.new(BAR_W, BAR_H + 6), center, OUTLINE)
	-- bouts rouges (le droit ne s'affiche que si la vie est pleine)
	local redTip = BAR_H * 0.72
	healthTipL = makeFrame(parent, Vector2.new(redTip, redTip), center - Vector2.new(BAR_W / 2 - 2, 0), RED_MID)
	healthTipL.Rotation = 45
	healthTipR = makeFrame(parent, Vector2.new(redTip, redTip), center + Vector2.new(BAR_W / 2 - 2, 0), RED_MID)
	healthTipR.Rotation = 45
	local track = makeFrame(parent, Vector2.new(BAR_W - 4, BAR_H), center, TRACK)
	track.ClipsDescendants = true
	healthFill = Instance.new("Frame")
	healthFill.AnchorPoint = Vector2.new(0, 0.5)
	healthFill.Position = UDim2.fromScale(0, 0.5)
	healthFill.Size = UDim2.fromScale(1, 1)
	healthFill.BackgroundColor3 = Color3.new(1, 1, 1)
	healthFill.BorderSizePixel = 0
	healthFill.Parent = track
	addGradient(healthFill, { RED_TOP, RED_MID, RED_LOW }, 90)
	-- reflet en haut de la barre
	local shine = Instance.new("Frame")
	shine.Size = UDim2.new(1, 0, 0.3, 0)
	shine.Position = UDim2.fromScale(0, 0.08)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.72
	shine.BorderSizePixel = 0
	shine.Parent = healthFill
	-- lueur douce autour
	local glow = addStroke(track, Color3.fromRGB(255, 70, 60), 2)
	glow.Transparency = 0.7
	addSweep(track, 3.5, 0.5)
	-- petit losange au-dessus
	local gem = makeFrame(parent, Vector2.new(9, 9), center - Vector2.new(0, BAR_H / 2 + 13), RED_TOP)
	gem.Rotation = 45
	addStroke(gem, OUTLINE, 1.5)
	healthLabel = makeText(parent, "", 1)
	healthLabel.Visible = false
end

local function renderHealth()
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local maxHealth = if humanoid and humanoid.MaxHealth > 0 then humanoid.MaxHealth else 100
	local ratio = math.clamp(shownHealth.Value / maxHealth, 0, 1)
	healthFill.Size = UDim2.fromScale(ratio, 1)
	healthTipL.Visible = ratio > 0
	healthTipR.Visible = ratio >= 0.995
	-- vie basse : la barre pâlit légèrement en rythme
	healthFill.BackgroundTransparency = if ratio <= LOW_HEALTH then 0.25 + 0.25 * math.sin(os.clock() * 8) else 0
	healthLabel.Text = tostring(math.max(0, math.ceil(shownHealth.Value)))
end

-- Gaz (bonbonne, centre gauche) et lames (lame verticale, bas droite) ----------------

local function renderGas()
	local ratio = math.clamp(shownGas.Value / Config.GAS_MAX, 0, 1)
	gasFill.Size = UDim2.fromScale(1, ratio)
	gasLabel.Text = `{math.floor(ratio * 100 + 0.5)}%`
end

local SIDE_H = 300
local SIDE_W = 16
local bladeSegs: { Frame } = {}
-- Image de lame (lame-hud.png uploadée) ; vide = barre segmentée de secours.
local BLADE_IMAGE = "rbxassetid://95900750833926"
local bladeClip: Frame? = nil
local BLADE_IMG_W, BLADE_IMG_H = 46, 180

local function renderBlades()
	local durability = numberAttribute(player, Tags.ATTR_BLADE_DURABILITY)
	local reserve = numberAttribute(player, Tags.ATTR_BLADE_SETS)
	local inHand = math.clamp(durability / Config.BLADE_DURABILITY, 0, 1)
	local pairsLeft = reserve + (if durability > 0 then 1 else 0)
	for k, fill in bladeSegs do
		local v = if k <= reserve then 1 elseif k == reserve + 1 then inHand else 0
		fill.Size = UDim2.fromScale(1, v)
	end
	local clip = bladeClip
	if clip then
		local h = SIDE_H
		local w = h * BLADE_IMG_W / BLADE_IMG_H
		clip.Size = UDim2.fromOffset(w, h * math.clamp((reserve + inHand) / BLADE_PAIRS, 0, 1))
	end
	bladesLabel.Text = `{pairsLeft}/{BLADE_PAIRS}`
end

-- Compétences ------------------------------------------------------------------

local function buildSlot(parent: Frame, def: SkillDef, position: Vector2): Slot
	local box = makeFrame(parent, Vector2.new(SLOT_SIZE * 0.8, SLOT_SIZE * 0.8), position, Color3.new(1, 1, 1))
	box.Rotation = 45
	addGradient(box, { Color3.fromRGB(56, 59, 68), Color3.fromRGB(27, 28, 33) }, 90)
	local stroke = addStroke(box, SILVER, 2)
	local hi = Instance.new("Frame")
	hi.Size = UDim2.new(1, -12, 0, 2)
	hi.Position = UDim2.fromOffset(6, 4)
	hi.BackgroundColor3 = Color3.new(1, 1, 1)
	hi.BackgroundTransparency = 0.8
	hi.BorderSizePixel = 0
	hi.Parent = box
	local inner = Instance.new("UIStroke")
	inner.Color = Color3.fromRGB(95, 100, 114)
	inner.Thickness = 1
	inner.Transparency = 0.5
	inner.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	local innerFrame = Instance.new("Frame")
	innerFrame.Size = UDim2.new(1, -6, 1, -6)
	innerFrame.Position = UDim2.fromOffset(3, 3)
	innerFrame.BackgroundTransparency = 1
	innerFrame.Parent = box
	inner.Parent = innerFrame
	addCorner(innerFrame, 8)

	-- Recharge : voile sombre qui se retire de bas en haut.
	local cooldown = Instance.new("Frame")
	cooldown.Size = UDim2.fromScale(1, 1)
	cooldown.BackgroundColor3 = Color3.new(0, 0, 0)
	cooldown.BackgroundTransparency = 0.35
	cooldown.BorderSizePixel = 0
	cooldown.Visible = false
	cooldown.Parent = box
	local cooldownGradient = Instance.new("UIGradient")
	cooldownGradient.Rotation = -90
	cooldownGradient.Parent = cooldown

	local glyph = makeText(parent, def.glyph, 26)
	glyph.Position = UDim2.fromOffset(position.X, position.Y)
	if def.icon ~= "" then
		local image = Instance.new("ImageLabel")
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromOffset(position.X, position.Y)
		image.Size = UDim2.fromOffset(27, 27)
		image.BackgroundTransparency = 1
		image.Image = def.icon
		image.Parent = parent
		glyph.Text = ""
	end

	local keyLabel = makeText(parent, tostring(table.find(SKILLS, def)), 12, MUTED)
	keyLabel.Size = UDim2.fromOffset(14, 14)
	keyLabel.Position = UDim2.fromOffset(position.X, position.Y + SLOT_SIZE * 0.53 + 6)

	if def.locked then
		box.BackgroundTransparency = 0.35
		glyph.TextTransparency = 0.55
		keyLabel.TextTransparency = 0.5
	end
	return {
		def = def,
		diamond = box,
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
			slot.stroke.Color = if active then GOLD else SILVER
			slot.stroke.Thickness = if active then 3 else 2.5
		end
	end
end

local function pulse(slot: Slot)
	if slot.def.locked then
		return
	end
	local flashF = Instance.new("Frame")
	flashF.Size = UDim2.fromScale(1, 1)
	flashF.BackgroundColor3 = Color3.new(1, 1, 1)
	flashF.BackgroundTransparency = 0.2
	flashF.BorderSizePixel = 0
	flashF.ZIndex = slot.diamond.ZIndex + 3
	flashF.Parent = slot.diamond
	addCorner(flashF, 10)
	local ft = TweenService:Create(flashF, TweenInfo.new(0.35, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
	ft.Completed:Once(function() flashF:Destroy() end)
	ft:Play()
	slot.glyph.TextSize = 32
	TweenService:Create(slot.glyph, BAR_TWEEN, { TextSize = 26 }):Play()
end

-- Effets blancs des compétences -----------------------------------------------------

local function whiteFlash(box: GuiObject, from: number, duration: number)
	local f = Instance.new("Frame")
	f.Size = UDim2.fromScale(1, 1)
	f.BackgroundColor3 = Color3.new(1, 1, 1)
	f.BackgroundTransparency = from
	f.BorderSizePixel = 0
	f.ZIndex = box.ZIndex + 3
	f.Parent = box
	local t = TweenService:Create(f, TweenInfo.new(duration, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 })
	t.Completed:Once(function()
		f:Destroy()
	end)
	t:Play()
end

-- Compétence prête : flash + anneau losange blanc qui s'élargit.
local function readyFx(slot: Slot)
	local box = slot.diamond
	whiteFlash(box, 0.1, 0.45)
	local ring = Instance.new("Frame")
	ring.AnchorPoint = Vector2.new(0.5, 0.5)
	ring.Position = box.Position
	ring.Size = box.Size
	ring.Rotation = 45
	ring.BackgroundTransparency = 1
	ring.ZIndex = box.ZIndex + 4
	ring.Parent = box.Parent
	local st = Instance.new("UIStroke")
	st.Color = Color3.new(1, 1, 1)
	st.Thickness = 3
	st.Parent = ring
	local grow = box.Size + UDim2.fromOffset(26, 26)
	local info = TweenInfo.new(0.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
	TweenService:Create(ring, info, { Size = grow }):Play()
	local fade = TweenService:Create(st, info, { Transparency = 1, Thickness = 0.5 })
	fade.Completed:Once(function()
		ring:Destroy()
	end)
	fade:Play()
end

local coolingState: { [number]: boolean } = {}
local glintRunning = false

-- Reflet blanc qui passe de case en case (gauche → droite) sur les compétences prêtes.
local function startGlint()
	if glintRunning then
		return
	end
	glintRunning = true
	task.spawn(function()
		task.wait(1.5)
		while #slots > 0 and slots[1].diamond.Parent do
			for _, slot in slots do
				if not slot.def.locked and not slot.cooldown.Visible then
					whiteFlash(slot.diamond, 0.55, 0.35)
				end
				task.wait(0.09)
			end
			task.wait(4)
		end
		glintRunning = false
	end)
end

-- Recharge d'une compétence (pour les actions d'équipe à venir) : remaining/total en secondes.
function HudController.setSkillCooldown(index: number, remaining: number, total: number)
	local slot = slots[index]
	if not slot then
		return
	end
	local ratio = if total > 0 then math.clamp(remaining / total, 0, 1) else 0
	if coolingState[index] and ratio <= 0 and not slot.def.locked then
		readyFx(slot)
	end
	coolingState[index] = ratio > 0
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
	title.TextScaled = true
	local titleLimit = Instance.new("UITextSizeConstraint")
	titleLimit.MaxTextSize = 26
	titleLimit.Parent = title
	title.AnchorPoint = Vector2.new(0, 0.5)
	title.Position = UDim2.fromOffset(50, 20)
	title.Size = UDim2.fromOffset(360, 30)
	title.TextXAlignment = Enum.TextXAlignment.Left

	killsLabel = makeText(root, "", 19, MUTED)
	killsLabel.TextScaled = true
	local detailLimit = Instance.new("UITextSizeConstraint")
	detailLimit.MaxTextSize = 19
	detailLimit.Parent = killsLabel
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


-- Gaz : tube arrondi bleu vertical (bord gauche). Lames : barre segmentée verticale (bord droit).

local function sideRoot(gui: ScreenGui, right: boolean): Frame
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(if right then 1 else 0, 0.5)
	root.Position = if right then UDim2.new(1, -24, 0.5, 0) else UDim2.new(0, 24, 0.5, 0)
	root.Size = UDim2.fromOffset(70, SIDE_H + 60)
	root.Parent = gui
	addScale(root)
	return root
end

local function buildGas(gui: ScreenGui)
	local root = sideRoot(gui, false)
	local c = Vector2.new(35, (SIDE_H + 60) / 2)
	local outer = makeFrame(root, Vector2.new(SIDE_W + 6, SIDE_H + 6), c, OUTLINE)
	addCorner(outer, (SIDE_W + 6) // 2)
	local track = makeFrame(root, Vector2.new(SIDE_W, SIDE_H), c, Color3.fromRGB(26, 30, 40))
	addCorner(track, SIDE_W // 2)
	track.ClipsDescendants = true
	gasFill = Instance.new("Frame")
	gasFill.AnchorPoint = Vector2.new(0, 1)
	gasFill.Position = UDim2.fromScale(0, 1)
	gasFill.Size = UDim2.fromScale(1, 1)
	gasFill.BackgroundColor3 = Color3.new(1, 1, 1)
	gasFill.BorderSizePixel = 0
	gasFill.Parent = track
	addCorner(gasFill, SIDE_W // 2)
	addGradient(gasFill, { Color3.fromRGB(150, 220, 255), Color3.fromRGB(50, 150, 245), Color3.fromRGB(25, 95, 215) }, 0)
	local shine = Instance.new("Frame")
	shine.Size = UDim2.new(0.28, 0, 1, -8)
	shine.Position = UDim2.new(0.14, 0, 0, 4)
	shine.BackgroundColor3 = Color3.new(1, 1, 1)
	shine.BackgroundTransparency = 0.55
	shine.BorderSizePixel = 0
	shine.Parent = gasFill
	addCorner(shine, 3)
	local cap = makeFrame(root, Vector2.new(10, 8), c - Vector2.new(0, SIDE_H / 2 + 8), OUTLINE)
	addCorner(cap, 2)
	gasLabel = makeText(root, "100%", 14)
	gasLabel.Position = UDim2.fromOffset(c.X, c.Y + SIDE_H / 2 + 18)
end

local function buildBlade(gui: ScreenGui)
	local root = sideRoot(gui, true)
	local c = Vector2.new(35, (SIDE_H + 60) / 2)
	if BLADE_IMAGE ~= "" then
		local h = SIDE_H
		local w = h * BLADE_IMG_W / BLADE_IMG_H
		local back = Instance.new("ImageLabel")
		back.AnchorPoint = Vector2.new(0.5, 0.5)
		back.Position = UDim2.fromOffset(c.X, c.Y)
		back.Size = UDim2.fromOffset(w, h)
		back.BackgroundTransparency = 1
		back.Image = BLADE_IMAGE
		back.ImageColor3 = Color3.fromRGB(70, 72, 80)
		back.ImageTransparency = 0.35
		back.Parent = root
		local clip = Instance.new("Frame")
		clip.AnchorPoint = Vector2.new(0.5, 1)
		clip.Position = UDim2.fromOffset(c.X, c.Y + h / 2)
		clip.Size = UDim2.fromOffset(w, h)
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Parent = root
		local front = back:Clone()
		front.AnchorPoint = Vector2.new(0.5, 1)
		front.Position = UDim2.fromScale(0.5, 1)
		front.ImageColor3 = Color3.new(1, 1, 1)
		front.ImageTransparency = 0
		front.Parent = clip
		bladeClip = clip
		bladesLabel = makeText(root, "", 14)
		bladesLabel.Position = UDim2.fromOffset(c.X, c.Y + h / 2 + 18)
		return
	end
	local n = BLADE_PAIRS
	local gap = 5
	local segH = (SIDE_H - gap * (n - 1)) / n
	local tip = makeFrame(root, Vector2.new(12, 12), c - Vector2.new(0, SIDE_H / 2 + 7), METAL)
	tip.Rotation = 45
	addStroke(tip, OUTLINE, 1.5)
	table.clear(bladeSegs)
	for k = 1, n do
		-- k = 1 en bas
		local y = c.Y + SIDE_H / 2 - segH / 2 - (k - 1) * (segH + gap)
		local box = makeFrame(root, Vector2.new(SIDE_W, segH), Vector2.new(c.X, y), Color3.fromRGB(26, 28, 34))
		addStroke(box, OUTLINE, 2)
		box.ClipsDescendants = true
		local fill = Instance.new("Frame")
		fill.AnchorPoint = Vector2.new(0, 1)
		fill.Position = UDim2.fromScale(0, 1)
		fill.Size = UDim2.fromScale(1, 1)
		fill.BackgroundColor3 = Color3.new(1, 1, 1)
		fill.BorderSizePixel = 0
		fill.Parent = box
		addGradient(fill, { Color3.fromRGB(250, 251, 253), METAL, Color3.fromRGB(170, 176, 188) }, 0)
		local slash = Instance.new("Frame")
		slash.AnchorPoint = Vector2.new(0.5, 0.5)
		slash.Size = UDim2.fromOffset(SIDE_W * 2, 5)
		slash.Position = UDim2.new(0.5, 0, 0, 0)
		slash.Rotation = -28
		slash.BackgroundColor3 = OUTLINE
		slash.BorderSizePixel = 0
		slash.Parent = box
		table.insert(bladeSegs, fill)
	end
	bladesLabel = makeText(root, "", 14)
	bladesLabel.Position = UDim2.fromOffset(c.X, c.Y + SIDE_H / 2 + 18)
end

local SKILL_BG = "rbxassetid://103925722347432" -- fond-capas2.png (groupe) -- image du groupe pour fond-capas.png

local function buildBottom(gui: ScreenGui)
	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 1)
	root.Position = UDim2.new(0.5, 0, 1, -20)
	root.Size = UDim2.fromOffset(1000, 180)
	root.Parent = gui
	addScale(root)

	local midX = 500
	buildHealth(root, Vector2.new(midX, 62))

	local skillsY = 125
	local panelSize = Vector2.new(4 * SLOT_SPACING + SLOT_SIZE + 32, SLOT_SIZE + 22)
	-- fond triangulaire (image fond-capas.png), sommet vers la barre de vie
	if SKILL_BG ~= "" then
		local bg = Instance.new("ImageLabel")
		bg.AnchorPoint = Vector2.new(0.5, 0.5)
		-- plaque trapèze (fond-capas2.png), bord haut sous la vie
		bg.Position = UDim2.fromOffset(midX, skillsY + 13)
		bg.Size = UDim2.fromOffset(530, 100)
		bg.BackgroundTransparency = 1
		bg.Image = SKILL_BG
		bg.Parent = root
	end
	for i, def in SKILLS do
		table.insert(slots, buildSlot(root, def, Vector2.new(midX + (i - 3) * SLOT_SPACING, skillsY)))
	end

	buildGas(gui)
	buildBlade(gui)
	startGlint()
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
