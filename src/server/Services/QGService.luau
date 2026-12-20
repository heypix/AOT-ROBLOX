--!strict
-- T028 : le quartier général (QG), construit par code. On y apparaît, on y choisit sa mission.
-- La salle des missions contient le tableau (MissionBoard), ses notes et une zone au sol avec
-- l'invite [F]. Si un modèle « QG » fait à la main existe dans Workspace (avec MissionBoard et
-- MissionZone), on le garde.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local MissionData = require(ReplicatedStorage.Shared.Modules.MissionData)
local Tags = require(ReplicatedStorage.Shared.Modules.Tags)

local STONE = Color3.fromRGB(176, 166, 146)
local DARK_STONE = Color3.fromRGB(120, 113, 102)
local WOOD = Color3.fromRGB(112, 80, 54)
local DARK_WOOD = Color3.fromRGB(66, 45, 30)
local ROOF = Color3.fromRGB(118, 58, 46)
local BRASS = Color3.fromRGB(201, 165, 96)
local PARCHMENT = Color3.fromRGB(236, 222, 188)
local INK = Color3.fromRGB(45, 32, 22)
local FONT = Font.new("rbxasset://fonts/families/Merriweather.json", Enum.FontWeight.Bold)

local QGService = {}

local spawnCFrame = CFrame.new(Config.QG_ORIGIN + Vector3.new(0, 4, 0))
local zonePart: BasePart? = nil

local function makePart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	parent: Instance
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeSign(part: BasePart, text: string, textColor: Color3, background: Color3?)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.4
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = if background then 0 else 1
	label.BackgroundColor3 = background or Color3.new()
	label.FontFace = FONT
	label.TextScaled = true
	label.TextColor3 = textColor
	label.Text = text
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.12, 0)
	padding.PaddingLeft = UDim.new(0.04, 0)
	padding.PaddingRight = UDim.new(0.04, 0)
	padding.Parent = label
	label.Parent = gui
	gui.Parent = part
end

local function makeTorch(position: Vector3, parent: Instance)
	local torch =
		makePart("Torch", Vector3.new(0.8, 2.4, 0.8), CFrame.new(position), DARK_WOOD, Enum.Material.Wood, parent)
	local flame = makePart(
		"Flame",
		Vector3.new(0.9, 0.9, 0.9),
		CFrame.new(position + Vector3.new(0, 1.6, 0)),
		Color3.fromRGB(255, 160, 60),
		Enum.Material.Neon,
		torch
	)
	flame.CanCollide = false
	local fire = Instance.new("Fire")
	fire.Size = 2.5
	fire.Heat = 6
	fire.Parent = flame
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 170, 90)
	light.Range = 24
	light.Brightness = 1.6
	light.Shadows = true
	light.Parent = flame
end

