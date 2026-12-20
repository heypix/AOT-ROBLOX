-- Séquences et repères locaux. Les données de mission viennent du serveur.
local Run = game:GetService("RunService")
local Tween = game:GetService("TweenService")
local Director = require(script.Parent:WaitForChild("ExpeditionDirector"))
local missionActive
local Collection = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local player = game.Players.LocalPlayer
local FX = {}
local V, F = Vector3.new, CFrame.new
local gold = Color3.fromRGB(248,205,130)
local ink = Color3.fromRGB(16,28,30)
local running, active, sector, progress
local flags = {}
local baseTime, oldHaze, oldDensity
local windClock = 0
local function animate(obj,duration,props)
	local t = Tween:Create(obj,TweenInfo.new(duration,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),props)
	t:Play()
end
local function box(parent,name,size,pos,color)
	local a=Instance.new("Frame")
	a.Name=name
	a.Size=size
	a.Position=pos
	a.BackgroundColor3=color
	a.BorderSizePixel=0
	a.Parent=parent
	return a
end
local function label(parent,name,width,x)
	local a=Instance.new("TextLabel")
	a.Name=name
	a.BackgroundTransparency=1
	a.Size=UDim2.fromOffset(width,38)
	a.Position=UDim2.fromOffset(x,0)
	a.Text=""
	a.Font=Enum.Font.GothamMedium
	a.TextSize=13
	a.TextColor3=gold
	a.Parent=parent
	return a
end
local gui=Instance.new("ScreenGui")
gui.Name="BoussoleExpedition"
gui.ResetOnSpawn=false
gui.DisplayOrder=4
gui.Enabled=false
gui.Parent=player:WaitForChild("PlayerGui")
local dial=box(gui,"Cap",UDim2.fromOffset(228,40),UDim2.new(1,-20,0,20),ink)
dial.AnchorPoint=Vector2.new(1,0)
dial.BackgroundTransparency=.11
local scale=Instance.new("UIScale",dial)
local pointer=label(dial,"Direction",38,2)
pointer.Text="▲"
pointer.TextSize=19
local target=label(dial,"Destination",180,38)
local track=box(dial,"Suivi",UDim2.new(1,0,0,2),UDim2.new(0,0,1,-2),Color3.fromRGB(80,85,76))
local fill=box(track,"Progression",UDim2.fromScale(0,1),UDim2.new(),gold)
local flash=label(dial,"Confirmation",228,0)
flash.TextTransparency=1
flash.TextStrokeColor3=ink
local stamp=0
local function confirm(message)
	stamp+=1
	local id=stamp
	flash.Text=message
	flash.Position=UDim2.fromOffset(0,56)
	flash.TextTransparency=1
	animate(flash,.25,{TextTransparency=0,TextStrokeTransparency=.25,Position=UDim2.fromOffset(0,40)})
	task.delay(1.6,function()
		if stamp==id then animate(flash,.35,{TextTransparency=1,TextStrokeTransparency=1}) end
	end)
end
local function trackFlag(a)
	if a:IsA("BasePart") and a:GetAttribute("Vent") then flags[a]=a.CFrame end
end
local function atmosphere(name,id)
	local sky=Lighting:FindFirstChildOfClass("Atmosphere")
	if not sky then return end
	if name then
		oldHaze,oldDensity=sky.Haze,sky.Density
		local haze=({Rempart=1.05,Port=2,Foret=1.6,Ruines=1.85})[name]
		animate(sky,1.5,{Haze=haze,Density=name=="Port" and .392 or .342})
		if id~="nuit_sans_aube" then
			baseTime=Lighting.ClockTime
			Lighting.ClockTime=({Rempart=16.55,Port=7.6,Foret=15.4,Ruines=17.25})[name]
		end
	elseif oldHaze then
		animate(sky,.48,{Haze=oldHaze,Density=oldDensity})
		if baseTime then Lighting.ClockTime=baseTime end
		baseTime,oldHaze,oldDensity=nil,nil,nil
	end
