--!strict
-- Скелет плюша: хранение позы, опора на землю и перенос позы на кости модели.
-- Поза — плоский массив чисел: 6 на кость (повороты rx, ry, rz в градусах и сдвиг x, y, z).
-- Оси — оси модели: мишка смотрит в -Z, его левая сторона — -X, вверх — Y.
--   rx > 0 — запрокинуться назад, ry > 0 — повернуться влево, rz > 0 — наклониться влево.
-- Размеры совпадают с art/plush/mishka/build.py: другому плюшу подойдёт тот же скелет.

export type Pose = { number }

export type Bones = {
	bones: { Bone },
	rest: { CFrame },
	restInverse: { CFrame },
}

local Rig = {}

-- Родители идут раньше детей.
local NAMES = {
	"Root",
	"Body",
	"Chest",
	"Head",
	"Hair",
	"Tail",
	"EarL",
	"EarR",
	"ArmL",
	"ArmR",
	"HandL",
	"HandR",
	"LegL",
	"LegR",
	"FootL",
	"FootR",
	"LidL",
	"LidR",
}

local INDEX: { [string]: number } = {}
for i, name in NAMES do
	INDEX[name] = (i - 1) * 6
end
Rig.NAMES = NAMES
Rig.INDEX = INDEX

local SIZE = #NAMES * 6
Rig.SIZE = SIZE

-- Сдвиг, который выводит спрятанное веко на глаз.
local LID_CLOSE = {
	L = Vector3.new(-0.0295, -0.083, -0.1669),
	R = Vector3.new(0.035, -0.0846, -0.165),
}

local BODY = Vector3.new(0, 0.35, 0)
local TORSO = Vector3.new(0, 0.92, 0.02)
local TORSO_SIZE = Vector3.new(0.8, 0.86, 0.7)
local FOOT_SIZE = Vector3.new(0.4, 0.44, 0.24)

local LEGS = {}
for side, s in { L = -1, R = 1 } :: { [string]: number } do
	local foot = Vector3.new(0.62 * s, 0.45, -1.06)
	local hip = Vector3.new(0.42 * s, 0.4, -0.3)
	LEGS[side] = {
		leg = INDEX["Leg" .. side],
		foot = INDEX["Foot" .. side],
		hip = hip - BODY,
		ankle = hip:Lerp(foot, 0.6) - hip,
		sole = CFrame.lookAt(Vector3.zero, Vector3.new(0.12 * s, 0.12, -1))
			+ (foot - hip:Lerp(foot, 0.6)),
	}
end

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

-- Добавить к кости поворот и сдвиг.
function Rig.add(
	pose: Pose,
	bone: string,
	rx: number,
	ry: number,
	rz: number,
	x: number?,
	y: number?,
	z: number?
)
	local at = INDEX[bone]
	pose[at + 1] += rx
	pose[at + 2] += ry
	pose[at + 3] += rz
	pose[at + 4] += x or 0
	pose[at + 5] += y or 0
	pose[at + 6] += z or 0
end

-- Приблизить кость к заданному положению: вес 0 — оставить, 1 — заменить.
function Rig.put(pose: Pose, bone: string, weight: number, rx: number, ry: number, rz: number)
	local at = INDEX[bone]
	pose[at + 1] += (rx - pose[at + 1]) * weight
	pose[at + 2] += (ry - pose[at + 2]) * weight
	pose[at + 3] += (rz - pose[at + 3]) * weight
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

function Rig.closeLid(pose: Pose, side: string, amount: number)
	local shift = if side == "L" then LID_CLOSE.L else LID_CLOSE.R
	Rig.add(pose, "Lid" .. side, 0, 0, 0, shift.X * amount, shift.Y * amount, shift.Z * amount)
end

local rad = math.rad

local function delta(pose: Pose, at: number): CFrame
	return CFrame.new(pose[at + 4], pose[at + 5], pose[at + 6])
		* CFrame.fromEulerAnglesYXZ(rad(pose[at + 1]), rad(pose[at + 2]), rad(pose[at + 3]))
end

-- У ног другой порядок: сначала развести (ry), потом опустить (rx), потом наклонить вбок (rz).
local function legDelta(pose: Pose, at: number): CFrame
	return CFrame.new(pose[at + 4], pose[at + 5], pose[at + 6])
		* CFrame.Angles(0, 0, rad(pose[at + 3]))
		* CFrame.Angles(rad(pose[at + 1]), 0, 0)
		* CFrame.Angles(0, rad(pose[at + 2]), 0)
end

local IS_LEG = { LegL = true, LegR = true }

local function lowest(frame: CFrame, size: Vector3): number
	local x = frame.XVector.Y * size.X
	local y = frame.YVector.Y * size.Y
	local z = frame.ZVector.Y * size.Z
	return frame.Y - math.sqrt(x * x + y * y + z * z)
end

-- Самая низкая точка ступней и туловища относительно земли.
function Rig.lowestPoint(pose: Pose): number
	local body = CFrame.new(BODY) * delta(pose, INDEX.Body)
	local low = lowest(body * CFrame.new(TORSO - BODY), TORSO_SIZE)
	for _, leg in LEGS do
		local frame = body
			* CFrame.new(leg.hip)
			* legDelta(pose, leg.leg)
			* CFrame.new(leg.ankle)
			* delta(pose, leg.foot)
			* leg.sole
		low = math.min(low, lowest(frame, FOOT_SIZE))
	end
	return low
end

-- Ставит мишку на землю: ни ступни, ни попа не проваливаются и не висят.
-- Прыжок задаётся отдельно, высотой кости Root.
function Rig.ground(pose: Pose)
	pose[INDEX.Body + 5] -= Rig.lowestPoint(pose)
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
	for i, name in NAMES do
		local bone = found[name]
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
		local move = if IS_LEG[NAMES[i]] then legDelta(pose, at) else delta(pose, at)
		bone.Transform = target.restInverse[i] * move * target.rest[i]
	end
end

return Rig
