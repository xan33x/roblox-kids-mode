--!strict
-- Формулы рыбалки без побочных эффектов: тайминг, дальность, зона, слой, удача,
-- розыгрыш редкости, размера и мутации, доход. Сервер ими считает результат,
-- клиент — подсказки на экране. Случайность приходит снаружи (Random), чтобы
-- формулы можно было проверить.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local Fishing = {}

-- Высота полосы силы (0..1) через hold секунд после нажатия: вверх, потом вниз.
function Fishing.barPhase(hold: number): number
	local t = (hold % Config.Cast.BarPeriod) / Config.Cast.BarPeriod
	return if t < 0.5 then t * 2 else (1 - t) * 2
end

-- Оценка тайминга по высоте полосы; уровень Прицела опускает порог PERFECT.
function Fishing.timing(phase: number, aimLevel: number): string
	local cast = Config.Cast
	local perfect = cast.Perfect - aimLevel * Config.Parts.AimPerLevel
	if phase >= cast.FramePerfect then
		return "frame"
	elseif phase >= perfect then
		return "perfect"
	elseif phase >= cast.Good then
		return "good"
	end
	return "normal"
end

function Fishing.rod(tier: number): typeof(Config.Rods[1])
	return Config.Rods[math.clamp(tier, 1, #Config.Rods)]
end

-- Дальность заброса в метрах.
function Fishing.distance(
	strength: number,
	rodTier: number,
	handleLevel: number,
	timing: string
): number
	local rod = Fishing.rod(rodTier)
	local handle = 1 + handleLevel * Config.Parts.HandlePerLevel
	return strength * rod.distance * handle * Config.Cast.Bonus[timing]
end

-- Номер зоны по дальности: самая дальняя, до которой долетел.
function Fishing.zoneFor(distance: number): number
	local index = 1
	for i, zone in Config.Zones do
		if distance >= zone.distance then
			index = i
		end
	end
	return index
end

-- Сколько слоёв глубины открывает уровень лески (1 — только поверхность).
function Fishing.maxLayer(lineLevel: number): number
	return Config.Parts.LineLayers[math.clamp(lineLevel, 0, Config.Parts.MaxLevel)] or 1
end

-- Время погружения: в первых зонах почти мгновенно, дальше по числу слоёв.
function Fishing.sinkTime(zone: number, layers: number): number
	local sink = Config.Sink
	if zone <= sink.FastZones then
		return sink.FastTime
	end
	return sink.MinTime + (sink.MaxTime - sink.MinTime) * (layers - 1) / (#Config.Layers - 1)
end

-- Веса редкостей с учётом удачи: удача умножает всё от Rare и выше.
-- minIndex отрезает редкости ниже (светящаяся тень — от Epic).
function Fishing.rarityWeights(luck: number, minIndex: number?): { number }
	local weights = {}
	for i, rarity in Config.Rarities do
		local w = rarity.weight * (if i >= 3 then luck else 1)
		weights[i] = if minIndex and i < minIndex then 0 else w
	end
	return weights
end

local function pick(weights: { number }, roll: number): (number, number)
	local total = 0
	for _, w in weights do
		total += w
	end
	local x = roll * total
	for i, w in weights do
		if w > 0 then
			x -= w
			if x <= 0 then
				return i, w / total
			end
		end
	end
	return #weights, weights[#weights] / total
end

-- Индекс редкости и её вероятность (для «1 из N»).
function Fishing.rollRarity(rng: Random, luck: number, minIndex: number?): (number, number)
	return pick(Fishing.rarityWeights(luck, minIndex), rng:NextNumber())
end

function Fishing.rollSize(rng: Random): number
	local weights = {}
	for i, size in Config.Sizes do
		weights[i] = size.weight
	end
	return (pick(weights, rng:NextNumber()))
end

-- Мутация или nil. Проверяем от самой редкой, «Бездна» только в нижнем слое.
function Fishing.rollMutation(rng: Random, layer: number): string?
	local layerId = Config.Layers[layer].id
	for i = #Config.Mutations, 1, -1 do
		local mutation = Config.Mutations[i]
		if
			(mutation.onlyLayer == nil or mutation.onlyLayer == layerId)
			and rng:NextNumber() < 1 / mutation.oneIn
		then
			return mutation.id
		end
	end
	return nil
end

-- Рыба зоны с данной редкостью.
function Fishing.fishFor(zone: number, rarityIndex: number): Types.Fish
	local zoneId = Config.Zones[zone].id
	local rarityId = Config.Rarities[rarityIndex].id
	for _, fish in Config.Fish do
		if fish.zone == zoneId and fish.rarity == rarityId then
			return fish
		end
	end
	return Config.Fish[1]
end

function Fishing.sizeById(id: string): Types.Size
	for _, size in Config.Sizes do
		if size.id == id then
			return size
		end
	end
	return Config.Sizes[1]
end

function Fishing.mutationById(id: string?): Types.Mutation?
	if not id then
		return nil
	end
	for _, mutation in Config.Mutations do
		if mutation.id == id then
			return mutation
		end
	end
	return nil
end

-- Доход рыбы, $/сек: База(зона, редкость) × Размер × Мутация.
function Fishing.income(fishId: string, sizeId: string, mutationId: string?): number
	local fish = Config.FishById[fishId]
	local zone = Config.ZoneById[fish.zone]
	local rarity = Config.RarityById[fish.rarity]
	local mutation = Fishing.mutationById(mutationId)
	return Config.Economy.BaseIncome
		* zone.income
		* rarity.income
		* Fishing.sizeById(sizeId).income
		* (if mutation then mutation.income else 1)
end

-- Сколько секунд длится вытягивание; 0 — рыба ловится сразу.
function Fishing.reelTime(rarityIndex: number, sizeIndex: number, reelLevel: number): number
	local base = 0.6 + (rarityIndex - 1) * 0.3 + (sizeIndex - 1) * 0.3
	local pull = 1 + reelLevel * Config.Parts.ReelPerLevel
	local t = math.min(base / pull, Config.Reel.MaxTime)
	return if t < Config.Reel.SkipBelow then 0 else t
end

-- Цена следующего уровня детали (level — текущий уровень, 0..4).
-- Пять уровней одной детали вместе стоят четверть следующей удочки, каждый уровень ×2.
function Fishing.partCost(rodTier: number, level: number): number
	local nextRod = Config.Rods[math.min(rodTier + 1, #Config.Rods)]
	local base = math.max(
		Config.Parts.MinCost,
		nextRod.price * Config.Parts.CostShare / (2 ^ Config.Parts.MaxLevel - 1)
	)
	return math.floor(base * 2 ^ level)
end

return Fishing
