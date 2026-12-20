--!strict
-- Хинкаль-Ниндзя: переносит общую позу плюша на круглое тело без шеи и ножек
-- и добавляет свои трюки — сальто, вращение катаны, бег кубарем, нарезку фруктов.
-- Обычные движения берёт у мишки (Clips), поэтому они у них одинаковые.
-- Размеры совпадают с art/plush/hinkal/build.py (сборка печатает их строками BONE, LID, SWORD).
-- Ось Y вверх, хинкаль смотрит в -Z, его правая лапка — в +X.

local Clips = require(script.Parent.Clips)
local Rig = require(script.Parent.Rig)

type Pose = Rig.Pose

local add, both, put = Rig.add, Rig.both, Rig.put
local smooth, envelope, arc = Clips.smooth, Clips.envelope, Clips.arc
local sin, cos, rad, deg = math.sin, math.cos, math.rad, math.deg
local INDEX = Rig.INDEX

local Hinkal = {}

-- Тело ------------------------------------------------------------------------

local RADIUS = 1.24 -- самое широкое место
local CENTER = CFrame.new(0, 1.15, 0)
local UNCENTER = CENTER:Inverse()
local BODY = Vector3.new(0, 0.6, 0)
local TOP = Vector3.new(0, 1, 0)
local HAIR = Vector3.new(0, 2.6, 0)
local SWORD = Vector3.new(1.06, 2.42, 1.1) -- середина рукояти
local SWORD_SIDE = Vector3.new(-0.6712, 0.7413, 0) -- режущая сторона
local SWORD_DIR = Vector3.new(-0.7413, -0.6712, 0) -- к острию
local LID_CLOSE = Vector3.new(-0.1195, 0.1208, -0.2472) -- левое веко, у правого x другого знака
local FOOT_SIZE = Vector3.new(0.33, 0.2, 0.43)
local UPPER, LOWER, PALM = 0.46, 0.36, 0.12
local TIP = 2.42

-- Высота и радиус тела: по ним лапки обходят пузико, а бочка ложится на землю.
local PROFILE: { { number } } = {
	{ 0.07, 0.42 },
	{ 0.28, 1.02 },
	{ 0.56, 1.18 },
	{ 0.88, 1.235 },
	{ 1.22, 1.215 },
	{ 1.56, 1.2 },
	{ 2.1, 0.96 },
	{ 2.4, 0.61 },
	{ 2.62, 0.4 },
	{ 2.92, 0.52 },
	{ 3.08, 0.45 },
}

local function bodyRadius(height: number): number
	local last = PROFILE[1]
	if height <= last[1] then
		return last[2]
	end
	for _, ring in PROFILE do
		if height <= ring[1] then
			local t = (height - last[1]) / math.max(ring[1] - last[1], 1e-3)
			return last[2] + (ring[2] - last[2]) * t
		end
		last = ring
	end
	return 0
end
Hinkal.bodyRadius = bodyRadius

local LIMBS: { [string]: Rig.Limb } = { L = Rig.limb(-1, rad(58)), R = Rig.limb(1, rad(58)) }
local SIDES = { "L", "R" }

-- Ось клинка в покое -> клинок вперёд, режущая сторона вправо.
local SWORD_BASE = CFrame.fromMatrix(
	Vector3.zero,
	Vector3.new(1, 0, 0),
	Vector3.new(0, 0, -1),
	Vector3.new(0, 1, 0)
) * CFrame.fromMatrix(Vector3.zero, SWORD_SIDE, SWORD_DIR, Vector3.new(0, 0, 1)):Inverse()

