--!strict
-- Mission 01 : le district de Hautepierre, carte de la mission.
-- Un quartier en demi-cercle collé à la muraille principale : muraille géante à contreforts,
-- rails et canons sur le chemin de ronde, plus de 1 500 maisons serrées à colombages et toits de
-- tuiles, beffroi, canal et ponts, campagne au-delà du mur.
-- Le tout tient dans un Model rendu par District.build ; Mission01Set le pose dans le secteur au
-- début de la mission et le détruit à la fin.
-- Plan des maisons : Mission01DistrictLayout (généré par tools/district/generate.py).
--
-- Décor : si les modèles Blender sont importés dans ServerStorage/DecorHautepierre (voir
-- Mission01Decor et tools/decor/LISEZMOI.md), maisons, murailles, porte, canons, beffroi, tour de
-- guet, ponts, marché, fontaine et arbres sont des MeshParts. Les murailles, la tour, le beffroi et
-- les ponts gardent alors leurs blocs, invisibles, pour les collisions (mêmes appuis qu'avant).
-- Sans le dossier (ou pour un modèle manquant), tout reste en blocs comme avant.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage.Shared.Modules.Mission01Data)
local Decor = require(script.Parent.Mission01Decor)
local Layout = require(script.Parent.Mission01DistrictLayout)

local District = {}

local V = Vector3.new
local F = CFrame.new

local G = Data.DISTRICT
local CX: number = G.centerX
local R: number = G.radius
local H: number = G.wallHeight
local T: number = G.wallThickness
local MAIN_FACE: number = G.mainWallFace
local MAIN_BACK = MAIN_FACE - 38
local GATE_W: number = Data.GATE_WIDTH
local GATE_H: number = Data.GATE_HEIGHT

local WALL = Color3.fromRGB(198, 194, 184)
local WALL_DARK = Color3.fromRGB(172, 168, 158)
local WALL_TOP = Color3.fromRGB(150, 146, 138)
local IRON = Color3.fromRGB(58, 60, 64)
local RAIL = Color3.fromRGB(92, 86, 80)
local DARK_WOOD = Color3.fromRGB(70, 46, 30)
local WATER = Color3.fromRGB(64, 104, 112)
local GLASS = Color3.fromRGB(42, 48, 56)

local PLASTER = {
	Color3.fromRGB(236, 224, 198),
	Color3.fromRGB(228, 210, 176),
	Color3.fromRGB(218, 202, 172),
	Color3.fromRGB(240, 232, 216),
	Color3.fromRGB(210, 190, 156),
	Color3.fromRGB(224, 214, 190),
}
local ROOF = {
	Color3.fromRGB(168, 78, 50),
	Color3.fromRGB(184, 92, 58),
	Color3.fromRGB(150, 70, 46),
	Color3.fromRGB(196, 110, 70),
	Color3.fromRGB(140, 84, 60),
	Color3.fromRGB(176, 100, 72),
}
local TIMBER = {
	Color3.fromRGB(74, 52, 38),
	Color3.fromRGB(92, 64, 44),
	Color3.fromRGB(58, 42, 32),
}
local FLOWERS = {
	Color3.fromRGB(206, 64, 78),
	Color3.fromRGB(232, 120, 150),
	Color3.fromRGB(240, 196, 70),
	Color3.fromRGB(214, 96, 44),
	Color3.fromRGB(170, 90, 190),
	Color3.fromRGB(245, 240, 230),
}
local BANNERS = {
	Color3.fromRGB(140, 28, 32),
	Color3.fromRGB(34, 64, 120),
	Color3.fromRGB(140, 28, 32),
	Color3.fromRGB(46, 92, 60),
}
local SHUTTER = {
	Color3.fromRGB(62, 96, 84),
	Color3.fromRGB(70, 84, 118),
	Color3.fromRGB(128, 52, 44),
	Color3.fromRGB(96, 110, 70),
	Color3.fromRGB(150, 120, 70),
}

-- Construction -----------------------------------------------------------------------------

local origin = CFrame.identity
local created = 0
local rng = Random.new(812)
local useMeshes = false -- modèles Blender disponibles (ServerStorage/DecorHautepierre)
local ghost = false -- blocs de collision invisibles sous un modèle Blender

local function pause()
	created += 1
	if created % 1500 == 0 then
		task.wait()
	end
end

