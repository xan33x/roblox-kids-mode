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

-- Высота маркера (0..1) через t секунд после старта полосы: вверх, потом вниз. slow — во сколько
-- раз медленнее он ползёт с этой удочкой.
function Fishing.barPhase(t: number, slow: number?): number
	local period = Config.Cast.BarPeriod * (slow or 1)
	local x = (t % period) / period
	return if x < 0.5 then x * 2 else (1 - x) * 2
end

-- Зона полосы по высоте маркера: её id. Точно на границе — уже верхняя.
function Fishing.timing(phase: number): string
	local bands = Config.Cast.Bands
	for _, band in bands do
		if phase < band.to then
			return band.id
		end
	end
	return bands[#bands].id
end

-- Сама зона и её номер снизу; незнакомый id — нижняя.
function Fishing.band(id: string): (Types.CastBand, number)
	for i, band in Config.Cast.Bands do
		if band.id == id then
			return band, i
		end
	end
	return Config.Cast.Bands[1], 1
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
	local bonus = Fishing.band(timing).die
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

-- Бросок кубиков: что выпало и общая удача — все числа, перемноженные, и комбо. again — худший кубик
-- бросается ещё раз. Новое число остаётся, только если общая удача с ним больше: иначе молния могла бы
-- разбить комбо и сделать хуже.
function Fishing.rollDice(rng: Random, kinds: { string }, again: boolean?): ({ Types.Die }, number)
	local dice: { Types.Die } = {}
	local function total(): number
		local luck = 1
		for _, die in dice do
			luck *= die.value
		end
		local _, _, times = Fishing.combo(dice)
		return luck * times
	end
	local worst: Types.Die? = nil
	local low = math.huge
	for i, kind in kinds do
		local faces = Config.Dice.Kinds[kind].faces
		local face = rng:NextInteger(1, #faces)
		local die: Types.Die = { kind = kind, face = face, value = faces[face] }
		dice[i] = die
		if face < low then -- худший для своего вида: у радужного 5 — тоже единица
			low, worst = face, die
		end
	end
	if again and worst then
		local faces = Config.Dice.Kinds[worst.kind].faces
		local face = rng:NextInteger(1, #faces)
		local was, before = worst.face, total()
		worst.was = worst.value -- молнию показываем всегда, даже если число осталось прежним
		worst.face, worst.value = face, faces[face]
		if total() < before then
			worst.face, worst.value = was, faces[was]
		end
	end
	return dice, total()
end

-- Сколько секунд кубики крутятся, останавливаются, показывают комбо и складываются в удачу.
function Fishing.rollTime(dice: { Types.Die }): number
	local D = Config.Dice
	local _, _, times = Fishing.combo(dice)
	local struck = 0
	for _, die in dice do
		if die.was then
			struck = D.Strike
		end
	end
	return D.Toss + D.Step * (#dice - 1) + struck + (if times > 1 then D.ComboShow else 0) + D.Sum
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

-- Биом и пройденная доля внутри него, 0…1. Глубина растёт по степени, поэтому и биом меряем по
-- степени: каждая его треть — одинаковое число раз. У последнего биома доля упирается в 1.
function Fishing.progress(depth: number): (number, number)
	local zones, D = Config.Zones, Config.Dive
	local index = Fishing.zoneFor(depth)
	local top = math.max(zones[index].depth, D.SectionFrom)
	local below = zones[index + 1]
	local span = if below then below.depth / top else D.SectionLast
	return index, math.clamp(math.log(math.max(depth, top) / top) / math.log(span), 0, 1)
end

-- Биом и секция внутри него (1 — начало, 2 — середина, 3 — конец): ровно трети доли.
function Fishing.sectionFor(depth: number): (number, number)
	local index, k = Fishing.progress(depth)
	return index, math.clamp(math.floor(k * 3 + 1e-6) + 1, 1, 3)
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

-- Путь крючка: пройденная доля (0…1) и скорость, когда прошла доля x времени. Рывок в начале и всё
-- медленнее к концу; глубокий биом — рывок резче. Скорость у самого конца — 1. up — путь наверх:
-- почти ровный, иначе все биомы мелькнут в первую секунду.
function Fishing.rush(x: number, zone: number, up: boolean?): (number, number)
	local D = Config.Dive
	local extra = if up then D.RiseRush else D.RushMin + D.RushPerZone * (zone - 1) - 1
	local left = 1 - math.clamp(x, 0, 1)
	return (1 - left + extra * (1 - left ^ 3) / 3) / (1 + extra / 3), 1 + extra * left ^ 2
end

-- Когда подарки встретят крючок: секунды от начала пути длиной seconds. way — Config.Gifts.Dive или
-- Rise. Промежутки чуть разные, чтобы ловить на слух и на глаз, а не по счёту. extra — столько
-- подарков добавила удочка.
function Fishing.giftTimes(
	rng: Random,
	seconds: number,
	way: { First: number, Tail: number, Most: number, Gap: number },
	extra: number?
): { number }
	local gap = way.Gap
	local room = seconds - way.Tail - way.First
	local count = math.clamp(math.floor(room / gap + 1e-6) + 1, 1, way.Most) + (extra or 0)
	local every = if count > 1 then room / (count - 1) else 0
	local spare = math.max(0, every - gap) / 2
	local times = {}
	for i = 1, count do
		local shift = if i == 1 or i == count then 0 else rng:NextNumber(-spare, spare)
		times[i] = way.First + every * (i - 1) + shift
	end
	return times
end

-- Все подарки заброса: вниз и вверх, с их иксами и поблажками удочки.
function Fishing.giftPlan(rng: Random, zone: number, skill: Types.RodSkill): Types.GiftPlan
	local G = Config.Gifts
	if not G.On then
		return {
			dive = { at = {}, times = {} },
			rise = { at = {}, times = {} },
			window = 1,
			auto = false,
		}
	end
	local function way(seconds: number, rule: typeof(G.Dive), extra: number?): Types.GiftWay
		local at = Fishing.giftTimes(rng, seconds, rule, extra)
		return { at = at, times = table.create(#at, skill.times or G.Times) }
	end
	local dive = way(Fishing.diveTime(zone), G.Dive, skill.diveGifts)
	local rise = way(Fishing.riseTime(zone), G.Rise, skill.riseGifts)
	dive.times[1] = math.max(dive.times[1], skill.first or 0)
	return {
		dive = dive,
		rise = rise,
		window = skill.window or 1,
		auto = false,
	}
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

-- Веса при удаче ×1: ровно «1 из N» из справочника, Common — всё остальное.
local BASE: { number } = {}
do
	local rest = 100
	for i = #Config.Rarities, 2, -1 do
		BASE[i] = 100 / Config.Rarities[i].oneIn
		rest -= BASE[i]
	end
	BASE[1] = rest
end

-- Веса редкостей. luck — удача кубиков и подарков: чем реже рыба, тем сильнее она растёт. При ×1
-- шанс ровно «1 из N»; дальше вес быстро догоняет обычный (при ×10 разница уже небольшая, при ×100
-- её почти нет) и растёт как удача ^ lift. bonus — удача за коллекцию: прямо умножает всё от Rare,
-- monster — способность удочки: Secret и Monster.
function Fishing.rarityWeights(luck: number, bonus: number, monster: number?): { number }
	luck = math.max(1, luck)
	local weights = {}
	for i, rarity in Config.Rarities do
		weights[i] = rarity.weight
			* (BASE[i] / rarity.weight) ^ (1 / luck)
			* luck ^ rarity.lift
			* (if i >= 3 then bonus else 1)
			* (if i >= 7 then monster or 1 else 1)
	end
	return weights
end

-- «1 из N» при удаче ×1: такая редкость, такой размер или крупнее, такая мутация.
function Fishing.odds(fishId: string, sizeId: string, mutationId: string?): number
	local n = Config.RarityById[Config.FishById[fishId].rarity].oneIn
	local total, tail, found = 0, 0, false
	for _, size in Config.Sizes do
		total += size.weight
		found = found or size.id == sizeId
		if found then
			tail += size.weight
		end
	end
	local mutation = Fishing.mutationById(mutationId)
	n *= total / tail * (if mutation then mutation.oneIn else 1)
	-- Три значащие цифры: «1 in 556,000» читается лучше, чем «1 in 555,556».
	local round = 10 ^ math.max(0, math.floor(math.log10(math.max(n, 1))) - 2)
	return math.floor(n / round + 0.5) * round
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

-- Индекс редкости. roll — 0…1: с тем же числом большая удача даёт ту же редкость или выше, поэтому
-- подарок, пойманный после броска, улов только улучшает.
function Fishing.rollRarity(roll: number, luck: number, bonus: number, monster: number?): number
	return (pick(Fishing.rarityWeights(luck, bonus, monster), roll))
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

-- Крупные размеры от удачи тоже чаще, но мягче, чем редкости. roll — как у rollRarity.
function Fishing.rollSize(roll: number, luck: number, bonus: number): number
	local gain = luck ^ Config.Dice.SizeLift * math.sqrt(bonus)
	local weights = {}
	for i, size in Config.Sizes do
		weights[i] = size.weight * (if i >= 3 then gain else 1)
	end
	return (pick(weights, roll))
end

-- Мутация или nil. Проверяем от самой редкой; minZone — с какого биома она бывает, often — во сколько
-- раз чаще с этой удочкой.
function Fishing.rollMutation(rng: Random, zone: number, often: number?): string?
	for i = #Config.Mutations, 1, -1 do
		local mutation = Config.Mutations[i]
		if zone >= (mutation.minZone or 1) and rng:NextNumber() < (often or 1) / mutation.oneIn then
			return mutation.id
		end
	end
	return nil
end

-- Рыба биома с данной редкостью. allowed — какие виды уже можно показать (есть модель).
function Fishing.fishFor(
	zone: number,
	rarityIndex: number,
	roll: number,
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
	return if #found > 0
		then found[math.min(math.floor(roll * #found) + 1, #found)]
		else Config.Fish[1]
end

-- Величина рыбы: реже — крупнее (Rarities.girth), и ещё размер (Huge, Colossal…). most — сколько
-- места есть: в аквариуме, над головой и в кадре его разное. Крупных прижимает к потолку плавно:
-- из двух рыб та, что больше, остаётся больше везде.
function Fishing.girth(fishId: string, sizeId: string, most: number): number
	local full = Config.RarityById[Config.FishById[fishId].rarity].girth
		* Fishing.sizeById(sizeId).scale
	local knee = most * 0.4
	return if full <= knee
		then full
		else most - (most - knee) * math.exp((knee - full) / (most - knee))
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
