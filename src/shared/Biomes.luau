--!strict
-- Барьеры между биомами: где стоят и какой уровень кроссовок нужен в точке поля.
-- Общий для карты (World), сервера (проверка доступа) и клиента (твёрдые стены),
-- чтобы все считали одинаково.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local Biomes = {}

-- Барьер стоит на 1 стад перед передней границей зоны.
function Biomes.barrierZ(zc: Types.ZoneConfig): number
	return zc.z - zc.depth / 2 - 1
end

-- Какой уровень кроссовок нужен, чтобы стоять в точке с координатой z:
-- наибольшее требование среди барьеров, которые уже позади.
function Biomes.requiredLevelAt(z: number): number
	local need = 0
	for _, zc in Config.Zones do
		if zc.minSpeedLevel > 0 and z >= Biomes.barrierZ(zc) then
			need = math.max(need, zc.minSpeedLevel)
		end
	end
	return need
end

-- z первого барьера, которому уровня level не хватает, или nil, если открыто всё.
function Biomes.firstClosedBarrierZ(level: number): number?
	local best: number? = nil
	for _, zc in Config.Zones do
		if zc.minSpeedLevel > level then
			local z = Biomes.barrierZ(zc)
			if not best or z < best then
				best = z
			end
		end
	end
	return best
end

-- Номер зоны, внутри которой точка z (без промежутков между зонами), или nil.
function Biomes.zoneIndexAt(z: number): number?
	for zi, zc in Config.Zones do
		if math.abs(z - zc.z) <= zc.depth / 2 then
			return zi
		end
	end
	return nil
end

return Biomes
