--!strict
-- Atelier du QG. Les niveaux sont conservés jusqu'à la déconnexion.
local Players = game:GetService("Players")
local remote = game:GetService("ReplicatedStorage"):WaitForChild("AtelierTrost") :: RemoteEvent
local counter = workspace:WaitForChild("QG_Trost"):WaitForChild("Atelier"):WaitForChild("Comptoir") :: BasePart
local prompt = counter:WaitForChild("Ameliorer") :: ProximityPrompt
type Profile = {levels: {number}, last: number, opened: boolean}
local profiles: {[Player]: Profile} = {}

local function equipment(player: Player, levels: {number})
 local character = player.Character
 local waist = character and character:FindFirstChild("HumanoidRootPart")
 if not character or not waist or not waist:IsA("BasePart") then return end
 local old = character:FindFirstChild("HarnaisTrost")
 if old then old:Destroy() end
 if levels[1]+levels[2]+levels[3] == 0 then return end
 local rig = Instance.new("Model")
 rig.Name = "HarnaisTrost"
 local charcoal = Color3.fromRGB(49,50,53)
 local steel = Color3.fromRGB(152,165,169)
 local brass = Color3.fromRGB(215,168,88)
 local function piece(name: string, pose: CFrame, size: Vector3, color: Color3, round: boolean?)
  local p = Instance.new("Part")
  p.Name = name
  p.Size = size
  p.Color = color
  p.Material = Enum.Material.Metal
  if round then p.Shape = Enum.PartType.Cylinder end
  p.CanCollide = false
  p.CanQuery = false
  p.CanTouch = false
  p.Massless = true
  p.CFrame = waist.CFrame * pose
  local join = Instance.new("WeldConstraint")
  join.Part0 = waist
  join.Part1 = p
  join.Parent = p
  p.Parent = rig
 end
 local v, c = Vector3.new, CFrame.new
 for _, side in {-1,1} do
  local hip = c(side*1.12,-.98,.17)*CFrame.Angles(.15,0,0)
  piece("Fourreau",hip,v(.43,.58,2.1),charcoal)
  piece("Plaque",hip*c(.23*side,0,0),v(.065,.43,1.98),steel)
  piece("Bouteille",hip*c(0,.44,0)*CFrame.Angles(0,math.pi/2,0),v(1.63+.15*levels[2],.38,.38),steel,true)
  piece("Dévidoir",hip*c(.25*side,.29,.69),v(.18,.56,.56),charcoal,true)
  piece("Axe",hip*c(.36*side,.29,.69),v(.1,.17+.08*levels[3],.17+.08*levels[3]),brass,true)
  for j=1,levels[1] do piece("Lame",hip*c(.27*side,-.21+j*.1,-.28),v(.06,.046,1.21),brass) end
  for j=1,levels[2] do piece("Frette",hip*c(0,.44,.84-j*.35)*CFrame.Angles(0,math.pi/2,0),v(.05,.4,.4),brass,true) end
 end
 rig.Parent = character
end

local function apply(player: Player, levels: {number})
 player:SetAttribute("TrostBladeDurability",8+2*levels[1])
 player:SetAttribute("TrostGasCapacity",100+20*levels[2])
 player:SetAttribute("TrostGrappleRange",120+10*levels[3])
 equipment(player,levels)
end

local function nearby(player: Player): boolean
 local char = player.Character
 local body = char and char:FindFirstChild("HumanoidRootPart")
 local hp = char and char:FindFirstChildOfClass("Humanoid")
 return body ~= nil and body:IsA("BasePart") and hp ~= nil and hp.Health > 0
  and (body.Position-counter.Position).Magnitude <= 14
end
local function init(player: Player)
 if profiles[player] then return end
 local p: Profile = {levels={0,0,0},last=0,opened=false}
 profiles[player]=p
 apply(player,p.levels)
 player.CharacterAdded:Connect(function(char)
  p.opened=false
  if char:WaitForChild("HumanoidRootPart",8) and char==player.Character then equipment(player,p.levels) end
 end)
end
Players.PlayerAdded:Connect(init)
Players.PlayerRemoving:Connect(function(player) profiles[player]=nil end)
for _,player in Players:GetPlayers() do init(player) end
prompt.Triggered:Connect(function(player)
 local p=profiles[player]
 if not p or not nearby(player) or not prompt.Enabled then return end
 p.opened=true
 remote:FireClient(player,p.levels,counter.Position)
end)
remote.OnServerEvent:Connect(function(player: Player, index: any, delta: any)
 local p=profiles[player]
 if not p or not p.opened or os.clock()-p.last < .075 then return end
 p.last=os.clock()
 if not nearby(player) then p.opened=false return end
 if index ~= 1 and index ~= 2 and index ~= 3 then return end
 if delta~=1 and delta~=-1 then return end
 local l=p.levels
 if l[index]+delta<0 or l[index]+delta>3 or l[1]+l[2]+l[3]+delta>6 then return end
 l[index]+=delta
 apply(player,l)
 remote:FireClient(player,l,counter.Position)
end)