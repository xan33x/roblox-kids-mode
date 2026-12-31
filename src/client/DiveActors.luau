--!strict
-- Жители первых двух биомов погружения: осьминог, акулёнок, черепаха, скат, семья морских коньков и
-- стайки рыбок. У каждого свой выход: вплыл из-за края кадра, заметил крючок, уплыл. Скелеты — SeaRig,
-- модели — art/harbor/octopus.py и reeflife.py. Когда какая секция начнётся, известно заранее
-- (DiveScene.route), поэтому сценка каждого расписана по секундам.
-- Крючок висит в нуле сцены, камера смотрит на него со стороны +z, экран: x — вправо, y — вверх.

local SeaFace = require(script.Parent.SeaFace)
local SeaRig = require(script.Parent.SeaRig)
local Sprites = require(script.Parent.Sprites)

local DiveActors = {}

local rad, sin, cos, pi = math.rad, math.sin, math.cos, math.pi
local ease, turn, along = SeaRig.ease, SeaRig.turn, SeaRig.along
local rng = Random.new()

local X, Y, Z = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis
local CAMERA = Vector3.new(0, 7, 33) -- где примерно стоит камера: к ней поворачиваются лица

type Rig = SeaRig.Rig
type Path = SeaRig.Path

local function spin(axis: Vector3, degrees: number): CFrame
	return CFrame.fromAxisAngle(axis, rad(degrees))
end

local function euler(x: number, y: number, z: number): CFrame
	return CFrame.fromEulerAnglesYXZ(rad(x), rad(y), rad(z))
end

-- Скорость на пути.
local function heading(path: Path, t: number): Vector3
	return (along(path, t + 0.04) - along(path, t - 0.04)) / 0.08
end

-- Моргание: раз в несколько секунд веки смыкаются на мгновение.
local function blink(t: number, seed: number): number
	local x = (t + seed) % 2.7
	return if x < 0.2 then sin(x / 0.2 * pi) else 0
end

-- Глаза: оба смотрят на goal (точка сцены), веки закрыты на shut (0…1).
local function eyes(
	rig: Rig,
	head: CFrame,
	look: Vector3,
	goal: Vector3,
	limit: number,
	shut: number,
	far: number
)
	local to = head:PointToObjectSpace(goal)
	for _, side in { "R", "L" } do
		local k = if side == "R" then 1 else -1
		local rest = Vector3.new(look.X * k, look.Y, look.Z).Unit
		turn(rig, "Eye" .. side, SeaRig.gaze(rest, to, limit))
		turn(rig, "Lid" .. side, spin(Y:Cross(rest).Unit, far * shut))
	end
end

-- Осьминог ------------------------------------------------------------------------------------------

local ARMS, SEGMENTS = 8, 9
type Arm = { side: Vector3, across: Vector3, out: Vector3, names: { string }, phase: number }
local arms: { Arm } = {}
for i = 1, ARMS do
	local a = (i - 0.5) / ARMS * pi * 2
	local out = Vector3.new(sin(a), 0, -cos(a))
	local side = Y:Cross(out).Unit
	local names = {}
	for j = 1, SEGMENTS do
		names[j] = `A{i}_{j}`
	end
	arms[i] = {
		side = side,
		across = (out * 0.78 - Y * 0.62).Unit:Cross(side).Unit,
		out = out,
		names = names,
		phase = i * 2.4,
	}
end
local OCTO_LOOK = Vector3.new(0.24, 0, -1).Unit
local OCTO_SIZE = 1.62
local OCTO_EYE = 0.80
local octoFace: SeaFace.Face? = nil

-- Толчок: руки раскрываются зонтом, резко смыкаются и тянутся следом, пока он скользит.
-- Возвращает, насколько зонт раскрыт (0…1), и силу толчка.
local function jet(phase: number): (number, number)
	local p = phase % 1
	if p < 0.42 then
		return ease(0, 0.42, p), 0
	elseif p < 0.62 then
		local k = ease(0.42, 0.62, p)
		return 1 - k, sin(k * pi)
	end
	return 0, 0
end