-- Кости: имя, родитель, начало в стоящей модели. Родители раньше детей.
type BoneInfo = { name: string, parent: string?, at: Vector3 }
local SKELETON: { BoneInfo } = {
	{ name = "Root", parent = nil, at = Vector3.zero },
	{ name = "Body", parent = "Root", at = BODY },
	{ name = "Top", parent = "Body", at = TOP },
	{ name = "Hair", parent = "Top", at = HAIR },
	{ name = "Katana", parent = "Root", at = SWORD },
}
local AT: { [string]: Vector3 } = {}
for _, side in SIDES do
	local m = LIMBS[side].m
	local along = LIMBS[side].along
	local shoulder = Vector3.new(m, 1.36, -0.04)
	for _, item in
		{
			{ name = "Lid", parent = "Top", at = Vector3.new(0.5 * m, 1.84, -0.8) },
			{ name = "Arm", parent = "Top", at = shoulder },
			{ name = "Fore", parent = "Arm", at = shoulder + along * UPPER },
			{ name = "Hand", parent = "Fore", at = shoulder + along * (UPPER + LOWER) },
			{ name = "Foot", parent = "Root", at = Vector3.new(0.66 * m, 0.2, -0.5) },
			{ name = "Knot", parent = "Top", at = Vector3.new(0.07 * m, 1.8, 1.0751) },
			{ name = "Tip", parent = "Knot", at = Vector3.new(0.335 * m, 1.4, 1.1153) },
		} :: { { name: string, parent: string, at: Vector3 } }
	do
		local shared = item.parent == "Top" or item.parent == "Root"
		table.insert(SKELETON, {
			name = item.name .. side,
			parent = if shared then item.parent else item.parent .. side,
			at = item.at,
		})
	end
end
for _, bone in SKELETON do
	AT[bone.name] = bone.at
end
Hinkal.SKELETON = SKELETON

export type Body = {
	frames: { [string]: CFrame }, -- положение костей; Root — в модели, остальные — внутри Root
	hold: number, -- 1 — катана в лапке
	lie: number, -- 1 — лежит на боку и катится
	lift: number, -- высота над землёй
	low: number, -- самая низкая точка
	time: number,
	lastLift: number,
	fall: number,
	flow: number, -- насколько хвосты повязки отлетели назад
	flowSpeed: number,
}

function Hinkal.newBody(): Body
	return {
		frames = {},
		hold = 0,
		lie = 0,
		lift = 0,
		low = 0,
		time = 0,
		lastLift = 0,
		fall = 0,
		flow = 0,
		flowSpeed = 0,
	}
end

local function turned(a: number, b: number, c: number): CFrame
	return CFrame.fromEulerAnglesYXZ(rad(a), rad(b), rad(c))
end

-- Лапка не проходит сквозь тело: если локоть или ладонь внутри, вся рука отводится наружу.
local function clearBody(arm: CFrame, fore: CFrame, hand: CFrame, l: Rig.Limb): CFrame
	local at = arm.Position
	local elbow = arm * (l.along * UPPER)
	local palm = (arm * CFrame.new(l.along * UPPER) * fore * CFrame.new(l.along * LOWER) * hand)
		* (l.along * PALM)
	for _ = 1, 5 do
		local worst, push, point = 0, Vector3.zero, palm
		for index, p in { palm, elbow } do
			local flat = Vector3.new(p.X, 0, p.Z)
			local need = bodyRadius(p.Y + TOP.Y)
			need = if need > 0 then need + (if index == 1 then 0.17 else 0.08) else 0
			local deficit = need - flat.Magnitude
			if deficit > worst then
				worst = deficit
				push = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(l.m, 0, 0)
				point = p
			end
		end
		if worst < 0.004 then
			break
		end
		local lever = point - at
		local axis = lever:Cross(push)
		if axis.Magnitude < 1e-3 then
			break
		end
		local turn = CFrame.fromAxisAngle(axis.Unit, worst / lever.Magnitude)
		arm = CFrame.new(at) * turn * arm.Rotation
		palm = at + turn * (palm - at)
		elbow = at + turn * (elbow - at)
	end
	return arm
end

