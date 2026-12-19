--!strict
-- Amorce client : charge chaque Controller, appelle Init puis Start.

type Lifecycle = { Init: ((any) -> ())?, Start: ((any) -> ())? }

local controllers: { Lifecycle } = {}
for _, child in script:WaitForChild("Controllers"):GetChildren() do
	if child:IsA("ModuleScript") then
		local controller: Lifecycle = (require :: any)(child)
		table.insert(controllers, controller)
	end
end

for _, controller in controllers do
	if controller.Init then
		controller.Init(controller)
	end
end
for _, controller in controllers do
	if controller.Start then
		task.spawn(controller.Start, controller)
	end
end
