--!strict
-- Mission 01 : interface du scénario. Sobre : encre sombre, filets dorés, serif pour les titres.
-- Carton d'ouverture, bandes cinéma, sous-titres, objectifs, bannière « objectif mis à jour »,
-- astuces, barre du boss, compte à rebours, alertes, fondu, écran de résultats animé.

local TweenService = game:GetService("TweenService")

local UI = {}

local INK = Color3.fromRGB(14, 22, 24)
local GOLD = Color3.fromRGB(248, 205, 130)
local PAPER = Color3.fromRGB(238, 232, 220)
local MUTED = Color3.fromRGB(170, 166, 156)
local RED = Color3.fromRGB(226, 74, 60)
local GREEN = Color3.fromRGB(140, 214, 150)
local SERIF = Enum.Font.Merriweather
local SANS = Enum.Font.GothamMedium
local BOLD = Enum.Font.GothamBold

local SPEAKER_COLORS: { [string]: Color3 } = {
	captain = Color3.fromRGB(247, 210, 140),
	sergeant = Color3.fromRGB(176, 214, 140),
	ines = Color3.fromRGB(140, 186, 255),
	watch = Color3.fromRGB(226, 186, 140),
}

local gui: ScreenGui
local bars: { Frame } = {}
local black: Frame
local blackTitle: TextLabel
local blackSub: TextLabel
local card: Frame
local cardLines: { TextLabel } = {}
local subtitle: Frame
local subName: TextLabel
local subText: TextLabel
local objectivesFrame: Frame
local objectivesTitle: TextLabel
local objectivesList: Frame
local banner: Frame
local bannerTop: TextLabel
local bannerMain: TextLabel
local bannerLine: Frame
local hintFrame: Frame
local hintText: TextLabel
local toast: TextLabel
local bossFrame: Frame
local bossName: TextLabel
local bossFill: Frame
local bossTrail: Frame
local bossState: TextLabel
local bossPips: { Frame } = {}
local countdown: Frame
local countdownLabel: TextLabel
local countdownTime: TextLabel
local warn: TextLabel
local edgeStroke: UIStroke
local skipHint: TextLabel
local results: Frame
local flash: Frame
local timers: { [string]: TextLabel } = {}
local timerBox: Frame
local convoyBar: Frame? = nil
local subStamp = 0
local hintStamp = 0
local toastStamp = 0
local bannerStamp = 0
local warnStamp = 0

local function tween(
	obj: Instance,
	t: number,
	props: { [string]: any },
	style: Enum.EasingStyle?,
	dir: Enum.EasingDirection?
): Tween
	local tw = TweenService:Create(
		obj,
		TweenInfo.new(t, style or Enum.EasingStyle.Quart, dir or Enum.EasingDirection.Out),
		props
	)
	tw:Play()
	return tw
end

