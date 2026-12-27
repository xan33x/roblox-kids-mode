--!strict
-- Песок у воды: по нему клиент катит волны (Controllers/Surf) и водит крабов (Controllers/Crab).
-- Высоты замерены в Studio: рельеф пляжа (Game/Bay.shore) по x одинаков.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local H = require(ReplicatedStorage.Shared.Config).Harbor

local Beach = {}

Beach.SLOPE = 0.146 -- подъём песка от воды к суше, студов на студ

local FROM, STEP = -16, 2
local HEIGHTS = { 1.48, 1.41, 1.34, 1.11, 0.88, 0.58, 0.28, 0 } -- при z = FROM, FROM + STEP …

-- Высота песка в точке z (вода — в H.ShoreZ).
function Beach.height(z: number): number
	local t = (z - FROM) / STEP
	if t <= 0 then
		return H.LandHeight
	elseif t >= #HEIGHTS - 1 then
		return H.WaterLevel - (z - H.ShoreZ) * Beach.SLOPE
	end
	local i = math.floor(t)
	return HEIGHTS[i + 1] + (HEIGHTS[i + 2] - HEIGHTS[i + 1]) * (t - i)
end

return Beach