-- greet — развернулся к крючку (0…1), wave — машет рукой.
local function poseOctopus(rig: Rig, t: number, phase: number, greet: number, wave: number)
	local open, push = jet(phase)
	local calm = 1 - greet
	for i, arm in arms do
		-- В плавании руки собраны за телом, при встрече расходятся и лениво шевелятся.
		local gather = calm * (40 - 46 * open + 6 * sin(t * 1.7 + arm.phase))
			+ greet * (-4 + 9 * sin(t * 1.9 + arm.phase))
		local hello = if i == 7 then wave else 0
		for j, name in arm.names do
			local s = j / SEGMENTS
			-- Волна бежит от тела к кончикам, у каждой руки своя.
			local roll = sin(t * (4.2 * calm + 2.6) - j * 0.72 + arm.phase)
			local slip = sin(t * (2.9 * calm + 1.9) - j * 0.58 + arm.phase * 1.7)
			local bend = (3 + 10 * s) * roll
			-- Кончики завиты: у соседних рук в разные стороны.
			local curl = if i % 2 == 0 then -1 else 1
			bend += curl * greet * (if j > 3 then 26 * (s - 0.3) else 0)
			bend += calm * (if j > 2 then -7 * open + 5 * push else 0)
			local slide = (2.5 + 9 * s) * slip * (0.75 + 0.25 * greet)
			if j == 1 then
				bend = gather + 4 * roll
				slide *= 0.8
			end
			if hello > 0 then
				-- Одна рука поднята и машет.
				local up = if j == 1 then -62 elseif j < 5 then -13 else -6
				bend += (up - bend) * hello
				slide += (sin(t * 11 - j * 0.35) * (4 + 11 * s) - slide) * hello
			end
			turn(rig, name, spin(arm.side, bend) * spin(arm.across, slide))
		end
	end
	-- Мантия раздувается, пока набирает воду, и сжимается в толчке.
	local k = rig.scale
	local swell = open * calm + 0.35 * (0.5 + 0.5 * sin(t * 2.6)) * greet
	turn(
		rig,
		"Mantle1",
		CFrame.new(0, (0.10 * swell - 0.12 * push) * k, 0)
			* euler(3 * sin(t * 1.9), 0, 3 * sin(t * 1.5))
	)
	turn(
		rig,
		"Mantle2",
		CFrame.new(0, (0.20 * swell - 0.26 * push) * k, 0)
			* euler(5 * sin(t * 1.9 - 0.8) - 6 * push, 0, 6 * sin(t * 1.5 - 0.8))
	)
	turn(rig, "Siphon", euler(16 * push - 6 * open, 0, 10 * sin(t * 2.2)))
end

-- Акулёнок и рыбки -------------------------------------------------------------------------------------

local function poseFish(rig: Rig, t: number, rate: number, bend: number, lean: number)
	local w = t * rate
	turn(rig, "Body", spin(Y, -0.45 * bend * sin(w + 0.5) + lean * 0.3))
	turn(rig, "Mid", spin(Y, bend * sin(w - 0.4) + lean * 0.5))
	turn(rig, "Tail1", spin(Y, 1.35 * bend * sin(w - 1.2) + lean * 0.6))
	turn(rig, "Tail2", spin(Y, 1.9 * bend * sin(w - 2.0) + lean * 0.4))
	for _, side in { "R", "L" } do
		local k = if side == "R" then 1 else -1
		turn(
			rig,
			"Pec" .. side,
			euler(0, -14 * k + 18 * k * sin(w * 0.8 + k), 12 * k * sin(w * 0.8))
		)
	end
end

-- Черепаха ------------------------------------------------------------------------------------------------

local TURTLE_LOOK = Vector3.new(0.80, 0.12, -0.62)

-- phase — фаза гребка в радианах, steer — куда поворачивает (−1…1), head — рамка головы для взгляда.
local function poseTurtle(
	rig: Rig,
	t: number,
	phase: number,
	steer: number,
	goal: Vector3,
	base: CFrame
)
	for _, side in { "R", "L" } do
		local k = if side == "R" then 1 else -1
		local hard = 1 + steer * k * 0.3
		-- Гребок вниз быстрый, подъём плавный, кончик ласты запаздывает.
		local p = phase + 0.55 * sin(phase)
		turn(
			rig,
			"Flip1" .. side,
			euler(20 * cos(p), (-10 + 17 * cos(p)) * k, (8 + 36 * hard * sin(p)) * k)
		)
		turn(
			rig,
			"Flip2" .. side,
			euler(9 * cos(p - 0.6), 8 * k * cos(p - 0.5), 21 * sin(p - 0.75) * k)
		)
		turn(
			rig,
			"Flip3" .. side,
			euler(7 * cos(p - 1), 6 * k * cos(p - 0.9), 19 * sin(p - 1.35) * k)
		)
		turn(
			rig,
			"Flip4" .. side,
			euler(5 * cos(p - 1.4), 5 * k * cos(p - 1.2), 17 * sin(p - 1.95) * k)
		)
		-- Задние ласты рулят по очереди.
		turn(
			rig,
			"Rear1" .. side,
			euler(
				0,
				(12 * sin(phase * 0.5 + k) + 16 * steer) * k,
				13 * sin(phase * 0.5 + k * 1.4) * k
			)
		)
		turn(
			rig,
			"Rear2" .. side,
			euler(0, 9 * sin(phase * 0.5 + k - 0.7) * k, 15 * sin(phase * 0.5 + k * 1.4 - 0.8) * k)
		)
	end
	-- Шея тянется к крючку, голова доворачивает.
	local to = base:PointToObjectSpace(goal) - Vector3.new(0, 0.1, -2) * rig.scale
	local yaw = math.clamp(math.deg(math.atan2(-to.X, -to.Z)), -62, 62)
	local pitch =
		math.clamp(math.deg(math.atan2(to.Y, Vector3.new(to.X, 0, to.Z).Magnitude)), -30, 34)
	local nod = 3 * sin(phase - 0.6)
	turn(rig, "Neck", euler(pitch * 0.45 - nod, yaw * 0.5, 0))
	turn(rig, "Head", euler(pitch * 0.45 + nod * 0.6, yaw * 0.45, -yaw * 0.12))
	turn(rig, "Jaw", euler(-4 - 5 * math.max(0, sin(t * 1.3)), 0, 0))
	turn(rig, "Tail", euler(8 * sin(t * 2), 12 * sin(t * 1.7), 0))
	local headFrame = base * euler(pitch * 0.9, yaw * 0.95, 0)
	eyes(rig, headFrame, TURTLE_LOOK, goal, rad(22), blink(t, 1.1), 92)