local function frame(
	parent: Instance,
	name: string,
	size: UDim2,
	pos: UDim2,
	color: Color3?,
	transparency: number?
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = color or INK
	f.BackgroundTransparency = transparency or 0
	f.BorderSizePixel = 0
	f.Parent = parent
	return f
end

local function text(
	parent: Instance,
	name: string,
	size: UDim2,
	pos: UDim2,
	value: string,
	font: Enum.Font,
	textSize: number,
	color: Color3?
): TextLabel
	local l = Instance.new("TextLabel")
	l.Name = name
	l.Size = size
	l.Position = pos
	l.BackgroundTransparency = 1
	l.Text = value
	l.Font = font
	l.TextSize = textSize
	l.TextColor3 = color or PAPER
	l.TextWrapped = true
	l.RichText = true
	l.Parent = parent
	return l
end

local function corner(parent: Instance, r: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end

function UI.build(playerGui: Instance)
	local existing = playerGui:FindFirstChild("Mission01")
	if existing then
		existing:Destroy()
	end
	gui = Instance.new("ScreenGui")
	gui.Name = "Mission01"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	-- Bord rouge (danger, attaque annoncée) : un contour épais et dégradé autour de l'écran.
	edgeStroke = Instance.new("UIStroke")
	edgeStroke.Thickness = 46
	edgeStroke.Color = RED
	edgeStroke.Transparency = 1
	edgeStroke.Parent = frame(gui, "Bord", UDim2.new(1, -46, 1, -46), UDim2.fromOffset(23, 23), INK, 1)

	-- Bandes cinéma.
	for i = 1, 2 do
		local bar = frame(
			gui,
			"Bande",
			UDim2.new(1, 0, 0.12, 0),
			if i == 1 then UDim2.new(0, 0, -0.12, 0) else UDim2.new(0, 0, 1, 0),
			Color3.new(0, 0, 0)
		)
		bar.ZIndex = 5
		bars[i] = bar
	end

	-- Sous-titres.
	subtitle = frame(gui, "SousTitres", UDim2.new(0.62, 0, 0, 70), UDim2.new(0.19, 0, 0.83, 0), INK, 1)
	subtitle.ZIndex = 6
	subName = text(subtitle, "Nom", UDim2.new(1, 0, 0, 20), UDim2.new(), "", BOLD, 15, GOLD)
	subName.TextStrokeTransparency = 0.6
	subName.ZIndex = 6
	subText = text(subtitle, "Texte", UDim2.new(1, 0, 0, 48), UDim2.new(0, 0, 0, 20), "", SANS, 21, PAPER)
	subText.TextStrokeTransparency = 0.45
	subText.ZIndex = 6
	subName.TextTransparency = 1
	subText.TextTransparency = 1

	-- Objectifs (gauche).
	objectivesFrame = frame(gui, "Objectifs", UDim2.fromOffset(330, 40), UDim2.new(0, 22, 0.3, 0), INK, 0.25)
	corner(objectivesFrame, 4)
	local accent = frame(objectivesFrame, "Filet", UDim2.new(0, 2, 1, 0), UDim2.new(), GOLD)
	accent.BackgroundTransparency = 0.1
	objectivesTitle =
		text(objectivesFrame, "Titre", UDim2.new(1, -24, 0, 26), UDim2.fromOffset(14, 6), "", SERIF, 15, GOLD)
	objectivesTitle.TextXAlignment = Enum.TextXAlignment.Left
	objectivesList = frame(objectivesFrame, "Liste", UDim2.new(1, -24, 0, 0), UDim2.fromOffset(14, 34), INK, 1)
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = objectivesList
	objectivesFrame.Visible = false
	timerBox = frame(objectivesFrame, "Minuteurs", UDim2.new(1, -24, 0, 20), UDim2.new(0, 14, 1, 4), INK, 1)

	-- Bannière d'objectif.
	banner = frame(gui, "Bannière", UDim2.new(1, 0, 0, 110), UDim2.new(0, 0, 0.2, 0), INK, 1)
	bannerTop = text(banner, "Haut", UDim2.new(1, 0, 0, 22), UDim2.new(), "", BOLD, 15, GOLD)
	bannerMain = text(banner, "Principal", UDim2.new(1, 0, 0, 52), UDim2.fromOffset(0, 26), "", SERIF, 40, PAPER)
	bannerMain.TextStrokeTransparency = 0.5
	bannerLine = frame(banner, "Filet", UDim2.new(0, 0, 0, 2), UDim2.new(0.5, 0, 0, 86), GOLD)
	bannerLine.AnchorPoint = Vector2.new(0.5, 0)
	bannerTop.TextTransparency = 1
	bannerMain.TextTransparency = 1
	bannerMain.TextStrokeTransparency = 1

	-- Astuce (tutoriel discret).
	hintFrame = frame(gui, "Astuce", UDim2.fromOffset(520, 34), UDim2.new(0.5, -260, 0.74, 0), INK, 1)
	corner(hintFrame, 4)
	hintText = text(hintFrame, "Texte", UDim2.new(1, -20, 1, 0), UDim2.fromOffset(10, 0), "", SANS, 15, PAPER)
	hintText.TextTransparency = 1

	-- Message court (haut).
	toast = text(gui, "Message", UDim2.new(0.5, 0, 0, 30), UDim2.new(0.25, 0, 0.13, 0), "", BOLD, 17, GOLD)
	toast.TextStrokeTransparency = 1
	toast.TextTransparency = 1

	-- Alerte d'attaque.
	warn = text(gui, "Alerte", UDim2.new(0.5, 0, 0, 40), UDim2.new(0.25, 0, 0.36, 0), "", BOLD, 30, RED)
	warn.TextTransparency = 1
	warn.TextStrokeTransparency = 1

	-- Barre du boss.
	bossFrame = frame(gui, "Boss", UDim2.fromOffset(560, 54), UDim2.new(0.5, -280, 0.88, 0), INK, 1)
	bossName = text(bossFrame, "Nom", UDim2.new(1, 0, 0, 22), UDim2.new(), "", SERIF, 17, PAPER)
	bossName.TextXAlignment = Enum.TextXAlignment.Left
	bossState = text(bossFrame, "État", UDim2.new(1, 0, 0, 22), UDim2.new(), "", BOLD, 13, GOLD)
	bossState.TextXAlignment = Enum.TextXAlignment.Right
	local back =
		frame(bossFrame, "Fond", UDim2.new(1, 0, 0, 10), UDim2.fromOffset(0, 26), Color3.fromRGB(40, 30, 28), 0.15)
	bossTrail = frame(back, "Traînée", UDim2.fromScale(1, 1), UDim2.new(), PAPER, 0.2)
	bossFill = frame(back, "Vie", UDim2.fromScale(1, 1), UDim2.new(), RED, 0)
	for i = 1, 2 do
		local pip = frame(bossFrame, "Tendon", UDim2.fromOffset(46, 6), UDim2.fromOffset((i - 1) * 52, 42), RED, 0)
		bossPips[i] = pip
	end
	bossFrame.Visible = false

	-- Compte à rebours.
	countdown = frame(gui, "CompteARebours", UDim2.fromOffset(360, 64), UDim2.new(0.5, -180, 0, 54), INK, 1)
	countdownLabel = text(countdown, "Libellé", UDim2.new(1, 0, 0, 18), UDim2.new(), "", BOLD, 13, GOLD)
	countdownTime = text(countdown, "Temps", UDim2.new(1, 0, 0, 44), UDim2.fromOffset(0, 18), "", SERIF, 36, PAPER)
	countdownTime.TextStrokeTransparency = 0.5
	countdown.Visible = false

	-- Bouton « passer ».
	skipHint = text(
		gui,
		"Passer",
		UDim2.fromOffset(260, 24),
		UDim2.new(1, -280, 1, -40),
		"Entrée  ·  passer la cinématique",
		SANS,
		14,
		MUTED
	)
	skipHint.TextXAlignment = Enum.TextXAlignment.Right
	skipHint.ZIndex = 7
	skipHint.Visible = false

	-- Écran noir (carton, fondus).
	black = frame(gui, "Noir", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0), 1)
	black.ZIndex = 9
	blackTitle = text(black, "Titre", UDim2.new(1, 0, 0, 50), UDim2.new(0, 0, 0.42, 0), "", SERIF, 34, PAPER)
	blackTitle.ZIndex = 10
	blackSub = text(black, "Sous-titre", UDim2.new(1, 0, 0, 30), UDim2.new(0, 0, 0.42, 54), "", SANS, 17, GOLD)
	blackSub.ZIndex = 10
	blackTitle.TextTransparency = 1
	blackSub.TextTransparency = 1

	card = frame(gui, "Carton", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0), 1)
	card.ZIndex = 11
	for i, spec in { { SANS, 15, GOLD }, { SERIF, 44, PAPER }, { SANS, 18, PAPER }, { SANS, 16, MUTED } } do
		local l = text(
			card,
			"Ligne" .. i,
			UDim2.new(1, 0, 0, spec[2] + 12),
			UDim2.new(0, 0, 0.34, (i - 1) * 54),
			"",
			spec[1],
			spec[2],
			spec[3]
		)
		l.ZIndex = 12
		l.TextTransparency = 1
		cardLines[i] = l
	end

	flash = frame(gui, "Éclair", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(1, 1, 1), 1)
	flash.ZIndex = 8

	results = frame(gui, "Résultats", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0), 1)
	results.ZIndex = 13
	results.Visible = false
