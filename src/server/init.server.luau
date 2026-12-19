--!strict
-- Точка входа (server). Двухфазный запуск серверных систем:
-- сначала init() у всех модулей в Systems, затем start().

local folder = script:FindFirstChild("Systems")

local loaded: { [string]: any } = {}
if folder then
	for _, child in folder:GetChildren() do
		if child:IsA("ModuleScript") then
			loaded[child.Name] = (require :: any)(child)
		end
	end
end

for _, system in loaded do
	if typeof(system.init) == "function" then
		system.init()
	end
end

for _, system in loaded do
	if typeof(system.start) == "function" then
		task.spawn(system.start)
	end
end

print("[roblox-kids-mode] server started")
