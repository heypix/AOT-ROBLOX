--!strict
-- Musique d'ambiance (client seulement, aucun remote) :
-- - ambiance calme par défaut, combat dès qu'un titan vivant est proche, fondu entre les deux ;
-- - chaque ambiance enchaîne les pistes de sa liste (MusicConfig) ;
-- - volume réglable : petit panneau en haut à droite, touche M pour couper/remettre.

local CollectionService = game:GetService("CollectionService")
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MusicConfig = require(Shared:WaitForChild("MusicConfig"))
local Tags = require(Shared:WaitForChild("Modules"):WaitForChild("Tags"))

type Track = MusicConfig.Track
type Mode = "Calm" | "Combat"
type Channel = {
	sound: Sound,
	tracks: { Track },
	index: number,
	gain: number,
	tween: Tween?,
}

local MusicController = {}

local player = Players.LocalPlayer

local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)
local WHITE = Color3.fromRGB(245, 242, 235)
local BRASS = Color3.fromRGB(201, 165, 96)
local SLOT_DARK = Color3.fromRGB(18, 16, 14)
local MUTE_KEY = Enum.KeyCode.M

local group: SoundGroup
local channels: { [Mode]: Channel } = {}
local mode: Mode = "Calm"
local lastTitanNearby = -math.huge
local volume = MusicConfig.DEFAULT_VOLUME
local muted = false
local volumeLabel: TextLabel? = nil
local muteButton: TextButton? = nil

-- Lecture ----------------------------------------------------------------------

local function loadTrack(channel: Channel)
	local track = channel.tracks[channel.index]
	channel.sound.SoundId = "rbxassetid://" .. tostring(track.id)
	channel.sound.TimePosition = 0
	channel.sound.Looped = #channel.tracks == 1
	task.spawn(function()
		ContentProvider:PreloadAsync({ channel.sound }, function(_contentId: string, status: Enum.AssetFetchStatus)
			if status ~= Enum.AssetFetchStatus.Success then
				warn(
					`[Musique] piste introuvable ou privée : {track.name} ({track.id}). Change son ID dans MusicConfig.`
				)
			end
		end)
	end)
end

local function fade(channel: Channel, target: number, onDone: (() -> ())?)
	local previous = channel.tween
	if previous then
		previous:Cancel()
	end
	local tween = TweenService:Create(channel.sound, TweenInfo.new(MusicConfig.FADE_TIME), { Volume = target })
	channel.tween = tween
	if onDone then
		tween.Completed:Once(function(state: Enum.PlaybackState)
			if state == Enum.PlaybackState.Completed then
				onDone()
			end
		end)
	end
	tween:Play()
end

local function makeChannel(name: string, tracks: { Track }, gain: number): Channel?
	if #tracks == 0 then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.Volume = 0
	sound.SoundGroup = group
	sound.Parent = group
	local channel: Channel = { sound = sound, tracks = tracks, index = 1, gain = gain, tween = nil }
	loadTrack(channel)
	sound.Ended:Connect(function()
		-- Piste suivante de la même ambiance (une seule piste = Looped, pas d'Ended).
		channel.index = channel.index % #channel.tracks + 1
		loadTrack(channel)
		sound:Play()
	end)
	return channel
end

local function setMode(newMode: Mode)
	if newMode == mode then
		return
	end
	local old = channels[mode]
	local new = channels[newMode]
	mode = newMode
	if old then
		local oldMode = if newMode == "Combat" then "Calm" else "Combat"
		fade(old, 0, function()
			if oldMode == "Calm" then
				old.sound:Pause() -- le calme reprend là où il s'était arrêté
			else
				old.sound:Stop() -- le combat repart du début la prochaine fois
			end
		end)
	end
	if new then
		if not new.sound.IsPlaying then
			if new.sound.IsPaused then
				new.sound:Resume()
			else
				new.sound:Play()
			end
		end
		fade(new, new.gain)
	end
end

-- Titans proches -----------------------------------------------------------------

local function titanNearby(): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local position = root.Position
	for _, titan in CollectionService:GetTagged(Tags.TITAN) do
		if titan:IsA("Model") and titan:GetAttribute(Tags.ATTR_ALIVE) == true then
			if (titan:GetPivot().Position - position).Magnitude <= MusicConfig.COMBAT_RADIUS then
				return true
			end
		end
	end
	return false
end

-- Volume ------------------------------------------------------------------------

local function applyVolume()
	group.Volume = if muted then 0 else volume
	local label = volumeLabel
	if label then
		label.Text = if muted then "Muet" else `{math.round(volume * 100)} %`
	end
	local button = muteButton
	if button then
		button.TextTransparency = if muted then 0.6 else 0
	end
end

local function changeVolume(delta: number)
	volume = math.clamp(math.round((volume + delta) * 10) / 10, 0, 1)
	muted = false
	applyVolume()
end

local function makeButton(parent: Instance, text: string, x: number, width: number): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = SLOT_DARK
	button.BackgroundTransparency = 0.2
	button.BorderSizePixel = 0
	button.FontFace = FONT
	button.Text = text
	button.TextColor3 = WHITE
	button.TextSize = 18
	button.Position = UDim2.fromOffset(x, 0)
	button.Size = UDim2.fromOffset(width, 30)
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = BRASS
	stroke.Thickness = 1
	stroke.Parent = button
	button.Parent = parent
	return button
end

local function buildPanel()
	local gui = Instance.new("ScreenGui")
	gui.Name = "MusicHud"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local root = Instance.new("Frame")
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(1, 0)
	root.Position = UDim2.new(1, -16, 0, 60) -- sous les boutons système de Roblox
	root.Size = UDim2.fromOffset(176, 30)
	root.Parent = gui

	local mute = makeButton(root, "♪", 0, 30)
	mute.Activated:Connect(function()
		muted = not muted
		applyVolume()
	end)
	muteButton = mute
	makeButton(root, "−", 36, 30).Activated:Connect(function()
		changeVolume(-MusicConfig.VOLUME_STEP)
	end)

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.FontFace = FONT
	label.TextColor3 = WHITE
	label.TextSize = 16
	label.TextStrokeTransparency = 0.5
	label.Position = UDim2.fromOffset(70, 0)
	label.Size = UDim2.fromOffset(70, 30)
	label.Parent = root
	volumeLabel = label

	makeButton(root, "+", 146, 30).Activated:Connect(function()
		changeVolume(MusicConfig.VOLUME_STEP)
	end)

	gui.Parent = player:WaitForChild("PlayerGui")
end

-- Cycle de vie -------------------------------------------------------------------

function MusicController.Init(_self: any)
	group = Instance.new("SoundGroup")
	group.Name = "Music"
	group.Parent = SoundService
	channels.Calm = makeChannel("CalmMusic", MusicConfig.CALM, MusicConfig.CALM_GAIN)
	channels.Combat = makeChannel("CombatMusic", MusicConfig.COMBAT, MusicConfig.COMBAT_GAIN)
end

function MusicController.Start(_self: any)
	buildPanel()
	applyVolume()

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and input.KeyCode == MUTE_KEY then
			muted = not muted
			applyVolume()
		end
	end)

	local calm = channels.Calm
	if calm then
		calm.sound:Play()
		fade(calm, calm.gain)
	end

	while true do
		local now = Workspace:GetServerTimeNow()
		if titanNearby() then
			lastTitanNearby = now
			setMode("Combat")
		elseif now - lastTitanNearby >= MusicConfig.COMBAT_EXIT_DELAY then
			setMode("Calm")
		end
		task.wait(MusicConfig.CHECK_INTERVAL)
	end
end

return MusicController