end

function UI.setEnabled(enabled: boolean)
	gui.Enabled = enabled
end

function UI.reset()
	UI.setLetterbox(false, 0)
	subName.TextTransparency = 1
	subText.TextTransparency = 1
	objectivesFrame.Visible = false
	bossFrame.Visible = false
	countdown.Visible = false
	skipHint.Visible = false
	black.BackgroundTransparency = 1
	blackTitle.TextTransparency = 1
	blackSub.TextTransparency = 1
	card.BackgroundTransparency = 1
	for _, l in cardLines do
		l.TextTransparency = 1
	end
	results.Visible = false
	for _, c in results:GetChildren() do
		c:Destroy()
	end
	for _, t in timers do
		t:Destroy()
	end
	table.clear(timers)
end

-- Cinéma -------------------------------------------------------------------------------------
function UI.setLetterbox(shown: boolean, t: number)
	tween(bars[1], t, { Position = if shown then UDim2.new() else UDim2.new(0, 0, -0.12, 0) })
	tween(bars[2], t, { Position = if shown then UDim2.new(0, 0, 0.88, 0) else UDim2.new(0, 0, 1, 0) })
end

function UI.setSkip(shown: boolean)
	skipHint.Visible = shown
end

-- Carton d'ouverture : lignes qui apparaissent une à une sur fond noir.
function UI.titleCard(lines: { string }, hold: number)
	card.BackgroundTransparency = 0
	for i, l in cardLines do
		l.Text = lines[i] or ""
		l.TextTransparency = 1
		l.Position = UDim2.new(0, 0, 0.34, (i - 1) * 54 + 10)
	end
	for i, l in cardLines do
		task.delay(0.35 + (i - 1) * 0.55, function()
			tween(l, 0.9, { TextTransparency = 0, Position = UDim2.new(0, 0, 0.34, (i - 1) * 54) })
		end)
	end
	task.delay(hold, function()
		for _, l in cardLines do
			tween(l, 0.6, { TextTransparency = 1 })
		end
		tween(card, 1.2, { BackgroundTransparency = 1 }, Enum.EasingStyle.Sine)
	end)