-- Bâtiment simple : murs pleins + toit, pour décorer et s'accrocher au grappin.
local function makeBuilding(name: string, center: Vector3, size: Vector3, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	makePart("Body", size, CFrame.new(center + Vector3.new(0, size.Y / 2, 0)), STONE, Enum.Material.Brick, folder)
	makePart(
		"Roof",
		Vector3.new(size.X + 4, 2, size.Z + 4),
		CFrame.new(center + Vector3.new(0, size.Y + 1, 0)),
		ROOF,
		Enum.Material.Slate,
		folder
	)
	makePart(
		"Beam",
		Vector3.new(size.X + 1, 1.5, size.Z + 1),
		CFrame.new(center + Vector3.new(0, size.Y * 0.55, 0)),
		DARK_WOOD,
		Enum.Material.Wood,
		folder
	)
end

local function buildMissionNotes(board: BasePart, parent: Instance)
	local notes = Instance.new("Folder")
	notes.Name = Tags.MISSION_NOTES
	notes.Parent = parent
	local rng = Random.new(28)
	local columns = 3
	for index, mission in MissionData.MISSIONS do
		local column = (index - 1) % columns
		local row = (index - 1) // columns
		local x = (column - 1) * 8.6
		local y = 2.8 - row * 6
		local tilt = math.rad(rng:NextNumber(-4, 4))
		local cframe = board.CFrame * CFrame.new(x, y, -(board.Size.Z / 2 + 0.08)) * CFrame.Angles(0, 0, tilt)
		local note =
			makePart(`Note_{mission.id}`, Vector3.new(7, 4.8, 0.12), cframe, PARCHMENT, Enum.Material.Fabric, notes)
		note.CanCollide = false
		note:SetAttribute(Tags.ATTR_MISSION_ID, mission.id)

		local info = MissionData.DIFFICULTIES[mission.difficulty]
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.LightInfluence = 0.6
		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromScale(0.06, 0.16)
		title.Size = UDim2.fromScale(0.88, 0.46)
		title.FontFace = FONT
		title.TextScaled = true
		title.TextWrapped = true
		title.TextColor3 = INK
		title.Text = mission.name
		title.Parent = gui
		local badge = Instance.new("TextLabel")
		badge.BackgroundColor3 = info.color
		badge.BorderSizePixel = 0
		badge.Position = UDim2.fromScale(0.2, 0.68)
		badge.Size = UDim2.fromScale(0.6, 0.18)
		badge.FontFace = FONT
		badge.TextScaled = true
		badge.TextColor3 = Color3.new(1, 1, 1)
		badge.Text = `{info.label} · {mission.titanCount} titans`
		badge.Parent = gui
		gui.Parent = note

		-- Punaise
		local pin = makePart(
			"Pin",
			Vector3.new(0.5, 0.5, 0.5),
			cframe * CFrame.new(0, 2.1, -0.2),
			Color3.fromRGB(170, 40, 35),
			Enum.Material.SmoothPlastic,
			note
		)
		pin.Shape = Enum.PartType.Ball
		pin.CanCollide = false
	end
end

local function buildMissionHall(origin: Vector3, parent: Instance): (BasePart, BasePart)
	local hall = Instance.new("Folder")
	hall.Name = "MissionHall"
	hall.Parent = parent

	local center = origin + Vector3.new(0, 0, -95) -- salle au nord de la cour
	local width, depth, height = 80, 46, 32
	makePart(
		"Floor",
		Vector3.new(width, 1.2, depth),
		CFrame.new(center + Vector3.new(0, 0.6, 0)),
		WOOD,
		Enum.Material.WoodPlanks,
		hall
	)
	makePart(
		"BackWall",
		Vector3.new(width, height, 3),
		CFrame.new(center + Vector3.new(0, height / 2, -depth / 2 - 1.5)),
		STONE,
		Enum.Material.Brick,
		hall
	)
	for _, side in { -1, 1 } do
		makePart(
			"SideWall",
			Vector3.new(3, height, depth),
			CFrame.new(center + Vector3.new(side * (width / 2 + 1.5), height / 2, 0)),
			STONE,
			Enum.Material.Brick,
			hall
		)
	end
	makePart(
		"Roof",
		Vector3.new(width + 8, 2, depth + 10),
		CFrame.new(center + Vector3.new(0, height + 1, 1)),
		ROOF,
		Enum.Material.Slate,
		hall
	)
	local frontZ = depth / 2
	makePart(
		"FrontBeam",
		Vector3.new(width + 6, 4, 4),
		CFrame.new(center + Vector3.new(0, height - 2, frontZ)),
		DARK_WOOD,
		Enum.Material.Wood,
		hall
	)
	for _, x in { -38, -19, 19, 38 } do
		makePart(
			"Pillar",
			Vector3.new(3, height - 4, 3),
			CFrame.new(center + Vector3.new(x, (height - 4) / 2, frontZ)),
			DARK_WOOD,
			Enum.Material.Wood,
			hall
		)
		makeTorch(center + Vector3.new(x, 12, frontZ - 2.2), hall)
	end

	-- Enseigne au-dessus de l'entrée
	local signCenter = center + Vector3.new(0, height - 7, frontZ + 2.3)
	local sign = makePart(
		"Sign",
		Vector3.new(34, 5, 0.6),
		CFrame.lookAt(signCenter, signCenter + Vector3.zAxis),
		DARK_WOOD,
		Enum.Material.Wood,
		hall
	)
	makeSign(sign, "SALLE DES MISSIONS", BRASS)

	-- Tableau des missions contre le mur du fond, face à la salle (+Z)
	local boardCenter = center + Vector3.new(0, 11, -depth / 2 + 0.5)
	local board = makePart(
		Tags.MISSION_BOARD,
		Vector3.new(28, 14, 0.8),
		CFrame.lookAt(boardCenter, boardCenter + Vector3.zAxis),
		DARK_WOOD,
		Enum.Material.WoodPlanks,
		parent
	)
	local frameThickness = 0.9
	for _, edge in
		{
			{ Vector3.new(0, 7 + frameThickness / 2, 0), Vector3.new(28 + frameThickness * 2, frameThickness, 1.2) },
			{ Vector3.new(0, -7 - frameThickness / 2, 0), Vector3.new(28 + frameThickness * 2, frameThickness, 1.2) },
			{ Vector3.new(14 + frameThickness / 2, 0, 0), Vector3.new(frameThickness, 14, 1.2) },
			{ Vector3.new(-14 - frameThickness / 2, 0, 0), Vector3.new(frameThickness, 14, 1.2) },
		}
	do
		makePart("BoardFrame", edge[2], board.CFrame * CFrame.new(edge[1]), BRASS, Enum.Material.Metal, hall)
	end
	local plaque = makePart(
		"BoardTitle",
		Vector3.new(14, 2.4, 0.4),
		board.CFrame * CFrame.new(0, 9, -0.4),
		DARK_WOOD,
		Enum.Material.Wood,
		hall
	)
	makeSign(plaque, "MISSIONS DISPONIBLES", BRASS)
	makeTorch(boardCenter + Vector3.new(-17.5, -2, 1.6), hall)
	makeTorch(boardCenter + Vector3.new(17.5, -2, 1.6), hall)
	buildMissionNotes(board, parent)

	-- Tables de briefing
	for _, x in { -24, 24 } do
		makePart(
			"Table",
			Vector3.new(6, 3.6, 16),
			CFrame.new(center + Vector3.new(x, 3, 4)),
			WOOD,
			Enum.Material.Wood,
			hall
		)
	end

	-- Zone au sol devant le tableau : l'invite [F] s'y trouve.
	local zoneCenter = center + Vector3.new(0, 1.3, -depth / 2 + 10)
	local zone = makePart(
		Tags.MISSION_ZONE,
		Vector3.new(0.2, 16, 16),
		CFrame.new(zoneCenter) * CFrame.Angles(0, 0, math.rad(90)),
		BRASS,
		Enum.Material.Neon,
		parent
	)
	zone.Shape = Enum.PartType.Cylinder
	zone.Transparency = 0.7
	zone.CanCollide = false
	zone.CanQuery = false
	zone.CanTouch = false
	return board, zone
end

local function build(origin: Vector3): Model
	local qg = Instance.new("Model")
	qg.Name = Tags.QG_NAME

	local size = 340
	makePart(
		"Ground",
		Vector3.new(size, 2, size),
		CFrame.new(origin + Vector3.new(0, -1, 0)),
		Color3.fromRGB(128, 122, 110),
		Enum.Material.Cobblestone,
		qg
	)
	makePart(
		"Path",
		Vector3.new(18, 0.2, 170),
		CFrame.new(origin + Vector3.new(0, 0.1, 5)),
		Color3.fromRGB(168, 146, 110),
		Enum.Material.Ground,
		qg
	)
	-- Remparts autour du QG (on peut s'y accrocher)
	local wallHeight, wallThickness = 50, 8
	local half = size / 2
	for _, wall in
		{
			{ Vector3.new(0, 0, -half), Vector3.new(size, wallHeight, wallThickness) },
			{ Vector3.new(0, 0, half), Vector3.new(size, wallHeight, wallThickness) },
			{ Vector3.new(-half, 0, 0), Vector3.new(wallThickness, wallHeight, size) },
			{ Vector3.new(half, 0, 0), Vector3.new(wallThickness, wallHeight, size) },
		}
	do
		makePart(
			"Rampart",
			wall[2],
			CFrame.new(origin + wall[1] + Vector3.new(0, wallHeight / 2, 0)),
			DARK_STONE,
			Enum.Material.Slate,
			qg
		)
	end

	makeBuilding("Barracks", origin + Vector3.new(-110, 0, 10), Vector3.new(50, 34, 80), qg)
	makeBuilding("Armory", origin + Vector3.new(110, 0, -10), Vector3.new(50, 40, 60), qg)
	makeBuilding("Watchtower", origin + Vector3.new(125, 0, 125), Vector3.new(16, 80, 16), qg)
	makeBuilding("Stables", origin + Vector3.new(-115, 0, 125), Vector3.new(40, 22, 40), qg)

	-- Caisse de ravitaillement dans la cour (gaz et lames pour s'entraîner)
	local crate = makePart(
		"SupplyCrate",
		Vector3.new(6, 4, 6),
		CFrame.new(origin + Vector3.new(30, 2, 70)),
		Color3.fromRGB(70, 140, 70),
		Enum.Material.WoodPlanks,
		qg
	)
	CollectionService:AddTag(crate, Tags.SUPPLY)

	buildMissionHall(origin, qg)

	local spawnPosition = origin + Vector3.new(0, 0.5, 120)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "QGSpawn"
	spawn.Anchored = true
	spawn.Size = Vector3.new(14, 1, 14)
	spawn.CFrame = CFrame.lookAt(spawnPosition, spawnPosition - Vector3.zAxis) -- face à la salle des missions
	spawn.Color = BRASS
	spawn.Material = Enum.Material.Slate
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Parent = qg

	qg.Parent = Workspace
	return qg
end

-- API -------------------------------------------------------------------------------

function QGService.getSpawnCFrame(): CFrame
	return spawnCFrame
end

-- Le joueur est-il assez près du tableau pour lancer ou rejoindre une mission ?
function QGService.isNearBoard(position: Vector3): boolean
	local zone = zonePart
	if not zone then
		return false
	end
	return (position - zone.Position).Magnitude <= Config.MISSION_BOARD_RANGE
end

function QGService.Init(_self: any)
	local home = Workspace:FindFirstChild("QG_Trost")
	local desk = home and home:FindFirstChild("Expeditions")
	local marker = desk and desk:FindFirstChild(Tags.MISSION_ZONE)
	local arrival = Workspace:FindFirstChild("SpawnLocation")
	if marker and marker:IsA("BasePart") and arrival and arrival:IsA("SpawnLocation") then
		zonePart = marker
		local pos = arrival.Position + Vector3.new(0, arrival.Size.Y / 2 + 3, 0)
		spawnCFrame = CFrame.lookAt(pos, Vector3.new(marker.Position.X, pos.Y, marker.Position.Z))
		return
	end
	local qg = Workspace:FindFirstChild(Tags.QG_NAME)
	if not (qg and qg:FindFirstChild(Tags.MISSION_BOARD) and qg:FindFirstChild(Tags.MISSION_ZONE)) then
		if qg then
			warn("[QGService] le QG de Workspace n'a pas de MissionBoard / MissionZone : on en construit un.")
			qg:Destroy()
		end
		qg = build(Config.QG_ORIGIN)
	end
	assert(qg, "QG introuvable")

	local zone = qg:FindFirstChild(Tags.MISSION_ZONE) :: BasePart
	zonePart = zone
	if not zone:FindFirstChildWhichIsA("ProximityPrompt", true) then
		local attachment = Instance.new("Attachment")
		attachment.Name = "PromptAttachment"
		-- Remonte l'invite à hauteur des yeux, quelle que soit l'orientation de la zone.
		attachment.Position = zone.CFrame:VectorToObjectSpace(Vector3.new(0, 4, 0))
		attachment.Parent = zone
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "MissionPrompt"
		prompt.ActionText = "Voir les missions"
		prompt.ObjectText = "Tableau des missions"
		prompt.KeyboardKeyCode = Config.MISSION_PROMPT_KEY
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 12
		prompt.RequiresLineOfSight = false
		prompt.Parent = attachment
	end

	local spawn = qg:FindFirstChildWhichIsA("SpawnLocation", true)
	if spawn then
		spawnCFrame = spawn.CFrame * CFrame.new(0, spawn.Size.Y / 2 + 3, 0)
	end
end

return QGService
