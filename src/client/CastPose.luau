--!strict
-- Рыбак в катсцене заброса (Controllers/Cast) двигается всем телом: ждёт с удочкой, замахивается с
-- шагом, хлещет вперёд, упирается ногами и вываживает, крутит катушку, ловит яйцо над головой.
-- Анимаций-ассетов нет: каждая стойка — набор чисел (таз, спина, ступни, хват, удочка), между
-- стойками числа перетекают, а суставы находит client/BodyRig. Подходит любому R15.
-- Всё считается в системе корня (HumanoidRootPart): −Z — к воде, +X — вправо.
-- Числа двигает step (зовёт Controllers/Cast), суставы ставит Controllers/Poses.

local BodyRig = require(script.Parent.BodyRig)

local CastPose = {}

type Shape = { [string]: number }
export type State = {
	act: string,
	since: number, -- секунд в этой стойке
	clock: number,
	now: Shape,
	pull: number, -- 0 — держит, 1 — рывок на себя
	jolt: number, -- сила последнего рывка
	tugged: number, -- сколько секунд назад дёрнул
	crank: number, -- угол ручки катушки
	impact: number, -- поймал яйцо: присел под весом
	blow: number, -- удар, который ещё не дошёл до ног: приседает не за один кадр
	calm: number, -- насколько заметно переминается с ноги на ногу
	aim: Vector3?, -- куда на самом деле смотрит удочка; nil — как в стойке
}

-- hip* — таз (y — присел, z — к воде меньше нуля), chest* и neck* — наклоны (+ назад и влево),
-- l*, r* — ступни (x, z, поворот, высота, носок), g* — хват от плеч, a* — куда смотрит удочка,
-- fore — где на ней левая рука, reel — левая крутит катушку, up — руки над головой,
-- solo — удочку держит одна правая, левая отведена для равновесия.
-- free — левая занята своим делом: h* — где ладонь от плеч, f* — куда пальцы, p* — куда она смотрит.
-- Пока free = 0, эти числа ждут у кармана штанов.
local REST: Shape = {
	speed = 6,
	hipX = 0,
	hipY = 0.1,
	hipZ = 0,
	hipP = 0,
	hipT = -0.25,
	chestP = -0.03,
	chestT = -0.1,
	chestR = 0,
	neckP = 0,
	neckT = 0,
	lx = -0.42,
	lz = -0.3,
	lt = 0.2,
	ly = 0,
	lp = 0,
	rx = 0.46,
	rz = 0.3,
	rt = -0.45,
	ry = 0,
	rp = 0,
	gx = 0.3,
	gy = -1.02,
	gz = -0.82,
	ax = 0.34,
	ay = 0.84,
	az = -0.42,
	fore = 0.5,
	reel = 0,
	up = 0,
	solo = 0,
	free = 0,
	hx = -0.66,
	hy = -1.8,
	hz = -0.34,
	fx = 0.22,
	fy = -1,
	fz = -0.1,
	px = 1,
	py = 0,
	pz = 0.15,
}

local function shape(change: Shape): Shape
	local out = table.clone(REST)
	for key, value in change do
		out[key] = value
	end
	return table.freeze(out)
end

