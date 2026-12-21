--!strict
-- Mission 01 : modèles 3D du district de Hautepierre (faits dans Blender, tools/decor/build_decor.py).
--
-- Rojo ne transporte pas les meshes : Merlin importe les FBX dans Studio (3D Importer) et range les
-- modèles importés dans ServerStorage/DecorHautepierre (un Model par FBX, nom du fichier sans « .fbx »).
-- Ce module clone ces MeshParts, les pose et les étire d'après Mission01DecorManifest (centre et taille
-- de chaque objet en studs) : l'échelle choisie à l'import n'a donc pas d'importance, ni la position
-- des modèles dans le dossier. S'il manque le dossier ou un modèle (ou s'il vient d'une ancienne
-- version, sans « Repere_V2 »), Decor.place renvoie nil et la carte garde ses blocs.

local ServerStorage = game:GetService("ServerStorage")

local Manifest = require(script.Parent.Mission01DecorManifest)

local Decor = {}

local FOLDER = "DecorHautepierre"
-- Repère de l'avant ; son nom porte la version des modèles (un ancien import est ignoré).
local MARKER = "Repere_V2"

export type Options = {
	colors: { [string]: Color3 }?, -- couleur par rôle (Enduit, Toit, Bois…)
	skip: { [string]: boolean }?, -- groupes à ne pas poser (Cheminee, Lucarne)
	collide: boolean?, -- false : purement visuel (les blocs invisibles gardent les collisions)
}

type Role = { material: Enum.Material, color: Color3, collide: boolean, transparency: number? }

local C = Color3.fromRGB
local ROLES: { [string]: Role } = {
	Enduit = { material = Enum.Material.Plaster, color = C(236, 224, 198), collide = true },
	EnduitBas = { material = Enum.Material.Plaster, color = C(205, 192, 168), collide = true },
	Pierre = { material = Enum.Material.Limestone, color = C(214, 206, 188), collide = true },
	PierreSombre = { material = Enum.Material.Cobblestone, color = C(150, 144, 132), collide = true },
	Brique = { material = Enum.Material.Brick, color = C(128, 86, 66), collide = true },
	Bois = { material = Enum.Material.Wood, color = C(74, 52, 38), collide = false },
	Porte = { material = Enum.Material.WoodPlanks, color = C(96, 62, 40), collide = false },
	Volet = { material = Enum.Material.WoodPlanks, color = C(62, 96, 84), collide = false },
	Vitre = { material = Enum.Material.Glass, color = C(42, 52, 62), collide = false },
	Toit = { material = Enum.Material.ClayRoofTiles, color = C(168, 78, 50), collide = true },
	Faitage = { material = Enum.Material.ClayRoofTiles, color = C(120, 56, 38), collide = false },
	Toile = { material = Enum.Material.Fabric, color = C(196, 72, 58), collide = false },
	Toile2 = { material = Enum.Material.Fabric, color = C(232, 218, 186), collide = false },
	Fruits = { material = Enum.Material.SmoothPlastic, color = C(222, 128, 48), collide = false },
	Fleurs = { material = Enum.Material.SmoothPlastic, color = C(196, 70, 84), collide = false },
	Lumiere = { material = Enum.Material.Neon, color = C(255, 190, 110), collide = false },
	Caisse = { material = Enum.Material.WoodPlanks, color = C(156, 116, 74), collide = false },
	Foin = { material = Enum.Material.Grass, color = C(214, 186, 96), collide = false },
	Muraille = { material = Enum.Material.Limestone, color = C(206, 200, 186), collide = true },
	MurSombre = { material = Enum.Material.Limestone, color = C(168, 162, 150), collide = true },
	Ardoise = { material = Enum.Material.Slate, color = C(110, 112, 118), collide = true },
	Fer = { material = Enum.Material.Metal, color = C(58, 60, 64), collide = false },
	Laiton = { material = Enum.Material.Metal, color = C(176, 140, 64), collide = false },
	Ombre = { material = Enum.Material.SmoothPlastic, color = C(22, 22, 26), collide = false },
	Cadran = { material = Enum.Material.SmoothPlastic, color = C(240, 236, 220), collide = false },
	Blason = { material = Enum.Material.Fabric, color = C(128, 36, 36), collide = false },
	Eau = { material = Enum.Material.Glass, color = C(64, 104, 112), collide = false, transparency = 0.2 },
	Feuillage = { material = Enum.Material.LeafyGrass, color = C(84, 116, 60), collide = true },
	Aiguilles = { material = Enum.Material.LeafyGrass, color = C(48, 82, 52), collide = true },
	Ecorce = { material = Enum.Material.Wood, color = C(86, 62, 44), collide = true },
}
local DEFAULT_ROLE: Role = { material = Enum.Material.SmoothPlastic, color = C(200, 200, 200), collide = false }

