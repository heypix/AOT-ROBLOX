--!strict
-- Mission 01 « Le jour où tout bascule » (client) : reçoit les signaux du scénario (ScenarioEvent)
-- et joue cinématiques, interface, musique et ambiance. Le serveur décide de tout le reste.
-- Cinématiques : intro (~24 s, passable), alerte (~16 s), entrée du titan anormal (~7 s),
-- coup final au ralenti, fermeture de la herse, fin sur le rempart (~22 s).

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Data = require(ReplicatedStorage.Shared.Modules.Mission01Data)
local HudController = require(script.Parent.HudController)
local Modules = script.Parent.Parent:WaitForChild("Modules")
local UI = require(Modules:WaitForChild("Mission01UI") :: ModuleScript)
local Audio = require(Modules:WaitForChild("Mission01Audio") :: ModuleScript)
local Ambient = require(Modules:WaitForChild("Mission01Ambient") :: ModuleScript)

local V = Vector3.new
local F = CFrame.new

local player = Players.LocalPlayer

local Mission01Controller = {}

local request: RemoteEvent
local origin = CFrame.identity
local running = false
local introPlayed = false
local shakeAmount = 0
local shakeUntil = 0
local lastDanger = 0
local rng = Random.new()

-- Outils ----------------------------------------------------------------------------------------

local function at(localPos: Vector3): Vector3
	return origin:PointToWorldSpace(localPos)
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

local function actor(key: string): Model?
	local folder = Workspace:FindFirstChild("Mission01_Personnages")
	if not folder then
		return nil
	end
	for _, m in folder:GetChildren() do
		if m:IsA("Model") and m:GetAttribute("Mission01Actor") == key then
			return m
		end
	end
	return nil
end

local function headOf(model: Model?): BasePart?
	local head = model and model:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head else nil
end

local function myRoot(): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

-- Cinématiques -------------------------------------------------------------------------------------
local cine = { active = false, token = 0, skip = false, skippable = false, name = "" }
local dof: DepthOfFieldEffect? = nil
local savedFov = 70

local function beginCinematic(name: string, skippable: boolean)
	cine.token += 1
	cine.active = true
	cine.skip = false
	cine.skippable = skippable
	cine.name = name
	local camera = Workspace.CurrentCamera
	if camera then
		savedFov = camera.FieldOfView
		camera.CameraType = Enum.CameraType.Scriptable
	end
	setControls(false)
	pcall(HudController.setVisible, false)
	UI.setLetterbox(true, 0.6)
	UI.setSkip(skippable)
	if not dof then
		local d = Instance.new("DepthOfFieldEffect")
		d.Name = "Mission01_Profondeur"
		d.FarIntensity = 0.45
		d.NearIntensity = 0.3
		d.InFocusRadius = 14
		d.FocusDistance = 30
		d.Parent = Lighting
		dof = d
	end
	(dof :: DepthOfFieldEffect).Enabled = true
	return cine.token
end

local function endCinematic(name: string, my: number)
	if cine.token ~= my then
		return
	end
	cine.active = false
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = savedFov
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	setControls(true)
	pcall(HudController.setVisible, true)
	UI.setLetterbox(false, 0.6)
	UI.setSkip(false)
	if dof then
		dof.Enabled = false
	end
	request:FireServer("CinematicDone", name)
end

local function alive(my: number): boolean
	return running and cine.token == my and not cine.skip
end

-- Mouvement de caméra de `from` à `to` (CFrame) avec ease in/out. Bloquant. focus : point net.
local function move(
	my: number,
	from: CFrame,
	to: CFrame,
	duration: number,
	fovA: number?,
	fovB: number?,
	focus: Vector3?
): boolean
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local start = os.clock()
	while os.clock() - start < duration do
		if not alive(my) then
			return false
		end
		local k = math.clamp((os.clock() - start) / duration, 0, 1)
		local e = k * k * (3 - 2 * k)
		camera.CFrame = from:Lerp(to, e)
		camera.FieldOfView = (fovA or 60) + ((fovB or fovA or 60) - (fovA or 60)) * e
		if dof then
			local f = focus or (camera.CFrame.Position + camera.CFrame.LookVector * 30)
			dof.FocusDistance = (f - camera.CFrame.Position).Magnitude
		end
		RunService.RenderStepped:Wait()
	end
	return alive(my)
end

