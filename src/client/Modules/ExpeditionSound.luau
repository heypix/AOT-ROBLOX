-- Bruitages du Creator Store, séparés des sons de combat et de l'équipement.
local Tween=game:GetService("TweenService")
local SoundService=game:GetService("SoundService")
local V=Vector3.new
local Soundscape={}
local library={
	forest=9112781689,birds=9116971178,gulls=9112870701,water=9116203162,marina=9112869704,
	market=9112841064,crowd=9120112286,wind=9113286969,desert=9114057104,crickets=9112764891,
	fire=150367086,bell=9113804436,raven=9118067220,owl=9117181540,thunder=9120018172,
	horn=8784527484,wood=9126282474,alarm=6875748361,
}
local function wire(parent,a,b)
	local w=Instance.new("Wire")
	w.SourceInstance=a
	w.TargetInstance=b
	w.Parent=parent
end
local function fade(player,seconds,volume)
	Tween:Create(player,TweenInfo.new(seconds,Enum.EasingStyle.Sine),{Volume=volume}):Play()
end
function Soundscape.enter(origin,sector,shot)
	local group=Instance.new("Folder")
	group.Name="PaysageSonore"
	group.Parent=SoundService
	local sources=Instance.new("Folder")
	sources.Name="SourcesExpedition"
	sources.Parent=workspace
	local output=Instance.new("AudioDeviceOutput")
	output.Parent=group
	local alive=true
	local layers={}
	local function channel(name,volume,loop,radius,locations)
		local sound=Instance.new("AudioPlayer")
		sound.Name=name
		sound.Asset="rbxassetid://"..library[name]
		sound.Looping=loop
		sound.Volume=0
		sound.Parent=group
		if locations then
			for i,localPos in locations do
				local anchor=Instance.new("Part")
				anchor.Name=name..i
				anchor.Anchored=true
				anchor.Transparency=1
				anchor.CanCollide=false
				anchor.CanTouch=false
				anchor.CanQuery=false
				anchor.Size=V(.1,.1,.1)
				anchor.Position=origin+localPos
				anchor.Parent=sources
				local emitter=Instance.new("AudioEmitter")
				emitter:SetDistanceAttenuation({[0]=1,[radius*.16]=.86,[radius*.55]=.25,[radius]=0})
				emitter.Parent=anchor
				wire(emitter,sound,emitter)
			end
		else
			wire(sound,sound,output)
		end
		layers[sound]=volume
		if loop then
			sound:Play()
			fade(sound,1.5,volume)
		end
		return sound
	end
	-- Les niveaux dépendent du volume propre à chaque enregistrement.
	local cueVolumes={bell=.27,horn=.16,owl=.34,wood=.12,raven=.24,thunder=.33}
	local cue=channel(shot.cue,cueVolumes[shot.cue] or .2,false)
	local secondary
	if sector=="Rempart" then
		channel("wind",.91,true)
		channel("market",.28,true,165,{V(-79,4,-86),V(80,4,86),V(303,5,131),V(-312,4,-116)})
		channel("crowd",.17,true,125,{V(82,5,-86),V(-82,5,86),V(-329,4,-144)})
		secondary=channel("alarm",.12,false,350,{V(226,46,0),V(0,49,-215)})
	elseif sector=="Port" then
		channel("marina",1.5,true)
		channel("water",.91,true,180,{V(-150,1,-221),V(126,1,-215),V(-140,1,206),V(145,1,210)})
		channel("gulls",1.31,true,305,{V(-102,55,-186),V(108,44,201)})
		secondary=channel("wood",.17,false,250,{V(0,16,-180),V(0,16,180)})
	elseif sector=="Foret" then
		channel("forest",2.1,true)
		channel("birds",.56,true,236,{V(-93,62,-88),V(125,60,95),V(0,92,-350),V(267,63,193),V(-273,72,109)})
		secondary=channel("raven",.13,false,385,{V(-75,61,72),V(121,73,-196)})
	else
		channel("desert",1.06,true)
		if shot.index=="06" then channel("crickets",.24,true) end
		channel("fire",.27,true,109,{V(49,4,-47),V(-95,3,64),V(25,4,-211),V(-211,3,-25),V(-25,3,211),V(211,3,25),V(306,3,-384),V(-248,4,251)})
		secondary=channel(shot.index=="06" and "thunder" or "raven",.14,false)
	end
	local function once(sound)
		if not alive then return end
		sound.TimePosition=0
		sound.Volume=layers[sound]
		sound:Play()
	end
	local rng=Random.new()
	local function distant()
		if not alive then return end
		once(secondary)
		task.delay(rng:NextNumber(27,58),distant)
	end
	task.delay(rng:NextNumber(12,21),distant)
	local function stop()
		if not alive then return end
		alive=false
		for p in layers do fade(p,.56,0) end
		task.delay(.65,function()
			group:Destroy()
			sources:Destroy()
		end)
	end
	return {
		cue=function() once(cue) end,
		endCue=function() if alive then fade(cue,.42,0) end end,
		stop=stop,
	}
end
return Soundscape