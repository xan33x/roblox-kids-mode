--!strict
-- Птицы бухты: чайки и пеликаны. Только на клиенте. Маршрутов по кругу нет: птица сама решает, лететь
-- дальше, парить, нырнуть, сесть на воду или на свободное место (тег BirdPerch, ставит Kit.perch), и
-- каждый раз по-разному. Скелет и позы — client/Bird, препятствия — client/BirdSky.
-- Полёт считается по скорости: крен — из поворота, взмахи чаще на подъёме и перед посадкой, вниз — планирует.
-- Посадка: сбросила скорость, задрала корпус, раскрыла хвост, выставила лапы, коснулась, присела, сложила крылья.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Bird = require(script.Parent.Parent.Bird)
local BirdSky = require(script.Parent.Parent.BirdSky)
local Config = require(ReplicatedStorage.Shared.Config)
local SeaFx = require(script.Parent.Parent.SeaFx)

local Gulls = {}

local WATER = Config.Harbor.WaterLevel
local HOOK = Vector3.new(Config.Harbor.Cast.X, 0, Config.Harbor.Cast.LandZ)
local FLAT = Vector3.new(1, 0, 1)
local UP = Vector3.yAxis
local MIDDLE = Vector3.new(0, 26, 46) -- вокруг неё летают
local WIDE, DEEP = 92, 84 -- и не дальше этого по x и z
local SCARE = 9 -- ближе игрока сидящая птица не терпит
local WARY = 20 -- а за таким уже следит
local THINK = 0.12 -- секунд между взглядами вперёд
local GRAVITY = 30 -- студов в секунду за секунду: студ — треть метра
local RANGE = 420 -- дальше камеры птиц не двигаем
local TOUCH = 48 -- наклон корпуса в миг касания

type Kind = {
	name: string,
	count: number,
	speed: number, -- студов в секунду
	beat: number, -- взмахов в секунду
	girth: number, -- сколько места нужно вокруг
	float: number, -- середина корпуса над водой, когда плывёт
	bob: number, -- качает на взмахе
	dives: number, -- как часто замечает рыбу, раз в секунду
}
local KINDS: { Kind } = {
	{
		name = "gull",
		count = 5,
		speed = 18,
		beat = 2.9,
		girth = 2.7,
		float = 0.12,
		bob = 0.06,
		dives = 0.05,
	},
	{
		name = "pelican",
		count = 2,
		speed = 19,
		beat = 2.15,
		girth = 3.8,
		float = 0.2,
		bob = 0.12,
		dives = 0.1,
	},
}

type Spot = {
	part: BasePart?,
	at: Vector3,
	group: string,
	big: boolean, -- хватит места и пеликану
	nest: boolean,
	owner: any,
}
-- Кривая Эрмита: откуда, с какой скоростью, куда и с какой.
type Path = {
	kind: string, -- land, launch, dive, dip, rise
	a: Vector3,
	va: Vector3,
	b: Vector3,
	vb: Vector3,
	long: number,
	t: number,
	base: Vector3, -- где было место посадки, когда птица к нему пошла: буёк качается
}
type Fowl = {
	kind: Kind,
	rig: Bird.Rig,
	seed: number,
	mode: string, -- fly, path, sit, crouch
	at: Vector3,
	v: Vector3,
	yaw: number,
	lean: number,
	bank: number,
	omega: number, -- поворот, радиан в секунду
	lift: number, -- скорость вверх, к которой стремится
	path: Path?,
	spot: Spot?,
	-- полёт
	plan: string, -- roam, soar, seek
	timer: number,
	think: number,
	course: number,
	high: number,
	pace: number,
	pivot: Vector3,
	radius: number,
	side: number,
	gate: Vector3,
	danger: number,
	wish: number,
	-- взмахи
	phase: number,
	effort: number,
	burst: number,
	flapping: boolean,
	flare: number,
	fold: number,
	dive: number,
	raise: number,
	tuck: number,
	reach: number,
	crouch: number,
	-- сидит
	since: number,
	act: string,
	actTimer: number,
	actLong: number,
	turnTo: number,
	look: Vector3, -- поворот, наклон и крен головы
	gaze: Vector3,
	hold: number,
	tucked: number, -- клюв в спине
	jaw: number,
	pitch: { number },
	skip: number,
}

local rng = Random.new()

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Плавно тянет значение к цели одинаково при любой частоте кадров.
local function ease(from: number, to: number, rate: number, dt: number): number
	return to + (from - to) * math.exp(-rate * dt)
end

local function wrap(value: number): number
	return (value + math.pi) % (2 * math.pi) - math.pi
end

local function facing(yaw: number): Vector3
	return Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
end

local function yawOf(way: Vector3): number
	return math.atan2(-way.X, -way.Z)
end

-- Случайные промежутки без ритма: чаще короткие, изредка длинные.
local function spell(mean: number): number
	return mean * math.clamp(-math.log(1 - rng:NextNumber()), 0.25, 2.6)
end

local function newPath(
	kind: string,
	a: Vector3,
	va: Vector3,
	b: Vector3,
	vb: Vector3,
	stretch: number?
): Path
	local span = (b - a).Magnitude
	return {
		kind = kind,
		a = a,
		va = va,
		b = b,
		vb = vb,
		long = math.max(0.45, 2 * span / math.max(6, va.Magnitude + vb.Magnitude) * (stretch or 1)),
		t = 0,
		base = b,
	}
end

local function pathAt(p: Path, t: number): (Vector3, Vector3)
	local u, T = t / p.long, p.long
	local u2, u3 = u * u, u * u * u
	local at = p.a * (2 * u3 - 3 * u2 + 1)
		+ p.va * (T * (u3 - 2 * u2 + u))
		+ p.b * (3 * u2 - 2 * u3)
		+ p.vb * (T * (u3 - u2))
	local v = (p.a - p.b) * ((6 * u2 - 6 * u) / T)
		+ p.va * (3 * u2 - 4 * u + 1)
		+ p.vb * (3 * u2 - 2 * u)
	return at, v
end

local flock: { Fowl } = {}

