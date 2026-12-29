--!strict
-- Правила боя с Кракеном (раздел 3.7): когда в залпе нажимать круги, насколько точно попал, сколько
-- это урона, сколько опыта и какой монстр в награду. Сервер (Systems/Kraken) по ним считает, клиент
-- (Controllers/KrakenFight) по тем же числам рисует: залп зависит только от seed и номера.

local Config = require(script.Parent.Config)
local FishModel = require(script.Parent.FishModel)
local Fishing = require(script.Parent.Fishing)
local Types = require(script.Parent.Types)

local KrakenFight = {}

local F = Config.Kraken

-- Все времена — секунды от начала залпа.
export type Volley = {
	notes: { number }, -- когда кольцо сойдётся с кругом
	closes: number, -- последний круг уже не засчитать
	dodges: number, -- увернулся от атаки
	throws: number, -- гарпун вылетает из ружья
	lands: number, -- долетает
	hits: number, -- и урон (у маяка — от луча со спутника)
	length: number, -- начинается следующий залп
	attack: string, -- чем Кракен отвечает, Config.Kraken.Attacks
	ammo: string, -- каким патроном стреляет, Config.Kraken.Ammo
	load: boolean, -- перед выстрелом — сцена заряжания
}

-- Дольше этого после последнего круга до удара не пройдёт (полёт гарпуна не в счёт).
KrakenFight.Longest = 0
for _, attack in F.Attacks do
	KrakenFight.Longest = math.max(KrakenFight.Longest, attack.time + F.Load + F.Orbit)
end

-- Колода из count карт: за круг выходят все, у каждого круга свой порядок, на стыке не повторяются.
-- early — карта, которая в первом круге выходит первой или второй: бой короткий, её должны увидеть.
local function deck(seed: number, turn: number, count: number, early: number?): { number }
	local rng = Random.new(seed * 31 + turn)
	local cards = {}
	for i = 1, count do
		cards[i] = i
	end
	rng:Shuffle(cards)
	local from = if early and turn == 0 then table.find(cards, early) else nil
	if from and from > 2 then
		local to = rng:NextInteger(1, 2)
		cards[from], cards[to] = cards[to], cards[from]
	end
	return cards
end

