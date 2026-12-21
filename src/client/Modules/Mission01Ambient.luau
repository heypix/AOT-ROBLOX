--!strict
-- Mission 01 : vie locale du quartier (côté client, sans collision ni réseau).
-- - Avant l'alerte : passants, marchands, gardes (figurants d'ExpeditionPeople), enfants qui jouent,
--   une charrette tirée par un cheval, des oiseaux.
-- - Événements : charrette de pommes renversée, fusée rouge, oiseaux qui s'envolent, explosion.
-- - Pendant le chaos : lumière orangée, braises, brume de fumée.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local People = require(script.Parent:WaitForChild("ExpeditionPeople") :: ModuleScript) :: any

local V = Vector3.new
local F = CFrame.new

local Ambient = {}

local origin = CFrame.identity
local folder: Folder? = nil
local renderConn: RBXScriptConnection? = nil
local extras: { (t: number) -> () } = {}
local tint: ColorCorrectionEffect? = nil
local savedLighting: { [string]: any }? = nil
local lightFx: { Instance } = {} -- éclat, rayons du soleil, atmosphère créés pour la mission
local rng = Random.new()

local function getFolder(): Folder
	local f = folder
	if not f or not f.Parent then
		local created = Instance.new("Folder")
		created.Name = "Mission01_Ambiance"
		created.Parent = Workspace
		folder = created
		return created
	end
	return f
end

