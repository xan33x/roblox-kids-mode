--!strict
-- Скелет живности погружения (art/harbor/critter.py, octopus.py, reeflife.py). Углы суставов — в осях
-- модели: x — вправо, y — вверх, лицо смотрит в −z. Кто куда плывёт, решает DiveActors.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local SeaRig = {}

type Joint = { bone: Bone, rest: CFrame, back: CFrame }
export type Rig = {
	model: Model,
	scale: number,
	joints: { [string]: Joint },
}

function SeaRig.new(name: string, parent: Instance, scale: number): Rig?
	local model = Skins.place(name, CFrame.identity, parent, scale)
	if not model then
		return nil
	end
	local joints: { [string]: Joint } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CastShadow = false
		elseif inst:IsA("Bone") then
			local rest = inst.WorldCFrame.Rotation
			joints[inst.Name] = { bone = inst, rest = rest, back = rest:Inverse() }
		end
	end
	model.PrimaryPart = nil -- иначе двигалась бы середина детали, а не нулевая точка
	model.WorldPivot = CFrame.identity
	return { model = model, scale = scale, joints = joints }
end

function SeaRig.turn(rig: Rig, name: string, move: CFrame)
	local joint = rig.joints[name]
	if joint then
		joint.bone.Transform = joint.back * move * joint.rest
	end
end

-- Рамка по двум направлениям: куда смотрит макушка (up) и куда лицо (face).
function SeaRig.frame(at: Vector3, up: Vector3, face: Vector3): CFrame
	local y = up.Unit
	local x = face:Cross(y)
	if x.Magnitude < 1e-3 then
		x = Vector3.xAxis
	end
	x = x.Unit
	return CFrame.fromMatrix(at, x, y, x:Cross(y))
end

function SeaRig.ease(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Путь по ключам { миг, x, y, z }: плавная кривая без остановок в точках.
export type Path = { { number } }
function SeaRig.along(path: Path, t: number): Vector3
	local count = #path
	if t <= path[1][1] then
		return Vector3.new(path[1][2], path[1][3], path[1][4])
	elseif t >= path[count][1] then
		return Vector3.new(path[count][2], path[count][3], path[count][4])
	end
	local i = 1
	while path[i + 1][1] < t do
		i += 1
	end
	local a, b = path[i], path[i + 1]
	local before, after = path[math.max(i - 1, 1)], path[math.min(i + 2, count)]
	local span = b[1] - a[1]
	local u = (t - a[1]) / span
	local u2, u3 = u * u, u * u * u
	local out = {}
	for axis = 2, 4 do
		local m0 = (b[axis] - before[axis]) / math.max(b[1] - before[1], 1e-3) * span
		local m1 = (after[axis] - a[axis]) / math.max(after[1] - a[1], 1e-3) * span
		out[axis] = (2 * u3 - 3 * u2 + 1) * a[axis]
			+ (u3 - 2 * u2 + u) * m0
			+ (-2 * u3 + 3 * u2) * b[axis]
			+ (u3 - u2) * m1
	end
	return Vector3.new(out[2], out[3], out[4])
end

-- Поворот глаза от исходного взгляда look к цели, не дальше limit. Оба направления — в осях головы.
function SeaRig.gaze(look: Vector3, goal: Vector3, limit: number): CFrame
	local axis = look:Cross(goal)
	if axis.Magnitude < 1e-3 then
		return CFrame.identity
	end
	local angle = math.min(look:Angle(goal), limit)
	return CFrame.fromAxisAngle(axis.Unit, angle)
end

return SeaRig
