--!nonstrict
-- Animation des PNJ d'escouade côté client (claude-teo, 2026-12-20).
-- Le serveur envoie l'état par attributs : BotFly, BotHook ("L","R","LR",""), BotBoost,
-- BotCharge, BotSpin (heure serveur), BotFlip (heure serveur).
-- Ici on pose les Motor6D R6 avec les mêmes poses que le joueur (pose de Teo pour le
-- grappin droit, miroir pour le gauche), plus la marche de Teo au sol.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local Players = game:GetService("Players")

-- Voix des bots (synthèse vocale Roblox) : chaque bot garde la même voix.
local function voiceFor(model)
	local h = 0
	for i = 1, #model.Name do
		h = (h * 31 + string.byte(model.Name, i)) % 1000
	end
	return tostring(h % 10 + 1)
end
local function speak(model, text)
	task.spawn(function()
		local tts = Instance.new("AudioTextToSpeech")
		tts.Text = text
		tts.VoiceId = voiceFor(model)
		tts.Volume = 1.3
		local out = Instance.new("AudioDeviceOutput")
		local wire = Instance.new("Wire")
		tts.Parent = model:FindFirstChild("Head") or model
		out.Parent = tts
		wire.Parent = tts
		wire.SourceInstance = tts
		wire.TargetInstance = out
		local ok = pcall(function()
			tts:LoadAsync()
		end)
		if ok and tts.Parent then
			tts:Play()
		end
		task.delay(8, function()
			tts:Destroy()
		end)
	end)
end

local BotAnimator = {}

local WALK_ANIM = "rbxassetid://72240853406085" -- walk 2 de Teo
local RUN_ANIM = "rbxassetid://105229998239435" -- run 2 de Teo
local RUN_SPEED = 24 -- au-dessus : course
local ROLL_ANIM = "rbxassetid://86535555987484" -- roulade de Teo (comme le joueur)
local TUMBLE_TIME = 0.8 -- culbute en l'air après un lâcher de grappin
local TEX_VAPOR = "rbxasset://textures/particles/smoke_main.dds"
-- animations d'attente de Teo (une au hasard, change toutes les quelques secondes)
local IDLE_ANIMS = {
	"rbxassetid://80896388987794",
	"rbxassetid://122573716669206",
	"rbxassetid://97551883601494",
	"rbxassetid://135029418133582",
	"rbxassetid://90986032913742",
}

local function D(x, y, z)
	return Vector3.new(x, y, z)
end

-- Pose de base du grappin droit (Rig de Teo) ; gauche = miroir (L<->R, Y et Z inversés).
local HOOK_R = {
	Root = D(19, 7, 19),
	Neck = D(-11, -3, -20),
	RS = D(13, -27, 124),
	LS = D(-41, -4, 24),
	RH = D(13, -25, -13),
	LH = D(-7, -19, 49),
}
local function mirror(v)
	return Vector3.new(v.X, -v.Y, -v.Z)
end
local HOOK_L = {
	Root = mirror(HOOK_R.Root),
	Neck = mirror(HOOK_R.Neck),
	RS = mirror(HOOK_R.LS),
	LS = mirror(HOOK_R.RS),
	RH = mirror(HOOK_R.LH),
	LH = mirror(HOOK_R.RH),
}
local JOINTS = { "Root", "Neck", "RS", "LS", "RH", "LH" }

local bots = {} -- [Model] = state

local function findMotors(model)
	local root = model:FindFirstChild("HumanoidRootPart")
	local torso = model:FindFirstChild("Torso")
	if not root or not torso then
		return nil
	end
	local m = {
		Root = root:FindFirstChild("RootJoint"),
		Neck = torso:FindFirstChild("Neck"),
		RS = torso:FindFirstChild("Right Shoulder"),
		LS = torso:FindFirstChild("Left Shoulder"),
		RH = torso:FindFirstChild("Right Hip"),
		LH = torso:FindFirstChild("Left Hip"),
	}
	for _, name in JOINTS do
		if not m[name] or not m[name]:IsA("Motor6D") then
			return nil
		end
	end
	return m