local function draw(seed: number, round: number, count: number, early: number?): number
	local turn, place = (round - 1) // count, (round - 1) % count + 1
	local cards = deck(seed, turn, count, early)
	if turn > 0 then
		local before = deck(seed, turn - 1, count, early)
		if before[#before] == cards[1] then
			cards[1], cards[2] = cards[2], cards[1]
		end
	end
	return cards[place]
end

local SNARE = 1
for i, attack in F.Attacks do
	if attack.id == "snare" then
		SNARE = i
	end
end

local function ammoOf(seed: number, round: number): string
	return F.Ammo[draw(seed + 5e5, round, #F.Ammo)]
end

-- Из щупальца (grab) боец стреляет с лёту, без сцены заряжания, а маяк её пропускать не может:
-- вместо grab ему достаётся следующая атака.
local function attackOf(seed: number, round: number): { id: string, time: number }
	local index = draw(seed, round, #F.Attacks, SNARE)
	if F.Attacks[index].id == "grab" and ammoOf(seed, round) == "tracker" then
		index = index % #F.Attacks + 1
	end
	return F.Attacks[index]
end

-- Сцена заряжания: у маяка — всегда (за ней сразу его сцена с лучом); у остальных — раз в первых двух
-- залпах точно и, если повезёт, ещё раз через один. После grab её не бывает.
local function loads(seed: number, round: number): boolean
	if ammoOf(seed, round) == "tracker" then
		return true
	end
	local rng = Random.new(seed * 13 + 7)
	local first = rng:NextInteger(1, 2)
	local other = 3 - first
	local function good(at: number): boolean
		return attackOf(seed, at).id ~= "grab"
	end
	-- Маяк в первых двух залпах уже показал сцену: второй подряд не надо.
	if ammoOf(seed, other) == "tracker" or not good(first) then
		first = other
	end
	return good(round) and (round == first or round == first + 2 and rng:NextNumber() < F.LoadTwice)
end

function KrakenFight.volley(seed: number, round: number): Volley
	local rng = Random.new(seed * 97 + round)
	local count = math.min(F.CirclesFirst + round - 1, F.CirclesMost)
	local gap = math.max(F.GapFirst - F.GapStep * (round - 1), F.GapLeast)
	-- С третьего залпа бывает сбивка: два круга почти подряд, зато перед следующим пауза длиннее.
	local quick = if round >= 3 and rng:NextNumber() < 0.6 then rng:NextInteger(1, count - 2) else 0
	local notes = {}
	local at = F.Approach + 0.15
	for i = 1, count do
		notes[i] = at
		at += gap * (if i == quick then 0.75 elseif i == quick + 1 and quick > 0 then 1.25 else 1)
	end
	local last = notes[count]
	local attack = attackOf(seed, round)
	local ammo, load = ammoOf(seed, round), loads(seed, round)
	local dodges = last + attack.time
	local throws = dodges + (if load then F.Load else 0)
	local lands = throws + F.Fly
	local hits = lands + (if ammo == "tracker" then F.Orbit else 0)
	return {
		notes = notes,
		closes = last + F.Grades[#F.Grades].window,
		dodges = dodges,
		throws = throws,
		lands = lands,
		hits = hits,
		length = hits + F.Rest,
		attack = attack.id,
		ammo = ammo,
		load = load,
	}
end

-- Тот же залп, если ни один круг не засчитан: стрелять нечем, сцен нет, следующий начинается раньше.
function KrakenFight.blank(volley: Volley): Volley
	local blank = table.clone(volley)
	blank.load = false
	blank.throws = volley.dodges
	blank.lands = volley.dodges + F.Fly
	blank.hits = blank.lands
	blank.length = blank.hits + F.Rest
	return blank
end

-- Оценка тапа: off — на сколько секунд раньше или позже кольца.
function KrakenFight.grade(off: number): string
	for _, grade in F.Grades do
		if math.abs(off) <= grade.window then
			return grade.id
		end
	end
	return "miss"
end

function KrakenFight.points(grade: string): number
	for _, one in F.Grades do
		if one.id == grade then
			return one.points
		end
	end
	return 0
end

-- Урон залпа: качество 0…1, крит за все PERFECT и прибавка за круги подряд без промаха.
function KrakenFight.damage(grades: { string }, combo: number): (number, number, boolean)
	local points, crit = 0, true
	for _, grade in grades do
		points += KrakenFight.points(grade)
		crit = crit and grade == "perfect"
	end
	local quality = points / #grades
	if quality <= 0 then
		return 0, 0, false
	end
	local value = F.Damage[1] + (F.Damage[2] - F.Damage[1]) * quality
	local chain = 1 + math.min(combo, F.ComboMost) * F.ComboStep
	return value * chain * (if crit then F.Crit else 1), quality, crit
end

-- Опыт за бой. dealt — урон бойца в долях здоровья, которое Кракен получил за него.
function KrakenFight.xp(level: number, dealt: number, won: boolean): number
	local part = F.XpBase + F.XpShare * math.clamp(dealt, 0, 1)
	return math.floor(Fishing.xpFor(level) * part * (if won then 1 else F.XpLost))
end

-- Во сколько раз доход монстра больше, чем у такой же рыбы первого биома.
function KrakenFight.worth(level: number): number
	local power = Fishing.power(level)
	local zone = Fishing.zoneFor(Fishing.depth(power))
	local here, ahead = Config.Zones[zone], Config.Zones[zone + 1]
	local way = if ahead
		then math.clamp((power - here.power) / (ahead.power - here.power), 0, 1)
		else 0
	return here.income * F.Worth * (1 + way)
end

-- Награда: только виды Кракена. Сначала те, которых у игрока ещё не было (known). bonus — удача за
-- коллекцию: от Legendary и реже чаще.
function KrakenFight.reward(
	rng: Random,
	level: number,
	bonus: number,
	known: { [string]: boolean }
): (string, string, string?, number)
	local weights, total = {}, 0
	for i, rarity in Config.Rarities do
		weights[i] = (F.Weights[rarity.id] or 0) * (if i >= 5 then bonus else 1)
		total += weights[i]
	end
	local rank, x = 3, rng:NextNumber() * total
	for i, weight in weights do
		x -= weight
		if weight > 0 and x <= 0 then
			rank = i
			break
		end
	end
	local fresh: { Types.Fish }, all: { Types.Fish } = {}, {}
	for _, fish in Config.Fish do
		if
			fish.zone == Config.KrakenZone.id
			and fish.rarity == Config.Rarities[rank].id
			and FishModel.has(fish.id)
		then
			table.insert(all, fish)
			if not known[fish.id] then
				table.insert(fresh, fish)
			end
		end
	end
	local pool = if #fresh > 0 then fresh else all
	local id = pool[rng:NextInteger(1, #pool)].id
	local size = Config.Sizes[Fishing.rollSize(rng:NextNumber(), 1, bonus)].id
	local zone = Fishing.zoneFor(Fishing.depth(Fishing.power(level)))
	local mutation = Fishing.rollMutation(rng, zone)
	return id, size, mutation, Fishing.income(id, size, mutation) * KrakenFight.worth(level)
end

return KrakenFight