end

function UI.hideTitleCard()
	card.BackgroundTransparency = 1
	for _, l in cardLines do
		l.TextTransparency = 1
	end
end

function UI.fade(toBlack: boolean, t: number, title: string?, sub: string?)
	tween(black, t, { BackgroundTransparency = if toBlack then 0 else 1 }, Enum.EasingStyle.Sine)
	blackTitle.Text = title or ""
	blackSub.Text = sub or ""
	tween(blackTitle, t, { TextTransparency = if toBlack and title then 0 else 1 })
	tween(blackSub, t, { TextTransparency = if toBlack and sub then 0 else 1 })
end

function UI.flash(strength: number, t: number)
	flash.BackgroundTransparency = 1 - strength
	tween(flash, t, { BackgroundTransparency = 1 }, Enum.EasingStyle.Sine)
end

-- Sous-titres -------------------------------------------------------------------------------
function UI.say(who: string, name: string, value: string, duration: number)
	subStamp += 1
	local id = subStamp
	subName.Text = string.upper(name)
	subName.TextColor3 = SPEAKER_COLORS[who] or GOLD
	subText.Text = value
	subName.TextTransparency = 1
	subText.TextTransparency = 1
	tween(subName, 0.25, { TextTransparency = 0 })
	tween(subText, 0.25, { TextTransparency = 0 })
	task.delay(duration, function()
		if subStamp == id then
			tween(subName, 0.4, { TextTransparency = 1 })
			tween(subText, 0.4, { TextTransparency = 1 })
		end
	end)