local function part(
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
	if ghost then
		p.Transparency = 1
		p.CastShadow = false
	end
	p.Parent = parent
	pause()
	return p
end

local function wedge(parent: Instance, name: string, cf: CFrame, size: Vector3, color: Color3, material: Enum.Material?)
	local w = Instance.new("WedgePart")
	w.Name = name
	w.Anchored = true
	w.CanTouch = false
	w.Size = size
	w.CFrame = cf
	w.Color = color
	w.Material = material or Enum.Material.SmoothPlastic
	w.TopSurface = Enum.SurfaceType.Smooth
	w.BottomSurface = Enum.SurfaceType.Smooth
	if ghost then
		w.Transparency = 1
		w.CastShadow = false
	end
	w.Parent = parent
	pause()
	return w
end

local function cylinder(
	parent: Instance,
	name: string,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?
)
	local p = part(parent, name, cf, size, color, material)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function model(name: string, parent: Instance): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- Repère local (relatif au sol du secteur) -> monde.
local function L(x: number, y: number, z: number, yaw: number?): CFrame
	return origin * F(x, y, z) * CFrame.Angles(0, yaw or 0, 0)
end

-- Taille de référence d'un modèle Blender, ou nil s'il n'est pas importé (on garde les blocs).
local function meshSize(name: string): Vector3?
	return if useMeshes then Decor.nominal(name) else nil
end

-- Pose un modèle Blender (voir Mission01Decor.place). Renvoie false s'il manque.
local function decor(name: string, parent: Instance, base: CFrame, stretch: Vector3?, opts: Decor.Options?): boolean
	if not useMeshes then
		return false
	end
	local m, count = Decor.place(name, base, stretch, opts)
	if not m then
		return false
	end
	m.Parent = parent
	for _ = 1, count do
		pause()
	end
	return true
end

-- Toit à deux pans (faîtage le long de X local), posé à la hauteur `top` du repère `base`.
local function gableRoof(parent: Instance, base: CFrame, top: number, w: number, d: number, color: Color3)
	local rise = math.clamp(d * 0.42, 5, 11)
	local half = d / 2 + 1.1
	local size = V(w + 1.6, rise, half)
	wedge(parent, "Toit", base * F(0, top + rise / 2, -half / 2), size, color, Enum.Material.ClayRoofTiles)
	wedge(
		parent,
		"Toit",
		base * F(0, top + rise / 2, half / 2) * CFrame.Angles(0, math.pi, 0),
		size,
		color,
		Enum.Material.ClayRoofTiles
	)
	return rise
end

-- Maisons ----------------------------------------------------------------------------------

local STOREY = 9

-- Maison Blender : gabarit selon les étages (2 à 4) et la largeur, étiré à la parcelle, couleurs et
-- options (cheminée, lucarne) du plan.
local function houseMesh(parent: Instance, h: { number }): boolean
	if not useMeshes then
		return false
	end
	local floors = math.clamp(h[6], 1, 4)
	local storeys = math.max(floors, 2)
	local name = string.format("Maison_%dE_%s", storeys, if h[4] >= 15.5 then "Large" else "Etroite")
	local size = meshSize(name)
	if not size then
		return false
	end
	local plaster = PLASTER[h[8] + 1]
	local roof = ROOF[h[9] + 1]
	-- Variantes stables tirées de la position : lanterne, enseigne, oriel, fleurs.
	local hash = math.floor(math.abs(h[1] * 7.13 + h[2] * 3.71))
	local wide = h[4] >= 15.5
	local lantern = hash % 3 == 0
	local sign = if wide then hash % 5 < 2 else hash % 7 == 0
	local oriel = floors >= 3 and hash % 4 == 1
	return decor(name, parent, L(h[1], 0, h[2], math.rad(h[3])), V(h[4] / size.X, floors / storeys, h[5] / size.Z), {
		colors = {
			Enduit = plaster,
			EnduitBas = plaster:Lerp(Color3.new(0.55, 0.5, 0.45), 0.18),
			Toit = roof,
			Faitage = roof:Lerp(Color3.new(0, 0, 0), 0.25),
			Bois = TIMBER[h[10] + 1],
			Volet = SHUTTER[(h[8] + h[9] + h[10]) % #SHUTTER + 1],
			Fleurs = FLOWERS[hash % #FLOWERS + 1],
		},
		skip = {
			Cheminee = h[11] ~= 1,
			Lucarne = h[12] ~= 1,
			Lanterne = not lantern,
			Enseigne = not sign,
			Oriel = not oriel,
		},
	})
end

local function simpleHouse(parent: Instance, h: { number })
	if houseMesh(parent, h) then
		return
	end
	local x, z, yaw, w, d, floors = h[1], h[2], math.rad(h[3]), h[4], h[5], h[6]
	local base = L(x, 0, z, yaw)
	local height = floors * STOREY
	local plaster = PLASTER[h[8] + 1]
	local timber = TIMBER[h[10] + 1]
	part(parent, "Maison", base * F(0, height / 2, 0), V(w, height, d), plaster, Enum.Material.Plaster)
	part(parent, "Colombage", base * F(0, STOREY, 0), V(w + 0.6, 0.9, d + 0.6), timber, Enum.Material.Wood)
	gableRoof(parent, base, height, w, d, ROOF[h[9] + 1])
	if h[11] == 1 then
		part(
			parent,
			"Cheminée",
			base * F(w * 0.3, height + d * 0.32, d * 0.15),
			V(2, d * 0.42 + 3, 2),
			Color3.fromRGB(120, 96, 80),
			Enum.Material.Brick
		)
	end
end

local function detailedHouse(parent: Instance, h: { number })
	if houseMesh(parent, h) then
		return
	end
	local x, z, yaw, w, d, floors = h[1], h[2], math.rad(h[3]), h[4], h[5], h[6]
	local base = L(x, 0, z, yaw)
	local plaster = PLASTER[h[8] + 1]
	local timber = TIMBER[h[10] + 1]
	local upper = (floors - 1) * STOREY
	local height = floors * STOREY
	-- Rez-de-chaussée en retrait, étages en encorbellement (+0,6 de chaque côté).
	part(
		parent,
		"Rez-de-chaussée",
		base * F(0, STOREY / 2, 0),
		V(w, STOREY, d),
		plaster:Lerp(Color3.new(0.55, 0.5, 0.45), 0.18),
		Enum.Material.Plaster
	)
	local uw, ud = w + 1.2, d + 1.2
	part(parent, "Étages", base * F(0, STOREY + upper / 2, 0), V(uw, upper, ud), plaster, Enum.Material.Plaster)
	-- Pans de bois : sablières à chaque plancher, poteaux d'angle, croix de Saint-André en façade.
	for i = 1, floors do
		local y = i * STOREY
		part(parent, "Sablière", base * F(0, y, 0), V(uw + 0.3, 0.8, ud + 0.3), timber, Enum.Material.Wood)
	end
	for _, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		part(
			parent,
			"Poteau",
			base * F(c[1] * (uw / 2 - 0.3), STOREY + upper / 2, c[2] * (ud / 2 - 0.3)),
			V(0.9, upper, 0.9),
			timber,
			Enum.Material.Wood
		)
	end
	for i = 1, floors - 1 do
		local y = STOREY * i + STOREY / 2
		local side = if i % 2 == 0 then 1 else -1
		part(
			parent,
			"Écharpe",
			base * F(side * uw * 0.28, y, -ud / 2 - 0.1) * CFrame.Angles(0, 0, math.rad(side * 42)),
			V(0.6, STOREY * 1.25, 0.3),
			timber,
			Enum.Material.Wood
		)
		-- Fenêtres : une croisée par étage sur chaque grande façade.
		for _, face in { -1, 1 } do
			part(
				parent,
				"Fenêtre",
				base * F(-side * uw * 0.18, y + 0.4, face * (ud / 2 + 0.05)),
				V(math.min(5, uw * 0.28), 3.4, 0.3),
				GLASS,
				Enum.Material.Glass
			)
		end
	end
	part(parent, "Porte", base * F(-w * 0.22, 3.4, -d / 2 - 0.1), V(3.4, 6.8, 0.4), timber, Enum.Material.WoodPlanks)
	local rise = gableRoof(parent, base, height, uw, ud, ROOF[h[9] + 1])
	part(
		parent,
		"Faîtage",
		base * F(0, height + rise + 0.2, 0),
		V(uw + 1.8, 0.8, 1.2),
		ROOF[h[9] + 1]:Lerp(Color3.new(0, 0, 0), 0.25),
		Enum.Material.ClayRoofTiles
	)
	if h[11] == 1 then
		part(
			parent,
			"Cheminée",
			base * F(uw * 0.32, height + rise * 0.7, ud * 0.12),
			V(2.2, rise * 0.9 + 3, 2.2),
			Color3.fromRGB(120, 96, 80),
			Enum.Material.Brick
		)
	end
	if h[12] == 1 then
		-- Lucarne sur le pan avant.
		local dormer = base * F(uw * 0.1, height + rise * 0.35, -ud * 0.28)
		part(parent, "Lucarne", dormer * F(0, 1.6, 0), V(4, 3.4, 3), plaster, Enum.Material.Plaster)
		part(parent, "Fenêtre", dormer * F(0, 1.6, -1.55), V(2.4, 2.2, 0.2), GLASS, Enum.Material.Glass)
		wedge(
			parent,
			"Toit",
			dormer * F(0, 4.1, 0) * CFrame.Angles(0, math.pi / 2, 0),
			V(4.6, 1.8, 2.6),
			ROOF[h[9] + 1],
			Enum.Material.ClayRoofTiles
		)
	end
end

-- Murailles --------------------------------------------------------------------------------

local function cannon(parent: Instance, base: CFrame)
	-- `base` : sur le chemin de ronde, -Z local vers l'extérieur.
	if decor("Canon", parent, base) then
		return
	end
	part(parent, "Affût", base * F(0, 1.4, 0), V(3.4, 1.6, 6), DARK_WOOD, Enum.Material.Wood)
	cylinder(
		parent,
		"Fût",
		base * F(0, 3.1, -1.5) * CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(0, 0, math.rad(-8)),
		V(9, 1.7, 1.7),
		IRON,
		Enum.Material.Metal
	)
	for _, side in { -1, 1 } do
		cylinder(parent, "Roue", base * F(side * 2, 1.5, 0.5), V(0.6, 3, 3), DARK_WOOD, Enum.Material.Wood)
	end
end

-- Tronçon de muraille : repère `base` au pied, au centre, X le long du mur, -Z vers l'extérieur.
-- Avec les modèles Blender, le tronçon (ou la porte, si `bottom`) est un mesh et les blocs de
-- collision restent, invisibles ; les décors purs (bandeaux, pilastres, rails) ne sont plus posés.
local function wallSlab(parent: Instance, base: CFrame, length: number, opts: { [string]: any })
	local bottom: number = opts.bottom or 0
	local h = H - bottom
	local meshName = if bottom > 0
		then "Porte_Arche"
		elseif opts.buttress and not opts.tower then "Rempart_Contrefort"
		else "Rempart_Troncon"
	local size = meshSize(meshName)
	local meshed = size ~= nil
		and decor(
			meshName,
			parent,
			base * F(0, bottom, 0),
			V(length / size.X, h / size.Y, T / size.Z),
			{ collide = false }
		)
	ghost = meshed
	part(parent, "Muraille", base * F(0, bottom + h / 2, 0), V(length, h, T), WALL, Enum.Material.Concrete)
	if not meshed then
		-- Bandeaux horizontaux (face extérieure et intérieure).
		for _, y in { H * 0.34, H * 0.67 } do
			if y > bottom + 1 then
				part(
					parent,
					"Bandeau",
					base * F(0, y, -T / 2 - 0.4),
					V(length, 2.4, 0.8),
					WALL_DARK,
					Enum.Material.Concrete
				)
			end
		end
		if H * 0.5 > bottom + 1 then
			part(
				parent,
				"Bandeau",
				base * F(0, H * 0.5, T / 2 + 0.3),
				V(length, 2, 0.6),
				WALL_DARK,
				Enum.Material.Concrete
			)
		end
	end
	-- Chemin de ronde : dalles sombres, parapets, rails des canons.
	part(parent, "Chemin de ronde", base * F(0, H + 0.2, 0), V(length, 0.4, T + 1), WALL_TOP, Enum.Material.Slate)
	part(parent, "Parapet", base * F(0, H + 1.6, -T / 2 - 0.2), V(length, 3.2, 1.4), WALL, Enum.Material.Concrete)
	part(parent, "Parapet", base * F(0, H + 1, T / 2 + 0.2), V(length, 2, 1), WALL, Enum.Material.Concrete)
	if not meshed then
		for _, offset in { -3.2, 3.2 } do
			part(parent, "Rail", base * F(0, H + 0.6, offset), V(length, 0.5, 0.5), RAIL, Enum.Material.Metal)
		end
	end
	if opts.buttress then
		-- Contrefort sur la face extérieure (à une extrémité du tronçon), en deux gradins.
		local cx = -length / 2
		part(
			parent,
			"Contrefort",
			base * F(cx, (H - 6) / 2, -T / 2 - 4),
			V(9, H - 6, 8),
			WALL_DARK,
			Enum.Material.Concrete
		)
		part(
			parent,
			"Contrefort",
			base * F(cx, H * 0.3, -T / 2 - 9),
			V(10, H * 0.6, 4),
			WALL_DARK,
			Enum.Material.Concrete
		)
	end
	if opts.pilaster and not meshed then
		part(
			parent,
			"Pilastre",
			base * F(-length / 2, H / 2, T / 2 + 1.2),
			V(6, H, 2.4),
			WALL_DARK,
			Enum.Material.Concrete
		)
	end
	ghost = false
	if opts.cannon then
		cannon(parent, base * F(0, H + 0.4, -3))
	end
end

local function buildArcWall(parent: Instance)
	local m = model("Muraille du district", parent)
	-- L'arc va de la muraille principale (nord) à la muraille principale (sud) en passant par la porte de l'Est.
	local reach = math.acos(math.clamp((MAIN_FACE - 12 - CX) / R, -1, 1))
	local gateHalf = math.asin((GATE_W / 2 + 2) / R)
	local mid = R + T / 2
	local count = math.ceil((reach - gateHalf) * mid / 34)
	local step = (reach - gateHalf) / count
	for _, sign in { -1, 1 } do
		for i = 0, count - 1 do
			local a0 = gateHalf + i * step
			local a = sign * (a0 + step / 2)
			local pos = V(CX + math.cos(a) * mid, 0, math.sin(a) * mid)
			local length = 2 * (R + T) * math.sin(step / 2) + 1.5
			local base = L(pos.X, 0, pos.Z, -(a + math.pi / 2))
			local tower = i > 0 and i % 4 == 0
			wallSlab(m, base, length, {
				buttress = i > 0 and i % 2 == 0,
				pilaster = i % 3 == 0,
				cannon = i % 2 == 1,
				tower = tower,
			})
			if tower then
				-- Tour ronde à toit en poivrière, en saillie sur la face extérieure.
				decor("Tour_Rempart", m, base * F(-length / 2, 0, 0), V(1, H / 100, 1))
			elseif i % 4 == 2 then
				-- Bannière sur la face intérieure, tournée vers le district.
				decor(
					"Banniere",
					m,
					base * F(0, H - 6, T / 2 + 1.5) * CFrame.Angles(0, math.pi, 0),
					nil,
					{ collide = false, colors = { Toile = BANNERS[(i // 4) % #BANNERS + 1] } }
				)
			end
		end
	end
	-- Linteau au-dessus de la porte de l'Est (les tours sont posées par la mission).
	wallSlab(m, L(CX + mid, 0, 0, -math.pi / 2), GATE_W + 6, { bottom = GATE_H + 1 })
	return m
end

local function buildMainWall(parent: Instance)
	local m = model("Muraille principale", parent)
	local x = (MAIN_FACE + MAIN_BACK) / 2
	local depth = MAIN_FACE - MAIN_BACK
	local span = 1150
	local seg = 50
	local gateHalf = GATE_W / 2 + 2
	-- Les tronçons : du nord jusqu'à la porte intérieure, puis de la porte au sud.
	for _, sign in { -1, 1 } do
		local z = gateHalf
		local i = 0
		while z < span do
			local length = math.min(seg, span - z)
			local center = sign * (z + length / 2)
			local base = L(x, 0, center, -math.pi / 2) -- -Z local = vers l'est (le district)
			local inDistrict = math.abs(center) < 520
			local buttress = i % 2 == 0 and z > gateHalf + 4
			-- Modèle Blender retourné : sa face extérieure (talus, créneaux) regarde l'ouest, hors les murs.
			local meshName = if buttress then "Rempart_Contrefort" else "Rempart_Troncon"
			local size = meshSize(meshName)
			local meshed = size ~= nil
				and decor(
					meshName,
					m,
					base * CFrame.Angles(0, math.pi, 0),
					V(length / size.X, H / size.Y, depth / size.Z),
					{ collide = false }
				)
			ghost = meshed
			part(m, "Muraille", base * F(0, H / 2, 0), V(length, H, depth), WALL, Enum.Material.Concrete)
			if not meshed then
				for _, y in { H * 0.34, H * 0.67 } do
					part(
						m,
						"Bandeau",
						base * F(0, y, -depth / 2 - 0.4),
						V(length, 2.4, 0.8),
						WALL_DARK,
						Enum.Material.Concrete
					)
				end
			end
			part(
				m,
				"Chemin de ronde",
				base * F(0, H + 0.2, 0),
				V(length, 0.4, depth + 1),
				WALL_TOP,
				Enum.Material.Slate
			)
			part(m, "Parapet", base * F(0, H + 1.4, depth / 2 + 0.2), V(length, 2.8, 1.2), WALL, Enum.Material.Concrete)
			if not meshed then
				for _, offset in { -6, 0.4 } do
					part(m, "Rail", base * F(0, H + 0.6, offset), V(length, 0.5, 0.5), RAIL, Enum.Material.Metal)
				end
				if buttress then
					part(
						m,
						"Contrefort",
						base * F(-length / 2, (H - 8) / 2, -depth / 2 - 4),
						V(10, H - 8, 8),
						WALL_DARK,
						Enum.Material.Concrete
					)
				end
			end
			ghost = false
			if meshed and inDistrict and i % 2 == 1 then
				decor(
					"Banniere",
					m,
					base * F(0, H - 6, -depth / 2 - 1.5),
					nil,
					{ collide = false, colors = { Toile = BANNERS[(i // 2) % #BANNERS + 1] } }
				)
			end
			-- Canons tournés vers l'extérieur, hors du district (le rempart au-dessus de lui reste dégagé).
			if not inDistrict and i % 2 == 1 then
				cannon(m, base * F(0, H + 0.4, 0))
			end
			z += length
			i += 1
		end
	end
	-- Linteau au-dessus de la porte intérieure (blason tourné vers le district).
	local lintel = meshSize("Porte_Arche")
	ghost = lintel ~= nil
		and decor(
			"Porte_Arche",
			m,
			L(x, GATE_H + 1, 0, -math.pi / 2),
			V((GATE_W + 6) / lintel.X, (H - GATE_H - 1) / lintel.Y, depth / lintel.Z),
			{ collide = false }
		)
	part(
		m,
		"Muraille",
		L(x, GATE_H + 1 + (H - GATE_H - 1) / 2, 0),
		V(depth, H - GATE_H - 1, GATE_W + 6),
		WALL,
		Enum.Material.Concrete
	)
	part(m, "Chemin de ronde", L(x, H + 0.2, 0), V(depth + 1, 0.4, GATE_W + 6), WALL_TOP, Enum.Material.Slate)
	ghost = false
	return m
end

-- La tour de guet sur la muraille, près de la porte de l'Est (dernier point de la patrouille).
local function buildWatchtower(parent: Instance)
	local m = model("Tour de guet", parent)
	local spot = Data.WATCHTOWER
	local top = spot.Y
	local base = L(spot.X + 3, 0, spot.Z, -math.pi / 2)
	ghost = decor("TourDeGuet", m, base, nil, { collide = false })
	part(m, "Bastion", base * F(0, (H + top) / 2, 0), V(24, top - H + 0.4, 24), WALL_DARK, Enum.Material.Concrete)
	part(m, "Plancher", base * F(0, top + 0.1, 0), V(23, 0.4, 23), DARK_WOOD, Enum.Material.WoodPlanks)
	for _, c in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
		part(m, "Poteau", base * F(c[1] * 10.5, top + 6, c[2] * 10.5), V(1.2, 12, 1.2), DARK_WOOD, Enum.Material.Wood)
		part(m, "Garde-corps", base * F(c[1] * 10.5, top + 2, 0), V(0.6, 0.6, 21), DARK_WOOD, Enum.Material.Wood)
	end
	gableRoof(m, base, top + 12, 24, 24, ROOF[3])
	cylinder(
		m,
		"Cloche d'alarme",
		base * F(0, top + 9.5, 0) * CFrame.Angles(0, 0, math.pi / 2),
		V(3, 3, 3),
		Color3.fromRGB(150, 120, 60),
		Enum.Material.Metal
	)
	ghost = false
end

-- Le beffroi de la grand-place.
local function buildBelfry(parent: Instance)
	local m = model("Beffroi", parent)
	local spot: Vector3 = G.belfry
	local base = L(spot.X, 0, spot.Z, 0)
	local stone = Color3.fromRGB(214, 206, 188)
	ghost = decor("Beffroi", m, base, nil, { collide = false })
	part(m, "Soubassement", base * F(0, 6, 0), V(28, 12, 28), WALL_DARK, Enum.Material.Cobblestone)
	part(m, "Tour", base * F(0, 60, 0), V(22, 100, 22), stone, Enum.Material.Limestone)
	for i = 1, 4 do
		part(m, "Cordon", base * F(0, 10 + i * 20, 0), V(23, 1.2, 23), WALL_DARK, Enum.Material.Limestone)
	end
	for k = 0, 3 do
		local face = base * CFrame.Angles(0, k * math.pi / 2, 0)
		cylinder(
			m,
			"Cadran",
			face * F(0, 92, -11.3) * CFrame.Angles(0, math.pi / 2, 0),
			V(0.6, 11, 11),
			Color3.fromRGB(240, 236, 220),
			Enum.Material.SmoothPlastic
		)
		part(m, "Aiguille", face * F(0, 93.5, -11.7), V(0.6, 4, 0.2), IRON, Enum.Material.Metal)
		part(m, "Aiguille", face * F(1.2, 92, -11.7), V(3, 0.6, 0.2), IRON, Enum.Material.Metal)
		part(m, "Abat-son", face * F(0, 76, -11.2), V(4, 10, 0.6), GLASS, Enum.Material.Wood)
	end
	-- Flèche en gradins.
	local y = 110
	for i, s in { 24, 18, 13, 8, 4 } do
		local h = if i == 5 then 14 else 6
		part(m, "Flèche", base * F(0, y + h / 2, 0), V(s, h, s), ROOF[5], Enum.Material.Slate)
		y += h
	end
	part(m, "Girouette", base * F(0, y + 3, 0), V(0.5, 6, 0.5), IRON, Enum.Material.Metal)
	ghost = false
end

-- Sol, canal, ponts, places -----------------------------------------------------------------

local function buildGround(parent: Instance)
	local m = model("Sol du district", parent)
	-- Pavage du district : un disque (cylindre couché) sous toute la ville.
	local disc = cylinder(
		m,
		"Sol",
		L(CX, -1, 0) * CFrame.Angles(0, 0, math.pi / 2),
		V(2, (R + T + 2) * 2, (R + T + 2) * 2),
		Color3.fromRGB(150, 138, 118),
		Enum.Material.Cobblestone
	)
	disc.Name = "Pavés du district"
	-- Campagne tout autour (en quatre parts : une part ne dépasse pas 2048 studs).
	for _, xr in { { -1150, 100 }, { 100, 1350 } } do
		for _, zr in { { -1350, 0 }, { 0, 1350 } } do
			part(
				m,
				"Campagne",
				L((xr[1] + xr[2]) / 2, -1.3, (zr[1] + zr[2]) / 2),
				V(xr[2] - xr[1], 2, zr[2] - zr[1]),
				Color3.fromRGB(104, 124, 80),
				Enum.Material.Grass
			)
		end
	end
	-- Grand-avenue et grand-place, d'un pavé plus clair.
	part(
		m,
		"Avenue",
		L((MAIN_FACE + CX + R) / 2, -0.45, 0),
		V(CX + R - MAIN_FACE, 1, 56),
		Color3.fromRGB(168, 158, 140),
		Enum.Material.Pavement
	)
	part(m, "Grand-place", L(-125, -0.4, 0), V(160, 1, 196), Color3.fromRGB(172, 162, 142), Enum.Material.Pavement)
	part(m, "Place du Marché", L(94, -0.4, 64), V(168, 1, 76), Color3.fromRGB(176, 164, 140), Enum.Material.Pavement)
end

local function buildCanal(parent: Instance)
	local m = model("Canal", parent)
	local x0, x1 = G.canal[1], G.canal[2]
	local cx = (x0 + x1) / 2
	local reach = math.sqrt(R * R - (cx - CX) ^ 2) - 4
	local water = part(m, "Eau", L(cx, -0.12, 0), V(x1 - x0, 0.5, reach * 2), WATER, Enum.Material.Glass, false)
	water.CanQuery = false
	water.Reflectance = 0.15
	-- Ponts : sur l'avenue et là où passent les rues en anneau.
	local bridges = { 0 }
	for _, ring in { 250, 468 } do
		local dz = math.sqrt(math.max(0, ring * ring - (cx - CX) ^ 2))
		table.insert(bridges, dz)
		table.insert(bridges, -dz)
	end
	local function covered(z: number, margin: number): boolean
		for _, b in bridges do
			local half = if b == 0 then 30 else 8
			if math.abs(z - b) < half + margin then
				return true
			end
		end
		return false
	end
	-- Quais : bordures de pierre, interrompues aux ponts.
	local z = -reach
	while z < reach do
		local length = math.min(30, reach - z)
		local center = z + length / 2
		if not covered(center, length / 2) then
			for _, x in { x0 - 0.8, x1 + 0.8 } do
				part(m, "Quai", L(x, 0.45, center), V(1.6, 0.9, length), WALL_DARK, Enum.Material.Cobblestone)
			end
		end
		z += length
	end
	for _, b in bridges do
		local wide = b == 0
		local half = if wide then 28 else 7
		local deck = L(cx, 0, b)
		local meshName = if wide then "Pont_Large" else "Pont_Petit"
		local size = meshSize(meshName)
		ghost = size ~= nil
			and decor(meshName, m, deck, V((x1 - x0 + 12) / size.X, 1, half * 2 / size.Z), { collide = false })
		part(
			m,
			"Pont",
			deck * F(0, 0.25, 0),
			V(x1 - x0 + 12, 0.5, half * 2),
			Color3.fromRGB(160, 150, 132),
			Enum.Material.Cobblestone
		)
		for _, side in { -1, 1 } do
			part(
				m,
				"Parapet",
				deck * F(0, 1.6, side * (half - 0.6)),
				V(x1 - x0 + 8, 2.2, 1.2),
				WALL_DARK,
				Enum.Material.Cobblestone
			)
		end
		if not wide then
			part(
				m,
				"Arche",
				deck * F(0, -0.2, 0),
				V(x1 - x0 - 4, 0.6, half * 2 - 2),
				WALL_DARK,
				Enum.Material.Cobblestone
			)
		end
		ghost = false
	end
end

local function buildMarket(parent: Instance)
	local m = model("Marché", parent)
	local canvas = {
		Color3.fromRGB(196, 72, 58),
		Color3.fromRGB(230, 206, 150),
		Color3.fromRGB(70, 110, 150),
		Color3.fromRGB(120, 150, 80),
	}
	for i = 0, 5 do
		local base = L(30 + i * 24, 0, 92, 0)
		local goods = Color3.fromRGB(200 + (i * 37) % 40, 90 + (i * 53) % 110, 40 + (i * 29) % 30)
		if decor("Etal", m, base, nil, { colors = { Toile = canvas[i % #canvas + 1], Fruits = goods } }) then
			continue
		end
		part(m, "Étal", base * F(0, 1.8, 0), V(8, 3.6, 4), DARK_WOOD, Enum.Material.WoodPlanks)
		for _, sx in { -1, 1 } do
			part(m, "Montant", base * F(sx * 3.8, 3.5, 2), V(0.4, 7, 0.4), DARK_WOOD, Enum.Material.Wood)
		end
		part(
			m,
			"Auvent",
			base * F(0, 6.9, 0.6) * CFrame.Angles(math.rad(-14), 0, 0),
			V(9, 0.3, 5.5),
			canvas[i % #canvas + 1],
			Enum.Material.Fabric
		)
	end
	-- Fontaine de la grand-place.
	local f = L(-80, 0, 70, 0)
	if decor("Fontaine", m, f) then
		return
	end
	cylinder(
		m,
		"Bassin",
		f * F(0, 1, 0) * CFrame.Angles(0, 0, math.pi / 2),
		V(2, 18, 18),
		WALL_DARK,
		Enum.Material.Limestone
	)
	cylinder(m, "Eau", f * F(0, 1.6, 0) * CFrame.Angles(0, 0, math.pi / 2), V(0.4, 16, 16), WATER, Enum.Material.Glass)
	part(m, "Colonne", f * F(0, 4.5, 0), V(2, 7, 2), WALL, Enum.Material.Limestone)
end

-- Campagne : champs en lanières, fermes, arbres (au nord, au sud et à l'est, hors des murs).
local function buildCountryside(parent: Instance)
	local m = model("Campagne", parent)
	local crops = {
		Color3.fromRGB(122, 140, 78),
		Color3.fromRGB(150, 150, 82),
		Color3.fromRGB(188, 170, 98),
		Color3.fromRGB(96, 122, 70),
		Color3.fromRGB(132, 112, 78),
	}
	local placed = 0
	for _ = 1, 400 do
		if placed >= 70 then
			break
		end
		local a = rng:NextNumber(-2.3, 2.3)
		local r = rng:NextNumber(R + T + 70, R + 620)
		local x, z = CX + math.cos(a) * r, math.sin(a) * r
		-- Pas sur la route de l'est (plaine de la mission), ni derrière la muraille principale.
		if x > MAIN_BACK + 40 and not (x > 470 and math.abs(z) < 570) and math.abs(z) < 1300 and x < 1300 then
			placed += 1
			local yaw = -(a + math.pi / 2) + rng:NextNumber(-0.2, 0.2)
			part(
				m,
				"Champ",
				L(x, -0.25, z, yaw),
				V(rng:NextNumber(40, 110), 0.5, rng:NextNumber(60, 140)),
				crops[rng:NextInteger(1, #crops)],
				Enum.Material.Ground
			)
		end
	end
	for _ = 1, 14 do
		local a = rng:NextNumber(-2.1, 2.1)
		local r = rng:NextNumber(R + T + 90, R + 520)
		local x, z = CX + math.cos(a) * r, math.sin(a) * r
		if x > MAIN_BACK + 40 and not (x > 480 and math.abs(z) < 80) then
			local farm = model("Ferme", m)
			simpleHouse(farm, {
				x,
				z,
				math.deg(-a) + rng:NextNumber(-20, 20),
				18,
				14,
				2,
				0,
				rng:NextInteger(0, 5),
				rng:NextInteger(0, 5),
				0,
				1,
				0,
			})
			simpleHouse(farm, { x + 22, z + 10, math.deg(-a) + 90, 22, 12, 1, 0, 4, 4, 0, 0, 0 })
		end
	end
	for _ = 1, 90 do
		local a = rng:NextNumber(-2.3, 2.3)
		local r = rng:NextNumber(R + T + 40, R + 700)
		local x, z = CX + math.cos(a) * r, math.sin(a) * r
		if x > MAIN_BACK + 30 and math.abs(z) < 1300 and x < 1300 and not (x > 480 and math.abs(z) < 50) then
			local size = rng:NextNumber(10, 18)
			local leaf = Color3.fromRGB(70 + rng:NextInteger(0, 30), 100 + rng:NextInteger(0, 30), 56)
			local conifer = (math.floor(x) + math.floor(z)) % 3 == 0
			local treeName = if conifer then "Arbre_Sapin" else "Arbre_Feuillu"
			local treeSize = meshSize(treeName)
			if treeSize then
				local k = size * 1.25 / treeSize.Y
				if
					decor(
						treeName,
						m,
						L(x, 0, z, x * 0.37),
						V(k, k, k),
						{ colors = if conifer then nil else { Feuillage = leaf } }
					)
				then
					continue
				end
			end
			part(m, "Tronc", L(x, size * 0.35, z), V(1.6, size * 0.7, 1.6), DARK_WOOD, Enum.Material.Wood)
			local crown =
				part(m, "Feuillage", L(x, size * 0.85, z), V(size, size * 0.8, size), leaf, Enum.Material.LeafyGrass)
			crown.Shape = Enum.PartType.Ball
		end
	end
end

-- Vie des rues (modèles Blender seulement) : réverbères, tonneaux, caisses, charrettes, puits,
-- arbres le long du canal. Purement visuels (aucune collision) : rien ne gêne la mission.

local CELL = 40
type Footprint = { x: number, z: number, yaw: number, w: number, d: number }

-- Emprises au sol (maisons et grands décors), rangées par cases pour tester vite un emplacement.
local function footprints(): { [number]: { Footprint } }
	local grid: { [number]: { Footprint } } = {}
	local function add(f: Footprint)
		local r = math.sqrt(f.w * f.w + f.d * f.d) / 2 + 4
		for cx = math.floor((f.x - r) / CELL), math.floor((f.x + r) / CELL) do
			for cz = math.floor((f.z - r) / CELL), math.floor((f.z + r) / CELL) do
				local key = cx * 4096 + cz
				local list = grid[key]
				if not list then
					list = {}
					grid[key] = list
				end
				table.insert(list, f)
			end
		end
	end
	for _, h in Layout do
		add({ x = h[1], z = h[2], yaw = math.rad(h[3]), w = h[4] + 1.4, d = h[5] + 1.4 })
	end
	local belfry: Vector3 = G.belfry
	add({ x = belfry.X, z = belfry.Z, yaw = 0, w = 30, d = 30 })
	add({ x = -80, z = 70, yaw = 0, w = 20, d = 20 }) -- fontaine
	add({ x = 90, z = 92, yaw = 0, w = 132, d = 10 }) -- étals du marché
	add({ x = (G.canal[1] + G.canal[2]) / 2, z = 0, yaw = 0, w = G.canal[2] - G.canal[1] + 4, d = 2 * R })
	return grid
end

local function isFree(
	grid: { [number]: { Footprint } },
	x: number,
	z: number,
	margin: number,
	onAvenue: boolean?
): boolean
	-- Dans les murs du district, hors de l'avenue (convoi, figurants) sauf ses bords.
	if (x - CX) ^ 2 + z * z > (R - 14) ^ 2 or x < MAIN_FACE + 14 or (math.abs(z) < 31 and not onAvenue) then
		return false
	end
	local list = grid[math.floor(x / CELL) * 4096 + math.floor(z / CELL)]
	if not list then
		return true
	end
	for _, f in list do
		local dx, dz = x - f.x, z - f.z
		local c, s = math.cos(f.yaw), math.sin(f.yaw)
		local lx = dx * c - dz * s
		local lz = dx * s + dz * c
		if math.abs(lx) < f.w / 2 + margin and math.abs(lz) < f.d / 2 + margin then
			return false
		end
	end
	return true
end

-- Angle de lacet pour que l'avant d'un modèle (-Z local) regarde le point (tx, tz).
local function facing(x: number, z: number, tx: number, tz: number): number
	return math.atan2(-(tx - x), -(tz - z))
end

local function buildStreetProps(parent: Instance)
	if not (useMeshes and meshSize("Lanterne_Rue")) then
		return
	end
	local m = model("Vie des rues", parent)
	local grid = footprints()
	local quiet = { collide = false }
	-- Réverbères le long de la grande avenue (bras tourné vers la chaussée).
	local x0, x1 = G.canal[1], G.canal[2]
	local x = MAIN_FACE + 40
	while x < CX + R - 40 do
		if x < x0 - 14 or x > x1 + 14 then
			for _, sz in { -1, 1 } do
				if isFree(grid, x, sz * 26.5, 0.6, true) then
					decor("Lanterne_Rue", m, L(x, 0, sz * 26.5, if sz > 0 then 0 else math.pi), nil, quiet)
				end
			end
		end
		x += 38
	end
	-- Réverbères des rues en anneau, du côté libre de la chaussée.
	for _, ring in { 250, 468 } do
		local steps = math.floor(2 * math.pi * ring / 46)
		for k = 0, steps - 1 do
			local a = 2 * math.pi * k / steps
			for _, r in { ring + 6, ring - 6 } do
				local px, pz = CX + math.cos(a) * r, math.sin(a) * r
				if isFree(grid, px, pz, 1.2) then
					local tx, tz = CX + math.cos(a) * ring, math.sin(a) * ring
					decor("Lanterne_Rue", m, L(px, 0, pz, facing(px, pz, tx, tz)), nil, quiet)
					break
				end
			end
		end
	end
	-- Tonneaux, caisses et charrettes devant les maisons.
	for _, h in Layout do
		local hash = math.floor(math.abs(h[1] * 5.31 + h[2] * 9.17))
		local name = if hash % 9 == 0
			then "Tonneaux"
			elseif hash % 9 == 4 then "Caisses"
			elseif hash % 47 == 7 then "Charrette"
			else nil
		if not name then
			continue
		end
		local yaw = math.rad(h[3])
		local depth = if name == "Charrette" then 5.5 else 2.6
		local spot = L(h[1], 0, h[2], yaw) * F(h[4] / 2 - 2.2, 0, -(h[5] / 2 + depth))
		local p = origin:PointToObjectSpace(spot.Position)
		if isFree(grid, p.X, p.Z, if name == "Charrette" then 2.5 else 1.0) then
			decor(name, m, spot * CFrame.Angles(0, if name == "Charrette" then math.pi / 2 else 0, 0), nil, quiet)
		end
	end
	-- Puits et charrettes des places.
	for _, spot in { V(-185, 0, -72), V(-185, 0, 72), V(25, 0, 46), V(165, 0, 46) } do
		local name = if spot.X < 0 then "Puits" else "Charrette"
		if isFree(grid, spot.X, spot.Z, 2) then
			decor(name, m, L(spot.X, 0, spot.Z, spot.X * 0.01), nil, quiet)
		end
	end
	-- Arbres le long des quais du canal.
	local cx = (x0 + x1) / 2
	local reach = math.sqrt(R * R - (cx - CX) ^ 2) - 30
	local tree = meshSize("Arbre_Feuillu")
	if tree then
		local z = -reach
		while z < reach do
			for _, tx in { x0 - 7, x1 + 7 } do
				local nearBridge = false
				for _, ring in { 250, 468 } do
					local dz = math.sqrt(math.max(0, ring * ring - (cx - CX) ^ 2))
					if math.abs(math.abs(z) - dz) < 16 then
						nearBridge = true
					end
				end
				if not nearBridge and isFree(grid, tx, z, 3) then
					local k = (13 + (math.floor(math.abs(z)) % 4)) * 1.25 / tree.Y
					decor("Arbre_Feuillu", m, L(tx, 0, z, z * 0.13), V(k, k, k), {
						colors = { Feuillage = Color3.fromRGB(76 + math.floor(math.abs(z)) % 24, 112, 58) },
					})
				end
			end
			z += 26
		end
	end
end

-- Point d'entrée ----------------------------------------------------------------------------

-- Construit le district entier (non parenté) et le renvoie. Peut céder la main (task.wait).
function District.build(sectorOrigin: CFrame): Model
	origin = sectorOrigin
	created = 0
	rng = Random.new(812)
	ghost = false
	Decor.reset()
	useMeshes = Decor.available()
	local root = Instance.new("Model")
	root.Name = "District de Hautepierre"
	buildGround(root)
	buildMainWall(root)
	buildArcWall(root)
	buildWatchtower(root)
	buildBelfry(root)
	buildCanal(root)
	buildMarket(root)
	buildCountryside(root)
	buildStreetProps(root)
	-- Maisons, rangées par îlots (secteurs d'angle autour du centre) pour garder l'arbre lisible.
	local blocks: { [number]: Model } = {}
	local detailed: boolean = G.detailed
	for _, h in Layout do
		local a = math.atan2(h[2], h[1] - CX)
		local key = math.floor((a + math.pi) / (math.pi / 8))
		local block = blocks[key]
		if not block then
			block = model(string.format("Îlot %02d", key + 1), root)
			blocks[key] = block
		end
		if detailed and h[7] == 1 then
			detailedHouse(block, h)
		else
			simpleHouse(block, h)
		end
	end
	root:SetAttribute("Parts", created)
	if useMeshes then
		local report = Decor.report()
		root:SetAttribute("Decor", report)
		print(`[Mission01] district de Hautepierre, modèles Blender : {report}`)
	end
	return root
end

return District