end

-- Скат ----------------------------------------------------------------------------------------------------

local MANTA_LOOK = Vector3.new(0.86, 0.22, -0.46)
local SWEEP = { 13, 17, 21, 25 }

local function poseManta(
	rig: Rig,
	t: number,
	phase: number,
	steer: number,
	goal: Vector3,
	base: CFrame
)
	for _, side in { "R", "L" } do
		local k = if side == "R" then 1 else -1
		for i = 1, 4 do
			-- Волна от плеча к кончику: крыло гнётся, а не хлопает доской.
			local lag = phase - (i - 1) * 0.62
			local up = SWEEP[i] * (sin(lag) + 0.18 * sin(lag * 2)) + (if i > 2 then 5 else 0)
			turn(
				rig,
				`Wing{i}{side}`,
				euler(4 * cos(lag) * i * 0.6, -3 * k * cos(lag), (up + steer * k * 5) * k)
			)
		end
		-- Головные плавники то разворачиваются, то сворачиваются трубочкой.
		local curl = 0.5 + 0.5 * sin(t * 1.6 + k * 0.4)
		turn(rig, "Ceph1" .. side, euler(-10 + 16 * curl, 14 * k * curl, 0))
		turn(rig, "Ceph2" .. side, euler(-16 + 34 * curl, 22 * k * curl, 0))
	end
	for i = 1, 5 do
		turn(
			rig,
			"Tail" .. i,
			euler(4 * sin(phase - 1 - i * 0.5), (4 + i) * sin(t * 1.8 - i * 0.62) - steer * 5, 0)
		)
	end
	eyes(rig, base, MANTA_LOOK, goal, rad(24), blink(t, 0.4), 95)
end

-- Морские коньки -------------------------------------------------------------------------------------------

local HORSE_LOOK = Vector3.new(0.80, 0.10, -0.62)

export type Horse = {
	curl: number,
	nod: number,
	yaw: number,
	sleepy: number,
	joy: number,
	seed: number,
}

local function poseHorse(rig: Rig, t: number, h: Horse, goal: Vector3, base: CFrame)
	local s = h.seed
	for i = 1, 8 do
		-- Хвост: то плотнее закручен, то распускается, волна бежит к кончику.
		local wave = sin(t * 2.3 - i * 0.55 + s)
		turn(
			rig,
			"Tail" .. i,
			euler(h.curl * (4 + 2.6 * i) + wave * (2 + 1.1 * i), 3 * sin(t * 1.7 - i * 0.5 + s), 0)
		)
	end
	turn(rig, "Hip", euler(4 * sin(t * 2.3 + s), 0, 3 * sin(t * 1.4 + s)))
	turn(rig, "Chest", euler(-3 * sin(t * 1.8 + s), h.yaw * 0.15, 0))
	turn(rig, "Neck", euler(h.nod * 0.4 + 2 * sin(t * 1.8 + s + 0.5), h.yaw * 0.3, 0))
	turn(
		rig,
		"Head",
		euler(h.nod + 4 * sin(t * 2.1 + s), h.yaw * 0.55, 6 * sin(t * 1.3 + s) * (1 + h.joy))
	)
	for i = 1, 3 do -- спинной плавник дрожит волной
		turn(rig, "Fin" .. i, spin(Y, 15 * sin(t * 21 - i * 1.5 + s)))
	end
	for _, side in { "R", "L" } do
		local k = if side == "R" then 1 else -1
		turn(
			rig,
			"Pec" .. side,
			euler(0, (10 + 24 * sin(t * (17 + 6 * h.joy) + s)) * k, 14 * sin(t * 17 + s + 1) * k)
		)
	end
	local head = base * euler(h.nod * 1.4, h.yaw, 0)
	eyes(rig, head, HORSE_LOOK, goal, rad(24), math.max(h.sleepy, blink(t, s)), 96)
end

-- Сценки ---------------------------------------------------------------------------------------------------

type Act = {
	from: number, -- когда на сцене, в секундах маршрута
	to: number,
	zone: number,
	rigs: { Rig },
	play: (t: number, dt: number) -> (),
}

local folder: Folder? = nil
local store: { [string]: Rig } = {}
local acts: { Act } = {}
local origin = Vector3.zero

-- Модели лежат в запасе: у каждой одна копия, номер — чтобы у рыбок стаи были свои.
local function rigOf(name: string, scale: number, number: number?): Rig?
	local key = name .. (number or 0)
	local rig = store[key]
	if not rig then
		local home = folder
		if not home then
			home = Instance.new("Folder")
			folder = home
		end
		local made = SeaRig.new(name, home :: Folder, scale)
		if not made then
			return nil
		end
		made.model.Parent = nil
		store[key] = made
		rig = made
	end
	return rig
end

local function put(rig: Rig, frame: CFrame)
	rig.model:PivotTo(frame + origin)
end

