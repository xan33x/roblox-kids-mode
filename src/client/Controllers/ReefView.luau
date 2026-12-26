--!strict
-- Далёкий риф не рисуем: сквозь густую воду (Controllers/SeaView) его не видно, а телефон тратил бы
-- на него половину кадра. Риф ставит server/Game/Reef; здесь — только что из него видно сейчас.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ReefView = {}

local UNDER, ABOVE = 88, 64 -- докуда видно под водой и с берега
local MARGIN = 6 -- чтобы на границе ничего не мигало
local EVERY = 0.2

type Item = { at: Vector3, parts: { BasePart }, hidden: boolean }

function ReefView.start()
	local reef = workspace:WaitForChild("Harbor"):WaitForChild("Reef")
	local items: { [Model]: Item } = {}
	local function add(inst: Instance)
		if not inst:IsA("Model") then
			return
		end
		local parts = {}
		for _, part in inst:GetDescendants() do
			if part:IsA("BasePart") then
				table.insert(parts, part)
			end
		end
		items[inst] = { at = inst:GetPivot().Position, parts = parts, hidden = false }
	end
	for _, inst in reef:GetChildren() do
		add(inst)
	end
	reef.ChildAdded:Connect(add)
	reef.ChildRemoved:Connect(function(inst)
		items[inst :: any] = nil
	end)
	while true do
		local camera = workspace.CurrentCamera
		local eye = camera.CFrame.Position
		local reach = if eye.Y < Config.Harbor.WaterLevel then UNDER else ABOVE
		for _, item in items do
			local far = (item.at - eye).Magnitude
			local hide = far > reach + (if item.hidden then 0 else MARGIN)
			if hide ~= item.hidden then
				item.hidden = hide
				for _, part in item.parts do
					part.LocalTransparencyModifier = if hide then 1 else 0
				end
			end
		end
		task.wait(EVERY)
	end
end

return ReefView
