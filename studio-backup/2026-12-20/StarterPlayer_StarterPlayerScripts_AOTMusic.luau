local SoundService=game:GetService("SoundService")
local TweenService=game:GetService("TweenService")
local tracks={
 {title="O Peso Da Liberdade (Shingeki no Kyojin)",id="114902757512955"},
 {title="Beyond the Walls (Attack on Titan)",id="137202804675393"},
 {title="Ashes Of Me (Attack On Titan)",id="121667096163357"}, {title="Attack on Titan Revolution",id="87528243176833"},
 {title="Levi (AOT Type Beat)",id="72878982815851"},
 {title="The Rumbling But it's Lofi (Attack On Titan)",id="131737171257366"}, {title="Attack on Titan Vibes",id="101717210464651"},
 {title="O Sonho Era Meu (Attack on Titan)",id="72433458737341"},
 {title="Rise of the Titans - Epic Cinematic Music",id="89762669246029"},
 {title="Run of Titans - Epic Orchestral Workout Music",id="128775894052374"},
}
local VOLUME=0.22
local group=Instance.new("Folder")
group.Name="AOTMusic"
group.Parent=SoundService
local output=Instance.new("AudioDeviceOutput")
output.Parent=group
local index=0
while group.Parent do
 index=index%#tracks+1
 local track=tracks[index]
 local player=Instance.new("AudioPlayer")
 player.Name=track.title
 player.AutoLoad=true
 player.Looping=false
 player.Volume=0
 player.Asset="rbxassetid://"..track.id
 player.Parent=group
 local wire=Instance.new("Wire")
 wire.SourceInstance=player
 wire.TargetInstance=output
 wire.Parent=player
 local ended=false
 local connection=player.Ended:Connect(function() ended=true end)
 local deadline=os.clock()+15
 while group.Parent and not player.IsReady and os.clock()<deadline do task.wait(.25) end
 if group.Parent and player.IsReady then
  player.TimePosition=0
  player:Play()
  local fade=TweenService:Create(player,TweenInfo.new(1.5),{Volume=VOLUME})
  fade:Play()
  local limit=os.clock()+math.max(player.TimeLength+8,15)
  while group.Parent and not ended and os.clock()<limit do task.wait(.5) end
  fade:Cancel()
  player:Stop()
 else
  warn("Piste indisponible : "..track.title)
 end
 connection:Disconnect()
 player:Destroy()
 task.wait(1)
end
