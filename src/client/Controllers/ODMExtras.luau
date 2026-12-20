--!nonstrict
-- ODMExtras (client) : poses R6, sprint, charge/spin, culbute après le grappin, roulade, slide, wall-run,
-- VFX et sons de l'équipement. Chargé automatiquement comme les autres Controllers (Init/Start).
-- Tout est protégé par pcall : une erreur ici ne casse jamais le reste du client.
-- Animations de Teo : walk 74987671069272 (Animate), wall-run L 133469337328870 / R 88166789503636,
-- roulade 86535555987484, slide 101242123986799.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Tags = require(ReplicatedStorage.Shared.Modules.Tags)
local SoundIds = require(ReplicatedStorage.Shared.Modules.SoundIds)
local GrappleController = require(script.Parent.GrappleController)

local player = Players.LocalPlayer
local Extras = {}

local ROLL_ANIM = "rbxassetid://86535555987484"
local SLIDE_ANIM = "rbxassetid://101242123986799"
-- course 2 (animation de Teo) pour le sprint ; false = ancienne course procédurale
local USE_RUN2 = true
local RUN2_ANIM = "rbxassetid://105229998239435"
local WALL_ANIM_L = "rbxassetid://133469337328870"
local WALL_ANIM_R = "rbxassetid://88166789503636"

local ROLL_TIME, ROLL_MIN_SPEED = 0.7, 50
local SLIDE_MIN_SPEED = 22
local WALL_RUN_TIME, WALL_COOLDOWN = 0.45, 0.45
local MAX_TORSO_LEAN = 35
local TUMBLE_TIME = 0.95
-- Pose de Teo (Workspace.Rig) pour le grappin droit, en angles XYZ (degrés). Le gauche est le miroir.
local function D(x, y, z)
	return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
end
local HOOK_R = {
	Root = D(19, 7, 19), Neck = D(-11, -3, -20),
	RS = D(13, -27, 124), LS = D(-41, -4, 24),
	RH = D(13, -25, -13), LH = D(-7, -19, 49),
}
local HOOK_L = { -- miroir : gauche <-> droite, Y et Z inversés
	Root = D(19, -7, -19), Neck = D(-11, 3, 20),
	RS = D(-41, 4, -24), LS = D(13, 27, -124),
	RH = D(-7, 19, -49), LH = D(13, 25, 13),
}

---------------------------------------------------------------- sons
local function sfx(key, volume, pitch)
	local id = SoundIds[key]
	if not id then
		return
	end
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = (pitch or 1) * (0.95 + math.random() * 0.1)
	s.Parent = SoundService
	s:Play()
	Debris:AddItem(s, 6)
end
Extras.PlaySfx = sfx

local loops = {}
local function loop(key, target, pitch)
	local s = loops[key]
	if not s or not s.Parent then
		local id = SoundIds[key]
		if not id then
			return
		end
		s = Instance.new("Sound")
		s.Name = "Loop_" .. key
		s.SoundId = id
		s.Looped = true
		s.Volume = 0
		s.Parent = SoundService
		loops[key] = s
	end
	s.Volume += (target - s.Volume) * 0.15
	s.PlaybackSpeed = pitch or 1
	if s.Volume > 0.01 then
		if not s.IsPlaying then
			s:Play()
		end
	elseif s.IsPlaying then
		s:Stop()
	end
end

---------------------------------------------------------------- état
local motorCache = setmetatable({}, { __mode = "k" })
local wF, wS, wC, wHL, wHR, wA = 0, 0, 0, 0, 0, 0 -- poids de pose lissés
local wasAir, wasAttached = false, false
local peak = Vector3.zero
local rollT, rollDir, rollV = -1, Vector3.zAxis, 30
local slideT, slideDir, slideV, slideDur, slideEnd = -1, Vector3.zAxis, 0, 2, false
local wallT, wallTan, wallN, wallSpeed, wallSide, wallEnd, wallLast = -1, Vector3.xAxis, Vector3.zAxis, 50, 1, false, 0
local tumbleT, tumbleSalto, tumbleDir = -1, true, 1
local spinT = -1
local bladeT, bladeKind = -1, "toggle" -- anim des lames (touche R)
local runPhase = 0
local springX, springV = {}, {}
local lastVel, accS, bankS, flutterT = Vector3.zero, 0, 0, 0
local glideT, glideTotal = 0, 0.75
local carry = nil -- élan horizontal gardé après le lâcher
local lastSpace, lastDash = 0, 0
local flipT = -1 -- toupie verticale avant (double Espace)
local nextWallStep = 0
local nextWalkStep = 0
local tracks = {}
local baseWalkSpeed = nil
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function ease(p)
	p = math.clamp(p, 0, 1)
	return p * p * (3 - 2 * p)
end

local function motorsOf(char)
	local t = motorCache[char]
	if t then
		return t
	end
	t = {}
	local root = char:FindFirstChild("HumanoidRootPart")
	local torso = char:FindFirstChild("Torso")
	if root and torso then
		t.Root = root:FindFirstChild("RootJoint")
		t.Neck = torso:FindFirstChild("Neck")
		t.RS = torso:FindFirstChild("Right Shoulder")
		t.LS = torso:FindFirstChild("Left Shoulder")
		t.RH = torso:FindFirstChild("Right Hip")
		t.LH = torso:FindFirstChild("Left Hip")
	end
	motorCache[char] = t
	return t
end

local trackOwner = {}
local function getTrack(hum, id)
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		return nil
	end
	local t = tracks[id]
	-- une piste par anim et par Animator (AnimationTrack.Parent n'est pas l'Animator : sinon on en recharge une à chaque frame et on dépasse la limite de 64)
	if not t or trackOwner[id] ~= animator then
		trackOwner[id] = animator
		local anim = Instance.new("Animation")
		anim.AnimationId = id
		t = animator:LoadAnimation(anim)
		t.Priority = Enum.AnimationPriority.Action4
		t.Looped = false
		tracks[id] = t
	end
	return t
end

local function stopTrack(id, fade)
	local t = tracks[id]
	if t and t.IsPlaying then
		t:Stop(fade or 0.2)
	end
end

---------------------------------------------------------------- VFX
-- vraies textures (Creator Store, ids d'image)
local TEX_VAPOR = "rbxasset://textures/particles/smoke_main.dds"
local TEX_SPARK = "rbxassetid://9377181444"
local TEX_GLOW = "rbxassetid://275750829"
local TEX_STREAK = "rbxasset://textures/particles/fire_main.dds" -- étiré = étincelle fine
local TEX_SPARKDOT = "rbxassetid://134531274" -- point d'étincelle net (pack « sparks emitter » du Creator Store)

-- flash de lumière bref (accroche, boost, atterrissage, dash)
local function flash(position, color, brightness, range, dur)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = Vector3.one
	p.Position = position
	p.Parent = Workspace
	local l = Instance.new("PointLight")
	l.Color = color
	l.Brightness = brightness
	l.Range = range
	l.Shadows = false
	l.Parent = p
	local att = Instance.new("Attachment")
	att.Parent = p
	local g = Instance.new("ParticleEmitter")
	g.Texture = TEX_GLOW
	g.Color = ColorSequence.new(color)
	g.LightEmission = 1
	g.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, range * 0.25), NumberSequenceKeypoint.new(1, range * 0.05) })
	g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	g.Lifetime = NumberRange.new(dur * 0.8, dur)
	g.Speed = NumberRange.new(0)
	g.Rate = 0
	g.LockedToPart = true
	g.Parent = att
	g:Emit(1)
	TweenService:Create(l, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Brightness = 0 }):Play()
	Debris:AddItem(p, dur + 0.3)
