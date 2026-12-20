-- Ouvertures jouées dans le décor de la mission. La caméra ODM reste active en dessous.
local Run=game:GetService("RunService")
local Input=game:GetService("UserInputService")
local Tween=game:GetService("TweenService")
local player=game.Players.LocalPlayer
local Book=require(script.Parent:WaitForChild("ExpeditionScenes"))
local People=require(script.Parent:WaitForChild("ExpeditionPeople"))
local Sound=require(script.Parent:WaitForChild("ExpeditionSound"))
local V,UD=Vector3.new,UDim2
local Scene={}
local session
local function tween(obj,time,goal)
	Tween:Create(obj,TweenInfo.new(time,Enum.EasingStyle.Quad,Enum.EasingDirection.Out),goal):Play()
end
local function title(shot)
	local gui=Instance.new("ScreenGui")
	gui.Name="OuvertureExpedition"
	gui.IgnoreGuiInset=true
	gui.ResetOnSpawn=false
	gui.DisplayOrder=12
	gui.Parent=player.PlayerGui
	local screen=Instance.new("Frame")
	screen.BackgroundColor3=Color3.fromRGB(6,10,12)
	screen.BackgroundTransparency=1
	screen.Size=UD.fromScale(1,1)
	screen.ZIndex=10
	screen.BorderSizePixel=0
	screen.Parent=gui
	local gold=Color3.fromRGB(255,209,127)
	local function text(name,value,x,y,width,height,font,size,color)
		local a=Instance.new("TextLabel")
		a.Name=name
		a.Size=UD.fromScale(width,height)
		a.Position=UD.fromScale(x,y)
		a.Text=value
		a.Font=font
		a.BackgroundTransparency=1
		a.TextColor3=color
		a.TextStrokeColor3=Color3.fromRGB(12,13,16)
		a.TextStrokeTransparency=1
		a.TextTransparency=1
		a.TextScaled=true
		a.TextWrapped=true
		a.TextXAlignment=Enum.TextXAlignment.Left
		local limit=Instance.new("UITextSizeConstraint")
		limit.MaxTextSize=size
		limit.Parent=a
		a.Parent=gui
		return a
	end
	local index=text("Ordre","EXPÉDITION    /    "..shot.index,.068,.675,.66,.03,Enum.Font.GothamBold,16,gold)
	local place=text("Chapitre",shot.title,.068,.704,.82,.08,Enum.Font.Garamond,53,Color3.fromRGB(255,245,219))
	local speaker=text("Personnage",shot.voice,.07,.718,.76,.039,Enum.Font.GothamBold,19,gold)
	local line=text("Consigne",shot.line,.07,.759,.86,.084,Enum.Font.GothamMedium,22,Color3.fromRGB(255,250,238))
	local bar=Instance.new("Frame")
	bar.BackgroundColor3=gold
	bar.BorderSizePixel=0
	bar.Position=UD.fromScale(.052,.68)
	bar.Size=UD.fromScale(.003,0)
	bar.Parent=gui
	local function show(a,x)
		tween(a,.4,{TextTransparency=0,TextStrokeTransparency=.22,Position=UD.fromScale(x,a.Position.Y.Scale)})
	end
	show(index,.075)
	show(place,.075)
	tween(bar,.57,{Size=UD.fromScale(.003,.094)})
	local function speak()
		index.Visible=false
		place.Visible=false
		bar.Position=UD.fromScale(.052,.728)
		tween(bar,.26,{Size=UD.fromScale(.003,.095)})
		show(speaker,.075)
		show(line,.075)
	end
	return gui,screen,speak
end
function Scene.stop()
	if not session then return end
	local old=session
	session=nil
	if old.cut then old.cut() end
	old.render:Disconnect()
	old.actors:Destroy()
	old.audio.stop()