-- Осьминог: вплывает слева, наводит взгляд на крючок, поворачивается к нему всем телом, не переставая
-- плыть вправо, через секунду отворачивается и уходит вверх.
type Meet = { enter: number, meet: number, climb: number, gone: number }
local function octopus(when: Meet, zone: number, up: boolean): Act?
	local rig = rigOf("sea_octopus", OCTO_SIZE)
	if not rig then
		return nil
	end
	local a, m, c, g = when.enter, when.meet, math.max(when.climb, when.meet + 0.75), when.gone
	g = math.max(g, c + 0.9)
	local path: Path = if up
		then {
			{ a, 46, 20, -18 },
			{ m, 4, -5, -14 },
			{ c, -14, -9, -12 },
			{ g, -44, -34, -4 },
		}
		else {
			{ a, -52, -13, -18 },
			{ (a + m) / 2, -27, -9.5, -15 },
			{ m, -13.5, -6.5, -11 },
			{ m + 0.6, -8.5, -8.5, -10 },
			{ c + 0.1, 13, -7, -13 },
			{ (c + g) / 2, 21, 13, -15 },
			{ g, 29, 41, -18 },
		}
	local face = octoFace or SeaFace.new(rig, OCTO_LOOK, OCTO_EYE)
	octoFace = face
	face.reset()
	-- Толчки: редкие и сильные; при встрече он висит почти без них.
	local phase = 0.35
	local puffed = false
	local bubbles: ParticleEmitter? = nil
	local bone = rig.joints.Siphon and rig.joints.Siphon.bone
	if bone then
		local ready = bone:FindFirstChildOfClass("ParticleEmitter")
		bubbles = ready
			or Sprites.emitter(bone, "bubble", {
				Enabled = false,
				Lifetime = NumberRange.new(0.5, 1),
				Speed = NumberRange.new(9, 20),
				SpreadAngle = Vector2.new(24, 24),
				EmissionDirection = Enum.NormalId.Bottom,
				Color = ColorSequence.new(Color3.fromRGB(235, 250, 255)),
				Size = Sprites.swell(0.8),
			})
	end
	local frame: CFrame? = nil
	return {
		from = a,
		to = g,
		zone = zone,
		rigs = { rig },
		play = function(t, dt)
			local at, way = along(path, t), heading(path, t)
			local gaze = ease(m - 0.62, m - 0.38, t) * (1 - ease(m + 0.72, m + 1.0, t))
			local greet = ease(m - 0.34, m + 0.12, t) * (1 - ease(m + 0.66, m + 1.12, t))
			if up then
				greet *= 0.35
			end
			phase += dt * (1.15 - 0.55 * greet + 0.5 * ease(c, c + 0.4, t))
			local _, push = jet(phase)
			-- Рывок вперёд в толчке, потом скольжение.
			local go = way.Unit
			at += go * (push * 0.9) + Vector3.new(0, 0.7 * sin(t * 1.9), 0)
			-- В пути мантия впереди, лицо к зрителю и чуть вниз; при встрече — стоя, глазами к крючку.
			local crown = (go * 1.0 + Y * 0.34 + Z * 0.05).Unit
			local swim = SeaRig.frame(at, crown, Vector3.new(-0.12, -0.42, 0.9))
			local hook = Vector3.new(0, 0.4, 0)
			local stand = SeaRig.frame(
				at,
				(Y + go * 0.24 + Vector3.new(0, 0, -0.16)).Unit,
				(hook - at) * Vector3.new(1, 0.7, 1) + Z * 5
			) * CFrame.Angles(0, 0, rad(9 * sin((t - m) * 6.5))) -- качает головой
			local goal = swim:Lerp(stand, greet)
			local now = if frame and dt < 0.2
				then frame:Lerp(goal, 1 - math.exp(-14 * dt))
				else goal
			frame = now
			put(rig, now + (at - now.Position))
			poseOctopus(
				rig,
				t,
				phase,
				greet,
				ease(m - 0.05, m + 0.2, t) * (1 - ease(m + 0.6, m + 0.85, t))
			)
			-- Глаза: сначала вперёд, потом косится на зрителя, видит крючок, а уходя — ещё раз
			-- оглядывается и смотрит вверх.
			local ahead = at + go * 30 + Vector3.new(0, 4, 14)
			local peek = ease(m - 1.15, m - 1.0, t) * (1 - ease(m - 0.72, m - 0.62, t))
			local back = ease(c + 0.18, c + 0.28, t) * (1 - ease(c + 0.55, c + 0.65, t))
			local goalEye = ahead:Lerp(CAMERA, peek):Lerp(hook, math.max(gaze, back))
			-- Настроение: любопытно — ого! — восторг — подмигнул — довольный поплыл дальше.
			local wow = ease(m - 0.55, m - 0.45, t) * (1 - ease(m - 0.14, m + 0.02, t))
			local joy = ease(m - 0.12, m + 0.04, t) * (1 - ease(m + 0.62, m + 0.85, t))
			local wink = ease(m + 0.44, m + 0.52, t) * (1 - ease(m + 0.70, m + 0.80, t))
			local rise = ease(c, c + 0.3, t)
			face.step(
				dt,
				t,
				now,
				goalEye,
				SeaFace.mood({
					{ 1 - rise, { cock = 0.6 * sin(t * 1.3), brow = 0.15 } },
					{ peek, { smile = 0.9, low = 0.3, brow = 0.5 } },
					{ rise, { sad = -0.5, brow = -0.1, smile = 0.8, open = 0.45, pupil = 0.65 } },
					{
						push * (1 - greet),
						{ lid = 0.34, low = 0.45, round = 0.8, open = 0.45, smile = 0 },
					},
					{
						wow,
						{ pupil = 0.05, lid = -0.14, brow = 1, round = 1, open = 1, smile = 0 },
					},
					{
						joy,
						{ pupil = 1, low = 0.34, brow = 0.7, sad = 0.35, smile = 1, open = 1.2 },
					},
					{ wink, { wink = 1, smile = 1, open = 0.6 } },
				})
			)
			if push > 0.5 and not puffed then
				puffed = true
				if bubbles then
					bubbles:Emit(9)
				end
			elseif push < 0.1 then
				puffed = false
			end
		end,
	}
