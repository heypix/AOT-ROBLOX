--!strict
-- Équipement ODM visuel (fourni par Merlin : ODM_Roblox.fbx + script ODM_AutoFit).
-- Adapté en Service Rojo : s'applique aux joueurs ET aux PNJ d'escouade.
--
-- Le modèle 3D n'est pas dans Rojo (un FBX doit être importé dans Studio) :
-- importer ODM_Roblox.fbx (No Rig, Studs, sans Merge Meshes) et placer le modèle
-- dans ServerStorage sous le nom "ODM_Roblox". Voir docs/tech/odm-equipement.md.
-- Sans ce modèle, des blocs de remplacement aux mêmes tailles sont utilisés.
--
-- Les pièces suivent les membres (WeldConstraint), sans collision ni masse,
-- et sont recalculées quand la taille des membres change.
-- Attributs facultatifs sur le personnage : ODMEnabled, ODMBlades, ODMWaistFit, ODMThighFit.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Tags = require(ReplicatedStorage.Shared.Modules.Tags)

type LimbKey = "Waist" | "LeftLeg" | "RightLeg" | "LeftHand" | "RightHand"
type Piece = { limb: LimbKey, offset: Vector3, size: Vector3 }
-- part : membre auquel on soude ; base : repère de départ dans l'espace de ce membre.
type Frame = { part: BasePart, base: CFrame, anchor: Vector3, scale: Vector3 }

local TEMPLATE_NAME = "ODM_Roblox"
local EQUIPPED_NAME = "ODM_Equipped"
local REFRESH_DELAY = 0.08
local FIT_MIN, FIT_MAX = 0.8, 1.5
-- Boîtiers et bonbonnes : soudés au bassin (ils ne balancent plus avec les jambes),
-- remontés vers la hanche et inclinés, l'arrière vers le bas (référence de Merlin, 19/12).
local CASE_LIFT = 0.35 -- en fraction de la hauteur de la cuisse
local CASE_TILT = math.rad(15)
local FALLBACK_COLOR = Color3.fromRGB(110, 110, 115)
local FALLBACK_BLADE_COLOR = Color3.fromRGB(200, 205, 215)

