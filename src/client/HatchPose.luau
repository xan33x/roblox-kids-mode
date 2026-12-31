--!strict
-- Рыбак рядом с яйцом (client/HatchAct): отскакивает, таращится, бежит, прыгает, держит рыбу.
-- Стойка — набор чисел и точек, между стойками их ведут пружины: тело не останавливается разом,
-- а чуть проскакивает и возвращается, кисти и голова запаздывают за спиной. Суставы находит
-- client/BodyRig, ставит Controllers/Poses (Poses.hatch). Подходит любому R15.
-- Всё считается в системе корня (HumanoidRootPart): −Z — вперёд, +X — вправо. Сам корень стоит на
-- месте, а тело от него уходит: так сцену видно и у чужого игрока, и ничего не надо слать по сети.

local FishHold = require(game:GetService("ReplicatedStorage").Shared.FishHold)

local BodyRig = require(script.Parent.BodyRig)

local HatchPose = {}

type Value = any -- число или Vector3
export type Shape = { [string]: Value }

export type Fish = {
	model: Model,
	hold: FishHold.Hold,
	float: CFrame, -- где она висит, пока её не схватили (в мире)
	grab: number, -- 0 — висит, 1 — лежит на правой ладони
	both: number, -- 0 — на одной ладони над головой, 1 — в двух руках
	bob: number, -- качок рук: радуется и подкидывает её
}

export type State = {
	on: boolean, -- false — отдать тело аниматору
	w: number, -- вес позы, его ведёт Controllers/Poses
	clock: number,
	act: string,
	now: Shape,
	speed: Shape,
	at: Vector3, -- где ноги, от корня; y — высота прыжка
	yaw: number,
	look: Vector3?, -- куда смотрит, в мире
	gazeX: number,
	gazeY: number,
	gazeVX: number,
	gazeVY: number,
	tilt: number, -- наклон головы набок
	shiver: number,
	run: number, -- 0 — стоит, 1 — бежит
	stride: number, -- шагов пройдено
	mood: string,
	face: { [string]: number },
	fish: Fish?,
}

-- hip* — таз (y — присел, z — назад), chest* — наклон (+ назад) и поворот (+ влево), neckP — кивок.
-- l*, r* — ступни: x, z, поворот, высота, носок. R, L — ладони от середины плеч, Rf, Lf — куда
-- пальцы, Rn, Ln — куда смотрит ладонь.
local function both(at: Vector3, fingers: Vector3, face: Vector3): Shape
	local flip = Vector3.new(-1, 1, 1)
	return {
		R = at,
		Rf = fingers,
		Rn = face,
		L = at * flip,
		Lf = fingers * flip,
		Ln = face * flip,
	}
end

local BASE: Shape = {
	snap = 15, -- насколько упруга пружина: больше — резче
	loose = 0.62, -- меньше единицы — проскакивает и возвращается
	hipX = 0,
	hipY = 0.08,
	hipZ = 0,
	hipP = 0,
	hipT = 0,
	chestP = 0,
	chestT = 0,
	chestR = 0,
	neckP = 0,
	lx = -0.46,
	lz = -0.05,
	lt = 0.18,
	ly = 0,
	lp = 0,
	rx = 0.46,
	rz = 0.08,
	rt = -0.18,
	ry = 0,
	rp = 0,
}

local function shape(arms: Shape, change: Shape): Shape
	local out = table.clone(BASE)
	for _, from in { arms, change } do
		for key, value in from do
			out[key] = value
		end
	end
	return table.freeze(out)
end