-- Caméra qui suit un objet en mouvement pendant `duration`.
local function follow(my: number, duration: number, get: () -> (Vector3?, Vector3?), fov: number): boolean
	local camera = Workspace.CurrentCamera
	if not camera then
		return false
	end
	local start = os.clock()
	local current = camera.CFrame
	while os.clock() - start < duration do
		if not alive(my) then
			return false
		end
		local eye, target = get()
		if eye and target then
			local goal = CFrame.lookAt(eye, target)
			current = current:Lerp(goal, 0.12)
			camera.CFrame = current
			camera.FieldOfView = fov
			if dof then
				dof.FocusDistance = (target - eye).Magnitude
			end
		end
		RunService.RenderStepped:Wait()
	end
	return alive(my)
end

local function look(eye: Vector3, target: Vector3): CFrame
	return CFrame.lookAt(eye, target)
end

-- Gros plan sur le visage d'un acteur.
local function closeUp(my: number, key: string, duration: number, side: number?): boolean
	local head = headOf(actor(key))
	if not head then
		return move(my, Workspace.CurrentCamera.CFrame, Workspace.CurrentCamera.CFrame, duration)
	end
	local s = side or 1
	local face = head.CFrame
	local eyeA = face.Position + face.LookVector * 7 + face.RightVector * 2.2 * s + V(0, 0.6, 0)
	local eyeB = face.Position + face.LookVector * 5.5 + face.RightVector * 1.6 * s + V(0, 0.4, 0)
	return move(
		my,
		look(eyeA, face.Position),
		look(eyeB, face.Position + V(0, 0.1, 0)),
		duration,
		38,
		34,
		face.Position
	)
end

local function sayLocal(line: { any })
	local cast = (Data.CAST :: any)[line[1]]
	UI.say(line[1], if cast then cast.name else line[1], line[2], line[3])
end

-- INTRO -----------------------------------------------------------------------------------------------
local function playIntro()
	if introPlayed then
		return
	end
	introPlayed = true
	local my = beginCinematic("Intro", true)
	Ambient.setMood("peace")
	Ambient.startPeace()
	Audio.setMusic("calm")
	Audio.loop("wind", 0.35)
	Audio.loop("market", 0.25)
	Audio.loop("birds", 0.3)
	local camera = Workspace.CurrentCamera
	local start = Data.START
	task.spawn(function()
		-- Carton noir : district, date, heure.
		UI.titleCard(
			{
				"MISSION 01",
				"LE JOUR OÙ TOUT BASCULE",
				`{Data.DISTRICT}  ·  {Data.QUARTER}`,
				`{Data.DATE}  ·  {Data.HOUR}`,
			},
			3.3
		)
		if camera then
			camera.CFrame = look(at(V(560, 190, -260)), at(V(0, 40, 0)))
		end
		local steps = {
			function()
				return move(
					my,
					look(at(V(560, 190, -260)), at(V(0, 40, 0))),
					look(at(V(330, 150, -120)), at(V(-100, 20, 0))),
					8.6,
					55,
					50
				)
			end,
			function()
				Audio.sfx("bell", at(V(0, 120, -423)), 0.4)
				return move(
					my,
					look(at(V(150, 26, 60)), at(V(60, 6, 0))),
					look(at(V(40, 16, 46)), at(V(-20, 5, 0))),
					3.6,
					50,
					46
				)
			end,
			function()
				return move(
					my,
					look(at(start + V(80, 42, 44)), at(start + V(10, 3, 0))),
					look(at(start + V(26, 7, 14)), at(start + V(14, 4, 0))),
					3.2,
					50,
					42
				)
			end,
			function()
				task.delay(0.2, sayLocal, Data.LINES.intro[1])
				return closeUp(my, "captain", 5.1, 1)
			end,
			function()
				task.delay(0.1, sayLocal, Data.LINES.intro[2])
				return closeUp(my, "ines", 3.3, -1)
			end,
			function()
				local root = myRoot()
				if not root or not camera then
					return true
				end
				local goal = look(
					root.Position + V(0, 6, 0) - root.CFrame.LookVector * 14,
					root.Position + root.CFrame.LookVector * 20
				)
				return move(my, camera.CFrame, goal, 1, 42, 70)
			end,
		}
		for _, step in steps do
			if not step() then
				break
			end
		end
		UI.hideTitleCard()
		endCinematic("Intro", my)
		-- La réplique de Bram arrive pendant la patrouille.
		task.delay(1.5, function()
			if running then
				sayLocal(Data.LINES.intro[3])
			end
		end)
	end)
end