-- Поза мишки -> положение всех костей хинкаля. dt нужен только хвостам повязки.
function Hinkal.solve(self: Body, pose: Pose, dt: number): Body
	local frames = self.frames
	self.time += dt
	local time = self.time
	local function v(bone: string, k: number): number
		return pose[INDEX[bone] + k]
	end
	local lie = math.clamp(v("Trick", 3) / 90, 0, 1)
	local hold = math.clamp(v("Sword", 4), 0, 1)

	-- Тело. Ножек почти нет, поэтому шаг виден как покачивание вперевалку.
	local drop = 0.1 + 0.3 * math.clamp(v("Body", 5), -0.5, 0.2)
	local body = CFrame.new(
		BODY + Vector3.new(0.8 * v("Body", 4), drop, 0.3 * v("Body", 6)) * (1 - lie)
	) * turned(
		0.75 * v("Body", 1) * (1 - lie),
		v("Body", 2) * (1 - lie),
		1.7 * v("Body", 3) * (1 - lie)
	)
	local top = body
		* CFrame.new(TOP - BODY)
		* turned(
			(0.7 * v("Chest", 1) + 0.4 * v("Head", 1)) * (1 - lie),
			(v("Chest", 2) + 0.7 * v("Head", 2)) * (1 - lie),
			(0.7 * v("Chest", 3) + 0.6 * v("Head", 3)) * (1 - lie)
		)
	frames.Body, frames.Top = body, top

	-- Хвосты повязки и хвостик теста запаздывают за прыжком.
	if dt > 0 then
		local rise = (self.lift - self.lastLift) / dt
		self.lastLift = self.lift
		self.fall += (rise - self.fall) * (1 - math.exp(-14 * dt))
		local goal = math.clamp(math.abs(self.fall) * 5, 0, 55) + 20 * lie
		self.flowSpeed += ((goal - self.flow) * 130 - self.flowSpeed * 13) * dt
		self.flow += self.flowSpeed * dt
	end
	frames.Hair = top
		* CFrame.new(HAIR - TOP)
		* turned(
			1.3 * v("Hair", 1) + math.clamp(self.fall * 1.6, -16, 16),
			0,
			1.4 * v("Hair", 3) + 1.5 * sin(time * 1.9)
		)

	local low = math.huge
	for _, side in SIDES do
		local l = LIMBS[side]
		local m = l.m
		local shut = Rig.lidClosed(pose, side)
		frames["Lid" .. side] = top
			* CFrame.new(
				AT["Lid" .. side]
					- TOP
					+ Vector3.new(-m * LID_CLOSE.X, LID_CLOSE.Y, LID_CLOSE.Z) * shut
			)

		-- Ступня повторяет ступню мишки, только шаги короче.
		local move = Rig.footMove(pose, side)
		local rest = AT["Foot" .. side]
		local at = rest + Vector3.new(0.8 * move.X, move.Y, 0.6 * move.Z)
		local turn = move.Rotation
		if lie > 0 then
			at = at:Lerp(rest + Vector3.new(-0.1 * m, 0.1, 0.3), lie)
			turn = turn:Lerp(CFrame.identity, lie)
		end
		local height = Vector3.new(turn.XVector.Y, turn.YVector.Y, turn.ZVector.Y) * FOOT_SIZE
		at = Vector3.new(at.X, math.max(at.Y, height.Magnitude), at.Z)
		frames["Foot" .. side] = CFrame.new(at) * turn

		-- Лапка.
		local raise = v("Shoulder" .. side, 1)
		local shoulder = CFrame.new(
			AT["Arm" .. side] - TOP + Vector3.new(0, 0.1 * sin(rad(raise)), 0)
		) * CFrame.Angles(0, m * rad(v("Shoulder" .. side, 2)), 0) * CFrame.Angles(
			0,
			0,
			m * rad(0.4 * raise)
		)
		local fore = Rig.limbDelta(pose, INDEX["Fore" .. side], "Fore", l)
		local hand = Rig.limbDelta(pose, INDEX["Hand" .. side], "Hand", l)
		local arm =
			clearBody(shoulder * Rig.limbDelta(pose, INDEX["Arm" .. side], "Arm", l), fore, hand, l)
		frames["Arm" .. side] = top * arm
		frames["Fore" .. side] = frames["Arm" .. side] * CFrame.new(l.along * UPPER) * fore
		frames["Hand" .. side] = frames["Fore" .. side] * CFrame.new(l.along * LOWER) * hand

		-- Хвосты повязки.
		local wind = sin(time * 2.3 + m)
		frames["Knot" .. side] = top
			* CFrame.new(AT["Knot" .. side] - TOP)
			* turned(
				-math.clamp(self.flow, 0, 70) - 2 - 2 * wind,
				0,
				m * (3 * wind + 0.35 * self.flow) + 0.3 * v("Tail", 2)
			)
		frames["Tip" .. side] = frames["Knot" .. side]
			* CFrame.new(AT["Tip" .. side] - AT["Knot" .. side])
			* turned(
				-0.5 * math.clamp(self.flow, 0, 70) - 4 * sin(time * 2.3 + m - 0.9),
				0,
				0.3 * v("Tail", 2)
			)
	end

	-- Катана: за спиной (когда катится — вдоль тела) или в правой лапке.
	local back = top
		* CFrame.new((SWORD - TOP):Lerp(Vector3.new(0, 1.55, 1.12), lie))
		* CFrame.Angles(0, 0, rad(47.8 * lie))
	local palm = frames.HandR * (LIMBS.R.along * PALM)
	if hold > 0 then
		local plane = CFrame.Angles(rad(v("Sword", 3)), 0, 0)
			* CFrame.Angles(0, 0, -rad(v("Sword", 2)))
			* CFrame.Angles(0, rad(v("Sword", 1)), 0)
		local held = CFrame.new(palm + Vector3.new(0, v("Sword", 5), 0)) * plane * SWORD_BASE
		local way = 4 * hold * (1 - hold)
		back = back:Lerp(held, hold) + Vector3.new(0.5, 0.35, 0.45) * way
	end
	frames.Katana = back

	-- Прыжок, сальто, бочка — всем телом, а потом ни одна точка не уходит под землю.
	local trick = CENTER
		* CFrame.Angles(rad(v("Trick", 1)), 0, 0)
		* CFrame.Angles(0, 0, rad(v("Trick", 3)))
		* CFrame.Angles(0, rad(v("Trick", 2)), 0)
		* UNCENTER
	for _, ring in PROFILE do
		local frame, from = body, BODY.Y
		if ring[1] > TOP.Y then
			frame, from = top, TOP.Y
		end
		local middle = trick * frame * Vector3.new(0, ring[1] - from, 0)
		local axis = (trick * frame).YVector.Y
		low = math.min(low, middle.Y - ring[2] * math.sqrt(math.max(0, 1 - axis * axis)))
	end
	for _, side in SIDES do
		local foot = trick * frames["Foot" .. side]
		local size = Vector3.new(foot.XVector.Y, foot.YVector.Y, foot.ZVector.Y) * FOOT_SIZE
		low = math.min(low, foot.Y - size.Magnitude)
		low = math.min(low, (trick * frames["Hand" .. side] * (LIMBS[side].along * PALM)).Y - 0.2)
	end
	if lie > 0 then
		local sword = trick * back
		local edge = math.min((sword * (SWORD_DIR * TIP)).Y, (sword * (SWORD_DIR * 0.56)).Y - 0.2)
		low = math.min(low, low + (edge - low) * lie)
	end
	local jump = v("Root", 5)
	local lift = jump + math.max(0, -(low + jump))
	frames.Root = CFrame.new(v("Root", 4), lift, v("Root", 6)) * turned(0, v("Root", 2), 0) * trick
	self.hold, self.lie, self.lift, self.low = hold, lie, lift, low + lift
	return self
