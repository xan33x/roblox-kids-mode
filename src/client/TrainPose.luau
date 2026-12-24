--!strict
-- Стойка на тренировке у ведра: ноги врозь, колени согнуты, обе руки на удочке, на рывок всё тело
-- уходит назад. Анимаций-ассетов нет: ступни стоят на земле, кисти держат удочку, а локти и колени
-- находит расчёт двух костей. Подходит любому R15, большому и маленькому.
-- Всё считается в системе корня (HumanoidRootPart): −Z — к ведру, +X — вправо, к камере.
-- Вызывает Controllers/Poses после аниматора; w — вес позы: плавный вход и выход.

local TrainPose = {}

type Joint = { inst: any, c0: CFrame, c1: CFrame }
type Rig = { [string]: Joint }

local JOINTS = {
	"Root",
	"Waist",
	"Neck",
	"RightShoulder",
	"RightElbow",
	"RightWrist",
	"LeftShoulder",
	"LeftElbow",
	"LeftWrist",
	"RightHip",
	"RightKnee",
	"RightAnkle",
	"LeftHip",
	"LeftKnee",
	"LeftAnkle",
}

local rigs: { [Model]: { rig: Rig?, tries: number } } = setmetatable({}, { __mode = "k" }) :: any

local function rigOf(character: Model): Rig?
	local known = rigs[character]
	-- Внешность подгружается не сразу и может сменить суставы: проверяем, что они живы.
	if known and known.rig and known.rig.Root.inst.Parent and known.rig.LeftWrist.inst.Parent then
		return known.rig
	end
	local rig: Rig = {}
	for _, name in JOINTS do
		local j = character:FindFirstChild(name, true)
		if j and j:IsA("Motor6D") then
			rig[name] = { inst = j, c0 = j.C0, c1 = j.C1 }
		elseif j and j:IsA("AnimationConstraint") and j.Attachment0 and j.Attachment1 then
			rig[name] = { inst = j, c0 = j.Attachment0.CFrame, c1 = j.Attachment1.CFrame }
		else
			return nil
		end
	end
	rigs[character] = { rig = rig, tries = 0 }
	return rig
end

local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end

-- Поворот, который ставит направление bone (в системе детали) вдоль dir, а её ось X — вдоль hinge.
local function along(bone: Vector3, dir: Vector3, hinge: Vector3): CFrame
	local want = CFrame.fromMatrix(Vector3.zero, hinge, -dir)
	local down = bone.Unit
	local x = (Vector3.xAxis - down * down.X).Unit
	local have = CFrame.fromMatrix(Vector3.zero, x, -down)
	return want * have:Inverse()
end

-- Две кости от from до to; pole — куда смотрит сустав. Возвращает повороты верхней и нижней детали.
local function twoBones(
	from: Vector3,
	to: Vector3,
	upper: Vector3,
	lower: Vector3,
	pole: Vector3,
	knee: boolean
): (CFrame, CFrame)
	local a, b = upper.Magnitude, lower.Magnitude
	local line = to - from
	local far = math.clamp(line.Magnitude, math.abs(a - b) + 0.05, (a + b) * 0.995)
	local d = line.Unit
	local p = (pole - d * pole:Dot(d)).Unit
	local x = (a * a - b * b + far * far) / (2 * far)
	local h = math.sqrt(math.max(0, a * a - x * x))
	local middle = d * x + p * h
	local hinge = if knee then d:Cross(p) else p:Cross(d)
	return along(upper, middle.Unit, hinge), along(lower, (d * far - middle).Unit, hinge)
end