local v = Vector3.new
local SHAPES: { [string]: Shape } = {
	stand = shape(both(v(1.45, -2.1, -0.2), v(0.1, -1, -0.15), v(-1, 0, 0)), {}),
	-- Яйцо летит прямо на него: отклонился, ладони вперёд.
	brace = shape(both(v(0.95, 0.15, -1.5), v(0.2, 1, -0.1), v(0, 0, -1)), {
		snap = 20,
		hipY = 0.34,
		hipZ = 0.2,
		chestP = 0.24,
		neckP = -0.1,
		lx = -0.55,
		lz = -0.4,
		rx = 0.55,
		rz = 0.45,
		rt = -0.5,
	}),
	-- Присел перед прыжком, руки ушли назад.
	dip = shape(both(v(1.5, -1.6, 0.85), v(0.2, -0.8, 0.6), v(-1, 0, 0)), {
		snap = 30,
		loose = 0.8,
		hipY = 0.85,
		hipP = -0.12,
		chestP = -0.38,
		neckP = 0.25,
		lx = -0.58,
		rx = 0.58,
	}),
	-- Отскок назад: ноги выброшены вперёд, руки взлетели.
	air = shape(both(v(2.5, 1.25, -0.5), v(0.55, 0.85, -0.2), v(0, 0.1, -1)), {
		snap = 26,
		hipY = -0.02,
		hipP = 0.18,
		chestP = 0.12,
		neckP = -0.05,
		lx = -0.62,
		lz = -0.75,
		ly = 0.75,
		lp = 0.45,
		rx = 0.6,
		rz = -0.3,
		ry = 0.5,
		rp = 0.2,
	}),
	-- Приземлился на широко расставленные ноги.
	land = shape(both(v(3.15, -0.5, -0.5), v(0.9, 0.15, -0.4), v(0, -0.6, -0.8)), {
		snap = 26,
		loose = 0.5,
		hipY = 1.02,
		hipZ = 0.12,
		chestP = -0.36,
		neckP = 0.22,
		lx = -0.95,
		lz = -0.35,
		lt = 0.5,
		rx = 0.95,
		rz = 0.35,
		rt = -0.6,
	}),
	-- Пригнулся, руки в стороны, глаз не сводит с яйца.
	awe = shape(both(v(3.15, -0.15, -0.7), v(0.85, 0.55, -0.2), v(-0.1, 0.1, -1)), {
		snap = 11,
		loose = 0.5,
		hipY = 0.56,
		hipZ = 0.1,
		chestP = -0.2,
		neckP = 0.08,
		lx = -0.82,
		lz = -0.4,
		lt = 0.4,
		rx = 0.82,
		rz = 0.32,
		rt = -0.55,
	}),
	-- Яйцо дёрнулось: отпрянул, прикрылся.
	flinch = shape(both(v(1.05, 0.25, -1.3), v(0.15, 1, -0.1), v(0, 0, -1)), {
		snap = 27,
		loose = 0.55,
		hipY = 0.4,
		hipZ = 0.42,
		chestP = 0.26,
		neckP = -0.16,
		lx = -0.75,
		lz = -0.5,
		lt = 0.3,
		lp = 0.2,
		rx = 0.8,
		rz = 0.4,
		rt = -0.6,
	}),
	-- Затаил дыхание: тянется к яйцу, кулаки у подбородка.
	hush = shape(both(v(0.42, -0.35, -1.15), v(-0.25, 1, 0.1), v(-0.6, 0, 0.6)), {
		snap = 8,
		loose = 0.8,
		hipY = 0.68,
		hipZ = -0.15,
		chestP = -0.42,
		neckP = 0.3,
		lx = -0.7,
		lz = -0.5,
		lt = 0.2,
		rx = 0.72,
		rz = 0.42,
		rt = -0.5,
	}),
	-- Вспышка: откинулся и закрылся правым локтем.
	blast = shape({
		R = v(-0.35, 0.65, -1.15),
		Rf = v(-1, 0.25, 0),
		Rn = v(0, 0, -1),
		L = v(-2.2, 0.3, 0.45),
		Lf = v(-0.9, 0.4, 0.2),
		Ln = v(0, 0, -1),
	}, {
		snap = 30,
		hipY = 0.45,
		hipZ = 0.5,
		hipP = 0.12,
		chestP = 0.42,
		chestT = 0.25,
		neckP = 0.05,
		lx = -0.7,
		lz = -0.8,
		lp = 0.3,
		rx = 0.75,
		rz = 0.6,
		rt = -0.7,
	}),
	-- Увидел, кто внутри: вытянулся на носках, кулаки вверх.
	joy = shape(both(v(1.7, 1.75, -0.45), v(0, 1, 0), v(-0.3, 0, -1)), {
		snap = 17,
		loose = 0.45,
		hipY = -0.04,
		chestP = 0.2,
		neckP = 0.12,
		lx = -0.6,
		ly = 0.12,
		lp = -0.25,
		rx = 0.6,
		ry = 0.12,
		rp = -0.25,
	}),
	-- Бег: ноги и руки ведёт шаг (state.run), тут только наклон.
	run = shape(both(v(1.15, -1.35, -0.6), v(-0.1, -0.2, -1), v(-1, 0, 0)), {
		snap = 20,
		loose = 0.8,
		hipY = 0.3,
		hipP = -0.1,
		chestP = -0.36,
		neckP = 0.3,
		lx = -0.3,
		rx = 0.3,
	}),
	-- Последний шаг: толчок с двух ног.
	gather = shape(both(v(1.35, -1.75, 0.95), v(0.1, -0.7, 0.7), v(-1, 0, 0)), {
		snap = 38,
		loose = 0.85,
		hipY = 0.95,
		hipP = -0.1,
		chestP = -0.4,
		neckP = 0.5,
		lx = -0.42,
		lz = -0.45,
		rx = 0.45,
		rz = 0.35,
	}),
	-- Взлетел: правая рука — к рыбе, левая держит равновесие, колено поднято.
	reach = shape({
		R = v(0.55, 2.15, -0.25),
		Rf = v(0.3, 0.8, 0.5),
		Rn = v(0, 1, -0.3),
		L = v(-2.6, -0.2, 0.35),
		Lf = v(-0.8, -0.5, 0.2),
		Ln = v(0, -1, 0),
	}, {
		snap = 24,
		hipY = -0.08,
		hipP = 0.1,
		hipT = 0.2,
		chestP = 0.2,
		chestR = 0.14,
		neckP = 0.25,
		lx = -0.38,
		lz = -0.62,
		ly = 1.05,
		lp = 0.1,
		rx = 0.32,
		rz = 0.62,
		ry = 0.2,
		rp = -0.9,
	}),
	-- Приземлился с рыбой в правой руке: глубоко присел, левая тянется к ней.
	clasp = shape({
		R = v(0.55, 1.8, -0.5),
		Rf = v(0.2, 0.3, 0.8),
		Rn = v(0, 1, 0),
		L = v(-0.75, 0.5, -1.15),
		Lf = v(0.2, 0.7, -0.6),
		Ln = v(0, 1, 0),
	}, {
		snap = 24,
		loose = 0.5,
		hipY = 1.08,
		hipZ = 0.12,
		chestP = -0.14,
		neckP = 0.2,
		lx = -0.88,
		lz = -0.35,
		lt = 0.45,
		rx = 0.88,
		rz = 0.32,
		rt = -0.5,
	}),
	-- Держит в двух руках, грудь вперёд.
	proud = shape(both(v(0.8, -0.9, -1.3), v(-0.2, 0.1, -1), v(0, 1, 0)), {
		snap = 10,
		loose = 0.5,
		hipY = 0.14,
		chestP = 0.16,
		neckP = 0.02,
		lx = -0.58,
		lz = -0.22,
		lt = 0.35,
		rx = 0.58,
		rz = 0.12,
		rt = -0.4,
	}),
}