end

-- Objectifs ---------------------------------------------------------------------------------
function UI.setObjectives(title: string, list: { any })
	for _, c in objectivesList:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	convoyBar = nil
	local shown = 0
	for i, o in list do
		if o.text == nil or o.text == "" then
			continue
		end
		shown += 1
		local row = frame(objectivesList, "Objectif", UDim2.new(1, 0, 0, 22), UDim2.new(), INK, 1)
		row.LayoutOrder = i
		local glyph = if o.state == "done"
			then "✓"
			elseif o.state == "failed" then "✕"
			else (if o.optional then "◇" else "○")
		local color = if o.state == "done"
			then GREEN
			elseif o.state == "failed" then RED
			else (if o.optional then MUTED else PAPER)
		local counter = if o.total then `  <font color="#F8CD82">{o.count or 0}/{o.total}</font>` else ""
		local lost = if o.lost and o.lost > 0
			then `  <font color="#E24A3C">({o.lost} perdu{if o.lost > 1 then "s" else ""})</font>`
			else ""
		local label = text(
			row,
			"Texte",
			UDim2.new(1, -20, 1, 0),
			UDim2.fromOffset(20, 0),
			`{o.text}{counter}{lost}`,
			SANS,
			14,
			color
		)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextTruncate = Enum.TextTruncate.AtEnd
		local g = text(row, "Puce", UDim2.fromOffset(16, 22), UDim2.new(), glyph, BOLD, 14, color)
		g.TextXAlignment = Enum.TextXAlignment.Left
		if o.state == "done" then
			label.TextTransparency = 0.35
		end
		if o.key == "convoy" and o.state == "active" then
			row.Size = UDim2.new(1, 0, 0, 30)
			local back =
				frame(row, "Convoi", UDim2.new(1, -20, 0, 4), UDim2.fromOffset(20, 24), Color3.fromRGB(50, 44, 40), 0)
			convoyBar = frame(back, "Vie", UDim2.fromScale(1, 1), UDim2.new(), GOLD, 0)
		end
	end
	objectivesTitle.Text = title
	objectivesFrame.Visible = shown > 0
	objectivesFrame.Size = UDim2.fromOffset(330, 42 + shown * 26 + (if convoyBar then 8 else 0))
end

function UI.setConvoy(ratio: number)
	local bar = convoyBar
	if bar then
		tween(
			bar,
			0.3,
			{ Size = UDim2.fromScale(math.clamp(ratio, 0, 1), 1), BackgroundColor3 = if ratio < 0.3 then RED else GOLD }
		)
	end
end

function UI.setTimer(key: string, label: string?, endsAt: number?)
	local existing = timers[key]
	if not endsAt then
		if existing then
			existing:Destroy()
			timers[key] = nil
		end
		return
	end
	local t = existing or text(timerBox, key, UDim2.new(1, 0, 0, 20), UDim2.new(), "", BOLD, 14, RED)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t:SetAttribute("EndsAt", endsAt)
	t:SetAttribute("Label", label or key)
	timers[key] = t
end

function UI.tick(serverNow: number)
	for _, t in timers do
		local endsAt = t:GetAttribute("EndsAt")
		if typeof(endsAt) == "number" then
			local left = math.max(0, endsAt - serverNow)
			t.Text = `⏱  {t:GetAttribute("Label")} : {math.floor(left / 60)}:{string.format(
				"%02d",
				math.floor(left % 60)
			)}`
		end
	end
	if countdown.Visible then
		local endsAt = countdown:GetAttribute("EndsAt")
		if typeof(endsAt) == "number" then
			local left = math.max(0, endsAt - serverNow)
			countdownTime.Text = `{math.floor(left / 60)}:{string.format("%02d", math.floor(left % 60))}`
			countdownTime.TextColor3 = if left < 20 then RED else PAPER
		end
	end
end