type PartTemplate = {
	source: MeshPart,
	group: string,
	role: string,
	offset: Vector3, -- centre, repère du modèle (origine au pied, avant vers -Z)
	size: Vector3, -- taille alignée sur les axes du modèle
	rot: CFrame, -- orientation de la MeshPart dans le repère du modèle
}
type Template = { nominal: Vector3, parts: { PartTemplate } }

local cache: { [string]: Template | false } = {}
local stats = { placed = 0, missing = {} :: { [string]: boolean } }

local function vec(t: { number }, i: number?): Vector3
	local k = i or 1
	return Vector3.new(t[k], t[k + 1], t[k + 2])
end

local function folder(): Instance?
	return ServerStorage:FindFirstChild(FOLDER)
end

-- Boîte englobante (axes du monde) d'un ensemble de MeshParts.
local function worldBounds(parts: { MeshPart }): (Vector3, Vector3)
	local lo = Vector3.one * math.huge
	local hi = -lo
	for _, p in parts do
		local cf, s = p.CFrame, p.Size / 2
		local ext = Vector3.new(
			math.abs(cf.XVector.X) * s.X + math.abs(cf.YVector.X) * s.Y + math.abs(cf.ZVector.X) * s.Z,
			math.abs(cf.XVector.Y) * s.X + math.abs(cf.YVector.Y) * s.Y + math.abs(cf.ZVector.Y) * s.Z,
			math.abs(cf.XVector.Z) * s.X + math.abs(cf.YVector.Z) * s.Y + math.abs(cf.ZVector.Z) * s.Z
		)
		lo = lo:Min(cf.Position - ext)
		hi = hi:Max(cf.Position + ext)
	end
	return lo, hi
end

-- Prépare un modèle importé : retrouve ses MeshParts et la rotation (quart de tour) que l'import a
-- pu lui donner, grâce au repère « Repere_V2 » posé à l'avant du modèle dans Blender.
local function prepare(name: string): Template | false
	local entry = Manifest[name]
	local f = folder()
	local src = f and f:FindFirstChild(name)
	if not entry or not src then
		return false
	end
	local meshes: { [string]: MeshPart } = {}
	local all: { MeshPart } = {}
	local list = src:GetDescendants()
	table.insert(list, src)
	for _, d in list do
		if d:IsA("MeshPart") and not meshes[d.Name] then
			meshes[d.Name] = d
			table.insert(all, d)
		end
	end
	if #all == 0 then
		warn(`[Mission01] décor : « {name} » ne contient aucune MeshPart (import à refaire ?)`)
		return false
	end

	-- Quart de tour éventuel entre le repère Blender et le modèle importé.
	local yaw = CFrame.identity
	local marker = meshes[MARKER]
	if not marker then
		warn(`[Mission01] décor : « {name} » vient d'une ancienne version des modèles, réimporte son FBX`)
		return false
	end
	do
		local lo, hi = worldBounds(all)
		local imported = (marker.Position - (lo + hi) / 2) * Vector3.new(1, 0, 1)
		local expected: Vector3 = vec(entry.center)
		for _, p in entry.parts do
			if p[1] == MARKER then
				expected = (vec(p, 2) - expected) * Vector3.new(1, 0, 1)
				break
			end
		end
		if imported.Magnitude > 1e-3 and expected.Magnitude > 1e-3 then
			local best = -math.huge
			for k = 0, 3 do
				local r = CFrame.Angles(0, k * math.pi / 2, 0)
				local score = r:VectorToWorldSpace(expected).Unit:Dot(imported.Unit)
				if score > best then
					best = score
					yaw = r
				end
			end
		end
	end

	local template: Template = { nominal = vec(entry.nominal), parts = {} }
	local missing = {}
	for _, p in entry.parts do
		local key: string = p[1]
		if key == MARKER then
			continue
		end
		local mp = meshes[key]
		if not mp then
			table.insert(missing, key)
			continue
		end
		local group, role = string.match(key, "^(.-)_(.+)$")
		table.insert(template.parts, {
			source = mp,
			group = group or key,
			role = role or key,
			offset = vec(p, 2),
			size = vec(p, 5),
			rot = yaw:Inverse() * mp.CFrame.Rotation,
		})
	end
	if #missing > 0 then
		warn(`[Mission01] décor : « {name} » sans {table.concat(missing, ", ")}`)
	end
	if #template.parts == 0 then
		return false
	end
	return template
