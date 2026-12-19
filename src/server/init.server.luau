--!strict
-- Amorce serveur : charge chaque Service, appelle Init puis Start.

type Lifecycle = { Init: ((any) -> ())?, Start: ((any) -> ())? }

local services: { Lifecycle } = {}
for _, child in script:WaitForChild("Services"):GetChildren() do
	if child:IsA("ModuleScript") then
		local service: Lifecycle = (require :: any)(child)
		table.insert(services, service)
	end
end

for _, service in services do
	if service.Init then
		service.Init(service)
	end
end
for _, service in services do
	if service.Start then
		task.spawn(service.Start, service)
	end
end