end

-- Точка клинка в осях модели: 0.6 — у гарды, 2.42 — остриё.
function Hinkal.blade(self: Body, along: number): Vector3
	return self.frames.Root * self.frames.Katana * (SWORD_DIR * along)
end
Hinkal.TIP = TIP

-- Кости модели ------------------------------------------------------------------

export type Bones = { bones: { Bone }, rest: { CFrame }, restInverse: { CFrame } }

function Hinkal.bind(model: Instance): Bones?
	local found: { [string]: Bone } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("Bone") then
			found[item.Name] = item
		end
	end
	local result: Bones = { bones = {}, rest = {}, restInverse = {} }
	for i, info in SKELETON do
		local bone = found[info.name]
		if not bone then
			return nil
		end
		local rest = bone.CFrame.Rotation
		local parent = bone.Parent
		while parent and parent:IsA("Bone") do
			rest = parent.CFrame.Rotation * rest
			parent = parent.Parent
		end
		result.bones[i] = bone
		result.rest[i] = rest
		result.restInverse[i] = rest:Inverse()
	end
	return result
end

function Hinkal.apply(target: Bones, self: Body)
	local frames = self.frames
	for i, info in SKELETON do
		local move = frames[info.name]
		local parent = info.parent
		if parent == "Root" then
			move = CFrame.new(-info.at) * move
		elseif parent then
			move = (frames[parent] * CFrame.new(info.at - AT[parent])):Inverse() * move
		end
		target.bones[i].Transform = target.restInverse[i] * move * target.rest[i]
	end