end

-- Плывёт по пути и кренится в повороте. Возвращает рамку и крен.
local function cruise(path: Path, t: number, tilt: number): (CFrame, number)
	local at, way = along(path, t), heading(path, t)
	local after = heading(path, t + 0.12)
	local side = way.Unit:Cross(after.Unit).Y / 0.12 -- поворот, радиан в секунду
	local steer = math.clamp(side * 0.8, -1, 1)
	local face = Vector3.new(way.X, math.clamp(way.Y, -20, 20) * 0.7, way.Z)
	return SeaRig.frame(at, Y, face) * CFrame.Angles(0, 0, rad(tilt) * steer), steer
end

local function turtle(from: number, to: number, zone: number, up: boolean): Act?
	local rig = rigOf("sea_turtle", 2.15)
	if not rig then
		return nil
	end
	local d = to - from
	local function at(k: number): number
		return from + d * k
	end
	-- Из синевы справа — мимо крючка — и у самой камеры влево вверх.
	local path: Path = if up
		then {
			{ at(0), -34, 24, -44 },
			{ at(0.5), 3, 0, -15 },
			{ at(1), 42, -26, 6 },
		}
		else {
			{ at(0), 40, -20, -46 },
			{ at(0.3), 17, -9, -24 },
			{ at(0.55), 0, -6.5, -13 },
			{ at(0.78), -17, -1, -6 },
			{ at(1), -44, 13, 7 },
		}
	local phase = 0
	return {
		from = from,
		to = to,
		zone = zone,
		rigs = { rig },
		play = function(t, dt)
			phase += dt * (6.0 + 1.6 * sin(t * 1.1))
			local base, steer = cruise(path, t, 34)
			-- Гребок подбрасывает тело и слегка задирает нос. Панцирь чуть повёрнут к зрителю.
			base = base
				* CFrame.new(0, 0.7 * cos(phase - 0.5), 0)
				* CFrame.Angles(rad(5 * sin(phase - 0.9) + 8), 0, rad(-16))
			put(rig, base)
			local k = (t - from) / d
			local notice = ease(0.16, 0.34, k) * (1 - ease(0.74, 0.9, k))
			local ahead = base:PointToWorldSpace(Vector3.new(0, 2, -40))
			poseTurtle(rig, t, phase, steer, ahead:Lerp(Vector3.new(0, 0.5, 0), notice), base)
		end,
	}
end

local function manta(from: number, to: number, zone: number, up: boolean): Act?
	local rig = rigOf("sea_manta", 2.1)
	if not rig then
		return nil
	end
	local d = to - from
	local function at(k: number): number
		return from + d * k
	end
	-- Слева сверху, ныряет под крючок, показывает крылья на вираже и уходит вправо к камере.
	local path: Path = if up
		then {
			{ at(0), 40, 22, -40 },
			{ at(0.5), 0, 2, -17 },
			{ at(1), -46, -22, 4 },
		}
		else {
			{ at(0), -48, 16, -42 },
			{ at(0.28), -22, 1, -27 },
			{ at(0.52), -1, -9.5, -17 },
			{ at(0.76), 18, -6, -10 },
			{ at(1), 50, 12, 3 },
		}
	local phase = 1
	return {
		from = from,
		to = to,
		zone = zone,
		rigs = { rig },
		play = function(t, dt)
			phase += dt * 4.4
			local base, steer = cruise(path, t, 46)
			local k = (t - from) / d
			-- Вираж: у крючка разворачивает спину к зрителю, будто красуется.
			local show = ease(0.3, 0.52, k) * (1 - ease(0.7, 0.9, k))
			local bank = if up then 20 else 14 + 34 * show
			base = base
				* CFrame.new(0, 0.9 * cos(phase - 0.4), 0)
				* CFrame.Angles(rad(4 * sin(phase) + 10), 0, rad(bank))
			put(rig, base)
			poseManta(rig, t, phase, steer, Vector3.new(0, 0.5, 0), base)
		end,
	}
end