local SHAPES: { [string]: Shape } = {
	-- Ждёт тапа: удочка перед собой, вес с ноги на ногу.
	hold = shape({}),
	-- Кубики удачи: удочка уже за плечом, смотрит на них снизу вверх.
	charge = shape({
		speed = 8,
		hipY = 0.2,
		hipZ = 0.22,
		hipP = 0.08,
		hipT = -0.55,
		chestP = 0.14,
		chestT = -0.2,
		neckP = 0.28,
		neckT = 0.35,
		lz = -0.62,
		lt = 0.05,
		lp = 0.18,
		rx = 0.5,
		rz = 0.5,
		rt = -0.9,
		gx = 0.52,
		gy = -0.52,
		gz = -0.62,
		ax = 0.36,
		ay = 0.86,
		az = 0.36,
		fore = 0.42,
	}),
	-- Тянется к рукояти удочки в держателе за спиной, у правого бедра (client/BackGear).
	reach = shape({
		speed = 17,
		hipY = 0.16,
		hipT = -0.5,
		chestP = -0.08,
		chestT = -0.35,
		chestR = -0.1,
		neckP = 0.05,
		neckT = 0.4,
		lx = -0.5,
		lz = -0.4,
		rx = 0.52,
		gx = 0.95,
		gy = -1.6,
		gz = 0.42,
		ax = -0.3,
		ay = 0.93,
		az = 0.2,
		solo = 0.85,
	}),
	-- До тапа (client/PocketDice). Удочка в правой руке у бедра, левая свободна.
	bear = shape({
		speed = 15,
		hipT = -0.12,
		chestT = 0,
		neckP = 0.02,
		neckT = 0.1,
		lx = -0.5,
		lz = -0.18,
		rz = 0.16,
		gx = 1.3,
		gy = -0.9,
		gz = -0.92,
		ax = 0.36,
		ay = 0.85,
		az = -0.38,
		solo = 1,
	}),
	-- Левая в кармане штанов: наклонился к ней и смотрит вниз.
	dig = shape({
		speed = 20,
		hipY = 0.24,
		hipX = 0.1,
		hipT = -0.12,
		chestP = -0.16,
		chestT = 0.05,
		chestR = 0.24,
		neckP = -0.42,
		neckT = 1.1,
		lx = -0.5,
		lz = -0.18,
		rz = 0.16,
		gx = 1.3,
		gy = -0.98,
		gz = -0.86,
		ax = 0.4,
		ay = 0.84,
		az = -0.34,
		solo = 1,
		free = 1,
	}),
	-- Вынул кубики: раскрытая ладонь перед собой.
	show = shape({
		speed = 17,
		hipY = 0.2,
		hipT = -0.05,
		chestP = -0.08,
		chestT = 0.02,
		chestR = 0.05,
		neckP = -0.24,
		neckT = 0.55,
		lx = -0.5,
		lz = -0.24,
		rz = 0.16,
		gx = 1.3,
		gy = -0.92,
		gz = -0.92,
		ax = 0.36,
		ay = 0.85,
		az = -0.38,
		solo = 1,
		free = 1,
		hx = -1.2,
		hy = -0.7,
		hz = -1.1,
		fx = -0.12,
		fy = 0.05,
		fz = -1,
		px = 0.1,
		py = 1,
		pz = 0,
	}),
	-- Начал подбрасывать: в этот миг время почти останавливается.
	lift = shape({
		speed = 20,
		hipY = 0.3,
		hipT = -0.05,
		chestP = -0.02,
		chestT = 0.02,
		chestR = 0.05,
		neckP = -0.1,
		neckT = 0.5,
		lx = -0.5,
		lz = -0.24,
		rz = 0.16,
		gx = 1.3,
		gy = -0.92,
		gz = -0.92,
		ax = 0.36,
		ay = 0.85,
		az = -0.38,
		solo = 1,
		free = 1,
		hx = -1.25,
		hy = -0.5,
		hz = -1.1,
		fx = -0.12,
		fy = 0.05,
		fz = -1,
		px = 0.1,
		py = 1,
		pz = 0,
	}),
	-- Присел перед броском: кубики в ладони внизу, весь пружиной.
	dip = shape({
		speed = 24,
		hipY = 0.68,
		hipP = -0.08,
		hipT = -0.05,
		chestP = -0.3,
		chestT = 0.05,
		chestR = 0.14,
		neckP = -0.05,
		neckT = 0.5,
		lx = -0.5,
		lz = -0.24,
		rz = 0.2,
		gx = 1.32,
		ax = 0.44,
		ay = 0.8,
		solo = 1,
		free = 1,
		gy = -0.95,
		gz = -0.85,
		az = -0.4,
		hx = -1.05,
		hy = -1.25,
		hz = -1.1,
		fx = -0.1,
		fy = -0.1,
		fz = -1,
		px = 0.1,
		py = 1,
		pz = 0,
	}),
	-- Мах: выпрямился, ладонь с кубиками летит вверх подносом.
	heave = shape({
		speed = 30,
		hipY = -0.12,
		hipP = 0.05,
		hipT = -0.05,
		chestP = 0.12,
		chestT = -0.05,
		chestR = -0.08,
		neckP = 0.3,
		neckT = 0.3,
		ly = 0.1,
		lp = -0.4,
		ry = 0.1,
		rp = -0.4,
		lx = -0.5,
		lz = -0.24,
		rz = 0.2,
		gx = 1.36,
		ax = 0.46,
		ay = 0.82,
		solo = 1,
		free = 1,
		gy = -0.95,
		gz = -0.72,
		az = -0.32,
		hx = -1.5,
		hy = 0.75,
		hz = -0.95,
		fx = 0,
		fy = 0.3,
		fz = -1,
		px = 0,
		py = 1,
		pz = 0.3,
	}),
	-- Отпустил: подпрыгнул, рука вытянута вслед кубикам, пальцы раскрыты, голова вверх.
	fling = shape({
		speed = 20,
		hipY = -0.48,
		hipP = 0.06,
		hipT = -0.1,
		chestP = 0.24,
		chestT = -0.1,
		chestR = -0.14,
		neckP = 0.5,
		neckT = 0.15,
		ly = 0.42,
		lp = -0.6,
		ry = 0.34,
		rp = -0.7,
		lx = -0.5,
		lz = -0.24,
		rz = 0.2,
		gx = 1.48,
		ax = 0.6,
		ay = 0.78,
		solo = 1,
		free = 1,
		gy = -0.85,
		gz = -0.5,
		az = -0.2,
		hx = -1.6,
		hy = 1.35,
		hz = -0.55,
		fx = -0.1,
		fy = 1,
		fz = -0.35,
		px = 0,
		py = 0.35,
		pz = 1,
	}),
	-- Замах: передняя нога в воздухе, весь вес сзади, удочка далеко за спиной.
	wind = shape({
		speed = 7,
		hipY = 0.32,
		hipZ = 0.5,
		hipP = 0.2,
		hipT = -0.85,
		chestP = 0.42,
		chestT = -0.3,
		chestR = -0.1,
		neckP = 0.1,
		neckT = 0.8,
		lx = -0.36,
		lz = -0.55,
		lt = -0.1,
		ly = 0.62,
		lp = 0.35,
		rx = 0.52,
		rz = 0.72,
		rt = -1.1,
		gx = 0.42,
		gy = 0.4,
		gz = -0.2,
		ax = 0.24,
		ay = 0.3,
		az = 0.92,
		fore = 0.55,
	}),
	-- Хлёсткий бросок: шаг вперёд, тело складывается, удочка летит за крючком.
	throw = shape({
		speed = 24,
		hipY = 0.42,
		hipZ = -0.5,
		hipP = -0.22,
		hipT = 0.3,
		chestP = -0.52,
		chestT = 0.25,
		neckP = 0.05,
		neckT = 0,
		lx = -0.4,
		lz = -1.3,
		lt = 0,
		rx = 0.42,
		rz = 0.78,
		rt = -0.3,
		ry = 0.16,
		rp = -0.75,
		gx = 0.06,
		gy = -0.18,
		gz = -1.5,
		ax = 0,
		ay = 0.16,
		az = -1,
		fore = 0.7,
	}),
	-- Смотрит вслед крючку: выпрямился, удочка впереди.
	watch = shape({
		speed = 5,
		hipY = 0.2,
		hipZ = -0.18,
		hipT = -0.05,
		chestP = -0.12,
		neckP = 0.12,
		lz = -0.95,
		lt = 0,
		rz = 0.45,
		gx = 0.1,
		gy = -0.5,
		gz = -1.35,
		ax = 0,
		ay = 0.55,
		az = -0.85,
	}),
	-- Вываживает: ноги врозь упёрлись в край, таз назад, катушка крутится.
	haul = shape({
		speed = 9,
		hipY = 0.5,
		hipZ = 0.3,
		hipP = 0.1,
		hipT = -0.3,
		chestP = 0.12,
		chestT = -0.12,
		neckP = 0.02,
		neckT = 0.1,
		lx = -0.58,
		lz = -0.62,
		lt = 0.05,
		lp = 0.12,
		rx = 0.58,
		rz = 0.42,
		rt = -0.75,
		gx = 0.16,
		gy = -0.78,
		gz = -1.12,
		ax = 0,
		ay = 0.78,
		az = -0.62,
		fore = 0.95,
		reel = 1,
	}),
	-- Улов в руках над головой.
	carry = shape({
		speed = 13,
		hipY = 0.12,
		hipT = 0,
		chestP = 0.08,
		chestT = 0,
		neckP = 0.3,
		lx = -0.5,
		lz = -0.12,
		lt = 0.25,
		rx = 0.5,
		rz = 0.1,
		rt = -0.25,
		up = 1,
	}),
}