end
Extras.Flash = flash

local function landingVfx(position, speed)
	local k = math.clamp(speed / 80, 0.4, 1.4)
	local a = Instance.new("Part")
	a.Anchored = true
	a.CanCollide = false
	a.CanQuery = false
	a.CanTouch = false
	a.Transparency = 1
	a.Size = Vector3.one
	a.Position = position
	a.Parent = Workspace
	local att = Instance.new("Attachment")
	att.Parent = a
	local dust = Instance.new("ParticleEmitter")
	dust.Texture = TEX_VAPOR
	dust.Color = ColorSequence.new(Color3.fromRGB(190, 175, 150))
	dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 11) })
	dust.Lifetime = NumberRange.new(0.6, 1.1)
	dust.Speed = NumberRange.new(14 * k, 28 * k)
	dust.SpreadAngle = Vector2.new(85, 85)
	dust.EmissionDirection = Enum.NormalId.Top
	dust.Rate = 0
	dust.Parent = att
	dust:Emit(math.floor(30 * k))
	local debris = Instance.new("ParticleEmitter")
	debris.Texture = TEX_STREAK
	debris.Color = ColorSequence.new(Color3.fromRGB(110, 100, 90))
	debris.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0.1) })
	debris.Lifetime = NumberRange.new(0.5, 0.9)
	debris.Speed = NumberRange.new(18, 40)
	debris.SpreadAngle = Vector2.new(60, 60)
	debris.Acceleration = Vector3.new(0, -90, 0)
	debris.EmissionDirection = Enum.NormalId.Top
	debris.Rate = 0
	debris.Parent = att
	debris:Emit(math.floor(16 * k))
	Debris:AddItem(a, 2)
	flash(position + Vector3.new(0, 1, 0), Color3.fromRGB(255, 235, 200), 3 * k, 14 * k, 0.3)
end

local jetEmitters = {}
local wasBoost = false
local speedTrail, footSparks, gasTrail = nil, nil, nil
local footSparks2, sparkAtt = nil, nil

