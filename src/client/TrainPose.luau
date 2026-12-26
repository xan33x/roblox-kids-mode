--!strict
-- Стойка на тренировке у ведра: ноги врозь, колени согнуты, обе руки на удочке, на рывок всё тело
-- уходит назад. Анимаций-ассетов нет: ступни стоят на земле, кисти держат удочку, а локти и колени
-- находит расчёт двух костей. Подходит любому R15, большому и маленькому.
-- Всё считается в системе корня (HumanoidRootPart): −Z — к ведру, +X — вправо, к камере.
-- Вызывает Controllers/Poses после аниматора; w — вес позы: плавный вход и выход.

local BodyRig = require(script.Parent.BodyRig)

local TrainPose = {}

local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end

-- Transform каждого сустава. pull и strain — из TrainMotion, aim — удочка в системе корня,
-- ground — высота земли, side — тело в повороте к камере.
function TrainPose.solve(
	character: Model,
	pull: number,
	strain: number,
	aim: Vector3,
	ground: number
): BodyRig.Pose?
	local rig = BodyRig.of(character)
	local hand = character:FindFirstChild("RightHand")
	local other = character:FindFirstChild("LeftHand")
	if not (rig and hand and hand:IsA("BasePart") and other and other:IsA("BasePart")) then
		return nil
	end
	local out: BodyRig.Pose = {}
	local t = os.clock()
	local k = math.clamp(pull, -0.25, 1.35)
	local deep = math.clamp(k, 0, 1)
	-- Размер персонажа: всё ниже задано для ноги обычного R15.
	local thigh = rig.RightKnee.c0.Position - rig.RightHip.c1.Position
	local shin = rig.RightAnkle.c0.Position - rig.RightKnee.c1.Position
	local size = (thigh.Magnitude + shin.Magnitude) / 1.53
	local tremble = math.sin(t * 47) * 0.02 * strain
	local breathe = math.sin(t * 2.1) * 0.02

	local function set(name: string, parent: CFrame, rotation: CFrame): CFrame
		return BodyRig.set(rig, out, name, parent, rotation)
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
		local forward = (CFrame.Angles(0, turn, 0) * Vector3.new(0, 0, -1)) :: Vector3
		BodyRig.leg(
			rig,
			out,
			character,
			name,
			hips,
			Vector3.new(x * size, ground + up * size, z * size),
			CFrame.Angles(0, turn, 0) * CFrame.Angles(toe, 0, 0),
			forward + Vector3.new(x * 0.35, 0.25, 0)
		)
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
		BodyRig.arm(rig, out, name, part, chest, target, aim, pole)
	end
	return out
end

return TrainPose