function CastPose.new(): State
	return {
		act = "hold",
		since = 0,
		clock = 0,
		now = table.clone(SHAPES.hold),
		pull = 0,
		jolt = 0,
		tugged = 100,
		crank = 0,
		impact = 0,
		blow = 0,
		calm = 1,
		aim = nil,
	}
end

function CastPose.set(state: State, act: string)
	if state.act ~= act and SHAPES[act] then
		state.act = act
		state.since = 0
		if act == "carry" then
			state.impact = 0
		end
	end
end

-- Рывок удочкой на себя; power 0…1.
function CastPose.tug(state: State, power: number)
	state.tugged = 0
	state.jolt = 0.55 + 0.45 * math.clamp(power, 0, 1)
end

-- Яйцо упало в руки.
function CastPose.catch(state: State)
	state.impact = 1
end

-- Поймал что-то полегче: присел меньше.
function CastPose.thud(state: State, power: number)
	state.blow = power
end

-- Куда смотрит удочка в этой стойке, в системе корня.
function CastPose.rod(state: State): Vector3
	local n = state.now
	local lift = 0.42 * state.pull
	return Vector3.new(n.ax, n.ay + lift, n.az + lift * 0.5).Unit
end

function CastPose.step(state: State, dt: number)
	dt = math.min(dt, 0.1)
	state.since += dt
	state.clock += dt
	state.tugged += dt
	local goal = SHAPES[state.act]
	local k = 1 - math.exp(-goal.speed * dt)
	for key, value in goal do
		state.now[key] += (value - state.now[key]) * k
	end
	local hit = state.blow * (1 - math.exp(-34 * dt))
	state.blow -= hit
	state.impact = state.impact * math.exp(-3.4 * dt) + hit
	local still = if state.act == "hold" or state.act == "charge" then 1 else 0.35
	state.calm += (still - state.calm) * (1 - math.exp(-5 * dt))
	-- Рывок: резко на себя, потом плавно отпускает — и тут же подматывает катушкой.
	local want = 0
	if state.act == "haul" then
		local t = state.tugged
		want = 0.12 + state.jolt * (if t < 0.14 then t / 0.14 else math.exp(-(t - 0.14) * 3.4))
	end
	state.pull += (want - state.pull) * (1 - math.exp(-22 * dt))
	state.crank += dt * 15 * math.clamp(1 - state.pull * 1.4, 0, 1)