local function updateGearVfx(char, root, boost, speed, sparking, slideFx)
	local gear = char:FindFirstChild("ODM_Equipped")
	if gear and (#jetEmitters == 0 or not jetEmitters[1]:IsDescendantOf(char)) then
		table.clear(jetEmitters)
		for _, name in { "ODM_Launcher_L", "ODM_Launcher_R" } do
			local part = gear:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				local att = Instance.new("Attachment")
				att.Name = "GasJetAttachment"
				att.Position = Vector3.new(0, 0, part.Size.Z * 0.5)
				att.Parent = part
				local jet = Instance.new("ParticleEmitter")
				jet.Name = "GasJet"
				jet.Texture = TEX_VAPOR
				jet.Color = ColorSequence.new(Color3.fromRGB(215, 235, 255))
				jet.LightEmission = 0.6
				jet.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
				jet.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 2.4) })
				jet.Lifetime = NumberRange.new(0.25, 0.5)
				jet.Speed = NumberRange.new(18, 30)
				jet.SpreadAngle = Vector2.new(10, 10)
				jet.Rate = 90
				jet.EmissionDirection = Enum.NormalId.Back
				jet.Enabled = false
				jet.Parent = att
				table.insert(jetEmitters, jet)
			end
		end
	end
	for _, jet in jetEmitters do
		jet.Enabled = boost
	end
	-- traînée de gaz qui reste dans l'air derrière soi pendant le boost
	if not gasTrail or not gasTrail:IsDescendantOf(char) then
		local att = Instance.new("Attachment")
		att.Name = "GasTrailAttachment"
		att.Position = Vector3.new(0, -0.6, 0.9)
		att.Parent = root
		local p = Instance.new("ParticleEmitter")
		p.Name = "GasTrail"
		p.Texture = TEX_VAPOR
		p.Color = ColorSequence.new(Color3.fromRGB(240, 242, 248))
		p.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.45),
			NumberSequenceKeypoint.new(0.6, 0.75),
			NumberSequenceKeypoint.new(1, 1),
		})
		p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.5) })
		p.Lifetime = NumberRange.new(1.4, 2.2)
		p.Speed = NumberRange.new(1, 3)
		p.Drag = 2
		p.SpreadAngle = Vector2.new(20, 20)
		p.Rotation = NumberRange.new(0, 360)
		p.RotSpeed = NumberRange.new(-30, 30)
		p.Rate = 70
		p.Enabled = false
		p.Parent = att
		gasTrail = p
	end
	if boost and not wasBoost then
		flash(root.Position, Color3.fromRGB(200, 230, 255), 4, 16, 0.25)
	end
	wasBoost = boost
	-- fumée derrière soi en boost ou à grande vitesse (plus de bande blanche)
	gasTrail.Enabled = boost or speed > 65
	gasTrail.Rate = if boost then 70 else 35
	if not speedTrail or not speedTrail:IsDescendantOf(char) then
		local a0 = Instance.new("Attachment")
		a0.Position = Vector3.new(0, 1, 0.6)
		a0.Parent = root
		local a1 = Instance.new("Attachment")
		a1.Position = Vector3.new(0, -1, 0.6)
		a1.Parent = root
		local trail = Instance.new("Trail")
		trail.Name = "SpeedTrail"
		trail.Attachment0 = a0
		trail.Attachment1 = a1
		trail.Lifetime = 0.55
		trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 2.2), NumberSequenceKeypoint.new(1, 0.2) })
		trail.LightEmission = 0.8
		trail.Color = ColorSequence.new(Color3.fromRGB(200, 230, 255))
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
		trail.Enabled = false
		trail.Parent = root
		speedTrail = trail
	end
	speedTrail.Enabled = false
	if not footSparks or not footSparks:IsDescendantOf(char) then
		local att = Instance.new("Attachment")
		att.Position = Vector3.new(0, -2.8, 0.5)
		att.Parent = root
		local sp = Instance.new("ParticleEmitter")
		sp.Name = "FootSparks"
		-- étincelles de meulage : fines, étirées dans le sens de la vitesse, blanc-jaune -> orange -> rouge
		sp.Texture = TEX_SPARKDOT
		sp.Orientation = Enum.ParticleOrientation.VelocityParallel
		sp.Squash = NumberSequence.new(-1.5)
		sp.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 250, 200)),
			ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 225, 90)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 170, 40)),
		})
		sp.LightEmission = 1
		sp.Brightness = 5
		sp.LightInfluence = 0
		sp.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.85, 0), NumberSequenceKeypoint.new(1, 0.6) })
		sp.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.32), NumberSequenceKeypoint.new(1, 0.08) })
		sp.Lifetime = NumberRange.new(0.2, 0.6)
		sp.Speed = NumberRange.new(18, 45)
		sp.SpreadAngle = Vector2.new(75, 75)
		sp.Drag = 1.5
		sp.Acceleration = Vector3.new(0, -80, 0)
		sp.Rate = 300
		sp.EmissionDirection = Enum.NormalId.Back
		sp.Enabled = false
		sp.Parent = att
		footSparks = sp
		-- 2e émetteur plus orange : mélange de couleurs jaune / orange
		local sp2 = sp:Clone()
		sp2.Name = "FootSparksOrange"
		sp2.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 215, 90)),
			ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 140, 30)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(220, 60, 15)),
		})
		sp2.Parent = att
		footSparks2 = sp2
		sparkAtt = att
	end
	-- seulement en glissade (en courant, l'équipement ne touche pas le sol)
	footSparks.Enabled = slideFx
	footSparks2.Enabled = slideFx
	footSparks.Rate = 260
	footSparks2.Rate = 260
	if slideFx then
		-- le point d'émission bouge chaque image : les étincelles ne sortent plus toutes du même point
		sparkAtt.Position = Vector3.new((math.random() - 0.5) * 2.4, -2.8, 0.5 + (math.random() - 0.5) * 2)
	end
end

---------------------------------------------------------------- actions
local function startRoll(root, flat)
	rollT = 0
	rollDir = if flat.Magnitude > 1 then flat.Unit else root.CFrame.LookVector
	rollV = math.clamp(flat.Magnitude, 26, 34)
	sfx("Roll", 0.7)
	local hum = root.Parent:FindFirstChildOfClass("Humanoid")
	local t = hum and getTrack(hum, ROLL_ANIM)
	if t then
		t:Play(0.12)
	end
end

local function startSlide(root, flat)
	slideT = 0
	slideEnd = false
	slideDir = flat.Unit
	slideV = math.min(flat.Magnitude, 90)
	slideDur = math.clamp(flat.Magnitude / 18, 0.5, 4)
	rayParams.FilterDescendantsInstances = { root.Parent }
	local hum = root.Parent:FindFirstChildOfClass("Humanoid")
	local t = hum and getTrack(hum, SLIDE_ANIM)
	if t then
		t.Looped = true
		t:Play(0.15)
	end
end

local function tryWallRun(char, root, hum, vel, now)
	if now - wallLast < WALL_COOLDOWN then
		return
	end
	local flat = Vector3.new(vel.X, 0, vel.Z)
	if flat.Magnitude < 22 then
		return
	end
	rayParams.FilterDescendantsInstances = { char, Workspace:FindFirstChild("Squads") }
	local look = flat.Unit
	local right = look:Cross(Vector3.yAxis)
	for _, dir in { right, -right, (right + look).Unit, (-right + look).Unit } do
		local hit = Workspace:Raycast(root.Position, dir * 2.4, rayParams)
		if hit and hit.Instance.CanCollide and math.abs(hit.Normal.Y) < 0.3 then
			local n = Vector3.new(hit.Normal.X, 0, hit.Normal.Z).Unit
			local tan = flat - n * flat:Dot(n)
			if tan.Magnitude > 18 then
				wallN = n
				wallTan = tan.Unit
				wallSpeed = math.clamp(tan.Magnitude * 1.3, 40, 75)
				wallSide = if (-n):Dot(wallTan:Cross(Vector3.yAxis)) > 0 then 1 else -1
				wallEnd = false
				wallLast = now
				wallT = 0
				sfx("Dash", 0.6)
				local t = getTrack(hum, if wallSide == 1 then WALL_ANIM_R else WALL_ANIM_L)
				if t then
					t.Looped = true
					t:Play(0.12)
				end
				return
			end
		end
	end
end

function Extras.SetCharging(on)
	player:SetAttribute("ODMCharging", on)
end

-- M1 ODM refait en code à partir de la pose-clé de Teo (armé) + son coup (anim 140488382266992) :
-- armé -> tenue -> coup en travers -> accompagnement -> retour. Pas d'upload nécessaire.
local function J(rx, ry, rz, px, py, pz)
	return CFrame.new(px or 0, py or 0, pz or 0) * CFrame.fromEulerAnglesXYZ(math.rad(rx), math.rad(ry), math.rad(rz))
end
local M1_WIND = { -- pose-clé de Teo
	Root = J(33, 20, 12),
	Neck = J(13, -15, -8),
	RS = J(-12, 49, 105, 0.41, -0.13, -0.46),
	LS = J(-50, 50, 0, 0.59, -0.2, -0.17),
	RH = J(0, 0, -30, 0.9, 0.2, 0),
	LH = J(10, 0, 40, 0.24, 0, 0.3),
}
local M1_SLASH = { -- coup (2e image de son anim)
	Root = J(13, 15, -52),
	Neck = J(13, -15, 62),
	RS = J(2, -10, 100, 0.05, -0.09, -0.22),
	LS = J(-3, -8, -110, -0.35, 0.13, -0.06),
	RH = J(-9, 5, -20, 0.51, 0.13, 0.04),
	LH = J(-10, 23, 44, 0.24, 0.01, 0.21),
}
local M1_FOLLOW = { -- accompagnement : le buste finit sa rotation
	Root = J(10, 12, -72),
	Neck = J(10, -10, 74),
	RS = J(0, -20, 92, 0.05, -0.09, -0.22),
	LS = J(0, -15, -122, -0.35, 0.13, -0.06),
	RH = J(-9, 5, -24, 0.51, 0.13, 0.04),
	LH = J(-10, 23, 48, 0.24, 0.01, 0.21),
}
local M1_TIME = 0.7
-- les lames à plat sur le côté (pas à la verticale) : bras tourné sur son axe
local M1_ROLL = { RS = CFrame.Angles(0, math.rad(-80), 0), LS = CFrame.Angles(0, math.rad(80), 0) }
local m1T = -1
local function m1Pose(name, t)
	local w = math.clamp(t / 0.06, 0, 1) * (1 - math.clamp((t - 0.45) / 0.25, 0, 1))
	local cf
	if t < 0.09 then
		cf = CFrame.identity:Lerp(M1_WIND[name], ease(t / 0.09))
	elseif t < 0.15 then
		cf = M1_WIND[name]
	elseif t < 0.23 then
		local p = (t - 0.15) / 0.08
		cf = M1_WIND[name]:Lerp(M1_SLASH[name], 1 - (1 - p) ^ 3)
	elseif t < 0.32 then
		cf = M1_SLASH[name]:Lerp(M1_FOLLOW[name], ease((t - 0.23) / 0.09))
	else
		cf = M1_FOLLOW[name]
	end
	return cf, w
end

function Extras.Spin()
	m1T = if wC > 0.5 then 0.12 else 0 -- déjà armé par la charge : on part direct sur le coup
	task.delay(0.15 - m1T, function()
		sfx("BladeSwing", 0.7)
	end)
end

-- Touche R : "toggle" = sortir / rentrer les lames, "eject" = jeter les lames usées et en remettre
-- Poses-clés (degrés) : mains aux fourreaux sur les hanches, lames tirées vers l'avant, coup vers l'extérieur.
local BLADE_NEUTRAL = { rsZ = 0, lsZ = 0, rsX = 0, lsX = 0, rootX = 0, neckX = 0 }
local BLADE_CASE = { rsZ = -32, lsZ = 32, rsX = -8, lsX = -8, rootX = 10, neckX = 14 }
local BLADE_UP = { rsZ = 55, lsZ = -55, rsX = -22, lsX = -22, rootX = 2, neckX = 0 }
local BLADE_FLICK = { rsZ = -10, lsZ = 10, rsX = -70, lsX = -70, rootX = 4, neckX = 6 }
local BLADE_KEYS = {
	draw = { { 0, BLADE_NEUTRAL }, { 0.28, BLADE_CASE }, { 0.45, BLADE_UP }, { 0.75, BLADE_NEUTRAL } },
	sheathe = { { 0, BLADE_NEUTRAL }, { 0.18, BLADE_UP }, { 0.32, BLADE_CASE }, { 0.62, BLADE_NEUTRAL } },
	eject = {
		{ 0, BLADE_NEUTRAL },
		{ 0.15, BLADE_FLICK },
		{ 0.42, BLADE_CASE },
		{ 0.6, BLADE_UP },
		{ 0.95, BLADE_NEUTRAL },
	},
}

-- Touche R : "draw" / "sheathe" = sortir / rentrer les lames des fourreaux, "eject" = jeter les usées et en reprendre
function Extras.BladeAnim(kind)
	if kind == "toggle" then
		local char = player.Character
		kind = if char and char:GetAttribute("ODMBlades") == false then "draw" else "sheathe"
	end
	bladeT = 0
	bladeKind = kind
	if kind == "eject" then
		sfx("BladeSwing", 0.8, 0.75)
		task.delay(0.5, function()
			sfx("BladeSwing", 0.6, 1.4) -- lames neuves tirées des fourreaux
		end)
	else
		task.delay(0.28, function()
			sfx("BladeSwing", 0.55, if kind == "draw" then 1.4 else 1.1)
		end)
	end
end

local function bladePose(t)
	local keys = BLADE_KEYS[bladeKind]
	if not keys then
		return nil
	end
	for i = 1, #keys - 1 do
		local a, b = keys[i], keys[i + 1]
		if t <= b[1] then
			local u = math.clamp((t - a[1]) / (b[1] - a[1]), 0, 1)
			u = u * u * (3 - 2 * u)
			local pose = {}
			for k, v in a[2] do
				pose[k] = v + (b[2][k] - v) * u
			end
			return pose
		end
	end
	return nil
end

---------------------------------------------------------------- boucle principale
local warned = false

local function update(dt)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or not root or hum.Health <= 0 then
		return
	end
	local now = os.clock()
	local vel = root.AssemblyLinearVelocity
	local flat = Vector3.new(vel.X, 0, vel.Z)
	local speed = vel.Magnitude
	local grounded = hum.FloorMaterial ~= Enum.Material.Air
	if not grounded and math.abs(vel.Y) < 4 then
		-- secours : FloorMaterial reste parfois à Air (ex. après une anim) alors qu'on est au sol
		rayParams.FilterDescendantsInstances = { char }
		local hit = workspace:Raycast(root.Position, Vector3.new(0, -(math.max(hum.HipHeight, 2) + root.Size.Y / 2 + 1.2), 0), rayParams)
		grounded = hit ~= nil
	end
	local attached = GrappleController.isAttached()
	local left, right = false, false
	if GrappleController.attachedSides then
		left, right = GrappleController.attachedSides()
	end
	local busy = rollT >= 0 or slideT >= 0 or wallT >= 0

	-- pic de vitesse récent (pour la réception)
	if not grounded then
		if vel.Magnitude >= peak.Magnitude * 0.98 then
			peak = vel
		else
			peak = peak * (1 - math.min(dt * 4, 1))
		end
	end

	-- fin de grappin en l'air : culbute (salto ou vrille)
	if wasAttached and not attached and not grounded and speed > 35 and tumbleT < 0 then
		local lateral = math.abs(vel:Dot(root.CFrame.RightVector)) / math.max(speed, 1)
		tumbleSalto = lateral < 0.45
		tumbleDir = if vel:Dot(root.CFrame.RightVector) >= 0 then -1 else 1
		tumbleT = 0
	end
	-- portance au lâcher : on plane un peu au lieu de tomber d'un coup
	if wasAttached and not attached and not grounded then
		glideTotal = if char:GetAttribute(Tags.ATTR_ODM_BOOSTING) == true then 1 else 0.75
		glideT = glideTotal
		-- lâcher au bon moment (point bas du balancement : on file à l'horizontale, à pleine vitesse) = bonus de vitesse
		if speed > 40 and vel.Y > -10 and vel.Y < 18 then
			local boosted = vel * 1.2 + Vector3.new(0, 6, 0)
			root.AssemblyLinearVelocity = boosted
			flat = Vector3.new(boosted.X, 0, boosted.Z)
			player:SetAttribute("ODMKick", os.clock())
			sfx("Dash", 0.5, 1.2)
		end
		carry = flat
	end
	-- garder l'élan après le lâcher : le Humanoid freine fort en l'air, on réimpose la vitesse horizontale
	if carry then
		if grounded or attached or wallT >= 0 then
			carry = nil
		else
			carry *= (1 - 0.12 * dt)
			local mv = hum.MoveDirection
			if mv.Magnitude > 0.1 and carry.Magnitude > 1 then
				carry = (carry + mv * 40 * dt).Unit * carry.Magnitude
			end
			root.AssemblyLinearVelocity = Vector3.new(carry.X, root.AssemblyLinearVelocity.Y, carry.Z)
		end
	end
	if glideT > 0 then
		glideT -= dt
		if grounded or attached then
			glideT = 0
		else
			root.AssemblyLinearVelocity += Vector3.yAxis * Workspace.Gravity * 0.3 * (glideT / glideTotal) * dt
		end
	end
	wasAttached = attached

	-- réception
	if grounded and wasAir and not busy then
		local pf = Vector3.new(peak.X, 0, peak.Z)
		local moving = hum.MoveDirection.Magnitude > 0.1 or pf.Magnitude > 45
		if pf.Magnitude > SLIDE_MIN_SPEED and math.abs(peak.Y) < pf.Magnitude * 0.9 and moving then
			startSlide(root, pf)
		elseif peak.Magnitude > ROLL_MIN_SPEED then
			startRoll(root, pf)
		end
		if peak.Magnitude > 30 then
			landingVfx(root.Position - Vector3.new(0, 3, 0), peak.Magnitude)
			sfx("Landing", math.clamp(peak.Magnitude / 80, 0.3, 1))
			local ok, fb = pcall(function()
				return require(script.Parent.Parent.Modules.ODMFeedback)
			end)
			if ok then
				fb.shake(math.clamp(peak.Magnitude / 150, 0.2, 0.8))
			end
		end
		tumbleT = -1
		peak = Vector3.zero
	end
	wasAir = not grounded

	-- choc contre un mur en vol : on glisse le long du mur en gardant la vitesse au lieu de s'arrêter net
	if not grounded and speed > 20 and wallT < 0 then
		rayParams.FilterDescendantsInstances = { char, Workspace:FindFirstChild("Squads") }
		local hit = Workspace:Raycast(root.Position, vel.Unit * (speed * dt * 2 + 2.5), rayParams)
		if hit and hit.Instance.CanCollide and math.abs(hit.Normal.Y) < 0.5 then
			local n = hit.Normal
			local into = vel:Dot(n)
			if into < 0 then
				local tan = vel - n * into
				local nv
				if tan.Magnitude > 5 then
					nv = tan.Unit * speed * 0.92 + n * 4
				else
					nv = Vector3.new(0, math.min(speed * 0.4, 30), 0) + n * 10 -- de face : on remonte le mur
				end
				root.AssemblyLinearVelocity = nv
				vel = nv
				flat = Vector3.new(nv.X, 0, nv.Z)
				if carry then
					carry = flat
				end
			end
		end
	end

	-- wall-run automatique
	if not grounded and not attached and not busy then
		tryWallRun(char, root, hum, vel, now)
	end

	-- sprint (Maj)
	if baseWalkSpeed == nil then
		baseWalkSpeed = hum.WalkSpeed
	end
	local sprinting = grounded
		and not busy
		and UserInputService:IsKeyDown(Enum.KeyCode.LeftShift)
		and hum.MoveDirection.Magnitude > 0.1
	-- accélération au sol quasi immédiate (le Humanoid met du temps à atteindre sa vitesse)
	if grounded and not busy and hum.MoveDirection.Magnitude > 0.1 then
		local want = hum.MoveDirection * (if sprinting then math.max(baseWalkSpeed * 1.9, 30) else hum.WalkSpeed)
		if flat.Magnitude < want.Magnitude * 0.95 then
			local f = flat:Lerp(want, math.min(dt * 20, 1))
			root.AssemblyLinearVelocity = Vector3.new(f.X, vel.Y, f.Z)
		end
	end
	-- pas en marche : même son que le wall-run (le son de course Roblox par défaut est coupé)
	local defaultRun = root:FindFirstChild("Running")
	if defaultRun and defaultRun:IsA("Sound") and defaultRun.Volume > 0 then
		defaultRun.Volume = 0
	end
	if grounded and not busy and not sprinting and flat.Magnitude > 3 then
		local tNow = os.clock()
		if tNow >= nextWalkStep then
			nextWalkStep = tNow + math.clamp(6 / flat.Magnitude, 0.25, 0.6)
			sfx("WallStep", 0.35, 0.9 + math.random() * 0.1)
		end
	end
	-- course 2 : jouée par le script Animate (anim « run ») au-dessus de 24 de vitesse
	if sprinting then
		hum.WalkSpeed = math.max(baseWalkSpeed * 1.9, 30)
	elseif baseWalkSpeed and hum.WalkSpeed ~= baseWalkSpeed and not busy then
		hum.WalkSpeed = baseWalkSpeed
	end

	-- états à vitesse imposée
	if rollT >= 0 then
		rollT += dt
		hum.AutoRotate = false
		root.AssemblyLinearVelocity = Vector3.new(rollDir.X * rollV, vel.Y, rollDir.Z * rollV)
		root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + rollDir), math.min(dt * 12, 1))
		if rollT >= ROLL_TIME then
			rollT = -1
			hum.AutoRotate = true
			stopTrack(ROLL_ANIM, 0.2)
		end
	elseif slideT >= 0 then
		slideT += dt
		hum.AutoRotate = false
		local p = slideT / slideDur
		local v = slideV * math.max(0, 1 - p) ^ 1.5
		root.AssemblyLinearVelocity = Vector3.new(slideDir.X * v, vel.Y, slideDir.Z * v)
		root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + slideDir), math.min(dt * 10, 1))
		local t = tracks[SLIDE_ANIM]
		if t and t.IsPlaying then
			t:AdjustSpeed(math.clamp(v / 40, 0.15, 1.3))
		end
		loop("SlideLoop", math.clamp(v / 25, 0.8, 2.5))
		local stop = slideEnd or p >= 1 or not grounded
		if not stop then
			rayParams.FilterDescendantsInstances = { char }
			for _, h in { 0, -2 } do
				local hit = Workspace:Raycast(root.Position + Vector3.new(0, h, 0), slideDir * 3.2, rayParams)
				if hit and hit.Instance.CanCollide then
					stop = true
				end
			end
			if slideT > 0.25 and flat.Magnitude < 4 then
				stop = true
			end
		end
		if stop then
			local chain = p >= 1 and slideV > 30
			slideT = -1
			hum.AutoRotate = true
			stopTrack(SLIDE_ANIM, 0.25)
			if chain and grounded then
				startRoll(root, slideDir * 30)
			end
		end
	else
		loop("SlideLoop", 0)
	end

	if wallT >= 0 then
		wallT += dt
		hum.AutoRotate = false
		if UserInputService:IsKeyDown(Enum.KeyCode.Space) and wallT > 0.08 then
			wallEnd = true
		end
		if wallEnd then
			root.AssemblyLinearVelocity = wallN * 34 + wallTan * wallSpeed * 0.6 + Vector3.new(0, 44, 0)
			sfx("Dash", 0.6)
		else
			root.AssemblyLinearVelocity = wallTan * wallSpeed + Vector3.new(0, 3 + (1 - wallT / WALL_RUN_TIME) * 4, 0)
			root.CFrame = root.CFrame:Lerp(CFrame.lookAt(root.Position, root.Position + wallTan), math.min(dt * 12, 1))
			if now >= nextWallStep then
				nextWallStep = now + 0.12
				sfx("WallStep", 0.7, 0.9 + math.random() * 0.3)
			end
		end
		if wallEnd or wallT >= WALL_RUN_TIME or grounded then
			wallT = -1
			hum.AutoRotate = true
			wallLast = now
			stopTrack(WALL_ANIM_L, 0.2)
			stopTrack(WALL_ANIM_R, 0.2)
		end
	end

	-- poids de pose
	local flying = not busy and attached
	local airFree = not busy and not attached and not grounded
	wF += ((if flying then 1 else 0) - wF) * math.min(dt * 4.5, 1)
	wA += ((if airFree then 1 else 0) - wA) * math.min(dt * 4, 1)
	wS += ((if sprinting then 1 else 0) - wS) * math.min(dt * 8, 1)
	wC += ((if player:GetAttribute("ODMCharging") == true then 1 else 0) - wC) * math.min(dt * 10, 1)
	wHL += ((if left and attached then 1 else 0) - wHL) * math.min(dt * 5, 1)
	wHR += ((if right and attached then 1 else 0) - wHR) * math.min(dt * 5, 1)

	-- pose R6 (Motor6D.Transform ajoutés après l'animation)
	local m = motorsOf(char)
	if m.Root and m.Neck and m.RS and m.LS and m.RH and m.LH then
		local rootX, rootY, rootZ, neckX, neckY = 0, 0, 0, 0, 0
		local rawX, rawY = 0, 0 -- rotations complètes (toupie, culbute), hors ressorts
		local rsX, rsZ, lsX, lsZ, rhZ, lhZ = 0, 0, 0, 0, 0, 0
		-- vol : le buste suit la direction du câble (on monte = plus droit, on file à plat = plus penché)
		local up = vel.Y / math.max(speed, 1)
		rootX += (30 - 22 * up) * wF
		neckX -= 14 * wF
		rsZ += -35 * wF
		lsZ += 35 * wF
		rhZ += -14 * wF
		lhZ += 14 * wF
		local lat = vel:Dot(root.CFrame.RightVector) / math.max(speed, 1)
		local bank = math.clamp(lat, -1, 1) * wF
		rootY += -bank * 16 -- penche dans le virage
		neckY += bank * 9 -- la tête reste droite
		rhZ += 8 * bank
		lhZ += 8 * bank
		-- tiré par le grappin (réf. Teo) : buste penché, bras bas le long du corps vers l'arrière,
		-- mains sur les poignées près des hanches, lames vers l'arrière, jambes serrées derrière
		local wH = math.max(wHL, wHR)
		rsZ += -10 * wH
		lsZ += 10 * wH
		rootX += 8 * wH
		-- en l'air sans l'équipement (réf. Teo) : corps droit, bras écartés à l'horizontale, jambes serrées
		rootX += 4 * wA
		rsX += -88 * wA
		lsX += -88 * wA
		local diff = wHR - wHL
		rootY += -11 * diff
		rootZ += -8 * diff
		neckY += 6 * diff
		rhZ += -8 * diff
		lhZ += -8 * diff
		-- sprint : course penchée, bras et jambes qui balancent fort
		-- cadence calée sur la vitesse : ~5 studs par foulée, donc les pieds ne glissent plus
		local prevSw = math.sin(runPhase)
		runPhase += dt * math.max(flat.Magnitude, 8) * 1.35
		local sw = math.sin(runPhase)
		-- bruit de pas à chaque appui (passage par zéro du balancier)
		if wS > 0.5 and grounded and (prevSw < 0) ~= (sw < 0) and os.clock() >= nextWalkStep then
			nextWalkStep = os.clock() + 0.3
			sfx("RunStep", 0.45, if sw < 0 then 1.05 else 0.95)
		end
		local wSp = if USE_RUN2 then 0 else wS -- avec la course 2, l'animation remplace la pose procédurale
		-- pose de Teo : buste penché, bras tendus en arrière et écartés, lames à l'horizontale
		rootX += 24 * wSp
		neckX -= 16 * wSp
		rhZ += 52 * sw * wSp
		lhZ += 52 * sw * wSp
		-- léger rebond du buste à chaque foulée
		rootX += 4 * math.abs(sw) * wSp
		rsZ += -75 * wSp
		lsZ += 75 * wSp
		rsX += -30 * wSp
		lsX += -30 * wSp
		-- bras qui pompent au rythme des jambes (en opposition)
		rsZ += -22 * sw * wSp
		lsZ += -22 * sw * wSp
		rootZ += 3 * sw * wSp
		-- charge de l'attaque
		rsZ += -75 * wC
		lsZ += 75 * wC
		-- lames (R) : les mains vont chercher les lames dans les fourreaux sur les hanches
		if bladeT >= 0 then
			bladeT += dt
			local pose = bladePose(bladeT)
			if not pose then
				bladeT = -1
			else
				rsZ += pose.rsZ
				lsZ += pose.lsZ
				rsX += pose.rsX
				lsX += pose.lsX
				rootX += pose.rootX
				neckX += pose.neckX
			end
		end
		-- toupie
		if spinT >= 0 then
			spinT += dt
			local p = spinT / 0.4
			local e = ease(p)
			rawY += 360 * e
			rsX += -80 * math.sin(math.pi * math.min(p, 1))
			lsX += -80 * math.sin(math.pi * math.min(p, 1))
			if p >= 1 then
				spinT = -1
			end
		end
		-- culbute après le grappin
		local free = true
		if tumbleT >= 0 then
			tumbleT += dt
			local p = tumbleT / TUMBLE_TIME
			if p >= 1 or grounded then
				tumbleT = -1
			else
				free = false
				local tuck = math.sqrt(math.sin(math.pi * p))
				local rot = 360 * ease(p)
				if tumbleSalto then
					rawX += rot
					rhZ += 105 * tuck
					lhZ += -105 * tuck
					rsZ += 80 * tuck
					lsZ += -80 * tuck
					neckX += 20 * tuck
				else
					rawY += rot * tumbleDir
					rhZ += 60 * tuck
					lhZ += -60 * tuck
					rsX += -60 * tuck
					lsX += -60 * tuck
				end
			end
		end
		-- toupie verticale avant après la propulsion : 2 tours en boule autour de l'axe des épaules
		if flipT >= 0 then
			flipT += dt
			local p = flipT / 0.6
			if p >= 1 or grounded then
				flipT = -1
			else
				free = false
				local tuck = math.sqrt(math.sin(math.pi * p))
				rawX += 720 * ease(p)
				rhZ += 110 * tuck
				lhZ += -110 * tuck
				rsZ += 90 * tuck
				lsZ += -90 * tuck
				neckX += 25 * tuck
			end
		end
		-- limite d'inclinaison du buste (sauf culbute / roulade / mur)
		if free and not busy then
			rootX = math.min(rootX, MAX_TORSO_LEAN)
		end
		-- roulade de repli si l'animation de Teo ne tourne pas
		local rt = tracks[ROLL_ANIM]
		if rollT >= 0 and not (rt and rt.IsPlaying) then
			rawX += 360 * ease(rollT / ROLL_TIME)
			rhZ += 100
			lhZ += -100
		end
		local A = function(x, y, z)
			return CFrame.Angles(math.rad(x), math.rad(y), math.rad(z))
		end
		if wallT < 0 then
			-- ressorts amortis : les membres suivent avec un peu d'inertie (jambes plus souples)
			local sdt = math.min(dt, 1 / 30)
			local target = { rootX, rootY, rootZ, neckX, neckY, rsX, rsZ, lsX, lsZ, rhZ, lhZ }
			for i, t in target do
				local k = if i >= 10 then 38 else 65
				local x0, v0 = springX[i] or 0, springV[i] or 0
				local v = v0 + (k * (t - x0) - 2 * math.sqrt(k) * 0.75 * v0) * sdt
				springV[i] = v
				springX[i] = x0 + v * sdt
			end
			local x = springX
			-- poses de grappin de Teo : on glisse vers la pose du côté accroché (les deux = entre les deux)
			local wPR = wHR * (1 - wHL * 0.5)
			local wPL = wHL * (1 - wHR * 0.5)
			local tot = wPR + wPL
			-- couche vivante par-dessus les poses de Teo : inertie à l'accélération, penche en virage,
			-- jambes et bras qui flottent dans le vent (sinon la pose est figée et raide)
			local acc = (vel - lastVel) / math.max(dt, 1 / 240)
			lastVel = vel
			local fwd = if speed > 1 then vel.Unit else root.CFrame.LookVector
			accS += (math.clamp(acc:Dot(fwd) / 120, -1, 1) - accS) * math.min(dt * 4, 1)
			bankS += (math.clamp(vel:Dot(root.CFrame.RightVector) / 60, -1, 1) - bankS) * math.min(dt * 3, 1)
			flutterT += dt * (6 + math.min(speed, 120) * 0.08)
			local fl = math.clamp(speed / 90, 0, 1)
			local DYN = {
				Root = A(-accS * 18, -bankS * 18, 0),
				Neck = A(accS * 6, bankS * 8, 0),
				RS = A(0, 0, math.sin(flutterT * 1.3) * 4 * fl - accS * 10),
				LS = A(0, 0, -math.sin(flutterT * 1.3 + 1) * 4 * fl + accS * 10),
				RH = A(0, 0, math.sin(flutterT) * 12 * fl - accS * 20),
				LH = A(0, 0, math.sin(flutterT + 2.2) * 12 * fl + accS * 20),
			}
			if m1T >= 0 then
				m1T += dt
				if m1T >= M1_TIME then
					m1T = -1
				end
			end
			local function put(name, motor, cf)
				if tot > 0.001 then
					local target = if wPL < 0.001
						then HOOK_R[name]
						elseif wPR < 0.001 then HOOK_L[name]
						else HOOK_R[name]:Lerp(HOOK_L[name], wPL / tot)
					local w = math.min(tot, 1)
					cf = cf:Lerp(target, w) * CFrame.identity:Lerp(DYN[name], w)
				end
				if wC > 0.01 and m1T < 0 then
					cf = cf:Lerp(M1_WIND[name], math.min(wC, 1)) -- charge : on tient la pose armée du M1
				end
				if m1T >= 0 then
					local p, w = m1Pose(name, m1T)
					cf = cf:Lerp(p, w)
				end
				motor.Transform = cf
			end
			put("Root", m.Root, m.Root.Transform * A(x[1] + rawX, x[2] + rawY, x[3]))
			put("Neck", m.Neck, m.Neck.Transform * A(x[4], x[5], 0))
			put("RS", m.RS, m.RS.Transform * A(x[6], 0, x[7]))
			put("LS", m.LS, m.LS.Transform * A(x[8], 0, x[9]))
			put("RH", m.RH, m.RH.Transform * A(0, 0, x[10]))
			put("LH", m.LH, m.LH.Transform * A(0, 0, x[11]))
		end
	end

	updateGearVfx(
		char,
		root,
		char:GetAttribute(Tags.ATTR_ODM_BOOSTING) == true,
		speed,
		sprinting,
		slideT >= 0
	)
	loop("GasHiss", if char:GetAttribute(Tags.ATTR_ODM_BOOSTING) == true then 0.6 else 0)
end

---------------------------------------------------------------- caméra (souris verrouillée, suit le joueur en douceur, penche dans les virages)
local yaw, pitch, camDist, camRoll, focus = nil, 0, 11, 0, nil
local camParams = RaycastParams.new()
camParams.FilterType = Enum.RaycastFilterType.Exclude
local blur = nil
local grade = nil
local vignette, windPart, windFx = nil, nil, nil
local bloom, swayT = nil, 0

-- vignette sombre sur les bords (4 dégradés), plus forte avec la vitesse
local function buildVignette()
	local gui = Instance.new("ScreenGui")
	gui.Name = "ODMSpeedVignette"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = -2
	local frames = {}
	for i, rot in { 0, 90, 180, 270 } do
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.5)
		f.Size = if i % 2 == 1 then UDim2.fromScale(1, 1) else UDim2.fromScale(1, 1)
		local g = Instance.new("UIGradient")
		g.Rotation = rot
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.22, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = f
		f.BackgroundTransparency = 1
		f.Parent = gui
		table.insert(frames, f)
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	return frames
end
local speedPull = 0