end

local function makeJet(root)
	local att = Instance.new("Attachment")
	att.Name = "BotGasAttachment"
	att.Position = Vector3.new(0, -0.6, 0.9)
	att.Parent = root
	local p = Instance.new("ParticleEmitter")
	p.Name = "BotGas"
	p.Texture = TEX_VAPOR
	p.Color = ColorSequence.new(Color3.fromRGB(240, 242, 248))
	p.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.6, 0.75),
		NumberSequenceKeypoint.new(1, 1),
	})
	p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 3.8) })
	p.Lifetime = NumberRange.new(0.9, 1.5)
	p.Speed = NumberRange.new(1, 3)
	p.Drag = 2
	p.SpreadAngle = Vector2.new(20, 20)
	p.Rotation = NumberRange.new(0, 360)
	p.RotSpeed = NumberRange.new(-30, 30)
	p.Rate = 45
	p.Enabled = false
	p.Parent = att
	return p
end

local function track(model)
	if bots[model] or not model:IsA("Model") then
		return
	end
	local humanoid = model:WaitForChild("Humanoid", 10)
	local root = model:WaitForChild("HumanoidRootPart", 10)
	model:WaitForChild("Torso", 10)
	if not humanoid or not root or not model.Parent then
		return
	end
	local motors = findMotors(model)
	if not motors then
		return
	end
	local state = {
		model = model,
		root = root,
		humanoid = humanoid,
		motors = motors,
		cur = {},
		wF = 0,
		wL = 0,
		wR = 0,
		wC = 0,
		walk = nil,
		gas = makeJet(root),
		lastPos = root.Position,
		speed = 0,
		vy = 0,
		bank = 0,
		lastYaw = 0,
		idles = {},
		idleCur = nil,
		idleT = 0,
		tumbleT = -1,
		tumbleSalto = true,
		tumbleDir = 1,
		lastTumble = 0,
		prevHook = "",
		prevFly = false,
		roll = nil,
		procIdle = nil,
		procT = 0,
		lastPick = 0,
	}
	for _, name in JOINTS do
		state.cur[name] = Vector3.zero
	end
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if animator then
		local anim = Instance.new("Animation")
		anim.AnimationId = WALK_ANIM
		local ok, track_ = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		if ok then
			state.walk = track_
			track_.Looped = true
		end
		local runAnim = Instance.new("Animation")
		runAnim.AnimationId = RUN_ANIM
		local okRun, runTrack = pcall(function()
			return animator:LoadAnimation(runAnim)
		end)
		if okRun then
			state.run = runTrack
			runTrack.Looped = true
		end
		local rollAnim = Instance.new("Animation")
		rollAnim.AnimationId = ROLL_ANIM
		local okRoll, rollTrack = pcall(function()
			return animator:LoadAnimation(rollAnim)
		end)
		if okRoll then
			rollTrack.Looped = false
			rollTrack.Priority = Enum.AnimationPriority.Action
			state.roll = rollTrack
		end
		for _, id in IDLE_ANIMS do
			local a = Instance.new("Animation")
			a.AnimationId = id
			local ok2, t2 = pcall(function()
				return animator:LoadAnimation(a)
			end)
			if ok2 then
				t2.Looped = true
				t2.Priority = Enum.AnimationPriority.Idle
				table.insert(state.idles, t2)
			end
		end
	end
	bots[model] = state
	-- bulle de dialogue au-dessus de la tête
	local head = model:FindFirstChild("Head")
	if head then
		local gui = Instance.new("BillboardGui")
		gui.Name = "Bubble"
		gui.Size = UDim2.fromOffset(300, 60)
		gui.StudsOffset = Vector3.new(0, 4.3, 0)
		gui.MaxDistance = 90
		gui.LightInfluence = 0
		local group = Instance.new("CanvasGroup")
		group.AnchorPoint = Vector2.new(0.5, 1)
		group.Position = UDim2.fromScale(0.5, 1)
		group.AutomaticSize = Enum.AutomaticSize.XY
		group.Size = UDim2.fromOffset(0, 0)
		group.BackgroundColor3 = Color3.fromRGB(22, 19, 15)
		group.BackgroundTransparency = 1 -- pas de fond (demande de Teo)
		group.GroupTransparency = 1
		group.Visible = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 6)
		corner.Parent = group
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 10)
		pad.PaddingRight = UDim.new(0, 10)
		pad.PaddingTop = UDim.new(0, 5)
		pad.PaddingBottom = UDim.new(0, 6)
		pad.Parent = group
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.XY
		label.Size = UDim2.fromOffset(0, 0)
		label.FontFace = Font.new("rbxasset://fonts/families/Guru.json") -- même police que les panneaux du jeu
		label.TextSize = 18
		label.TextColor3 = Color3.fromRGB(242, 238, 230)
		label.TextStrokeTransparency = 0.4
		label.TextWrapped = false
		label.Text = ""
		label.Parent = group
		group.Parent = gui
		gui.Parent = head
		local token = 0
		local TweenService = game:GetService("TweenService")
		model:GetAttributeChangedSignal("BotSayT"):Connect(function()
			local text = model:GetAttribute("BotSay")
			if type(text) ~= "string" then
				return
			end
			-- réponse à un de mes ordres : dite à voix haute
			if model:GetAttribute("BotSayVoice") == true and model:GetAttribute(Tags.ATTR_OWNER) == Players.LocalPlayer.UserId then
				speak(model, text)
			end
			token += 1
			local my = token
			label.Text = text
			label.MaxVisibleGraphemes = 0
			group.Visible = true
			TweenService:Create(group, TweenInfo.new(0.15), { GroupTransparency = 0 }):Play()
			-- effet machine à écrire
			local n = utf8.len(text) or #text
			for i = 1, n do
				if token ~= my then
					return
				end
				label.MaxVisibleGraphemes = i
				task.wait(0.025)
			end
			label.MaxVisibleGraphemes = -1
			task.wait(2.6)
			if token ~= my then
				return
			end
			TweenService:Create(group, TweenInfo.new(0.4), { GroupTransparency = 1 }):Play()
			task.wait(0.4)
			if token == my then
				group.Visible = false
			end
		end)
	end
	model.AncestryChanged:Connect(function()
		if not model:IsDescendantOf(game) then
			bots[model] = nil
		end
	end)
