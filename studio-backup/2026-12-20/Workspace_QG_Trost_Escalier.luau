--!strict
local Flight = {}
Flight.Attributes = { Marches = 48 }
function Flight.OnGenerate(params, targetContainer)
 local n = math.clamp(math.floor(params.Attributes.Marches), 3, 140)
 local size = params.Size
 for i = 1, n do
  params:Pause()
  local h = size.Y * i / n
  local p = Instance.new("Part")
  p.Name = "Marche"
  p.Anchored = true
  p.CanTouch = false
  p.Material = Enum.Material.Limestone
  p.Color = if i % 4 == 0 then Color3.fromRGB(182,166,145) else Color3.fromRGB(193,175,149)
  p.Size = Vector3.new(size.X, h, size.Z / n)
  p.CFrame = CFrame.new(0,(h-size.Y)*.5,size.Z*(.5-(i-.5)/n))
  p.Parent = targetContainer
 end
end
return Flight