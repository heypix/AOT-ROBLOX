--!strict
-- Mission 01 : décors construits pendant la mission (portes, convoi, barricades, incendies, effondrements)
-- et modifications TEMPORAIRES du quartier du Rempart (ouverture des deux portes dans la muraille).
-- Tout ce qui est créé ou caché ici est rendu à l'identique par Set.cleanup().

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local District = require(script.Parent.Mission01District)

local Set = {}

local V = Vector3.new
local F = CFrame.new

export type Origin = CFrame

local root: Folder? = nil
local origin = CFrame.identity
local sector: Instance? = nil
local hidden: { { part: BasePart, transparency: number, collide: boolean, query: boolean } } = {}
local hiddenSet: { [BasePart]: boolean } = {}
local rng = Random.new()
local wallTop = 85 -- hauteur du chemin de ronde (85 dans le quartier d'origine, plus dans le district)
local district: Model? = nil
local stored: { { inst: Instance, parent: Instance } } = {}

local STONE = Color3.fromRGB(176, 168, 150)
local DARK_STONE = Color3.fromRGB(120, 113, 101)
local WOOD = Color3.fromRGB(110, 72, 44)
local DARK_WOOD = Color3.fromRGB(70, 46, 30)
local IRON = Color3.fromRGB(58, 60, 64)
local CLOTH = Color3.fromRGB(29, 74, 60)
local GOLD = Color3.fromRGB(247, 195, 103)

-- Outils ------------------------------------------------------------------------------

local function folder(): Folder
	local f = root
	if not f then
		local created = Instance.new("Folder")
		created.Name = "Mission01_Decor"
		created.Parent = Workspace
		root = created
		return created
	end
	return f
end

function Set.part(
	parent: Instance,
	name: string,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	collide: boolean?
): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = collide ~= false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end
local part = Set.part

function Set.model(name: string, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent or folder()
	return m
end

-- Position du monde depuis une position relative au secteur.
function Set.at(localPos: Vector3): Vector3
	return origin:PointToWorldSpace(localPos)
end

function Set.cf(localPos: Vector3, yaw: number?): CFrame
	return origin * F(localPos) * CFrame.Angles(0, yaw or 0, 0)
end

function Set.origin(): CFrame
	return origin
end

-- Hauteur du sol / du toit sous un point (relatif), en ignorant les décors de mission et les personnages.
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
function Set.groundAt(localXZ: Vector2): Vector3
	local s = sector
	local top = Set.at(V(localXZ.X, 400, localXZ.Y))
	if s then
		rayParams.FilterDescendantsInstances = { s }
		local hit = Workspace:Raycast(top, V(0, -600, 0), rayParams)
		if hit then
			return origin:PointToObjectSpace(hit.Position)
		end
	end
	return V(localXZ.X, 0, localXZ.Y)
end

-- Cherche un point de sol dégagé près d'un point relatif (pour placer des civils, des caisses...).
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Include
function Set.findOpenGround(center: Vector3, radius: number, clearance: number?): Vector3
	local s = sector
	local need = clearance or 4
	for attempt = 1, 40 do
		local r = if attempt == 1 then 0 else radius * math.sqrt(rng:NextNumber())
		local a = rng:NextNumber(0, math.pi * 2)
		local xz = Vector2.new(center.X + math.cos(a) * r, center.Z + math.sin(a) * r)
		local ground = Set.groundAt(xz)
		if ground.Y < 2 and s then
			overlap.FilterDescendantsInstances = { s, folder() }
			local box =
				Workspace:GetPartBoundsInBox(CFrame.new(Set.at(ground + V(0, 4, 0))), V(need * 2, 6, need * 2), overlap)
			local blocked = false
			for _, hit in box do
				if hit.CanCollide and hit.Name ~= "Sol" then
					blocked = true
					break
				end
			end
			if not blocked then
				return ground
			end
		end
	end
	return V(center.X, 0, center.Z)
end

local function hidePart(p: BasePart)
	if hiddenSet[p] then
		return
	end
	hiddenSet[p] = true
	table.insert(hidden, { part = p, transparency = p.Transparency, collide = p.CanCollide, query = p.CanQuery })
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
end

-- Ouvre un passage dans la muraille : les longues parts sont coupées en deux morceaux (clones),
-- les petites parts dans l'ouverture sont cachées. Tout est rendu par cleanup().
function Set.openWall(localCenter: Vector3, width: number, height: number, depth: number)
	local s = sector
	if not s then
		return
	end
	local boxCf = Set.cf(localCenter + V(0, height / 2, 0))
	overlap.FilterDescendantsInstances = { s }
	local parts = Workspace:GetPartBoundsInBox(boxCf, V(depth, height, width), overlap)
	for _, p in parts do
		if p.Name == "Sol" or not p:IsA("BasePart") then
			continue
		end
		-- Pavés et routes au ras du sol : on les laisse (le passage reste pavé).
		if p.Position.Y + p.Size.Y / 2 < origin.Y + 1.5 then
			continue
		end
		local size = p.Size
		local longest = math.max(size.X, size.Y, size.Z)
		if longest > width * 3 and p:IsA("Part") then
			-- Coupe : on remplace par deux morceaux qui laissent l'ouverture libre.
			local axis = if size.X == longest
				then Vector3.xAxis
				elseif size.Z == longest then Vector3.zAxis
				else Vector3.yAxis
			local c = p.CFrame:PointToObjectSpace(Set.at(localCenter)):Dot(axis)
			local half = longest / 2
			local gapA, gapB = c - width / 2, c + width / 2
			local pieces = { { -half, gapA }, { gapB, half } }
			for _, range in pieces do
				local a, b = range[1], range[2]
				if b - a > 0.5 then
					local piece = p:Clone()
					piece:ClearAllChildren()
					piece.Name = p.Name .. "_Mission01"
					local newSize = size - axis * longest + axis * (b - a)
					piece.Size = newSize
					piece.CFrame = p.CFrame * F(axis * ((a + b) / 2))
					piece.Parent = folder()
				end
			end
			hidePart(p)
			-- Les petites décorations collées à la grande part restent (hors ouverture).
		else
			hidePart(p)
		end
	end
end

-- Pièces de décor ---------------------------------------------------------------------

local gates: { [string]: Model } = {}

-- Corps de garde (tours, arche, vantaux ou herse) dans l'ouverture d'une muraille.
function Set.buildGate(kind: "Outer" | "Inner", localCenter: Vector3, facing: number): Model
	local m = Set.model(if kind == "Outer" then "Porte de l'Est" else "Porte intérieure")
	local W = 40
	local base = Set.cf(localCenter, facing) -- -Z local = vers l'extérieur du quartier
	for _, side in { -1, 1 } do
		local tower = base * F(side * (W / 2 + 11), 0, 0)
		part(m, "Tour", tower * F(0, (wallTop + 39) / 2, 0), V(22, wallTop + 39, 26), STONE, Enum.Material.Brick)
		part(m, "Soubassement", tower * F(0, 6, 0), V(25, 12, 29), DARK_STONE, Enum.Material.Cobblestone)
		part(m, "Corniche", tower * F(0, wallTop + 39.5, 0), V(25, 3, 29), DARK_STONE, Enum.Material.Slate)
		for i = -1, 1 do
			part(m, "Merlon", tower * F(i * 8, wallTop + 43, -12), V(5, 5, 3), STONE, Enum.Material.Brick)
			part(m, "Merlon", tower * F(i * 8, wallTop + 43, 12), V(5, 5, 3), STONE, Enum.Material.Brick)
		end
		part(m, "Meurtrière", tower * F(0, wallTop - 5, -13.2), V(1.4, 9, 0.6), Color3.new(0.05, 0.05, 0.05))
		part(m, "Bannière", tower * F(0, wallTop + 7, 13.3), V(10, 24, 0.3), CLOTH, Enum.Material.Fabric, false)
		part(m, "Blason", tower * F(0, wallTop + 11, 13.5), V(4, 4, 0.2), GOLD, Enum.Material.Metal, false)
	end
	part(m, "Linteau", base * F(0, (62 + wallTop - 3) / 2, 0), V(W + 4, wallTop - 65, 24), STONE, Enum.Material.Brick)
	part(m, "Clé de voûte", base * F(0, 63, -12.3), V(6, 7, 1), DARK_STONE, Enum.Material.Slate)
	part(m, "Chemin de ronde", base * F(0, wallTop - 2, 0), V(W + 50, 2, 26), DARK_STONE, Enum.Material.Slate)
	for i = -4, 4 do
		part(m, "Merlon", base * F(i * 5, wallTop + 1, -12), V(3, 4, 2), STONE, Enum.Material.Brick)
	end
	if kind == "Outer" then
		-- Deux vantaux en bois cerclé de fer : ils voleront en éclats à l'explosion.
		local doors = Instance.new("Model")
		doors.Name = "Vantaux"
		doors.Parent = m
		for _, side in { -1, 1 } do
			local leaf = base * F(side * W / 4, 31, 0)
			part(doors, "Vantail", leaf, V(W / 2, 62, 3), WOOD, Enum.Material.WoodPlanks)
			for y = -24, 24, 12 do
				part(doors, "Ferrure", leaf * F(0, y, -1.7), V(W / 2, 1.4, 0.4), IRON, Enum.Material.Metal)
			end
			part(doors, "Clous", leaf * F(-side * 7, 0, -1.8), V(1.2, 50, 0.3), IRON, Enum.Material.Metal)
		end
	else
		-- Herse levée (elle tombera à la fin de la retraite).
		local herse = Instance.new("Model")
		herse.Name = "Herse"
		herse.Parent = m
		for i = -9, 9 do
			part(herse, "Barreau", base * F(i * 2.1, 31, 0), V(0.7, 62, 0.7), IRON, Enum.Material.Metal)
		end
		for y = 4, 60, 8 do
			part(herse, "Traverse", base * F(0, y, 0), V(W, 0.7, 0.8), IRON, Enum.Material.Metal)
		end
		herse:PivotTo(herse:GetPivot() * F(0, 54, 0))
		for _, p in herse:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = false
			end
		end
	end
	gates[kind] = m
	return m
end

function Set.getGate(kind: string): Model?
	return gates[kind]
end

-- Fait tomber la herse (porte intérieure). Renvoie la durée.
function Set.dropPortcullis(): number
	local gate = gates.Inner
	local herse = gate and gate:FindFirstChild("Herse")
	if not herse or not herse:IsA("Model") then
		return 0
	end
	local value = Instance.new("CFrameValue")
	local start = herse:GetPivot()
	value.Value = start
	value.Changed:Connect(function(cf: CFrame)
		herse:PivotTo(cf)
	end)
	local tween = TweenService:Create(value, TweenInfo.new(1.6, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out), {
		Value = start * F(0, -54, 0),
	})
	tween:Play()
	tween.Completed:Once(function()
		value:Destroy()
		for _, p in herse:GetDescendants() do
			if p:IsA("BasePart") then
				p.CanCollide = true
			end
		end
	end)
	return 1.6
end

-- Explosion de la porte : les vantaux deviennent des débris projetés.
function Set.blowOuterGate()
	local gate = gates.Outer
	local doors = gate and gate:FindFirstChild("Vantaux")
	if not doors then
		return
	end
	local center = (doors :: Model):GetPivot().Position
	for _, p in doors:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = true
			local away = (p.Position - center) + V(0, 10, 0)
			p.AssemblyLinearVelocity = away.Unit * rng:NextNumber(40, 90)
				+ Set.origin().LookVector * 0
				+ V(-rng:NextNumber(40, 110), rng:NextNumber(20, 60), 0)
			p.AssemblyAngularVelocity = V(rng:NextNumber(-6, 6), rng:NextNumber(-6, 6), rng:NextNumber(-6, 6))
			Debris:AddItem(p, 25)
		end
	end
	Set.explosionFx(origin:PointToObjectSpace(center), 30)
	-- Des éclats de pierre en plus.
	for _ = 1, 26 do
		local chunk = part(
			folder(),
			"Éclat",
			CFrame.new(center + V(rng:NextNumber(-6, 6), rng:NextNumber(5, 60), rng:NextNumber(-15, 15))),
			V(rng:NextNumber(1, 4), rng:NextNumber(1, 4), rng:NextNumber(1, 4)),
			DARK_STONE,
			Enum.Material.Slate
		)
		chunk.Anchored = false
		chunk.AssemblyLinearVelocity = V(-rng:NextNumber(30, 120), rng:NextNumber(10, 70), rng:NextNumber(-40, 40))
		Debris:AddItem(chunk, 20)
	end
end

-- Effet d'explosion (sans dégâts) : boule de feu, fumée, poussière, lumière.
function Set.explosionFx(localPos: Vector3, size: number)
	local at = Set.at(localPos)
	local holder = part(folder(), "Explosion", CFrame.new(at), V(1, 1, 1), Color3.new(1, 1, 1), nil, false)
	holder.Transparency = 1
	holder.CanQuery = false
	local att = Instance.new("Attachment")
	att.Parent = holder
	local fire = Instance.new("ParticleEmitter")
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 190, 90), Color3.fromRGB(200, 60, 20))
	fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.4), NumberSequenceKeypoint.new(1, size) })
	fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	fire.Lifetime = NumberRange.new(0.6, 1.2)
	fire.Speed = NumberRange.new(size, size * 2.2)
	fire.SpreadAngle = Vector2.new(180, 180)
	fire.LightEmission = 1
	fire.Rate = 0
	fire.Parent = att
	fire:Emit(40)
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(90, 84, 78))
	smoke.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.6), NumberSequenceKeypoint.new(1, size * 2.4) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(4, 7)
	smoke.Speed = NumberRange.new(8, 22)
	smoke.SpreadAngle = Vector2.new(180, 60)
	smoke.Rate = 0
	smoke.Parent = att
	smoke:Emit(45)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 160, 80)
	light.Range = size * 3
	light.Brightness = 12
	light.Parent = holder
	TweenService:Create(light, TweenInfo.new(1.2), { Brightness = 0 }):Play()
	Debris:AddItem(holder, 9)