-- Конёк и трое малышей: один сонный держится за хвостом, второй носится вокруг и кувыркается,
-- третий подплывает рассмотреть крючок.
local FOALS = { "sea_foal_mint", "sea_foal_sunny", "sea_foal_rose" }
local function family(from: number, to: number, zone: number, up: boolean): Act?
	local big = rigOf("sea_horse", 1.95)
	if not big then
		return nil
	end
	local rigs = { big }
	local kids: { Rig? } = {}
	for i, name in FOALS do
		local kid = rigOf(name, ({ 0.92, 0.88, 0.84 })[i])
		kids[i] = kid
		if kid then
			table.insert(rigs, kid)
		end
	end
	local d = to - from
	local function at(k: number): number
		return from + d * k
	end
	local fall = if up then -1 else 1
	local path: Path = {
		{ at(0), 44, -15 * fall, -24 },
		{ at(0.24), 21, -5, -17 },
		{ at(0.5), 12, -2, -14 },
		{ at(0.74), 14, 1, -15 },
		{ at(1), 40, 20 * fall, -12 },
	}
	local hook = Vector3.new(0, 0.4, 0)
	local last: { Vector3 } = {}
	local held: { CFrame } = {}
	local function face(
		rig: Rig,
		n: number,
		spot: Vector3,
		dt: number,
		want: Vector3,
		roll: CFrame
	): CFrame
		local was = last[n] or spot
		last[n] = spot
		local way = (spot - was) / math.max(dt, 1 / 240)
		local look = want + Vector3.new(way.X, 0, way.Z) * 0.12
		local lean = math.clamp(way.X * 0.012, -0.35, 0.35)
		local goal = SeaRig.frame(spot, (Y + X * lean).Unit, look * Vector3.new(1, 0, 1) + Z * 0.01)
		local before = held[n]
		local now = if before and dt < 0.2 then before:Lerp(goal, 1 - math.exp(-9 * dt)) else goal
		now = now.Rotation + spot
		held[n] = now
		put(rig, now * roll)
		return now
	end
	return {
		from = from,
		to = to,
		zone = zone,
		rigs = rigs,
		play = function(t, dt)
			local k = (t - from) / d
			local spot = along(path, t) + Vector3.new(0, 1.1 * sin(t * 2.4), 0)
			local toCamera = (CAMERA - spot).Unit
			local leave = ease(0.7, 0.86, k)
			local side = (hook - spot).Unit * (1 - leave) + X * leave
			local frame = face(big, 1, spot, dt, side * 0.8 + toCamera * 0.75, CFrame.identity)
			local watch = kids[1]
			-- Родитель следит за непоседой.
			local mint = hook
			if watch then
				local out = ease(0.2, 0.42, k) * (1 - ease(0.66, 0.84, k))
				local a = t * 2.1
				local near = spot + Vector3.new(-6.5, 3.5 + sin(t * 3), 3)
				local round = hook
					+ Vector3.new(cos(a) * 6.4 + 1.5, 1.6 + 1.5 * sin(a * 1.3), sin(a) * 4 - 6.5)
				mint = near:Lerp(round, out)
				local now = face(
					watch,
					2,
					mint,
					dt,
					(hook - mint).Unit * (0.3 + out) + toCamera * 0.6 + X * leave * 2,
					CFrame.identity
				)
				poseHorse(watch, t, {
					curl = -0.6 + 0.5 * out,
					nod = 8 * sin(t * 5) * out,
					yaw = 0,
					sleepy = 0,
					joy = out,
					seed = 1,
				}, hook, now)
			end
			poseHorse(big, t, {
				curl = 0.5 * sin(t * 1.2),
				nod = 5 * sin(t * 1.6) - 3,
				yaw = 12 * sin(t * 1.1),
				sleepy = 0.12,
				joy = 0,
				seed = 0,
			}, mint, frame)
			local racer = kids[2]
			if racer then
				-- Кругами вокруг родителя, посередине — кувырок.
				local a = t * 3.1 + 1.4
				local here = spot
					+ Vector3.new(cos(a) * 7.2, 1 + 3.4 * sin(a * 0.5 + 1), sin(a) * 4.6 + 2)
				local flip = ease(0.42, 0.56, k) * 360
				local ahead = Vector3.new(-sin(a), 0, cos(a))
				local now = face(
					racer,
					3,
					here,
					dt,
					ahead * 1.2 + toCamera * 0.8,
					CFrame.Angles(rad(flip), 0, 0)
				)
				poseHorse(racer, t, {
					curl = 0.9 * sin(t * 4),
					nod = 9 * sin(t * 4.4),
					yaw = 10 * sin(t * 3),
					sleepy = 0,
					joy = 1,
					seed = 2,
				}, CAMERA, now)
			end
			local sleepy = kids[3]
			if sleepy then
				-- Дремлет у хвоста, отстаёт, просыпается и бросается догонять.
				local wake = ease(0.52, 0.58, k)
				local lag = along(path, t - 0.28 * (1 - wake))
				local jump = sin(ease(0.52, 0.66, k) * pi) * 2.6
				local here = lag
					+ Vector3.new(5.6 - 1.6 * wake, -6.4 + 0.7 * sin(t * 1.5) + jump, 3.4)
				local now = face(
					sleepy,
					4,
					here,
					dt,
					toCamera * 0.9 - X * 0.45 * (1 - wake) + X * wake * 0.6,
					CFrame.Angles(0, 0, rad(9 * sin(t * 1.3) * (1 - wake)))
				)
				poseHorse(sleepy, t, {
					curl = 0.3,
					nod = (10 + 9 * sin(t * 2)) * (1 - wake),
					yaw = 0,
					sleepy = 0.62 * (1 - wake),
					joy = wake,
					seed = 3,
				}, if wake > 0.5 then spot else here + Vector3.new(0, -4, 20), now)
			end
		end,
	}