end

-- Трюки -------------------------------------------------------------------------

local STAND: { [string]: boolean } = { stand = true }

-- Направить лапку: out — в сторону, up — вверх, forward — вперёд.
local function aim(
	out: Pose,
	side: string,
	weight: number,
	outward: number,
	up: number,
	forward: number
)
	local d = Vector3.new(outward, up, forward).Unit
	put(out, "Arm" .. side, weight, deg(math.atan2(d.Z, -d.Y)), 0, deg(math.asin(d.X)))
	put(out, "Fore" .. side, weight, 8, 0, 0)
	put(out, "Hand" .. side, weight, 0, 0, 0)
	put(out, "Shoulder" .. side, weight, 0, 0, 0)
end

-- Глубокое приседание с наклоном вперёд.
local function crouch(out: Pose, w: number)
	add(out, "Body", -16 * w, 0, 0, 0, -0.3 * w, 0)
	add(out, "Head", 14 * w, 0, 0)
	for _, side in SIDES do
		Clips.feet[side].out += 0.1 * w
	end
end

local function tuckFeet(up: number, forward: number)
	for _, side in SIDES do
		local foot = Clips.feet[side]
		foot.up += up
		foot.forward += forward
		foot.pitch += 20 * up / 0.2
	end
end

local function blade(
	out: Pose,
	angle: number,
	roll: number,
	pitch: number,
	hold: number,
	up: number?
)
	add(out, "Sword", angle, roll, pitch, hold, up or 0, 0)
end

-- Нарезка фруктов по секундам. Где висит и как разрезан каждый фрукт — MARKS в Fruits.luau:
-- поменял движение или время ударов — пересчитай их (как, написано там же).
local SLICE = {
	-- Залпом с двух лапок: первые четыре рубит по одному, остальные — вихрем.
	tosses = { 0.5, 0.54, 0.52, 0.57, 0.55, 0.6, 0.58, 0.62 },
	cuts = { 1.86, 2.2, 2.54, 3.1, 3.38, 3.56, 3.66, 4.18 },
	throw = 0.5,
	jump = 1.05,
	whirl = 3.28, -- вихрь: три оборота с катаной
	freeze = 4.3, -- застыл в воздухе
	fall = 4.7,
	land = 4.97,
	duration = 7.2,
}
Hinkal.SLICE = SLICE

-- Правая лапка и клинок: время, угол клинка, наклон плоскости, лапка (в сторону, вверх, вперёд).
local STROKES = {
	{ 0.6, 0, 130, 0.5, 0.68, 0.73 }, -- конец броска
	{ 0.82, 60, 130, 0.5, 0.9, 0.15 }, -- за катаной
	{ 1.1, 100, 130, 0.55, 0.85, 0.25 },
	{ 1.66, 100, 130, 0.55, 0.85, 0.25 }, -- сальто
	{ 1.98, -55, 130, 0.5, -0.2, 1 }, -- справа сверху — влево вниз
	{ 2.1, -60, 45, 0.6, -0.4, 0.9 },
	{ 2.32, 55, 45, 0.5, 0.5, 0.9 }, -- обратно: справа снизу — влево вверх
	{ 2.44, 95, 105, 0.55, 0.85, 0.3 },
	{ 2.7, -60, 105, 0.5, -0.3, 0.95 }, -- почти отвесно
	{ 2.88, -75, 22, 0.85, 0, 0.55 },
	{ 2.98, -75, 22, 0.85, -0.15, 0.55 },
	{ 3.22, 35, 22, 0.55, 0, 0.85 }, -- с разворота
	{ 3.44, -78, 10, 0.95, 0.1, 0.35 },
	{ 4.22, -78, 10, 0.95, 0.1, 0.35 }, -- вихрь: катана вытянута в сторону
	{ 4.48, 95, 90, 0.5, 0.95, 0.1 },
	{ 4.7, 95, 90, 0.5, 0.95, 0.1 }, -- застыл, меч над головой
	{ 4.99, -10, 90, 0.4, 0.1, 0.95 }, -- удар вместе с приземлением
	{ 5.16, -10, 90, 0.4, 0.1, 0.95 },
	{ 5.45, -95, -24, 0.95, 0.35, 0.25 }, -- катана в сторону
}