end

-- Attentes « maison » (poses animées en code, en plus des 5 anims de Teo).
local function S(x)
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end
local PROC_IDLES = {
	{ -- s'étire, bras au ciel
		dur = 3.6,
		pose = function(t)
			local k = S(t / 1.2) * S((3.6 - t) / 1)
			return { RS = D(0, 0, 165 * k), LS = D(0, 0, -165 * k), Root = D(-8 * k, 0, 0), Neck = D(-18 * k, 0, 0) }
		end,
	},
	{ -- regarde autour de lui, sur ses gardes
		dur = 4.5,
		pose = function(t)
			local k = S(t / 0.6) * S((4.5 - t) / 0.6)
			local a = math.sin(t * 1.4)
			return { Neck = D(0, 0, 55 * a * k), Root = D(0, 0, 12 * a * k) }
		end,
	},
	{ -- vérifie ses lames, tête baissée
		dur = 3.8,
		pose = function(t)
			local k = S(t / 0.6) * S((3.8 - t) / 0.6)
			local w = math.sin(t * 5) * 6
			return { RS = D(0, 0, (65 + w) * k), LS = D(0, 0, (-55 + w) * k), Neck = D(28 * k, 0, 0), Root = D(6 * k, 0, 0) }
		end,
	},
	{ -- moulinets des épaules (échauffement)
		dur = 3.2,
		pose = function(t)
			local k = S(t / 0.5) * S((3.2 - t) / 0.5)
			local a = math.sin(t * 5)
			return { RS = D(0, 0, (40 + 40 * a) * k), LS = D(0, 0, (-40 + 40 * a) * k), Root = D(0, 0, 10 * a * k) }
		end,
	},
	{ -- tape du pied, impatient, regarde sur le côté
		dur = 3.5,
		pose = function(t)
			local k = S(t / 0.5) * S((3.5 - t) / 0.5)
			local tap = math.abs(math.sin(t * 6))
			return { RH = D(0, 0, 14 * tap * k), Neck = D(8 * k, 0, 25 * k), Root = D(0, 0, -6 * k) }
		end,
	},
	{ -- se balance d'un pied sur l'autre, bras ballants
		dur = 5,
		pose = function(t)
			local k = S(t / 0.8) * S((5 - t) / 0.8)
			local a = math.sin(t * 1.8)
			return { Root = D(0, 5 * a * k, 0), RS = D(0, 0, 8 * a * k), LS = D(0, 0, 8 * a * k), Neck = D(0, -4 * a * k, 0) }
		end,
	},
}