-- Bannière, astuces, messages -------------------------------------------------------------------
function UI.banner(top: string, main: string)
	bannerStamp += 1
	local id = bannerStamp
	bannerTop.Text = top
	bannerMain.Text = main
	bannerTop.TextTransparency = 1
	bannerMain.TextTransparency = 1
	bannerMain.TextStrokeTransparency = 1
	bannerLine.Size = UDim2.new(0, 0, 0, 2)
	bannerMain.Position = UDim2.fromOffset(0, 40)
	tween(bannerTop, 0.4, { TextTransparency = 0 })
	tween(bannerLine, 0.9, { Size = UDim2.new(0.36, 0, 0, 2) }, Enum.EasingStyle.Quint)
	task.delay(0.2, function()
		tween(
			bannerMain,
			0.7,
			{ TextTransparency = 0, TextStrokeTransparency = 0.5, Position = UDim2.fromOffset(0, 26) }
		)
	end)
	task.delay(4.2, function()
		if bannerStamp == id then
			tween(bannerTop, 0.6, { TextTransparency = 1 })
			tween(bannerMain, 0.6, { TextTransparency = 1, TextStrokeTransparency = 1 })
			tween(bannerLine, 0.6, { Size = UDim2.new(0, 0, 0, 2) })
		end
	end)
end

function UI.hint(value: string, duration: number)
	hintStamp += 1
	local id = hintStamp
	hintText.Text = value
	hintFrame.BackgroundTransparency = 1
	tween(hintFrame, 0.3, { BackgroundTransparency = 0.3 })
	tween(hintText, 0.3, { TextTransparency = 0 })
	task.delay(duration, function()
		if hintStamp == id then
			tween(hintFrame, 0.5, { BackgroundTransparency = 1 })
			tween(hintText, 0.5, { TextTransparency = 1 })
		end
	end)
end

