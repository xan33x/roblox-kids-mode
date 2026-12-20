--!strict
-- Скелет плюша: хранение позы, постановка ног, опора на землю и перенос позы на кости модели.
-- Поза — плоский массив чисел: 6 на кость (три угла в градусах и сдвиг x, y, z).
-- Оси — оси модели: мишка смотрит в -Z, его левая сторона — -X, вверх — Y.
--
-- Туловище, голова, хвост, ушки: rx > 0 — запрокинуться назад, ry > 0 — повернуться влево,
-- rz > 0 — наклониться влево.
-- У лапок углы одинаковы для левой и правой, зеркалит их сам скелет (сдвиг x > 0 — наружу):
--   Shoulder: поднять плечо, вынести вперёд
--   Arm:      мах вперёд, разворот (0 — ладонь к бедру, 90 — вперёд), отвести (0 — вниз, 90 — вбок)
--   Fore:     согнуть локоть, повернуть ладонь
--   Hand:     согнуть к ладони, повернуть, наклонить вперёд
--   Leg:      мах вперёд, носок наружу, отвести вбок
--   Shin:     согнуть колено
--   Foot:     носок вверх, носок наружу, наклон вбок
-- Размеры совпадают с art/plush/mishka/build.py. Плюш другого сложения переносит ту же позу на
-- свои кости сам (Hinkal.luau).

export type Pose = { number }

export type Bones = {
	bones: { Bone },
	rest: { CFrame },
	restInverse: { CFrame },
}

local Rig = {}