end

-- Plaine devant la porte est (sinon les titans marcheraient dans le vide) + brume épaisse.
function Set.buildPlain()
	local m = Set.model("Plaine de l'Est")
	part(m, "Plaine", Set.cf(V(930, -2, 0)), V(800, 4, 1100), Color3.fromRGB(104, 112, 76), Enum.Material.Grass)
	part(m, "Chemin", Set.cf(V(800, -1.9, 0)), V(600, 4, 46), Color3.fromRGB(128, 110, 84), Enum.Material.Ground)
	-- Brume : de grands émetteurs de fumée pâle, qui cachent les titans jusqu'au dernier moment.
	for z = -360, 360, 120 do
		local holder = part(
			m,
			"Brume",
			Set.cf(V(640 + rng:NextNumber(-40, 40), 20, z)),
			V(40, 40, 120),
			Color3.new(1, 1, 1),
			nil,
			false
		)
		holder.Transparency = 1
		holder.CanQuery = false
		local mist = Instance.new("ParticleEmitter")
		mist.Name = "Brume"
		mist.Texture = "rbxasset://textures/particles/smoke_main.dds"
		mist.Color = ColorSequence.new(Color3.fromRGB(222, 226, 228))
		mist.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 40), NumberSequenceKeypoint.new(1, 90) })
		mist.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.55),
			NumberSequenceKeypoint.new(1, 1),
		})
		mist.Lifetime = NumberRange.new(10, 14)
		mist.Rate = 2
		mist.Speed = NumberRange.new(2, 5)
		mist.SpreadAngle = Vector2.new(40, 40)
		mist.Parent = holder
	end