end
local connection
function FX.status(s,mission,mine)
	local on=mine and s.phase=="Active" and mission~=nil
	if not on then
		if active then
			active=false
			missionActive=nil
			Director.stop()
			gui.Enabled=false
			atmosphere(nil)
			for a,cf in flags do if a.Parent then a.CFrame=cf end end
			table.clear(flags)
			if connection then connection:Disconnect() end
			if running then running() end
		end
		return
	end
	if not active then
		active=true
		missionActive=mission
		sector=mission.sector
		progress={kills=s.kills,secured=s.secured}
		atmosphere(sector,mission.id)
		fill.Size=UDim2.fromScale(0,1)
		flash.TextTransparency=1
		flash.TextStrokeTransparency=1
		gui.Enabled=not running
		for _,a in Collection:GetTagged("FanionExpedition") do trackFlag(a) end
		connection=Collection:GetInstanceAddedSignal("FanionExpedition"):Connect(trackFlag)
	end
	if mission.scenario then
		-- Mission scénarisée : la boussole reste, les confirmations viennent du scénario.
		progress.kills,progress.secured=s.kills,s.secured
		fill.Size=UDim2.fromScale(0,1)
		return
	end
	if s.kills>progress.kills then confirm("TITAN ABATTU   ·   "..s.kills.." / "..s.target)
	elseif s.secured>progress.secured then confirm("OBJECTIF VALIDÉ   ·   "..s.secured.." / "..mission.taskCount) end
	progress.kills,progress.secured=s.kills,s.secured
	animate(fill,.42,{Size=UDim2.fromScale((s.kills+s.secured)/math.max(1,s.target+mission.taskCount),1)})
end
local tickTime=0
Run.Heartbeat:Connect(function(dt)
	if not active then return end
	windClock+=dt
	if windClock>.05 then
		windClock=0
		local now=os.clock()
		for a,cf in flags do
			if not a:IsDescendantOf(workspace) then flags[a]=nil
			else
				local wave=math.sin(now*3.1+cf.X*.4+cf.Z*.3)
				local edge=a.Size.X*.5
				a.CFrame=cf*F(-edge,0,0)*CFrame.Angles(0,wave*.19,.035*math.cos(now*5+cf.X))*F(edge,0,0)
			end
		end
	end
	tickTime+=dt
	if tickTime<.1 or running then return end
	tickTime=0
	local camera=workspace.CurrentCamera
	local root=player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not camera then return end
	scale.Scale=math.clamp(camera.ViewportSize.X/980,.64,1)
	dial.Position=UDim2.new(1,-16,0,camera.ViewportSize.X<690 and 113 or 20)
	local best,caption,distance=nil,nil,math.huge
	local function consider(pos,name)
		local d=(root.Position-pos).Magnitude
		if d<distance then best,caption,distance=pos,name,d end
	end
	local sites=workspace:FindFirstChild("ObjectifsExpedition")
	if sites then
		for _,a in sites:GetDescendants() do
			if a:IsA("BillboardGui") and a.Name=="Repère" and a.Enabled then
				local text=a:FindFirstChildOfClass("TextLabel")
				if text then consider(a.Parent.Position,text.Text) end
			end
		end
	end
	if not best then
		for _,a in Collection:GetTagged("Titan") do
			if a:IsA("Model") and a:GetAttribute("Alive") and a:IsDescendantOf(workspace) then consider(a:GetPivot().Position,"TITAN") end
		end
	end
	if not best and sites then
		local pole=sites:FindFirstChild("Mât de repli")
		if pole then consider(pole.Position,"REPLI") end
	end
	dial.Visible=best~=nil
	if best then
		local delta=best-root.Position
		local view=camera.CFrame.LookVector
		local bearing=math.atan2(delta.X,-delta.Z)-math.atan2(view.X,-view.Z)
		local turn=(math.deg(bearing)-pointer.Rotation+180)%360-180
		animate(pointer,.14,{Rotation=pointer.Rotation+turn})
		target.Text=caption.."   ·   "..math.round(distance).." st"
	end
end)
function FX.arrive(pos,ui,hud)
	if running or not active or not missionActive then return end
	running=Director.enter(missionActive,pos,ui,hud,function()
		running=nil
		gui.Enabled=active
	end)
	gui.Enabled=active and not running
end
-- Garder les affiches lisibles même si une escouade stationne devant le tableau.
local hidden={}
function FX.clearBoard(open)
	if not open then
		for a,previous in hidden do
			if a.Parent then
				if a:IsA("BasePart") then a.LocalTransparencyModifier=previous
				else a.Enabled=previous end
			end
		end
		table.clear(hidden)
		return
	end
	local function conceal(model)
		if not model then return end
		for _,a in model:GetDescendants() do
			if a:IsA("BasePart") then
				hidden[a]=a.LocalTransparencyModifier
				a.LocalTransparencyModifier=1
			elseif a:IsA("BillboardGui") then
				hidden[a]=a.Enabled
				a.Enabled=false
			end
		end
	end
	conceal(player.Character)
	for _,member in Collection:GetTagged("SquadMember") do
		if member:GetAttribute("OwnerUserId")==player.UserId then conceal(member) end
	end
end
return FX