function UI.toast(value: string, good: boolean?)
	toastStamp += 1
	local id = toastStamp
	toast.Text = value
	toast.TextColor3 = if good then GREEN else GOLD
	toast.TextTransparency = 1
	toast.Position = UDim2.new(0.25, 0, 0.15, 0)
	tween(toast, 0.3, { TextTransparency = 0, TextStrokeTransparency = 0.5, Position = UDim2.new(0.25, 0, 0.13, 0) })
	task.delay(2.2, function()
		if toastStamp == id then
			tween(toast, 0.5, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end

function UI.warning(value: string, strength: number?)
	warnStamp += 1
	local id = warnStamp
	warn.Text = value
	warn.TextTransparency = 0
	warn.TextStrokeTransparency = 0.4
	local s = strength or 1
	local stroke = edgeStroke
	stroke.Transparency = 1 - 0.55 * s
	tween(stroke, 0.9, { Transparency = 1 }, Enum.EasingStyle.Sine)
	task.delay(0.9, function()
		if warnStamp == id then
			tween(warn, 0.3, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end

function UI.danger(strength: number)
	local stroke = edgeStroke
	stroke.Transparency = 1 - 0.35 * strength
	tween(stroke, 1.2, { Transparency = 1 }, Enum.EasingStyle.Sine)
end

-- Boss -----------------------------------------------------------------------------------------
function UI.boss(data: { [string]: any })
	if data.visible == false then
		tween(bossFrame, 0.5, { Position = UDim2.new(0.5, -280, 1, 20) })
		task.delay(0.5, function()
			bossFrame.Visible = false
		end)
		return
	end
	if data.visible then
		bossFrame.Visible = true
		bossFrame.Position = UDim2.new(0.5, -280, 1, 20)
		tween(bossFrame, 0.6, { Position = UDim2.new(0.5, -280, 0.88, 0) })
		bossFill.Size = UDim2.fromScale(0, 1)
		bossTrail.Size = UDim2.fromScale(0, 1)
		tween(bossFill, 1.2, { Size = UDim2.fromScale(1, 1) })
		tween(bossTrail, 1.2, { Size = UDim2.fromScale(1, 1) })
	end
	if data.name then
		bossName.Text = data.name
	end
	if typeof(data.ratio) == "number" and not data.visible then
		tween(bossFill, 0.15, { Size = UDim2.fromScale(data.ratio, 1) })
		task.delay(0.45, function()
			tween(bossTrail, 0.5, { Size = UDim2.fromScale(data.ratio, 1) })
		end)
	end
	if data.armored == true then
		bossState.Text = "NUQUE BLINDÉE  ·  VISE LES CHEVILLES"
		bossState.TextColor3 = GOLD
	elseif data.staggered == true then
		bossState.Text = "À GENOUX  ·  LA NUQUE !"
		bossState.TextColor3 = GREEN
	end
	if typeof(data.tendons) == "number" then
		for i, pip in bossPips do
			pip.BackgroundColor3 = if i <= data.tendons then Color3.fromRGB(80, 80, 80) else RED
		end
	end
end

function UI.countdown(label: string?, endsAt: number?)
	if not endsAt then
		countdown.Visible = false
		return
	end
	countdown.Visible = true
	countdownLabel.Text = label or ""
	countdown:SetAttribute("EndsAt", endsAt)
end

-- Résultats --------------------------------------------------------------------------------------
local function formatTime(seconds: number): string
	return `{math.floor(seconds / 60)} min {string.format("%02d", math.floor(seconds % 60))} s`
end

function UI.results(result: { [string]: any }, report: { [string]: any }, returnIn: number)
	for _, c in results:GetChildren() do
		c:Destroy()
	end
	results.Visible = true
	results.BackgroundTransparency = 1
	tween(results, 0.8, { BackgroundTransparency = 0.25 }, Enum.EasingStyle.Sine)
	local panel = frame(results, "Panneau", UDim2.fromOffset(640, 470), UDim2.new(0.5, -320, 0.5, -235), INK, 0.08)
	panel.ZIndex = 14
	corner(panel, 6)
	local s = Instance.new("UIStroke")
	s.Color = GOLD
	s.Transparency = 0.6
	s.Parent = panel
	local function t(
		name: string,
		size: UDim2,
		pos: UDim2,
		value: string,
		font: Enum.Font,
		ts: number,
		color: Color3?
	): TextLabel
		local l = text(panel, name, size, pos, value, font, ts, color)
		l.ZIndex = 15
		return l
	end
	local head = t(
		"Mission",
		UDim2.new(1, -40, 0, 20),
		UDim2.fromOffset(20, 18),
		"MISSION 01  ·  RAPPORT DE L'ESCOUADE DELCOURT",
		BOLD,
		13,
		GOLD
	)
	head.TextXAlignment = Enum.TextXAlignment.Left
	local title =
		t("Titre", UDim2.new(1, -40, 0, 40), UDim2.fromOffset(20, 40), "Le jour où tout bascule", SERIF, 30, PAPER)
	title.TextXAlignment = Enum.TextXAlignment.Left
	local reason =
		t("Raison", UDim2.new(1, -200, 0, 36), UDim2.fromOffset(20, 82), result.reason or "", SANS, 14, MUTED)
	reason.TextXAlignment = Enum.TextXAlignment.Left
	reason.TextYAlignment = Enum.TextYAlignment.Top

	-- Grand rang tamponné à droite.
	local rankColor = ({
		S = Color3.fromRGB(255, 214, 120),
		A = Color3.fromRGB(200, 230, 170),
		B = PAPER,
		C = MUTED,
		D = RED,
	} :: any)[report.rank] or PAPER
	local rank =
		t("Rang", UDim2.fromOffset(150, 150), UDim2.new(1, -170, 0, 22), report.rank or "?", SERIF, 120, rankColor)
	rank.TextTransparency = 1
	local rankLabel = t(
		"RangTexte",
		UDim2.fromOffset(150, 20),
		UDim2.new(1, -170, 0, 166),
		`RANG  ·  {report.score or 0} / 100`,
		BOLD,
		13,
		GOLD
	)
	rankLabel.TextTransparency = 1

	local rows = {
		{ "Titans abattus", `{report.kills or 0}` },
		{ "Civils sauvés", `{report.civiliansSaved or 0} / {report.civiliansTotal or 5}` },
		{ "Soldats survivants", `{report.soldiersAlive or 0} / {report.soldiersTotal or 4}` },
		{ "Temps", formatTime(report.duration or 0) },
		{ "Dégâts subis", `{report.damageTaken or 0}` },
		{ "Précision des coups", `{report.precision or 0} %` },
		{ "Objectif secondaire", if report.sideDone then "Accompli" else "Manqué" },
		{ "Survivants de la maison en feu", `{report.survivorsSaved or 0}` },
	}
	for i, row in rows do
		local y = 128 + (i - 1) * 30
		local l = t("Libellé", UDim2.fromOffset(300, 26), UDim2.fromOffset(20, y), row[1], SANS, 16, MUTED)
		l.TextXAlignment = Enum.TextXAlignment.Left
		local v = t("Valeur", UDim2.fromOffset(140, 26), UDim2.fromOffset(300, y), row[2], BOLD, 16, PAPER)
		v.TextXAlignment = Enum.TextXAlignment.Right
		l.TextTransparency = 1
		v.TextTransparency = 1
		task.delay(0.6 + i * 0.18, function()
			tween(l, 0.35, { TextTransparency = 0 })
			tween(v, 0.35, { TextTransparency = 0 })
		end)
	end
	local line = frame(panel, "Filet", UDim2.new(0, 0, 0, 1), UDim2.fromOffset(20, 378), GOLD, 0.3)
	line.ZIndex = 15
	task.delay(2.2, function()
		tween(line, 0.6, { Size = UDim2.new(1, -40, 0, 1) })
	end)
	local xp = t("XP", UDim2.fromOffset(280, 30), UDim2.fromOffset(20, 388), "", SERIF, 22, GOLD)
	xp.TextXAlignment = Enum.TextXAlignment.Left
	local coins = t("Pièces", UDim2.fromOffset(280, 30), UDim2.new(1, -300, 0, 388), "", SERIF, 22, GOLD)
	coins.TextXAlignment = Enum.TextXAlignment.Right
	local unlock = t("Suite", UDim2.new(1, -40, 0, 22), UDim2.fromOffset(20, 424), "", BOLD, 14, GREEN)
	local footer = t("Retour", UDim2.new(1, -40, 0, 18), UDim2.new(0, 20, 1, -22), "", SANS, 12, MUTED)
	footer.Name = "Retour"
	-- Rang : apparaît en grand puis se pose (tampon).
	task.delay(2.0, function()
		rank.TextSize = 200
		rank.TextTransparency = 0.6
		tween(rank, 0.45, { TextSize = 120, TextTransparency = 0 }, Enum.EasingStyle.Back)
		task.delay(0.3, function()
			tween(rankLabel, 0.4, { TextTransparency = 0 })
		end)
	end)
	-- Compteurs XP / pièces.
	task.delay(2.6, function()
		local start = os.clock()
		local targetXp = result.rewardXp or 0
		local targetCoins = result.rewardCoins or 0
		while os.clock() - start < 1.2 do
			local k = math.clamp((os.clock() - start) / 1.2, 0, 1)
			xp.Text = `+ {math.floor(targetXp * k)} XP`
			coins.Text = `+ {math.floor(targetCoins * k)} pièces`
			task.wait()
		end
		xp.Text = `+ {targetXp} XP`
		coins.Text = `+ {targetCoins} pièces`
		if result.success then
			unlock.Text = `MISSION SUIVANTE DÉBLOQUÉE  ·  {report.nextName or "Mission 02"}`
		end
	end)
	local deadline = os.clock() + returnIn
	task.spawn(function()
		while results.Visible and footer.Parent do
			footer.Text = `Retour au QG dans {math.max(0, math.ceil(deadline - os.clock()))} s`
			task.wait(0.25)
		end
	end)
end

function UI.hideResults()
	results.Visible = false
end

return UI