end

-- Cour de la garnison derrière la porte intérieure (l'ouest du secteur est sinon dans le vide).
function Set.buildGarrison()
	local m = Set.model("Cour de la garnison")
	part(m, "Cour", Set.cf(V(-760, -1.9, 0)), V(520, 4, 700), Color3.fromRGB(150, 142, 128), Enum.Material.Cobblestone)
	part(m, "Remblai", Set.cf(V(-1030, 30, 0)), V(20, 64, 700), DARK_STONE, Enum.Material.Rock)
	-- Tentes de l'infirmerie, chariots, râteliers : un lieu vivant où se réfugier.
	for i = 0, 5 do
		local z = -150 + i * 60
		local tent = Set.cf(V(-640 - (i % 2) * 40, 0, z), math.rad(90))
		part(
			m,
			"Tente",
			tent * CFrame.new(0, 5, 0) * CFrame.Angles(0, 0, math.rad(45)),
			V(10, 10, 16),
			Color3.fromRGB(214, 204, 178),
			Enum.Material.Fabric
		)
		part(m, "Piquet", tent * CFrame.new(0, 6, -8.5), V(0.5, 12, 0.5), DARK_WOOD, Enum.Material.Wood)
	end
	for _, z in { -60, 60 } do
		Set.buildCart(V(-560, 0, z), math.rad(10), false)
	end
	part(m, "Râtelier", Set.cf(V(-540, 3, -110)), V(2, 6, 18), DARK_WOOD, Enum.Material.Wood)
	for i = -3, 3 do
		part(
			m,
			"Lance",
			Set.cf(V(-539, 6, -110 + i * 2.4)) * CFrame.Angles(0, 0, 0.15),
			V(0.3, 9, 0.3),
			IRON,
			Enum.Material.Metal
		)
	end
	-- Escaliers jusqu'au chemin de ronde (pour la scène finale sur le rempart).
	local steps = math.ceil(wallTop / 4)
	local wallBack = if district then -528 else -501
	for i = 1, steps do
		local top = math.min(i * 4, wallTop)
		part(
			m,
			"Marche",
			Set.cf(V(wallBack - 1.5 - (steps - i) * 3, top / 2, -90)),
			V(3, top, 14),
			STONE,
			Enum.Material.Brick
		)
	end
	Set.supply(V(-560, 0, 0))
	return m
end

-- Caisse de ravitaillement (gaz + lames) : utilise le système existant (tag SupplyCrate).
function Set.supply(localPos: Vector3): Part
	local crate = part(
		folder(),
		"Ravitaillement",
		Set.cf(localPos + V(0, 1.6, 0)),
		V(4.6, 3.2, 3.4),
		WOOD,
		Enum.Material.WoodPlanks
	)
	part(
		folder(),
		"Bonbonne",
		Set.cf(localPos + V(0, 3.9, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		V(3.4, 1.3, 1.3),
		IRON,
		Enum.Material.Metal
	).Shape =
		Enum.PartType.Cylinder
	CollectionService:AddTag(crate, "SupplyCrate")
	return crate
end

-- Barricade de caisses et de planches.
function Set.buildBarricade(localPos: Vector3, yaw: number, name: string?): Model
	local m = Set.model(name or "Barricade")
	local base = Set.cf(localPos, yaw)
	for i = -2, 2 do
		local crate = part(
			m,
			"Caisse",
			base * F(i * 5.2, 2.2, rng:NextNumber(-1, 1)) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), 0),
			V(4.4, 4.4, 4.4),
			WOOD,
			Enum.Material.WoodPlanks
		)
		crate.CanCollide = true
	end
	for i = -1, 1 do
		part(
			m,
			"Planche",
			base * F(i * 8, 6.2, 0) * CFrame.Angles(0, 0, rng:NextNumber(-0.4, 0.4)),
			V(10, 1, 1.2),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end
	part(m, "Pieu", base * F(-13, 3, 0) * CFrame.Angles(0, 0, 0.5), V(1, 9, 1), DARK_WOOD, Enum.Material.Wood)
	part(m, "Pieu", base * F(13, 3, 0) * CFrame.Angles(0, 0, -0.5), V(1, 9, 1), DARK_WOOD, Enum.Material.Wood)
	return m
end

-- Projette toutes les pièces d'un modèle (barricade enfoncée, échafaudage qui s'écroule).
function Set.shatter(m: Model, push: Vector3, life: number?)
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.Anchored = false
			p.CanCollide = true
			p.AssemblyLinearVelocity = push
				+ V(rng:NextNumber(-20, 20), rng:NextNumber(10, 40), rng:NextNumber(-20, 20))
			p.AssemblyAngularVelocity = V(rng:NextNumber(-5, 5), rng:NextNumber(-5, 5), rng:NextNumber(-5, 5))
		end
	end
	Debris:AddItem(m, life or 30)
end

-- Charrette renversée (décor, peut servir de cachette).
function Set.buildCart(localPos: Vector3, yaw: number, overturned: boolean): Model
	local m = Set.model("Charrette")
	local base = Set.cf(localPos, yaw)
		* (if overturned then F(0, 2.6, 0) * CFrame.Angles(0, 0, math.rad(84)) else F(0, 3, 0))
	part(m, "Plateau", base, V(6, 0.8, 10), WOOD, Enum.Material.WoodPlanks)
	for _, s in { -1, 1 } do
		part(m, "Ridelle", base * F(s * 2.9, 1.3, 0), V(0.4, 2, 10), DARK_WOOD, Enum.Material.Wood)
		for _, z in { -3, 3 } do
			local wheel = part(
				m,
				"Roue",
				base * F(s * 3.4, -0.9, z) * CFrame.Angles(0, 0, math.rad(90)),
				V(0.6, 4.2, 4.2),
				DARK_WOOD,
				Enum.Material.Wood
			)
			wheel.Shape = Enum.PartType.Cylinder
		end
	end
	for _ = 1, 3 do
		part(
			m,
			"Sac",
			base * F(rng:NextNumber(-2, 2), 1.2, rng:NextNumber(-4, 4)),
			V(1.6, 1.2, 2.2),
			Color3.fromRGB(196, 170, 128),
			Enum.Material.Fabric
		)
	end
	return m
end

-- Incendie (feu + fumée + lumière). Renvoie la part, à détruire pour l'éteindre.
function Set.fire(localPos: Vector3, size: number, parent: Instance?): Part
	local holder =
		part(parent or folder(), "Incendie", Set.cf(localPos), V(size, 1, size), Color3.new(0, 0, 0), nil, false)
	holder.Transparency = 1
	holder.CanQuery = false
	local fire = Instance.new("Fire")
	fire.Size = size
	fire.Heat = size * 0.8
	fire.Color = Color3.fromRGB(255, 120, 40)
	fire.SecondaryColor = Color3.fromRGB(255, 200, 80)
	fire.Parent = holder
	local smoke = Instance.new("Smoke")
	smoke.Size = size * 1.6
	smoke.RiseVelocity = size * 0.8
	smoke.Opacity = 0.35
	smoke.Color = Color3.fromRGB(55, 50, 48)
	smoke.Parent = holder
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 140, 60)
	light.Range = size * 3
	light.Brightness = 2.5
	light.Shadows = false
	light.Parent = holder
	return holder
