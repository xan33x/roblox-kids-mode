--!strict
-- Формулы рыбалки без побочных эффектов: тайминг, глубина, биом, удача, розыгрыш редкости,
-- размера и мутации, доход. Сервер ими считает результат, клиент — подсказки на экране.
-- Случайность приходит снаружи (Random), чтобы формулы можно было проверить.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local Fishing = {}

-- Икс рывка по числу тапов и номер ступени (1 — ещё не тянул).
function Fishing.pullStep(taps: number): (number, number)
	local value, step = 1, 1
	for i, row in Config.Haul.Pull do
		if taps >= row[1] then
			value, step = row[2], i
		end
	end
	return value, step
end

-- Икс серии: streak — сколько PERFECT подряд, считая этот.
function Fishing.streakMultiplier(streak: number): number
	local haul = Config.Haul
	return math.clamp(1 + (streak - 1) * haul.StreakStep, 1, haul.StreakMax)
end

-- Высота маркера (0..1) через t секунд после старта полосы: вверх, потом вниз.
function Fishing.barPhase(t: number): number
	local x = (t % Config.Cast.BarPeriod) / Config.Cast.BarPeriod
	return if x < 0.5 then x * 2 else (1 - x) * 2
end

-- Оценка скилл-теста по высоте маркера.
function Fishing.timing(phase: number): string
	local cast = Config.Cast
	if phase >= cast.FramePerfect then
		return "frame"
	elseif phase >= cast.Perfect then
		return "perfect"
	elseif phase >= cast.Good then
		return "good"
	end
	return "normal"
end

function Fishing.rod(tier: number): typeof(Config.Rods[1])
	return Config.Rods[math.clamp(tier, 1, #Config.Rods)]
end

-- Глубина погружения в метрах.
function Fishing.depth(strength: number, rodTier: number, timing: string): number
	return strength * Fishing.rod(rodTier).depth * Config.Cast.Bonus[timing]
end

-- Номер биома по глубине: самый глубокий, до которого дошёл.
function Fishing.zoneFor(depth: number): number
	local index = 1
	for i, zone in Config.Zones do
		if depth >= zone.depth then
			index = i
		end
	end
	return index
end

-- Игрок выбрал биом помельче (кнопка FISH HERE в индексе): глубина упирается в его дно.
-- chosen = 0 — без выбора, самый глубокий.
function Fishing.dive(depth: number, chosen: number): (number, number)
	local zone = Fishing.zoneFor(depth)
	if chosen < 1 or chosen >= zone then
		return depth, zone
	end
	return math.min(depth, Config.Zones[chosen + 1].depth - 1), chosen
end

-- Сколько секунд крючок уходит вглубь.
function Fishing.diveTime(zone: number): number
	return Config.Dive.DiveMin + Config.Dive.DivePerZone * (zone - 1)
end

-- Глубина на счётчике, когда прошла доля t (0..1) погружения. Растёт по степени, поэтому
-- мелкие биомы пролетают за секунду каждый, а не съедаются первым кадром.
function Fishing.depthAt(total: number, t: number): number
	if total <= 1 then
		return total * t
	end
	return (total + 1) ^ t - 1
end

-- Веса редкостей с учётом удачи: удача умножает всё от Rare и выше.
function Fishing.rarityWeights(luck: number): { number }
	local weights = {}
	for i, rarity in Config.Rarities do
		weights[i] = rarity.weight * (if i >= 3 then luck else 1)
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
function Fishing.rollRarity(rng: Random, luck: number): (number, number)
	return pick(Fishing.rarityWeights(luck), rng:NextNumber())
end

-- luck — общая удача заброса: крупные размеры от неё чаще, но мягче, чем редкости.
function Fishing.rollSize(rng: Random, luck: number): number
	local weights = {}
	for i, size in Config.Sizes do
		weights[i] = size.weight * (if i >= 3 then math.sqrt(luck) else 1)
	end
	return (pick(weights, rng:NextNumber()))
end

-- Мутация или nil. Проверяем от самой редкой; minZone — с какого биома она бывает.
function Fishing.rollMutation(rng: Random, zone: number): string?
	for i = #Config.Mutations, 1, -1 do
		local mutation = Config.Mutations[i]
		if zone >= (mutation.minZone or 1) and rng:NextNumber() < 1 / mutation.oneIn then
			return mutation.id
		end
	end
	return nil
end

-- Рыба биома с данной редкостью. allowed — какие виды уже можно показать (есть модель).
function Fishing.fishFor(
	zone: number,
	rarityIndex: number,
	rng: Random,
	allowed: (id: string) -> boolean
): Types.Fish
	local zoneId = Config.Zones[zone].id
	local rarityId = Config.Rarities[rarityIndex].id
	local found: { Types.Fish } = {}
	for _, fish in Config.Fish do
		if fish.zone == zoneId and fish.rarity == rarityId and allowed(fish.id) then
			table.insert(found, fish)
		end
	end
	return if #found > 0 then found[rng:NextInteger(1, #found)] else Config.Fish[1]
end

-- Величина рыбы в студах: реже — крупнее, и ещё размер (Huge, Colossal…). most — потолок:
-- в аквариуме, над головой и в кадре места разное.
function Fishing.girth(fishId: string, sizeId: string, most: number): number
	local rarity = Config.FishById[fishId].rarity
	local index = 1
	for i, info in Config.Rarities do
		if info.id == rarity then
			index = i
		end
	end
	return math.min((1.7 + index * 0.42) * Fishing.sizeById(sizeId).scale, most)
end

-- Номер облика для индекса: 0 — обычный, дальше мутации по порядку в Config.
function Fishing.lookOf(mutationId: string?): number
	if mutationId then
		for i, mutation in Config.Mutations do
			if mutation.id == mutationId then
				return i
			end
		end
	end
	return 0
end

-- Бывает ли вид в этом облике: Abyssal водится только в глубоких биомах.
function Fishing.canLook(fishId: string, look: number): boolean
	local mutation = Config.Mutations[look]
	if not mutation or not mutation.minZone then
		return true
	end
	local zoneId = Config.FishById[fishId].zone
	for i, zone in Config.Zones do
		if zone.id == zoneId then
			return i >= mutation.minZone
		end
	end
	return false
end

-- Сколько обликов собрано во всём индексе.
function Fishing.dexCount(dex: { [string]: number }): number
	local total = 0
	for _, bits in dex do
		for look = 1, #Config.Mutations + 1 do
			total += bit32.extract(bits, look - 1)
		end
	end
	return total
end

-- Множитель удачи за коллекцию.
function Fishing.dexLuck(count: number): number
	return 1 + math.floor(count / Config.Index.Step) * Config.Index.Luck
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

return Fishing