-- Ровное вращение от 0 до 1: разгон и торможение по ramp секунд, без пика скорости посередине.
local function evenly(a: number, b: number, ramp: number, t: number): number
	local length = b - a
	local x = math.clamp(t - a, 0, length)
	local speed = 1 / (length - ramp)
	if x < ramp then
		return speed * x * x / (2 * ramp)
	elseif x > length - ramp then
		return 1 - speed * (length - x) ^ 2 / (2 * ramp)
	end
	return speed * (x - ramp / 2)
end

local function stroke(t: number): { number }
	local from = STROKES[1]
	if t <= from[1] then
		return from
	end
	for i = 2, #STROKES do
		local to = STROKES[i]
		if t < to[1] then
			local k = smooth(from[1], to[1], t)
			local mixed = {}
			for n = 1, 6 do
				mixed[n] = from[n] + (to[n] - from[n]) * k
			end
			return mixed
		end
		from = to
	end
	return from
end

local ROLL_FROM, ROLL_TO = 0.55, 2.75
local ROLL_LOOP = RADIUS * 2 -- круг, на который приходится ровно два оборота бочки

local MOVES: { [string]: Clips.Gesture } = {
	-- Сальто назад.
	Backflip = {
		duration = 1.9,
		postures = STAND,
		toPlayer = true,
		aimUntil = 0.3,
		freeHead = true,
		play = function(out, _, t)
			local ready = envelope(t, 0.5, 0.26, 0.18)
			local air = smooth(0.4, 0.55, t) * (1 - smooth(0.98, 1.16, t))
			local land = envelope(t - 1.1, 0.5, 0.09, 0.36)
			crouch(out, ready + 1.1 * land)
			both(out, "Arm", -48 * ready, 0, 12 * ready)
			local swing = envelope(t - 0.34, 0.4, 0.14, 0.2)
			both(out, "Arm", 70 * swing, 0, 60 * swing)
			for _, side in SIDES do
				put(out, "Arm" .. side, air, 62, 0, 34)
				put(out, "Fore" .. side, air, 40, 0, 0)
				-- Приземлился: лапки в стороны, «та-дам».
				local finish = envelope(t - 1.12, 0.75, 0.2, 0.35)
				put(out, "Arm" .. side, finish, 2, 30, 112)
			end
			tuckFeet(0.14 * air, 0.12 * air)
			add(out, "Trick", 360 * smooth(0.44, 1.1, t), 0, 0)
			add(out, "Root", 0, 0, 0, 0, 2.1 * arc(0.42, 1.14, t), 0)
		end,
	},
	-- Катится бочком по кругу и возвращается на место.
	BarrelRoll = {
		duration = 3.7,
		postures = STAND,
		freeHead = true,
		play = function(out, _, t, _, side)
			crouch(out, 0.8 * envelope(t, 0.6, 0.3, 0.25))
			local w = smooth(0.35, 0.75, t) * (1 - smooth(2.6, 3, t))
			local way = smooth(ROLL_FROM, ROLL_TO, t)
			local a = 2 * math.pi * way
			add(
				out,
				"Root",
				0,
				360 * way * side,
				0,
				ROLL_LOOP * (cos(a) - 1) * side,
				0.35 * arc(0.3, 0.75, t) + 0.4 * arc(2.55, 3.02, t),
				-ROLL_LOOP * sin(a)
			)
			add(out, "Trick", 0, 720 * way, 90 * w)
			for _, name in SIDES do
				put(out, "Arm" .. name, w, 6, 0, 168)
				local finish = envelope(t - 2.95, 0.7, 0.2, 0.35)
				put(out, "Arm" .. name, finish, 2, 30, 112)
			end
			-- Встал и чуть покачнулся: голова кружится.
			local dizzy = envelope(t - 3, 0.7, 0.15, 0.4)
			add(out, "Head", 0, 0, 9 * dizzy * sin((t - 3) * 11))
			crouch(out, 0.7 * envelope(t - 2.95, 0.4, 0.1, 0.28))
		end,
	},
	-- Вращает катану диском, подбрасывает, ловит и крутит обратно.
	BladeSpin = {
		duration = 5.9,
		postures = STAND,
		toPlayer = true,
		aimUntil = 0.5,
		freeHead = true,
		play = function(out, _, t)
			local hold = smooth(0.35, 0.75, t) * (1 - smooth(5.2, 5.65, t))
			local w = smooth(0.1, 0.5, t) * (1 - smooth(5.35, 5.8, t))
			local toss = arc(2.5, 3.4, t)
			local spin = 360 * 4 * smooth(0.7, 2.5, t)
				+ 360 * 2 * smooth(2.35, 3.5, t)
				- 360 * 3 * smooth(3.6, 4.8, t)
			local rolling = envelope(t - 0.45, 4.75, 0.4, 0.4)
			local final = envelope(t - 4.7, 0.9, 0.25, 0.3)
			-- Диск наклонён: над головой выше, снаружи ниже, поэтому никого не задевает.
			local pace = 2 * math.pi * t / 1.15
			blade(
				out,
				spin,
				52 * rolling + 8 * final,
				5 * sin(pace) * rolling + 24 * final,
				hold,
				2.1 * toss
			)
			aim(
				out,
				"R",
				w,
				0.64 + 0.05 * sin(pace) * rolling,
				0.78 + 0.1 * toss,
				0.66 + 0.06 * cos(pace) * rolling
			)
			-- Левая лапка за спиной, в конце — вперёд, стойка ниндзя.
			put(out, "ArmL", w * (1 - final), -34, 0, 26)
			aim(out, "L", final, 0.25, 0.1, 1)
			crouch(out, (0.35 + 0.12 * sin(pace * 2)) * rolling * (1 - toss) + 0.75 * final)
			add(out, "Chest", 0, 0, -5 * rolling * sin(pace))
			add(out, "Head", 16 * toss, 0, 0)
			Clips.feet.L.forward += 0.22 * (final + 0.4 * rolling)
			Clips.feet.R.forward -= 0.18 * (final + 0.4 * rolling)
		end,
	},
	-- Подбрасывает фрукты, зависает вместе с ними и рубит катаной; эпичное приземление.
	FruitSlice = {
		duration = SLICE.duration,
		postures = STAND,
		toPlayer = true,
		aimUntil = 0.42,
		freeHead = true,
		play = function(out, _, t)
			-- Присел, замахнулся обеими лапками и швырнул все фрукты вверх.
			crouch(out, 1.1 * envelope(t - 0.15, 0.4, 0.22, 0.16))
			local pose = stroke(t)
			local x: number, up: number, forward: number = pose[4], pose[5], pose[6]
			local toss = envelope(t - 0.1, 0.95, 0.15, 0.3)
			if t < 0.6 then
				-- Замах назад и бросок снизу вперёд.
				local arm = rad(5 - 47 * smooth(0.2, 0.42, t) + 175 * smooth(0.42, 0.6, t))
				up = -cos(arm)
				forward = sin(arm)
			end
			aim(
				out,
				"L",
				toss,
				0.5,
				if t < 0.6 then up else 0.68,
				if t < 0.6 then forward else 0.73
			)
			add(out, "Head", 16 * envelope(t - 0.5, 1, 0.15, 0.3), 0, 0)

			-- Прыжок: сальто с винтом, плывёт от фрукта к фрукту, вниз камнем.
			local lift = 2 * smooth(SLICE.jump, SLICE.jump + 0.5, t)
				+ 0.2 * smooth(1.6, 3.2, t)
				+ 1.6 * smooth(SLICE.whirl, SLICE.freeze, t)
				+ 0.1 * smooth(SLICE.freeze, SLICE.fall, t)
			local down = math.clamp((t - SLICE.fall) / (SLICE.land - SLICE.fall), 0, 1)
			add(out, "Root", 0, 0, 0, 0, lift * (1 - down * down), 0)
			crouch(out, envelope(t - 0.76, 0.42, 0.2, 0.16))
			local air = smooth(SLICE.jump + 0.1, SLICE.jump + 0.35, t)
				* (1 - smooth(SLICE.fall, SLICE.land, t))
			local flip = envelope(t - 1.1, 0.6, 0.18, 0.2)
			local frozen = envelope(t - SLICE.freeze, 0.6, 0.18, 0.15)
			add(out, "Trick", 360 * evenly(1.07, 1.7, 0.13, t), 360 * evenly(1.07, 1.7, 0.13, t), 0)
			add(out, "Trick", 0, 1080 * evenly(SLICE.whirl - 0.04, SLICE.freeze + 0.04, 0.18, t), 0)

			-- На каждый удар — выпад: бросок к фрукту, наклон и подскок.
			local a = envelope(t - 1.68, 0.4, 0.16, 0.18)
			local b = envelope(t - 2.02, 0.4, 0.16, 0.18)
			local c = envelope(t - 2.36, 0.4, 0.16, 0.18)
			local d = envelope(t - 2.76, 0.6, 0.22, 0.24)
			local whirl = envelope(t - SLICE.whirl, 1.1, 0.25, 0.25)
			add(out, "Trick", -10 * (a + c) + 16 * frozen, 0, 12 * a - 14 * b - 8 * c + 18 * d)
			add(out, "Trick", 0, 0, -14 * whirl)
			local x1, z1 = 0.7 * a - 0.3 * b - 0.7 * c - 0.8 * d, -0.45 * (a + b + c)
			add(out, "Root", 0, 0, 0, x1, 0.3 * (a + c) - 0.25 * b, z1)

			-- Ножки: поджаты в сальто, бьют на ударах, шпагат в вихре и над землёй.
			local kick = 0.42 * math.sin((t - 1.68) * 9.2) * air * (1 - whirl) * (1 - flip)
			tuckFeet(0.12 * air + 0.1 * flip, 0.1 * flip)
			Clips.feet.L.forward += kick + 0.35 * (whirl + frozen) * air
			Clips.feet.R.forward -= kick + 0.35 * (whirl + frozen) * air
			for _, foot in SIDES do
				Clips.feet[foot].out += 0.18 * (whirl + frozen) * air
			end

			-- Разворот к каждому фрукту; к арбузу — через полный оборот.
			local yaw = -21 * smooth(1.5, 1.8, t)
				+ 32 * smooth(1.96, 2.2, t)
				+ 32 * smooth(2.3, 2.54, t)
				+ 392 * smooth(2.6, 3.13, t)
				- 75 * smooth(4.05, 4.6, t)
			add(out, "Root", 0, yaw, 0)

			-- Клинок.
			local hold = smooth(1.5, 1.74, t) * (1 - smooth(6.3, 6.75, t))
			local w = smooth(0.1, 0.25, t) * (1 - smooth(6.4, 6.85, t))
			local tip = 32 * smooth(2.64, 2.9, t) * (1 - smooth(3.2, 3.44, t))
			blade(out, pose[2], pose[3], tip, hold)
			aim(out, "R", w, x, up, forward)
			local sway = 48 * math.sin((t - 1.68) * 8) * (1 - whirl) * (1 - frozen)
			put(out, "ArmL", air, -20 + sway, 0, 74 + 16 * whirl)

			-- Приземление: глубоко присел, лапка в землю, потом катана в сторону.
			local ground = smooth(SLICE.land - 0.05, SLICE.land + 0.1, t) * (1 - smooth(6, 6.5, t))
			crouch(out, 1.25 * ground)
			add(out, "Body", -5 * ground, 0, 0)
			aim(out, "L", ground, 0.2, -0.72, 0.62)
			Clips.feet.L.forward += 0.34 * ground
			Clips.feet.R.forward -= 0.4 * ground
			-- Взгляд снизу вверх после паузы.
			add(out, "Head", 22 * envelope(t - 5.4, 0.95, 0.3, 0.35), 0, 0)
		end,
	},
}

local KIND: {
	moves: { [string]: Clips.Gesture },
	weights: { [string]: number },
	rolls: number?,
} =
	{
		moves = MOVES,
		weights = { Backflip = 3, BarrelRoll = 2.5, BladeSpin = 3, FruitSlice = 4 },
		rolls = RADIUS,
	}

Hinkal.KIND = KIND

return Hinkal