-- Мимика: числа FaceControls. Есть не у каждой головы; у старых лиц просто ничего не меняется.
local FACES: { [string]: { [string]: number } } = {
	calm = {},
	wow = {
		JawDrop = 0.75,
		Funneler = 0.25,
		OuterBrowRaiser = 1,
		InnerBrowRaiser = 0.8,
		EyeUpperLidRaiser = 1,
	},
	fright = {
		JawDrop = 0.4,
		LipStretcher = 0.8,
		InnerBrowRaiser = 1,
		EyeUpperLidRaiser = 1,
	},
	hush = { BrowLowerer = 0.35, InnerBrowRaiser = 0.5, EyeUpperLidRaiser = 0.7, Funneler = 0.5 },
	shut = { EyeClosed = 1, BrowLowerer = 0.8, LipStretcher = 0.6, CheekRaiser = 0.7 },
	joy = {
		JawDrop = 0.6,
		LipCornerPuller = 1,
		CheekRaiser = 0.55,
		OuterBrowRaiser = 0.7,
		InnerBrowRaiser = 0.4,
	},
	smile = { JawDrop = 0.22, LipCornerPuller = 1, CheekRaiser = 0.45, OuterBrowRaiser = 0.35 },
}
local SINGLE = { JawDrop = true, Funneler = true } -- остальные мышцы парные: Left…, Right…