end

-- Grande colonne de fumée visible de loin (quartier en flammes).
function Set.smokeColumn(localPos: Vector3)
	local holder = part(folder(), "Colonne de fumée", Set.cf(localPos), V(4, 4, 4), Color3.new(0, 0, 0), nil, false)
	holder.Transparency = 1
	holder.CanQuery = false
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(70, 64, 60), Color3.fromRGB(120, 114, 110))
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 14), NumberSequenceKeypoint.new(1, 60) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(12, 16)
	smoke.Rate = 3
	smoke.Speed = NumberRange.new(14, 20)
	smoke.SpreadAngle = Vector2.new(10, 10)
	smoke.Acceleration = V(-2, 1, 0)
	smoke.Parent = holder
	Set.fire(localPos, 14)
end

-- Échafaudage de bois qui s'écroulera sur le passage pendant la retraite.
function Set.buildScaffold(localPos: Vector3, yaw: number): Model
	local m = Set.model("Échafaudage")
	local base = Set.cf(localPos, yaw)
	for _, x in { -5, 5 } do
		for _, z in { -3, 3 } do
			part(m, "Montant", base * F(x, 18, z), V(1, 36, 1), DARK_WOOD, Enum.Material.Wood)
		end
	end
	for y = 6, 36, 10 do
		part(m, "Plancher", base * F(0, y, 0), V(12, 0.6, 7), WOOD, Enum.Material.WoodPlanks)
		part(
			m,
			"Croisillon",
			base * F(0, y - 5, 3.2) * CFrame.Angles(0, 0, 0.7),
			V(14, 0.5, 0.5),
			DARK_WOOD,
			Enum.Material.Wood
		)
	end
	part(m, "Toile", base * F(0, 22, -3.6), V(12, 26, 0.2), Color3.fromRGB(190, 176, 150), Enum.Material.Fabric, false)
	return m