local function part(
	parent: Instance,
	name: string,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Parent = parent
	return p
end

local function at(localPos: Vector3): Vector3
	return origin:PointToWorldSpace(localPos)
end

function Ambient.setOrigin(cf: CFrame)
	origin = cf
end

-- Itinéraires des figurants : avenue (z = 0), marché, ruelles du quartier Est.
local function path(role: string, x: number, z: number, tx: number?, tz: number?, speed: number?, angle: number?)
	return {
		role = role,
		a = V(x, 0, z),
		b = if tx then V(tx, 0, tz) else nil,
		speed = speed or 4,
		yaw = math.rad(angle or 0),
	}
end
local ROUTES = {
	path("civil", -10, 16, 120, 16, 5),
	path("civil", 60, -16, -60, -16, 4.5),
	path("marchand", 30, 22, nil, nil, nil, 180),
	path("marchand", 70, -24, nil, nil, nil, 0),
	path("docker", 90, 18, 160, 18, 3.6),
	path("garde", 140, -12, 260, -12, 5),
	path("civil", 200, 14, 120, 14, 6),
	path("civil", 240, -18, 320, -18, 5),
	path("marchand", 300, 22, nil, nil, nil, 200),
	path("soigneur", 330, -20, nil, nil, nil, 30),
	path("civil", 380, 10, 300, 10, 5),
	path("garde", 440, -8, 440, 60, 4),
	path("civil", -120, 14, -40, 14, 5),
	path("docker", -180, -16, -100, -16, 4),
	path("civil", 20, 60, 20, 140, 6),
	path("civil", 100, -60, 180, -60, 5),
	path("marchand", 260, 75, nil, nil, nil, 90),
	path("civil", 330, 80, 260, 80, 5),
	path("garde", 380, -60, 380, -140, 4),
	path("civil", -60, -40, -60, -110, 5),
}

-- Enfants : petites silhouettes qui se poursuivent en rond.
local function kids(center: Vector3)
	local f = getFolder()
	local list = {}
	for i = 1, 3 do
		local m = Instance.new("Model")
		m.Name = "Enfant"
		local body =
			part(m, "Corps", F(), V(1.1, 1.4, 0.7), Color3.fromHSV(rng:NextNumber(), 0.5, 0.7), Enum.Material.Fabric)
		local head = part(m, "Tête", F(), V(0.9, 0.9, 0.9), Color3.fromRGB(226, 182, 150))
		local legs = part(m, "Jambes", F(), V(1, 1.2, 0.6), Color3.fromRGB(70, 55, 45))
		m.Parent = f
		list[i] = { body = body, head = head, legs = legs }
	end
	table.insert(extras, function(t: number)
		for i, k in list do
			local a = t * 1.6 + i * 2.1
			local pos = at(center) + V(math.cos(a) * 7, 0, math.sin(a) * 5)
			local look = CFrame.lookAt(pos, pos + V(-math.sin(a), 0, math.cos(a)))
			local hop = math.abs(math.sin(t * 9 + i)) * 0.4
			k.legs.CFrame = look * F(0, 0.6 + hop, 0)
			k.body.CFrame = look * F(0, 1.9 + hop, 0)
			k.head.CFrame = look * F(0, 3.05 + hop, 0)
		end
	end)
end

-- Charrette tirée par un cheval qui remonte l'avenue.
local function horseCart()
	local f = getFolder()
	local m = Instance.new("Model")
	m.Name = "Charrette du marchand"
	local coat = Color3.fromRGB(92, 60, 38)
	local wood = Color3.fromRGB(110, 72, 44)
	local pieces = {
		{ "Corps", F(0, 5.2, -6), V(2.2, 2.6, 6), coat },
		{ "Encolure", F(0, 7, -9.2) * CFrame.Angles(math.rad(-35), 0, 0), V(1.4, 3.4, 1.6), coat },
		{ "Tête", F(0, 8.6, -10.6) * CFrame.Angles(math.rad(25), 0, 0), V(1.3, 1.3, 2.6), coat },
		{ "Plateau", F(0, 3.4, 2), V(6, 0.8, 8), wood },
		{ "Caisses", F(0, 5, 2), V(4.5, 2.6, 6), Color3.fromRGB(150, 110, 70) },
	}
	local parts = {}
	for _, p in pieces do
		local x = part(m, p[1], p[2], p[3], p[4], Enum.Material.SmoothPlastic)
		table.insert(parts, { part = x, offset = p[2] })
	end
	local legs = {}
	for _, lx in { -0.7, 0.7 } do
		for _, lz in { -8.2, -3.8 } do
			local leg = part(m, "Patte", F(), V(0.6, 4, 0.6), coat)
			table.insert(legs, { part = leg, x = lx, z = lz })
		end
	end
	m.Parent = f
	table.insert(extras, function(t: number)
		local x = 260 - ((t * 6) % 420)
		local base = origin * F(x, 0, -8) * CFrame.Angles(0, math.rad(90), 0)
		for _, p in parts do
			p.part.CFrame = base * p.offset
		end
		for i, l in legs do
			local swing = math.sin(t * 6 + i * math.pi / 2) * 0.4
			l.part.CFrame = base * F(l.x, 4, l.z) * CFrame.Angles(swing, 0, 0) * F(0, -1.6, 0)
		end
	end)
end

function Ambient.startPeace()
	local f = getFolder()
	local crowd = Instance.new("Folder")
	crowd.Name = "Habitants"
	crowd.Parent = f
	local ok, render = pcall(function()
		return People.create(
			crowd,
			{ routes = { Rempart = ROUTES } },
			"Rempart",
			{ role = "marchand", actor = V(40, 0, -26), index = 2 },
			origin.Position
		)
	end)
	kids(V(56, 0, 30))
	kids(V(250, 0, -40))
	horseCart()
	local start = os.clock()
	renderConn = RunService.Heartbeat:Connect(function()
		local t = os.clock() - start
		local camera = Workspace.CurrentCamera
		if ok and render and camera then
			render(t, camera.CFrame.Position, camera.CFrame.Position, false)
		end
		for _, fn in extras do
			fn(t)
		end
	end)
end

function Ambient.stopPeace()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	table.clear(extras)
	local f = folder
	if f then
		local crowd = f:FindFirstChild("Habitants")
		if crowd then
			crowd:Destroy()
		end
		for _, c in f:GetChildren() do
			if c.Name == "Enfant" or c.Name == "Charrette du marchand" then
				c:Destroy()
			end
		end
	end
end

-- Charrette de pommes renversée : des pommes qui roulent sur les pavés.
function Ambient.applesSpill(world: Vector3)
	local f = getFolder()
	local ground = world
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { f }
	local hit = Workspace:Raycast(world + V(30, 60, 24), V(0, -200, 0), params)
	if hit then
		ground = hit.Position
	end
	for _ = 1, 18 do
		local apple = Instance.new("Part")
		apple.Shape = Enum.PartType.Ball
		apple.Size = V(0.7, 0.7, 0.7)
		apple.Color = Color3.fromRGB(190, 30, 30)
		apple.Material = Enum.Material.SmoothPlastic
		apple.Position = ground + V(rng:NextNumber(-1, 1), 3 + rng:NextNumber(0, 2), rng:NextNumber(-1, 1))
		apple.AssemblyLinearVelocity = V(rng:NextNumber(-12, 12), 6, rng:NextNumber(-12, 12))
		apple.CanQuery = false
		apple.Parent = f
		task.delay(25, function()
			apple:Destroy()
		end)
	end
end

-- Oiseaux qui s'envolent d'un coup (avant l'alerte).
function Ambient.birdsFlee(world: Vector3)
	local f = getFolder()
	for i = 1, 14 do
		local bird = part(
			f,
			"Oiseau",
			F(world + V(rng:NextNumber(-30, 30), rng:NextNumber(0, 10), rng:NextNumber(-30, 30))),
			V(1.6, 0.3, 0.8),
			Color3.fromRGB(30, 30, 34)
		)
		local goal = bird.Position + V(-rng:NextNumber(80, 160), rng:NextNumber(60, 110), rng:NextNumber(-80, 80))
		TweenService:Create(
			bird,
			TweenInfo.new(4 + i * 0.1, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ CFrame = CFrame.lookAt(goal, goal + (goal - bird.Position)) }
		):Play()
		task.delay(5, function()
			bird:Destroy()
		end)
	end
end

-- Fusée de détresse rouge : monte, éclate, reste suspendue avec sa fumée.
function Ambient.flare(from: Vector3)
	local f = getFolder()
	local flare = part(f, "Fusée", F(from), V(0.8, 0.8, 0.8), Color3.fromRGB(255, 40, 30), Enum.Material.Neon)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 50, 40)
	light.Range = 60
	light.Brightness = 6
	light.Parent = flare
	local a0 = Instance.new("Attachment")
	a0.Parent = flare
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(220, 60, 50))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.5), NumberSequenceKeypoint.new(1, 6) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(6, 9)
	smoke.Rate = 40
	smoke.Speed = NumberRange.new(0.5, 1)
	smoke.Parent = a0
	local top = from + V(-10, 130, 0)
	TweenService:Create(flare, TweenInfo.new(2.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = top })
		:Play()
	task.delay(2.2, function()
		TweenService:Create(flare, TweenInfo.new(14, Enum.EasingStyle.Linear), { Position = top + V(-8, -30, 4) })
			:Play()
		TweenService:Create(light, TweenInfo.new(14), { Brightness = 0.5 }):Play()
	end)
	task.delay(18, function()
		smoke.Enabled = false
		task.delay(9, function()
			flare:Destroy()
		end)
	end)
