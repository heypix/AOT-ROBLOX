--!strict
-- Ressenti de l'équipement ODM côté client (purement visuel et sonore, rien n'est envoyé au serveur) :
-- sons (tir, impact, vent, gaz), secousse de caméra, lignes de vitesse.
-- Utilisé par GrappleController (tir, impact) et ODMFlightController (mise à jour par image).

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)

export type SoundKind = "Fire" | "Impact" | "Release"

local SPEED_LINE_COUNT = 28
local SHAKE_DECAY = 7 -- 1/s
local SHAKE_MAX_OFFSET = 0.6 -- studs

local ODMFeedback = {}

local shakeAmount = 0
local lines: { Frame } = {}
local lineAngles: { number } = {}
local linesGui: ScreenGui? = nil
local loops: { wind: Sound?, gas: Sound? } = {}
local random = Random.new()

local ONE_SHOTS: { [SoundKind]: { id: string, speed: number, volume: number } } = {
	Fire = { id = Config.ODM_SOUND_FIRE, speed = 1.7, volume = 0.6 },
	Impact = { id = Config.ODM_SOUND_IMPACT, speed = 1.5, volume = 0.7 },
	Release = { id = Config.ODM_SOUND_FIRE, speed = 2.3, volume = 0.35 },
}

-- Son ponctuel attaché à `parent` (une part, pour un son 3D).
function ODMFeedback.play(kind: SoundKind, parent: Instance)
	local info = ONE_SHOTS[kind]
	local sound = Instance.new("Sound")
	sound.SoundId = info.id
	sound.PlaybackSpeed = info.speed * random:NextNumber(0.92, 1.08)
	sound.Volume = info.volume
	sound.RollOffMaxDistance = 200
	sound.Parent = parent
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	sound:Play()
end

-- Secousse de caméra (0..1), cumulable.
function ODMFeedback.shake(intensity: number)
	shakeAmount = math.min(1, shakeAmount + intensity)
end

local function makeLoop(id: string, speed: number, parent: Instance): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Looped = true
	sound.PlaybackSpeed = speed
	sound.Volume = 0
	sound.Parent = parent
	sound:Play()
	return sound
end

-- À appeler quand le personnage local apparaît.
function ODMFeedback.attachCharacter(root: BasePart)
	for _, sound in { loops.wind, loops.gas } do
		if sound then
			sound:Destroy()
		end
	end
	loops.wind = makeLoop(Config.ODM_SOUND_WIND, 1, root)
	loops.gas = makeLoop(Config.ODM_SOUND_GAS, 2.2, root)
end

-- Lignes de vitesse : traits fins qui partent du bord de l'écran vers le centre.
function ODMFeedback.build(playerGui: Instance)
	local gui = Instance.new("ScreenGui")
	gui.Name = "ODMSpeedLines"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = -1
	for i = 1, SPEED_LINE_COUNT do
		local line = Instance.new("Frame")
		line.AnchorPoint = Vector2.new(0.5, 0.5)
		line.BorderSizePixel = 0
		line.BackgroundColor3 = Color3.new(1, 1, 1)
		line.BackgroundTransparency = 1
		local gradient = Instance.new("UIGradient")
		gradient.Transparency = NumberSequence.new(1, 0) -- effacé côté centre
		gradient.Parent = line
		line.Parent = gui
		lines[i] = line
		lineAngles[i] = (i / SPEED_LINE_COUNT) * math.pi * 2
	end
	gui.Parent = playerGui
	linesGui = gui
	print("[ODM] balancier + sons chargés")
end

local function placeLine(line: Frame, angle: number, viewport: Vector2)
	local radius = viewport.Magnitude * 0.5
	local direction = Vector2.new(math.cos(angle), math.sin(angle))
	local length = radius * random:NextNumber(0.25, 0.45)
	-- Le trait finit près du bord ; la rotation se fait autour de son centre.
	local outer = radius * random:NextNumber(0.85, 1)
	local middle = viewport * 0.5 + direction * (outer - length * 0.5)
	line.Position = UDim2.fromOffset(middle.X, middle.Y)
	line.Size = UDim2.fromOffset(length, random:NextInteger(1, 3))
	line.Rotation = math.deg(angle)
end

-- Mise à jour par image (joueur local).
function ODMFeedback.update(dt: number, humanoid: Humanoid, speed: number, boosting: boolean, viewport: Vector2)
	-- Secousse
	if shakeAmount > 0.001 then
		shakeAmount = math.max(0, shakeAmount - SHAKE_DECAY * dt * shakeAmount - dt * 0.05)
		local s = shakeAmount * SHAKE_MAX_OFFSET
		humanoid.CameraOffset = Vector3.new(random:NextNumber(-s, s), random:NextNumber(-s, s), 0)
	elseif humanoid.CameraOffset ~= Vector3.zero then
		humanoid.CameraOffset = Vector3.zero
	end

	-- Sons en boucle
	local speedRatio = math.clamp((speed - 30) / (Config.GRAPPLE_MAX_SWING_SPEED - 30), 0, 1)
	local wind = loops.wind
	if wind then
		wind.Volume = speedRatio * 0.8
		wind.PlaybackSpeed = 0.8 + speedRatio * 0.6
	end
	local gas = loops.gas
	if gas then
		local target = if boosting then 0.5 else 0
		gas.Volume += (target - gas.Volume) * math.clamp(12 * dt, 0, 1)
	end

	-- Lignes de vitesse
	if not linesGui then
		return
	end
	local intensity = math.clamp((speed - Config.ODM_SPEED_LINES_START) / 60, 0, 1)
	for i, line in lines do
		if intensity <= 0 then
			line.BackgroundTransparency = 1
		elseif random:NextNumber() < dt * 12 then
			placeLine(line, lineAngles[i] + random:NextNumber(-0.1, 0.1), viewport)
			line.BackgroundTransparency = 1 - intensity * random:NextNumber(0.3, 0.75)
		end
	end
end

return ODMFeedback
