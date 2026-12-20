--!strict
-- Déclaration unique des remotes. Le serveur les crée, le client les attend.
-- Chaque ajout ici = une ligne dans docs/tech/remotes.md.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EVENT_NAMES = {
	"GrappleFire", -- client -> serveur : (side, part, worldPoint)
	"GrappleRelease", -- client -> serveur : (side)
	"GrappleBreak", -- serveur -> client : (side) le serveur coupe un câble
	"BoostState", -- client -> serveur : (active)
	"RequestSlash", -- client -> serveur : (titan)
	"SlashResult", -- serveur -> client : (damage, killed)
	"BladeAction", -- client -> serveur : ("toggle") sortir/rentrer | ("eject") jeter les lames usées [touche R]
	"SquadOrder", -- client -> serveur : ("Follow") | ("Attack", titan?) | ("Move", position: Vector3) [clic molette]
	"MissionRequest", -- client -> serveur : (action, missionId?)
	"MissionEvent", -- serveur -> client : (kind, payload)
	"ScenarioEvent", -- serveur -> client : (cue, data) mission scénarisée (cinématiques, objectifs, musique)
	"ScenarioRequest", -- client -> serveur : (action, name) « CinematicDone » / « Skip »
}

local folder: Folder
if RunService:IsServer() then
	folder = Instance.new("Folder")
	folder.Name = "Remotes"
	for _, name in EVENT_NAMES do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
else
	folder = ReplicatedStorage:WaitForChild("Remotes") :: Folder
end

local Remotes = {}

function Remotes.get(name: string): RemoteEvent
	return folder:WaitForChild(name) :: RemoteEvent
end

return Remotes