end

local function get(name: string): Template?
	local t = cache[name]
	if t == nil then
		t = prepare(name)
		cache[name] = t
		if t == false then
			stats.missing[name] = true
		end
	end
	return if t then t else nil
end

-- Vide le cache (le dossier a pu changer entre deux missions).
function Decor.reset()
	cache = {}
	stats = { placed = 0, missing = {} }
end

function Decor.available(): boolean
	return folder() ~= nil
end

-- Taille de référence d'un modèle (X, Y, Z), ou nil s'il n'est pas importé.
function Decor.nominal(name: string): Vector3?
	local t = get(name)
	return if t then t.nominal else nil
end

-- Pose un modèle : `base` = pied du modèle (avant vers -Z), `stretch` = étirement par axe.
-- Renvoie le Model (non parenté) et le nombre de MeshParts, ou nil si le modèle manque.
function Decor.place(name: string, base: CFrame, stretch: Vector3?, opts: Options?): (Model?, number)
	local t = get(name)
	if not t then
		return nil, 0
	end
	local k = stretch or Vector3.one
	local o: Options = opts or {}
	local m = Instance.new("Model")
	m.Name = name
	local count = 0
	for _, p in t.parts do
		if o.skip and o.skip[p.group] then
			continue
		end
		local role = ROLES[p.role] or DEFAULT_ROLE
		local mp = p.source:Clone()
		mp:ClearAllChildren() -- SurfaceAppearance éventuelle de l'import : la couleur vient du rôle
		pcall(function()
			mp.TextureID = ""
		end)
		local s = p.size * k
		local r = p.rot
		mp.Size = Vector3.new(
			math.abs(r.XVector.X) * s.X + math.abs(r.XVector.Y) * s.Y + math.abs(r.XVector.Z) * s.Z,
			math.abs(r.YVector.X) * s.X + math.abs(r.YVector.Y) * s.Y + math.abs(r.YVector.Z) * s.Z,
			math.abs(r.ZVector.X) * s.X + math.abs(r.ZVector.Y) * s.Y + math.abs(r.ZVector.Z) * s.Z
		)
		mp.CFrame = base * CFrame.new(p.offset * k) * r
		mp.Anchored = true
		mp.CanTouch = false
		mp.Material = role.material
		mp.Color = (o.colors and o.colors[p.role]) or role.color
		mp.Transparency = role.transparency or 0
		mp.Reflectance = 0
		local collide = role.collide and o.collide ~= false
		mp.CanCollide = collide
		mp.CanQuery = collide
		mp.CastShadow = true
		mp.Parent = m
		count += 1
	end
	stats.placed += count
	return m, count
end

-- Résumé pour la console : MeshParts posées et modèles manquants (blocs gardés).
function Decor.report(): string
	local missing = {}
	for name in stats.missing do
		table.insert(missing, name)
	end
	table.sort(missing)
	if #missing == 0 then
		return `{stats.placed} MeshParts`
	end
	return `{stats.placed} MeshParts ; en blocs faute de modèle : {table.concat(missing, ", ")}`
end

return Decor