end
function Scene.enter(mission,pos,ui,hud,onFinish)
	Scene.stop()
	local shot=Book.shots[mission.id]
	local current=workspace.CurrentCamera
	local char=player.Character
	local root=char and char:FindFirstChild("HumanoidRootPart")
	if not shot or not current or not root then return end
	local maps=workspace:FindFirstChild("TrostOperations")
	local sector=maps and maps:FindFirstChild(mission.sector)
	local floor=sector and sector:FindFirstChild("Sol")
	local origin=if floor then floor.Position+V(0,floor.Size.Y/2,0) else V(pos.X,0,pos.Z)
	local actors=Instance.new("Folder")
	actors.Name="HabitantsExpedition"
	local draw=People.create(actors,Book,mission.sector,shot,origin)
	actors.Parent=workspace
	local audio=Sound.enter(origin,mission.sector,shot)
	local entry={actors=actors,audio=audio}
	session=entry
	local start=os.clock()
	entry.render=Run.Heartbeat:Connect(function()
		local cam=workspace.CurrentCamera
		if root.Parent and cam then
			draw(os.clock()-start,cam.CFrame.Position,root.Position,false)
		end
	end)
	if (root.Position-pos).Magnitude>24 or not floor or root.AssemblyLinearVelocity.Magnitude>35 then return end
	local gui,screen,speak=title(shot)
	local click
	local fov=current.FieldOfView
	local cut=false
	local landing=false
	local controls={}
	for _,name in {"GrappleAimRings","GrappleReticle","CombatFeedback"} do
		local item=player.PlayerGui:FindFirstChild(name)
		if item and item.Enabled then
			item.Enabled=false
			table.insert(controls,item)
		end
	end
	local hidden={}
	-- Les marqueurs 3D ne doivent pas apparaître sur le visage des figurants.
	local sites=workspace:FindFirstChild("ObjectifsExpedition")
	if sites then
		for _,v in sites:GetDescendants() do
			if v:IsA("BillboardGui") and v.Enabled then
				v.Enabled=false
				table.insert(hidden,v)
			end
		end
	end
	local function finish()
		if not entry.cut then return end
		entry.cut=nil
		Run:UnbindFromRenderStep("ExpeditionArrival")
		if click then click:Disconnect() end
		current.FieldOfView=fov
		for _,v in hidden do
			if v.Parent then
				local prompt=v.Parent:FindFirstChildWhichIsA("ProximityPrompt",true)
				v.Enabled=not prompt or prompt.Enabled
			end
		end
		for _,v in controls do if v.Parent then v.Enabled=true end end
		audio.endCue()
		gui:Destroy()
		ui.setLetterbox(false,.32)
		ui.setSkipHint(false)
		hud.setVisible(true)
		onFinish()
	end
	entry.cut=finish
	hud.setVisible(false)
	ui.setLetterbox(true,.2)
	ui.setSkipHint(true)
	click=Input.InputBegan:Connect(function(input,used)
		if not used and input.UserInputType~=Enum.UserInputType.MouseMovement then finish() end
	end)
	audio.cue()
	local beat=2.44
	local endAt=5.96
	Run:BindToRenderStep("ExpeditionArrival",Enum.RenderPriority.Camera.Value+2,function()
		local t=os.clock()-start
		if t>=endAt or not root.Parent or current~=workspace.CurrentCamera or (root.Position-pos).Magnitude>13 or char:GetAttribute("ODMHooked") then
			finish()
			return
		end
		if t<beat then
			local f=t/beat
			current.CFrame=CFrame.lookAt(origin+shot.from:Lerp(shot.to,f),origin+shot.look)
			current.FieldOfView=shot.lens-5*f
			screen.BackgroundTransparency=1-math.clamp((t-beat+.14)/.14,0,1)*.86
		elseif t<endAt-.32 then
			if not cut then
				cut=true
				speak()
			end
			local u=(t-beat)/(endAt-beat)
			local center=origin+shot.actor
			local look=center+V(.34,shot.focal+.17*u,0)
			current.CFrame=CFrame.lookAt(center+shot.close:Lerp(shot.endAt,u*(2-u)),look)
			current.FieldOfView=48-3*u
			screen.BackgroundTransparency=math.clamp((t-beat)/.24,0,1)*math.clamp((endAt-.32-t)/.26,0,1)
		else
			if not landing then
				landing=true
				for _,v in gui:GetChildren() do if v~=screen then v.Visible=false end end
				current.FieldOfView=fov
			end
			screen.BackgroundTransparency=1-(endAt-t)/.32
		end
	end)
	task.delay(endAt+.25,finish)
	return finish
end
return Scene