local function camStep(dt)
	if player:GetAttribute("MissionBoardOpen") == true then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
		yaw, focus = nil, nil
		return
	end
	local cam = Workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not cam then
		return
	end
	if not root or not hum or hum.Health <= 0 then
		if cam.CameraType == Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Custom
		end
		yaw, focus = nil, nil
		return
	end
	-- Reprendre le cap du personnage après un changement de carte.
	if focus and (focus - root.Position).Magnitude > 500 then
		yaw, focus, camRoll = nil, nil, 0
	end
	if yaw == nil then
		local lv = root.CFrame.LookVector
		yaw = math.atan2(-lv.X, -lv.Z)
		pitch = -0.2
	end
	cam.CameraType = Enum.CameraType.Scriptable
	if player:GetAttribute("MenuOpen") == true then
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
		UserInputService.MouseIconEnabled = false
		local d = UserInputService:GetMouseDelta()
		yaw -= d.X * 0.0038
		pitch = math.clamp(pitch - d.Y * 0.0033, -1.36, 1.36)
	end
	local goal = root.Position + Vector3.new(0, 2, 0)
	if focus and (focus - goal).Magnitude > 100 then
		focus = nil
	end
	-- à grande vitesse la caméra traîne un peu derrière : sensation d'être emporté
	focus = if focus then focus:Lerp(goal, math.min(dt * (18 - 8 * speedPull), 1)) else goal
	local rot = CFrame.fromEulerAnglesYXZ(pitch, yaw, 0)
	local vel = root.AssemblyLinearVelocity
	local speed = vel.Magnitude
	local flying = GrappleController.isAttached() or (hum.FloorMaterial == Enum.Material.Air and speed > 25)
	local target = if flying then math.clamp(-vel:Dot(rot.RightVector) / 90, -1, 1) * math.rad(24) else 0
	camRoll += (target - camRoll) * math.min(dt * 3.5, 1)
	-- effet de vitesse : la caméra recule un peu, vibre légèrement, couleurs plus vives
	local sr = if flying then math.clamp((speed - 30) / 80, 0, 1) else 0
	speedPull += (sr - speedPull) * math.min(dt * 3, 1)
	local pivot = focus + rot.RightVector * 1.6
	-- à-coup à l'accroche : la caméra est arrachée en arrière et le champ s'élargit d'un coup
	local kickAt = player:GetAttribute("ODMKick")
	local kick = if typeof(kickAt) == "number" then math.exp(-(os.clock() - kickAt) * 5) else 0
	if kick > 0.02 then
		cam.FieldOfView = math.min(cam.FieldOfView + kick * 10 * dt * 8, 120)
	end
	local desired = pivot - rot.LookVector * (camDist + speedPull * 4 + kick * 3)
	local jit = math.max(0, speedPull - 0.3) * 0.25
	rot = rot * CFrame.Angles(math.rad((math.random() - 0.5) * jit), math.rad((math.random() - 0.5) * jit), 0)
	camParams.FilterDescendantsInstances = { char, Workspace:FindFirstChild("Squads") }
	local hit = Workspace:Raycast(pivot, desired - pivot, camParams)
	local pos = if hit then hit.Position + hit.Normal * 0.6 else desired
	local shake = hum.CameraOffset
	-- la vue part un peu dans le sens de la vitesse + léger balancement en vol (visuel seulement)
	local view = rot
	if speed > 5 and speedPull > 0.01 then
		local ahead = CFrame.lookAt(Vector3.zero, vel.Unit)
		view = rot:Lerp(ahead, 0.1 * speedPull)
	end
	swayT += dt
	local sway = CFrame.Angles(math.rad(math.sin(swayT * 1.7) * 0.6 * speedPull), 0, math.rad(math.sin(swayT * 1.1) * 0.9 * speedPull))
	cam.CFrame = CFrame.new(pos) * view * CFrame.Angles(0, 0, camRoll) * sway * CFrame.new(shake)
	if not bloom or bloom.Parent ~= game:GetService("Lighting") then
		bloom = Instance.new("BloomEffect")
		bloom.Name = "ODMSpeedBloom"
		bloom.Intensity = 0
		bloom.Size = 30
		bloom.Threshold = 1.6
		bloom.Parent = game:GetService("Lighting")
	end
	bloom.Intensity = 0.6 * speedPull
	-- flou de vitesse
	if not blur or blur.Parent ~= cam then
		blur = Instance.new("BlurEffect")
		blur.Name = "ODMSpeedBlur"
		blur.Size = 0
		blur.Parent = cam
	end
	local r = if flying then math.clamp((speed - 60) / 80, 0, 1) else 0
	blur.Size += (6 * r * r - blur.Size) * math.min(dt * 6, 1)
	if not grade or grade.Parent ~= cam then
		grade = Instance.new("ColorCorrectionEffect")
		grade.Name = "ODMSpeedGrade"
		grade.Parent = cam
	end
	grade.Saturation = 0.18 * speedPull
	grade.Contrast = 0.1 * speedPull
	-- FOV en plus à très grande vitesse
	cam.FieldOfView = math.min(cam.FieldOfView + 10 * speedPull * speedPull * math.min(dt * 6, 1), 120)
	-- vignette
	if not vignette or not vignette[1].Parent then
		vignette = buildVignette()
	end
	for _, f in vignette do
		f.BackgroundTransparency = 1 - 0.65 * speedPull
	end
	-- traînées de vent qui filent vers la caméra
	if not windPart or not windPart.Parent then
		windPart = Instance.new("Part")
		windPart.Name = "ODMWindFx"
		windPart.Anchored = true
		windPart.CanCollide = false
		windPart.CanQuery = false
		windPart.CanTouch = false
		windPart.Transparency = 1
		windPart.Size = Vector3.new(26, 16, 1)
		windPart.Parent = cam
		windFx = Instance.new("ParticleEmitter")
		windFx.Shape = Enum.ParticleEmitterShape.Box
		windFx.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		windFx.EmissionDirection = Enum.NormalId.Back
		windFx.Speed = NumberRange.new(90, 140)
		windFx.Lifetime = NumberRange.new(0.12, 0.2)
		windFx.Size = NumberSequence.new(0.05)
		windFx.Squash = NumberSequence.new(-3)
		windFx.LightEmission = 1
		windFx.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 1) })
		windFx.Color = ColorSequence.new(Color3.fromRGB(235, 245, 255))
		windFx.Orientation = Enum.ParticleOrientation.VelocityParallel
		windFx.Rate = 0
		windFx.Parent = windPart
	end
	windPart.CFrame = cam.CFrame * CFrame.new(0, 0, -30)
	windFx.Rate = 220 * speedPull * speedPull