end

local function pup(from: number, to: number, zone: number): Act?
	local rig = rigOf("sea_pup", 1.9)
	if not rig then
		return nil
	end
	local d = to - from
	local function at(k: number): number
		return from + d * k
	end
	-- Любопытный: справа, петля вокруг крючка, и обратно в синеву.
	local path: Path = {
		{ at(0), 46, 5, -30 },
		{ at(0.3), 14, -4, -14 },
		{ at(0.5), -6, -6, -12 },
		{ at(0.66), -17, -4, -19 },
		{ at(0.8), -20, 0, -30 },
		{ at(1), -46, 8, -44 },
	}
	return {
		from = from,
		to = to,
		zone = zone,
		rigs = { rig },
		play = function(t)
			local base, steer = cruise(path, t, 30)
			put(rig, base * CFrame.new(0, 0.5 * sin(t * 2), 0))
			poseFish(rig, t, 9, 13, -steer * 16)
		end,
	}
end

-- Стайка: вожак идёт по своей дуге, остальные за ним, у каждого своё место и запаздывание. Один проход
-- сменяется другим: то поперёк кадра, то вокруг крючка.
type Member = { rig: Rig, seat: Vector3, lag: number, beat: number, seed: number }
local SCHOOLS: { { { name: string, count: number, scale: number } } } = {
	{
		{ name = "sea_sardine", count = 9, scale = 0.86 },
		{ name = "sea_anthias", count = 5, scale = 0.95 },
	},
	{
		{ name = "sea_clown", count = 4, scale = 0.95 },
		{ name = "sea_damsel", count = 5, scale = 0.86 },
		{ name = "sea_angel", count = 4, scale = 1.05 },
	},
}
local PASS = 2.9 -- секунд на один проход
local function lane(kind: number, group: number, k: number): Vector3
	local side = if (kind + group) % 2 == 0 then 1 else -1
	local x = side * (k * 2 - 1)
	if (kind + group) % 3 == 0 then
		-- Обходят крючок сзади дугой и уходят туда же, откуда пришли.
		local a = (k * 1.5 - 0.25) * pi
		return Vector3.new(
			side * (cos(a) * 21 + 6),
			9 * sin(a * 0.9) - 7 + 5 * group,
			-12 - 11 * sin(a)
		)
	end
	local low = ({ -10, 9, -2 })[(kind + group * 2) % 3 + 1]
	return Vector3.new(
		x * 46,
		low + 5 * sin(k * pi * 1.4 + group),
		-13 - 5 * group + 9 * cos(k * pi * 2 + kind)
	)
end
local function school(from: number, to: number, zone: number): Act?
	local members: { { Member } } = {}
	local rigs = {}
	for g, group in SCHOOLS[zone] do
		members[g] = {}
		for i = 1, group.count do
			local rig = rigOf(group.name, group.scale * (0.86 + 0.28 * ((i * 0.618) % 1)), i)
			if rig then
				table.insert(rigs, rig)
				local a = i * 2.4
				local r = 1.7 * math.sqrt(i)
				table.insert(members[g], {
					rig = rig,
					seat = Vector3.new(cos(a) * r * 0.4, sin(a) * r * 0.8, cos(a * 1.7) * r * 0.8),
					lag = 0.03 + 0.045 * i,
					beat = 15 + 4 * ((i * 0.37) % 1),
					seed = i * 1.7 + g,
				})
			end
		end
	end
	if #rigs == 0 then
		return nil
	end
	local start = from - 0.6
	return {
		from = from,
		to = to,
		zone = zone,
		rigs = rigs,
		play = function(t)
			for g, list in members do
				for _, m in list do
					local function spot(now: number): Vector3
						local run = (now - start - m.lag - (g - 1) * 1.05) / PASS
						local kind = math.floor(run)
						local wander = Vector3.new(
							sin(now * 1.3 + m.seed) * 0.8,
							sin(now * 1.9 + m.seed * 2) * 0.7,
							cos(now * 1.1 + m.seed * 3) * 0.8
						)
						local here = lane(kind, g, run - kind) + m.seat + wander
						-- Рядом с крючком стайка расступается.
						local flat = here * Vector3.new(1, 1, 0.6)
						local close = 1 - math.clamp(flat.Magnitude / 9, 0, 1)
						return here + flat.Unit * close * close * 7
					end
					local here, soon = spot(t), spot(t + 0.05)
					local way = (soon - here) / 0.05
					if way.Magnitude > 160 then
						way = X -- рыбка только что начала новый проход за краем кадра
					end
					local later = (spot(t + 0.14) - soon) / 0.09
					local steer = if later.Magnitude < 160 and way.Magnitude > 1
						then math.clamp(way.Unit:Cross(later.Unit).Y * 3, -1, 1)
						else 0
					local face = Vector3.new(way.X, way.Y * 0.7, way.Z)
					put(m.rig, SeaRig.frame(here, Y, face) * CFrame.Angles(0, 0, rad(26) * steer))
					local haste = math.clamp(way.Magnitude / 34, 0.7, 1.5)
					poseFish(m.rig, t + m.seed, m.beat * haste, 12, -steer * 14)
				end
			end
		end,
	}