-- ALERTE -------------------------------------------------------------------------------------------------
local function playAlert(data: { [string]: any })
	local my = beginCinematic("Alert", false)
	local gate: Vector3 = data.gate or at(V(Data.EAST_WALL_X, 0, 0))
	local tower = at(Data.WATCHTOWER)
	Audio.setMusic("none")
	Audio.loop("market", 0, 1.5)
	Audio.loop("birds", 0, 3)
	Audio.loop("wind", 0.6, 2)
	task.delay(0.5, function()
		Ambient.birdsFlee(tower + V(-40, 10, 0))
	end)
	task.delay(2.2, function()
		Audio.sfx("thunder", gate + V(150, 0, 0), 0.8, 0.6)
	end)
	task.spawn(function()
		local seq = {
			function()
				return move(
					my,
					look(tower + V(-22, 8, -10), tower + V(200, 20, 0)),
					look(tower + V(-16, 6, -4), tower + V(260, 14, 0)),
					3.6,
					50,
					44
				)
			end,
			function()
				return closeUp(my, "watch", 1.8, 1)
			end,
			function()
				return move(
					my,
					look(tower + V(-90, 30, -70), tower + V(0, 40, 0)),
					look(tower + V(-80, 40, -60), tower + V(-10, 110, 0)),
					2.8,
					55,
					60
				)
			end,
			function()
				local eye = at(V(Data.EAST_WALL_X - 140, 18, 28))
				return move(
					my,
					look(eye, gate + V(0, 25, 0)),
					look(eye + V(10, 0, -4), gate + V(0, 25, 0)),
					2.8,
					55,
					50,
					gate
				)
			end,
			function()
				local eye = at(V(Data.EAST_WALL_X - 60, 14, -6))
				return move(
					my,
					look(eye, at(V(680, 22, 0))),
					look(eye + V(25, 2, 0), at(V(680, 26, 0))),
					1.6,
					50,
					40,
					at(V(640, 20, 0))
				)
			end,
			function()
				return closeUp(my, "captain", 3.6, -1)
			end,
		}
		for _, step in seq do
			if not step() then
				break
			end
		end
		endCinematic("Alert", my)
	end)
end

-- ENTRÉE DU TITAN ANORMAL ------------------------------------------------------------------------------------
local function playBossIntro(data: { [string]: any })
	local boss = data.boss
	if typeof(boss) ~= "Instance" or not boss:IsA("Model") then
		request:FireServer("CinematicDone", "BossIntro")
		return
	end
	local my = beginCinematic("BossIntro", false)
	Audio.sfx("thunder", nil, 0.5, 0.5)
	task.spawn(function()
		follow(my, 3.6, function()
			if not boss.Parent then
				return nil, nil
			end
			local p = boss:GetPivot()
			return p.Position + p.RightVector * 38 + V(0, 10, 0) - p.LookVector * 10, p.Position + V(0, 16, 0)
		end, 48)
		local barricade: Vector3 = data.barricade or at(Data.BOSS_BARRICADE)
		follow(my, 3.2, function()
			if not boss.Parent then
				return nil, nil
			end
			return barricade + V(-50, 14, 24), boss:GetPivot().Position + V(0, 14, 0)
		end, 55)
		endCinematic("BossIntro", my)
	end)
end

-- COUP FINAL AU RALENTI -----------------------------------------------------------------------------------------
local function playBossDown(data: { [string]: any })
	local pos: Vector3 = data.at or Vector3.zero
	local my = beginCinematic("BossDown", false)
	UI.flash(0.7, 0.8)
	Audio.slowMotion(2.8)
	Audio.sfx("hit", nil, 1, 0.6)
	task.spawn(function()
		local camera = Workspace.CurrentCamera
		local start = os.clock()
		while os.clock() - start < 2.8 and alive(my) and camera do
			local k = (os.clock() - start) / 2.8
			local a = k * 1.2 + 0.4
			camera.CFrame = look(pos + V(math.cos(a) * 34, 6 + k * 8, math.sin(a) * 34), pos)
			camera.FieldOfView = 40 + k * 10
			RunService.RenderStepped:Wait()
		end
		Audio.sfx("explosion", pos, 0.5, 0.5)
		endCinematic("BossDown", my)
	end)
end

-- FERMETURE DE LA HERSE ------------------------------------------------------------------------------------------
local function playGateClose(data: { [string]: any })
	local gate: Vector3 = data.gate or at(V(Data.WEST_WALL_X, 0, 0))
	local my = beginCinematic("GateClose", false)
	task.spawn(function()
		move(
			my,
			look(gate + V(-90, 16, 40), gate + V(0, 30, 0)),
			look(gate + V(-70, 12, 30), gate + V(0, 26, 0)),
			3.2,
			50,
			44,
			gate
		)
		endCinematic("GateClose", my)
	end)
