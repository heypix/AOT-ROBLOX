--!strict
-- Mission 01 : bande-son évolutive et bruitages.
-- - Musique par états (calme, tension, combat, boss, retraite, triste) avec fondus enchaînés.
-- - Ambiances en boucle (marché + vent au calme ; feu, foule, alarme pendant le chaos).
-- - La playlist du jeu (SoundService.AOTMusic) est baissée pendant la mission puis rendue.
-- Pistes : Creator Store (licence Roblox). Aucune musique officielle de l'anime.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Data = require(ReplicatedStorage.Shared.Modules.Mission01Data)

local Audio = {}

local MUSIC_VOLUME = 0.42
local group: SoundGroup? = nil
local musicTracks: { [string]: Sound } = {}
local currentMusic = ""
local loops: { [string]: Sound } = {}
local duckFader: AudioFader? = nil
local duckConn: RBXScriptConnection? = nil
local rewired: { Wire } = {}

local function getGroup(): SoundGroup
	local g = group
	if not g or not g.Parent then
		local created = Instance.new("SoundGroup")
		created.Name = "Mission01"
		created.Volume = 1
		created.Parent = SoundService
		group = created
		return created
	end
	return g
end

local function fadeTo(sound: Sound, volume: number, t: number)
	TweenService:Create(sound, TweenInfo.new(t, Enum.EasingStyle.Sine), { Volume = volume }):Play()
end

local function newSound(id: string, looped: boolean, volume: number, parent: Instance?): Sound
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Looped = looped
	s.Volume = volume
	s.SoundGroup = getGroup()
	s.Parent = parent or getGroup()
	return s
end

-- Baisse la playlist du jeu : on fait passer ses câbles par un fader à 0.
local function duck(on: boolean)
	local playlist = SoundService:FindFirstChild("AOTMusic")
	if on then
		if duckFader or not playlist then
			return
		end
		local output = playlist:FindFirstChildOfClass("AudioDeviceOutput")
		if not output then
			return
		end
		local fader = Instance.new("AudioFader")
		fader.Name = "Mission01Silence"
		fader.Volume = 1
		fader.Parent = playlist
		local out = Instance.new("Wire")
		out.SourceInstance = fader
		out.TargetInstance = output
		out.Parent = fader
		duckFader = fader
		local function reroute(wire: Instance)
			if wire:IsA("Wire") and wire.TargetInstance == output and wire ~= out then
				wire.TargetInstance = fader
				table.insert(rewired, wire)
			end
		end
		for _, d in playlist:GetDescendants() do
			reroute(d)
		end
		duckConn = playlist.DescendantAdded:Connect(function(d: Instance)
			task.defer(reroute, d)
		end)
		TweenService:Create(fader, TweenInfo.new(2), { Volume = 0 }):Play()
	else
		local fader = duckFader
		if duckConn then
			duckConn:Disconnect()
			duckConn = nil
		end
		if not fader then
			return
		end
		local output = playlist and playlist:FindFirstChildOfClass("AudioDeviceOutput")
		for _, wire in rewired do
			if wire.Parent and output then
				wire.TargetInstance = output
			end
		end
		table.clear(rewired)
		fader:Destroy()
		duckFader = nil
	end
end

function Audio.start()
	duck(true)
	for state, id in Data.MUSIC do
		local s = newSound("rbxassetid://" .. tostring(id), true, 0)
		s.Name = "Musique_" .. state
		musicTracks[state] = s
	end
end

function Audio.setMusic(state: string)
	if state == currentMusic then
		return
	end
	local previous = musicTracks[currentMusic]
	currentMusic = state
	if previous then
		local old = previous
		fadeTo(old, 0, if state == "none" then 0.6 else 2.5)
		task.delay(2.6, function()
			if currentMusic ~= "" and musicTracks[currentMusic] ~= old then
				old:Stop()
			end
		end)
	end
	local nextTrack = musicTracks[state]
	if nextTrack then
		if not nextTrack.IsPlaying then
			nextTrack.TimePosition = 0
			nextTrack:Play()
		end
		local volume = if state == "boss" or state == "combat" then MUSIC_VOLUME * 1.1 else MUSIC_VOLUME
		fadeTo(nextTrack, volume, 2.5)
	end
end

-- Ambiance en boucle (nom = clé de Data.SFX). volume 0 = coupe.
function Audio.loop(name: string, volume: number, t: number?)
	local s = loops[name]
	if not s then
		local id = (Data.SFX :: any)[name]
		if not id then
			return
		end
		s = newSound(id, true, 0)
		s.Name = "Ambiance_" .. name
		loops[name] = s
		s:Play()
	end
	fadeTo(s :: Sound, volume, t or 2)
end

-- Bruitage ponctuel. Avec une position : son 3D dans le monde.
function Audio.sfx(name: string, at: Vector3?, volume: number?, speed: number?)
	local id = (Data.SFX :: any)[name]
	if not id then
		return
	end
	local parent: Instance = getGroup()
	local holder: Attachment? = nil
	if at then
		local a = Instance.new("Attachment")
		a.WorldPosition = at
		a.Parent = Workspace.Terrain
		holder = a
		parent = a
	end
	local s = newSound(id, false, volume or 0.6, parent)
	s.PlaybackSpeed = speed or 1
	if at then
		s.RollOffMaxDistance = 900
		s.RollOffMinDistance = 40
	end
	s:Play()
	s.Ended:Once(function()
		if holder then
			holder:Destroy()
		else
			s:Destroy()
		end
	end)
	task.delay(20, function()
		if holder and holder.Parent then
			holder:Destroy()
		elseif s.Parent then
			s:Destroy()
		end
	end)
end

-- Ralenti sonore (coup final du boss).
function Audio.slowMotion(duration: number)
	local g = getGroup()
	local pitch = Instance.new("PitchShiftSoundEffect")
	pitch.Octave = 0.6
	pitch.Parent = g
	local eq = Instance.new("EqualizerSoundEffect")
	eq.HighGain = -18
	eq.MidGain = -4
	eq.Parent = g
	task.delay(duration, function()
		pitch:Destroy()
		eq:Destroy()
	end)
end

function Audio.stop()
	for _, s in musicTracks do
		s:Destroy()
	end
	table.clear(musicTracks)
	for _, s in loops do
		s:Destroy()
	end
	table.clear(loops)
	currentMusic = ""
	local g = group
	if g then
		g:Destroy()
		group = nil
	end
	duck(false)
end

return Audio
