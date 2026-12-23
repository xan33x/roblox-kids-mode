--!strict
-- Ветер: трава, кусты и лианы (тег Sway, Game/Nature) чуть качаются. Двигаются только растения
-- рядом с камерой, все одним вызовом BulkMoveTo; дальние стоят.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Nature = {}

local RANGE = 75 -- дальше камеры не качаем
local MOST = 40 -- больше растений разом не двигаем
local STEP = 1 / 30
local LOOK = 0.7 -- секунд между поисками ближних

type Plant = { part: BasePart, rest: CFrame, root: Vector3, phase: number, swing: number }

local plants: { [Instance]: Plant } = {}

local function add(part: Instance)
	local root = part:GetAttribute("Root") -- корень или кромка, с которой висит лиана
	if not part:IsA("BasePart") or typeof(root) ~= "Vector3" then
		return
	end
	plants[part] = {
		part = part,
		rest = part.CFrame,
		root = root,
		phase = root.X * 0.21 + root.Z * 0.17, -- волна идёт по поляне
		swing = if part.Size.Y > 9 then 0.025 else 0.05, -- длинные лианы — слабее
	}
end

function Nature.start()
	for _, part in CollectionService:GetTagged("Sway") do
		add(part)
	end
	CollectionService:GetInstanceAddedSignal("Sway"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Sway"):Connect(function(part)
		plants[part] = nil
	end)

	local near: { Plant } = {}
	local parts: { BasePart }, frames: { CFrame } = {}, {}
	local since, looked, clock = 0, LOOK, 0
	RunService.Heartbeat:Connect(function(dt: number)
		since += dt
		looked += dt
		clock += dt
		if since < STEP then
			return
		end
		since = 0
		if looked >= LOOK then
			looked = 0
			table.clear(near)
			table.clear(parts)
			table.clear(frames)
			local eye = workspace.CurrentCamera.CFrame.Position
			for _, plant in plants do
				if #near >= MOST then
					break
				elseif (plant.root - eye).Magnitude < RANGE then
					table.insert(near, plant)
					table.insert(parts, plant.part)
				end
			end
		end
		if #near == 0 then
			return
		end
		local gust = 0.65 + 0.35 * math.sin(clock * 0.5)
		for i, plant in near do
			local t = clock * 1.7 + plant.phase
			local bend = CFrame.Angles(
				math.sin(t) * plant.swing * gust,
				0,
				math.cos(t * 0.77 + 1.3) * plant.swing * gust
			)
			frames[i] = CFrame.new(plant.root) * bend * CFrame.new(-plant.root) * plant.rest
		end
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return Nature
