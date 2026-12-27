--!strict
-- Формулы рыбалки без побочных эффектов: тайминг, глубина, биом, удача, розыгрыш редкости,
-- размера и мутации, доход. Сервер ими считает результат, клиент — подсказки на экране.
-- Случайность приходит снаружи (Random), чтобы формулы можно было проверить.

local Config = require(script.Parent.Config)
local Types = require(script.Parent.Types)

local Fishing = {}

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
	return if phase >= cast.Perfect
		then "perfect"
		elseif phase >= cast.Great then "great"
		else "good"
end

function Fishing.rod(tier: number): typeof(Config.Rods[1])
	return Config.Rods[math.clamp(tier, 1, #Config.Rods)]
end

-- Сколько частей уровня уже набрано: 0…Steps − 1.
local function step(level: number, xp: number): number
	local P = Config.Power
	return math.clamp(math.floor(xp * P.Steps / Fishing.xpFor(level) + 1e-6), 0, P.Steps - 1)
end

-- Сила на этом уровне; xp — опыт сверх него, каждая набранная часть уровня уже даёт свою силу.
function Fishing.power(level: number, xp: number?): number
	local P = Config.Power
	return level * P.PerLevel + step(level, xp or 0) * P.PerLevel // P.Steps
end

-- Уровень, который видит игрок: сам уровень, сколько опыта в нём набрано и сколько нужно.
function Fishing.rank(level: number, xp: number): (number, number, number)
	local n = Config.Power.Steps
	local part = Fishing.xpFor(level) / n
	local done = step(level, xp)
	return (level - 1) * n + done + 1, math.max(0, xp - done * part), part
end

-- Сколько опыта нужно, чтобы с уровня level перейти на следующий.
function Fishing.xpFor(level: number): number
	return math.floor(Config.Power.First * level ^ Config.Power.Curve)
end

-- Глубина погружения в метрах. На границе биома — ровно его глубина, между границами растёт
-- по степени: каждый уровень умножает её. За последним биомом темп тот же, что перед ним.
function Fishing.depth(strength: number): number
	local zones = Config.Zones
	local i = 1
	while i < #zones - 1 and strength >= zones[i + 1].power do
		i += 1
	end
	local from, to = zones[i], zones[i + 1]
	local top = math.max(from.depth, Config.Power.StartDepth)
	local k = (strength - from.power) / (to.power - from.power)
	-- Округление не должно оставить крючок в волоске от биома.
	return math.floor(top * (to.depth / top) ^ k + 0.5)
end

-- Кубики на этот бросок: свои у удочки и ещё один за точный тап (последним).
function Fishing.diceFor(rodTier: number, timing: string): { string }
	local kinds = table.clone(Fishing.rod(rodTier).dice)
	local bonus = Config.Cast.BonusDie[timing]
	if bonus then
		table.insert(kinds, bonus)
	end
	return kinds
end

-- Самая большая группа одинаковых чисел: сколько их, какое число и икс к удаче (1 — комбо нет).
function Fishing.combo(dice: { Types.Die }): (number, number, number)
	local seen: { [number]: number } = {}
	local count, value = 1, 0
	for _, die in dice do
		local now = (seen[die.value] or 0) + 1
		seen[die.value] = now
		-- При равных группах показываем ту, где числа больше.
		if now > count or (now == count and now > 1 and die.value > value) then
			count, value = now, die.value
		end
	end
	local info = Config.Dice.Combo[math.min(count, 6)]
	return count, value, if info then info.times else 1
end

-- Бросок кубиков: что выпало и общая удача — все числа, перемноженные, и комбо.
function Fishing.rollDice(rng: Random, kinds: { string }): ({ Types.Die }, number)
	local dice: { Types.Die } = {}
	local luck = 1
	for i, kind in kinds do
		local faces = Config.Dice.Kinds[kind].faces
		local face = rng:NextInteger(1, #faces)
		dice[i] = { kind = kind, face = face, value = faces[face] }
		luck *= faces[face]
	end
	local _, _, times = Fishing.combo(dice)
	return dice, luck * times
end

-- Сколько секунд кубики крутятся, останавливаются, показывают комбо и складываются в удачу.
function Fishing.rollTime(dice: { Types.Die }): number
	local D = Config.Dice
	local _, _, times = Fishing.combo(dice)
	return D.Toss + D.Step * (#dice - 1) + (if times > 1 then D.ComboShow else 0) + D.Sum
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

-- Подъём с яйцом обратно сквозь биомы.
function Fishing.riseTime(zone: number): number
	return Config.Dive.RiseMin + Config.Dive.RisePerZone * (zone - 1)
end

-- Глубина на счётчике, когда прошла доля t (0..1) погружения. Растёт по степени, поэтому
-- мелкие биомы пролетают за секунду каждый, а не съедаются первым кадром.
function Fishing.depthAt(total: number, t: number): number
	if total <= 1 then
		return total * t
	end
	return (total + 1) ^ t - 1
end

-- Веса редкостей. luck — удача кубиков: чем реже рыба, тем сильнее она растёт (Rarities.lift).
-- bonus — удача за коллекцию: прямо умножает всё от Rare и выше.
function Fishing.rarityWeights(luck: number, bonus: number): { number }
	local weights = {}
	for i, rarity in Config.Rarities do
		weights[i] = rarity.weight * luck ^ rarity.lift * (if i >= 3 then bonus else 1)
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
function Fishing.rollRarity(rng: Random, luck: number, bonus: number): (number, number)
	return pick(Fishing.rarityWeights(luck, bonus), rng:NextNumber())
end

-- Шанс Rare и реже при такой удаче (0…1): показываем после кубиков.
function Fishing.rareChance(luck: number, bonus: number): number
	local rare, total = 0, 0
	for i, weight in Fishing.rarityWeights(luck, bonus) do
		total += weight
		if i >= 3 then
			rare += weight
		end
	end
	return rare / total
end

-- Крупные размеры от удачи тоже чаще, но мягче, чем редкости.
function Fishing.rollSize(rng: Random, luck: number, bonus: number): number
	local gain = luck ^ Config.Dice.SizeLift * math.sqrt(bonus)
	local weights = {}
	for i, size in Config.Sizes do
		weights[i] = size.weight * (if i >= 3 then gain else 1)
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
	return true -- монстры Кракена: они и есть из самой глубины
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