end

-- FIN SUR LE REMPART ------------------------------------------------------------------------------------------------
local function playEnding(data: { [string]: any })
	local spot: Vector3 = data.spot or at(Data.ENDING_SPOT)
	local my = beginCinematic("Ending", false)
	Ambient.setMood("dusk")
	Audio.setMusic("sad")
	Audio.loop("crowd", 0, 3)
	Audio.loop("alarm", 0, 3)
	Audio.loop("fire", 0.2, 3)
	local city = at(V(250, 20, 0))
	task.spawn(function()
		local ok = move(
			my,
			look(spot + V(-16, 9, -30), city),
			look(spot + V(-10, 7, -22), city),
			6,
			50,
			46,
			spot + V(0, 4, -12)
		)
		if ok then
			sayLocal(Data.LINES.ending[1])
			ok = closeUp(my, "captain", 5.2, -1)
		end
		if ok then
			ok = move(my, look(spot + V(-12, 8, -14), city), look(spot + V(-120, 90, -80), city), 9, 46, 60, city)
		end
		UI.fade(true, 1.4, "Le quartier Est est tombé.", "Mais ses habitants sont vivants.")
		task.wait(2.6)
		endCinematic("Ending", my)
	end)
end

-- Signaux du serveur ---------------------------------------------------------------------------------------------
local function stopAll()
	running = false
	introPlayed = false
	cine.token += 1
	if cine.active then
		cine.active = false
		local camera = Workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Custom
			camera.FieldOfView = savedFov
		end
		setControls(true)
		pcall(HudController.setVisible, true)
	end
	if dof then
		dof:Destroy()
		dof = nil
	end
	UI.reset()
	UI.setEnabled(false)
	Audio.stop()
	Ambient.stop()
end

local function onCue(name: unknown, payload: unknown)
	if typeof(name) ~= "string" then
		return
	end
	local data: { [string]: any } = if typeof(payload) == "table" then payload :: any else {}
	if name == "Init" then
		if typeof(data.origin) == "CFrame" then
			origin = data.origin
			Ambient.setOrigin(origin)
		end
		if not running then
			running = true
			UI.reset()
			UI.setEnabled(true)
			Audio.start()
		end
		return
	end
	if not running then
		return
	end
	if name == "Intro" then
		playIntro()
	elseif name == "IntroEnd" then
		if cine.active and cine.name == "Intro" then
			cine.skip = true
		end
	elseif name == "Say" then
		UI.say(data.who or "", data.name or "", data.text or "", data.duration or 3.5)
	elseif name == "Objectives" then
		UI.setObjectives(data.title or "", data.list or {})
	elseif name == "Banner" then
		UI.banner(data.top or "", data.main or "")
		Audio.sfx("horn", nil, 0.35)
	elseif name == "Hint" then
		UI.hint(data.text or "", data.duration or 6)
	elseif name == "Toast" then
		UI.toast(data.text or "", data.color == "good")
	elseif name == "Checkpoint" then
		UI.toast(`✓  {data.text or "Point de contrôle"}`, true)
	elseif name == "Music" then
		local state = data.state or "none"
		Audio.setMusic(state)
		if state == "combat" or state == "boss" or state == "retreat" then
			Ambient.stopPeace()
			Ambient.setMood("chaos")
			Audio.loop("market", 0, 2)
			Audio.loop("birds", 0, 2)
			Audio.loop("fire", 0.3, 3)
			Audio.loop("crowd", if state == "boss" then 0.12 else 0.3, 3)
			Audio.loop("alarm", 0.08, 3)
		elseif state == "calm" then
			Ambient.setMood("peace")
		end
	elseif name == "Sfx" then
		Audio.sfx(data.name or "", data.at, data.volume)
	elseif name == "Shake" then
		shakeAmount = math.max(shakeAmount, data.intensity or 0.5)
		shakeUntil = os.clock() + (data.duration or 1)
	elseif name == "Alert" then
		playAlert(data)
	elseif name == "Flare" then
		Ambient.flare(data.from or at(Data.WATCHTOWER))
		Audio.sfx("flare", data.from, 0.8)
	elseif name == "Explosion" then
		local pos: Vector3 = data.at or at(V(Data.EAST_WALL_X, 20, 0))
		Audio.sfx("explosion", pos, 1)
		Audio.sfx("wood", pos, 0.6)
		UI.flash(0.45, 0.7)
		Ambient.stopPeace()
		Audio.loop("crowd", 0.3, 1)
		Audio.loop("alarm", 0.12, 1)
	elseif name == "StreetEvent" then
		if data.index == 2 and typeof(data.at) == "Vector3" then
			Ambient.applesSpill(data.at)
			Audio.sfx("wood", data.at, 0.5)
		elseif data.index == 3 then
			Audio.sfx("bell", at(V(0, 120, -423)), 0.45)
		end
	elseif name == "Danger" then
		if os.clock() - lastDanger > 6 then
			lastDanger = os.clock()
			UI.danger(0.5)
			UI.toast(Data.LINES.civilianDanger)
		end
	elseif name == "Telegraph" then
		local label = ({ Lunge = "⚠  CHARGE", Grab = "⚠  PRISE", Swat = "⚠  REVERS" } :: any)[data.kind] or "⚠"
		UI.warning(label, 1)
		Audio.sfx("thunder", data.at, 0.45, 1.6)
	elseif name == "Knock" then
		local root = myRoot()
		if root and typeof(data.push) == "Vector3" then
			root.AssemblyLinearVelocity = data.push
		end
		UI.flash(0.25, 0.4)
	elseif name == "Convoy" then
		UI.setConvoy(data.ratio or 0)
	elseif name == "Timer" then
		UI.setTimer(data.key or "timer", data.label, data.endsAt)
	elseif name == "Countdown" then
		UI.countdown(data.label, data.endsAt)
	elseif name == "BossIntro" then
		playBossIntro(data)
	elseif name == "BossBar" then
		UI.boss(data)
	elseif name == "BossDown" then
		playBossDown(data)
	elseif name == "GateClose" then
		playGateClose(data)
	elseif name == "Ending" then
		playEnding(data)
	elseif name == "Fade" then
		UI.fade(true, 0.5, data.title, data.subtitle)
		task.delay(2.8, function()
			UI.fade(false, 1)
		end)
	elseif name == "Sync" then
		if data.music then
			onCue("Music", { state = data.music })
		end
		if typeof(data.objectives) == "table" then
			UI.setObjectives(data.objectives.title or "", data.objectives.list or {})
		end
	elseif name == "Stop" then
		stopAll()
	end
