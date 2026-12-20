--!strict
-- T008 : carte test générée par code (rue + bâtiments pour s'accrocher).
-- Si une carte "TestMap" existe déjà dans Workspace (faite dans Studio), on la garde.

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage.Shared.Modules.Tags)

local MAP_NAME = "TestMap"
local BLOCK_SIZE = 70 -- un pâté de maisons + sa rue
local STREET_WIDTH = 26
local GRID_RADIUS = 4 -- de -4 à 4 : 9 x 9 pâtés
local PLAZA_RADIUS = 1 -- les pâtés centraux restent vides (place de départ)
local SEED = 1845

local MapService = {}

local MISSION_START_NAME = "MissionStart"

local titanSpawns: { Vector3 } = {}
local missionStart = CFrame.new(0, 3, 0)

local function makePart(props: { [string]: any }, parent: Instance): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(part :: any)[key] = value
	end
	part.Parent = parent
	return part
end

local function buildSupplyCrate(position: Vector3, parent: Instance)
	local crate = makePart({
		Name = "SupplyCrate",
		Size = Vector3.new(6, 4, 6),
		Position = position + Vector3.new(0, 2, 0),
		Color = Color3.fromRGB(70, 140, 70),
		Material = Enum.Material.WoodPlanks,
	}, parent)
	CollectionService:AddTag(crate, Tags.SUPPLY)
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 255, 120)
	light.Range = 14
	light.Parent = crate
end

local function build(): Folder
	local rng = Random.new(SEED)
	local map = Instance.new("Folder")
	map.Name = MAP_NAME

	local extent = (GRID_RADIUS * 2 + 1) * BLOCK_SIZE
	makePart({
		Name = "Ground",
		Size = Vector3.new(extent + 400, 2, extent + 400),
		Position = Vector3.new(0, -1, 0),
		Color = Color3.fromRGB(96, 110, 78),
		Material = Enum.Material.Grass,
	}, map)

	local buildings = Instance.new("Folder")
	buildings.Name = "Buildings"
	buildings.Parent = map

	local houseSize = BLOCK_SIZE - STREET_WIDTH
	for gx = -GRID_RADIUS, GRID_RADIUS do
		for gz = -GRID_RADIUS, GRID_RADIUS do
			local center = Vector3.new(gx * BLOCK_SIZE, 0, gz * BLOCK_SIZE)
			local inPlaza = math.abs(gx) <= PLAZA_RADIUS and math.abs(gz) <= PLAZA_RADIUS
			if not inPlaza then
				makePart({
					Name = "Pavement",
					Size = Vector3.new(houseSize + 4, 0.4, houseSize + 4),
					Position = center + Vector3.new(0, 0.2, 0),
					Color = Color3.fromRGB(150, 145, 135),
					Material = Enum.Material.Cobblestone,
				}, buildings)
				-- 1 à 4 bâtiments par pâté, de hauteurs variées.
				local split = rng:NextInteger(1, 2)
				local cell = houseSize / split
				for sx = 1, split do
					for sz = 1, split do
						local height = rng:NextInteger(30, 85)
						local offset =
							Vector3.new((sx - 0.5) * cell - houseSize / 2, 0, (sz - 0.5) * cell - houseSize / 2)
						local shade = rng:NextInteger(150, 215)
						makePart({
							Name = "Building",
							Size = Vector3.new(cell - 3, height, cell - 3),
							Position = center + offset + Vector3.new(0, height / 2, 0),
							Color = Color3.fromRGB(shade, shade - 20, shade - 45),
							Material = Enum.Material.Brick,
						}, buildings)
						makePart({
							Name = "Roof",
							Size = Vector3.new(cell - 1, 2, cell - 1),
							Position = center + offset + Vector3.new(0, height + 1, 0),
							Color = Color3.fromRGB(120, 60, 45),
							Material = Enum.Material.Slate,
						}, buildings)
					end
				end
			end
		end
	end

	-- T028 : on n'apparaît plus ici mais au QG. Cette dalle marque l'arrivée des expéditions.
	makePart({
		Name = MISSION_START_NAME,
		Size = Vector3.new(16, 1, 16),
		CFrame = CFrame.lookAt(Vector3.new(0, 0.5, 0), Vector3.new(0, 0.5, -1)),
		Color = Color3.fromRGB(201, 165, 96),
		Material = Enum.Material.Slate,
	}, map)

	local supplies = Instance.new("Folder")
	supplies.Name = "Supplies"
	supplies.Parent = map
	local plazaEdge = BLOCK_SIZE * PLAZA_RADIUS
	for _, corner in { Vector3.new(1, 0, 1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(-1, 0, -1) } do
		buildSupplyCrate(corner * plazaEdge * 0.8, supplies)
	end

	-- Points d'apparition des titans : juste à l'extérieur de la ville.
	local ring = (GRID_RADIUS + 1) * BLOCK_SIZE
	for i = 0, 7 do
		local angle = i * math.pi / 4
		table.insert(titanSpawns, Vector3.new(math.cos(angle) * ring, 0, math.sin(angle) * ring))
	end

	map.Parent = Workspace
	return map
end

function MapService.Init(_self: any)
	local existing = Workspace:FindFirstChild(MAP_NAME)
	if existing then
		-- Carte faite à la main : les apparitions de titans sont des parts dans TitanSpawns.
		local spawnsFolder = existing:FindFirstChild("TitanSpawns")
		if spawnsFolder then
			for _, child in spawnsFolder:GetChildren() do
				if child:IsA("BasePart") then
					table.insert(titanSpawns, child.Position)
				end
			end
		end
	end
	local map = existing or build()
	-- On apparaît au QG : les SpawnLocation de la carte de mission sont désactivées.
	for _, descendant in map:GetDescendants() do
		if descendant:IsA("SpawnLocation") then
			descendant.Enabled = false
		end
	end
	local startPart = map:FindFirstChild(MISSION_START_NAME, true) or map:FindFirstChildWhichIsA("SpawnLocation", true)
	if startPart and startPart:IsA("BasePart") then
		missionStart = startPart.CFrame * CFrame.new(0, startPart.Size.Y / 2 + 3, 0)
	end
	if #titanSpawns == 0 then
		table.insert(titanSpawns, Vector3.new(200, 0, 200))
	end
end

-- Point d'arrivée des joueurs en mission (au-dessus de la dalle MissionStart).
function MapService.getMissionStart(): CFrame
	return missionStart
end

function MapService.getTitanSpawns(): { Vector3 }
	return titanSpawns
end

return MapService
