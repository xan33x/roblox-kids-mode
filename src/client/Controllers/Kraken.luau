--!strict
-- Кракен у ворот: что он делает в каждый момент. Сервер (Systems/Kraken) даёт только время, здоровье
-- и «побеждён», всё остальное считается здесь, от времени сервера, поэтому у всех игроков одинаково.
--   Под стеклом — мутная вода. Раз в SLOT секунд одно событие: проплыла тень, к стеклу поднялся глаз,
--   огляделся, поморгал и ушёл, рука ударила в стекло, прилипла звено за звеном и так же отлипла,
--   в глубине проползли руки.
--   Последняя минута — события чаще, вода буреет. Последние 10 секунд — руки бьют и не отлипают.
--   Ноль — стекло вылетает, наружу лезут руки и голова: можно драться (Controllers/KrakenFight).
--   Уходит: просто погружается или, если побеждён, мечется, прячет руки и уносится в водоворот.
-- Рисуется, только когда камера рядом: с другого конца пляжа это бесплатно.
-- Тело — client/KrakenBody, голова с мимикой — client/KrakenHead, вода и стекло — client/KrakenWater.
-- В бою его ведёт client/KrakenActs через заказы: рукам — slam, sweep, fling, grab, шипам — spike,
-- голове — act. Заказ говорит, где и когда; как рука туда доходит, решают позы и пружины здесь.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local EpicSound = require(script.Parent.Parent.EpicSound)
local KrakenBody = require(script.Parent.Parent.KrakenBody)
local KrakenHead = require(script.Parent.Parent.KrakenHead)
local KrakenSnare = require(script.Parent.Parent.KrakenSnare)
local KrakenVoice = require(script.Parent.Parent.KrakenVoice)
local KrakenWater = require(script.Parent.Parent.KrakenWater)
local Rubble = require(script.Parent.Parent.Rubble)
local ScreenFx = require(script.Parent.Parent.ScreenFx)
local Ui = require(script.Parent.Parent.Ui)

local Kraken = {}

local F = Config.Kraken
local K = Config.Harbor.Kraken
local TOP = Config.Harbor.LandHeight + 0.35
local CENTER = Vector3.new(K.X, TOP, K.Z)
local RANGE = 170
local ARMS, LINKS = KrakenBody.Arms, KrakenBody.Links
local LENGTH = KrakenBody.Length
local SLOT, TENSE, LAST = 14, 6.25, 2 -- длина события: спокойно, последняя минута, последние 10 с
local HIDDEN = 15 -- на такой глубине сквозь муть уже ничего не видно
local WATCH = 48 -- ближе к люку этого глаз под стеклом не отрывает взгляд от игрока
local CYCLE = 3.4 -- один круг руки снаружи: замах, удар, взмах
-- Где стоят руки снаружи, градусы от лица: перед лицом свободно, его видно.
local FAN = { 58, -58, 106, -106, 156, -156 }

type Pose = KrakenBody.Pose

local function pose(values: { [string]: number }): Pose
	local whole: any = {
		lean = 0,
		bend = 0,
		from = 14,
		to = 40,
		tail = 0,
		tip = 0,
		wiggle = 0,
		swirl = 0,
		sway = 0,
		turn = 0,
	}
	for key, value in values do
		whole[key] = value
	end
	return whole
end

-- Минус в bend — изгиб внутрь: рука ложится под стекло присосками вверх, turn закручивает её.
local STUCK = pose({ bend = -1.5708, from = 3, to = 19, turn = 3.7 })
local STUCK_LEFT = pose({ bend = -1.5708, from = 3, to = 19, turn = -3.7 })
local LURK = pose({ bend = -1.4, from = 4, to = 24, wiggle = 0.16, sway = 0.2, turn = 2.4 })
local SWIM = pose({ bend = -0.25, from = 6, to = 40, wiggle = 0.34, sway = 0.3 })
local WAVE = pose({ lean = 0.24, bend = 1.15, from = 14, to = 46, wiggle = 0.36, sway = 0.5 })
local RAISE = pose({ lean = 0.26, bend = -0.3, from = 16, to = 40, wiggle = 0.06, sway = 0.12 })
-- Изгиб растянут на половину руки: на коротком колене кожа ломается.
local SLAM = pose({ bend = 2.2, from = 9, to = 31, tail = -0.62, tip = -0.75, sway = 0.1 })
-- Прячет руку: вытягивает вверх и втаскивает в воду.
local DIVE = pose({ lean = -0.06, bend = -0.2, from = 10, to = 40, wiggle = 0.22, sway = 0.3 })

-- Повадки в покое: каждая рука раз в пару секунд меняет свою, и две соседние не повторяются.
local COIL =
	pose({ lean = 0.55, bend = -2.1, from = 20, to = 42, tail = -1, tip = -1.3, swirl = 0.5 })
local COBRA =
	pose({ lean = 0.12, bend = 1.6, from = 18, to = 34, tail = -0.9, tip = -1.1, sway = 0.2 })
local DROOP = pose({ lean = 0.35, bend = 1.7, from = 10, to = 40, tail = -0.5, wiggle = 0.25 })
local LASH = pose({ lean = 0.22, bend = 0.5, from = 8, to = 30, wiggle = 0.8, sway = 0.9 })
local IDLES = { WAVE, COIL, COBRA, LASH, RAISE, DROOP }
-- Ревёт: руки веером в стороны.
local FLARE =
	pose({ lean = 0.3, bend = 0.65, from = 8, to = 36, tail = -0.9, tip = -1.1, sway = 0.25 })
-- Косит: лежит вдоль земли. Замах для броска: рука закинута за голову, потом хлыстом вперёд.
local FLAT = pose({ bend = 1.5708, from = 2, to = 12, tail = 0.05, tip = -0.6, sway = 0.08 })
local COCK = pose({ lean = -0.3, bend = -1.5, from = 10, to = 36, tail = -0.7, tip = -0.9 })
local FLING = pose({ lean = 0.25, bend = 1.15, from = 8, to = 30, tail = 0.25, tip = 0.2 })
-- Щупальце из-под земли, у которого вырвали добычу: прямое, отдёрнуто назад.
local SPIKE =
	pose({ lean = 0.1, bend = 0.8, from = 20, to = 44, tail = 0.6, tip = 0.5, sway = 0.12 })

-- Удар по земле за люком, по бойцу. q — насколько дальше от основания сгибается рука: ближе цель —
-- короче бросок (подобрано по местам звеньев).
local function smash(distance: number): Pose
	local q = math.clamp((29.5 - distance) / 0.63, -1, 7)
	return pose({ bend = 2.5, from = 9 + q, to = 29 + q, tail = -0.7, tip = -0.3, sway = 0.05 })
end

local CALM_LOOP = { "shadow", "slap", "eye", "lurk", "shadow", "eye", "slap" }
local TENSE_LOOP = { "slap", "eye", "slap", "shadow", "slap", "slap", "eye", "slap" }

type Event = {
	key: string,
	kind: string,
	start: number, -- время сервера
	long: number,
	arm: number,
	angle: number,
	side: number,
	at: Vector3, -- точка на стекле
	rng: Random,
	-- Удар: когда коснулся, как быстро прилипает (студов в секунду), когда и как быстро отлипает.
	hit: number,
	stick: number,
	peel: number,
	pull: number,
	front: number,
	gaze: { { at: number, look: Vector3 } }, -- глаз: когда и куда глянул; ноль — на игрока
}

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Кратчайший поворот от угла a к углу b.
local function turnTo(a: number, b: number, t: number): number
	return a + ((b - a + math.pi) % (2 * math.pi) - math.pi) * t
end