end

-- Расписание ---------------------------------------------------------------------------------------------------

export type Leg = { zone: number, section: number, from: number, to: number }

-- Пока новым сделан только осьминог (решение владельца от 31.12.2026): остальные жители первых двух
-- биомов прежние, их ведёт DiveScene. Новые черепаха, скат, коньки, акулёнок и стайки ждут отмашки.
local ONLY_OCTOPUS = true

-- Крупный житель этой секции — наш? Тогда прежнего DiveScene не выпускает: в первой и третьей частях
-- мелководья это были старые осьминоги.
function DiveActors.owns(zone: number, section: number): boolean
	return zone <= 2 and (not ONLY_OCTOPUS or zone == 1 and section ~= 2)
end
-- И рыбки биома тоже наши?
function DiveActors.schools(zone: number): boolean
	return zone <= 2 and not ONLY_OCTOPUS
end

function DiveActors.clear()
	for _, act in acts do
		for _, rig in act.rigs do
			rig.model.Parent = nil
		end
	end
	table.clear(acts)
end

-- Собирает модели заранее, по одной за кадр.
function DiveActors.prepare(zone: number)
	local list: { { any } } = if zone == 1
		then { { "sea_octopus", OCTO_SIZE } }
		elseif zone == 2 and not ONLY_OCTOPUS then {
			{ "sea_turtle", 2.15 },
			{ "sea_manta", 2.1 },
			{ "sea_horse", 1.95 },
			{ "sea_foal_mint", 0.92 },
			{ "sea_foal_sunny", 0.88 },
			{ "sea_foal_rose", 0.84 },
		}
		else {}
	for _, item in list do
		rigOf(item[1], item[2])
		task.wait()
	end
	for _, group in if DiveActors.schools(zone) then SCHOOLS[zone] else {} do
		for i = 1, group.count do
			rigOf(group.name, group.scale * (0.86 + 0.28 * ((i * 0.618) % 1)), i)
		end
		task.wait()
	end
end

-- legs — секции пути по порядку, seconds — когда крючок встанет.
function DiveActors.plan(legs: { Leg }, seconds: number, up: boolean, at: Vector3)
	DiveActors.clear()
	origin = at
	local function add(act: Act?)
		if act then
			table.insert(acts, act)
		end
	end
	for zone = 1, if ONLY_OCTOPUS then 1 else 2 do
		local own: { Leg } = {}
		for _, leg in legs do
			if leg.zone == zone then
				table.insert(own, leg)
			end
		end
		if #own == 0 then
			continue
		end
		local first, last = own[1], own[#own]
		local ends = last.to
		local final = ends >= seconds - 0.01 -- здесь крючок и остановится
		if DiveActors.schools(zone) then
			add(school(first.from - 0.3, ends + 0.2, zone))
		end
		if up then
			local long = math.max(1.7, ends - first.from + 0.2)
			if zone == 1 then
				local a = first.from - 0.15
				add(octopus({
					enter = a,
					meet = a + long * 0.45,
					climb = a + long * 0.6,
					gone = a + long,
				}, zone, true))
			else
				local cast = { turtle, manta, family }
				add(cast[rng:NextInteger(1, 3)](first.from - 0.1, first.from + long, zone, true))
			end
			continue
		end
		local legOf: { [number]: Leg } = {}
		for _, leg in own do
			legOf[leg.section] = leg
		end
		local one, two, three = legOf[1], legOf[2], legOf[3]
		if zone == 1 then
			local a = if two then two.from - 0.2 else (one or last).from + 0.35
			local span = if two then two.to - two.from else 1.5
			local meet = a + 0.2 + math.max(0.6, span * 0.6)
			local climb = if three then three.from elseif final then seconds - 1.7 else ends
			local gone = if three
				then three.from + math.max(0.9, (three.to - three.from) * 0.5)
				else climb + 1.5
			add(octopus({ enter = a, meet = meet, climb = climb, gone = gone }, zone, false))
			if not ONLY_OCTOPUS and three and three.to - gone > 1.7 then
				add(pup(gone - 0.2, three.to - (if final then 0.5 else 0), zone))
			end
		else
			local function run(leg: Leg?, make: (number, number, number, boolean) -> Act?)
				if leg then
					local stop = if leg.to >= seconds - 0.01 then seconds - 0.4 else leg.to + 0.35
					local from = math.min(leg.from - 0.15, stop - 1.7)
					add(
						make(
							math.max(from, first.from - 0.1),
							math.max(stop, leg.from + 1.5),
							zone,
							false
						)
					)
				end
			end
			run(one, turtle)
			run(two, manta)
			run(three, family)
		end
	end
end

-- Кадр: t — секунда маршрута, zone — где сейчас крючок, home — куда ставить модели.
function DiveActors.step(t: number, dt: number, zone: number, home: Instance)
	for _, act in acts do
		local on = t >= act.from and t <= act.to and act.zone == zone
		for _, rig in act.rigs do
			local parent: Instance? = if on then home else nil
			if rig.model.Parent ~= parent then
				rig.model.Parent = parent
			end
		end
		if on then
			act.play(t, dt)
		end
	end
end

return DiveActors