function HatchPose.new(): State
	local speed: Shape = {}
	for key, value in SHAPES.stand do
		speed[key] = value * 0
	end
	return {
		on = true,
		w = 0,
		clock = 0,
		act = "stand",
		now = table.clone(SHAPES.stand),
		speed = speed,
		at = Vector3.zero,
		yaw = 0,
		look = nil,
		gazeX = 0,
		gazeY = 0,
		gazeVX = 0,
		gazeVY = 0,
		tilt = 0,
		shiver = 0,
		run = 0,
		stride = 0,
		mood = "calm",
		face = {},
		fish = nil,
	}
end

function HatchPose.set(state: State, act: string)
	if SHAPES[act] then
		state.act = act
	end
end

-- Толчок: ось key получает скорость, пружина сама вернёт её на место.
function HatchPose.kick(state: State, key: string, power: Value)
	state.speed[key] += power
end

function HatchPose.step(state: State, dt: number)
	dt = math.min(dt, 0.1)
	state.clock += dt
	local goal, now, speed = SHAPES[state.act], state.now, state.speed
	local steps = math.max(1, math.ceil(dt * 120))
	local h = dt / steps
	for _ = 1, steps do
		for key, want in goal do
			if key == "snap" or key == "loose" then
				continue
			end
			local w = goal.snap
			local soft = goal.loose
			local first = string.sub(key, 1, 1)
			if first == "l" or first == "r" then
				soft = 1 -- ступни по земле не пружинят
				w *= 1.25
			elseif first == "R" or first == "L" then
				w *= 0.88 -- кисти запаздывают за плечами
			end
			speed[key] += ((want - now[key]) * w * w - speed[key] * 2 * soft * w) * h
			now[key] += speed[key] * h
		end
	end
end