-- Centres et tailles des maillages du FBX, en studs, relatifs au membre (axes Roblox).
local LAYOUT: { [string]: Piece } = {
	ODM_Belt = {
		limb = "Waist",
		offset = Vector3.new(0, 0.007234, 0.013694),
		size = Vector3.new(2.379532, 0.353598, 1.508449),
	},
	ODM_Case_R = {
		limb = "RightLeg",
		offset = Vector3.new(0.307967, -0.190413, 0.676087),
		size = Vector3.new(1.59637, 1.456611, 3.09921),
	},
	ODM_Tank_R = {
		limb = "RightLeg",
		offset = Vector3.new(0.834782, 0.063281, 0.821654),
		size = Vector3.new(0.337826, 0.959999, 2.880701),
	},
	ODM_Spare_R = {
		limb = "RightLeg",
		offset = Vector3.new(0.834782, -0.262802, 0.565944),
		size = Vector3.new(0.293914, 0.907203, 3.136456),
	},
	ODM_Case_L = {
		limb = "LeftLeg",
		offset = Vector3.new(-0.307967, -0.190413, 0.676086),
		size = Vector3.new(1.59637, 1.456611, 3.09921),
	},
	ODM_Tank_L = {
		limb = "LeftLeg",
		offset = Vector3.new(-0.834783, 0.063281, 0.821654),
		size = Vector3.new(0.337826, 0.959999, 2.880701),
	},
	ODM_Spare_L = {
		limb = "LeftLeg",
		offset = Vector3.new(-0.834783, -0.262802, 0.565943),
		size = Vector3.new(0.293914, 0.907203, 3.136456),
	},
	ODM_Drive = {
		limb = "Waist",
		offset = Vector3.new(0, 0.003574, 0.885089),
		size = Vector3.new(0.969565, 0.623577, 0.6267),
	},
	ODM_Reel_R = {
		limb = "Waist",
		offset = Vector3.new(0.513261, 0.062222, 0.844869),
		size = Vector3.new(0.656603, 0.710309, 0.709793),
	},
	ODM_Reel_L = {
		limb = "Waist",
		offset = Vector3.new(-0.513262, 0.062222, 0.844869),
		size = Vector3.new(0.656603, 0.710309, 0.709793),
	},
	ODM_Launcher_R = {
		limb = "Waist",
		offset = Vector3.new(0.789588, -0.008696, -0.838621),
		size = Vector3.new(0.375197, 0.365217, 0.604684),
	},
	ODM_Hook_R = {
		limb = "Waist",
		offset = Vector3.new(0.867555, 0.008696, -1.264734),
		size = Vector3.new(0.109903, 0.108833, 0.274936),
	},
	ODM_Launcher_L = {
		limb = "Waist",
		offset = Vector3.new(-0.789588, -0.008696, -0.838621),
		size = Vector3.new(0.375197, 0.365217, 0.604684),
	},
	ODM_Hook_L = {
		limb = "Waist",
		offset = Vector3.new(-0.867555, 0.008696, -1.264734),
		size = Vector3.new(0.109903, 0.108833, 0.274936),
	},
	ODM_Grip_R = {
		limb = "RightHand",
		offset = Vector3.new(0.09031, -0.144781, -0.281282),
		size = Vector3.new(0.356459, 0.600596, 0.968729),
	},
	ODM_Blade_R = {
		limb = "RightHand",
		offset = Vector3.new(0.471691, -0.336061, -2.318874),
		size = Vector3.new(0.709164, 0.744308, 3.526108),
	},
	ODM_Grip_L = {
		limb = "LeftHand",
		offset = Vector3.new(-0.09031, -0.144781, -0.281282),
		size = Vector3.new(0.356459, 0.600596, 0.968729),
	},
	ODM_Blade_L = {
		limb = "LeftHand",
		offset = Vector3.new(-0.47169, -0.336061, -2.318874),
		size = Vector3.new(0.709162, 0.744308, 3.526107),
	},
}

local ODMGearService = {}