end

local function onMissionEvent(kind: unknown, payload: unknown)
	if kind ~= "Result" or typeof(payload) ~= "table" then
		return
	end
	local result = payload :: any
	if result.scenario ~= "Mission01" or typeof(result.report) ~= "table" then
		return
	end
	UI.fade(false, 0.8)
	UI.results(result, result.report, result.report.resultTime or 20)
	Audio.setMusic("calm")
end

function Mission01Controller.Init(_self: any)
	request = Remotes.get("ScenarioRequest")
end

function Mission01Controller.Start(_self: any)
	UI.build(player:WaitForChild("PlayerGui"))
	Remotes.get("ScenarioEvent").OnClientEvent:Connect(onCue)
	Remotes.get("MissionEvent").OnClientEvent:Connect(onMissionEvent)
	-- Passer la cinématique d'intro.
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not cine.active or not cine.skippable then
			return
		end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonB then
			cine.skip = true
			request:FireServer("Skip", cine.name)
		end
	end)
	-- Tremblement de caméra + minuteurs.
	RunService:BindToRenderStep("Mission01Tremblement", Enum.RenderPriority.Camera.Value + 2, function()
		if not running then
			return
		end
		UI.tick(Workspace:GetServerTimeNow())
		if shakeAmount > 0 then
			local camera = Workspace.CurrentCamera
			local left = shakeUntil - os.clock()
			if left <= 0 or not camera then
				shakeAmount = 0
				return
			end
			local s = shakeAmount * math.clamp(left, 0, 1)
			camera.CFrame = camera.CFrame
				* F(rng:NextNumber(-1, 1) * s * 0.35, rng:NextNumber(-1, 1) * s * 0.35, 0)
				* CFrame.Angles(0, 0, rng:NextNumber(-1, 1) * s * 0.01)
		end
	end)
	player.CharacterAdded:Connect(function()
		-- Une réapparition pendant une cinématique ne doit pas bloquer la caméra.
		if not cine.active then
			local camera = Workspace.CurrentCamera
			if camera then
				camera.CameraType = Enum.CameraType.Custom
			end
		end
	end)
end

return Mission01Controller