end

-- Transform каждого сустава. ground — высота земли в системе корня.
function CastPose.solve(character: Model, state: State, ground: number): BodyRig.Pose?
	local rig = BodyRig.of(character)
	local right = character:FindFirstChild("RightHand")
	local left = character:FindFirstChild("LeftHand")
	if not (rig and right and right:IsA("BasePart") and left and left:IsA("BasePart")) then
		return nil
	end
	local out: BodyRig.Pose = {}
	local n, t, pull = state.now, state.clock, state.pull
	-- Размер персонажа: числа стоек заданы для ноги обычного R15.
	local thigh = rig.RightKnee.c0.Position - rig.RightHip.c1.Position
	local shin = rig.RightAnkle.c0.Position - rig.RightKnee.c1.Position
	local size = (thigh.Magnitude + shin.Magnitude) / 1.53
	local breathe = math.sin(t * 2.1) * 0.025
	local rock = math.sin(t * 1.15) * 0.09 * state.calm
	local strain = math.sin(t * 44) * 0.022 * pull
	local sag = 0.55 * state.impact

	local root = rig.Root
	local hips = CFrame.new(
		root.c0.Position
			+ Vector3.new(
					n.hipX + rock,
					-(n.hipY + 0.3 * pull + breathe + sag),
					n.hipZ + 0.15 * pull
				)
				* size
	) * CFrame.Angles(n.hipP + 0.16 * pull, 0, 0) * CFrame.Angles(0, n.hipT, 0) * root.c1:Inverse()
	out[root.inst] = root.c0:Inverse() * hips * root.c1

	local chest = BodyRig.set(
		rig,
		out,
		"Waist",
		hips,
		CFrame.Angles(n.chestP + 0.52 * pull + strain - 0.1 * state.impact, 0, 0)
			* CFrame.Angles(0, n.hipT + n.chestT, 0)
			* CFrame.Angles(0, 0, n.chestR - rock * 0.5)
	)
	BodyRig.set(
		rig,
		out,
		"Neck",
		chest,
		CFrame.Angles(n.neckP + 0.18 * pull + breathe, 0, 0)
			* CFrame.Angles(0, (n.hipT + n.chestT) * 0.35 + n.neckT * 0.4, 0)
			* CFrame.Angles(0, 0, strain * 2 + rock * 0.4)
	)

	-- Ноги: ступни стоят на земле, на сильном рывке передняя упирается носком вверх.
	for _, side in { "Left", "Right" } do
		local key = if side == "Left" then "l" else "r"
		local x, turn = n[key .. "x"], n[key .. "t"]
		local toe = n[key .. "p"] + (if side == "Left" then 0.3 * pull else 0)
		local forward = (CFrame.Angles(0, turn, 0) * -Vector3.zAxis) :: Vector3
		BodyRig.leg(
			rig,
			out,
			character,
			side,
			hips,
			Vector3.new(x * size, ground + n[key .. "y"] * size, n[key .. "z"] * size),
			CFrame.Angles(0, turn, 0) * CFrame.Angles(toe, 0, 0),
			forward + Vector3.new(x * 0.35, 0.25, 0)
		)
	end

	-- Руки: правая у катушки, левая на удочке, на ручке катушки или обе над головой.
	local shoulders = (
		(chest * rig.RightShoulder.c0).Position + (chest * rig.LeftShoulder.c0).Position
	) / 2
	local aim = state.aim or CastPose.rod(state)
	local grip = shoulders
		+ Vector3.new(n.gx, n.gy + 0.1 * pull, n.gz + 0.34 * pull) * size
		+ Vector3.new(strain, 0, 0)
	local turned = CFrame.lookAlong(Vector3.zero, aim)
	-- Катушка висит под рукоятью чуть впереди кулака; ладонь ходит по кругу.
	local reel = math.clamp(n.reel - pull * 1.3, 0, 1)
	local round = Vector3.new(
		-0.3,
		-0.46 + 0.26 * math.cos(state.crank),
		-0.32 + 0.26 * math.sin(state.crank)
	)
	local other = (grip + aim * n.fore * size):Lerp(grip + turned * round, reel)
	local high = shoulders + Vector3.new(0, 1.9 - 0.5 * state.impact, -0.12) * size
	local wide = Vector3.new(0.52 * size, 0, 0)
	-- Свободная левая: в стороне и чуть впереди, ладонью вниз.
	local spare = shoulders + Vector3.new(-1.75, -0.95, -0.45) * size
	-- Отводит её дугой перед собой: по прямой ладонь прошла бы сквозь плечо и вывернула руку.
	local bow = 4 * n.solo * (1 - n.solo)
	other = other:Lerp(spare, n.solo) + Vector3.new(-0.2, -0.45, -1.1) * bow * size
	local line = aim:Lerp(Vector3.yAxis, n.up)
	line = if line.Magnitude > 0.05 then line.Unit else Vector3.yAxis
	BodyRig.arm(
		rig,
		out,
		"Right",
		right,
		chest,
		grip:Lerp(high + wide, n.up),
		line,
		Vector3.new(0.6, -1, 0.4)
	)
	if n.solo > 0.01 then
		-- Одной рукой: кулак продолжает предплечье, локоть у бока.
		local one: BodyRig.Pose = {}
		BodyRig.grip(rig, one, "Right", right, chest, grip, aim, Vector3.new(0.45, -1, 0.75))
		for joint, goal in one do
			out[joint] = out[joint]:Lerp(goal, math.min(n.solo, 1))
		end
	end
	BodyRig.arm(
		rig,
		out,
		"Left",
		left,
		chest,
		other:Lerp(high - wide, n.up),
		line:Lerp(Vector3.new(-0.6, -0.6, -0.5), n.solo).Unit,
		Vector3.new(-0.55, -1, 0.2)
	)
	if n.free > 0.01 then
		local open: BodyRig.Pose = {}
		BodyRig.offer(
			rig,
			open,
			"Left",
			left,
			chest,
			shoulders + Vector3.new(n.hx, n.hy, n.hz) * size,
			Vector3.new(n.fx, n.fy, n.fz),
			Vector3.new(n.px, n.py, n.pz),
			Vector3.new(-0.5, -1, 0.7)
		)
		for joint, goal in open do
			out[joint] = out[joint]:Lerp(goal, math.min(n.free, 1))
		end
	end
	return out
end

return CastPose
