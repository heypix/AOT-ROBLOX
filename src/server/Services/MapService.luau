--!strict
-- Les secteurs sont conservés dans le lieu, hors de la cour de Trost.
local MapService = {}
local start = CFrame.identity
local spawns: { Vector3 } = {}
local posts: { CFrame } = {}

function MapService.selectSector(name: string): boolean
	local maps = workspace:FindFirstChild("TrostOperations")
	local map = maps and maps:FindFirstChild(name)
	local entry = map and map:FindFirstChild("MissionStart")
	local gates = map and map:FindFirstChild("TitanSpawns")
	local sites = map and map:FindFirstChild("Postes")
	if not entry or not entry:IsA("BasePart") or not gates or not sites then
		return false
	end
	local nextSpawns: { Vector3 } = {}
	for _, part in gates:GetChildren() do
		if part:IsA("BasePart") then
			table.insert(nextSpawns, part.Position)
		end
	end
	if #nextSpawns < 7 then
		return false
	end
	local nextPosts: { CFrame } = {}
	for i = 1, 4 do
		local part = sites:FindFirstChild("Poste" .. i)
		if not part or not part:IsA("BasePart") then
			return false
		end
		nextPosts[i] = part.CFrame * CFrame.new(0, part.Size.Y * 0.5, 0)
	end
	spawns = nextSpawns
	posts = nextPosts
	start = entry.CFrame * CFrame.new(0, entry.Size.Y * 0.5 + 4, 0)
	return true
end
function MapService.Init(_self: any)
	MapService.selectSector("Rempart")
end
function MapService.getMissionStart(): CFrame
	return start
end
function MapService.getTitanSpawns(): { Vector3 }
	return spawns
end
function MapService.getPost(i: number): CFrame
	return posts[i]
end
return MapService
