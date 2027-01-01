--!strict
-- Скелет R15 для поз без анимаций-ассетов: суставы персонажа и расчёт руки или ноги из двух костей.
-- Общее у стойки на тренировке (client/TrainPose) и стойки с гарпунным ружьём (client/GunPose).
-- Подходит любому R15, большому и маленькому.

local BodyRig = {}

export type Joint = { inst: any, c0: CFrame, c1: CFrame }
export type Rig = { [string]: Joint }
-- Transform каждого сустава.
export type Pose = { [any]: CFrame }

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

function BodyRig.of(character: Model): Rig?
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

-- Поворот, который ставит направление bone (в системе детали) вдоль dir, а её ось X — вдоль hinge.
local function along(bone: Vector3, dir: Vector3, hinge: Vector3): CFrame
	local want = CFrame.fromMatrix(Vector3.zero, hinge, -dir)
	local down = bone.Unit
	local x = (Vector3.xAxis - down * down.X).Unit
	local have = CFrame.fromMatrix(Vector3.zero, x, -down)
	return want * have:Inverse()
end

-- Две кости от from до to; pole — куда смотрит сустав. Возвращает повороты верхней и нижней детали.
function BodyRig.twoBones(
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
	local d = if line.Magnitude > 1e-3 then line.Unit else -Vector3.yAxis -- цель в самом плече
	local p = (pole - d * pole:Dot(d)).Unit
	local x = (a * a - b * b + far * far) / (2 * far)
	local h = math.sqrt(math.max(0, a * a - x * x))
	local middle = d * x + p * h
	local hinge = if knee then d:Cross(p) else p:Cross(d)
	return along(upper, middle.Unit, hinge), along(lower, (d * far - middle).Unit, hinge)
end

-- Ставит деталь на сустав name с нужным поворотом (в системе корня), запоминает Transform в out и
-- возвращает, где теперь деталь. parent — где деталь, к которой она крепится.
function BodyRig.set(rig: Rig, out: Pose, name: string, parent: CFrame, rotation: CFrame): CFrame
	local j = rig[name]
	local frame = parent * j.c0
	local turn = frame.Rotation:Inverse() * rotation.Rotation * j.c1.Rotation
	out[j.inst] = turn
	return frame * turn * j.c1:Inverse()
end

-- Нога: ступня footTurn стоит подошвой в точке sole, колено смотрит в сторону pole.
function BodyRig.leg(
	rig: Rig,
	out: Pose,
	character: Model,
	side: string,
	hips: CFrame,
	sole: Vector3,
	footTurn: CFrame,
	pole: Vector3
)
	local ankle = rig[side .. "Ankle"]
	local foot = character:FindFirstChild(side .. "Foot")
	local half = if foot and foot:IsA("BasePart") then foot.Size.Y / 2 else 0.4
	local target = sole + Vector3.new(0, half, 0) + footTurn * ankle.c1.Position
	local upTurn, lowTurn = BodyRig.twoBones(
		(hips * rig[side .. "Hip"].c0).Position,
		target,
		rig[side .. "Knee"].c0.Position - rig[side .. "Hip"].c1.Position,
		ankle.c0.Position - rig[side .. "Knee"].c1.Position,
		pole,
		true
	)
	local thigh = BodyRig.set(rig, out, side .. "Hip", hips, upTurn)
	local shin = BodyRig.set(rig, out, side .. "Knee", thigh, lowTurn)
	BodyRig.set(rig, out, side .. "Ankle", shin, footTurn)
end

-- Рука: ладонь в точке target, пальцы вдоль line, локоть смотрит в сторону pole.
function BodyRig.arm(
	rig: Rig,
	out: Pose,
	side: string,
	hand: BasePart,
	chest: CFrame,
	target: Vector3,
	line: Vector3,
	pole: Vector3
)
	local shoulder = (chest * rig[side .. "Shoulder"].c0).Position
	local wrist = rig[side .. "Wrist"]
	-- Кулак лежит поперёк того, что держит, но не выворачивает запястье до конца.
	local back = shoulder - target
	back = if back.Magnitude > 1e-3 then back.Unit else Vector3.yAxis
	local across = back - line * back:Dot(line)
	across = if across.Magnitude > 0.01 then across.Unit else back
	local handTurn = CFrame.lookAlong(Vector3.zero, line, back:Lerp(across, 0.7))
	local palm = Vector3.new(0, -hand.Size.Y / 2, 0)
	local upTurn, lowTurn = BodyRig.twoBones(
		shoulder,
		target - handTurn * (palm - wrist.c1.Position),
		rig[side .. "Elbow"].c0.Position - rig[side .. "Shoulder"].c1.Position,
		wrist.c0.Position - rig[side .. "Elbow"].c1.Position,
		pole,
		false
	)
	local upper = BodyRig.set(rig, out, side .. "Shoulder", chest, upTurn)
	local lower = BodyRig.set(rig, out, side .. "Elbow", upper, lowTurn)
	BodyRig.set(rig, out, side .. "Wrist", lower, handTurn)
end

-- Рука с раскрытой ладонью: середина ладони в точке touch, пальцы вдоль fingers, сама ладонь
-- смотрит в сторону face. Локоть — в сторону pole.
function BodyRig.palm(
	rig: Rig,
	out: Pose,
	side: string,
	hand: BasePart,
	chest: CFrame,
	touch: Vector3,
	fingers: Vector3,
	face: Vector3,
	pole: Vector3
)
	local f = if fingers.Magnitude > 1e-3 then fingers.Unit else -Vector3.yAxis
	local n = face - f * face:Dot(f)
	n = if n.Magnitude > 1e-3 then n.Unit else f:Cross(Vector3.xAxis).Unit
	-- У R15 пальцы — вниз по оси Y кисти, а ладонь смотрит к телу: у правой это −X, у левой +X.
	local sign = if side == "Right" then -1 else 1
	local turn = CFrame.fromMatrix(Vector3.zero, n * sign, -f)
	local wrist = rig[side .. "Wrist"]
	local center = Vector3.new(sign * hand.Size.X * 0.42, -hand.Size.Y * 0.12, 0)
	local upTurn, lowTurn = BodyRig.twoBones(
		(chest * rig[side .. "Shoulder"].c0).Position,
		touch - turn * (center - wrist.c1.Position),
		rig[side .. "Elbow"].c0.Position - rig[side .. "Shoulder"].c1.Position,
		wrist.c0.Position - rig[side .. "Elbow"].c1.Position,
		pole,
		false
	)
	local upper = BodyRig.set(rig, out, side .. "Shoulder", chest, upTurn)
	local lower = BodyRig.set(rig, out, side .. "Elbow", upper, lowTurn)
	BodyRig.set(rig, out, side .. "Wrist", lower, turn)
end

-- Живая рука (катсцена заброса, client/CastPose). Ладонь вокруг своей оси крутит предплечье, а не
-- запястье: запястье только сгибается, и то не дальше BEND. want(forearm) — какой поворот кисти
-- хочется, если предплечье смотрит туда-то; center — точка кисти, которая должна попасть в touch.
local BEND = math.rad(38)
local TWIST = 0.3 -- какую долю поворота берёт на себя плечо

local function natural(
	rig: Rig,
	out: Pose,
	side: string,
	chest: CFrame,
	touch: Vector3,
	center: Vector3,
	pole: Vector3,
	want: (forearm: Vector3) -> CFrame
)
	local shoulder = (chest * rig[side .. "Shoulder"].c0).Position
	local wrist = rig[side .. "Wrist"]
	local upper = rig[side .. "Elbow"].c0.Position - rig[side .. "Shoulder"].c1.Position
	local lower = wrist.c0.Position - rig[side .. "Elbow"].c1.Position
	local arm = touch - shoulder
	local forearm = if arm.Magnitude > 1e-3 then arm.Unit else -Vector3.yAxis
	local hand, upTurn, lowTurn = CFrame.identity, CFrame.identity, CFrame.identity
	-- Кисть зависит от предплечья, предплечье — от кисти: сходится за несколько шагов.
	for _ = 1, 5 do
		hand = want(forearm)
		local fingers = -hand.YVector
		local angle = math.acos(math.clamp(fingers:Dot(forearm), -1, 1))
		local axis = fingers:Cross(forearm)
		if angle > BEND and axis.Magnitude > 1e-4 then
			hand = CFrame.fromAxisAngle(axis.Unit, angle - BEND) * hand
		end
		upTurn, lowTurn = BodyRig.twoBones(
			shoulder,
			touch - hand * (center - wrist.c1.Position),
			upper,
			lower,
			pole,
			false
		)
		forearm = forearm:Lerp((lowTurn * lower).Unit, 0.7).Unit
	end
	forearm = (lowTurn * lower).Unit
	-- Разогнутая кисть: какой она была бы, продолжай она предплечье. Так же повёрнуто и предплечье.
	local fingers = -hand.YVector
	local axis = fingers:Cross(forearm)
	local straight = if axis.Magnitude > 1e-4
		then CFrame.fromAxisAngle(axis.Unit, math.asin(math.min(1, axis.Magnitude))) * hand
		else hand
	local hinge = lowTurn.XVector
	hinge = (hinge - forearm * hinge:Dot(forearm)).Unit
	local x = straight.XVector
	local turned = math.atan2(hinge:Cross(x):Dot(forearm), hinge:Dot(x))
	local bone = (upTurn * upper).Unit
	upTurn = CFrame.fromAxisAngle(bone, turned * TWIST) * upTurn
	lowTurn = CFrame.fromAxisAngle(forearm, turned) * lowTurn
	local top = BodyRig.set(rig, out, side .. "Shoulder", chest, upTurn)
	local low = BodyRig.set(rig, out, side .. "Elbow", top, lowTurn)
	BodyRig.set(rig, out, side .. "Wrist", low, hand)
end

-- Раскрытая ладонь, как BodyRig.palm, но с живым запястьем.
function BodyRig.offer(
	rig: Rig,
	out: Pose,
	side: string,
	hand: BasePart,
	chest: CFrame,
	touch: Vector3,
	fingers: Vector3,
	face: Vector3,
	pole: Vector3
)
	local sign = if side == "Right" then -1 else 1
	local f = if fingers.Magnitude > 1e-3 then fingers.Unit else -Vector3.yAxis
	local n = face - f * face:Dot(f)
	n = if n.Magnitude > 1e-3 then n.Unit else f:Cross(Vector3.xAxis).Unit
	local turn = CFrame.fromMatrix(Vector3.zero, n * sign, -f)
	local center = Vector3.new(sign * hand.Size.X * 0.42, -hand.Size.Y * 0.12, 0)
	natural(rig, out, side, chest, touch, center, pole, function(): CFrame
		return turn
	end)
end

-- Кулак на рукояти, которая смотрит вдоль line, одной рукой. Кисть продолжает предплечье и только
-- чуть наклоняется к рукояти, остальной наклон остаётся в самом кулаке: так держат удочку.
function BodyRig.grip(
	rig: Rig,
	out: Pose,
	side: string,
	hand: BasePart,
	chest: CFrame,
	touch: Vector3,
	line: Vector3,
	pole: Vector3
)
	local center = Vector3.new(0, -hand.Size.Y * 0.3, 0)
	natural(rig, out, side, chest, touch, center, pole, function(forearm: Vector3): CFrame
		local across = line - forearm * line:Dot(forearm)
		across = if across.Magnitude > 1e-3 then across.Unit else Vector3.yAxis
		-- Насколько рукоять не поперёк предплечья: половину берёт кисть.
		local slant = math.asin(math.clamp(line:Dot(forearm), -1, 1))
		local tilt = math.clamp(slant * 0.5, -0.5, 0.5)
		local down = forearm * math.cos(tilt) - across * math.sin(tilt)
		local look = across * math.cos(tilt) + forearm * math.sin(tilt)
		return CFrame.lookAlong(Vector3.zero, look, -down)
	end)
end

-- Как лежит ладонь под рыбой (shared/FishHold), в системе груди: пальцы, ладонь, локоть.
function BodyRig.cup(side: string, over: boolean): (Vector3, Vector3, Vector3)
	local s = if side == "Right" then 1 else -1
	if over then
		return Vector3.new(0.45 * s, 0, 1), Vector3.yAxis, Vector3.new(0.9 * s, -0.5, -0.5)
	end
	return Vector3.new(-0.3 * s, 0.1, -1), Vector3.yAxis, Vector3.new(0.7 * s, -1, 0.5)
end

return BodyRig