end

function Extras.Start(_self)
	RunService:BindToRenderStep("ODMExtrasCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local ok, err = pcall(camStep, dt)
		if not ok and not warned then
			warned = true
			warn("[ODMExtras camera] " .. tostring(err))
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseWheel then
			camDist = math.clamp(camDist - input.Position.Z * 1.5, 5, 22)
		end
	end)
	-- dash (double Espace) ; si on appuie un peu trop tôt, l'appui est gardé 0,25 s
	local dashQueued = nil
	local function doDash()
		local now = os.clock()
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local root = char and char:FindFirstChild("HumanoidRootPart")
		local cam = Workspace.CurrentCamera
		if not (now - lastDash > 0.8 and hum and root and cam and hum.FloorMaterial == Enum.Material.Air and wallT < 0) then
			return false
		end
		lastDash = now
		local look = cam.CFrame.LookVector
		local dir = Vector3.new(look.X, math.clamp(look.Y, -0.3, 0.35), look.Z).Unit
		local v = root.AssemblyLinearVelocity
		local keep = math.max(v:Dot(dir), 0)
		local nv = dir * (keep + 65) + Vector3.new(0, math.max(v.Y, 0) * 0.3 + 8, 0)
		root.AssemblyLinearVelocity = nv
		carry = Vector3.new(nv.X, 0, nv.Z)
		player:SetAttribute("ODMKick", now)
		sfx("Dash", 0.8)
		flash(root.Position, Color3.fromRGB(210, 235, 255), 3, 14, 0.2)
		flipT = 0
		tumbleT = -1
		return true
	end
	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.C and slideT >= 0 then
			slideEnd = true
		end
		-- double Espace en l'air : propulsion vers l'avant (là où regarde la caméra)
		if input.KeyCode == Enum.KeyCode.Space and not processed then
			local now = os.clock()
			if now - lastSpace < 0.3 then
				lastSpace = 0
				if not doDash() and now - lastDash <= 0.8 then
					dashQueued = now
				end
			else
				lastSpace = now
			end
		end
	end)
	RunService.PreSimulation:Connect(function(dt)
		if dashQueued then
			if os.clock() - dashQueued > 0.25 then
				dashQueued = nil
			elseif doDash() then
				dashQueued = nil
			end
		end
		local ok, err = pcall(update, dt)
		if not ok and not warned then
			warned = true
			warn("[ODMExtras] " .. tostring(err))
		end
	end)
	player.CharacterAdded:Connect(function()
		rollT, slideT, wallT, tumbleT, spinT = -1, -1, -1, -1, -1
		wasAir, wasAttached, peak = false, false, Vector3.zero
		baseWalkSpeed = nil
		table.clear(tracks)
		table.clear(jetEmitters)
		speedTrail, footSparks, gasTrail = nil, nil, nil
		footSparks2, sparkAtt = nil, nil
	end)
end

return Extras