end

-- Lumière et atmosphère du quartier en flammes.
function Ambient.setMood(mood: "peace" | "chaos" | "dusk" | "none")
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if not savedLighting then
		savedLighting = {
			ClockTime = Lighting.ClockTime,
			Density = if atmosphere then atmosphere.Density else nil,
			Color = if atmosphere then atmosphere.Color else nil,
			Decay = if atmosphere then atmosphere.Decay else nil,
			Haze = if atmosphere then atmosphere.Haze else nil,
			Glare = if atmosphere then atmosphere.Glare else nil,
		}
	end
	-- Lumière du district : brume dorée, léger éclat sur les lanternes, rayons du soleil.
	if #lightFx == 0 then
		if not atmosphere then
			local created = Instance.new("Atmosphere")
			created.Name = "Mission01_Atmosphère"
			created.Density = 0.25
			created.Parent = Lighting
			atmosphere = created
			table.insert(lightFx, created)
		end
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "Mission01_Éclat"
		bloom.Intensity = 0.35
		bloom.Size = 28
		bloom.Threshold = 1.8
		bloom.Parent = Lighting
		table.insert(lightFx, bloom)
		local rays = Instance.new("SunRaysEffect")
		rays.Name = "Mission01_Rayons"
		rays.Intensity = 0.05
		rays.Spread = 0.6
		rays.Parent = Lighting
		table.insert(lightFx, rays)
	end
	if not tint then
		local created = Instance.new("ColorCorrectionEffect")
		created.Name = "Mission01_Lumière"
		created.Parent = Lighting
		tint = created
	end
	local cc = tint :: ColorCorrectionEffect
	local info = TweenInfo.new(4, Enum.EasingStyle.Sine)
	if mood == "peace" then
		TweenService:Create(
			cc,
			info,
			{ TintColor = Color3.fromRGB(255, 244, 226), Saturation = 0.1, Contrast = 0.06, Brightness = 0.02 }
		):Play()
		if atmosphere then
			TweenService:Create(atmosphere, info, {
				Density = 0.27,
				Haze = 1.3,
				Glare = 0.3,
				Color = Color3.fromRGB(206, 196, 178),
				Decay = Color3.fromRGB(118, 126, 140),
			}):Play()
		end
	elseif mood == "chaos" then
		TweenService:Create(
			cc,
			info,
			{ TintColor = Color3.fromRGB(255, 214, 180), Saturation = -0.12, Contrast = 0.12, Brightness = -0.02 }
		):Play()
		if atmosphere then
			TweenService:Create(
				atmosphere,
				info,
				{ Density = 0.42, Color = Color3.fromRGB(190, 160, 140), Decay = Color3.fromRGB(120, 80, 60) }
			):Play()
		end
		-- Braises qui volent autour du joueur.
		local camera = Workspace.CurrentCamera
		if camera and not getFolder():FindFirstChild("Braises") then
			local holder = part(getFolder(), "Braises", F(), V(1, 1, 1), Color3.new(0, 0, 0))
			holder.Transparency = 1
			local embers = Instance.new("ParticleEmitter")
			embers.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			embers.Color = ColorSequence.new(Color3.fromRGB(255, 160, 60))
			embers.LightEmission = 1
			embers.Size = NumberSequence.new(0.25)
			embers.Lifetime = NumberRange.new(3, 5)
			embers.Rate = 25
			embers.Speed = NumberRange.new(2, 5)
			embers.SpreadAngle = Vector2.new(180, 180)
			embers.Acceleration = V(-2, 3, 0)
			embers.Parent = holder
			table.insert(extras, function(_t: number)
				local cam = Workspace.CurrentCamera
				if cam then
					holder.CFrame = cam.CFrame * F(0, 0, -20)
				end
			end)
			if not renderConn then
				local start = os.clock()
				renderConn = RunService.Heartbeat:Connect(function()
					for _, fn in extras do
						fn(os.clock() - start)
					end
				end)
			end
		end
	elseif mood == "dusk" then
		TweenService:Create(Lighting, TweenInfo.new(6, Enum.EasingStyle.Sine), { ClockTime = 17.9 }):Play()
		TweenService:Create(cc, info, { TintColor = Color3.fromRGB(255, 200, 170), Saturation = -0.2, Contrast = 0.1 })
			:Play()
	end
end

function Ambient.stop()
	Ambient.stopPeace()
	if renderConn then
		renderConn:Disconnect()
		renderConn = nil
	end
	table.clear(extras)
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
	if tint then
		tint:Destroy()
		tint = nil
	end
	for _, fx in lightFx do
		fx:Destroy()
	end
	table.clear(lightFx)
	local saved = savedLighting
	if saved then
		local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
		if atmosphere and saved.Density then
			atmosphere.Density = saved.Density
			atmosphere.Color = saved.Color
			atmosphere.Decay = saved.Decay
			atmosphere.Haze = saved.Haze
			atmosphere.Glare = saved.Glare
		end
		savedLighting = nil
	end
end

return Ambient