end

-- Maison en feu où restent les derniers survivants (choix risqué pendant la retraite).
function Set.buildBurningHouse(localPos: Vector3, yaw: number): Model
	local m = Set.model("Maison en feu")
	local base = Set.cf(localPos, yaw)
	part(m, "Mur", base * F(0, 8, 8), V(18, 16, 1.2), Color3.fromRGB(200, 186, 160), Enum.Material.Plaster)
	part(m, "Mur", base * F(-9, 8, 0), V(1.2, 16, 16), Color3.fromRGB(200, 186, 160), Enum.Material.Plaster)
	part(m, "Mur", base * F(9, 8, 0), V(1.2, 16, 16), Color3.fromRGB(200, 186, 160), Enum.Material.Plaster)
	part(m, "Poutre", base * F(0, 16, 0), V(19, 1.2, 1.2), DARK_WOOD, Enum.Material.Wood)
	part(
		m,
		"Toit",
		base * F(0, 18, 3) * CFrame.Angles(math.rad(20), 0, 0),
		V(20, 1, 12),
		Color3.fromRGB(110, 60, 45),
		Enum.Material.Slate
	)
	part(m, "Gravats", base * F(3, 1, -4) * CFrame.Angles(0.3, 0.4, 0.2), V(6, 2, 4), DARK_STONE, Enum.Material.Slate)
	Set.fire((origin:Inverse() * base * F(-4, 2, 3)).Position, 9, m)
	Set.fire((origin:Inverse() * base * F(5, 15, 5)).Position, 7, m)
	return m