-- Родители идут раньше детей.
local NAMES = { "Root", "Body", "Chest", "Head", "Hair", "Tail", "EarL", "EarR", "LidL", "LidR" }
local LIMBS = { "Shoulder", "Arm", "Fore", "Hand", "Leg", "Shin", "Foot" }
local KIND: { string } = table.create(#NAMES, "Core")
local SIDE: { number } = table.create(#NAMES, 0) -- правая сторона 1, левая -1
for _, limb in LIMBS do
	for _, side in { "L", "R" } do
		table.insert(NAMES, limb .. side)
		table.insert(KIND, limb)
		table.insert(SIDE, if side == "R" then 1 else -1)
	end
end

local BONES = #NAMES
-- Дополнительные каналы позы: у мишки таких костей нет, их читает Hinkal.
--   Trick: сальто назад, вращение вокруг своей оси, завалиться набок
--   Sword: угол клинка в плоскости вращения, крен и наклон плоскости,
--          сдвиг x — 0 катана за спиной, 1 — в лапке, y — подброшена над лапкой
for _, name in { "Trick", "Sword" } do
	table.insert(NAMES, name)
end

local INDEX: { [string]: number } = {}
for i, name in NAMES do
	INDEX[name] = (i - 1) * 6
end
Rig.NAMES = NAMES
Rig.INDEX = INDEX

local SIZE = #NAMES * 6
Rig.SIZE = SIZE

-- Сдвиг, который выводит спрятанное веко на глаз.
local LID_CLOSE: { [string]: Vector3 } = {
	L = Vector3.new(-0.0232, -0.0644, -0.1281),
	R = Vector3.new(0.0245, -0.0651, -0.1276),
}

local FORWARD = Vector3.new(0, 0, -1)
local BODY = Vector3.new(0, 1.05, 0.02)
local BELLY = CFrame.new(0, 0.13, -0.02)
local BELLY_SIZE = Vector3.new(0.68, 0.55, 0.6)
local ARM = math.rad(68) -- на сколько руки разведены в модели
local THIGH, SHIN, ANKLE = 0.39, 0.39, 0.2
local REACH = (THIGH + SHIN) * 0.995
local SOFT = REACH * 0.9

export type Limb = {
	m: number,
	hip: Vector3, -- от таза
	ankle: Vector3, -- щиколотка стоящего мишки
	sole: { Vector3 }, -- точки ступни от щиколотки
	along: Vector3, -- куда направлена рука в модели
	hinge: Vector3, -- ось локтя
	bend: Vector3, -- ось кисти
	arm: number, -- на сколько рука разведена в модели, радианы
}

local function limb(m: number, arm: number): Limb
	local toes = Vector3.new(0.16 * m, 0, -1).Unit
	local across = Vector3.new(-toes.Z, 0, toes.X) * 0.17
	local middle = toes * 0.15
	local floor = Vector3.new(0, -ANKLE, 0)
	local along = Vector3.new(m * math.sin(arm), -math.cos(arm), 0)
	local palm = Vector3.new(-m * math.cos(arm), -math.sin(arm), 0)
	local hip = Vector3.new(0.35 * m, 0.98, 0.02)
	return {
		m = m,
		hip = hip - BODY,
		ankle = Vector3.new(0.35 * m, ANKLE, 0.02),
		sole = {
			middle + floor + toes * 0.23,
			middle + floor - toes * 0.23,
			middle + floor + across,
			middle + floor - across,
			middle + floor * 0.7 + toes * 0.33,
			middle + floor * 0.7 - toes * 0.33,
			middle + floor * 0.1 + toes * 0.39,
			middle + floor * 0.1 - toes * 0.39,
		},
		along = along,
		hinge = along:Cross(FORWARD),
		bend = along:Cross(palm),
		arm = arm,
	}
end
Rig.limb = limb

local LEFT, RIGHT = limb(-1, ARM), limb(1, ARM)

function Rig.newPose(): Pose
	return table.create(SIZE, 0)
end

function Rig.clear(pose: Pose)
	for i = 1, SIZE do
		pose[i] = 0
	end
end

function Rig.copy(from: Pose, to: Pose)
	table.move(from, 1, SIZE, 1, to)
end

-- Добавить к кости углы и сдвиг.
function Rig.add(
	pose: Pose,
	bone: string,
	a: number,
	b: number,
	c: number,
	x: number?,
	y: number?,
	z: number?
)
	local at = INDEX[bone]
	pose[at + 1] += a
	pose[at + 2] += b
	pose[at + 3] += c
	pose[at + 4] += x or 0
	pose[at + 5] += y or 0
	pose[at + 6] += z or 0
end

-- То же для обеих лапок сразу.
function Rig.both(
	pose: Pose,
	name: string,
	a: number,
	b: number,
	c: number,
	x: number?,
	y: number?,
	z: number?
)
	Rig.add(pose, name .. "L", a, b, c, x, y, z)
	Rig.add(pose, name .. "R", a, b, c, x, y, z)
end

-- Приблизить кость к заданному положению: вес 0 — оставить, 1 — заменить.
function Rig.put(pose: Pose, bone: string, weight: number, a: number, b: number, c: number)
	local at = INDEX[bone]
	pose[at + 1] += (a - pose[at + 1]) * weight
	pose[at + 2] += (b - pose[at + 2]) * weight
	pose[at + 3] += (c - pose[at + 3]) * weight
end

-- Прибавить целую позу с весом. Сумма весов 1 даёт плавный переход между позами.
function Rig.mix(pose: Pose, other: Pose, weight: number)
	if weight == 0 then
		return
	end
	for i = 1, SIZE do
		pose[i] += other[i] * weight
	end
end

function Rig.lerp(from: Pose, to: Pose, weight: number, out: Pose)
	for i = 1, SIZE do
		out[i] = from[i] + (to[i] - from[i]) * weight
	end
end

-- Насколько закрыто веко: 0 — открыто, 1 — закрыто.
function Rig.lidClosed(pose: Pose, side: string): number
	return pose[INDEX["Lid" .. side] + 6] / LID_CLOSE[side].Z
end

function Rig.closeLid(pose: Pose, side: string, amount: number)
	local shift = if side == "L" then LID_CLOSE.L else LID_CLOSE.R
	Rig.add(pose, "Lid" .. side, 0, 0, 0, shift.X * amount, shift.Y * amount, shift.Z * amount)
end

local rad, deg = math.rad, math.deg
local angles = CFrame.Angles

local function coreDelta(pose: Pose, at: number): CFrame
	return CFrame.new(pose[at + 4], pose[at + 5], pose[at + 6])
		* CFrame.fromEulerAnglesYXZ(rad(pose[at + 1]), rad(pose[at + 2]), rad(pose[at + 3]))
end

Rig.coreDelta = coreDelta

local function limbDelta(pose: Pose, at: number, kind: string, side: Limb): CFrame
	local m = side.m
	local a, b, c = rad(pose[at + 1]), rad(pose[at + 2]), rad(pose[at + 3])
	local turn: CFrame
	if kind == "Leg" or kind == "Foot" then
		turn = angles(a, -m * b, m * c)
	elseif kind == "Shin" then
		turn = angles(-a, 0, 0)
	elseif kind == "Shoulder" then
		turn = angles(0, m * b, 0) * angles(0, 0, m * a)
	elseif kind == "Arm" then
		turn = angles(a, 0, 0)
			* angles(0, 0, m * (c - side.arm))
			* CFrame.fromAxisAngle(side.along, m * b)
	elseif kind == "Fore" then
		turn = CFrame.fromAxisAngle(side.hinge, a) * CFrame.fromAxisAngle(side.along, m * b)
	else
		turn = CFrame.fromAxisAngle(side.along, m * b)
			* CFrame.fromAxisAngle(side.bend, a)
			* CFrame.fromAxisAngle(side.hinge, c)
	end
	return CFrame.new(m * pose[at + 4], pose[at + 5], pose[at + 6]) * turn
end

Rig.limbDelta = limbDelta

local function pelvis(pose: Pose): CFrame
	return CFrame.new(BODY) * coreDelta(pose, INDEX.Body)
end

local ORIGIN_SHIN = CFrame.new(0, -THIGH, 0)
local ORIGIN_FOOT = CFrame.new(0, -SHIN, 0)

-- Поставить ступню в точку: out — наружу, up — выше земли, forward — вперёд от места,
-- где она стоит в покое; pitch — носок вверх. Бедро и колено подбираются сами.
function Rig.step(
	pose: Pose,
	side: string,
	out: number,
	up: number,
	forward: number,
	pitch: number,
	toesOut: number
)
	local l = if side == "L" then LEFT else RIGHT
	local body = pelvis(pose)
	local target = l.ankle + Vector3.new(out * l.m, up, -forward)
	local v = body:PointToObjectSpace(target) - l.hip
	-- Колено никогда не распрямляется до щелчка: у самого предела нога тянется всё медленнее.
	local distance = math.max(v.Magnitude, 0.12)
	if distance > SOFT then
		distance = SOFT + (REACH - SOFT) * (1 - math.exp(-(distance - SOFT) / (REACH - SOFT)))
	end
	local spread = math.asin(math.clamp(l.m * v.X / v.Magnitude, -0.9, 0.9))
	local knee = math.pi
		- math.acos(math.clamp((THIGH ^ 2 + SHIN ^ 2 - distance ^ 2) / (2 * THIGH * SHIN), -1, 1))
	local extra =
		math.acos(math.clamp((THIGH ^ 2 + distance ^ 2 - SHIN ^ 2) / (2 * THIGH * distance), -1, 1))
	local swing = math.atan2(-v.Z, -v.Y) + extra
	Rig.put(pose, "Leg" .. side, 1, deg(swing), 0, deg(spread))
	Rig.put(pose, "Shin" .. side, 1, deg(knee), 0, 0)
	-- Ступня держит свой угол к земле, что бы ни делали таз и колено.
	local above = body.Rotation * angles(swing, 0, l.m * spread) * angles(-knee, 0, 0)
	local foot = above:Inverse() * angles(0, -l.m * rad(toesOut), 0) * angles(rad(pitch), 0, 0)
	local x, y, z = foot:ToEulerAnglesXYZ()
	Rig.put(pose, "Foot" .. side, 1, deg(x), -l.m * deg(y), l.m * deg(z))
end

local UPPER, LOWER = 0.4, 0.45 -- плечо до локтя, локоть до ладони

-- Дотянуться ладонью до точки на груди или пузике: out — в сторону лапки от середины,
-- up — высота, forward — вперёд. Точка — в размерах стоящей модели, она едет вместе с грудью.
function Rig.reach(
	pose: Pose,
	side: string,
	weight: number,
	out: number,
	up: number,
	forward: number
)
	if weight == 0 then
		return
	end
	local m = if side == "L" then -1 else 1
	local v = Vector3.new(out * m, up, -forward) - Vector3.new(0.47 * m, 1.8, 0.04)
	local distance = math.clamp(v.Magnitude, 0.2, (UPPER + LOWER) * 0.995)
	local toward = v.Unit
	local pole = Vector3.new(0.7 * m, -1, 0.1) -- локоть смотрит вниз и наружу
	pole = (pole - toward * pole:Dot(toward)).Unit
	local corner = math.acos((UPPER ^ 2 + distance ^ 2 - LOWER ^ 2) / (2 * UPPER * distance))
	local elbow = math.pi - math.acos((UPPER ^ 2 + LOWER ^ 2 - distance ^ 2) / (2 * UPPER * LOWER))
	local upper = toward * math.cos(corner) + pole * math.sin(corner)
	local swing = math.atan2(-upper.Z, -upper.Y)
	local spread = math.asin(math.clamp(m * upper.X, -1, 1))
	-- Разворот плеча, при котором локоть сгибается в сторону точки.
	local bend = (toward - upper * toward:Dot(upper)).Unit
	local front = Vector3.new(0, math.sin(swing), -math.cos(swing))
	local twist = math.atan2(bend:Dot(upper:Cross(front)), bend:Dot(front))
	Rig.put(pose, "Arm" .. side, weight, deg(swing), m * deg(twist), deg(spread))
	Rig.put(pose, "Fore" .. side, weight, deg(elbow), 0, 0)
end

local function footFrame(pose: Pose, body: CFrame, name: string, l: Limb): CFrame
	return body
		* CFrame.new(l.hip)
		* limbDelta(pose, INDEX["Leg" .. name], "Leg", l)
		* ORIGIN_SHIN
		* limbDelta(pose, INDEX["Shin" .. name], "Shin", l)
		* ORIGIN_FOOT
		* limbDelta(pose, INDEX["Foot" .. name], "Foot", l)
end

-- Насколько ступня сдвинута от места, где стоит в покое, и как повёрнута.
function Rig.footMove(pose: Pose, side: string): CFrame
	local l = if side == "L" then LEFT else RIGHT
	return footFrame(pose, pelvis(pose), side, l) - l.ankle
end

-- Самая низкая точка ступней и туловища относительно земли.
function Rig.lowestPoint(pose: Pose): number
	local body = pelvis(pose)
	local belly = body * BELLY
	local x = belly.XVector.Y * BELLY_SIZE.X
	local y = belly.YVector.Y * BELLY_SIZE.Y
	local z = belly.ZVector.Y * BELLY_SIZE.Z
	local low = belly.Y - math.sqrt(x * x + y * y + z * z)
	for name, l in { L = LEFT, R = RIGHT } :: { [string]: Limb } do
		local foot = footFrame(pose, body, name, l)
		for _, point in l.sole do
			low = math.min(low, (foot * point).Y)
		end
	end
	return low
end

-- Ставит мишку на землю: ни ступни, ни попа не проваливаются и не висят.
-- Прыжок задаётся отдельно, высотой кости Root.
function Rig.ground(pose: Pose)
	pose[INDEX.Body + 5] -= Rig.lowestPoint(pose)
end

-- Цепочки костей от таза до ладони и до головы (начала костей в стоящей модели).
local NECK = CFrame.new(0, 0.76, 0)
local HEAD = Vector3.new(0, 0.61, -0.058) -- середина головы от шеи
local HEAD_SIZE = Vector3.new(0.755, 0.647, 0.647)
local MUZZLE = Vector3.new(0, 0.44, -0.636)
local MUZZLE_SIZE = Vector3.new(0.34, 0.25, 0.23)
local PALM = 0.19 -- толщина лапки

local function outside(p: Vector3, size: Vector3): number
	local near = (p / size).Magnitude
	return near * (near - 1) / math.max((p / (size * size)).Magnitude, 1e-4)
end

-- Зазор между лапкой и головой: меньше нуля — лапка вошла в голову.
function Rig.faceGap(pose: Pose, side: string): number
	local l = if side == "L" then LEFT else RIGHT
	local shoulder = CFrame.new(0.14 * l.m, 0.42, 0.02)
		* limbDelta(pose, INDEX["Shoulder" .. side], "Shoulder", l)
		* CFrame.new(0.33 * l.m, 0, 0)
		* limbDelta(pose, INDEX["Arm" .. side], "Arm", l)
	local elbow = shoulder
		* CFrame.new(l.along * 0.4)
		* limbDelta(pose, INDEX["Fore" .. side], "Fore", l)
	local wrist = elbow
		* CFrame.new(l.along * 0.32)
		* limbDelta(pose, INDEX["Hand" .. side], "Hand", l)
	local neck = NECK * coreDelta(pose, INDEX.Head)
	local gap = math.huge
	for _, point in { wrist * (l.along * 0.16), elbow * (l.along * 0.2) } do
		local p = neck:PointToObjectSpace(point)
		gap = math.min(gap, outside(p - HEAD, HEAD_SIZE), outside(p - MUZZLE, MUZZLE_SIZE))
	end
	return gap - PALM
end

-- Поднятая лапка обходит голову, как бы та ни наклонилась.
function Rig.clearFace(pose: Pose)
	for _, side in { "L", "R" } do
		local at = INDEX["Arm" .. side] + 3
		for _ = 1, 4 do
			local raised = math.clamp((pose[at] - 70) / 20, 0, 1)
			if raised == 0 then
				break
			end
			local gap = Rig.faceGap(pose, side) - 0.03
			if gap >= 0 then
				break
			end
			pose[at] += deg(gap / 0.75) * raised
		end
	end
end

-- Находит кости модели. nil — модель ещё не догрузилась или у неё другой скелет.
function Rig.bind(root: BasePart): Bones?
	local found: { [string]: Bone } = {}
	for _, item in root:GetDescendants() do
		if item:IsA("Bone") then
			found[item.Name] = item
		end
	end
	local result: Bones = { bones = {}, rest = {}, restInverse = {} }
	for i = 1, BONES do
		local bone = found[NAMES[i]]
		if not bone then
			return nil
		end
		-- Поворот кости в покое относительно модели.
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

function Rig.apply(target: Bones, pose: Pose)
	for i, bone in target.bones do
		local at = (i - 1) * 6
		local kind = KIND[i]
		local move = if kind == "Core"
			then coreDelta(pose, at)
			else limbDelta(pose, at, kind, if SIDE[i] > 0 then RIGHT else LEFT)
		bone.Transform = target.restInverse[i] * move * target.rest[i]
	end
end

return Rig