local function wrap(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end

-- Нога на бегу: полшага ступня стоит на земле и уходит назад, полшага летит вперёд.
local function stride(phase: number): (number, number, number)
	local p = phase % 1
	if p < 0.42 then
		local k = p / 0.42
		return -0.95 + 1.9 * k, 0, -0.35 * k
	end
	local k = (p - 0.42) / 0.58
	return 0.95 - 1.9 * k * k * (3 - 2 * k), math.sin(k * math.pi) * 1.05, -0.8 * (1 - k) + 0.25 * k
end

-- Transform каждого сустава и где сейчас рыба (в системе корня). ground — высота земли там же.
function HatchPose.solve(
	character: Model,
	state: State,
	home: CFrame,
	ground: number,
	dt: number
): (BodyRig.Pose?, CFrame?)
	local rig = BodyRig.of(character)
	local right = character:FindFirstChild("RightHand")
	local left = character:FindFirstChild("LeftHand")
	if not (rig and right and right:IsA("BasePart") and left and left:IsA("BasePart")) then
		return nil, nil
	end
	local out: BodyRig.Pose = {}
	local n, t = state.now, state.clock
	local thigh = rig.RightKnee.c0.Position - rig.RightHip.c1.Position
	local shin = rig.RightAnkle.c0.Position - rig.RightKnee.c1.Position
	local size = (thigh.Magnitude + shin.Magnitude) / 1.53
	local upper = rig.RightElbow.c0.Position - rig.RightShoulder.c1.Position
	local lower = rig.RightWrist.c0.Position - rig.RightElbow.c1.Position
	local reach = (upper.Magnitude + lower.Magnitude + right.Size.Y * 0.5) / 2.35
	local body = CFrame.new(state.at) * CFrame.Angles(0, state.yaw, 0)
	local run = state.run

	-- Живое тело: дышит, переминается, дрожит от волнения.
	local breathe = math.sin(t * 2.4) * 0.03
	local sway = math.sin(t * 1.7) * 0.07 * (1 - run)
	local shiver = math.sin(t * 47) * 0.02 * state.shiver
	local bounce = math.abs(math.sin(state.stride * math.pi * 2)) * 0.2 * run

	local root = rig.Root
	local hips = body
		* CFrame.new(
			Vector3.new(n.hipX + sway + shiver, -(n.hipY + breathe) + bounce, n.hipZ) * size
		)
		* CFrame.Angles(0, n.hipT + math.sin(state.stride * math.pi * 2) * 0.22 * run, 0)
		* CFrame.Angles(n.hipP, 0, -sway * 0.6)
	hips = body * CFrame.new(root.c0.Position) * (body:Inverse() * hips) * root.c1:Inverse()
	out[root.inst] = root.c0:Inverse() * hips * root.c1

	local turned = state.yaw + n.hipT
	-- Куда смотреть: голова догоняет цель пружиной, грудь помогает ей на четверть.
	local wantX, wantY = 0, 0
	local neck = (hips * rig.Waist.c0).Position + Vector3.new(0, 1.8 * size, 0)
	if state.look then
		local to = home:PointToObjectSpace(state.look) - neck
		if to.Magnitude > 0.1 then
			wantX = math.clamp(wrap(math.atan2(-to.X, -to.Z) - turned), -1.5, 1.5)
			wantY = math.clamp(math.asin(to.Unit.Y), -0.75, 0.95)
		end
	end
	local slice = math.min(dt, 0.05)
	state.gazeVX += ((wantX - state.gazeX) * 190 - state.gazeVX * 15) * slice
	state.gazeVY += ((wantY - state.gazeY) * 190 - state.gazeVY * 15) * slice
	state.gazeX += state.gazeVX * slice
	state.gazeY += state.gazeVY * slice

	local twist = turned
		+ n.chestT
		+ state.gazeX * 0.3
		- math.sin(state.stride * math.pi * 2) * 0.3 * run
	local chest = BodyRig.set(
		rig,
		out,
		"Waist",
		hips,
		CFrame.Angles(0, twist, 0)
			* CFrame.Angles(n.chestP + breathe + 0.22 * state.gazeY, 0, 0)
			* CFrame.Angles(0, 0, n.chestR + sway * 0.7 + shiver)
	)
	local headX = twist + math.clamp(turned + state.gazeX - twist, -1.15, 1.15)
	BodyRig.set(
		rig,
		out,
		"Neck",
		chest,
		CFrame.Angles(0, headX, 0)
			* CFrame.Angles(math.clamp(state.gazeY + n.neckP * 0.4, -0.75, 0.9), 0, 0)
			* CFrame.Angles(0, 0, state.tilt + shiver * 2)
	)

	-- Ноги. В прыжке высоту ведёт само тело: ступни держатся от него, а не от земли.
	for _, side in { "Left", "Right" } do
		local key = if side == "Left" then "l" else "r"
		local x, z, y = n[key .. "x"], n[key .. "z"], n[key .. "y"]
		local turn, toe = n[key .. "t"], n[key .. "p"]
		if run > 0.01 then
			local rz, ry, rp = stride(state.stride + (if side == "Left" then 0 else 0.5))
			z, y, toe = z + (rz - z) * run, y + (ry - y) * run, toe + (rp - toe) * run
			turn *= 1 - run
		end
		local forward = (CFrame.Angles(0, state.yaw + turn, 0) * -Vector3.zAxis) :: Vector3
		BodyRig.leg(
			rig,
			out,
			character,
			side,
			hips,
			body * Vector3.new(x * size, ground + math.max(0, y) * size, z * size),
			CFrame.Angles(0, state.yaw + turn, 0) * CFrame.Angles(toe, 0, 0),
			forward + body:VectorToWorldSpace(Vector3.new(x * 0.4, 0.25, 0))
		)
	end

	-- Рыба: висит → на правой ладони → в двух руках у груди.
	local middle = (
		(chest * rig.RightShoulder.c0).Position + (chest * rig.LeftShoulder.c0).Position
	) / 2
	local frame = CFrame.new(middle) * chest.Rotation
	local touch: { Right: Vector3, Left: Vector3 } = {
		Right = frame * (n.R * reach),
		Left = frame * (n.L * reach),
	}
	local carried: CFrame? = nil
	local fish = state.fish
	if fish then
		local hold = fish.hold
		local k = fish.both * fish.both * (3 - 2 * fish.both)
		local lift = CFrame.new(0, fish.bob, 0)
		local inBoth = chest * lift * hold.at
		-- Над головой рыба лежит серединой брюха на ладони и повёрнута так же, как будет в руках.
		local upright = CFrame.Angles(0, state.yaw, 0) * hold.at.Rotation
		local onOne = CFrame.new(touch.Right) * upright * CFrame.new(-hold.belly.middle)
		local float = home:ToObjectSpace(fish.float)
		local held = onOne:Lerp(inBoth, k)
		local g = fish.grab * fish.grab * (3 - 2 * fish.grab)
		local at = float:Lerp(held, g)
		carried = at
		-- Ладонь встречает рыбу раньше, чем та сдвинется, поэтому рука не промахивается.
		local meet = math.clamp(fish.grab * 3, 0, 1)
		touch.Right = touch.Right:Lerp(at * hold.belly.middle:Lerp(hold.belly.right, k), meet)
		touch.Left = touch.Left:Lerp(at * hold.belly.left, k)
	end
	for _, side in { "Right", "Left" } do
		local s = if side == "Right" then 1 else -1
		local short = string.sub(side, 1, 1)
		local spot = if s > 0 then touch.Right else touch.Left
		local fingers, face = n[short .. "f"], n[short .. "n"]
		local pole: Vector3 = Vector3.new(0.75 * s, -1, 0.45)
		if run > 0.01 then
			-- Руки на бегу ходят навстречу ногам, локти согнуты.
			local swing = math.sin(state.stride * math.pi * 2 + (if s > 0 then 0 else math.pi))
			local pump = frame
				* (
					Vector3.new(0.95 * s, -1.15 + 0.35 * math.abs(swing), -0.35 - 0.95 * swing)
					* reach
				)
			spot = spot:Lerp(pump, run)
		end
		if fish then
			local w = if s > 0 then math.clamp(fish.grab * 3, 0, 1) else fish.both
			local cf, cn, cp = BodyRig.cup(side, fish.hold.over)
			fingers = fingers:Lerp(cf, w)
			face = face:Lerp(cn, w)
			pole = pole:Lerp(cp, w)
		end
		BodyRig.palm(
			rig,
			out,
			side,
			if s > 0 then right else left,
			chest,
			spot + Vector3.new(shiver * 2 * s, shiver * 3, 0),
			chest:VectorToWorldSpace(fingers),
			chest:VectorToWorldSpace(face),
			chest:VectorToWorldSpace(pole)
		)
	end
	return out, carried
end

-- Лицо: мышцы плавно идут к нужному выражению, глаза дотягивают взгляд, веки моргают.
function HatchPose.emote(character: Model, state: State, dt: number)
	local head = character:FindFirstChild("Head")
	local controls: any = if head then head:FindFirstChildOfClass("FaceControls") else nil
	if not controls then
		return
	end
	local goal: { [string]: number } = table.clone(FACES[state.mood] or FACES.calm)
	local beat = state.clock % 2.7
	if beat < 0.11 and state.mood ~= "fright" then
		goal.EyeClosed = 1
	end
	for key in goal do
		state.face[key] = state.face[key] or 0
	end
	for key, now in state.face do
		local quick = if key == "EyeClosed" then 40 else 16
		local value = now + ((goal[key] or 0) - now) * (1 - math.exp(-quick * dt))
		state.face[key] = value
		-- Мимика не должна ронять сцену: имя мышцы, которого у лица нет, просто пропускаем.
		pcall(function()
			if SINGLE[key] then
				controls[key] = value
			else
				controls["Left" .. key] = value
				controls["Right" .. key] = value
			end
		end)
	end
	local look = math.clamp(state.gazeVX * 0.12, -0.6, 0.6)
	controls.EyesLookLeft, controls.EyesLookRight = math.max(0, look), math.max(0, -look)
end

-- Убрать выражение с лица.
function HatchPose.calm(character: Model, state: State)
	state.mood = "calm"
	HatchPose.emote(character, state, 10)
end

return HatchPose
