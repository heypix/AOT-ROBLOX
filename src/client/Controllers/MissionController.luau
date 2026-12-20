--!strict
-- T028 : côté client des missions.
-- [F] dans la zone devant le tableau du QG -> petite cinématique (bandes noires, plan large de la
-- salle, travelling vers le tableau, les notes s'allument) -> écran des missions à droite, le
-- tableau reste visible à gauche. Le client ne fait que demander : le serveur décide (MissionService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local MissionData = require(ReplicatedStorage.Shared.Modules.MissionData)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local HudController = require(script.Parent.HudController)
script.Parent.Parent:WaitForChild("Modules"):WaitForChild("MissionUI") -- répliqué à part : on attend
local MissionUI = require(script.Parent.Parent.Modules.MissionUI)
local ExpeditionFX = require(script.Parent.Parent.Modules:WaitForChild("ExpeditionFX") :: ModuleScript)

type MissionStatus = Types.MissionStatus
type MissionResult = Types.MissionResult

local BOARD_FOV = 50
local BRASS = Color3.fromRGB(201, 164, 92)
local REFRESH_INTERVAL = 0.25

local player = Players.LocalPlayer

local MissionController = {}

local missionRequest: RemoteEvent
local status: MissionStatus = {
	phase = "Idle",
	participants = {},
	participantNames = {},
	kills = 0,
	secured = 0,
	target = 0,
}
local selectedId = MissionData.MISSIONS[1].id
local busy = false -- cinématique ou tableau ouvert
local boardOpen = false
local closing = false
local beacon: BillboardGui? = nil
local skipRequested = false
local savedFov = Config.ODM_FOV_BASE
local resultReturnAt: number? = nil
local lastObjective = ""

local board: BasePart? = nil
local notes: { [string]: BasePart } = {}
local prompt: ProximityPrompt? = nil
local selectedHighlight: Highlight

-- Outils ----------------------------------------------------------------------------

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function isMine(): boolean
	return table.find(status.participants, player.UserId) ~= nil
end

local function setControls(enabled: boolean)
	local playerScripts = player:FindFirstChild("PlayerScripts")
	local module = playerScripts and playerScripts:FindFirstChild("PlayerModule")
	if not module then
		return
	end
	local ok, controls = pcall(function()
		return (require :: any)(module):GetControls()
	end)
	if ok and controls then
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end
end

local function getRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function isAlive(): boolean
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

-- Joue un mouvement de caméra ; s'arrête tout de suite si le joueur passe la cinématique.
local function cameraMove(camera: Camera, goal: { [string]: any }, time: number, style: Enum.EasingStyle)
	if skipRequested then
		return
	end
	local tween = TweenService:Create(camera, TweenInfo.new(time, style, Enum.EasingDirection.InOut), goal)
	tween:Play()
	local elapsed = 0
	while elapsed < time and not skipRequested do
		elapsed += task.wait()
	end
	if skipRequested then
		tween:Cancel()
	end
end

local function flashNotes()
	local index = 0
	for _, mission in MissionData.MISSIONS do
		local note = notes[mission.id]
		if note then
			index += 1
			task.delay(index * 0.09, function()
				local flash = Instance.new("Highlight")
				flash.FillColor = BRASS
				flash.FillTransparency = 0.55
				flash.OutlineColor = BRASS
				flash.DepthMode = Enum.HighlightDepthMode.Occluded
				flash.Parent = note
				local tween =
					TweenService:Create(flash, TweenInfo.new(0.5), { FillTransparency = 1, OutlineTransparency = 1 })
				tween:Play()
				tween.Completed:Once(function()
					flash:Destroy()
				end)
			end)
		end
	end
end

local function highlightSelected()
	local note = if boardOpen then notes[selectedId] else nil
	selectedHighlight.Parent = note
end

-- Tableau -----------------------------------------------------------------------------

local function computeView(): MissionUI.BoardView
	local active = MissionData.get(status.missionId)
	local mine = isMine()
	local view: MissionUI.BoardView = {
		selectedId = selectedId,
		bannerText = nil,
		bannerButton = nil,
		departText = "PARTIR",
		departEnabled = true,
	}
	if not active or status.phase == "Idle" then
		return view
	end
	local soldiers = #status.participants
	local soldierText = `{soldiers} soldat{if soldiers > 1 then "s" else ""}`
	if status.phase == "Briefing" then
		local seconds = math.max(0, math.ceil((status.departAt or now()) - now()))
		if mine then
			view.bannerText = `Départ de « {active.name} » dans {seconds} s · {soldierText}`
			view.bannerButton = "Annuler"
			view.departText = `INSCRIT · DÉPART DANS {seconds} S`
			view.departEnabled = false
		else
			view.bannerText = `« {active.name} » part dans {seconds} s · {soldierText}`
			view.bannerButton = "Rejoindre"
			view.departText = if selectedId == active.id then "REJOINDRE" else "EXPÉDITION EN PRÉPARATION"
			view.departEnabled = selectedId == active.id
		end
	elseif status.phase == "Active" then
		view.bannerText = `« {active.name} » en cours · {status.kills}/{status.target} titans · {soldierText}`
		view.bannerButton = if mine then nil else "Rejoindre"
		view.departText = if selectedId == active.id and not mine then "REJOINDRE" else "EXPÉDITION EN COURS"
		view.departEnabled = selectedId == active.id and not mine
	else
		view.bannerText = `« {active.name} » se termine…`
		view.departText = "PATIENTE…"
		view.departEnabled = false
	end
	return view
end

local function renderBoard()
	if boardOpen then
		MissionUI.renderBoard(computeView())
	end
end

local function restoreCamera(animated: boolean)
	local camera = Workspace.CurrentCamera
	local root = getRoot()
	if camera and root and animated then
		local behind = root.CFrame * CFrame.new(0, 4, 12)
		local goal = CFrame.lookAt(behind.Position, root.Position + Vector3.new(0, 2, 0))
		local tween = TweenService:Create(
			camera,
			TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
			{ CFrame = goal, FieldOfView = savedFov }
		)
		tween:Play()
		tween.Completed:Wait()
	end
	if camera then
		camera.FieldOfView = savedFov
		camera.CameraType = Enum.CameraType.Custom
	end
end

local function closeBoard(animated: boolean)
	if not busy or closing then
		return
	end
	closing = true
	boardOpen = false
	skipRequested = true -- coupe une cinématique en cours
	highlightSelected()
	MissionUI.closeBoard(0.3)
	MissionUI.hideTitleCard(0.3)
	MissionUI.setSkipHint(false)
	restoreCamera(animated)
	MissionUI.setLetterbox(false, 0.4)
	setControls(true)
	HudController.setVisible(true)
	if prompt then
		prompt.Enabled = true
	end
	ExpeditionFX.clearBoard(false)
	player:SetAttribute("MissionBoardOpen", false)
	player:SetAttribute("MenuOpen", false)
	if beacon then
		beacon.Enabled = true
	end
	closing = false
	busy = false
end

local boardCallbacks: MissionUI.BoardCallbacks = {
	onSelect = function(missionId: string)
		selectedId = missionId
		highlightSelected()
		renderBoard()
	end,
	onDepart = function()
		missionRequest:FireServer("Start", selectedId)
	end,
	onJoin = function()
		if status.phase == "Briefing" and isMine() then
			missionRequest:FireServer("Leave")
		else
			missionRequest:FireServer("Join")
		end
	end,
	onClose = function()
		closeBoard(true)
	end,
}

-- Cinématique d'ouverture -------------------------------------------------------------

local function openBoard()
	local camera = Workspace.CurrentCamera
	local boardPart = board
	if busy or not camera or not boardPart or not getRoot() or not isAlive() then
		return
	end
	if player:GetAttribute("InExpedition") == true and status.phase ~= "Briefing" then
		return
	end
	busy = true
	player:SetAttribute("MissionBoardOpen", true)
	ExpeditionFX.clearBoard(true)
	player:SetAttribute("MenuOpen", true)
	if beacon then
		beacon.Enabled = false
	end
	missionRequest:FireServer("Sync")
	boardOpen = false
	skipRequested = false
	if prompt then
		prompt.Enabled = false
	end
	setControls(false)
	HudController.setVisible(false)
	savedFov = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable
	MissionUI.setLetterbox(true, 0.5)
	MissionUI.setSkipHint(true)

	-- Plans calculés depuis le tableau : sa face avant (LookVector) regarde la salle.
	local boardCFrame = boardPart.CFrame
	local front = boardCFrame.LookVector
	local center = boardCFrame.Position
	local right = (-front):Cross(Vector3.yAxis).Unit -- la droite de la caméra qui regarde le tableau
	local up = Vector3.yAxis
	local wideStart = CFrame.lookAt(center + front * 27 - right * 7 + up * 6, center + up * 2)
	local wideEnd = CFrame.lookAt(center + front * 24 + right * 3 + up * 3, center + up)
	-- Plan final : le tableau à gauche de l'écran, l'écran des missions à droite.
	local final = CFrame.lookAt(center + front * 21 + right * 6.5 + up * 0.5, center + right * 6.5)

	cameraMove(camera, { CFrame = wideStart }, 0.38, Enum.EasingStyle.Quad)
	if not busy or closing then
		return
	end
	MissionUI.showTitleCard("Ordres de mission", "Trost  ·  Bataillon d’exploration")
	cameraMove(camera, { CFrame = wideEnd }, 0.65, Enum.EasingStyle.Sine)
	flashNotes()
	cameraMove(camera, { CFrame = final, FieldOfView = BOARD_FOV }, 0.55, Enum.EasingStyle.Quart)
	if not busy or closing then
		return -- fermé pendant la cinématique (mort, départ)
	end
	camera.CFrame = final
	camera.FieldOfView = BOARD_FOV
	skipRequested = false
	MissionUI.setSkipHint(false)
	MissionUI.hideTitleCard(0.4)

	boardOpen = true
	highlightSelected()
	MissionUI.openBoard(boardCallbacks)
	renderBoard()
end

-- Événements du serveur ------------------------------------------------------------------

local function travel(payload: unknown)
	if typeof(payload) ~= "table" then
		return
	end
	local data = payload :: { title: string?, subtitle: string?, landing: Vector3? }
	if busy then
		closeBoard(false)
	end
	resultReturnAt = nil
	MissionUI.hideResult()
	MissionUI.fadeIn(data.title or "", data.subtitle or "", 0.5)
	task.delay(Config.MISSION_TRAVEL_FADE + 0.6, function()
		MissionUI.fadeOut(0.9)
		if data.landing and status.phase == "Active" and isMine() then
			ExpeditionFX.arrive(data.landing, MissionUI, HudController)
		end
	end)
end

-- Ambiance locale. Les joueurs restés à Trost gardent la lumière du QG.
local lighting = game:GetService("Lighting")
local originalTime: number? = nil
local ambient: ColorCorrectionEffect? = nil
local ambientId: string? = nil
local function updateLight()
	local id = if status.phase == "Active" and isMine() then status.missionId else nil
	if ambientId == id then
		return
	end
	ambientId = id
	if ambient then
		ambient:Destroy()
		ambient = nil
	end
	if originalTime then
		lighting.ClockTime = originalTime
		originalTime = nil
	end
	if not id then
		return
	end
	local mission = MissionData.get(id)
	if not mission then
		return
	end
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "Lumière de mission"
	tint.Contrast = 0.06
	tint.Saturation = -0.08
	if id == "nuit_sans_aube" then
		originalTime = lighting.ClockTime
		lighting.ClockTime = 5.45
		tint.TintColor = Color3.fromRGB(193, 219, 255)
		tint.Brightness = 0.065
	elseif mission.sector == "Foret" then
		tint.TintColor = Color3.fromRGB(236, 255, 219)
	elseif mission.sector == "Port" then
		tint.TintColor = Color3.fromRGB(213, 236, 255)
		tint.Saturation = -0.23
	elseif mission.sector == "Ruines" then
		tint.TintColor = Color3.fromRGB(255, 215, 179)
		tint.Saturation = -0.2
	else
		tint.TintColor = Color3.fromRGB(255, 244, 227)
	end
	tint.Parent = lighting
	ambient = tint
end

local function onMissionEvent(kind: unknown, payload: unknown)
	if kind == "Status" and typeof(payload) == "table" then
		local previous = status.phase
		status = payload :: MissionStatus
		updateLight()
		ExpeditionFX.status(status, MissionData.get(status.missionId), isMine())
		if status.missionId and (previous == "Idle" or previous ~= status.phase) then
			selectedId = status.missionId
		end
		renderBoard()
	elseif kind == "Travel" then
		travel(payload)
	elseif kind == "Result" and typeof(payload) == "table" then
		local result = payload :: MissionResult
		if result.scenario and result.report then
			-- Mission scénarisée : l'écran de résultats est celui du scénario (Mission01Controller).
			local wait = result.report.resultTime
			resultReturnAt = nil
			local _ = wait
		else
			resultReturnAt = os.clock() + Config.MISSION_RESULT_TIME
			MissionUI.showResult(result, Config.MISSION_RESULT_TIME)
		end
	elseif kind == "Notice" and typeof(payload) == "string" then
		MissionUI.notice(payload)
	end
end

-- Objectif du HUD (haut gauche) -------------------------------------------------------

local function refreshObjective()
	local mission = MissionData.get(status.missionId)
	local title: string, detail: string
	if mission and mission.scenario and isMine() and (status.phase == "Active" or status.phase == "Ended") then
		return -- le scénario affiche ses propres objectifs
	elseif mission and isMine() and (status.phase == "Active" or status.phase == "Ended") then
		local remaining = if status.endsAt then status.endsAt - now() else 0
		title = mission.name
		detail = `Titans {status.kills}/{status.target}`
			.. (if mission.taskCount > 0 then ` · {mission.taskLabel} {status.secured}/{mission.taskCount}` else "")
			.. ` · {MissionData.formatTime(remaining)}`
	elseif mission and isMine() and status.phase == "Briefing" then
		title = mission.name
		detail = `Départ dans {math.max(0, math.ceil((status.departAt or now()) - now()))} s`
	else
		title = if player:GetAttribute("AtTraining") then "Entraînement" else "Quartier général"
		detail = `[M] Tableau   ·   [{Config.MISSION_PROMPT_KEY.Name}] Consulter`
	end
	local key = title .. "|" .. detail
	if key ~= lastObjective then
		lastObjective = key
		HudController.setObjective(title, detail)
	end
end

local function refreshLoop()
	while true do
		task.wait(REFRESH_INTERVAL)
		refreshObjective()
		if boardOpen and status.phase == "Briefing" then
			renderBoard() -- compte à rebours
		end
		local returnAt = resultReturnAt
		if returnAt then
			MissionUI.setResultFooter(`Retour au QG dans {math.max(0, math.ceil(returnAt - os.clock()))} s`)
		end
	end
end

-- Démarrage ----------------------------------------------------------------------------

local function bindQG()
	local qg = Workspace:WaitForChild("QG_Trost"):WaitForChild("Expeditions")
	local boardPart = qg:WaitForChild(Tags.MISSION_BOARD)
	local zone = qg:WaitForChild(Tags.MISSION_ZONE)
	if not boardPart:IsA("BasePart") then
		warn("[MissionController] MissionBoard doit être une BasePart")
		return
	end
	board = boardPart
	local marker = Instance.new("BillboardGui")
	marker.Name = "OrdresTrost"
	marker.Adornee = boardPart
	marker.StudsOffsetWorldSpace = Vector3.new(0, 8.5, 0)
	marker.MaxDistance = 145
	marker.Size = UDim2.fromOffset(168, 30)
	marker.AlwaysOnTop = true
	local title = Instance.new("TextLabel")
	title.Size = UDim2.fromScale(1, 1)
	title.BackgroundTransparency = 0.12
	title.BackgroundColor3 = Color3.fromRGB(21, 46, 39)
	title.Text = "◆   EXPÉDITIONS"
	title.Font = Enum.Font.GothamBold
	title.TextColor3 = Color3.fromRGB(243, 212, 153)
	title.TextSize = 15
	title.Parent = marker
	marker.Parent = player:WaitForChild("PlayerGui")
	beacon = marker
	local notesFolder = qg:FindFirstChild(Tags.MISSION_NOTES)
	if notesFolder then
		for _, note in notesFolder:GetChildren() do
			local id = note:GetAttribute(Tags.ATTR_MISSION_ID)
			if note:IsA("BasePart") and typeof(id) == "string" then
				notes[id] = note
			end
		end
	end
	local found: ProximityPrompt? = nil
	for _ = 1, 20 do -- l'invite est créée par le serveur juste après la zone
		found = zone:FindFirstChildWhichIsA("ProximityPrompt", true)
		if found then
			break
		end
		task.wait(0.25)
	end
	if not found then
		warn("[MissionController] invite du tableau introuvable")
		return
	end
	prompt = found
	found.Triggered:Connect(function(who: Player)
		if who == player then
			openBoard()
		end
	end)
end

function MissionController.Init(_self: any)
	missionRequest = Remotes.get("MissionRequest")
	selectedHighlight = Instance.new("Highlight")
	selectedHighlight.FillColor = BRASS
	selectedHighlight.FillTransparency = 0.75
	selectedHighlight.OutlineColor = BRASS
	selectedHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
end

function MissionController.Start(_self: any)
	MissionUI.build(player:WaitForChild("PlayerGui"))
	Remotes.get("MissionEvent").OnClientEvent:Connect(onMissionEvent)
	missionRequest:FireServer("Sync")

	UserInputService.InputBegan:Connect(function(input: InputObject, _processed: boolean)
		if not busy or boardOpen then
			return
		end
		if
			input.KeyCode == Enum.KeyCode.Space
			or input.KeyCode == Enum.KeyCode.ButtonA
			or input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			skipRequested = true
		end
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if
			boardOpen
			and not processed
			and (input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.ButtonB)
		then
			closeBoard(true)
		end
	end)

	player.CharacterAdded:Connect(function(character: Model)
		local humanoid = character:WaitForChild("Humanoid") :: Humanoid
		humanoid.Died:Once(function()
			if busy then
				closeBoard(false)
			end
		end)
	end)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			if busy then
				closeBoard(false)
			end
		end)
	end

	task.spawn(bindQG)
	refreshObjective()
	task.spawn(refreshLoop)
end

return MissionController