local sources: { [string]: MeshPart } = {}
local hasTemplate = false
-- Rotation à appliquer aux maillages importés. L'importateur de Studio peut tourner le FBX
-- de 180° autour de Y (constaté le 19/12 : pièces « _R » à gauche, lanceurs à l'arrière).
-- On la déduit de la position du lanceur droit par rapport à la ceinture dans le modèle importé.
local meshRotation = CFrame.identity
local followed: { [Model]: () -> () } = {} -- personnage -> demande de recalcul

local function loadTemplate()
	local template = ServerStorage:FindFirstChild(TEMPLATE_NAME)
	if not template then
		warn(`[ODMGear] modèle {TEMPLATE_NAME} absent de ServerStorage : blocs de remplacement utilisés`)
		return
	end
	for _, node in template:GetDescendants() do
		if node:IsA("MeshPart") then
			local key = node.Name:match("ODM_%a+_[LR]") or node.Name:match("ODM_%a+")
			if key and LAYOUT[key] then
				sources[key] = node
			end
		end
	end
	for key in LAYOUT do
		if not sources[key] then
			warn(`[ODMGear] pièce absente : {key}. Réimporte le FBX sans fusionner les maillages.`)
		end
	end
	hasTemplate = true

	-- Dans LAYOUT, le lanceur droit est à droite (+X) et devant (-Z) de la ceinture.
	-- Si le modèle importé le place à gauche et derrière, il a été tourné de 180° autour de Y.
	local belt, launcher = sources.ODM_Belt, sources.ODM_Launcher_R
	if belt and launcher then
		local relative = belt.CFrame:PointToObjectSpace(launcher.Position)
		if relative.X < 0 and relative.Z > 0 then
			meshRotation = CFrame.Angles(0, math.pi, 0)
		end
	end
end

local function fitValue(character: Model, name: string): number
	local value = character:GetAttribute(name)
	return if typeof(value) == "number" and value == value then math.clamp(value, FIT_MIN, FIT_MAX) else 1
end

local function makePiece(name: string): BasePart?
	local source = sources[name]
	if source then
		local mesh = source:Clone()
		for _, child in mesh:GetChildren() do
			if not (child:IsA("SurfaceAppearance") or child:IsA("Texture") or child:IsA("Decal")) then
				child:Destroy()
			end
		end
		return mesh
	end
	if hasTemplate then
		return nil -- pièce manquante dans le modèle importé : on la saute
	end
	local block = Instance.new("Part")
	block.Material = Enum.Material.Metal
	block.Color = if name:match("Blade") then FALLBACK_BLADE_COLOR else FALLBACK_COLOR
	return block
end

local function mount(parent: Model, name: string, frame: Frame, offset: Vector3, size: Vector3)
	local limb = frame.part
	local piece = makePiece(name)
	if not piece then
		return
	end
	piece.Name = name
	piece.Anchored = false
	piece.CanCollide = false
	piece.CanTouch = false
	piece.CanQuery = false -- les grappins et coups ne visent pas l'équipement
	piece.Massless = true
	piece.Size = size
	piece.CFrame = limb.CFrame
		* frame.base
		* CFrame.new(offset)
		* (if sources[name] then meshRotation else CFrame.identity)
	local weld = Instance.new("WeldConstraint")
	weld.Name = "ODM_Mount"
	weld.Part0 = limb
	weld.Part1 = piece
	weld.Parent = piece
	piece.Parent = parent
end

local function findPart(character: Model, name: string): BasePart?
	local part = character:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

-- Position de repos de la cuisse dans le repère du bassin, d'après l'articulation de la hanche.
local function restLegFrame(character: Model, waist: BasePart, leg: BasePart): CFrame
	for _, joint in character:GetDescendants() do
		if joint:IsA("Motor6D") and joint.Part1 == leg and joint.Part0 == waist then
			return joint.C0 * joint.C1:Inverse()
		end
	end
	local rest: CFrame = waist.CFrame:ToObjectSpace(leg.CFrame)
	return rest
end

-- Calcule les repères (membre, point d'ancrage, échelle) pour le personnage.
local function computeFrames(
	character: Model,
	humanoid: Humanoid,
	observe: (Instance, string) -> ()
): { [LimbKey]: Frame }?
	local classic = humanoid.RigType == Enum.HumanoidRigType.R6
	local waist = findPart(character, if classic then "Torso" else "LowerTorso")
	if not waist then
		return nil
	end
	observe(waist, "Size")
	local size = waist.Size
	local width, depth = size.X / 2, size.Z
	local waistFit = fitValue(character, Tags.ATTR_ODM_WAIST_FIT)
	local thighFit = fitValue(character, Tags.ATTR_ODM_THIGH_FIT)
	local torso = if classic then nil else findPart(character, "UpperTorso")
	if torso then
		observe(torso, "Size")
	end
	local height = if classic then size.Y / 2 else (size.Y + (if torso then torso.Size.Y else 1.45 * width)) / 2
	local scale = (width + depth + height) / 3

	local frames: { [LimbKey]: Frame } = {
		Waist = {
			part = waist,
			base = CFrame.identity,
			anchor = Vector3.new(0, if classic then -size.Y * 0.37 else 0, 0),
			scale = Vector3.new(width * waistFit, height, depth * waistFit),
		},
	}
	local bladesShown = character:GetAttribute(Tags.ATTR_ODM_BLADES) ~= false
		and not character:FindFirstChildOfClass("Tool")
	for _, side in { "Left", "Right" } do
		local leg = findPart(character, side .. (if classic then " Leg" else "UpperLeg"))
		if leg then
			observe(leg, "Size")
			local legSize = leg.Size
			local legAnchor = Vector3.new(0, (if classic then 0.19 else 0) * legSize.Y + CASE_LIFT * legSize.Y, 0)
			frames[(side .. "Leg") :: LimbKey] = {
				part = waist,
				base = restLegFrame(character, waist, leg) * CFrame.new(legAnchor) * CFrame.Angles(CASE_TILT, 0, 0),
				anchor = Vector3.zero,
				scale = Vector3.new(
					legSize.X * thighFit,
					legSize.Y / (if classic then 2 else 1.2),
					legSize.Z * thighFit
				),
			}
		end
		local hand = findPart(character, side .. (if classic then " Arm" else "Hand"))
		if bladesShown and hand then
			observe(hand, "Size")
			local anchor = if classic then Vector3.new(0, -hand.Size.Y * 0.37, 0) else Vector3.zero
			local grip = hand:FindFirstChild(side .. "GripAttachment")
			if grip and grip:IsA("Attachment") then
				observe(grip, "CFrame")
				anchor = grip.Position
			end
			frames[(side .. "Hand") :: LimbKey] =
				{ part = hand, base = CFrame.identity, anchor = anchor, scale = Vector3.one * scale }
		end
	end
	return frames
end

-- Équipe un personnage (joueur ou PNJ) et le suit jusqu'à sa destruction.
-- Rappeler equip sur un personnage déjà suivi force un recalcul.
function ODMGearService.equip(character: Model)
	local existing = followed[character]
	if existing then
		existing()
		return
	end

	local connections: { RBXScriptConnection } = {}
	local watched: { [Instance]: boolean } = {}
	local pending = false
	local stopped = false
	local current: Model? = nil
	local queue: () -> ()

	local function on(signal: RBXScriptSignal, callback: (...any) -> ())
		table.insert(connections, signal:Connect(callback))
	end
	local function clear()
		if current then
			current:Destroy()
			current = nil
		end
	end
	local function stop()
		if stopped then
			return
		end
		stopped = true
		followed[character] = nil
		for _, connection in connections do
			connection:Disconnect()
		end
		clear()
	end
	local function observe(instance: Instance, property: string)
		if not watched[instance] then
			watched[instance] = true
			on(instance:GetPropertyChangedSignal(property), queue)
		end
	end
	local function refresh()
		pending = false
		if stopped or not character.Parent then
			return
		end
		if character:GetAttribute(Tags.ATTR_ODM_ENABLED) == false then
			clear()
			return
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		local frames = computeFrames(character, humanoid, observe)
		if not frames then
			clear()
			return
		end
		local model = Instance.new("Model")
		model.Name = EQUIPPED_NAME
		for name, piece in LAYOUT do
			local frame = frames[piece.limb]
			if frame then
				mount(model, name, frame, frame.anchor + piece.offset * frame.scale, piece.size * frame.scale)
			end
		end
		clear()
		current = model
		model.Parent = character
	end
	queue = function()
		if not pending and not stopped then
			pending = true
			task.delay(REFRESH_DELAY, refresh)
		end
	end
	followed[character] = queue

	local function changed(item: Instance)
		if item:IsA("BasePart") or item:IsA("Tool") or item:IsA("Humanoid") then
			queue()
		end
	end
	on(character.ChildAdded, changed)
	on(character.ChildRemoved, changed)
	on(character.DescendantAdded, function(item: Instance)
		if item:IsA("Attachment") and item.Name:match("GripAttachment$") then
			queue()
		end
	end)
	for _, name in { Tags.ATTR_ODM_ENABLED, Tags.ATTR_ODM_BLADES, Tags.ATTR_ODM_WAIST_FIT, Tags.ATTR_ODM_THIGH_FIT } do
		on(character:GetAttributeChangedSignal(name), queue)
	end
	on(character.Destroying, stop)
	on(character.AncestryChanged, function()
		if not character.Parent then
			stop()
		end
	end)
	queue()
end

local function bindPlayer(player: Player)
	player.CharacterAdded:Connect(ODMGearService.equip)
	-- L'apparence de l'avatar (taille, vêtements) arrive après : on recalcule.
	player.CharacterAppearanceLoaded:Connect(ODMGearService.equip)
	if player.Character then
		ODMGearService.equip(player.Character)
	end
end

function ODMGearService.Init(_self: any)
	loadTemplate()
end

function ODMGearService.Start(_self: any)
	Players.PlayerAdded:Connect(bindPlayer)
	for _, player in Players:GetPlayers() do
		bindPlayer(player)
	end
end

return ODMGearService
