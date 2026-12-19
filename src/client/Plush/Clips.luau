--!strict
-- Все движения плюша. Каждое — функция, которая дописывает позу на момент времени.
-- Ключевые позы складываются с весами, поэтому переходы получаются без рывков.

local Rig = require(script.Parent.Rig)

type Pose = Rig.Pose

local add, put, mix = Rig.add, Rig.put, Rig.mix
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

-- Парабола прыжка: 0 в начале и в конце, 1 в середине.
local function arc(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return 4 * t * (1 - t)
end

-- Ключевые позы -----------------------------------------------------------------

type Key = { [string]: { number } }

local function pose(key: Key): Pose
	local result = Rig.newPose()
	for bone, v in key do
		add(result, bone, v[1] or 0, v[2] or 0, v[3] or 0, v[4], v[5], v[6])
	end
	return result
end

local STAND = pose({
	LegL = { -88 },
	LegR = { -88 },
	ArmL = { 4, 0, 50 },
	ArmR = { 4, 0, -50 },
	HandL = { 0, -14, 0 },
	HandR = { 0, 14, 0 },
})

local SIT = pose({
	ArmL = { 0, -38, 40 },
	ArmR = { 0, 38, -40 },
	HandL = { 0, -20, 0 },
	HandR = { 0, 20, 0 },
})

-- Лапки за спиной, мишка на них облокотился.
local BACK = pose({
	Body = { 20, 0, 0 },
	Chest = { 5, 0, 0 },
	Head = { -14, 0, 0 },
	LegL = { -20, 5, 0 },
	LegR = { -20, -5, 0 },
	ArmL = { 0, 75, 62 },
	ArmR = { 0, -75, -62 },
})

local CROUCH = pose({
	LegL = { -88, 0, -5, 0, 0.14, 0 },
	LegR = { -88, 0, 5, 0, 0.14, 0 },
	Chest = { -4, 0, 0, 0, -0.14, 0 },
	Head = { -2, 0, 0, 0, -0.08, 0 },
	ArmL = { 0, -10, 28 },
	ArmR = { 0, 10, -28 },
})

-- Присел и вот-вот плюхнется на попу.
local DROP = pose({
	Body = { 8, 0, 0 },
	Head = { -8, 0, 0 },
	LegL = { -45, 0, 0 },
	LegR = { -45, 0, 0 },
	ArmL = { 0, -15, 8 },
	ArmR = { 0, 15, -8 },
})

local SIT_SQUASH = pose({
	Chest = { -3, 0, 0, 0, -0.13, 0 },
	Head = { -4, 0, 0, 0, -0.07, 0 },
	LegL = { 6, 0, 0 },
	LegR = { 6, 0, 0 },
	ArmL = { 0, -25, 22 },
	ArmR = { 0, 25, -22 },
})

-- Наклонился вперёд и упёрся лапками между ножек.
local LEAN = pose({
	Body = { -8, 0, 0 },
	Chest = { -16, 0, 0 },
	Head = { 8, 0, 0 },
	LegL = { 8, 6, 0 },
	LegR = { 8, -6, 0 },
	ArmL = { 0, -68, 48 },
	ArmR = { 0, 68, -48 },
})

local TUCK = pose({
	Body = { -16, 0, 0 },
	Chest = { -10, 0, 0 },
	Head = { 14, 0, 0 },
	LegL = { -56, 0, -4, 0, 0.1, 0 },
	LegR = { -56, 0, 4, 0, 0.1, 0 },
	ArmL = { 0, -50, 45 },
	ArmR = { 0, 50, -45 },
})

local STRETCH = pose({
	Chest = { 2, 0, 0, 0, 0.05, 0 },
	Head = { 3, 0, 0, 0, 0.03, 0 },
	LegL = { -88 },
	LegR = { -88 },
	ArmL = { 0, 0, 24 },
	ArmR = { 0, 0, -24 },
})

local AIR = pose({
	Body = { -4, 0, 0 },
	Chest = { 4, 0, 0, 0, 0.05, 0 },
	LegL = { -72, 0, -14 },
	LegR = { -98, 0, 14 },
	ArmL = { 0, -5, -14 },
	ArmR = { 0, 5, 14 },
	EarL = { 0, 0, -10 },
	EarR = { 0, 0, 10 },
})

-- Лапки отходят в стороны и назад перед тем, как опереться.
local REACH = pose({
	Body = { 8, 0, 0 },
	Chest = { 4, 0, 0 },
	Head = { -5, 0, 0 },
	LegL = { -8, 2, 0 },
	LegR = { -8, -2, 0 },
	ArmL = { 0, 35, 25 },
	ArmR = { 0, -35, -25 },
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

-- Позы покоя -------------------------------------------------------------------

export type Posture = "stand" | "sit" | "back"

local BASE: { [string]: Pose } = { stand = STAND, sit = SIT, back = BACK }

-- Наклон туловища. Стоя ножки остаются на месте, сидя двигается только верх.
local function torso(out: Pose, posture: Posture, rx: number, ry: number, rz: number)
	if posture == "stand" then
		add(out, "Body", rx * 0.5, 0, rz * 0.5)
		add(out, "LegL", -rx * 0.5, 0, -rz * 0.5)
		add(out, "LegR", -rx * 0.5, 0, -rz * 0.5)
		add(out, "Chest", rx * 0.5, ry, rz * 0.5)
	else
		add(out, "Chest", rx, ry, rz)
	end
end

function Clips.idle(out: Pose, posture: Posture, time: number)
	mix(out, BASE[posture], 1)
	local breath = sin(time * 2.1)
	add(out, "Chest", 0.6 * breath, 0, 0, 0, 0.012 * breath, 0)
	add(out, "Head", -0.8 * breath, 0, 0)
	if posture ~= "back" then
		add(out, "ArmL", 0, 0, -1.6 * breath)
		add(out, "ArmR", 0, 0, 1.6 * breath)
	end
	torso(out, posture, 0, 0, 1.6 * sin(time * 0.83))
end

-- Переходы между позами -----------------------------------------------------------

local TRANSITIONS: { [string]: { Frame } } = {
	SitDown = {
		{ at = 0, pose = STAND },
		{ at = 0.28, pose = CROUCH },
		{ at = 0.58, pose = DROP },
		{ at = 0.76, pose = SIT_SQUASH },
		{ at = 1, pose = SIT },
	},
	StandUp = {
		{ at = 0, pose = SIT },
		{ at = 0.3, pose = LEAN },
		{ at = 0.6, pose = TUCK },
		{ at = 0.82, pose = STRETCH },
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
		{ at = 0.28, pose = REACH },
		{ at = 0.5, pose = LEAN },
		{ at = 0.72, pose = TUCK },
		{ at = 0.88, pose = STRETCH },
		{ at = 1, pose = STAND },
	},
	-- Испугался сидя: подскочил и приземлился уже на ножки.
	JumpUp = {
		{ at = 0, pose = SIT_SQUASH },
		{ at = 0.18, pose = SIT_SQUASH },
		{ at = 0.45, pose = AIR },
		{ at = 0.72, pose = AIR },
		{ at = 0.86, pose = CROUCH },
		{ at = 1, pose = STAND },
	},
	-- Испугался стоя.
	Startle = {
		{ at = 0, pose = STAND },
		{ at = 0.2, pose = CROUCH },
		{ at = 0.4, pose = AIR },
		{ at = 0.62, pose = AIR },
		{ at = 0.8, pose = CROUCH },
		{ at = 1, pose = STAND },
	},
}

local JUMPS: { [string]: { from: number, to: number, height: number } } = {
	JumpUp = { from = 0.2, to = 0.82, height = 0.95 },
	Startle = { from = 0.24, to = 0.76, height = 0.5 },
}

Clips.DURATION = {
	SitDown = 1,
	StandUp = 1.05,
	LeanBack = 0.8,
	LeanForward = 0.7,
	StandUpBack = 1.2,
	JumpUp = 0.6,
	Startle = 0.6,
} :: { [string]: number }

function Clips.transition(out: Pose, name: string, u: number)
	keys(out, u, TRANSITIONS[name])
	local jump = JUMPS[name]
	if jump then
		add(out, "Root", 0, 0, 0, 0, jump.height * arc(jump.from, jump.to, u), 0)
	end
end

-- Ходьба и бег ------------------------------------------------------------------

-- phase — фаза шага в радианах, run: 0 — шагом, 1 — бегом.
-- hop — номер момента в подскоке (0..1) или nil.
function Clips.move(out: Pose, phase: number, run: number, hop: number?)
	mix(out, STAND, 1)
	local swing = lerp(25, 44, run)
	for side, shift in { L = 0, R = pi } :: { [string]: number } do
		local s = sin(phase + shift)
		local lift = math.max(0, cos(phase + shift))
		local mirror = if side == "L" then 1 else -1
		add(out, "Leg" .. side, swing * s, 0, 0, 0, lift * lerp(0.1, 0.17, run), 0)
		add(out, "Foot" .. side, -swing * s * 0.55 - lift * lerp(6, 20, run), 0, 0)
		-- Руки идут навстречу ногам.
		add(out, "Arm" .. side, -s * lerp(30, 50, run), 0, lerp(2, -14, run) * mirror)
		add(out, "Hand" .. side, lerp(8, 30, run), 0, 0)
	end
	local s, c = sin(phase), cos(phase)
	local tilt = -lerp(5, 3, run) * c
	local lean = -lerp(3, 13, run)
	add(out, "Body", lean, -5 * s, tilt)
	add(out, "LegL", -lean, 0, -tilt)
	add(out, "LegR", -lean, 0, -tilt)
	local bounce = cos(phase * 2)
	add(out, "Chest", 0, 9 * s, -tilt * 0.6, 0, -lerp(0.02, 0.05, run) * bounce, 0)
	add(out, "Head", lerp(2, 9, run), -4 * s, -tilt * 0.7, 0, -0.02 * bounce, 0)
	add(out, "Tail", 0, 14 * s, 0)
	add(out, "EarL", lerp(2, 9, run) * bounce, 0, 0)
	add(out, "EarR", lerp(2, 9, run) * bounce, 0, 0)
	-- В подскоке обычное подпрыгивание бега гаснет, иначе прыжки складываются.
	local inHop = if hop then smooth(0, 0.2, hop) * (1 - smooth(0.8, 1, hop)) else 0
	add(out, "Root", 0, 0, 0, 0, (1 - inHop) * run * 0.2 * smooth(0, 1, -bounce), 0)

	if hop then
		local air = smooth(0.1, 0.3, hop) * (1 - smooth(0.66, 0.82, hop))
		local crouch = envelope(hop, 0.24, 0.1, 0.12) * 0.6 + envelope(hop - 0.7, 0.3, 0.1, 0.18)
		put(out, "LegL", air, -70, 0, -15)
		put(out, "LegR", air, -100, 0, 15)
		put(out, "FootL", air, 0, 0, 0)
		put(out, "FootR", air, 0, 0, 0)
		-- В прыжке лапки разлетаются в стороны.
		put(out, "ArmL", air, 0, 0, -16)
		put(out, "ArmR", air, 0, 0, 16)
		put(out, "HandL", air, 0, 0, -10)
		put(out, "HandR", air, 0, 0, 10)
		Clips.squash(out, crouch)
		add(out, "Root", 0, 0, 0, 0, 0.6 * arc(0.14, 0.78, hop), 0)
	end
end

-- Сжаться при приземлении: amount 1 — сильно, отрицательное — вытянуться.
function Clips.squash(out: Pose, amount: number)
	add(out, "Chest", -4 * amount, 0, 0, 0, -0.13 * amount, 0)
	add(out, "Head", 0, 0, 0, 0, -0.07 * amount, 0)
	add(out, "LegL", 0, 0, -3 * amount, 0, 0.1 * amount, 0)
	add(out, "LegR", 0, 0, 3 * amount, 0, 0.1 * amount, 0)
	add(out, "ArmL", 0, 0, -10 * amount)
	add(out, "ArmR", 0, 0, 10 * amount)
	add(out, "Hair", 8 * amount, 0, 0, 0, -0.05 * amount, 0)
end

-- Переступание на месте при повороте.
function Clips.shuffle(out: Pose, posture: Posture, phase: number, weight: number)
	if posture == "stand" then
		add(out, "LegL", 0, 0, 0, 0, 0.12 * weight * math.max(0, sin(phase)), 0)
		add(out, "LegR", 0, 0, 0, 0, 0.12 * weight * math.max(0, -sin(phase)), 0)
		torso(out, posture, 0, 0, -4 * weight * sin(phase))
	else
		add(out, "Root", 0, 0, 0, 0, 0.06 * weight * sin(phase) ^ 2, 0)
	end
end

-- На руках у игрока ----------------------------------------------------------------

-- Подобрали: радуется и болтает ножками.
function Clips.carried(out: Pose, time: number)
	mix(out, SIT, 1)
	local kick = sin(time * 7)
	add(out, "LegL", 9 * kick, 0, 0)
	add(out, "LegR", -9 * kick, 0, 0)
	put(out, "ArmL", 1, 0, -12, -24 - 8 * sin(time * 5))
	put(out, "ArmR", 1, 0, 12, 24 + 8 * sin(time * 5 + 0.6))
	torso(out, "sit", 2, 0, 5 * sin(time * 2.5))
	add(out, "Head", 3, 0, 5 * sin(time * 2.5 + 0.5))
	add(out, "Tail", 0, 16 * sin(time * 9), 0)
end

-- Украли: машет лапками, дрожит и оглядывается на хозяина.
function Clips.stolen(out: Pose, time: number)
	mix(out, SIT, 1)
	local flail = sin(time * 13)
	add(out, "LegL", 12 * sin(time * 12), 0, 0)
	add(out, "LegR", -12 * sin(time * 12), 0, 0)
	put(out, "ArmL", 1, 8 * flail, -10, -18 - 20 * flail)
	put(out, "ArmR", 1, -8 * flail, 10, 18 - 20 * flail)
	torso(out, "sit", -3, 10 * sin(time * 1.7), 2 * sin(time * 23))
	add(out, "Head", 2, 48 * sin(time * 1.7), 3 * sin(time * 19))
	add(out, "EarL", 14, 0, 0)
	add(out, "EarR", 14, 0, 0)
end

-- Тень: сидит тихо, голова опущена.
function Clips.ghost(out: Pose, time: number)
	mix(out, SIT, 1)
	torso(out, "sit", -6, 0, 3 * sin(time * 0.9))
	add(out, "Head", -12 + 2 * sin(time * 1.3), 0, 4 * sin(time * 0.9))
	add(out, "EarL", -8, 0, 0)
	add(out, "EarR", -8, 0, 0)
end

-- Жесты: накладываются на любую позу покоя --------------------------------------------

export type Gesture = {
	duration: number,
	postures: { [string]: boolean },
	toPlayer: boolean?, -- повернуться к игроку
	freeHead: boolean?, -- голова занята, взгляд на игрока не нужен
	lids: ((t: number, duration: number) -> number)?, -- насколько закрыты глаза
	play: (out: Pose, posture: Posture, t: number, duration: number, side: number) -> (),
}

-- side: 1 — левая лапка, -1 — правая.
local function names(side: number): (string, string)
	if side > 0 then
		return "ArmL", "HandL"
	end
	return "ArmR", "HandR"
end

local ALL: { [string]: boolean } = { stand = true, sit = true, back = true }
local UPRIGHT: { [string]: boolean } = { stand = true, sit = true }

local HUG_IN, HUG_OUT = 0.7, 1

local GESTURES: { [string]: Gesture } = {
	-- Машет лапкой игроку.
	Wave = {
		duration = 2.6,
		postures = ALL,
		toPlayer = true,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.4, 0.45)
			local k = sin((t - 0.3) * 11) * smooth(0.3, 0.6, t)
			local arm, hand = names(side)
			put(out, arm, w, 0, -10 * side, (-22 - 11 * k) * side)
			put(out, hand, w, 0, 0, (-14 - 16 * k) * side)
			torso(out, posture, 0, 0, -3 * w * side)
			add(out, "Head", 0, 0, (-6 + 1.5 * k) * w * side)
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
			local yaw = (first - second) * side
			torso(out, posture, 0, 8 * yaw, 0)
			add(out, "Head", 4 * (first + second), 40 * yaw, 12 * (first - 0.7 * second) * side)
			add(out, "EarL", 0, 0, -5 * first)
			add(out, "EarR", 0, 0, 5 * second)
		end,
	},
	-- Любопытно наклоняет голову в одну сторону.
	Tilt = {
		duration = 2.2,
		postures = ALL,
		play = function(out, _, t, duration, side)
			local w = envelope(t, duration, 0.4, 0.5)
			add(out, "Head", 3 * w, 12 * w * side, 17 * w * side)
			add(out, "EarL", 0, 0, -7 * w)
			add(out, "EarR", 0, 0, 7 * w)
		end,
	},
	-- Покачивает головой, будто слышит музыку.
	HeadBob = {
		duration = 3.4,
		postures = ALL,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.5, 0.5)
			local k = sin(t * 5.2) * side
			add(out, "Head", 3 * cos(t * 10.4) * w, 0, 11 * k * w)
			torso(out, posture, 0, 0, -3 * k * w)
		end,
	},
	-- Обнимает себя, прижимает голову и покачивается; в конце раскрывает лапки.
	Hug = {
		duration = 4.9,
		postures = UPRIGHT,
		freeHead = true,
		lids = function(t, duration)
			return smooth(0.35, 0.8, t) * (1 - smooth(duration - 1, duration - 0.7, t))
		end,
		play = function(out, posture, t, duration, side)
			local leave = duration - HUG_OUT
			local w = smooth(0, HUG_IN, t) * (1 - smooth(leave, leave + 0.45, t))
			put(out, "ArmL", w, 0, -100, 12)
			put(out, "ArmR", w, 0, 100, -22)
			put(out, "HandL", w, 0, -40, 0)
			put(out, "HandR", w, 0, 40, 0)
			local k = sin((t - HUG_IN) * 3.3) * smooth(HUG_IN * 0.6, HUG_IN + 0.5, t) * w
			torso(out, posture, -3 * w, 4 * k, 11 * k)
			add(out, "Head", -9 * w, 0, (9 * side + 5 * k) * w)
			-- Выход: потянулся, лапки в стороны, встряхнулся.
			local open = envelope(t - leave - 0.15, HUG_OUT - 0.15, 0.3, 0.45)
			put(out, "ArmL", open, 0, 8, -6)
			put(out, "ArmR", open, 0, -8, 6)
			torso(out, posture, 5 * open, 0, 0)
			add(out, "Head", 8 * open, 0, 5 * open * sin(t * 22))
			add(out, "Chest", 0, 0, 0, 0, 0.04 * open, 0)
		end,
	},
	-- Чешет пузико.
	Scratch = {
		duration = 3.2,
		postures = UPRIGHT,
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.45, 0.45)
			local k, c = sin(t * 15), cos(t * 15)
			local arm, hand = names(side)
			put(out, arm, w, 0, (-72 - 9 * k) * side, (40 - 7 * k) * side)
			-- Лапка короткая: подаём плечо вниз и вперёд, чтобы она легла на пузико.
			add(out, arm, 0, 0, 0, 0.05 * w * side, -0.22 * w, -0.12 * w)
			put(out, hand, w, 0, (-25 + 12 * k) * side, 5 * c * side)
			torso(out, posture, 4 * w, 0, 1.2 * k * w)
			add(out, "Head", -9 * w, 0, 8 * w * side)
			-- От удовольствия дёргается ножка.
			local foot = if side > 0 then "FootR" else "FootL"
			add(out, foot, 7 * w * k, 0, 0)
		end,
	},
	-- Радуется: подпрыгивает, лапки вверх.
	Cheer = {
		duration = 1.9,
		postures = UPRIGHT,
		play = function(out, posture, t, duration)
			local w = envelope(t, duration, 0.2, 0.35)
			local beat = t * 2 * pi / 0.62
			put(out, "ArmL", w, 0, -8, -26 - 8 * sin(beat))
			put(out, "ArmR", w, 0, 8, 26 + 8 * sin(beat))
			put(out, "HandL", w, 0, 0, -14)
			put(out, "HandR", w, 0, 0, 14)
			local up = (0.5 - 0.5 * cos(beat)) * w
			local height = if posture == "stand" then 0.42 else 0.16
			add(out, "Root", 0, 0, 0, 0, height * up, 0)
			Clips.squash(out, (0.5 + 0.5 * cos(beat)) * 0.6 * w)
			add(out, "Head", 6 * w, 0, 5 * sin(beat * 0.5) * w)
		end,
	},
	-- Зевает и потягивается.
	Yawn = {
		duration = 3.4,
		postures = UPRIGHT,
		freeHead = true,
		lids = function(t, duration)
			return envelope(t - 0.3, duration - 0.7, 0.5, 0.4)
		end,
		play = function(out, posture, t, duration)
			local w = envelope(t, duration, 0.9, 0.7)
			put(out, "ArmL", w, 0, 12, -30)
			put(out, "ArmR", w, 0, -12, 30)
			torso(out, posture, 7 * w, 0, 3 * w * sin(t * 2.4))
			add(out, "Chest", 0, 0, 0, 0, 0.06 * w, 0)
			add(out, "Head", 15 * w, 0, 5 * w * sin(t * 2.4))
			add(out, "EarL", -8 * w, 0, 0)
			add(out, "EarR", -8 * w, 0, 0)
		end,
	},
	-- Пританцовывает стоя.
	Dance = {
		duration = 3.8,
		postures = { stand = true },
		play = function(out, posture, t, duration, side)
			local w = envelope(t, duration, 0.4, 0.5)
			local k = sin(t * 6) * side
			torso(out, posture, 0, 12 * k * w, 8 * k * w)
			put(out, "ArmL", w, 22 * k, -20, 24)
			put(out, "ArmR", w, -22 * k, 20, -24)
			add(out, "Head", 0, -6 * k * w, -8 * k * w)
			Clips.squash(out, (0.5 + 0.5 * cos(t * 12)) * 0.45 * w)
			add(out, "Tail", 0, 20 * k * w, 0)
		end,
	},
	-- Болтает ступнями сидя.
	Kick = {
		duration = 3,
		postures = { sit = true, back = true },
		play = function(out, _, t, duration)
			local w = envelope(t, duration, 0.35, 0.45)
			add(out, "FootL", 4 * w, 0, 20 * w * sin(t * 7))
			add(out, "FootR", 4 * w, 0, -20 * w * sin(t * 7))
			add(out, "LegL", 5 * w * (1 + sin(t * 7)), 0, 0)
			add(out, "LegR", 5 * w * (1 - sin(t * 7)), 0, 0)
			add(out, "Head", 0, 0, 5 * w * sin(t * 3.5))
		end,
	},
	-- Виляет хвостиком так, что качается попа.
	Wag = {
		duration = 2,
		postures = ALL,
		play = function(out, posture, t, duration)
			local w = envelope(t, duration, 0.3, 0.4)
			local k = sin(t * 17)
			add(out, "Tail", 0, 32 * k * w, 0)
			torso(out, posture, 0, 2.5 * k * w, 0)
		end,
	},
}
Clips.GESTURES = GESTURES

return Clips
