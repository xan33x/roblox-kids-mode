--!strict
-- Точка входа (client). Двухфазный запуск клиентских контроллеров:
-- сначала init() у всех модулей в Controllers, затем start().

local folder = script:FindFirstChild("Controllers")

local loaded: { [string]: any } = {}
if folder then
	for _, child in folder:GetChildren() do
		if child:IsA("ModuleScript") then
			loaded[child.Name] = (require :: any)(child)
		end
	end
end

for _, controller in loaded do
	if typeof(controller.init) == "function" then
		controller.init()
	end
end

for _, controller in loaded do
	if typeof(controller.start) == "function" then
		task.spawn(controller.start)
	end
end

print("[roblox-kids-mode] client started")
