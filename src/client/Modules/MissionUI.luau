--!strict
-- T028 : écrans des missions (tableau, bandes de cinéma, fondu de voyage, résultat, messages).
-- Uniquement de l'affichage : MissionController décide quoi montrer et quand.
-- Style du lobby (docs/ui/LOBBY.md) : fond sombre, laiton, texte crème.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local MissionData = require(ReplicatedStorage.Shared.Modules.MissionData)

type MissionDefinition = Types.MissionDefinition
type MissionResult = Types.MissionResult

export type BoardCallbacks = {
	onSelect: (missionId: string) -> (),
	onDepart: () -> (),
	onJoin: () -> (),
	onClose: () -> (),
}

-- Ce que le tableau doit afficher, calculé par MissionController.
export type BoardView = {
	selectedId: string,
	bannerText: string?, -- expédition en préparation / en cours (nil = caché)
	bannerButton: string?, -- texte du bouton du bandeau (nil = pas de bouton)
	departText: string,
	departEnabled: boolean,
}

local TITLE_FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local BODY_FONT = Font.fromEnum(Enum.Font.Gotham)
local CREAM = Color3.fromRGB(242, 238, 230)
local MUTED = Color3.fromRGB(187, 193, 184)
local BRASS = Color3.fromRGB(227, 188, 118)
local DARK = Color3.fromRGB(22, 33, 35)
local PANEL = Color3.fromRGB(12, 21, 24)
local RED = Color3.fromRGB(190, 60, 50)
local DESIGN_HEIGHT = 1028
local PANEL_SIZE = Vector2.new(540, 800)

local MissionUI = {}

local gui: ScreenGui
local scale: UIScale
local topBar: Frame
local bottomBar: Frame
local titleCard: Frame
local titleLabel: TextLabel
local subtitleLabel: TextLabel
local skipHint: TextLabel
local panel: CanvasGroup
local bannerFrame: Frame
local bannerLabel: TextLabel
local bannerButton: TextButton
local list: ScrollingFrame
local detailName: TextLabel
local detailBriefing: TextLabel
local detailStats: TextLabel
local departButton: TextButton
local fade: Frame
local fadeTitle: TextLabel
local ribbon: Frame
local fadeSubtitle: TextLabel
local result: CanvasGroup
local resultTitle: TextLabel
local resultBody: TextLabel
local resultFooter: TextLabel
local noticeLabel: TextLabel

local rows: { [string]: TextButton } = {}
local callbacks: BoardCallbacks? = nil
local noticeToken = 0