-- Кривая не проходит вплотную к другим птицам: сидящим и тем, кто летит рядом.
local function pathAlone(p: Path, bird: Fowl): boolean
	for _, other in flock do
		if other == bird or (other.at - p.a).Magnitude > 90 then
			continue
		end
		local need = if other.mode == "sit" then bird.kind.girth + 0.9 else bird.kind.girth + 3
		for i = 1, 10 do
			local t = p.long * i / 10
			local at = pathAt(p, t)
			local there = if other.mode == "fly" then other.at + other.v * t else other.at
			if (at - there).Magnitude < need and (other.mode == "sit" or t < 1.6) then
				return false
			end
		end
	end
	return true
end

-- Вся кривая свободна; у самого места посадки птица уже сложила крылья и летит вплотную к нему.
local function pathFree(p: Path, r: number, near: Vector3): boolean
	local before = p.a
	for i = 1, 16 do
		local at = pathAt(p, p.long * i / 16)
		local close = math.min((at - near).Magnitude, (before - near).Magnitude)
		-- Перила и столбы рядом с местом считаются: вплотную, но не насквозь.
		local room = math.min(r, math.max(0.4, close - r - 0.6))
		if close > 1.3 and not BirdSky.free(before, at, room) then
			return false
		end
		before = at
	end
	return true
end

local spots: { Spot } = {}
local people: { Vector3 } = {}

local function spotFrame(spot: Spot, now: number): CFrame
	local part = spot.part
	if part then
		return part.CFrame
	end
	return CFrame.new(spot.at + UP * (math.sin(now * 1.3 + spot.at.X) * 0.1))
end

local function nearest(at: Vector3): (number, Vector3?)
	local best, who = math.huge, nil :: Vector3?
	for _, one in people do
		local gap = (one - at).Magnitude
		if gap < best then
			best, who = gap, one
		end
	end
	return best, who
end

-- Место свободно: рядом нет ни птиц, ни людей, ни Кракена, ни того, кто проплывёт насквозь.
local function open(spot: Spot, bird: Fowl): boolean
	if spot.owner or (bird.kind.name == "pelican" and not spot.big) then
		return false
	end
	if spot.part and not spot.part:IsDescendantOf(workspace) then
		return false
	end
	local at = if spot.part then spot.part.Position else spot.at
	if nearest(at) < SCARE + 4 or BirdSky.haunted(at) then
		return false
	end
	for _, other in flock do
		if other ~= bird then
			local taken = other.spot
			local where = if taken
				then (if taken.part then taken.part.Position else taken.at)
				else nil
			if where and (where - at).Magnitude < 4 + other.kind.girth then
				return false
			end
		end
	end
	return BirdSky.shove(at, Vector3.zero, 1, 8).Magnitude < 0.01
end