local function count(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

-- Взмах косы: 0 до удара, 1 после, середина быстрая.
local function smoothTurn(t: number): number
	return smooth(-0.42, 0.42, t)
end

-- Прямая рука у края колодца: X — наружу, Y — вверх.
local function upright(angle: number, radius: number, y: number): CFrame
	local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
	return CFrame.fromMatrix(
		CENTER + out * radius + Vector3.new(0, y, 0),
		out,
		Vector3.yAxis,
		out:Cross(Vector3.yAxis)
	)
end

-- Какое событие идёт, если до прорыва осталось left секунд.
local function plan(openAt: number, left: number): (string, string, number, number, number)
	if left > 60 then
		local n = math.floor((left - 60) / SLOT)
		local from = openAt - 60 - (n + 1) * SLOT
		return "calm" .. n, CALM_LOOP[n % #CALM_LOOP + 1], from, SLOT, n
	elseif left > 10 then
		local n = math.floor((60 - left) / TENSE)
		return "tense" .. n,
			TENSE_LOOP[n % #TENSE_LOOP + 1],
			openAt - 60 + n * TENSE,
			TENSE,
			100 + n
	end
	local n = math.floor((10 - left) / LAST)
	return "last" .. n, "slap", openAt - 10 + n * LAST, LAST, 200 + n
end

local function newEvent(openAt: number, left: number, last: number): Event?
	local key, kind, start, long, seed = plan(openAt, left)
	local rng = Random.new(seed * 7919 + math.floor(openAt) % 100003)
	local angle = rng:NextNumber(0, math.pi * 2)
	local event: Event = {
		key = key,
		kind = kind,
		start = start,
		long = long,
		arm = rng:NextInteger(1, ARMS),
		angle = angle,
		side = if rng:NextNumber() < 0.5 then -1 else 1,
		at = CENTER + Vector3.new(math.cos(angle), 0, math.sin(angle)) * rng:NextNumber(2.5, 7),
		rng = rng,
		hit = 1,
		stick = 16,
		peel = 6.4,
		pull = 6.6,
		front = rng:NextNumber(21, 27),
		gaze = {},
	}
	if long == TENSE then
		event.hit, event.stick, event.peel, event.pull = 0.65, 32, 2.7, 15
	elseif long == LAST then
		-- Каждый удар — своей рукой, и до прорыва она не отлипает.
		event.arm = last
		event.angle = last / ARMS * math.pi * 2
		event.hit, event.stick, event.peel = 0.4, 44, 1000
	end
	if kind == "eye" then
		-- Глаз — посреди стекла между балками, второй при этом прячется под замком.
		local a = rng:NextInteger(0, 5) * math.pi / 3
		event.at = CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(7.9, 8.7)
		event.angle = if event.side > 0 then -a else math.pi - a
		-- Взгляд прыгает: на игрока, по сторонам, снова на игрока.
		local t = if long == TENSE then 0.9 else 2.4
		local pace = if long == TENSE then 0.55 else 1
		for i = 1, 12 do
			local to = rng:NextNumber(0, math.pi * 2)
			table.insert(event.gaze, {
				at = t,
				look = if i % 3 == 1
					then Vector3.zero
					else Vector3.new(math.cos(to) * 0.5, 0.8, math.sin(to) * 0.5),
			})
			t += rng:NextNumber(0.55, 1.5) * pace
		end
	end
	return event
end

-- Насколько закрыты веки в момент t: редкие моргания, иногда двойные.
local function blinkAt(t: number, seed: number): number
	local every = 2.6
	local n = math.floor(t / every)
	local x = t - n * every - 0.8 - ((n * 37 + seed * 13) % 10) * 0.08
	local function one(y: number): number
		return if y < 0 or y > 0.3
			then 0
			elseif y < 0.09 then y / 0.09
			elseif y < 0.15 then 1
			else 1 - (y - 0.15) / 0.15
	end
	return math.max(one(x), if (n + seed) % 3 == 0 then one(x - 0.36) else 0)
end

-- Для боя (Controllers/KrakenFight) ----------------------------------------------------------------

Kraken.out = 0 -- насколько он снаружи: 0 под водой, 1 вылез весь
Kraken.face = CFrame.new(CENTER) -- где сейчас голова
Kraken.heading = 0 -- куда он смотрит, угол вокруг люка

-- Куда попадает гарпун: лоб и скулы, глаза не трогаем.
local SPOTS = { Vector3.new(0, 11.4, -3.04), Vector3.new(-6, 3.4, -6), Vector3.new(6, 3.4, -6) }
function Kraken.spot(index: number): Vector3
	return Kraken.face * SPOTS[(index - 1) % #SPOTS + 1]
end
-- Место на коже: едет вместе с мышцами. spot — в осях головы.
Kraken.titan = nil :: KrakenHead.Head?
function Kraken.skin(spot: CFrame): CFrame
	local titan = Kraken.titan
	return if titan then titan.skin(spot) else Kraken.face * spot
end
-- Точка головы в мире: пасть, правый и левый глаз. Для камеры и эффектов.
function Kraken.mouth(): Vector3
	return Kraken.face * KrakenHead.Mouth
end
function Kraken.eye(side: number): Vector3
	return Kraken.face * (KrakenHead.Eye * Vector3.new(side, 1, 1))
end

Kraken.rage = 0 -- 0…1: чем меньше здоровья, тем злее
local jolted = 0 -- удар ещё не дошёл до рук и головы
local pain, painSpeed = 0, 0 -- отдача от удара: пружина
local hurtAt, flashAt, flashPower = -10, -10, 0
local flashColor = Color3.new(1, 1, 1)
local voiceAt: BasePart? = nil -- откуда слышен его голос: стекло люка
-- Гарпун попал: power 0…1.
function Kraken.strike(power: number, color: Color3)
	local clock = os.clock()
	painSpeed = math.min(painSpeed + 8 + 22 * power, 32)
	if clock - hurtAt > 1.1 then
		KrakenVoice.play("hurt", 0.6 + 0.4 * power, voiceAt)
	end
	hurtAt = clock
	jolted = math.max(jolted, 0.4 + 0.8 * power)
	-- Бойцов много, а мигать чаще трёх раз в секунду нельзя.
	if clock - flashAt > 0.45 then
		flashAt, flashPower, flashColor = clock, 0.3 + 0.4 * power, color
	end
end

-- Заказы рукам. Времена — сервера. Рука замахивается с from, к land доходит до цели, к ends свободна.
type Order = {
	from: number,
	land: number,
	ends: number,
	quick: number, -- за сколько срывается из замаха
	early: number, -- за сколько до land уже доведена: косе надо лечь до взмаха
	turn: (t: number) -> number, -- угол вокруг люка; t — секунды от land
	cock: Pose,
	shape: Pose,
	lying: number, -- 1 — ложится на землю
	lift: number, -- на сколько выше земли
	hard: boolean, -- бьёт по земле: плещет, трясёт
	-- Захват: кого держит.
	prey: (() -> Vector3)?,
}
local orders: { [number]: Order } = {}

-- Свободная рука, которой ближе. Все заняты — nil: лежащая на земле не успеет плавно подняться.
local function pick(angle: number): number?
	local t = workspace:GetServerTimeNow()
	local best, least = nil :: number?, math.huge
	for i = 1, ARMS do
		local busy = orders[i]
		if not busy or t >= busy.ends - 0.15 then
			local gap = (angle - Kraken.heading - math.rad(FAN[i]) + math.pi) % (2 * math.pi)
			gap = math.abs(gap - math.pi)
			if gap < least then
				best, least = i, gap
			end
		end
	end
	return best
end

local function aim(at: Vector3): (number, number)
	local off = at - CENTER
	return math.atan2(off.Z, off.X), Vector3.new(off.X, 0, off.Z).Magnitude
end

-- Сверху по точке. stay — сколько лежит после удара.
function Kraken.slam(at: Vector3, land: number, stay: number?): number?
	local angle, far = aim(at)
	local arm = pick(angle)
	if arm then
		orders[arm] = {
			from = land - 0.6,
			land = land,
			ends = land + (stay or 0.4) + 0.85,
			quick = 0.17,
			early = 0,
			turn = function()
				return angle
			end,
			cock = RAISE,
			shape = smash(far),
			lying = 1,
			lift = 0,
			hard = true,
		}
	end
	return arm
end

-- Косит вокруг люка: в миг land проходит через at. side — с какой стороны, height — над землёй.
function Kraken.sweep(at: Vector3, land: number, side: number, height: number): number?
	local angle = aim(at)
	local arm = pick(angle + side * 1.3)
	if arm then
		orders[arm] = {
			from = land - 1.05,
			land = land,
			ends = land + 1.15,
			quick = 0.24,
			early = 0.3,
			turn = function(t: number)
				-- Разгоняется и пролетает дальше бойца.
				return angle + side * (1.35 - 2.7 * smoothTurn(t))
			end,
			cock = COCK,
			shape = FLAT,
			lying = 1,
			lift = height,
			hard = false,
		}
	end
	return arm
end

-- Хлыстом вперёд: в миг land кончик отпускает то, что нёс.
function Kraken.fling(at: Vector3, land: number, side: number): number?
	local angle = aim(at)
	local arm = pick(angle + side)
	if arm then
		orders[arm] = {
			from = land - 0.8,
			land = land,
			ends = land + 0.9,
			quick = 0.2,
			early = 0,
			turn = function(t: number)
				return angle + side * 0.45 * (1 - math.clamp((t + 0.3) / 0.4, 0, 1))
			end,
			cock = COCK,
			shape = FLING,
			lying = 0,
			lift = 0,
			hard = false,
		}
	end
	return arm
end

-- Хватает: к land обвила prey() и держит до ends.
function Kraken.grab(land: number, ends: number, prey: () -> Vector3): number?
	local angle = aim(prey())
	local arm = pick(angle)
	if arm then
		orders[arm] = {
			from = land - 0.6,
			land = land,
			ends = ends,
			quick = 0.2,
			early = 0,
			turn = function()
				return angle
			end,
			cock = COBRA,
			shape = COBRA,
			lying = 0,
			lift = 0,
			hard = false,
			prey = prey,
		}
	end
	return arm
end

-- Где сейчас звено руки (12 — кончик).
Kraken.tip = function(_arm: number, _link: number): Vector3
	return CENTER
end
-- Звено целиком: место, поворот (ось Y — вдоль руки) и толщина. Для льда, огня и молний.
Kraken.limb = function(_arm: number, _link: number): (CFrame, number)
	return CFrame.new(CENTER), 1
end

-- Что с ним делает патрон (client/KrakenAmmo): burn — горит и мечется, shock — бьётся в судорогах,
-- frost — вмёрз и движется вполовину медленнее, shove — отлетел, duck — пригнулся в логово.
-- Времена — сервера; rise и fall — за сколько начинается и проходит.
type Woe = { begins: number, ends: number, rise: number, fall: number }
local woes: { [string]: Woe } = {}
function Kraken.woe(kind: string, begins: number, ends: number, rise: number, fall: number)
	woes[kind] = { begins = begins, ends = ends, rise = rise, fall = fall }
end
-- Насколько сильно это сейчас, 0…1.
function Kraken.suffers(kind: string, now: number): number
	local woe = woes[kind]
	if not woe or now < woe.begins or now > woe.ends then
		return 0
	end
	return smooth(woe.begins, woe.begins + woe.rise, now)
		* (1 - smooth(woe.ends - woe.fall, woe.ends, now))
end
local TINTS: { [string]: { color: Color3, power: number } } = {
	frost = { color = Color3.fromRGB(176, 226, 255), power = 0.5 },
	burn = { color = Color3.fromRGB(255, 96, 20), power = 0.26 },
	shock = { color = Color3.fromRGB(70, 140, 255), power = 0.3 },
}
local lag = 0 -- на сколько его повадки отстали от часов, пока он был во льду

-- Щупальца ползут под землёй по путям trails (client/KrakenSnare), вырываются и хватают prey().
-- Времена — сервера; seen — докуда дополз кончик каждого, студов.
export type Snare = {
	trails: { KrakenSnare.Trail },
	starts: number, -- поползли
	burst: number, -- вырвались из земли
	grip: number, -- обвили
	free: number, -- добыча вырвалась
	ends: number, -- ушли под землю
	prey: () -> Vector3,
	seen: (index: number, far: number) -> (),
}
local snare: Snare? = nil
local snareMine = false
-- Щупалец для этого одно трио: свой боец важнее чужого. false — заняты.
function Kraken.snare(one: Snare, mine: boolean): boolean
	local now = workspace:GetServerTimeNow()
	if snare and now < snare.ends and (snareMine or not mine) then
		return false
	end
	snare, snareMine = one, mine
	return true
end
-- Далеко ли от начала пути кончик: разгоняется и к бойцу приходит быстро.
function Kraken.crawl(one: Snare, index: number, now: number): number
	local late = (index - 1) * 0.09
	local u = (now - one.starts - late) / (one.burst - one.starts - late)
	return one.trails[index].long * (if u < 1 then math.max(u, 0) ^ 1.25 else 1)
end

-- Голова: что она делает сейчас. frame правит лицо и сдвиги, k — секунды от begins.
export type Move = {
	forward: number,
	lift: number,
	side: number,
	pitch: number, -- плюс — кланяется вперёд
	roll: number,
	yaw: number,
	flare: number, -- руки веером, 0…1
	dive: number, -- передние руки ушли в люк, 0…1
}
type Act = {
	begins: number,
	ends: number,
	frame: (k: number, face: KrakenHead.Face, move: Move) -> (),
}
local act: Act? = nil
function Kraken.act(
	begins: number,
	ends: number,
	frame: (k: number, face: KrakenHead.Face, move: Move) -> ()
)
	act = { begins = begins, ends = ends, frame = frame }
end
function Kraken.calm()
	act = nil
	table.clear(woes)
end

-- Куда смотрят глаза: живое место своего бойца, а не то, где он стоял.
Kraken.watch = nil :: Vector3?

-- Свой боец стоит здесь: лицо повёрнуто к нему. nil — к зрителю.
Kraken.foe = nil :: Vector3?

-- Всплеск на воде в люке: гарпун пролетел мимо.
Kraken.splash = function(_at: Vector3, _scale: number) end

function Kraken.start()
	local gate = workspace:WaitForChild("Harbor"):WaitForChild("KrakenGate") :: Model
	local glass = gate:WaitForChild("Glass") :: BasePart
	local clockGui = gate:WaitForChild("Clock"):WaitForChild("ClockGui") :: BillboardGui
	local clock = clockGui:WaitForChild("Time") :: TextLabel
	local player = Players.LocalPlayer
	local body = KrakenBody.build()
	EpicSound.warm()
	KrakenVoice.warm()
	voiceAt = glass
	-- В катсцене заброса Кракен молчит: её звуки важнее.
	local function voice(name: string, power: number)
		if not player:GetAttribute("Casting") or player:GetAttribute("Fighting") then
			KrakenVoice.play(name, power, glass)
		end
	end
	local moaned = false -- побеждённый уже простонал
	local growlAt = 0 -- когда снова заворчит
	-- Соседние лепестки едут внахлёст, у каждого свой голос.
	local water = KrakenWater.build(gate, function(index: number)
		if player:GetAttribute("Casting") then
			return
		end
		if index == 9 then
			EpicSound.play("lock", 0.6, 1, glass)
		else
			EpicSound.play("petal", 0.3, 0.96 + 0.012 * index, glass)
		end
	end)
	Kraken.splash = water.splash

	-- Удар — мягкий короткий звук (полсекунды при такой скорости), эквалайзер убирает верх: глухо,
	-- без треска. В катсцене заброса Кракен молчит: её звуки важнее.
	local function muffled(id: string, volume: number, speed: number, reach: number): Sound
		local s = Ui.new("Sound", {
			SoundId = "rbxasset://sounds/" .. id,
			Volume = volume,
			PlaybackSpeed = speed,
			RollOffMode = Enum.RollOffMode.Linear,
			RollOffMinDistance = 12,
			RollOffMaxDistance = reach,
			Parent = glass,
		})
		Ui.new("EqualizerSoundEffect", { HighGain = -30, MidGain = -6, LowGain = 0, Parent = s })
		return s
	end
	local thud = muffled("action_jump_land.mp3", 0.5, 0.55, 60)
	local pop = muffled("clickfast.wav", 0.2, 0.5, 40)
	local burstSound = muffled("impact_water.mp3", 0.2, 0.7, 120)
	local function play(sound: Sound, speed: number, volume: number)
		if player:GetAttribute("Casting") and not player:GetAttribute("Fighting") then
			return
		end
		sound.PlaybackSpeed = speed
		sound.Volume = volume
		sound:Play()
	end

	local rng = Random.new()
	local event: Event? = nil
	local shownText = ""
	local shakeAt, shakePower = -100, 0
	local hold: { { number } } = {} -- у каждой руки: какие звенья сейчас прижаты
	local stuck: { { boolean } } = {}
	local parked: { boolean } = {} -- рука спрятана под дном, считать её не нужно
	local slammed: { number } = {} -- номер последнего удара руки по ободу
	local dived: { boolean } = {} -- рука уже ушла под воду (побег)
	for i = 1, ARMS do
		hold[i] = table.create(LINKS, 0)
		stuck[i] = table.create(LINKS, false)
		parked[i] = false
		slammed[i] = -1
		dived[i] = false
	end
	-- Куда наклонилась голова: пружины, поэтому рывок всегда с перелётом.
	local lean: { [string]: { x: number, v: number } } = {}
	for _, key in { "forward", "lift", "side", "pitch", "roll", "yaw", "flare", "dive" } do
		lean[key] = { x = 0, v = 0 }
	end
	local spiked: { boolean } = { false, false, false }
	local mended = true -- валы на пляже уже оседают
	-- Одно щупальце под землёй. Пока ползёт, лежит точно на пути; вырвалось — выстреливает из дыры
	-- вверх, а тело едет следом; дальше держит добычу; потом отдёрнуто и втягивается.
	local function crawl(one: Snare, index: number, arm: KrakenBody.Arm, now: number, dt: number)
		local trail = one.trails[index]
		local long = KrakenBody.Length * arm.scale
		local out = (one.trails[index].hole - one.prey()) * Vector3.new(1, 0, 1)
		out = if out.Magnitude > 0.1 then out.Unit else Vector3.xAxis
		if now >= one.free then
			local t = now - one.free
			local gone = smooth(0.1, one.ends - one.free, t)
			local frame = CFrame.fromMatrix(
				trail.hole + Vector3.new(0, mix(-7, -long - 3, gone), 0) - out * 0.4,
				out,
				Vector3.yAxis,
				out:Cross(Vector3.yAxis)
			)
			body.bend(arm, frame, SPIKE, now, 2.6, nil)
			body.follow(arm, dt, 0.35, nil)
			return
		end
		local far = Kraken.crawl(one, index, now)
		if now > one.burst then
			far += (long - 7) * smooth(0, (one.grip - one.burst) * 0.8, now - one.burst)
		else
			one.seen(index, far)
		end
		local grip = smooth(one.burst + 0.1, one.grip, now)
		local held: { CFrame } = {}
		if grip > 0 then
			local frame = CFrame.fromMatrix(
				trail.hole - Vector3.new(0, 7, 0),
				out,
				Vector3.yAxis,
				out:Cross(Vector3.yAxis)
			)
			-- Каждое держит за своё: пояс, грудь, ноги.
			body.reach(arm, frame, one.prey() + Vector3.new(0, 0.8 * (index - 2), 0), grip)
			held = table.clone(arm.at)
			if grip >= 1 then
				body.follow(arm, dt, 0.75, nil)
				return
			end
		end
		local function along(s: number): Vector3
			local over = s - trail.long
			local at = KrakenSnare.at(trail, math.min(s, trail.long))
			return if over > 0 then at + Vector3.new(0, over, 0) else at
		end
		for link = 1, LINKS do
			local s = far - long + KrakenBody.Heads[link] * arm.scale
			local at, ahead = along(s), along(s + 1.2) - along(s - 0.4)
			local way = if ahead.Magnitude > 0.05 then ahead.Unit else Vector3.yAxis
			local goal = held[link]
			if goal then
				at = at:Lerp(goal.Position, grip)
				local turned = way:Lerp(goal.YVector, grip)
				way = if turned.Magnitude > 0.05 then turned.Unit else way
			end
			-- Присоски вниз, а у торчащего из дыры — к добыче.
			local belly = (-Vector3.yAxis):Lerp(-out, math.clamp(way.Y, 0, 1))
			belly -= way * belly:Dot(way)
			belly = if belly.Magnitude > 0.05 then belly.Unit else -out
			arm.at[link] = CFrame.fromMatrix(at, way:Cross(-belly), way, -belly)
		end
		arm.loose = true -- лежит ровно на пути, пружинам догонять нечего
		body.follow(arm, dt, 1, nil)
	end
	Kraken.tip = function(arm: number, link: number): Vector3
		return body.arms[arm].at[link].Position
	end
	Kraken.limb = function(arm: number, link: number): (CFrame, number)
		return body.arms[arm].at[link], KrakenBody.thick(KrakenBody.Heads[link])
	end
	local headParked = false
	local wasOut, wasGone, gulped = false, true, false
	local heading: number? = nil
	local gazeNow = Vector3.new(0, 1, 0)
	local pupilAt = CENTER -- где глаз был в прошлом кадре: от него считаем взгляд

	local function shake(power: number)
		shakeAt, shakePower = os.clock(), power
		if player:GetAttribute("Fighting") then
			ScreenFx.shake(power * 0.45)
		end
	end

	local function park(index: number)
		if not parked[index] then
			parked[index] = true
			local arm = body.arms[index]
			body.bend(arm, upright(0, 0, -70), STUCK, 0, 1, nil)
			body.place(arm, Vector3.zero)
			body.wet(arm, nil)
			body.streak(arm, false)
			arm.loose = true
			for link = 1, LINKS do
				stuck[index][link] = false
			end
		end
	end
	local function parkHead()
		if not headParked then
			headParked = true
			local far = CFrame.new(CENTER - Vector3.new(0, 70, 0))
			body.head(far)
			for _, side in { -1, 1 } do
				body.eye(side, far, nil, 0.02, 0)
			end
			body.light(far.Position, 0)
			if body.titan then
				body.titan.park()
			end
		end
	end

	-- Прижатые звенья: где прилипло — тихий чмок и круг по каплям, где отлипло — следы присосок.
	local function touch(index: number, link: number, on: boolean)
		if stuck[index][link] == on then
			return
		end
		stuck[index][link] = on
		local arm = body.arms[index]
		local at = arm.at[link]
		if on then
			if link % 3 == 0 then
				water.slap(at.Position, 0.4)
			end
			return
		end
		local fat = KrakenBody.thick(KrakenBody.Heads[link])
		local long = KrakenBody.Lens[link]
		local rows = math.max(1, math.floor(long / (fat * 1.5 + 0.35) + 0.5))
		for row = 1, rows do
			for _, side in { -1, 1 } do
				water.print(
					at * Vector3.new(side * fat * 0.5, (row - 0.5) * long / rows, 0),
					math.clamp(fat * 1.05, 0.34, 1.6)
				)
			end
		end
		play(pop, rng:NextNumber(0.42, 0.62), 0.14)
	end

	-- События под стеклом ------------------------------------------------------------------------

	-- Рука бьёт в стекло. drop — на сколько она ниже стекла: 0 — касается.
	local function slap(e: Event, t: number, now: number, stay: boolean?)
		local index = e.arm
		local arm = body.arms[index]
		parked[index] = false
		local grip = hold[index]
		-- Под стеклом рука тоже живая: свободное тянется, прилипшее медленно ползёт.
		arm.flow = 0.3
		local last = e.peel + (LENGTH - 16) / e.pull + 0.4 -- отлипло последнее звено
		for link = 1, LINKS do
			local s = KrakenBody.Heads[link] + KrakenBody.Lens[link] * 0.5
			local on = smooth(0, 0.28, t - e.hit - math.abs(s - e.front) / e.stick)
			local off = smooth(0, 0.42, t - e.peel - (LENGTH - s) / e.pull)
			-- Отлипающее звено сначала тянется за стеклом, потом срывается.
			grip[link] = if s < 13 then 1 else on * (1 - off)
		end
		local drop = 0
		if t < e.hit then
			local whip = math.clamp((t - e.hit + 0.17) / 0.17, 0, 1)
			drop = mix(HIDDEN, 4.4, smooth(0, e.hit - 0.17, t)) * (1 - whip * whip)
		elseif t > last then
			drop = HIDDEN * smooth(0, math.max(0.8, e.long - last), t - last)
		end
		local shape = if e.side > 0 then STUCK else STUCK_LEFT
		local frame = upright(e.angle, 11.4, 0)
		local high = body.bend(arm, frame, shape, now, 1, { hold = grip, front = e.front })
		-- Под ударом стекло чуть пружинит вместе с рукой.
		local spring = if t > e.hit then 0.18 * math.exp(-(t - e.hit) * 6) else 0
		local move = Vector3.new(0, high - drop - spring, 0)
		for link = 1, LINKS do
			arm.at[link] += move
		end
		body.place(arm, Vector3.zero)
		body.wet(arm, nil)
		body.shade(arm, (1 - drop / HIDDEN) ^ 2)
		if t >= e.hit then
			for link = 5, LINKS do
				touch(index, link, grip[link] > 0.5)
			end
		end
		if stay then
			return
		end
		local mark = e.key .. index
		if t >= e.hit and arm.drip.Name ~= mark then
			arm.drip.Name = mark
			local at = arm.at[7].Position
			if t < e.hit + 0.5 then
				play(thud, rng:NextNumber(0.5, 0.6), if e.long < SLOT then 0.6 else 0.45)
				water.slap(at, if e.long < SLOT then 1.2 else 1)
				-- В последнюю минуту трещины остаются и копятся до самого прорыва.
				water.crack(
					at,
					if e.long == LAST then 1 elseif e.long == TENSE then 0.8 else 0.55,
					if e.long == SLOT then 9 else 70
				)
				water.bubble(at, 7)
				shake(if e.long < SLOT then 0.42 else 0.3)
			end
		end
	end

	-- Большая тень проплывает под стеклом: голова вперёд, руки тянутся следом.
	local function shadow(e: Event, t: number, now: number)
		local pass = if e.long == TENSE then 4.6 else 10.5
		local u = (t - 0.6) / pass
		if u <= 0 or u >= 1 then
			parkHead()
			for i = 1, ARMS do
				park(i)
			end
			return
		end
		headParked = false
		local function path(x: number): Vector3
			local along = mix(-40, 66, x)
			local dir = Vector3.new(math.cos(e.angle), 0, math.sin(e.angle))
			local off = Vector3.new(-dir.Z, 0, dir.X)
			return CENTER
				+ dir * along
				+ off * (math.sin(x * 4.2 + e.side) * 6 * e.side)
				- Vector3.new(0, 15.4 - 2.4 * math.sin(x * math.pi), 0)
		end
		local here = path(u)
		local ahead = (path(u + 0.02) - here).Unit
		-- Темя вперёд, лицом к стеклу.
		local head = CFrame.fromMatrix(here, ahead:Cross(-Vector3.yAxis), ahead, -Vector3.yAxis)
			* CFrame.Angles(0, math.sin(now * 0.9) * 0.14, 0)
		body.head(head)
		body.shade("head", 0)
		for _, side in { -1, 1 } do
			body.eye(side, head, nil, 0.3, 0)
		end
		body.light(here, 0)
		for index, arm in body.arms do
			parked[index] = false
			arm.flow = 0.6
			local a = (index - 0.5) / ARMS * math.pi * 2
			local out = head:VectorToWorldSpace(Vector3.new(math.cos(a), 0, math.sin(a) * 0.55))
			local axis = (-ahead + out * 0.3).Unit
			local x = (out - axis * out:Dot(axis)).Unit
			local base = head * Vector3.new(math.cos(a) * 6, -4, math.sin(a) * 4 - 3.4)
			local high =
				body.bend(arm, CFrame.fromMatrix(base, x, axis, x:Cross(axis)), SWIM, now, 1.1, nil)
			-- Не ближе двух студов к стеклу: это тень, а не рука.
			body.place(arm, Vector3.new(0, math.min(0, high - 2.4), 0))
			body.wet(arm, nil)
			body.shade(arm, 0)
			body.glow(arm, now, 0, 0.12)
		end
	end

	-- Глаз поднимается к стеклу, смотрит по сторонам и на игрока, моргает и уходит.
	local function peek(e: Event, t: number, now: number, eyeAt: Vector3, anger: number, dt: number)
		headParked = false
		local quick = e.long == TENSE
		local up = if quick then smooth(0.1, 1, t) else smooth(0.4, 2.8, t)
		local down = if quick then smooth(4.6, 5.9, t) else smooth(11, 13.4, t)
		local near = up * (1 - down)
		local bob = Vector3.new(
			math.sin(now * 0.7) * 0.5,
			math.sin(now * 1.1) * 0.22,
			math.cos(now * 0.6) * 0.5
		)
		local spot = e.at + bob - Vector3.new(0, 0.85 + 3.35 + HIDDEN * (1 - near), 0)
		-- Голова запрокинута так, что глаз смотрит прямо вверх; второй глаз — глубже.
		local turned = CFrame.Angles(0, e.angle + math.sin(now * 0.31) * 0.2 + down * 0.7, 0)
			* CFrame.Angles(math.rad(30) + math.sin(now * 0.5) * 0.04, 0, 0)
			* CFrame.Angles(0, 0, e.side * 0.2)
		local socket = Vector3.new(4.1 * e.side, 6.1, -3.4) + KrakenBody.EyeRest * 0.7
		local head = turned + (spot - turned:VectorToWorldSpace(socket))
		body.head(head)
		body.shade("head", 0.1 + 0.5 * near ^ 3)
		-- Взгляд прыгает и замирает, как у живого.
		local goal = Vector3.new(0, 1, 0)
		for _, step in e.gaze do
			if t >= step.at then
				goal = step.look
			end
		end
		-- Игрок рядом: зрачки ведут его, куда бы он ни шёл. У каждого на экране — его самого.
		local character = player.Character
		local face = if character then character:FindFirstChild("Head") else nil
		local close = face and face:IsA("BasePart") and (face.Position - CENTER).Magnitude < WATCH
		if close then
			goal = ((face :: BasePart).Position - pupilAt).Unit
		elseif goal == Vector3.zero then
			goal = (eyeAt - spot).Unit
		end
		gazeNow = gazeNow:Lerp(goal, 1 - math.exp(-(if close then 11 else 16) * dt))
		local open = near ^ 2 * (if anger > 0.3 then 1.05 else 0.92)
		-- Щурится, когда разглядывает игрока.
		local gape = math.max(0.02, open * (1 - blinkAt(t, e.arm)))
		local at = body.eye(e.side, head, gazeNow, gape, 0.7)
		pupilAt = at
		body.eye(-e.side, head, gazeNow, gape * 0.7, 0)
		body.light(at + Vector3.new(0, 2.6, 0), 1.6 * open)
		-- Стекло запотевает от дыхания.
		local breath = near ^ 4 * (0.55 + 0.45 * math.sin(now * 1.7))
		water.breath(e.at + turned.LookVector * Vector3.new(4.4, 0, 4.4), breath)
	end

	-- В глубине ползут руки: видно только тени.
	local function lurk(e: Event, t: number, now: number)
		for i = 1, 3 do
			local index = (e.arm + i * 2 - 1) % ARMS + 1
			parked[index] = false
			local arm = body.arms[index]
			arm.flow = 0.8
			local away = 1
				- smooth(0.3 + i * 0.7, 3.4 + i * 0.7, t) * (1 - smooth(9 + i, 12 + i, t))
			local shape = KrakenBody.blend(LURK, LURK, 0)
			shape.turn = (2.2 + 0.5 * math.sin(now * 0.4 + i)) * (if i % 2 == 0 then 1 else -1)
			local a = e.angle + i * 2.1 + t * 0.05
			local high = body.bend(arm, upright(a, 11, 0), shape, now, 0.7, nil)
			local drop = 3.4 + i * 0.5 + math.sin(now * 0.6 + i) + HIDDEN * away
			body.place(arm, Vector3.new(0, high - drop, 0))
			body.wet(arm, nil)
			body.shade(arm, 0.06)
			body.glow(arm, now, 0, 0.3)
		end
	end

	-- Снаружи ---------------------------------------------------------------------------------------

	-- Повадка руки: через разные промежутки меняется, порядок у каждой свой.
	local function habit(index: number, since: number): Pose
		local period = 2.3 + (index * 0.61) % 1.4
		local clockwise = (since + index * 1.37) / period
		local n = math.floor(clockwise)
		local function at(k: number): Pose
			return IDLES[(k * 7 + index * 5 + k // 3) % #IDLES + 1]
		end
		return KrakenBody.blend(at(n - 1), at(n), smooth(0, 0.45, clockwise - n))
	end

	-- Рука снаружи без заказа. Боковые и задние изредка бьют по ободу. Второе число — насколько лежит.
	local function outside(index: number, since: number): (Pose, number, number)
		local free = habit(index, since)
		if index <= 2 then
			return free, 0, -1
		end
		local clockwise = since - 0.7 - ((index * 5) % ARMS) * CYCLE / ARMS
		local turn = math.floor(clockwise / CYCLE)
		local t = clockwise - turn * CYCLE
		if turn < 0 or (turn * 3 + index) % 4 ~= 1 then
			return free, 0, -1
		end
		if t < 0.7 then
			return KrakenBody.blend(free, RAISE, smooth(0, 0.6, t)), 0, -1
		end
		if t < 1.7 then
			local down = math.clamp((t - 0.7) / 0.2, 0, 1) ^ 2
			return KrakenBody.blend(RAISE, SLAM, down), down, if t >= 0.9 then turn else -1
		end
		local up = smooth(1.7, 2.7, t)
		return KrakenBody.blend(SLAM, free, up), 1 - up, turn
	end

	-- Уход: насколько рука index уже под водой и насколько утонула голова.
	local function diveOf(index: number, gone: number, beaten: boolean): number
		local leaveAt = if beaten then 1.3 + index * 0.42 else 0.3 + index * 0.35
		return if gone < 0 then 0 else smooth(0, 1.1, gone - leaveAt)
	end
	local function sinkOf(gone: number, beaten: boolean): number
		return if gone < 0
			then 0
			elseif beaten then smooth(2.1, 5.2, gone)
			else smooth(0.8, F.Leave - 0.6, gone)
	end

	-- Земля вокруг люка, по ней стелются руки. Высоту каждой клетки узнаём один раз за прорыв.
	local CELL = 2
	local heights: { [number]: number } = {}
	local function ground(x: number, z: number): number
		local i, j = math.round((x - CENTER.X) / CELL), math.round((z - CENTER.Z) / CELL)
		local key = i * 1000 + j
		local high = heights[key]
		if not high then
			local under = Rubble.ground(CENTER + Vector3.new(i * CELL, 1, j * CELL))
			high = if under then under.at.Y else TOP
			heights[key] = high
		end
		return high
	end

	-- since — сколько секунд он снаружи; gone — сколько уходит (меньше нуля — ещё не уходит).
	local function surfaced(now: number, since: number, gone: number, beaten: boolean, dt: number)
		headParked = false
		if since < 0.1 then
			table.clear(heights)
		end
		local face = heading or 0
		local toFace = Vector3.new(math.cos(face), 0, math.sin(face))
		local rage = Kraken.rage
		local fury = 0.35 + 0.35 * rage + (0.2 + 0.1 * rage) * math.sin(now * (4 + 4 * rage))
		local burn, shock = Kraken.suffers("burn", now), Kraken.suffers("shock", now)
		local frost, shove = Kraken.suffers("frost", now), Kraken.suffers("shove", now)
		local duck = Kraken.suffers("duck", now)
		-- Во льду его часы почти стоят: от них считаются и повадки, и пружины.
		lag += math.min(dt, 0.2) * 0.9 * frost
		local idle = now - lag
		local pace = 1 - 0.8 * frost
		-- Побеждён: сначала мечется, потом руки по одной уходят под воду, голова крутится и тонет.
		local daze = if beaten and gone >= 0 then 1 - smooth(1.1, 1.7, gone) else 0
		local sink = sinkOf(gone, beaten)

		-- Голова и лицо: повадка в покое, поверх неё — то, что ведёт бой.
		local risen = smooth(0.45, 2.1, since)
		local look = KrakenHead.rest()
		local move: Move =
			{ forward = 0, lift = 0, side = 0, pitch = 0, roll = 0, yaw = 0, flare = 0, dive = 0 }
		local slow, quick = idle * 0.31, idle * 0.83
		look.jaw = 0.14 + 0.2 * math.max(0, math.noise(slow, 3)) + 0.12 * rage
		look.brow = 0.35 + 0.35 * rage + 0.6 * math.noise(quick * 0.6, 11)
		look.fins = 0.35 + 0.6 * math.noise(slow, 21)
		look.tongue = math.max(0, math.noise(slow * 0.8, 31) - 0.22) * 2
		look.throat = 0.12 + 0.3 * rage
		look.breath = 0.12 * math.sin(idle * (1.6 + rage))
		move.side = 2.2 * math.noise(slow, 41)
		move.forward = 1.4 * math.noise(slow, 51)
		move.lift = 1.1 * math.sin(idle * 1.25)
		move.roll = 0.22 * math.noise(quick, 61)
		move.yaw = 0.3 * math.noise(quick * 0.7, 71)
		move.pitch = 0.05 + 0.16 * math.noise(quick, 81)
		-- Вырвался: рёв на весь пляж, руки веером.
		local roar = smooth(0.7, 1.1, since) * (1 - smooth(2.3, 2.9, since))
		if roar > 0 then
			look.jaw, look.throat = mix(look.jaw, 1, roar), mix(look.throat, 0.9, roar)
			look.brow, look.fins = mix(look.brow, 1, roar), mix(look.fins, 1, roar)
			look.shiver, look.tongue = roar, roar * 0.7
			move.pitch, move.flare = mix(move.pitch, -0.28, roar), roar
		end
		local doing = act
		if doing and gone < 0 and now >= doing.begins then
			if now < doing.ends then
				doing.frame(now - doing.begins, look, move)
			else
				act = nil
			end
		end
		if gone < 0 and burn > 0 then
			-- Горит: мотает головой, орёт, ныряет подбородком к воде — тушит.
			look.jaw = mix(look.jaw, 0.75 + 0.35 * math.sin(now * 13), burn)
			look.tongue, look.shiver =
				mix(look.tongue, 0.8, burn), math.max(look.shiver, 0.5 * burn)
			look.brow, look.fins = mix(look.brow, -0.8, burn), mix(look.fins, 1, burn)
			move.yaw += math.sin(now * 8.3) * 0.5 * burn
			move.roll += math.sin(now * 11.7) * 0.3 * burn
			move.side += math.sin(now * 6.1) * 3 * burn
			move.pitch += (0.18 + 0.4 * math.sin(now * 5.2)) * burn
			move.lift += (math.abs(math.sin(now * 5.2)) * -4 + 1.5) * burn
		end
		if gone < 0 and shock > 0 then
			-- Свело судорогой: вытянулся, оскалился, мелко бьётся.
			look.jaw = mix(look.jaw, 0.45 + 0.2 * math.noise(now * 19, 3), shock)
			look.shiver, look.stretch = math.max(look.shiver, 1.6 * shock), 0.9 * shock
			look.brow, look.fins = mix(look.brow, -1, shock), mix(look.fins, 1, shock)
			move.pitch = mix(move.pitch, -0.24, shock)
			move.side += math.noise(now * 16, 7) * 2.6 * shock
			move.roll += math.noise(now * 14, 17) * 0.3 * shock
			move.lift += 1.6 * shock
			move.flare = math.max(move.flare, 0.75 * shock)
		end
		if gone < 0 and frost > 0 then
			look.jaw, look.brow = mix(look.jaw, 0.4, frost), mix(look.brow, -0.6, frost)
			look.shiver, look.breath =
				math.max(look.shiver, 0.22 * frost), look.breath * (1 - frost)
		end
		if gone < 0 and shove > 0 then
			-- Плазма отбрасывает назад и вверх, руки взлетают.
			look.jaw, look.brow = mix(look.jaw, 0.9, shove), mix(look.brow, -0.9, shove)
			move.forward -= 9 * shove
			move.lift += 2.4 * shove
			move.pitch -= 0.5 * shove
			move.flare = math.max(move.flare, 0.9 * shove)
		end
		if gone < 0 and duck > 0 then
			-- Удар сверху вбивает его в логово.
			look.jaw, look.brow = mix(look.jaw, 0.8, duck), mix(look.brow, -1, duck)
			look.stretch = mix(look.stretch, -1, duck)
			move.lift -= 11 * duck
			move.pitch += 0.35 * duck
			move.flare = math.max(move.flare, 0.8 * duck)
		end
		if gone >= 0 then
			look.jaw, look.shiver = if beaten then 0.9 else 0.2, daze
			look.brow, look.tongue = if beaten then -0.6 else 0.4, if beaten then 0.9 else 0
			look.throat = 0.5 * daze
			move.roll += math.sin(now * 17) * 0.2 * daze
			move.yaw += math.sin(now * 13) * 0.3 * daze
			move.pitch = if beaten then mix(-0.45, 0.2, smooth(1.2, 2.4, gone)) else 0
			move.flare = daze * 0.6
		end
		look.jaw = math.max(look.jaw, math.min(1, math.abs(pain) * 0.5))
		if dt > 0 then
			local rest = math.min(dt, 0.2) * pace
			while rest > 0 do
				local h = math.min(rest, 1 / 90)
				rest -= h
				for key, goal in move :: any do
					local spring = lean[key]
					spring.v += ((goal - spring.x) * 110 - spring.v * 11.5) * h
					spring.x += spring.v * h
				end
			end
		end
		if jolted > 0 then
			-- Толчок расходится по телу: мантия сплющилась, руки дёрнуло от раны.
			if body.titan then
				body.titan.jolt(jolted)
			end
			for index, arm in body.arms do
				for link = 4, LINKS do
					arm.speeds[link] += Vector3.new(
						math.noise(index, 1.5, now) * 60 - toFace.X * 16,
						18 + math.noise(index, 9.5, now) * 40,
						math.noise(index, 5.5, now) * 60 - toFace.Z * 16
					) * jolted * link / LINKS
				end
			end
			jolted = 0
		end

		for index, arm in body.arms do
			parked[index] = false
			local rise = math.clamp((since - index * 0.07) / 0.8, 0, 1)
			-- Вырывается с перелётом: чуть выше, чем нужно, и оседает.
			local over = 1 + 2.4 * (rise - 1) ^ 3 + 1.4 * (rise - 1) ^ 2
			local dive = diveOf(index, gone, beaten)
			local shape, lying, landed = outside(index, since - lag)
			if gone >= 0 then
				shape, lying, landed = LASH, 0, -1
			end
			local order = orders[index]
			local aimed, strikeAt, lift, taut, hard, streak = 0, 0, 0, 0, false, false
			local prey: Vector3? = nil
			if order and (now > order.ends or gone >= 0) then
				orders[index] = nil
			elseif order and now >= order.from then
				local t = now - order.land
				local down = math.clamp((t + order.early + order.quick) / order.quick, 0, 1) ^ 2
				local back = math.min(0.85, order.ends - order.land - 0.05)
				local up = smooth(order.ends - order.land - back, order.ends - order.land, t)
				local raise = smooth(order.from - order.land, -order.early - order.quick - 0.05, t)
				local raised = KrakenBody.blend(shape, order.cock, raise)
				shape = KrakenBody.blend(KrakenBody.blend(raised, order.shape, down), shape, up)
				lying = order.lying * down * (1 - up)
				lift = order.lift
				hard = order.hard
				landed = if t >= 0 and hard then math.floor(order.land * 10) else -1
				aimed, strikeAt = raise * (1 - up), order.turn(t)
				taut = down * (1 - up)
				streak = t > -order.quick - order.early and t < 0.3
				if order.prey and t < order.ends - order.land then
					prey = order.prey()
					taut = 0.35 + 0.3 * down
				end
			end
			-- Хлещет по себе и по воде, каждая рука вразнобой.
			local wild = burn * (1 - aimed)
			if wild > 0 then
				shape = KrakenBody.blend(shape, LASH, 0.8 * wild)
				lying *= 1 - wild
				landed = if wild > 0.3 then -1 else landed
				shape.lean += 0.55 * math.sin(now * (5.1 + index * 0.7) + index * 2.3) * wild
				shape.bend += 1.5 * math.sin(now * (6.3 + index * 0.9) + index * 1.7) * wild
				shape.tail += 1.1 * math.sin(now * (8.9 + index * 0.5) + index) * wild
				shape.sway += 0.7 * wild
			end
			shape = KrakenBody.blend(shape, FLARE, lean.flare.x * (1 - aimed))
			shape = KrakenBody.blend(shape, DIVE, smooth(0, 0.4, dive))
			shape.lean += pain * 0.05
			shape.wiggle += daze * 0.3
			shape.sway += daze * 0.5
			local a = turnTo(index / ARMS * math.pi * 2, face + math.rad(FAN[index]), rise)
			if beaten and gone > 1.2 then
				a += (gone - 1.2) ^ 2 * 0.22 -- водоворот закручивает и руки
			end
			a = turnTo(a, strikeAt, aimed)
			local lively = 1.35 + daze * 1.4 + rage * 0.5 + 0.6 * burn
			if shock > 0 then
				for link = 3, LINKS do
					arm.speeds[link] += Vector3.new(
						math.noise(now * 23, index, link),
						math.noise(now * 23, index + 9, link),
						math.noise(now * 23, index + 19, link)
					) * 620 * shock * math.min(dt, 0.05)
				end
			end
			local radius = mix(11.4, mix(10.2, 6.4, dive), rise)
			-- Вырвался — бешено извиваются, потом спокойнее. На ударе рука собрана.
			arm.flow = (1 - aimed)
				* (1 - smooth(0, 0.5, dive))
				* (1 + 0.7 * (1 - smooth(1.2, 3.6, since)) + 0.8 * burn)
				* (1 - 0.7 * frost)
				* (1 - 0.6 * shock)
			local skull = if risen > 0.6 and sink < 0.2 then Kraken.face else nil
			if prey and order then
				local t = now - order.land
				local grip = smooth(-0.14, 0.02, t)
				local near = smooth(order.from - order.land, 0, t)
				local frame = upright(a, 8.5, -5)
				local start = arm.spots[LINKS]
				body.reach(arm, frame, start:Lerp(prey, near), grip)
				body.follow(arm, dt, taut, ground, skull)
			else
				local high, low = body.bend(arm, upright(a, radius, 0), shape, idle, lively, nil)
				local stand = mix(-14.5 + math.sin(idle * 1.7 + index) * 0.8, low + lift, lying)
				stand -= 3 * duck
				local base = mix(high - 6, stand, over) - dive * 52
				if index <= 4 then
					base -= 34 * math.max(0, lean.dive.x) * (1 - aimed)
				end
				local shift = Vector3.new(0, base, 0)
				for link = 1, LINKS do
					arm.at[link] += shift
				end
				body.follow(arm, dt * pace, taut, ground, skull)
			end
			body.place(arm, Vector3.zero)
			body.streak(arm, streak)
			body.shade(arm, 1)
			body.glow(arm, now, if streak then 1 else fury, if streak then 1.3 else 1)
			body.wet(
				arm,
				if rise > 0.3 and dive < 0.6 then 5 + math.floor(now * 3 + index * 2) % 7 else nil
			)
			if landed >= 0 and landed ~= slammed[index] then
				slammed[index] = landed
				-- По бойцу бьёт мимо воды: там летят камни (client/Rubble), а плещет у обода.
				local rim = CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * 12
				water.splash(if hard then rim else arm.at[9].Position, 1.5)
				play(thud, (if hard then 0.42 else 0.52) + index * 0.02, if hard then 0.9 else 0.5)
				shake(if hard then 0.8 else 0.25)
			elseif landed < 0 then
				slammed[index] = -1
			end
			if dive > 0.45 and not dived[index] then
				dived[index] = true
				water.splash(CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * radius, 1.9)
				play(burstSound, 1.1 + index * 0.05, 0.16)
			end
		end

		-- Щупальца под землёй: ползут змейкой, вырываются, держат добычу и уходят обратно.
		if snare and (now > snare.ends or gone >= 0) then
			snare = nil
		end
		for index, arm in body.spikes do
			local one = snare
			if one and now > one.starts then
				spiked[index] = true
				crawl(one, index, arm, now, dt)
				body.place(arm, Vector3.zero)
				body.shade(arm, 1)
				body.glow(arm, now, 1, 1.2)
			elseif spiked[index] then
				spiked[index] = false
				arm.loose = true
				body.bend(arm, upright(0, 0, -70), STUCK, 0, 1, nil)
				body.place(arm, Vector3.zero)
			end
		end
		if gone < 0 then
			mended = false
		elseif not mended then
			mended = true
			Rubble.mend()
		end

		-- Голова: всплывает с качкой, смотрит на бойца, от удара отшатывается и жмурится.
		local bounce = math.sin(math.clamp((since - 1.6) / 1.2, 0, 1) * math.pi) * 1.6
		local spin = if beaten and gone > 1.6 then (gone - 1.6) ^ 2 * 0.55 else 0
		local target = Kraken.watch
			or Kraken.foe
			or (workspace.CurrentCamera.CFrame.Position - Vector3.new(0, 2, 0))
		local wince = math.clamp((os.clock() - hurtAt) / 0.5, 0, 1)
		local titan = body.titan
		local middle = Vector3.zero
		local gape = mix(0.03, 0.95, wince) * (1 - 0.9 * blinkAt(since, 3))
		if daze > 0 then
			gape *= 1 - 0.92 * daze
		end
		if titan then
			local height = mix(-36, 0, risen) + bounce + lean.lift.x - sink * 40
			local base = CENTER + Vector3.new(0, height, 0) + toFace * (lean.forward.x - pain * 1.9)
			local head = CFrame.lookAlong(base, toFace)
				* CFrame.new(lean.side.x, 0, 0)
				* CFrame.Angles(0, lean.yaw.x + spin, 0)
				-- Кланяется от основания под водой, а не вокруг своей середины.
				* CFrame.new(0, -9, 2)
				* CFrame.Angles(-lean.pitch.x + pain * 0.2, 0, lean.roll.x)
				* CFrame.new(0, 9, -2)
			Kraken.face = head
			Kraken.titan = titan
			titan.step(head, look, idle, dt * pace)
			titan.glow(now, fury)
			-- Брови опущены — щурится, подняты — глаза навыкате.
			local brow = titan.brow()
			gape *= 1 - 0.22 * math.clamp(brow, 0, 1)
			local dart = Vector3.new(math.noise(now * 2.3, 5), math.noise(now * 2.3, 15), 0) * 0.22
			for _, side in { -1, 1 } do
				local at = head * (KrakenHead.Eye * Vector3.new(side, 1, 1))
				local aimAt = head:PointToObjectSpace(target) - head:PointToObjectSpace(at)
				-- Зрачок не закатывается за край глазницы.
				local gaze = Vector3.new(
					math.clamp(aimAt.X, -math.abs(aimAt.Z), math.abs(aimAt.Z)),
					math.clamp(aimAt.Y, -math.abs(aimAt.Z), math.abs(aimAt.Z)),
					-math.abs(aimAt.Z) - 0.5
				).Unit + dart
				middle += body.eye(
					side,
					head,
					head:VectorToWorldSpace(gaze.Unit),
					gape,
					0.1 + 0.3 * math.clamp(-brow, 0, 1),
					true
				) / 2
			end
			body.head(CFrame.new(CENTER - Vector3.new(0, 70, 0)))
		else
			local height = mix(-17, 4.6, risen) + bounce + lean.lift.x - sink * 26
			local head = CFrame.lookAlong(
				CENTER + Vector3.new(0, height, 0) + toFace * (lean.forward.x - 1.2 - pain * 1.3),
				toFace
			) * CFrame.Angles(0, lean.yaw.x + spin, lean.roll.x) * CFrame.Angles(
				math.rad(-34) - lean.pitch.x + pain * 0.17,
				0,
				0
			)
			Kraken.face = head
			Kraken.titan = nil
			body.head(head)
			for _, side in { -1, 1 } do
				local at = head * Vector3.new(4.1 * side, 6.1, -3.4)
				middle += body.eye(side, head, (target - at).Unit, gape, 0.2) / 2
			end
		end
		body.shade("head", 1)
		body.light(middle + toFace * 3, 1.2 * gape + 1.5 * look.throat)
		Kraken.out = risen * (1 - sink)
		-- Захлопнул воду за собой: столб брызг и волна по ободу.
		if sink > 0.72 and not gulped then
			gulped = true
			water.splash(CENTER, if beaten then 5 else 2.6)
			water.wave(if beaten then 1.5 else 0.9)
			play(burstSound, if beaten then 0.6 else 0.85, 0.2)
			shake(if beaten then 0.9 else 0.4)
		end
		if dt > 0 then
			-- Отдача: пружина с затуханием. Мелкими шагами: на редких кадрах (меньше восьми в секунду)
			-- она раскачивается до бесконечности, и голова пропадает.
			local rest = math.min(dt, 0.5)
			while rest > 0 do
				local h = math.min(rest, 1 / 60)
				painSpeed += (-pain * 90 - painSpeed * 9) * h
				pain += painSpeed * h
				rest -= h
			end
		end
	end

	RunService.RenderStepped:Connect(function(dt: number)
		local openAt, closeAt = gate:GetAttribute("OpenAt"), gate:GetAttribute("CloseAt")
		local camera = workspace.CurrentCamera
		if typeof(openAt) ~= "number" or typeof(closeAt) ~= "number" or not camera then
			return
		end
		local now = workspace:GetServerTimeNow()
		local left = openAt - now
		local beaten = gate:GetAttribute("Beaten") == true
		local gulp = if beaten then F.Flee else F.Leave -- столько он уходит под воду
		local ends = closeAt + gulp + F.Close
		local out = left <= 0 and now < ends
		local text = if out
			then (if now < closeAt
				then "🐙 KRAKEN!!!"
				elseif beaten then "🐙 DEFEATED!"
				else "🐙 SEE YOU...")
			else "🐙 KRAKEN\n" .. count(left)
		-- Когда бой начался, всё это видно на полосе здоровья (Controllers/KrakenFight).
		clock.Visible = not out or gate:GetAttribute("MaxHealth") == 0
		if text ~= shownText then
			shownText = text
			clock.Text = text
			clock.TextColor3 = if left < 60
				then Color3.fromRGB(255, 80, 70)
				else Color3.fromRGB(150, 240, 255)
			-- Снаружи голова выше таблички.
			clockGui.StudsOffsetWorldSpace = Vector3.new(0, if out then 12 else 0, 0)
		end

		local eyeAt = camera.CFrame.Position
		local near = (eyeAt - CENTER).Magnitude < RANGE
		local parent = if near then workspace else nil
		if water.root.Parent ~= parent then
			water.root.Parent = parent
			body.model.Parent = parent
		end
		if not near then
			-- Вернётся камера — всё начнётся как для только что вошедшего: без этого уход Кракена
			-- оставался без всплесков.
			wasOut = false
			Kraken.out = 0
			return
		end

		local anger = math.clamp((60 - left) / 60, 0, 1)
		local mood: KrakenWater.Mood =
			{ anger = anger, open = 0, churn = 0, whirl = 0, ink = 0, glow = 0 }
		if out then
			event = nil
			body.silhouette(false)
			local since, gone = now - openAt, now - closeAt
			local most, left2 = gate:GetAttribute("MaxHealth"), gate:GetAttribute("Health")
			Kraken.rage = if typeof(most) == "number"
					and typeof(left2) == "number"
					and most > 0
				then 1 - math.clamp(left2 / most, 0, 1)
				else 0
			if not wasOut then
				table.clear(orders)
				snare = nil
				act = nil
				for _, arm in body.arms do
					arm.loose = true
				end
				-- Застал его уже уходящим: что ушло под воду раньше, второй раз не плещет.
				for i = 1, ARMS do
					dived[i] = diveOf(i, gone, beaten) > 0.45
				end
				gulped = sinkOf(gone, beaten) > 0.72
				heading = nil
				pain, painSpeed = 0, 0
				moaned, growlAt = gone > 1, now + 9
				if since < 1.5 then
					-- Пасть раскрывается через 0,7 секунды после взрыва.
					task.delay(math.max(0, 0.65 - since), voice, "rise", 1)
					play(burstSound, 0.7, 0.2)
					water.shatter()
					water.splash(CENTER, 4.2)
					water.wave(1.1)
					shake(1)
				end
			end
			-- Лицом к своему бойцу, а у зрителя — к нему самому.
			local character = player.Character
			local root = if character then character.PrimaryPart else nil
			local watch = Kraken.foe
				or (
					if root and (root.Position - CENTER).Magnitude < 70
						then root.Position
						else eyeAt
				)
			local want = math.atan2(watch.Z - CENTER.Z, watch.X - CENTER.X)
			heading = if heading then turnTo(heading, want, 1 - math.exp(-3.2 * dt)) else want
			Kraken.heading = heading :: number
			surfaced(now, since, gone, beaten, dt)
			if gone > 0.3 and not moaned then
				moaned = true
				voice(if beaten then "beaten" else "idle", 1)
			elseif gone < 0 and most == 0 and now > growlAt then
				growlAt = now + rng:NextNumber(9, 14)
				voice("idle", 0.8)
			end
			mood.open = 1 - math.clamp((gone - gulp + 0.6) / F.Close, 0, 1)
			mood.churn = 0.35
				+ 0.65 * (1 - smooth(1, 3, since))
				+ (if gone > 0 then 0.6 * (1 - smooth(4, 6.5, gone)) else 0)
			if gone > 0 then
				mood.churn *= 1 - smooth(4.4, 6.6, gone)
			end
			if beaten and gone > 1.4 then
				mood.whirl = smooth(1.4, 2.4, gone) * (1 - smooth(5.6, 7.2, gone))
				mood.ink = smooth(4.2, 5.2, gone) * (1 - smooth(6.4, 7.8, gone))
			end
			mood.anger = if gone > 0 then 1 - smooth(1, 6, gone) else 1
			wasGone = false
		else
			Kraken.out = 0
			if not wasGone then
				-- Люк закрыт: стекло снова на месте, запотело изнутри.
				wasGone = true
				water.slap(CENTER, 1.6)
				for i = 1, ARMS do
					park(i)
				end
				parkHead()
			end
			-- Очередное событие под стеклом.
			local key = if left > 0 then (plan(openAt, left)) else nil
			if not key then
				event = nil -- он ушёл, а новый срок сервер назначит через миг
			elseif not event or event.key ~= key then
				if not key:find("last") then
					for i = 1, ARMS do
						park(i)
					end
				end
				parkHead()
				water.breath(CENTER, 0)
				event = newEvent(openAt, left, (tonumber(key:match("%d+$")) or 0) + 1)
				local kind = if event then event.kind else ""
				body.silhouette(kind == "shadow" or kind == "lurk")
			end
			local e = event
			if e then
				local t = now - e.start
				if e.kind == "slap" then
					slap(e, t, now)
					if e.long == LAST then
						-- Прошлые удары последних секунд: руки держатся на стекле.
						for n = 1, e.arm - 1 do
							local old = newEvent(openAt, 10 - (n - 0.5) * LAST, n)
							if old then
								slap(old, now - old.start, now, true)
							end
						end
					end
					body.glow(body.arms[e.arm], now, anger * 0.5, 0.9)
				elseif e.kind == "shadow" then
					-- Вода светлеет изнутри, и на этом свете видно, как он проплывает.
					mood.glow = smooth(0.1, e.long * 0.16, t)
						* (1 - smooth(e.long * 0.76, e.long * 0.95, t))
					shadow(e, t, now)
				elseif e.kind == "eye" then
					peek(e, t, now, eyeAt, anger, dt)
				else
					mood.glow = 0.7 * smooth(0.4, 3, t) * (1 - smooth(10.5, 13.4, t))
					lurk(e, t, now)
				end
			end
		end
		wasOut = out
		water.step(dt, now, mood)

		-- Вспышка от удара, а под ней — цвет того, что с ним сейчас: иней, жар, заряд.
		local since = os.clock() - flashAt
		local amount, color = if since < 0.3 then flashPower * (1 - since / 0.3) else 0, flashColor
		for kind, tint in TINTS do
			local k = tint.power * Kraken.suffers(kind, now)
			if k > amount then
				amount, color = k, tint.color
			end
		end
		body.flash(amount, color)

		-- Тряска: рядом с люком каждый удар чувствуется. В бою её передаёт ScreenFx (shake выше).
		local distance = (eyeAt - CENTER).Magnitude
		local kick = shakePower * math.exp(-(os.clock() - shakeAt) * 6) + (if out then 0.05 else 0)
		if kick > 0.004 and distance < 60 and camera.CameraType == Enum.CameraType.Custom then
			local power = kick * (1 - distance / 60)
			camera.CFrame *= CFrame.new(
				math.noise(now * 21, 1) * power,
				math.noise(now * 23, 7) * power,
				0
			)
		end
	end)
end

return Kraken
