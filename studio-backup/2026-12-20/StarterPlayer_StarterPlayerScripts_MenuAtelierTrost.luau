--!strict
local player = game:GetService("Players").LocalPlayer
local remote = game:GetService("ReplicatedStorage"):WaitForChild("AtelierTrost") :: RemoteEvent
local selection = game:GetService("GuiService")
local gui = Instance.new("ScreenGui")
gui.Name="AtelierTrost"
gui.Enabled=false
gui.ResetOnSpawn=false
gui.DisplayOrder=20
gui.Parent=player:WaitForChild("PlayerGui")
local rgb=Color3.fromHex
local ivory="f3ebd7"
local gold="e3bf7e"
local function box(parent: Instance,x:number,y:number,w:number,h:number,color:string)
 local frame=Instance.new("Frame")
 frame.BorderSizePixel=0
 frame.BackgroundColor3=rgb(color)
 frame.Position=UDim2.fromOffset(x,y)
 frame.Size=UDim2.fromOffset(w,h)
 frame.Parent=parent
 return frame
end
local function label(parent: Instance, value:string,x:number,y:number,w:number,h:number,size:number,color:string)
 local t=Instance.new("TextLabel")
 t.Position=UDim2.fromOffset(x,y)
 t.Size=UDim2.fromOffset(w,h)
 t.BackgroundTransparency=1
 t.Font=Enum.Font.GothamMedium
 t.TextSize=size
 t.TextColor3=rgb(color)
 t.TextXAlignment=Enum.TextXAlignment.Left
 t.Text=value
 t.Parent=parent
 return t
end
local function button(parent: Instance, value:string,x:number,y:number,w:number,h:number)
 local b=Instance.new("TextButton")
 b.BackgroundColor3=rgb("35594f")
 b.BorderSizePixel=0
 b.Position=UDim2.fromOffset(x,y)
 b.Size=UDim2.fromOffset(w,h)
 b.Font=Enum.Font.GothamBold
 b.TextSize=23
 b.TextColor3=rgb(ivory)
 b.Text=value
 b.Parent=parent
 return b
end
local panel=box(gui,0,0,562,418,"172220")
panel.AnchorPoint=Vector2.new(.5,.5)
panel.Position=UDim2.fromScale(.5,.5)
local scale=Instance.new("UIScale")
scale.Parent=panel
local function resize()
 scale.Scale=math.min(1,(gui.AbsoluteSize.X-14)/562,(gui.AbsoluteSize.Y-14)/418)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
local rim=Instance.new("UIStroke")
rim.Color=rgb("ac9162")
rim.Thickness=1.6
rim.Parent=panel
box(panel,0,0,562,5,gold)
label(panel,"T R O S T     /     I N T E N D A N C E",26,18,390,20,12,gold)
local heading=label(panel,"Atelier d’équipement",25,39,423,46,36,ivory)
heading.Font=Enum.Font.Garamond
local close=button(panel,"×",495,23,42,42)
local credit=label(panel,"",25,86,380,24,16,gold)
label(panel,"NIVEAU",267,88,103,23,11,"a3b4ad")
local rows={}
local descriptors={{"Lames","coups",8,2},{"Réservoir","unités de gaz",100,20},{"Câbles","studs de portée",120,10}}
for i,spec in descriptors do
 local row=box(panel,24,119+(i-1)*80,514,72,"263631")
 label(row,tostring(spec[1]),16,9,214,25,19,ivory)
 local stat=label(row,"",16,36,215,23,15,"b6c8c0")
 local bars={}
 for k=1,3 do bars[k]=box(row,242+(k-1)*32,31,26,10,"42554f") end
 local less=button(row,"−",394,12,48,48)
 local more=button(row,"+",453,12,48,48)
 rows[i]={less=less,more=more,bars=bars,stat=stat}
 less.Activated:Connect(function() remote:FireServer(i,-1) end)
 more.Activated:Connect(function() remote:FireServer(i,1) end)
end
label(panel,"Essais libres   ·   Modifications valables pour cette session",26,370,516,28,14,"b6c8c0")
local function hide()
 gui.Enabled=false
 if selection.SelectedObject and selection.SelectedObject:IsDescendantOf(gui) then selection.SelectedObject=nil end
end
close.Activated:Connect(hide)
player.CharacterRemoving:Connect(hide)
remote.OnClientEvent:Connect(function(levels,position)
 local left=6-levels[1]-levels[2]-levels[3]
 credit.Text=string.format("%d / 6 points disponibles",left)
 for i,row in rows do
  local info=descriptors[i]
  row.stat.Text=tostring((info[3] :: number)+(info[4] :: number)*levels[i]).." "..tostring(info[2])
  for k,bar in row.bars do bar.BackgroundColor3=rgb(k<=levels[i] and gold or "42554f") end
  for _,b in {row.less,row.more} do
   local ok=if b==row.less then levels[i]>0 else left>0 and levels[i]<3
   b.Interactable=ok
   b.BackgroundColor3=rgb(ok and "416d5d" or "2f433c")
   b.TextColor3=rgb(ok and ivory or "768981")
  end
 end
 if gui.Enabled then return end
 gui.Enabled=true
 resize()
 if game:GetService("UserInputService").PreferredInput==Enum.PreferredInput.Gamepad then selection.SelectedObject=close end
 while gui.Enabled do
  local char=player.Character
  if not char or (char:GetPivot().Position-position).Magnitude>14 then hide() return end
  task.wait(.2)
 end
end)