end

-- Convoi d'évacuation : deux charrettes bâchées et des chevaux. Le Humanoid porte sa « vie ».
function Set.buildConvoy(localPos: Vector3, maxHealth: number): Model
	local m = Set.model("Convoi d'évacuation")
	local base = Set.cf(localPos, math.pi / 2) -- l'avant (-Z) regarde l'ouest (-X)
	local body = part(m, "Corps", base * F(0, 3, 0), V(6, 6, 30), WOOD, nil, false)
	body.Transparency = 1
	m.PrimaryPart = body
	for i, z in { -8, 9 } do
		local wagon = base * F(0, 0, z)
		part(m, "Plateau", wagon * F(0, 3.4, 0), V(6.5, 0.8, 11), WOOD, Enum.Material.WoodPlanks)
		part(m, "Bâche", wagon * F(0, 7.2, 0), V(6.8, 6.4, 10.5), Color3.fromRGB(214, 200, 168), Enum.Material.Fabric)
		part(m, "Arceau", wagon * F(0, 10.5, -4), V(7, 0.4, 0.4), DARK_WOOD, Enum.Material.Wood)
		part(m, "Arceau", wagon * F(0, 10.5, 4), V(7, 0.4, 0.4), DARK_WOOD, Enum.Material.Wood)
		for _, s in { -1, 1 } do
			for _, wz in { -3.5, 3.5 } do
				local wheel = part(
					m,
					"Roue",
					wagon * F(s * 3.6, 2.1, wz) * CFrame.Angles(0, 0, math.rad(90)),
					V(0.6, 4.2, 4.2),
					DARK_WOOD,
					Enum.Material.Wood
				)
				wheel.Shape = Enum.PartType.Cylinder
			end
		end
		if i == 1 then
			-- Deux chevaux devant la première charrette.
			for _, s in { -1.6, 1.6 } do
				local horse = wagon * F(s, 0, -10)
				local coat = if s < 0 then Color3.fromRGB(92, 60, 38) else Color3.fromRGB(60, 44, 34)
				part(m, "Cheval", horse * F(0, 5.2, 0), V(2.2, 2.6, 6), coat, Enum.Material.SmoothPlastic)
				part(m, "Encolure", horse * F(0, 7, -3.2) * CFrame.Angles(math.rad(-35), 0, 0), V(1.4, 3.4, 1.6), coat)
				part(m, "Tête", horse * F(0, 8.6, -4.6) * CFrame.Angles(math.rad(25), 0, 0), V(1.3, 1.3, 2.6), coat)
				part(
					m,
					"Crinière",
					horse * F(0, 7.8, -2.9) * CFrame.Angles(math.rad(-35), 0, 0),
					V(0.4, 3, 1.4),
					Color3.fromRGB(30, 24, 20)
				)
				for _, lx in { -0.7, 0.7 } do
					for _, lz in { -2.2, 2.2 } do
						part(m, "Patte", horse * F(lx, 2, lz), V(0.6, 4, 0.6), coat)
					end
				end
			end
		end
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.EvaluateStateMachine = false
	humanoid.Parent = m
	for _, p in m:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = false
		end
	end
	return m