local function approach(a, b, rate, dt)
	return a + (b - a) * math.min(1, dt * rate)
end

local function update(dt)
	local t = Workspace:GetServerTimeNow()
	for model, s in bots do
		local root = s.root
		if not root.Parent then
			bots[model] = nil
			continue
		end
		-- vitesse mesurée côté client (le serveur déplace une root ancrée)
		local pos = root.Position
		-- vitesse répliquée par la physique (plus stable que la différence de positions)
		local v = root.AssemblyLinearVelocity
		s.lastPos = pos
		s.speed = approach(s.speed, Vector3.new(v.X, 0, v.Z).Magnitude, 8, dt)
		s.vy = approach(s.vy, v.Y, 6, dt)
		-- inclinaison dans les virages (vitesse de rotation du corps)
		local look = root.CFrame.LookVector
		local yaw = math.atan2(-look.X, -look.Z)
		local dYaw = (yaw - s.lastYaw + math.pi) % (2 * math.pi) - math.pi
		s.lastYaw = yaw
		s.bank = approach(s.bank, math.clamp(dYaw / math.max(dt, 1 / 240) * 0.35, -1, 1), 4, dt)

		local flying = model:GetAttribute("BotFly") == true
		local hook = model:GetAttribute("BotHook") or ""
		local charge = model:GetAttribute("BotCharge") == true
		s.wF = approach(s.wF, if flying then 1 else 0, 3.5, dt)
		s.wL = approach(s.wL, if string.find(hook, "L") then 1 else 0, 4, dt)
		s.wR = approach(s.wR, if string.find(hook, "R") then 1 else 0, 4, dt)
		s.wC = approach(s.wC, if charge then 1 else 0, 7, dt)
		s.gas.Enabled = model:GetAttribute("BotBoost") == true

		-- lâcher de grappin à grande vitesse : culbute (salto ou vrille), comme le joueur
		if flying and s.prevHook ~= "" and hook == "" and s.speed > 30
			and os.clock() - s.lastTumble > 1.2 and math.random() < 0.75 then
			s.tumbleT = 0
			s.tumbleSalto = math.random() < 0.6
			s.tumbleDir = if math.random() < 0.5 then 1 else -1
			s.lastTumble = os.clock()
		end
		-- atterrissage lancé : roulade (anim de Teo)
		if s.prevFly and not flying and s.roll and s.speed > 14 then
			s.roll:Play(0.1)
		end
		s.prevHook = hook
		s.prevFly = flying
		if s.tumbleT >= 0 then
			s.tumbleT += dt
			if s.tumbleT >= TUMBLE_TIME or not flying then
				s.tumbleT = -1
			end
		end

		-- marche au sol (anim de Teo)
		if s.walk then
			local running = not flying and s.run ~= nil and s.speed > RUN_SPEED
			local walking = not flying and s.speed > 2 and not running
			if s.run then
				if running and not s.run.IsPlaying then
					s.run:Play(0.35)
				elseif not running and s.run.IsPlaying then
					s.run:Stop(0.35)
				end
				if running then
					s.run:AdjustSpeed(math.clamp(s.speed / 32, 0.7, 1.6))
				end
			end
			if walking and not s.walk.IsPlaying then
				s.walk:Play(0.35)
			elseif not walking and s.walk.IsPlaying then
				s.walk:Stop(0.35)
			end
			if walking then
				s.walk:AdjustSpeed(math.clamp(s.speed / 16, 0.6, 2))
			end
		end
		-- attente : une anim d'idle au hasard, qui change toutes les 5 à 9 s
		-- (anims de Teo + attentes maison, jamais deux fois la même d'affilée)
		do
			local idling = not flying and s.speed <= 2
			s.idleT -= dt
			if s.procIdle then
				s.procT += dt
			end
			if idling and ((not s.idleCur and not s.procIdle) or s.idleT <= 0) then
				local total = #s.idles + #PROC_IDLES
				local pick = math.random(1, total)
				if pick == s.lastPick then
					pick = pick % total + 1
				end
				s.lastPick = pick
				if s.idleCur then
					s.idleCur:Stop(0.4)
					s.idleCur = nil
				end
				s.procIdle = nil
				if pick <= #s.idles then
					s.idleCur = s.idles[pick]
					s.idleCur:Play(0.4)
					s.idleT = 5 + math.random() * 4
				else
					s.procIdle = PROC_IDLES[pick - #s.idles]
					s.procT = 0
					s.idleT = s.procIdle.dur
				end
			elseif not idling and (s.idleCur or s.procIdle) then
				if s.idleCur then
					s.idleCur:Stop(0.25)
				end
				s.idleCur = nil
				s.procIdle = nil
			end
		end

		local animating = (s.walk and s.walk.IsPlaying) or (s.run and s.run.IsPlaying) or s.idleCur ~= nil
		if s.wF < 0.02 and s.procIdle then
			-- attente maison : pose calculée, posée par-dessus (rien d'autre ne joue)
			local pose = s.procIdle.pose(math.min(s.procT, s.procIdle.dur))
			for _, name in JOINTS do
				local a = pose[name]
				local motor = s.motors[name]
				local base = if animating then motor.Transform else CFrame.identity
				motor.Transform = if a then base * CFrame.Angles(math.rad(a.X), math.rad(a.Y), math.rad(a.Z)) else base
			end
			s.posed = true
			continue
		end
		if s.wF < 0.02 then
			if s.posed and not animating then
				s.posed = false
				for _, name in JOINTS do
					s.motors[name].Transform = CFrame.identity
				end
			end
			continue -- au sol : on laisse l'animation de marche
		end
		s.posed = true

		local wF, wL, wR = s.wF, s.wL, s.wR
		local wPR = wR * (1 - wL * 0.5)
		local wPL = wL * (1 - wR * 0.5)
		local wHook = math.min(wPR + wPL, 1)
		local wFree = math.max(wF - wHook, 0) -- en l'air sans grappin : bras écartés
		local target = {}
		for _, name in JOINTS do
			target[name] = HOOK_R[name] * wPR + HOOK_L[name] * wPL
		end
		target.Root += D(26 * wF + 4 * wFree, 0, 0)
		-- virages : le corps se penche ; montée / descente : le buste suit
		local climb = math.clamp(s.vy / 60, -1, 1)
		target.Root += D(-12 * climb * wF, -16 * s.bank * wF, 0)
		target.Neck += D(8 * climb * wF, 9 * s.bank * wF, 0)
		-- petit flottement des jambes avec la vitesse
		local fl = math.sin(os.clock() * 13 + s.lastPos.X) * math.clamp(s.speed / 90, 0, 1)
		target.RH += D(0, 0, 8 * fl * wF)
		target.LH += D(0, 0, -8 * fl * wF)
		target.RS += D(-88 * wFree, 0, 0)
		target.LS += D(-88 * wFree, 0, 0)
		target.RH += D(0, 0, 10 * wFree)
		target.LH += D(0, 0, -6 * wFree)
		-- charge des lames : bras en arrière
		target.RS += D(0, 0, -75 * s.wC)
		target.LS += D(0, 0, 75 * s.wC)
		-- perché sur un mur (pose de Teo) : de côté, bras droit tendu vers le câble, l'autre pendant, jambes pliées
		if model:GetAttribute("BotPerch") == true then
			target.Root = D(0, 14, 0)
			target.Neck = D(14, 0, 30)
			target.RS = D(0, 0, 165)
			target.LS = D(-15, 0, -10)
			target.RH = D(0, 0, 45)
			target.LH = D(0, 0, -25)
		end
		-- culbute : il se met en boule pendant la rotation
		if s.tumbleT >= 0 then
			local tuck = math.sqrt(math.sin(math.pi * s.tumbleT / TUMBLE_TIME))
			if s.tumbleSalto then
				target.RH += D(0, 0, 105 * tuck)
				target.LH += D(0, 0, -105 * tuck)
				target.RS += D(0, 0, 80 * tuck)
				target.LS += D(0, 0, -80 * tuck)
				target.Neck += D(20 * tuck, 0, 0)
			else
				target.RH += D(0, 0, 60 * tuck)
				target.LH += D(0, 0, -60 * tuck)
				target.RS += D(-60 * tuck, 0, 0)
				target.LS += D(-60 * tuck, 0, 0)
			end
		end
		-- ressorts amortis (comme le joueur) : mouvements souples, sans à-coups
		s.curV = s.curV or {}
		local sdt = math.min(dt, 1 / 30)
		for _, name in JOINTS do
			local k = if name == "RH" or name == "LH" then 38 else 60
			local damp = 2 * math.sqrt(k) * 0.8
			local v0 = s.curV[name] or Vector3.zero
			local acc = (target[name] - s.cur[name]) * k - v0 * damp
			v0 += acc * sdt
			s.curV[name] = v0
			s.cur[name] += v0 * sdt
		end

		-- toupie après une frappe, salto en esquive
		local raw = CFrame.identity
		local spin = model:GetAttribute("BotSpin")
		if type(spin) == "number" and t - spin < 0.4 and t >= spin then
			raw *= CFrame.Angles(0, math.rad(360 * (t - spin) / 0.4), 0)
		end
		local flip = model:GetAttribute("BotFlip")
		if type(flip) == "number" and t - flip < 0.6 and t >= flip then
			raw *= CFrame.Angles(math.rad(-720 * (t - flip) / 0.6), 0, 0)
		end
		if s.tumbleT >= 0 then
			local p = s.tumbleT / TUMBLE_TIME
			local e = p * p * (3 - 2 * p)
			if s.tumbleSalto then
				raw *= CFrame.Angles(math.rad(-360 * e), 0, 0)
			else
				raw *= CFrame.Angles(0, math.rad(360 * e * s.tumbleDir), 0)
			end
		end

		-- mélange avec l'animation en cours (marche/course/idle) au lieu de la remplacer d'un coup
		local blend = math.min(wF, 1)
		for _, name in JOINTS do
			local a = s.cur[name]
			local cf = CFrame.Angles(math.rad(a.X), math.rad(a.Y), math.rad(a.Z))
			if name == "Root" then
				cf = raw * cf
			end
			local motor = s.motors[name]
			local base = if animating then motor.Transform else CFrame.identity
			motor.Transform = base:Lerp(cf, blend)
		end
	end
end

function BotAnimator.Init(_self) end

function BotAnimator.Start(_self)
	CollectionService:GetInstanceAddedSignal(Tags.SQUAD_MEMBER):Connect(function(model)
		task.spawn(track, model)
	end)
	for _, model in CollectionService:GetTagged(Tags.SQUAD_MEMBER) do
		task.spawn(track, model)
	end
	local warned = false
	RunService.PreSimulation:Connect(function(dt)
		local ok, err = pcall(update, dt)
		if not ok and not warned then
			warned = true
			warn("[BotAnimator] " .. tostring(err))
		end
	end)
end

return BotAnimator
