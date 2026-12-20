--!strict
-- Все движения плюша. Каждое — функция, которая дописывает позу на момент времени.
-- Ключевые позы складываются с весами, поэтому переходы получаются без рывков.
-- Стоя мишка не тянется и не сжимается, как пластилин: таз опускается, а колени и ступни
-- сами подстраиваются под него (Clips.plant).

local Rig = require(script.Parent.Rig)

type Pose = Rig.Pose

local add, both, put, mix, reach = Rig.add, Rig.both, Rig.put, Rig.mix, Rig.reach
local sin, cos, pi = math.sin, math.cos, math.pi

local Clips = {}

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end
Clips.smooth = smooth

-- Плавно войти и выйти: 0 → 1 → 0.
local function envelope(t: number, duration: number, fadeIn: number, fadeOut: number): number
	return smooth(0, fadeIn, t) * (1 - smooth(duration - fadeOut, duration, t))
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function lerpFoot(a: number, b: number, t: number): number
	return a + (b - a) * smooth(0, 1, t)
end

Clips.envelope = envelope

-- Парабола прыжка: 0 в начале и в конце, 1 в середине.
local function arc(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return 4 * t * (1 - t)
end

Clips.arc = arc

-- Ключевые позы -----------------------------------------------------------------

type Key = { [string]: { number } }

-- Кость без буквы стороны (Arm, Leg) — обе лапки сразу.
local function pose(key: Key, planted: boolean?): Pose
	local result = Rig.newPose()
	for bone, v in key do
		local apply = if Rig.INDEX[bone] then add else both
		apply(result, bone, v[1] or 0, v[2] or 0, v[3] or 0, v[4], v[5], v[6])
	end
	if planted then
		Rig.step(result, "L", 0, 0, 0, 0, 0)
		Rig.step(result, "R", 0, 0, 0, 0, 0)
	end
	return result
end

local STAND = pose({
	Body = { 0, 0, 0, 0, -0.015, 0 },
	Arm = { 2, -6, 24 },
	Fore = { 16 },
	Hand = { 8 },
}, true)

-- Сидит на попе, лапки спокойно лежат на ножках.
local SIT = pose({
	Body = { 2, 0, 0, 0, 0, 0.24 },
	Chest = { -4, 0, 0 },
	Arm = { 24, -24, 24 },
	Fore = { 34 },
	Hand = { 12 },
	Leg = { 84, 0, 16 },
	Shin = { 12 },
	Foot = { 8, 8, 0 },
})

-- Лапки за спиной, мишка на них облокотился.
local BACK = pose({
	Body = { 20, 0, 0, 0, 0, 0.2 },
	Chest = { 6, 0, 0 },
	Head = { -14, 0, 0 },
	Shoulder = { 10, -8, 0 },
	Arm = { -48, 10, 20 },
	Fore = { 4 },
	Hand = { 0, 0, -30 },
	Leg = { 68, 0, 15 },
	Shin = { 14 },
	Foot = { 6, 10, 0 },
})

local CROUCH = pose({
	Body = { -20, 0, 0, 0, -0.24, 0.12 },
	Chest = { -6, 0, 0 },
	Head = { 18, 0, 0 },
	Arm = { -18, 0, 30 },
	Fore = { 34 },
}, true)

-- Таз уходит назад, лапки вперёд для равновесия: вот-вот плюхнется на попу.
local DROP = pose({
	Body = { -14, 0, 0, 0, 0, 0.22 },
	Chest = { -6, 0, 0 },
	Head = { 12, 0, 0 },
	Arm = { 48, 0, 26 },
	Fore = { 22 },
	Leg = { 92, 0, 12 },
	Shin = { 78 },
	Foot = { 4, 4, 0 },
})

local SIT_SQUASH = pose({
	Body = { 5, 0, 0, 0, 0, 0.24 },
	Chest = { -10, 0, 0 },
	Head = { -8, 0, 0 },
	Shoulder = { 8 },
	Arm = { 20, -10, 40 },
	Fore = { 30 },
	Leg = { 94, 0, 18 },
	Shin = { 20 },
	Foot = { 10, 8, 0 },
})

-- Наклонился вперёд и подобрал под себя ножки.
local LEAN = pose({
	Body = { -14, 0, 0, 0, 0, 0.22 },
	Chest = { -14, 0, 0 },
	Head = { 20, 0, 0 },
	Arm = { 30, -10, 26 },
	Fore = { 24 },
	Leg = { 98, 0, 14 },
	Shin = { 84 },
	Foot = { 2, 4, 0 },
})

local TUCK = pose({
	Body = { -30, 0, 0, 0, -0.27, 0.14 },
	Chest = { -8, 0, 0 },
	Head = { 26, 0, 0 },
	Arm = { 10, 0, 30 },
	Fore = { 30 },
}, true)

-- Выпрямился с лёгким запасом, лапки по инерции разошлись.
local STRETCH = pose({
	Body = { 2, 0, 0, 0, -0.005, 0 },
	Chest = { 5, 0, 0 },
	Head = { 5, 0, 0 },
	Shoulder = { 8 },
	Arm = { 6, 10, 42 },
	Fore = { 22 },
}, true)

local AIR = pose({
	Body = { -5, 0, 0 },
	Chest = { 6, 0, 0 },
	Head = { 5, 0, 0 },
	Shoulder = { 12 },
	Arm = { 4, 40, 112 },
	Fore = { 34 },
	LegL = { 46, 0, 8 },
	LegR = { 4, 0, 10 },
	ShinL = { 62 },
	ShinR = { 52 },
	FootL = { -8 },
	FootR = { -22 },
	EarL = { 0, 0, -10 },
	EarR = { 0, 0, 10 },
})

local LAND = pose({
	Body = { -16, 0, 0, 0, -0.25, 0.08 },
	Chest = { -6, 0, 0 },
	Head = { 8, 0, 0 },
	Arm = { 16, 20, 58 },
	Fore = { 36 },
}, true)

-- Лапки отходят в стороны и назад перед тем, как опереться.
local REACH = pose({
	Body = { 9, 0, 0, 0, 0, 0.22 },
	Chest = { 3, 0, 0 },
	Head = { -4, 0, 0 },
	Arm = { -14, 0, 44 },
	Fore = { 26 },
	Leg = { 78, 0, 16 },
	Shin = { 14 },
	Foot = { 8, 8, 0 },
})

type Frame = { at: number, pose: Pose }

local function keys(out: Pose, u: number, frames: { Frame })
	if u <= frames[1].at then
		mix(out, frames[1].pose, 1)
		return
	end
	for i = 2, #frames do
		local a, b = frames[i - 1], frames[i]
		if u <= b.at then
			local w = smooth(a.at, b.at, u)
			mix(out, a.pose, 1 - w)
			mix(out, b.pose, w)
			return
		end
	end
	mix(out, frames[#frames].pose, 1)
end

-- Ступни стоящего мишки: наружу, вверх, вперёд от места покоя, носок вверх, носок наружу.
type Footing = { out: number, up: number, forward: number, pitch: number, toes: number }

local feet: { [string]: Footing } = {
	L = { out = 0, up = 0, forward = 0, pitch = 0, toes = 0 },
	R = { out = 0, up = 0, forward = 0, pitch = 0, toes = 0 },
}

Clips.feet = feet

local function resetFeet()
	for _, foot in feet do
		foot.out, foot.up, foot.forward, foot.pitch, foot.toes = 0, 0, 0, 0, 0
	end
end

-- Поставить ступни на место, согнув колени под положение таза. Вызывается после жеста.
function Clips.plant(out: Pose, posture: string)
	if posture ~= "stand" then
		return
	end
	for side, foot in feet do
		Rig.step(out, side, foot.out, foot.up, foot.forward, foot.pitch, foot.toes)
	end
end

-- Позы покоя -------------------------------------------------------------------

export type Posture = "stand" | "sit" | "back"

local BASE: { [string]: Pose } = { stand = STAND, sit = SIT, back = BACK }

-- Наклон туловища. Стоя участвует и таз (ступни остаются на месте), сидя — только верх.
local function torso(out: Pose, posture: Posture, rx: number, ry: number, rz: number)
	if posture == "stand" then
		add(out, "Body", rx * 0.4, ry * 0.25, rz * 0.4, -rz * 0.006, 0, 0)
		add(out, "Chest", rx * 0.6, ry * 0.75, rz * 0.6)
	else
		add(out, "Chest", rx, ry, rz)
	end
end

-- Присесть: стоя сгибаются колени, сидя мишка чуть оседает плечами.
local function dip(out: Pose, posture: Posture, amount: number)
	if posture == "stand" then
		add(out, "Body", -8 * amount, 0, 0, 0, -0.16 * amount, 0.02 * amount)
		add(out, "Head", 6 * amount, 0, 0)
	else
		add(out, "Chest", -5 * amount, 0, 0)
	end
end

function Clips.idle(out: Pose, posture: Posture, time: number)
	resetFeet()
	mix(out, BASE[posture], 1)
	local breath = sin(time * 2.1)
	add(out, "Chest", 1 * breath, 0, 0)
	both(out, "Shoulder", 1.8 * breath, 0, 0)
	add(out, "Head", -1.2 * breath, 0, 0)
	local shift = sin(time * 0.83)
	if posture == "stand" then
		-- Переносит вес с ножки на ножку.
		add(out, "Body", 0, 1.5 * shift, 1.2 * shift, -0.035 * shift, 0, 0)
		add(out, "Chest", 0, -1.5 * shift, -2 * shift)
		add(out, "ArmL", 2 * sin(time * 0.83 - 0.7), 0, 1.5 * breath)
		add(out, "ArmR", -2 * sin(time * 0.83 - 0.7), 0, 1.5 * breath)
	else
		add(out, "Chest", 0, 0, 1.6 * shift)
		if posture == "sit" then
			both(out, "Arm", 0, 0, 1.2 * breath)
		end
	end
	add(out, "Head", 0, 0, 1.5 * sin(time * 0.83 - 0.5))
end

-- Переходы между позами -----------------------------------------------------------

local TRANSITIONS: { [string]: { Frame } } = {
	SitDown = {
		{ at = 0, pose = STAND },
		{ at = 0.34, pose = CROUCH },
		{ at = 0.6, pose = DROP },
		{ at = 0.78, pose = SIT_SQUASH },
		{ at = 1, pose = SIT },
	},
	StandUp = {
		{ at = 0, pose = SIT },
		{ at = 0.34, pose = LEAN },
		{ at = 0.58, pose = TUCK },
		{ at = 0.84, pose = STRETCH },
		{ at = 1, pose = STAND },
	},
	LeanBack = {
		{ at = 0, pose = SIT },
		{ at = 0.45, pose = REACH },
		{ at = 1, pose = BACK },
	},
	LeanForward = {
		{ at = 0, pose = BACK },
		{ at = 0.5, pose = REACH },
		{ at = 1, pose = SIT },
	},
	-- Сразу с откинутых назад лапок: толчок, перекат вперёд, встал.
	StandUpBack = {
		{ at = 0, pose = BACK },
		{ at = 0.26, pose = REACH },
		{ at = 0.5, pose = LEAN },
		{ at = 0.7, pose = TUCK },
		{ at = 0.88, pose = STRETCH },
		{ at = 1, pose = STAND },
	},
	-- Испугался сидя: подскочил и приземлился уже на ножки.
	JumpUp = {
		{ at = 0, pose = SIT_SQUASH },
		{ at = 0.16, pose = SIT_SQUASH },
		{ at = 0.45, pose = AIR },
		{ at = 0.62, pose = AIR },
		{ at = 0.82, pose = LAND },
		{ at = 1, pose = STAND },
	},
	-- Испугался стоя.
	Startle = {
		{ at = 0, pose = STAND },
		{ at = 0.22, pose = CROUCH },
		{ at = 0.44, pose = AIR },
		{ at = 0.58, pose = AIR },
		{ at = 0.78, pose = LAND },
		{ at = 1, pose = STAND },
	},
}

local JUMPS: { [string]: { from: number, to: number, height: number } } = {
	JumpUp = { from = 0.18, to = 0.78, height = 1 },
	Startle = { from = 0.24, to = 0.74, height = 0.6 },
}

Clips.DURATION = {
	SitDown = 1.1,
	StandUp = 1.15,
	LeanBack = 0.85,
	LeanForward = 0.75,
	StandUpBack = 1.3,
	JumpUp = 0.7,
	Startle = 0.68,
} :: { [string]: number }

function Clips.transition(out: Pose, name: string, u: number)
	keys(out, u, TRANSITIONS[name])
	local jump = JUMPS[name]
	if jump then
		add(out, "Root", 0, 0, 0, 0, jump.height * arc(jump.from, jump.to, u), 0)
	end
end

-- Ходьба и бег ------------------------------------------------------------------

-- Путь одной ступни за шаг: p — доля шага (0 — пятка коснулась земли впереди).
local function stride(foot: Footing, p: number, run: number)
	local reachOut = lerp(0.34, 0.43, run)
	local stance = lerp(0.6, 0.42, run)
	local strike, push = lerp(16, 4, run), lerp(-28, -32, run)
	local heel = lerp(0.07, 0.1, run)
	if p < stance then
		local q = p / stance
		foot.forward = reachOut * (1 - 2 * q)
		foot.pitch = strike * (1 - smooth(0, 0.25, q)) + push * smooth(0.6, 1, q)
		foot.up = heel * smooth(0.6, 1, q)
	else
		local q = (p - stance) / (1 - stance)
		foot.forward = lerpFoot(-reachOut, reachOut, q)
		foot.pitch = lerp(push, strike, smooth(0.1, 0.9, q))
		-- На бегу пятка подлетает к попе, шагом ступня просто проносится над землёй.
		foot.up = heel * (1 - smooth(0, 0.7, q))
			+ lerp(0.12, 0.23, run) * math.max(0, sin(pi * q)) ^ 1.3
	end
	foot.out = -0.06
	foot.toes = lerp(3, 0, run)
end

-- phase — фаза шага в радианах, run: 0 — шагом, 1 — бегом.
-- hop — номер момента в подскоке (0..1) или nil.
function Clips.move(out: Pose, phase: number, run: number, hop: number?)
	local turn = phase / (2 * pi)
	stride(feet.L, turn % 1, run)
	stride(feet.R, (turn + 0.5) % 1, run)

	-- c = 1, когда впереди левая ножка; s = 1, когда вес на левой.
	local s, c = sin(phase), cos(phase)
	local late = cos(phase - 0.45) -- руки и голова чуть запаздывают за тазом
	local bob = cos(phase * 2 - 0.9) -- 1 — самый низ шага
	local lean = -lerp(2, 15, run)

	add(
		out,
		"Body",
		lean * 0.6,
		-lerp(7, 9, run) * c,
		lerp(3.5, 2, run) * s,
		-lerp(0.075, 0.03, run) * s,
		-lerp(0.045, 0.12, run) - lerp(0.025, 0.04, run) * bob,
		0
	)
	add(
		out,
		"Chest",
		lean * 0.4 - lerp(1, 3, run) * bob,
		lerp(15, 22, run) * late,
		-lerp(6, 4, run) * s
	)
	-- Голова держит взгляд вперёд, но мягко покачивается; на бегу трясётся.
	add(
		out,
		"Head",
		lerp(2, 11, run) + lerp(1.8, 6, run) * sin(phase * 2 - 1.4),
		-lerp(7, 11, run) * cos(phase - 0.75),
		lerp(4.5, 5, run) * sin(phase - 0.7)
	)

	for side, m in { L = 1, R = -1 } :: { [string]: number } do
		-- Руки идут навстречу ногам: плечо ведёт, локоть и кисть догоняют.
		local swing = -m * late
		local follow = -m * cos(phase - 0.95)
		local drag = -m * cos(phase - 1.5)
		add(
			out,
			"Shoulder" .. side,
			lerp(3, 4, run) + lerp(3, 4, run) * m * s,
			lerp(7, 11, run) * swing,
			0
		)
		add(
			out,
			"Arm" .. side,
			lerp(2, -8, run) + lerp(27, 46, run) * swing,
			lerp(-6, -20, run) - 6 * follow * (1 - run),
			lerp(27, 24, run) + lerp(7, 5, run) * follow
		)
		add(out, "Fore" .. side, lerp(24, 80, run) + lerp(13, 14, run) * follow, 0, 0)
		add(out, "Hand" .. side, lerp(6, 10, run), 0, lerp(13, 8, run) * drag)
		add(out, "Ear" .. side, lerp(2.5, 9, run) * bob, 0, 0)
	end
	add(out, "Tail", 0, 14 * late, 0)
	add(out, "Hair", lerp(2, 7, run) * sin(phase * 2 - 2), 0, 0)

	Clips.plant(out, "stand")

	-- В подскоке обычное подпрыгивание бега гаснет, иначе прыжки складываются.
	local inHop = if hop then smooth(0, 0.2, hop) * (1 - smooth(0.8, 1, hop)) else 0
	local flight = 0.5 + 0.5 * cos(phase * 2 - 2 * pi * 0.92)
	add(out, "Root", 0, 0, 0, 0, (1 - inHop) * run * 0.15 * flight, 0)

	if hop then
		local air = smooth(0.06, 0.4, hop) * (1 - smooth(0.56, 0.86, hop))
		for side, forward in { L = 1, R = 0 } :: { [string]: number } do
			put(out, "Leg" .. side, air, lerp(-14, 52, forward), 0, 8)
			put(out, "Shin" .. side, air, lerp(58, 44, forward), 0, 0)
			put(out, "Foot" .. side, air, lerp(-24, 6, forward), 0, 0)
			-- В прыжке лапки разлетаются в стороны.
			put(out, "Arm" .. side, air, 2, 42, 96)
			put(out, "Fore" .. side, air, 36, 0, 0)
			put(out, "Shoulder" .. side, air, 12, 0, 0)
		end
		local crouch = envelope(hop, 0.26, 0.12, 0.13) * 0.6 + envelope(hop - 0.7, 0.3, 0.12, 0.18)
		Clips.squash(out, crouch, true)
		add(out, "Root", 0, 0, 0, 0, 0.62 * arc(0.14, 0.78, hop), 0)
	end
end

-- Пружинка приземления поверх любой позы: сгибаются колени, а не само тело.
function Clips.squash(out: Pose, amount: number, standing: boolean)
	local bend = math.max(0, amount)
	if standing then
		both(out, "Leg", 28 * bend, 0, 0)
		both(out, "Shin", 48 * bend, 0, 0)
		both(out, "Foot", 20 * bend, 0, 0)
		both(out, "Arm", 0, 0, 12 * bend)
	else
		both(out, "Arm", 0, 0, 6 * bend)
	end
	add(out, "Chest", -5 * amount, 0, 0)
	add(out, "Head", 5 * amount, 0, 0)
	add(out, "Hair", 8 * amount, 0, 0, 0, -0.03 * amount, 0)
end

-- Переступание на месте при повороте.
function Clips.shuffle(out: Pose, posture: Posture, phase: number, weight: number)
	if posture == "stand" then
		for side, s in { L = sin(phase), R = -sin(phase) } :: { [string]: number } do
			local up = 26 * weight * math.max(0, s) ^ 1.5
			add(out, "Leg" .. side, up, 0, 0)
			add(out, "Shin" .. side, up * 2, 0, 0)
			add(out, "Foot" .. side, up * 0.8, 0, 0)
		end
		add(out, "Chest", 0, 0, -4 * weight * sin(phase))
		add(out, "Head", 0, 0, 3 * weight * sin(phase - 0.5))
	else
		add(out, "Root", 0, 0, 0, 0, 0.06 * weight * sin(phase) ^ 2, 0)
	end
end

-- На руках у игрока ----------------------------------------------------------------

-- Подобрали: радуется, машет лапками и болтает ножками от колена.
function Clips.carried(out: Pose, time: number)
	mix(out, SIT, 1)
	for side, m in { L = 1, R = -1 } :: { [string]: number } do
		local kick = sin(time * 6.5) * m
		add(out, "Leg" .. side, 4 * kick, 0, 0)
		put(out, "Shin" .. side, 1, 34 - 24 * kick, 0, 0)
		add(out, "Foot" .. side, 8 * sin(time * 6.5 - 0.8) * m, 0, 0)
		put(out, "Arm" .. side, 1, 4, 42, 112 + 8 * sin(time * 5 + m * 0.3))
		put(out, "Fore" .. side, 1, 44 + 14 * sin(time * 5 - 0.7), 0, 0)
	end
	add(out, "Chest", 2, 0, 5 * sin(time * 2.5))
	add(out, "Head", 3, 0, 6 * sin(time * 2.5 - 0.5))
	add(out, "Tail", 0, 16 * sin(time * 9), 0)
end

-- Украли: машет лапками, дрыгает ножками и оглядывается на хозяина.
function Clips.stolen(out: Pose, time: number)
	mix(out, SIT, 1)
	for side, m in { L = 1, R = -1 } :: { [string]: number } do
		local flail = sin(time * 12) * m
		add(out, "Leg" .. side, 9 * flail, 0, 0)
		put(out, "Shin" .. side, 1, 42 - 30 * flail, 0, 0)
		put(out, "Arm" .. side, 1, 6 + 14 * flail, 42, 114 + 16 * flail)
		put(out, "Fore" .. side, 1, 46 + 18 * sin(time * 12 - 0.8) * m, 0, 0)
	end
	add(out, "Chest", -3, 10 * sin(time * 1.7), 2 * sin(time * 23))
	add(out, "Head", 2, 46 * sin(time * 1.7), 3 * sin(time * 19))
	add(out, "EarL", 14, 0, 0)
	add(out, "EarR", 14, 0, 0)
end

-- Тень: сидит тихо, голова опущена.
function Clips.ghost(out: Pose, time: number)
	mix(out, SIT, 1)
	add(out, "Chest", -7, 0, 3 * sin(time * 0.9))
	both(out, "Shoulder", -5, 8, 0)
	add(out, "Head", -14 + 2 * sin(time * 1.3), 0, 4 * sin(time * 0.9 - 0.4))
	add(out, "EarL", -8, 0, 0)
	add(out, "EarR", -8, 0, 0)
end

-- Жесты: накладываются на любую позу покоя --------------------------------------------

export type Gesture = {
	duration: number,
	postures: { [string]: boolean },
	toPlayer: boolean?, -- повернуться к игроку
	aimUntil: number?, -- с этого момента больше не поворачиваться
	freeHead: boolean?, -- голова занята, взгляд на игрока не нужен
	lids: ((t: number, duration: number) -> number)?, -- насколько закрыты глаза
	spin: ((t: number) -> number)?, -- поворот вокруг себя, градусов в секунду
	play: (out: Pose, posture: Posture, t: number, duration: number, side: number) -> (),
}

-- side: 1 — левая лапка, -1 — правая.
local function sides(side: number): (string, string)
	if side > 0 then
		return "L", "R"
	end
	return "R", "L"
end

local ALL: { [string]: boolean } = { stand = true, sit = true, back = true }
local UPRIGHT: { [string]: boolean } = { stand = true, sit = true }

local HUG_IN, HUG_OUT = 0.75, 1
local BEAT = 0.5 -- удар музыки в танце
local SPIN_FROM, SPIN_TIME = 8 * BEAT, 2 * BEAT

local GESTURES: { [string]: Gesture } = {
	-- Машет лапкой игроку: рука поднята и качается от плеча, кисть догоняет.
	Wave = {
		duration = 2.6,
		postures = ALL,
		toPlayer = true,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.45, 0.5)
			local on = smooth(0.35, 0.65, t) * w
			local k = sin((t - 0.35) * 11)
			local late = sin((t - 0.35) * 11 - 0.8)
			local near = sides(side)
			put(out, "Shoulder" .. near, w, 14, 4, 0)
			put(out, "Arm" .. near, w, 2, 34, 118 + 11 * k * on)
			put(out, "Fore" .. near, w, 30 - 8 * k * on, 45, 0)
			put(out, "Hand" .. near, w, 0, 0, 20 * late * on)
			torso(out, posture, 0, 0, -5 * w * side)
			add(out, "Head", 2 * w, 0, (-8 + 1.5 * k * on) * w * side)
		end,
	},
	-- Оглядывается: влево с наклоном головы, потом вправо с наклоном.
	Look = {
		duration = 4.4,
		postures = ALL,
		freeHead = true,
		play = function(out, posture, t, _, side)
			local first = envelope(t, 2.1, 0.45, 0.5)
			local second = envelope(t - 2, 2.4, 0.5, 0.5)
			local chest = envelope(t - 0.12, 2.1, 0.5, 0.5) - envelope(t - 2.12, 2.28, 0.55, 0.5)
			torso(out, posture, 0, 14 * chest * side, 0)
			add(
				out,
				"Head",
				4 * (first + second),
				38 * (first - second) * side,
				12 * (first - 0.7 * second) * side
			)
			add(out, "EarL", 0, 0, -5 * first)
			add(out, "EarR", 0, 0, 5 * second)
		end,
	},
	-- Любопытно наклоняет голову в одну сторону.
	Tilt = {
		duration = 2.2,
		postures = ALL,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.4, 0.5)
			torso(out, posture, -3 * w, 0, -3 * w * side)
			add(out, "Head", 3 * w, 12 * w * side, 18 * w * side)
			add(out, "EarL", 0, 0, -7 * w)
			add(out, "EarR", 0, 0, 7 * w)
		end,
	},
	-- Покачивает головой и плечами, будто слышит музыку.
	HeadBob = {
		duration = 3.4,
		postures = ALL,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.5, 0.5)
			local k = sin(t * 5.2) * side
			torso(out, posture, 0, 0, -4 * k * w)
			add(out, "ShoulderL", -5 * k * w, 0, 0)
			add(out, "ShoulderR", 5 * k * w, 0, 0)
			add(out, "Head", 3 * cos(t * 10.4) * w, 0, 13 * sin(t * 5.2 - 0.4) * side * w)
			dip(out, posture, 0.2 * w * (0.5 + 0.5 * cos(t * 10.4)))
		end,
	},
	-- Обнимает себя, прижимает голову и покачивается; в конце раскрывает лапки.
	Hug = {
		duration = 4.9,
		postures = UPRIGHT,
		freeHead = true,
		lids = function(t, duration)
			return smooth(0.45, 0.85, t) * (1 - smooth(duration - 1, duration - 0.7, t))
		end,
		play = function(out, posture, t, duration, side)
			local leave = duration - HUG_OUT
			local w = smooth(0, HUG_IN, t) * (1 - smooth(leave, leave + 0.5, t))
			local k = sin((t - HUG_IN) * 3.1) * smooth(HUG_IN * 0.6, HUG_IN + 0.5, t) * w
			local near, far = sides(side)
			both(out, "Shoulder", 4 * w, 16 * w, 0)
			reach(out, near, w, 0.06, 1.6, 0.7)
			reach(out, far, w, 0.1, 1.4, 0.76)
			both(out, "Hand", 14 * w, 0, 0)
			torso(out, posture, -4 * w, 3 * k, 11 * k)
			add(out, "Head", -8 * w, 0, (10 * side + 5 * k) * w)
			-- Выход: раскрыл лапки, потянулся, встряхнул головой.
			local open = envelope(t - leave - 0.2, HUG_OUT - 0.2, 0.35, 0.42)
			for _, name in { "L", "R" } do
				put(out, "Arm" .. name, open, 14, 60, 92)
				put(out, "Fore" .. name, open, 26, 0, 0)
			end
			torso(out, posture, 5 * open, 0, 0)
			add(out, "Head", 6 * open, 0, 4 * open * sin(t * 20))
		end,
	},
	-- Гладит сытое пузико по кругу: лапка ходит вокруг сердечка, глаза блаженно закрыты.
	Scratch = {
		duration = 4,
		postures = UPRIGHT,
		freeHead = true,
		lids = function(t, duration)
			return envelope(t - 0.7, duration - 1.3, 0.35, 0.3)
		end,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.55, 0.6)
			local near = sides(side)
			local a = t * 6.6
			local round = smooth(0.4, 0.9, t)
			both(out, "Shoulder", 0, 14 * w, 0)
			reach(out, near, w, 0.1 + 0.16 * round * cos(a), 1.27 + 0.13 * round * sin(a), 0.76)
			put(out, "Hand" .. near, w, 12, 0, 0)
			torso(out, posture, 9 * w, 2 * cos(a) * w * side, 2 * sin(a) * w)
			add(out, "Head", -2 * w, 0, (9 + 3 * sin(a - 0.6)) * w * side)
			add(out, "Tail", 0, 12 * sin(a * 2) * w, 0)
		end,
	},
	-- Радуется: подпрыгивает с поднятыми лапками.
	Cheer = {
		duration = 2.2,
		postures = UPRIGHT,
		play = function(out, posture, t, duration)
			local w = envelope(t, duration, 0.3, 0.4)
			local beat = (t / 0.62) % 1
			local up = arc(0.22, 0.8, beat)
			local low = 1 - smooth(0.05, 0.3, beat) + smooth(0.72, 0.95, beat)
			local k = sin(t / 0.62 * 2 * pi)
			for _, name in { "L", "R" } do
				put(out, "Shoulder" .. name, w, 14, 0, 0)
				put(out, "Arm" .. name, w, 2, 36, 120 + 12 * k)
				put(out, "Fore" .. name, w, 22 - 10 * k, 40, 0)
			end
			dip(out, posture, low * 0.9 * w)
			add(out, "Root", 0, 0, 0, 0, (if posture == "stand" then 0.5 else 0.14) * up * w, 0)
			feet.L.pitch = -24 * up * w
			feet.R.pitch = -24 * up * w
			add(out, "Head", 6 * w, 0, 5 * sin(t / 0.62 * pi) * w)
		end,
	},
	-- Зевает и сладко потягивается.
	Yawn = {
		duration = 3.4,
		postures = UPRIGHT,
		freeHead = true,
		lids = function(t, duration)
			return envelope(t - 0.3, duration - 0.7, 0.5, 0.4)
		end,
		play = function(out, posture, t, duration)
			local w = envelope(t, duration, 0.9, 0.7)
			local k = sin(t * 2.4)
			both(out, "Shoulder", 16 * w, 0, 0)
			put(out, "ArmL", w, 0, 30, 128 + 7 * k)
			put(out, "ArmR", w, 0, 30, 128 - 7 * k)
			put(out, "ForeL", w, 16 - 10 * k, 40, 0)
			put(out, "ForeR", w, 16 + 10 * k, 40, 0)
			torso(out, posture, 11 * w, 0, 4 * w * k)
			add(out, "Head", 10 * w, 0, 6 * w * k)
			both(out, "Ear", -8 * w, 0, 0)
		end,
	},
	-- Танец: шаг в сторону на каждый удар, лапки качаются над головой, оборот и финальная поза.
	Dance = {
		duration = 13 * BEAT,
		postures = { stand = true },
		spin = function(t)
			local u = math.clamp((t - SPIN_FROM) / SPIN_TIME, 0, 1)
			return 360 / SPIN_TIME * 6 * u * (1 - u)
		end,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.4, 0.5)
			local spin = envelope(t - SPIN_FROM + 0.2, SPIN_TIME + 0.4, 0.25, 0.3)
			local final = smooth(SPIN_FROM + SPIN_TIME, SPIN_FROM + SPIN_TIME + 0.3, t) * w
			local groove = w * (1 - spin) * (1 - final)
			local beat = t / BEAT
			-- Плавно влево на один удар, вправо на следующий.
			local k = sin(beat * pi) * side
			local late = sin(beat * pi - 0.5) * side
			local down = 0.5 + 0.5 * cos(beat * 2 * pi)

			dip(out, posture, (0.25 + 0.6 * down) * groove + 0.5 * spin)
			add(out, "Body", 0, -8 * k * groove, 7 * k * groove, -0.2 * k * groove, 0, 0)
			add(out, "Chest", 0, 14 * late * groove, -12 * late * groove)
			add(out, "Head", 4 * groove * down, -6 * late * groove, 13 * late * groove)
			for name, m in { L = 1, R = -1 } :: { [string]: number } do
				local up = math.max(0, -k * m)
				local foot = feet[name]
				foot.out = 0.1 * w
				foot.up = 0.1 * up * groove
				foot.pitch = -26 * up * groove
				put(out, "Shoulder" .. name, groove, 14 + 8 * late * m, 0, 0)
				put(out, "Arm" .. name, groove, 3, 38, 118 - 18 * late * m)
				put(out, "Fore" .. name, groove, 28 + 16 * late * m, 35, 0)
				-- Оборот: лапки в стороны, как у балерины.
				put(out, "Arm" .. name, spin, 14, 40, 84)
				put(out, "Fore" .. name, spin, 24, 0, 0)
			end
			-- Финал: одна лапка вверх, другая на боку, бедро в сторону.
			local near, far = sides(side)
			put(out, "Shoulder" .. near, final, 18, 0, 0)
			put(out, "Arm" .. near, final, 6, 40, 134)
			put(out, "Fore" .. near, final, 12, 0, 0)
			reach(out, far, final, 0.66, 1.2, 0.28)
			add(out, "Body", 0, 0, 6 * final * side, -0.12 * final * side, -0.05 * final, 0)
			add(out, "Chest", 4 * final, 0, -12 * final * side)
			add(out, "Head", 4 * final, 0, 12 * final * side)
			feet[far].pitch += -22 * final
			feet[far].up += 0.07 * final
			add(out, "Tail", 0, 20 * k * w, 0)
		end,
	},
	-- Сидит и по очереди покачивает ступнями: носок к себе, носок от себя.
	Kick = {
		duration = 3.6,
		postures = { sit = true, back = true },
		play = function(out, _, t, duration, side)
			local w = envelope(t, duration, 0.5, 0.6)
			local a = t * 5.2
			for name, m in { L = side, R = -side } :: { [string]: number } do
				local k = sin(a) * m
				local lift = 0.5 + 0.5 * k
				add(out, "Leg" .. name, 9 * lift * w, 0, 0)
				add(out, "Shin" .. name, -6 * lift * w, 0, 0)
				add(out, "Foot" .. name, 20 * sin(a - 0.6) * m * w, 6 * w, 0)
			end
			add(out, "Chest", 0, 0, 3 * sin(a) * side * w)
			add(out, "Head", 2 * w, 0, 8 * sin(a - 0.4) * side * w)
		end,
	},
	-- Виляет хвостиком так, что качается попа.
	Wag = {
		duration = 2,
		postures = ALL,
		play = function(out, posture, t, duration)
			local w = envelope(t, duration, 0.35, 0.4)
			local k = sin(t * 14)
			add(out, "Tail", 0, 34 * k * w, 0)
			if posture == "stand" then
				add(out, "Body", -8 * w, 7 * k * w, 0, -0.03 * k * w, -0.06 * w, 0)
				add(out, "Chest", 4 * w, -7 * k * w, 0)
				add(out, "Head", 4 * w, 0, 0)
			else
				add(out, "Chest", 0, 2.5 * k * w, 0)
			end
		end,
	},
}
Clips.GESTURES = GESTURES

return Clips