local function tween(instance: Instance, time: number, goal: { [string]: any }, style: Enum.EasingStyle?): Tween
	local t = TweenService:Create(
		instance,
		TweenInfo.new(time, style or Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		goal
	)
	t:Play()
	return t
end

local function text(parent: Instance, value: string, size: number, color: Color3?, font: Font?): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = font or TITLE_FONT
	label.Text = value
	label.TextSize = size
	label.TextColor3 = color or CREAM
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Top
	label.TextWrapped = true
	label.Parent = parent
	return label
end

local function stroke(parent: Instance, color: Color3, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function corner(parent: Instance, radius: number)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = parent
end

local function button(parent: Instance, value: string, primary: boolean): TextButton
	local b = Instance.new("TextButton")
	b.AutoButtonColor = true
	b.BackgroundColor3 = if primary then BRASS else DARK
	b.FontFace = TITLE_FONT
	b.Text = value
	b.TextSize = 20
	b.TextColor3 = if primary then DARK else CREAM
	b.Parent = parent
	corner(b, 4)
	stroke(b, BRASS, if primary then 0 else 1.5)
	return b
end

local function updateScale()
	local camera = Workspace.CurrentCamera
	if camera then
		scale.Scale = math.clamp(
			math.min(camera.ViewportSize.Y / DESIGN_HEIGHT, (camera.ViewportSize.X - 32) / PANEL_SIZE.X),
			0.3,
			1.25
		)
	end
end

-- Construction ------------------------------------------------------------------

local function buildCinema()
	topBar = Instance.new("Frame")
	topBar.Name = "LetterboxTop"
	topBar.BackgroundColor3 = Color3.new(0, 0, 0)
	topBar.BorderSizePixel = 0
	topBar.Size = UDim2.fromScale(1, 0.11)
	topBar.Position = UDim2.fromScale(0, -0.11)
	topBar.Parent = gui
	bottomBar = topBar:Clone()
	bottomBar.Name = "LetterboxBottom"
	bottomBar.Position = UDim2.fromScale(0, 1)
	bottomBar.Parent = gui

	titleCard = Instance.new("Frame")
	titleCard.BackgroundTransparency = 1
	titleCard.AnchorPoint = Vector2.new(0, 1)
	titleCard.Position = UDim2.new(0, 60, 0.86, 0)
	titleCard.Size = UDim2.fromOffset(700, 110)
	titleCard.Visible = false
	titleCard.Parent = gui
	local cardScale = Instance.new("UIScale")
	cardScale.Parent = titleCard
	titleLabel = text(titleCard, "", 46, BRASS)
	titleLabel.Size = UDim2.new(1, 0, 0, 56)
	titleLabel.TextStrokeTransparency = 0.5
	subtitleLabel = text(titleCard, "", 22, CREAM, BODY_FONT)
	subtitleLabel.Position = UDim2.fromOffset(2, 60)
	subtitleLabel.Size = UDim2.new(1, 0, 0, 30)
	subtitleLabel.TextStrokeTransparency = 0.6

	skipHint = text(gui, "Clic ou Espace pour passer", 16, MUTED, BODY_FONT)
	skipHint.AnchorPoint = Vector2.new(1, 0.5)
	skipHint.Position = UDim2.new(1, -30, 0.945, 0)
	skipHint.Size = UDim2.fromOffset(300, 20)
	skipHint.TextXAlignment = Enum.TextXAlignment.Right
	skipHint.Visible = false
end

local function buildPanel()
	panel = Instance.new("CanvasGroup")
	panel.Name = "MissionBoard"
	panel.AnchorPoint = Vector2.new(1, 0.5)
	panel.Position = UDim2.new(1, -16, 0.5, 0)
	panel.Size = UDim2.fromOffset(PANEL_SIZE.X, PANEL_SIZE.Y)
	panel.BackgroundColor3 = PANEL
	panel.BackgroundTransparency = 0.08
	panel.GroupTransparency = 1
	panel.Visible = false
	panel.Parent = gui
	corner(panel, 6)
	stroke(panel, BRASS, 2)
	scale = Instance.new("UIScale")
	scale.Parent = panel

	local header = text(panel, "TABLEAU DES MISSIONS", 30, BRASS)
	header.Position = UDim2.fromOffset(26, 20)
	header.Size = UDim2.fromOffset(490, 36)
	local sub = text(panel, "Quartier général · choisis ton expédition", 18, MUTED, BODY_FONT)
	sub.Position = UDim2.fromOffset(28, 58)
	sub.Size = UDim2.fromOffset(490, 22)
	local divider = Instance.new("Frame")
	divider.BackgroundColor3 = BRASS
	divider.BorderSizePixel = 0
	divider.Position = UDim2.fromOffset(26, 88)
	divider.Size = UDim2.fromOffset(488, 1)
	divider.Parent = panel

	bannerFrame = Instance.new("Frame")
	bannerFrame.BackgroundColor3 = Color3.fromRGB(38, 57, 55)
	bannerFrame.Position = UDim2.fromOffset(26, 98)
	bannerFrame.Size = UDim2.fromOffset(488, 46)
	bannerFrame.Visible = false
	bannerFrame.Parent = panel
	corner(bannerFrame, 4)
	bannerLabel = text(bannerFrame, "", 15, CREAM)
	bannerLabel.Position = UDim2.fromOffset(12, 6)
	bannerLabel.Size = UDim2.fromOffset(330, 36)
	bannerLabel.TextYAlignment = Enum.TextYAlignment.Center
	bannerButton = button(bannerFrame, "Rejoindre", true)
	bannerButton.TextSize = 17
	bannerButton.AnchorPoint = Vector2.new(1, 0.5)
	bannerButton.Position = UDim2.new(1, -8, 0.5, 0)
	bannerButton.Size = UDim2.fromOffset(130, 32)
	bannerButton.Activated:Connect(function()
		if callbacks then
			callbacks.onJoin()
		end
	end)

	list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Position = UDim2.fromOffset(26, 152)
	list.Size = UDim2.fromOffset(494, 360)
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = BRASS
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = panel
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	for index, mission in MissionData.MISSIONS do
		local info = MissionData.DIFFICULTIES[mission.difficulty]
		local row = Instance.new("TextButton")
		row.Name = mission.id
		row.LayoutOrder = index
		row.AutoButtonColor = false
		row.Text = ""
		row.BackgroundColor3 = DARK
		row.Size = UDim2.fromOffset(480, 54)
		row.Parent = list
		corner(row, 4)
		local rowStroke = stroke(row, BRASS, 0)
		rowStroke.Name = "Selected"
		local accent = Instance.new("Frame")
		accent.BackgroundColor3 = info.color
		accent.BorderSizePixel = 0
		accent.Size = UDim2.new(0, 4, 1, 0)
		accent.Parent = row
		local name = text(row, mission.name, 19, CREAM)
		name.Position = UDim2.fromOffset(16, 6)
		name.Size = UDim2.fromOffset(320, 24)
		name.TextWrapped = false
		name.TextTruncate = Enum.TextTruncate.AtEnd
		local zone = text(row, `{mission.zone} · rang conseillé {info.rank}`, 15, MUTED, BODY_FONT)
		zone.Position = UDim2.fromOffset(16, 30)
		zone.Size = UDim2.fromOffset(320, 18)
		local badge = text(row, info.label, 15, Color3.new(1, 1, 1))
		badge.BackgroundTransparency = 0
		badge.BackgroundColor3 = info.color
		badge.AnchorPoint = Vector2.new(1, 0.5)
		badge.Position = UDim2.new(1, -12, 0.5, 0)
		badge.Size = UDim2.fromOffset(110, 26)
		badge.TextXAlignment = Enum.TextXAlignment.Center
		badge.TextYAlignment = Enum.TextYAlignment.Center
		corner(badge, 3)
		badge.BackgroundTransparency = 0.83
		badge.TextColor3 = info.color:Lerp(CREAM,0.42)
		row.MouseEnter:Connect(function()
			tween(accent,0.16,{Size=UDim2.new(0,8,1,0)})
			tween(name,0.16,{Position=UDim2.fromOffset(22,6)})
		end)
		row.MouseLeave:Connect(function()
			tween(accent,0.2,{Size=UDim2.new(0,4,1,0)})
			tween(name,0.2,{Position=UDim2.fromOffset(16,6)})
		end)
		row.Activated:Connect(function()
			if callbacks then
				callbacks.onSelect(mission.id)
			end
		end)
		rows[mission.id] = row
	end

	local detailTop = 520
	local divider2 = divider:Clone()
	divider2.Position = UDim2.fromOffset(26, detailTop)
	divider2.Parent = panel
	detailName = text(panel, "", 24, BRASS)
	detailName.Position = UDim2.fromOffset(26, detailTop + 10)
	detailName.Size = UDim2.fromOffset(488, 30)
	detailBriefing = text(panel, "", 16, CREAM, BODY_FONT)
	detailBriefing.Position = UDim2.fromOffset(26, detailTop + 44)
	detailBriefing.Size = UDim2.fromOffset(488, 48)
	detailStats = text(panel, "", 17, MUTED, BODY_FONT)
	detailStats.Position = UDim2.fromOffset(26, detailTop + 98)
	detailStats.Size = UDim2.fromOffset(488, 110)
	detailStats.RichText = true
	detailStats.LineHeight = 1.15

	departButton = button(panel, "PARTIR", true)
	departButton.Position = UDim2.fromOffset(26, PANEL_SIZE.Y - 64)
	departButton.Size = UDim2.fromOffset(320, 44)
	departButton.Activated:Connect(function()
		if callbacks and departButton.Active then
			callbacks.onDepart()
		end
	end)
	local closeButton = button(panel, "FERMER", false)
	closeButton.Position = UDim2.fromOffset(358, PANEL_SIZE.Y - 64)
	closeButton.Size = UDim2.fromOffset(156, 44)
	closeButton.Activated:Connect(function()
		if callbacks then
			callbacks.onClose()
		end
	end)
end

local function buildFade()
	fade = Instance.new("Frame")
	fade.Name = "TravelFade"
	fade.BackgroundColor3 = Color3.new(0, 0, 0)
	fade.BackgroundTransparency = 1
	fade.Size = UDim2.fromScale(1, 1)
	fade.ZIndex = 20
	fade.Visible = false
	fade.Parent = gui
	fade.BackgroundColor3 = Color3.fromRGB(9,16,19)
	ribbon = Instance.new("Frame")
	ribbon.BackgroundColor3 = BRASS
	ribbon.BorderSizePixel = 0
	ribbon.AnchorPoint = Vector2.new(.5,.5)
	ribbon.Position = UDim2.fromScale(.5,.5)
	ribbon.ZIndex = 21
	ribbon.Parent = fade
	fadeTitle = text(fade, "", 40, BRASS)
	fadeTitle.AnchorPoint = Vector2.new(0.5, 0.5)
	fadeTitle.Position = UDim2.new(.5,0,.5,-40)
	fadeTitle.Size = UDim2.new(.9,0,0,56)
	fadeTitle.TextScaled=true
	local maxSize=Instance.new("UITextSizeConstraint",fadeTitle)
	maxSize.MaxTextSize=40
	fadeTitle.TextXAlignment = Enum.TextXAlignment.Center
	fadeTitle.TextTransparency = 1
	fadeTitle.ZIndex = 21
	fadeSubtitle = text(fade, "", 22, CREAM, BODY_FONT)
	fadeSubtitle.AnchorPoint = Vector2.new(0.5, 0.5)
	fadeSubtitle.Position = UDim2.new(.5,0,.5,30)
	fadeSubtitle.Size = UDim2.new(.9,0,0,30)
	fadeSubtitle.TextScaled=true
	local subSize=Instance.new("UITextSizeConstraint",fadeSubtitle)
	subSize.MaxTextSize=19
	fadeSubtitle.TextXAlignment = Enum.TextXAlignment.Center
	fadeSubtitle.TextTransparency = 1
	fadeSubtitle.ZIndex = 21
end

local function buildResult()
	result = Instance.new("CanvasGroup")
	result.Name = "MissionResult"
	result.AnchorPoint = Vector2.new(0.5, 0.5)
	result.Position = UDim2.fromScale(0.5, 0.45)
	result.Size = UDim2.fromOffset(520, 330)
	result.BackgroundColor3 = PANEL
	result.BackgroundTransparency = 0.05
	result.GroupTransparency = 1
	result.Visible = false
	result.ZIndex = 10
	result.Parent = gui
	corner(result, 6)
	stroke(result, BRASS, 2)
	local resultScale = Instance.new("UIScale")
	resultScale.Parent = result
	scale:GetPropertyChangedSignal("Scale"):Connect(function()
		resultScale.Scale = scale.Scale
	end)
	resultTitle = text(result, "", 36, BRASS)
	resultTitle.Position = UDim2.fromOffset(0, 24)
	resultTitle.Size = UDim2.new(1, 0, 0, 44)
	resultTitle.TextXAlignment = Enum.TextXAlignment.Center
	resultBody = text(result, "", 20, CREAM, BODY_FONT)
	resultBody.Position = UDim2.fromOffset(40, 84)
	resultBody.Size = UDim2.fromOffset(440, 190)
	resultBody.RichText = true
	resultBody.LineHeight = 1.2
	resultFooter = text(result, "", 16, MUTED, BODY_FONT)
	resultFooter.Position = UDim2.fromOffset(0, 292)
	resultFooter.Size = UDim2.new(1, 0, 0, 20)
	resultFooter.TextXAlignment = Enum.TextXAlignment.Center
end

function MissionUI.build(playerGui: Instance)
	gui = Instance.new("ScreenGui")
	gui.Name = "MissionUI"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	buildCinema()
	buildPanel()
	buildFade()
	buildResult()

	noticeLabel = text(gui, "", 20, CREAM, BODY_FONT)
	noticeLabel.AnchorPoint = Vector2.new(0.5, 0)
	noticeLabel.Position = UDim2.fromScale(0.5, 0.16)
	noticeLabel.Size = UDim2.fromOffset(700, 28)
	noticeLabel.TextXAlignment = Enum.TextXAlignment.Center
	noticeLabel.TextStrokeTransparency = 0.3
	noticeLabel.TextTransparency = 1
	noticeLabel.TextStrokeTransparency = 1
	noticeLabel.ZIndex = 30

	gui.Parent = playerGui
	updateScale()
	local camera = Workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end
end

-- Cinématique -------------------------------------------------------------------

function MissionUI.setLetterbox(shown: boolean, time: number)
	tween(topBar, time, { Position = UDim2.fromScale(0, if shown then 0 else -0.11) })
	tween(bottomBar, time, { Position = UDim2.fromScale(0, if shown then 0.89 else 1) })
end

function MissionUI.showTitleCard(title: string, subtitle: string)
	titleLabel.Text = title
	subtitleLabel.Text = subtitle
	titleLabel.TextTransparency = 1
	subtitleLabel.TextTransparency = 1
	titleCard.Position = UDim2.new(0, 40, 0.86, 0)
	titleCard.Visible = true
	tween(titleCard, 0.6, { Position = UDim2.new(0, 60, 0.86, 0) })
	tween(titleLabel, 0.5, { TextTransparency = 0 })
	task.delay(0.2, function()
		tween(subtitleLabel, 0.5, { TextTransparency = 0 })
	end)
end

function MissionUI.hideTitleCard(time: number)
	tween(titleLabel, time, { TextTransparency = 1 })
	tween(subtitleLabel, time, { TextTransparency = 1 })
	task.delay(time, function()
		if titleLabel.TextTransparency >= 1 then
			titleCard.Visible = false
		end
	end)
end

function MissionUI.setSkipHint(shown: boolean)
	skipHint.Visible = shown
end

-- Tableau ------------------------------------------------------------------------

function MissionUI.openBoard(boardCallbacks: BoardCallbacks)
	callbacks = boardCallbacks
	panel.Visible = true
	panel.Position = UDim2.new(1, 0, 0.5, 0)
	tween(panel, 0.45, { GroupTransparency = 0, Position = UDim2.new(1, -16, 0.5, 0) }, Enum.EasingStyle.Quint)
end

function MissionUI.closeBoard(time: number)
	callbacks = nil
	if not panel.Visible then
		return
	end
	tween(panel, time, { GroupTransparency = 1, Position = UDim2.new(1, 0, 0.5, 0) })
	task.delay(time, function()
		if not callbacks then
			panel.Visible = false
		end
	end)
end

function MissionUI.renderBoard(view: BoardView)
	for id, row in rows do
		local selectedStroke = row:FindFirstChild("Selected") :: UIStroke?
		if selectedStroke then
			selectedStroke.Thickness = if id == view.selectedId then 2 else 0
		end
		tween(row,0.2,{BackgroundColor3=if id == view.selectedId then Color3.fromRGB(57, 71, 62) else DARK})
	end

	local mission = MissionData.get(view.selectedId)
	if mission then
		local info = MissionData.DIFFICULTIES[mission.difficulty]
		local hex = info.color:ToHex()
		if detailName.Text ~= mission.name then
			detailName.TextTransparency=1
			detailName.Position=UDim2.fromOffset(42,530)
			tween(detailName,.26,{TextTransparency=0,Position=UDim2.fromOffset(26,530)})
			detailBriefing.TextTransparency=1
			tween(detailBriefing,.36,{TextTransparency=0})
		end
		detailName.Text = mission.name
		detailBriefing.Text = mission.briefing
		detailStats.Text = table.concat({
			`Zone : <font color="#F2EEE6">{mission.zone}</font>   ·   Difficulté : <font color="#{hex}">{info.label}</font>`,
			`Objectifs   <font color="#F2EEE6">{mission.titanCount} titans</font>` .. (if mission.taskCount > 0
				then `   ·   <font color="#F2EEE6">{mission.taskCount} {mission.taskLabel}</font>`
				else ""),
			`Temps limite : <font color="#F2EEE6">{MissionData.formatTime(mission.timeLimit)}</font>   ·   Puissance des titans : <font color="#F2EEE6">×{mission.titanStrength}</font>`,
			`Récompenses : <font color="#C9A45C">{mission.rewardCoins} pièces · {mission.rewardXp} XP</font>`,
		}, "\n")
	end

	bannerFrame.Visible = true
	local soldier = game:GetService("Players").LocalPlayer
	bannerLabel.Size = UDim2.fromOffset(if view.bannerButton then 330 else 460, 36)
	bannerLabel.Text = view.bannerText
		or `Session     {soldier:GetAttribute("MissionCoins") or 0} pièces    ·    {soldier:GetAttribute("MissionXP") or 0} XP    ·    Victoires   {soldier:GetAttribute(
			"MissionWins"
		) or 0}`
	bannerButton.Visible = view.bannerButton ~= nil
	bannerButton.Text = view.bannerButton or ""

	departButton.Text = view.departText
	departButton.Active = view.departEnabled
	departButton.AutoButtonColor = view.departEnabled
	departButton.BackgroundColor3 = if view.departEnabled then BRASS else Color3.fromRGB(90, 80, 64)
end

-- Voyage (fondu au noir) -----------------------------------------------------------

function MissionUI.fadeIn(title: string, subtitle: string, time: number)
	fade.Visible = true
	ribbon.Size=UDim2.fromOffset(0,1)
	tween(ribbon,time*2.3,{Size=UDim2.new(.34,0,0,1)})
	fadeTitle.Position=UDim2.new(.5,0,.5,-21)
	tween(fadeTitle,time*1.6,{Position=UDim2.new(.5,0,.5,-40)})
	fadeTitle.Text = title
	fadeSubtitle.Text = subtitle
	tween(fade, time, { BackgroundTransparency = 0 })
	tween(fadeTitle, time, { TextTransparency = 0 })
	tween(fadeSubtitle, time * 1.4, { TextTransparency = 0 })
end

function MissionUI.fadeOut(time: number)
	tween(ribbon,time*.7,{Size=UDim2.fromOffset(0,1)})
	tween(fade, time, { BackgroundTransparency = 1 })
	tween(fadeTitle, time * 0.6, { TextTransparency = 1 })
	tween(fadeSubtitle, time * 0.6, { TextTransparency = 1 })
	task.delay(time, function()
		if fade.BackgroundTransparency >= 1 then
			fade.Visible = false
		end
	end)
end

-- Résultat ---------------------------------------------------------------------------

function MissionUI.showResult(data: MissionResult, returnIn: number)
	local mission = MissionData.get(data.missionId)
	resultTitle.Text = if data.success then "MISSION ACCOMPLIE" else "MISSION ÉCHOUÉE"
	resultTitle.TextColor3 = if data.success then BRASS else RED
	resultBody.Text = table.concat({
		`<font color="#AFA89B">{if mission then mission.name else ""}</font>`,
		data.reason,
		"",
		`Titans   <b>{data.kills}/{data.target}</b>` .. (if mission and mission.taskCount > 0
			then `    ·    {mission.taskLabel}   <b>{data.secured}/{mission.taskCount}</b>`
			else ""),
		`Durée : <b>{MissionData.formatTime(data.duration)}</b>`,
		`Récompenses : <font color="#C9A45C"><b>{data.rewardCoins} pièces · {data.rewardXp} XP</b></font>`,
	}, "\n")
	resultFooter.Text = `Retour au QG dans {math.ceil(returnIn)} s`
	result.Visible = true
	result.Position = UDim2.fromScale(0.5, 0.5)
	tween(result, 0.5, { GroupTransparency = 0, Position = UDim2.fromScale(0.5, 0.45) }, Enum.EasingStyle.Back)
end

function MissionUI.setResultFooter(value: string)
	resultFooter.Text = value
end

function MissionUI.hideResult()
	if not result.Visible then
		return
	end
	tween(result, 0.3, { GroupTransparency = 1 })
	task.delay(0.3, function()
		result.Visible = false
	end)
end

function MissionUI.isResultShown(): boolean
	return result.Visible
end

-- Message court au milieu de l'écran (refus du serveur, joueur tombé...).
function MissionUI.notice(value: string)
	noticeToken += 1
	local token = noticeToken
	noticeLabel.Text = value
	tween(noticeLabel, 0.25, { TextTransparency = 0, TextStrokeTransparency = 0.3 })
	task.delay(4, function()
		if token == noticeToken then
			tween(noticeLabel, 0.6, { TextTransparency = 1, TextStrokeTransparency = 1 })
		end
	end)
end

return MissionUI