end

-- Marqueur d'objectif (anneau lumineux + repère visible de loin). Le nom « Repère » est lu
-- par la boussole d'expédition existante (ExpeditionFX).
function Set.marker(localPos: Vector3, caption: string, color: Color3?): Model
	local markers = folder():FindFirstChild("ObjectifsExpedition")
	if not markers then
		local created = Instance.new("Model")
		created.Name = "ObjectifsExpedition"
		created.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		created.Parent = Workspace
		markers = created
	end
	local tint = color or GOLD
	local m = Instance.new("Model")
	m.Name = "Marqueur"
	m.Parent = markers
	local ring = part(
		m,
		"Anneau",
		Set.cf(localPos + V(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		V(0.3, 16, 16),
		tint,
		Enum.Material.Neon,
		false
	)
	ring.Shape = Enum.PartType.Cylinder
	ring.Transparency = 0.45
	ring.CanQuery = false
	local beam = part(m, "Colonne", Set.cf(localPos + V(0, 40, 0)), V(0.6, 80, 0.6), tint, Enum.Material.Neon, false)
	beam.Transparency = 0.6
	beam.CanQuery = false
	local gui = Instance.new("BillboardGui")
	gui.Name = "Repère"
	gui.Size = UDim2.fromOffset(170, 26)
	gui.StudsOffsetWorldSpace = V(0, 12, 0)
	gui.MaxDistance = 2000
	gui.AlwaysOnTop = true
	gui.Parent = ring
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.fromRGB(26, 35, 32)
	label.BackgroundTransparency = 0.2
	label.TextColor3 = tint
	label.TextSize = 14
	label.Font = Enum.Font.GothamBold
	label.Text = caption
	label.Parent = gui
	TweenService:Create(ring, TweenInfo.new(1.2, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Transparency = 0.8,
	}):Play()
	return m
end

-- Préparation / nettoyage --------------------------------------------------------------

function Set.setup(): boolean
	local maps = Workspace:FindFirstChild("TrostOperations")
	local s = maps and maps:FindFirstChild("Rempart")
	local floor = s and s:FindFirstChild("Sol")
	if not s or not floor or not floor:IsA("BasePart") then
		warn("[Mission01] secteur Rempart introuvable (Workspace.TrostOperations.Rempart.Sol)")
		return false
	end
	sector = s
	origin = CFrame.new(floor.Position + V(0, floor.Size.Y / 2, 0))
	folder()
	return true
end

-- Remplace, le temps de la mission, le quartier du Rempart par le district de Hautepierre.
-- Les décors d'origine sont rangés dans ServerStorage et remis en place par cleanup() ;
-- les repères des autres missions (MissionStart, TitanSpawns, Postes) restent où ils sont.
local KEEP = { Sol = true, MissionStart = true, TitanSpawns = true, Postes = true }
function Set.useDistrict(height: number): boolean
	local s = sector
	if not s or district then
		return district ~= nil
	end
	local started = os.clock()
	local ok, result = pcall(District.build, origin)
	if not ok then
		warn(`[Mission01] district de Hautepierre : {result}`)
		return false
	end
	local store = ServerStorage:FindFirstChild("Mission01_QuartierRangé")
	if not store then
		store = Instance.new("Folder")
		store.Name = "Mission01_QuartierRangé"
		store.Parent = ServerStorage
	end
	for _, child in s:GetChildren() do
		if not KEEP[child.Name] then
			table.insert(stored, { inst = child, parent = s })
			child.Parent = store
		end
	end
	local floor = s:FindFirstChild("Sol")
	if floor and floor:IsA("BasePart") then
		hidePart(floor)
	end
	result.Parent = s
	district = result
	wallTop = height
	print(
		`[Mission01] district de Hautepierre : {result:GetAttribute("Parts")} pièces en {math.round(
			(os.clock() - started) * 10
		) / 10} s`
	)
	return true
end

function Set.hasDistrict(): boolean
	return district ~= nil
end

function Set.cleanup()
	local d = district
	if d then
		d:Destroy()
		district = nil
	end
	for _, entry in stored do
		if entry.parent.Parent then
			entry.inst.Parent = entry.parent
		end
	end
	table.clear(stored)
	wallTop = 85
	for _, entry in hidden do
		local p = entry.part
		if p.Parent then
			p.Transparency = entry.transparency
			p.CanCollide = entry.collide
			p.CanQuery = entry.query
		end
	end
	table.clear(hidden)
	table.clear(hiddenSet)
	table.clear(gates)
	local f = root
	if f then
		f:Destroy()
		root = nil
	end
	local markers = Workspace:FindFirstChild("ObjectifsExpedition")
	if markers then
		markers:Destroy()
	end
	for _, tagged in CollectionService:GetTagged("Mission01") do
		tagged:Destroy()
	end
end

return Set