-- Transform каждого сустава. pull и strain — из TrainMotion, aim — удочка в системе корня,
-- ground — высота земли, side — тело в повороте к камере.
function TrainPose.solve(
	character: Model,
	pull: number,
	strain: number,
	aim: Vector3,
	ground: number
): { [any]: CFrame }?
	local rig = rigOf(character)
	local hand = character:FindFirstChild("RightHand")
	local other = character:FindFirstChild("LeftHand")
	if not (rig and hand and hand:IsA("BasePart") and other and other:IsA("BasePart")) then
		return nil
	end
	local out: { [any]: CFrame } = {}
	local t = os.clock()
	local k = math.clamp(pull, -0.25, 1.35)
	local deep = math.clamp(k, 0, 1)
	-- Размер персонажа: всё ниже задано для ноги обычного R15.
	local thigh = rig.RightKnee.c0.Position - rig.RightHip.c1.Position
	local shin = rig.RightAnkle.c0.Position - rig.RightKnee.c1.Position
	local size = (thigh.Magnitude + shin.Magnitude) / 1.53
	local tremble = math.sin(t * 47) * 0.02 * strain
	local breathe = math.sin(t * 2.1) * 0.02

	-- Ставит деталь на сустав с нужным поворотом и запоминает Transform.
	local function set(name: string, parent: CFrame, rotation: CFrame): CFrame
		local j = rig[name]
		local frame = parent * j.c0
		local turn = frame.Rotation:Inverse() * rotation.Rotation * j.c1.Rotation
		out[j.inst] = turn
		return frame * turn * j.c1:Inverse()
	end

	-- Таз: приседает, ездит к ведру и от него, чуть развёрнут к камере.
	local drop = mix(0.42, 0.56, deep) - 0.1 * math.max(0, k - 1) + breathe
	local yaw = mix(-0.42, -0.62, deep)
	local root = rig.Root
	local hipsAt = root.c0.Position
		+ Vector3.new(mix(-0.06, 0.1, k) + tremble, -drop, mix(-0.3, 0.42, k)) * size
	local hipsTurn = CFrame.Angles(mix(-0.16, 0.2, k), 0, 0) * CFrame.Angles(0, yaw, 0)
	-- Сустав таза стоит выше точки ног: двигаем саму деталь.
	local hips = CFrame.new(hipsAt) * hipsTurn * root.c1:Inverse()
	out[root.inst] = root.c0:Inverse() * hips * root.c1

	-- Спина: к ведру — сгорблен, на рывке — прогнут назад.
	local chest = set(
		"Waist",
		hips,
		CFrame.Angles(mix(-0.5, 0.42, k) + tremble, 0, 0)
			* CFrame.Angles(0, yaw - mix(0.22, 0.02, deep), 0)
			* CFrame.Angles(0, 0, mix(0.06, -0.08, k))
	)
	-- Голова смотрит на воду, на рывке задирается от усилия.
	set(
		"Neck",
		chest,
		CFrame.Angles(mix(-0.2, 0.3, k), 0, 0)
			* CFrame.Angles(0, mix(-0.12, -0.4, deep), 0)
			* CFrame.Angles(0, 0, tremble * 2)
	)

	-- Ноги: левая впереди упирается, правая сзади держит вес.
	local lift = math.max(0, k - 1)
	for _, leg in
		{
			{ "Left", -0.62, -0.78, 0.06, lift * 0.9, lift * 1.5 },
			{ "Right", 0.6, 0.68, -0.75, 0, 0 },
		} :: { { any } }
	do
		local name, x, z, turn, up, toe = leg[1], leg[2], leg[3], leg[4], leg[5], leg[6]
		local ankle = rig[name .. "Ankle"]
		local foot = character:FindFirstChild(name .. "Foot")
		local half = if foot and foot:IsA("BasePart") then foot.Size.Y / 2 else 0.4
		local footTurn = CFrame.Angles(0, turn, 0) * CFrame.Angles(toe, 0, 0)
		local sole = Vector3.new(x * size, ground + half + up * size, z * size)
		local target = sole + footTurn * ankle.c1.Position
		local hip = hips * rig[name .. "Hip"].c0
		local forward = (CFrame.Angles(0, turn, 0) * Vector3.new(0, 0, -1)) :: Vector3
		local upTurn, lowTurn = twoBones(
			hip.Position,
			target,
			rig[name .. "Knee"].c0.Position - rig[name .. "Hip"].c1.Position,
			ankle.c0.Position - rig[name .. "Knee"].c1.Position,
			forward + Vector3.new(x * 0.35, 0.25, 0),
			true
		)
		local thighPart = set(name .. "Hip", hips, upTurn)
		local shinPart = set(name .. "Knee", thighPart, lowTurn)
		set(name .. "Ankle", shinPart, footTurn)
	end

	-- Руки: правая у катушки, левая выше по удочке. Место хвата считаем от груди: руки короткие.
	local shoulders = (
		(chest * rig.RightShoulder.c0).Position + (chest * rig.LeftShoulder.c0).Position
	) / 2
	local grip = shoulders
		+ Vector3.new(
				mix(0.2, 0.26, deep) + tremble,
				mix(-0.62, -0.72, k),
				mix(-1.5, -1.16, math.min(k, 1.1))
			)
			* size
	for _, arm in
		{
			{ "Right", hand, grip, Vector3.new(0.9, -0.7, 0.5) },
			{ "Left", other, grip + aim * 0.92 * size, Vector3.new(-0.8, -0.8, 0.1) },
		} :: { { any } }
	do
		local name, part, target, pole = arm[1], arm[2] :: BasePart, arm[3], arm[4]
		local shoulder = (chest * rig[name .. "Shoulder"].c0).Position
		local wrist = rig[name .. "Wrist"]
		-- Кулак лежит поперёк удочки, но не выворачивает запястье до конца.
		local back = (shoulder - target).Unit
		local across = (back - aim * back:Dot(aim)).Unit
		local handTurn = CFrame.lookAlong(Vector3.zero, aim, back:Lerp(across, 0.7))
		local palm = Vector3.new(0, -part.Size.Y / 2, 0)
		local wristAt = target - handTurn * (palm - wrist.c1.Position)
		local upTurn, lowTurn = twoBones(
			shoulder,
			wristAt,
			rig[name .. "Elbow"].c0.Position - rig[name .. "Shoulder"].c1.Position,
			wrist.c0.Position - rig[name .. "Elbow"].c1.Position,
			pole,
			false
		)
		local upperArm = set(name .. "Shoulder", chest, upTurn)
		local lowerArm = set(name .. "Elbow", upperArm, lowTurn)
		set(name .. "Wrist", lowerArm, handTurn)
	end
	return out
end

return TrainPose