-- Сначала выбирается вид места, потом само место: иначе птицы сидели бы на одних аквариумах.
local function pickSpot(bird: Fowl): Spot?
	local groups: { [string]: { Spot } } = {}
	local names: { string } = {}
	for _, spot in spots do
		if open(spot, bird) then
			if not groups[spot.group] then
				groups[spot.group] = {}
				table.insert(names, spot.group)
			end
			table.insert(groups[spot.group], spot)
		end
	end
	if #names == 0 then
		return nil
	end
	local list = groups[names[rng:NextInteger(1, #names)]]
	return list[rng:NextInteger(1, #list)]
end

-- Спокойное место на воде: не там, где падает крючок, и не у берега.
local function pickWater(bird: Fowl): Spot?
	for _ = 1, 8 do
		local at = Vector3.new(rng:NextNumber(-72, 72), WATER, rng:NextNumber(46, 112))
		if (at - HOOK).Magnitude > 26 and not BirdSky.inside(at, 5) then
			if BirdSky.free(at + UP * 8, at + UP * 2, 1.5) then
				local spot: Spot = {
					part = nil,
					at = at,
					group = "water",
					big = true,
					nest = false,
					owner = nil,
				}
				if open(spot, bird) then
					return spot
				end
			end
		end
	end
	return nil
end

local function leaveSpot(bird: Fowl)
	local spot = bird.spot
	if spot and spot.owner == bird then
		spot.owner = nil
	end
	bird.spot = nil
end

local function roam(bird: Fowl)
	bird.mode, bird.plan = "fly", "roam"
	bird.timer = spell(9)
	bird.high = rng:NextNumber(14, 42)
	bird.pace = bird.kind.speed * rng:NextNumber(0.88, 1.14)
end

local function soar(bird: Fowl)
	local side = if rng:NextNumber() < 0.5 then 1 else -1
	bird.radius = rng:NextNumber(15, 27)
	local right = Vector3.new(math.cos(bird.yaw), 0, -math.sin(bird.yaw))
	bird.mode, bird.plan, bird.side = "fly", "soar", side
	bird.pivot = bird.at * FLAT - right * (side * bird.radius)
	bird.timer = rng:NextNumber(7, 20)
	bird.high = math.clamp(bird.at.Y + rng:NextNumber(4, 14), 20, 52)
	bird.pace = bird.kind.speed * 0.92
end

-- Откуда заходить на место: где есть прямой спуск, и поближе к тому, куда уже летит.
local function approach(bird: Fowl, spot: Spot): Vector3?
	local at = if spot.part then spot.part.Position else spot.at
	local come = (at - bird.at) * FLAT
	come = if come.Magnitude > 4 then come.Unit else facing(bird.yaw)
	local best, bestScore = nil :: Vector3?, -math.huge
	local spin = rng:NextNumber(0, 1)
	for i = 0, 11 do
		local way = facing((i + spin) / 12 * 2 * math.pi)
		local gate = at - way * 21 + UP * 8
		local score = way:Dot(come) + rng:NextNumber(0, 0.35)
		if score > bestScore and gate.Y > WATER + 5 then
			local near = at - way * 4.5 + UP * 2.6
			if
				BirdSky.free(gate - way * 8 + UP * 2, gate, bird.kind.girth)
				and BirdSky.free(gate, near, bird.kind.girth * 0.8)
			then
				best, bestScore = gate, score
			end
		end
	end
	return best
end

local function seek(bird: Fowl, spot: Spot): boolean
	local gate = approach(bird, spot)
	if not gate then
		return false
	end
	leaveSpot(bird)
	spot.owner = bird
	bird.spot = spot
	bird.mode, bird.plan, bird.gate = "fly", "seek", gate
	bird.timer = 15
	return true
end

-- Нырок пеликана — камнем, чайка — сверху вниз и касанием, не останавливаясь.
local function plunge(bird: Fowl): boolean
	local ahead = facing(bird.yaw)
	local deep = bird.kind.name == "pelican"
	if deep and bird.at.Y < WATER + 15 then
		return false
	end
	local far = if deep then bird.at.Y * 0.55 + 5 else bird.at.Y * 1.15 + 9
	local down = Vector3.new(bird.at.X, WATER, bird.at.Z) + ahead * far
	if down.Z < 42 or down.Z > 118 or math.abs(down.X) > 80 or (down - HOOK).Magnitude < 24 then
		return false
	end
	local path: Path
	if deep then
		path = newPath("dive", bird.at, bird.v, down - UP * 0.6, ahead * 10 - UP * 25)
	else
		path = newPath("dip", bird.at, bird.v, down + UP * 0.85, ahead * 16, 1.05)
	end
	local up = down + ahead * 24 + UP * 10
	if not pathFree(path, bird.kind.girth, down) or BirdSky.inside(down, 4) then
		return false
	end
	if not deep and not BirdSky.free(down + UP * 4, up, bird.kind.girth) then
		return false
	end
	bird.mode, bird.path = "path", path
	return true
end

local function decide(bird: Fowl)
	local night = workspace:GetAttribute("NightLevel")
	local late = typeof(night) == "number" and night > 0.6
	local dice = rng:NextNumber()
	if dice < (if late then 0.95 else 0.72) and not BirdSky.storm() then
		local spot = if rng:NextNumber() < 0.14 then pickWater(bird) else pickSpot(bird)
		if spot and seek(bird, spot) then
			return
		end
	elseif dice < 0.86 then
		soar(bird)
		return
	end
	roam(bird)
end

-- Куда уйти с места: от людей, к открытому небу и туда, где весь подъём свободен.
local function escape(bird: Fowl, from: Vector3): Vector3?
	local _, who = nearest(from)
	local fear = if who then (from - who) * FLAT else Vector3.zero
	fear = if fear.Magnitude > 0.5 and fear.Magnitude < 30 then fear.Unit else Vector3.zero
	local sea = (MIDDLE - from) * FLAT
	sea = if sea.Magnitude > 1 then sea.Unit else Vector3.zAxis
	local best, bestScore = nil :: Vector3?, -math.huge
	local spin = rng:NextNumber()
	for i = 0, 15 do
		local way = facing((i + spin) / 16 * 2 * math.pi)
		local score = way:Dot(fear) * 1.2
			+ way:Dot(sea) * 0.4
			+ way:Dot(facing(bird.yaw)) * 0.4
			+ rng:NextNumber(0, 0.3)
		if score > bestScore then
			local high = from + way * 19 + UP * 8
			if
				BirdSky.free(from + UP * 0.4, from + way * 3.5 + UP * 3.2, 0.4)
				and BirdSky.free(from + way * 3.5 + UP * 3.2, high, bird.kind.girth * 0.8)
				and BirdSky.free(high, high + way * 22 + UP * 2, bird.kind.girth)
			then
				best, bestScore = way, score
			end
		end
	end
	return best
end

local function crouchDown(bird: Fowl)
	local away = escape(bird, bird.at) or facing(bird.yaw)
	bird.turnTo = yawOf(away)
	bird.mode, bird.since = "crouch", 0
end

local function launch(bird: Fowl)
	local spot = bird.spot
	local ahead = facing(bird.yaw)
	local wet = spot ~= nil and spot.part == nil
	if wet then
		SeaFx.splash(bird.at * FLAT + UP * WATER, 0.4)
	end
	leaveSpot(bird)
	bird.mode = "path"
	bird.path = newPath(
		"launch",
		bird.at,
		ahead * 4 + UP * (if wet then 4 else 6.5),
		bird.at + ahead * 19 + UP * 7.5,
		ahead * bird.kind.speed * 0.9 + UP * 3
	)
	bird.v = ahead * 4 + UP * 6
end

local function touchDown(bird: Fowl)
	bird.mode, bird.path = "sit", nil
	bird.since = 0
	bird.act, bird.actTimer, bird.actLong = "settle", 1.4, 1.4
	bird.turnTo = bird.yaw
	bird.omega = 0
	local spot = bird.spot
	local night = workspace:GetAttribute("NightLevel")
	local late = typeof(night) == "number" and night > 0.6
	bird.timer = rng:NextNumber(16, 55)
		+ (if spot and spot.nest then 25 else 0)
		+ (if late then rng:NextNumber(40, 120) else 0)
	if spot and not spot.part then
		bird.timer = rng:NextNumber(10, 30)
		SeaFx.splash(bird.at * FLAT + UP * WATER, 0.45)
	end
end

-- Полёт -------------------------------------------------------------------------------

local OFFSETS = { 0, 0.4, -0.4, 0.8, -0.8, 1.25, -1.25, 1.8, -1.8, 2.5, -2.5, math.pi }

local function think(bird: Fowl, now: number)
	local kind = bird.kind
	local flat = bird.at * FLAT
	local storm = BirdSky.storm()
	local wish: number
	local climb = (bird.high - bird.at.Y) * 0.35
	if bird.plan == "seek" then
		local spot = bird.spot
		if not spot or BirdSky.haunted(spotFrame(spot, now).Position) then
			leaveSpot(bird)
			roam(bird)
			return
		end
		local way = bird.gate - bird.at
		wish = yawOf(way)
		climb = way.Y / math.max(6, (way * FLAT).Magnitude) * bird.pace
	elseif bird.plan == "soar" then
		local out = flat - bird.pivot
		local tangent = Vector3.new(out.Z, 0, -out.X) * bird.side
		tangent = if tangent.Magnitude > 1 then tangent.Unit else facing(bird.yaw)
		-- Чем дальше от круга, тем круче к нему: круг сам медленно плывёт по ветру.
		local off = (out.Magnitude - bird.radius) / bird.radius
		local inward = if out.Magnitude > 1 then -out.Unit else Vector3.zero
		wish = yawOf(tangent + inward * math.clamp(off * 1.6, -0.9, 1.4))
		bird.pivot += Vector3.new(0.9, 0, -0.5) * THINK
		climb = math.clamp(climb, -1.5, 1.3)
	else
		bird.course += math.noise(now * 0.21, bird.seed) * 1.5 * THINK
		wish = bird.course
	end
	-- Край бухты: чем дальше, тем сильнее тянет обратно.
	local centre = if storm then MIDDLE + Vector3.new(0, 0, 34) else MIDDLE
	local off = (flat - centre * FLAT) / Vector3.new(WIDE, 1, DEEP)
	local edge = off.Magnitude
	if edge > 0.72 and bird.plan ~= "seek" then
		local home = yawOf(centre - flat + facing(bird.yaw) * 20)
		wish += wrap(home - wish) * smooth(0.72, 1.05, edge)
		bird.course = wish
		if bird.plan == "soar" and edge > 0.95 then
			roam(bird)
		end
	end
	-- Над берегом летают выше крыш, над водой можно и низко.
	-- Спускаться к месту — только рядом с ним: между аквариумами птица не протиснется.
	local low = bird.plan == "seek" and ((bird.gate - bird.at) * FLAT).Magnitude < 26
	local floor = if low then WATER + 5 elseif flat.Z < 8 then 27 else WATER + 7
	if bird.at.Y < floor then
		climb = math.max(climb, 3)
	end
	climb = math.clamp(climb, -6, 4.5)

	-- Впереди занято — ближайшее свободное направление; уже начатый обход продолжаем.
	local slope = climb / math.max(8, bird.pace)
	local long = bird.pace * 1.65
	local reach = if bird.plan == "seek"
		then math.min(long, math.max(6, (bird.gate - bird.at).Magnitude))
		else long
	-- Прямо по курсу стена, а поворот не мгновенный: обходит ту сторону, что ближе к носу.
	local ahead = facing(bird.yaw) * math.max(13, bird.pace * 1.15) + UP * bird.v.Y
	local wall = not BirdSky.free(bird.at, bird.at + ahead, kind.girth)
	local from = if wall then bird.yaw else wish
	local found = false
	for _, rise in { 0, 0.3 } do
		for _, offset in OFFSETS do
			local yaw = from + offset * bird.side
			local dir = facing(yaw) + UP * (slope + rise)
			if BirdSky.free(bird.at, bird.at + dir * reach, kind.girth) then
				if offset ~= 0 or wall then
					bird.danger = now + 0.5
					if bird.plan ~= "seek" then
						bird.course = yaw
					end
				end
				wish = yaw
				climb += rise * bird.pace
				found = true
				break
			end
		end
		if found then
			break
		end
	end
	if wall then
		bird.danger = now + 0.5
		climb = math.max(climb, 4)
	end
	bird.wish, bird.lift = wish, climb
end

-- Разойтись с птицами и со всем, что летит и плывёт само: вбок и по высоте.
local function dodge(bird: Fowl): (number, number)
	local push = BirdSky.shove(bird.at, bird.v, 2.6, 9) * 2.2
	for _, other in flock do
		if other == bird or other.mode == "crouch" then
			continue
		end
		local gap = bird.at - other.at
		if gap.Magnitude > 60 then
			continue
		end
		local slip = bird.v - other.v
		local need = bird.kind.girth + other.kind.girth + 2.5
		local speed = slip:Dot(slip)
		local t = if speed > 0.01 then math.clamp(-gap:Dot(slip) / speed, 0, 2.4) else 0
		local miss = gap + slip * t
		if miss.Magnitude < need then
			local way = miss + gap * 0.25
			way = if way.Magnitude > 0.1 then way.Unit else UP
			push += way * ((1 - miss.Magnitude / need) * (1.3 - t * 0.35))
			-- Ровно навстречу: каждая берёт вправо.
			local right = Vector3.new(math.cos(bird.yaw), 0, -math.sin(bird.yaw))
			push += right * (0.35 * (1 - miss.Magnitude / need))
		end
	end
	local right = Vector3.new(math.cos(bird.yaw), 0, -math.sin(bird.yaw))
	return -push:Dot(right), push.Y
end

local function tryLand(bird: Fowl, now: number): boolean
	local spot = bird.spot
	if not spot then
		return false
	end
	local at = spotFrame(spot, now).Position
	local way = at - bird.at
	local flat = way * FLAT
	local far = flat.Magnitude
	if far > 40 or far < 11 or -way.Y > far * 0.62 or way.Y > 1.5 then
		return false
	end
	local ahead = flat.Unit
	local speed = (bird.v * FLAT).Magnitude
	if bird.v:Dot(ahead) < speed * 0.62 then
		return false
	end
	local shape = bird.rig.shape
	local stop: Vector3
	if spot.part then
		stop = at - CFrame.Angles(0, yawOf(ahead), 0) * Bird.foot(shape, TOUCH, 16)
	else
		stop = at + UP * bird.kind.float
	end
	local path = newPath("land", bird.at, bird.v, stop, ahead * 2.4 - UP * 1.5)
	if not pathFree(path, bird.kind.girth, stop) or not pathAlone(path, bird) then
		return false
	end
	path.base = at
	bird.mode, bird.path = "path", path
	return true
end

local function fly(bird: Fowl, now: number, dt: number)
	bird.timer -= dt
	bird.think -= dt
	if bird.think < 0 then
		bird.think = THINK
		if bird.plan == "seek" then
			local spot = bird.spot
			if tryLand(bird, now) then
				return
			end
			if
				bird.timer < 0
				or not spot
				or nearest(spotFrame(spot, now).Position) < SCARE + 2
				or (bird.gate - bird.at).Magnitude < 5
			then
				-- Не вышло зайти: ещё круг, потом выберет заново.
				leaveSpot(bird)
				roam(bird)
				bird.timer = rng:NextNumber(2, 6)
			end
		elseif bird.timer < 0 then
			decide(bird)
		elseif bird.plan == "roam" and rng:NextNumber() < bird.kind.dives * THINK then
			-- Заметила рыбу внизу.
			local night = workspace:GetAttribute("NightLevel")
			if (typeof(night) ~= "number" or night < 0.5) and plunge(bird) then
				return
			end
		end
		think(bird, now)
	end
	local spin, hop = dodge(bird)
	local alarm = now < bird.danger or math.abs(spin) > 0.25
	local most = if alarm then 1.9 else 0.85
	local want = math.clamp(wrap(bird.wish - bird.yaw) * 1.25, -most, most) + spin * 2.4
	want = math.clamp(want, -2.1, 2.1)
	bird.omega = ease(bird.omega, want, if alarm then 5 else 2.3, dt)
	bird.yaw = wrap(bird.yaw + bird.omega * dt)
	local lift =
		ease(bird.v.Y, math.clamp(bird.lift + hop * 7, -8, 7), if alarm then 3 else 1.5, dt)
	-- Вниз разгоняется, вверх теряет скорость, в крутом повороте тоже.
	local pace = (if now < bird.danger then bird.pace * 0.8 else bird.pace)
		- lift * 0.6
		- math.abs(bird.omega) * 1.6
	local speed = ease((bird.v * FLAT).Magnitude, math.max(10, pace), 1.2, dt)
	bird.v = facing(bird.yaw) * speed + UP * lift
	bird.at += bird.v * dt
end

local function follow(bird: Fowl, path: Path, now: number, dt: number)
	path.t = math.min(path.long, path.t + dt)
	local at, v = pathAt(path, path.t)
	local spot = bird.spot
	if path.kind == "land" and spot then
		-- Место могло сдвинуться: буёк качается на волне.
		local slide = spotFrame(spot, now).Position - path.base
		at += slide * smooth(0, 1, path.t / path.long)
		if path.t < path.long * 0.55 and nearest(spotFrame(spot, now).Position) < SCARE then
			leaveSpot(bird)
			roam(bird)
			bird.path, bird.wish, bird.lift = nil, bird.yaw, 4
			return
		end
	end
	bird.at, bird.v = at, v
	local flat = v * FLAT
	if flat.Magnitude > 1 then
		local yaw = yawOf(flat)
		bird.omega = ease(bird.omega, math.clamp(wrap(yaw - bird.yaw) / dt, -2.5, 2.5), 8, dt)
		bird.yaw = yaw
	end
	if path.t < path.long then
		return
	end
	local ahead = facing(bird.yaw)
	if path.kind == "land" then
		touchDown(bird)
	elseif path.kind == "dive" then
		-- Вошла в воду клювом вперёд, всплывает и глотает улов.
		SeaFx.splash(at * FLAT + UP * WATER, 0.8)
		local home = at * FLAT + ahead * 1.4 + UP * WATER
		bird.spot = {
			part = nil,
			at = home,
			group = "water",
			big = true,
			nest = false,
			owner = bird,
		}
		bird.mode, bird.path, bird.since = "sit", nil, 0
		bird.act, bird.actTimer, bird.actLong = "swallow", 3.4, 3.4
		bird.timer, bird.turnTo, bird.omega = rng:NextNumber(4, 9), bird.yaw, 0
	elseif path.kind == "dip" then
		SeaFx.splash(at * FLAT + UP * WATER, 0.5)
		bird.path = newPath("rise", at, v, at + ahead * 21 + UP * 8, ahead * 18 + UP * 3.5)
	else
		bird.path = nil
		bird.course, bird.wish, bird.lift = bird.yaw, bird.yaw, 2.5
		roam(bird)
		bird.think = 0
	end
end

-- Сидит -------------------------------------------------------------------------------

local ACTS = {
	{ name = "watch", weight = 5, low = 3, high = 8 },
	{ name = "preen", weight = 3, low = 3, high = 7 },
	{ name = "turn", weight = 2.2, low = 1, high = 1 },
	{ name = "rouse", weight = 1.4, low = 1, high = 1.3 },
	{ name = "stretch", weight = 0.7, low = 1.7, high = 2.2 },
	{ name = "call", weight = 1, low = 1.6, high = 2.4 },
}

local function nextAct(bird: Fowl)
	local night = workspace:GetAttribute("NightLevel")
	if typeof(night) == "number" and night > 0.6 and rng:NextNumber() < 0.75 then
		bird.act, bird.actTimer = "sleep", rng:NextNumber(14, 40)
		bird.actLong = bird.actTimer
		return
	end
	local total = 0
	for _, one in ACTS do
		total += one.weight
	end
	local dice = rng:NextNumber() * total
	for _, one in ACTS do
		dice -= one.weight
		if dice <= 0 then
			bird.act, bird.actTimer = one.name, rng:NextNumber(one.low, one.high)
			bird.actLong = bird.actTimer
			break
		end
	end
	if bird.act == "turn" then
		bird.turnTo = bird.yaw
			+ rng:NextNumber(0.5, 1.7) * (if rng:NextNumber() < 0.5 then 1 else -1)
	end
end

-- Взгляд: птица не водит головой плавно, а переводит её рывком и замирает.
local function glance(bird: Fowl, dt: number)
	local gap, who = nearest(bird.at)
	bird.hold -= dt
	if who and gap < WARY then
		if bird.hold < 0 then
			bird.hold = rng:NextNumber(0.5, 1.4)
			local yaw = math.deg(wrap(yawOf(who - bird.at) - bird.yaw))
			-- Смотрит одним глазом: голова повёрнута чуть мимо.
			yaw += rng:NextNumber(-22, 22)
			bird.gaze = Vector3.new(math.clamp(yaw, -115, 115), rng:NextNumber(-4, 8), 0)
		end
	elseif bird.hold < 0 then
		bird.hold = spell(1.1)
		local dice = rng:NextNumber()
		if dice < 0.22 then
			-- Вниз, под лапы.
			bird.gaze = Vector3.new(rng:NextNumber(-45, 45), rng:NextNumber(-38, -18), 0)
		elseif dice < 0.4 then
			-- Голову набок: одним глазом в небо.
			bird.gaze = Vector3.new(rng:NextNumber(-60, 60), 4, rng:NextNumber(-32, 32))
		else
			bird.gaze = Vector3.new(rng:NextNumber(-105, 105), rng:NextNumber(-8, 10), 0)
		end
	end
	bird.look = bird.look:Lerp(bird.gaze, 1 - math.exp(-19 * dt))
end

local function sit(bird: Fowl, now: number, dt: number): Vector3?
	local spot = bird.spot
	if not spot or (spot.part and not spot.part:IsDescendantOf(workspace)) then
		leaveSpot(bird)
		roam(bird)
		return nil
	end
	local ground = spotFrame(spot, now)
	bird.since += dt
	bird.timer -= dt
	bird.actTimer -= dt
	if bird.actTimer < 0 then
		nextAct(bird)
	end
	if bird.act == "sleep" and nearest(bird.at) < WARY * 0.8 then
		bird.act, bird.actTimer = "watch", 4
	end
	glance(bird, dt)
	if bird.mode == "sit" and bird.since > 1.6 then
		local scared = nearest(bird.at) < SCARE
			or BirdSky.haunted(bird.at)
			or BirdSky.shove(bird.at, Vector3.zero, 1.6, 5).Magnitude > 0
		if scared or bird.timer < 0 then
			local busy = false
			for _, other in flock do
				if other ~= bird and other.mode ~= "sit" and other.mode ~= "crouch" then
					busy = busy or (other.at - bird.at).Magnitude < 15
				end
			end
			if scared or not busy then
				crouchDown(bird)
			end
		end
	end
	return ground.Position
end

-- Поза --------------------------------------------------------------------------------

local MOVED: { BasePart }, FRAMES: { CFrame } = {}, {}

local function pose(bird: Fowl, ground: Vector3?, now: number, dt: number)
	local kind, rig = bird.kind, bird.rig
	local shape = rig.shape
	local path = bird.path
	local speed = bird.v.Magnitude
	local gamma = math.deg(math.asin(math.clamp(bird.v.Y / math.max(1, speed), -1, 1)))
	local wet = ground ~= nil and bird.spot ~= nil and bird.spot.part == nil
	local swell = math.sin(now * 1.9 + bird.seed)

	-- Чего птица хочет от крыльев, лап и корпуса.
	local effort, flare, fold, dive, tuck, reach, crouch = 0, 0, 0, 0, 1, 0, 0
	local lean, bank = gamma * 0.75, 0
	local beat = kind.beat
	if bird.mode == "fly" or path then
		bird.burst -= dt
		if bird.burst < 0 then
			bird.flapping = not bird.flapping
			local soaring = bird.plan == "soar" and bird.mode == "fly"
			bird.burst = if bird.flapping
				then spell(if soaring then 1 else 2.6)
				else spell(if soaring then 4.5 else 1.9)
		end
		local rise = smooth(0.3, 3.5, bird.v.Y)
		local slow = smooth(16.5, 11, speed)
		effort = math.max(if bird.flapping then 0.62 else 0, rise * 0.85, slow * 0.9)
		if bird.v.Y < -3.5 then
			effort *= 0.25
		end
		lean += 2 + slow * 14 + effort * 3
		bank = math.deg(math.atan(speed * bird.omega / GRAVITY))
		bank = math.clamp(bank, -62, 62)
	end
	if path then
		local left = path.long - path.t
		if path.kind == "land" then
			flare = smooth(1.25, 0.3, left)
			effort = math.max(effort, smooth(1.5, 0.9, left))
			lean = mix(lean, TOUCH, smooth(1.25, 0.3, left))
			tuck = 1 - smooth(1.7, 0.9, left)
			reach = 32 * smooth(1.2, 0.6, left) * smooth(0, 0.3, left)
			crouch = 16 * smooth(0.4, 0, left)
			beat *= 1 + 0.3 * flare
			bank *= 1 - flare
		elseif path.kind == "launch" then
			effort = 1
			beat *= 1.18
			tuck = smooth(0.25, 1.1, path.t)
			lean = mix(34, lean, smooth(0, 1, path.t))
			fold = 0
		elseif path.kind == "dive" then
			local k = smooth(0.05, 0.55, path.t / path.long)
			dive, effort = k, effort * (1 - k)
			lean = mix(lean, gamma, k)
			fold = 0.42 * smooth(0.25, 0, left)
		elseif path.kind == "dip" then
			effort *= 0.4
			dive = 0.35 * smooth(0, 0.3, path.t / path.long) * smooth(0, 0.4, left)
			tuck = 1 - 0.6 * smooth(0.5, 0.1, left)
		else
			effort = 1
		end
	end
	-- Перед касанием машет уже выше спины, чтобы не задеть опору.
	local raise = if path and path.kind == "land"
		then 0.5 * smooth(0.6, 0.1, path.long - path.t)
		else 0
	local jaw = 0
	local tucked = 0
	local shake = 0
	if ground then
		fold, tuck, effort, flare = 1, 0, 0, 0
		lean = if wet then 5 else shape.lean
		local t = bird.since
		local gone = bird.actLong - bird.actTimer
		if bird.act == "settle" then
			-- Крылья ещё миг подняты, лапы пружинят, потом всё складывается.
			raise = 1 - smooth(0.12, 0.5, t)
			fold = smooth(0.25, 1.05, t)
			crouch = 40 * math.sin(math.pi * smooth(0, 0.62, t)) + 16 * (1 - smooth(0, 0.4, t))
		elseif bird.act == "swallow" then
			fold = smooth(0.1, 0.8, t)
			jaw = 16 * smooth(0.5, 0.8, t) * smooth(2.4, 1.9, t)
			bird.gaze = Vector3.new(0, 34 * smooth(0.7, 1.1, t) * smooth(2.9, 2.3, t), 0)
		elseif bird.act == "preen" or bird.act == "sleep" then
			tucked = smooth(0, 0.3, bird.actTimer)
		elseif bird.act == "rouse" then
			-- Встряхнулась: перья дыбом, дрожь от головы к хвосту.
			local k = math.sin(math.pi * math.clamp(gone / bird.actLong, 0, 1))
			shake = k * math.sin(now * 48)
			fold = 1 - 0.07 * k
			raise = 0.3 * k
		elseif bird.act == "stretch" and not wet then
			-- Потянулась: оба крыла вверх и обратно.
			local k = smooth(0, 0.5, gone) * smooth(0, 0.7, bird.actTimer)
			fold = 1 - k
			raise = 1.15 * k
			lean += 10 * k
		elseif bird.act == "call" then
			local k = smooth(0, 0.25, gone) * smooth(0, 0.3, bird.actTimer)
			local cry = math.max(0, math.sin(gone * 13))
			jaw = k * cry * (if kind.name == "gull" then 26 else 8)
			bird.gaze = Vector3.new(0, k * (14 + 12 * cry), 0)
		end
		if bird.mode == "crouch" then
			local k = smooth(0, 0.26, t)
			crouch = 46 * k
			lean = mix(lean, 26, k)
			fold = 1 - smooth(0.12, 0.34, t)
			raise = smooth(0.12, 0.34, t)
			tucked, jaw = 0, 0
		end
		if wet then
			tuck, crouch = 0.35, 0
		end
	end

	bird.effort = ease(bird.effort, effort, if ground then 12 else 4, dt)
	bird.flare = ease(bird.flare, flare, 12, dt)
	bird.dive = ease(bird.dive, dive, 9, dt)
	bird.fold = ease(bird.fold, fold, 22, dt)
	if ground and fold > 0.999 and bird.fold > 0.9985 then
		bird.fold = 1
	end
	bird.raise = ease(bird.raise, raise, 16, dt)
	bird.tuck = ease(bird.tuck, tuck, 9, dt)
	bird.reach = ease(bird.reach, reach, 14, dt)
	bird.crouch = ease(bird.crouch, crouch, 26, dt)
	bird.tucked = ease(bird.tucked, tucked, 5, dt)
	bird.jaw = ease(bird.jaw, jaw, 24, dt)
	bird.lean = ease(bird.lean, lean, if ground or path then 10 else 7, dt)
	bird.bank = ease(bird.bank, bank, 5.5, dt)

	-- Взмах: вниз — крыло прямое и чуть впереди, вверх — локоть и кисть согнуты, маховые разомкнуты.
	bird.phase = (bird.phase + beat * (0.86 + 0.2 * bird.effort) * dt) % 1
	local angle = bird.phase * 2 * math.pi
	local c, s = math.cos(angle), math.sin(angle)
	local down, up = math.max(0, s), math.max(0, -s)
	local lag = math.max(0, -math.sin(angle - 0.35)) -- кисть отстаёт от плеча
	local a, still = bird.effort, 1 - bird.effort
	local calm = still * (1 - bird.flare)
	local ripple = math.noise(now * 0.9, bird.seed, 3)
	local tight = if ground then 0 else smooth(1, 6, -bird.v.Y)
	rig.wings({
		fold = bird.fold,
		flex = math.min(1, calm * (0.12 + 0.35 * tight) + a * (0.05 + 0.75 * up) + bird.dive),
		up = calm * (9 + ripple * 5) + a * (7 + 35 * c) + bird.flare * 14 + bird.raise * 44,
		twist = calm * ripple * 3 + a * (13 * up - 7 * down) + bird.flare * 24 - shake * 4,
		bend = calm * (-8 + ripple * 5) + a * (2 + 7 * down - 36 * lag) + bird.raise * 5,
		sweep = a * (2 - 4 * c + 5 * s) + bird.flare * 14 - bird.dive * 36 - calm * tight * 8,
		fan = math.clamp(1 - 0.3 * up * a - 0.5 * calm * tight - bird.dive, 0, 1),
	})
	rig.legs(bird.lean, bird.crouch, bird.tuck, 26 * bird.flare, bird.reach)
	local turning = math.min(1, math.abs(bird.omega))
	rig.tail(
		mix(if ground then -5 else 0, -28, bird.flare) + bird.bank * 0.05 + shake * 6,
		if ground
			then mix(-3, 9, math.max(bird.flare, bird.raise * 0.8))
			else mix(calm * 2.5 + turning * 4 - bird.dive * 3, 10, bird.flare)
	)

	-- Шея и голова: корпус качается, голова держит горизонт.
	local count = #bird.pitch
	local yaw = {}
	local pitch = {}
	for i = 1, count do
		local k = i / count
		local base: number
		if ground then
			base = shape.sit[i] + (bird.lean - shape.lean) * (1 - k)
			if wet then
				base += 6 * (1 - k)
			end
		else
			base = mix(shape.fly[i], shape.flare[i], bird.flare)
				+ bird.lean * (1 - k) * (1 - bird.flare)
				+ math.min(0, bird.lean) * k * bird.dive
		end
		bird.pitch[i] = ease(bird.pitch[i], base, 9, dt)
		local nibble = if bird.act == "preen" and ground
			then math.sin(now * 17) * 5 * k * math.max(0, math.sin(now * 1.7 + bird.seed))
			else 0
		local own = if ground then bird.look else Vector3.zero
		pitch[i] = mix(bird.pitch[i] + own.Y * k, shape.preen[i] + nibble, bird.tucked)
		yaw[i] = mix(own.X * k * k ^ 0.3 + shake * 16 * k, shape.preenYaw[i], bird.tucked)
	end
	local roll = if ground then bird.look.Z * (1 - bird.tucked) else -bird.bank * 0.75 -- в вираже голова остаётся ровной
	rig.neck(bird.lean, pitch, yaw, roll, bird.jaw)

	-- Корпус.
	local body: CFrame
	if ground then
		local step = 0
		if bird.mode == "crouch" or bird.act == "turn" then
			local gap = wrap(bird.turnTo - bird.yaw)
			local most = if bird.mode == "crouch" then 14 else 3.2
			bird.yaw += math.clamp(gap * 9, -most, most) * dt
			-- Переступает, а не вращается на месте.
			step = math.abs(math.sin(now * 15)) * math.min(1, math.abs(gap) * 3) * 0.05
		end
		local breath = math.sin(now * 2.1 + bird.seed) * 0.008
		local tilt = CFrame.Angles(0, bird.yaw, 0)
		if wet then
			local under = if bird.act == "swallow"
				then 1.6 * (1 - smooth(0, 0.55, bird.since))
				else 0
			local at = ground + UP * (kind.float - under)
			body = CFrame.new(at)
				* tilt
				* CFrame.Angles(math.rad(bird.lean + swell * 2.5), 0, math.rad(swell * 3))
		else
			local foot = Bird.foot(shape, bird.lean, bird.crouch)
			body = CFrame.new(ground + UP * (step + breath) - tilt * foot)
				* tilt
				* CFrame.Angles(math.rad(bird.lean), 0, math.rad(shake * 5))
		end
		bird.at = body.Position
	else
		local bob = -s * kind.bob * bird.effort
		body = CFrame.new(bird.at + UP * bob)
			* CFrame.Angles(0, bird.yaw, 0)
			* CFrame.Angles(math.rad(bird.lean), 0, 0)
			* CFrame.Angles(0, 0, math.rad(bird.bank))
	end
	table.insert(MOVED, rig.part)
	table.insert(FRAMES, body * rig.seat)
end

-- Старт -------------------------------------------------------------------------------

local function hatch(kind: Kind, folder: Instance): Fowl?
	local rig = Bird.new(kind.name, folder)
	if not rig then
		return nil
	end
	local yaw = rng:NextNumber(-math.pi, math.pi)
	local bird: Fowl = {
		kind = kind,
		rig = rig,
		seed = rng:NextNumber(0, 500),
		mode = "fly",
		at = Vector3.new(rng:NextNumber(-65, 65), rng:NextNumber(24, 44), rng:NextNumber(40, 100)),
		v = facing(yaw) * kind.speed,
		yaw = yaw,
		lean = 0,
		bank = 0,
		omega = 0,
		lift = 0,
		path = nil,
		spot = nil,
		plan = "roam",
		timer = 0,
		think = rng:NextNumber(0, THINK),
		course = yaw,
		high = 30,
		pace = kind.speed,
		pivot = Vector3.zero,
		radius = 20,
		side = if rng:NextNumber() < 0.5 then 1 else -1,
		gate = Vector3.zero,
		danger = 0,
		wish = yaw,
		phase = rng:NextNumber(),
		effort = 0,
		burst = rng:NextNumber(0, 2),
		flapping = true,
		flare = 0,
		fold = 0,
		dive = 0,
		raise = 0,
		tuck = 1,
		reach = 0,
		crouch = 0,
		since = 0,
		act = "watch",
		actTimer = 0,
		actLong = 1,
		turnTo = yaw,
		look = Vector3.zero,
		gaze = Vector3.zero,
		hold = 0,
		tucked = 0,
		jaw = 0,
		pitch = table.clone(rig.shape.fly),
		skip = 0,
	}
	roam(bird)
	bird.timer = rng:NextNumber(2, 14)
	return bird
end

function Gulls.start()
	local folder = Instance.new("Folder")
	folder.Name = "Gulls"
	folder.Parent = workspace
	BirdSky.start()

	for _, kind in KINDS do
		for _ = 1, kind.count do
			local bird = hatch(kind, folder)
			if bird then
				table.insert(flock, bird)
			end
		end
	end

	local function addPerch(inst: Instance)
		if inst:IsA("BasePart") then
			local group = inst:GetAttribute("Group")
			table.insert(spots, {
				part = inst,
				at = inst.Position,
				group = if typeof(group) == "string" then group else "posts",
				big = inst:GetAttribute("Big") == true,
				nest = inst:GetAttribute("Nest") == true,
				owner = nil,
			})
		end
	end
	for _, inst in CollectionService:GetTagged("BirdPerch") do
		addPerch(inst)
	end
	CollectionService:GetInstanceAddedSignal("BirdPerch"):Connect(addPerch)
	CollectionService:GetInstanceRemovedSignal("BirdPerch"):Connect(function(inst)
		for i, spot in spots do
			if spot.part == inst then
				table.remove(spots, i)
				break
			end
		end
	end)

	-- Когда игрок появляется, часть птиц уже сидит.
	task.delay(3, function()
		for i = 1, #flock, 2 do
			local bird = flock[i]
			local spot = pickSpot(bird)
			if spot and bird.mode == "fly" then
				leaveSpot(bird)
				spot.owner, bird.spot = bird, spot
				bird.at = spotFrame(spot, os.clock()).Position
				bird.v, bird.fold, bird.lean = Vector3.zero, 1, bird.rig.shape.lean
				touchDown(bird)
				bird.since, bird.act, bird.actTimer = 5, "watch", rng:NextNumber(1, 5)
				bird.pitch = table.clone(bird.rig.shape.sit)
			end
		end
	end)

	local nextLook, frame = 0, 0
	RunService.RenderStepped:Connect(function(step)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local now = os.clock()
		frame += 1
		if now > nextLook then
			nextLook = now + 0.15
			BirdSky.step(now)
			table.clear(people)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				if character then
					table.insert(people, character:GetPivot().Position)
				end
			end
		end
		table.clear(MOVED)
		table.clear(FRAMES)
		local eye = camera.CFrame.Position
		for i, bird in flock do
			local far = (bird.at - eye).Magnitude
			if far > RANGE then
				continue
			end
			-- Далёких хватает через кадр: глазом не отличить, а телефону легче.
			bird.skip += math.clamp(step, 0.001, 0.1)
			if far > 130 and (frame + i) % 2 == 0 then
				continue
			end
			local dt = math.min(bird.skip, 0.1)
			bird.skip = 0
			bird.rig.part.CastShadow = far < 90
			local ground: Vector3? = nil
			if bird.mode == "crouch" and bird.since > 0.32 then
				launch(bird)
			end
			if bird.mode == "sit" or bird.mode == "crouch" then
				ground = sit(bird, now, dt)
			elseif bird.path then
				follow(bird, bird.path, now, dt)
			else
				bird.mode = "fly"
				fly(bird, now, dt)
			end
			pose(bird, ground, now, dt)
		end
		if #MOVED > 0 then
			workspace:BulkMoveTo(MOVED, FRAMES, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return Gulls
