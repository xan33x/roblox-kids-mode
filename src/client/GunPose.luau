--!strict
-- Стойка с гарпунным ружьём (client/Harpoon) в бою с Кракеном: приклад у правого плеча, правая рука
-- на рукояти, левая на цевье, голова к прицелу. Умеет присесть на колено, отдать назад от выстрела,
-- перезарядить и сжаться в комок в перекате. Анимаций-ассетов нет, суставы ставит client/BodyRig.
-- Всё считается в системе корня (HumanoidRootPart): −Z — куда смотрит боец.
-- Зовёт Controllers/Poses после аниматора.

local BodyRig = require(script.Parent.BodyRig)
local BackGear = require(script.Parent.BackGear)
local Harpoon = require(script.Parent.Harpoon)

local GunPose = {}

export type State = {
	aim: Vector3, -- куда смотрит ствол, в системе корня
	crouch: number, -- 0 стоит, 1 на колене
	kick: number, -- отдача: 1 в миг выстрела и к нулю
	reload: number, -- 0…1 ход перезарядки; 0 и 1 — не перезаряжает
	draw: number, -- 0 ружьё за спиной, рука тянется к нему, 1 уже в руках
	tuck: number, -- 1 — в воздухе или в перекате: ноги поджаты, ружьё к груди
	toss: number, -- 0…1 ход броска: ружьё взлетает, делает оборот и ложится обратно в руки
	fist: number, -- 1 — приземлился на колено и кулак: левая в землю, правая с ружьём отведена
	show: number, -- 1 — вынесено вперёд и повёрнуто патронташем и лотком к камере (сцена заряжания, client/KrakenLoad)
}

function GunPose.rest(): State
	return {
		aim = -Vector3.zAxis,
		crouch = 0,
		kick = 0,
		reload = 0,
		draw = 1,
		tuck = 0,
		toss = 0,
		fist = 0,
		show = 0,
	}
end

-- Где ружьё у старого R6: его руки просто вытянуты вперёд (поза «gun» в Controllers/Poses).
GunPose.Simple = CFrame.new(0.55, 0.35, -1.6)

local PORT = Vector3.new(-0.5, 0.62, -0.6).Unit -- ружьё поперёк груди

local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Насколько затвор отведён назад в этот миг перезарядки: гарпун в стволе едет вместе с ним.
function GunPose.bolt(reload: number): number
	return smooth(0.28, 0.52, reload) * (1 - smooth(0.6, 0.68, reload))
end

-- Суставы и место ружья. ground — высота земли в системе корня.
function GunPose.solve(character: Model, state: State, ground: number): (BodyRig.Pose?, CFrame)
	local rig = BodyRig.of(character)
	local right = character:FindFirstChild("RightHand")
	local left = character:FindFirstChild("LeftHand")
	if not (rig and right and right:IsA("BasePart") and left and left:IsA("BasePart")) then
		return nil, GunPose.Simple
	end
	local out: BodyRig.Pose = {}
	local thigh = rig.RightKnee.c0.Position - rig.RightHip.c1.Position
	local shin = rig.RightAnkle.c0.Position - rig.RightKnee.c1.Position
	local size = (thigh.Magnitude + shin.Magnitude) / 1.53
	local crouch, tuck, kick = state.crouch * (1 - state.tuck), state.tuck, state.kick
	local breathe = math.sin(os.clock() * 2.1) * 0.02
	local fist = state.fist
	-- На перезарядке ружьё задирается и ложится на бок: видно, что он делает.
	local work = smooth(0, 0.2, state.reload) * (1 - smooth(0.78, 1, state.reload))

	-- Таз: левым боком вперёд, на колене — почти до земли, на выстреле толкает назад.
	local yaw = -0.5
	local root = rig.Root
	local drop = mix(mix(0.2, 0.92, crouch), 0.25, tuck) + breathe + 0.1 * fist
	local hips = CFrame.new(
		root.c0.Position + Vector3.new(0.05, -drop, 0.12 + 0.22 * kick - 0.1 * crouch) * size
	) * CFrame.Angles(mix(-0.06, -0.5, tuck) + 0.1 * kick, 0, 0) * CFrame.Angles(
		0,
		yaw * (1 - tuck),
		0
	) * root.c1:Inverse()
	out[root.inst] = root.c0:Inverse() * hips * root.c1

	local up = math.clamp(math.asin(math.clamp(state.aim.Unit.Y, -1, 1)), -0.9, 0.9)
	local lean = mix(-0.14 - 0.1 * crouch, -0.95, tuck)
		+ 0.24 * kick
		+ up * 0.45 * (1 - tuck)
		- 0.62 * fist
	local chest = BodyRig.set(
		rig,
		out,
		"Waist",
		hips,
		CFrame.Angles(lean, 0, 0) * CFrame.Angles(0, (yaw - 0.22) * (1 - tuck), 0)
	)

	-- Ствол: куда целится, но не за спину.
	local flat = Vector3.new(state.aim.X, state.aim.Y, math.min(state.aim.Z, -0.25))
	local aim = flat.Unit:Lerp(PORT, math.max(tuck, work * 0.62)).Unit
	local shoulders = (
		(chest * rig.RightShoulder.c0).Position + (chest * rig.LeftShoulder.c0).Position
	) / 2
	local line = CFrame.lookAlong(Vector3.zero, aim)
		* CFrame.Angles(0.16 * kick, 0, 0.5 * work + 0.34 * state.show)
	local gun = CFrame.new(
		shoulders
			+ (
					CFrame.lookAlong(Vector3.zero, aim)
					* Vector3.new(
						mix(0.34, 0.1, tuck),
						mix(-0.24, -0.5, math.max(tuck, work * 0.5)),
						-0.86 + 0.34 * kick
					)
				)
				* size
	) * line

	-- Показывает патронташ: выносит ружьё вперёд одной правой, чтобы его не закрывали плечо и голова.
	gun += CFrame.lookAlong(Vector3.zero, flat.Unit) * Vector3.new(0.12, 0.3, -0.62) * (size * state.show)

	if fist > 0 then
		local side = (chest * rig.RightShoulder.c0).Position + Vector3.new(0.7, -0.12, 0.45) * size
		gun = gun:Lerp(CFrame.lookAlong(side, Vector3.new(0.72, 0.34, 0.6)), fist)
	end

	-- Подброшено: летит вверх и вертится через дуло вокруг своей середины, а руки ждут под ним.
	local loose = gun
	if state.toss > 0 and state.toss < 1 then
		local v = state.toss
		local high = 4 * v * (1 - v)
		loose = gun
				* CFrame.new(0, 0.1, -0.7)
				* CFrame.Angles(-math.pi * 2 * v, 0, 0)
				* CFrame.new(0, -0.1, 0.7)
			+ Vector3.new(0, 3.1 * high, -0.5 * high) * size
		gun += Vector3.new(0, 0.35 * high - 0.2 * smooth(0.85, 1, v) * (1 - v) * 6, 0) * size
	end

	-- Голова смотрит вдоль ствола, щекой к прикладу; на подброшенное ружьё и на патрон — глазами за ними.
	local gaze = CFrame.lookAlong(Vector3.zero, flat.Unit) * CFrame.Angles(0, 0, -0.16)
	if loose ~= gun then
		gaze *= CFrame.Angles(0.7 * math.sin(state.toss * math.pi), 0, 0)
	elseif state.show > 0 then
		gaze = gaze:Lerp(CFrame.Angles(-0.45, 0.35, 0), 0.8 * state.show)
	end
	-- Удар в землю — взгляд вниз, потом исподлобья на врага.
	gaze = gaze:Lerp(CFrame.Angles(-0.85, 0, 0), smooth(0.8, 1, fist))
	BodyRig.set(
		rig,
		out,
		"Neck",
		chest,
		gaze:Lerp(CFrame.Angles(-0.8, 0, 0), tuck) * CFrame.Angles(-0.3 * work, 0, 0)
	)

	-- Ноги: левая впереди, правая сзади; на колене правая ложится коленом на землю.
	for _, side in { "Left", "Right" } do
		local mine = side == "Right"
		local x = if mine then 0.55 else -0.5
		local z = if mine then mix(0.62, 1.05, crouch) else mix(-0.68, -0.72, crouch)
		local turn = if mine then mix(-0.75, -0.25, crouch) else -0.05
		local toe = if mine then -1.05 * crouch else 0
		local sole = Vector3.new(x, 0, z) * size + Vector3.new(0, ground, 0)
		if mine then
			sole += Vector3.new(0, 0.32 * crouch * size, 0)
		end
		local tucked = hips.Position
			+ Vector3.new(x * 0.7, -1.05, if mine then -0.15 else -0.5) * size
		BodyRig.leg(
			rig,
			out,
			character,
			side,
			hips,
			sole:Lerp(tucked, tuck),
			CFrame.Angles(0, turn * (1 - tuck), 0) * CFrame.Angles(mix(toe, -0.5, tuck), 0, 0),
			Vector3.new(x * 0.35, mix(0.25, -0.35 * (if mine then 1 else 0), crouch), -1)
		)
	end

	-- Руки: правая не отпускает рукоять, левая на перезарядке передёргивает затвор.
	local bolt = GunPose.bolt(state.reload)
	local reach = smooth(0.08, 0.26, state.reload) * (1 - smooth(0.7, 0.9, state.reload))
	local fore = Harpoon.Fore:Lerp(Harpoon.Handle + Vector3.new(0, 0, Harpoon.Pull * bolt), reach)
	-- Достаёт из-за спины: рука уже на рукояти, ружьё дугой через плечо идёт вперёд, левая ждёт его.
	local taken = loose
	local over = 1 - smooth(0.32, 1, state.draw)
	if over > 0 then
		local torso = BackGear.torso(character)
		local slot = chest * BackGear.gunSlot(if torso then torso.Size else Vector3.new(2, 1.9, 1))
		local arc = math.sin(over * math.pi)
		taken = gun:Lerp(slot, over) + Vector3.new(0.45, 0.75, 0) * arc * size
	end
	BodyRig.arm(
		rig,
		out,
		"Right",
		right,
		chest,
		(if loose ~= gun then gun else taken) * Harpoon.Grip,
		aim:Lerp(taken.LookVector, over),
		Vector3.new(0.9, -0.9, 0.3):Lerp(Vector3.new(1, 0.7, -0.5), over)
	)
	-- Левая на это время опущена: иначе она лежит на цевье поперёк патронташа.
	local free = (chest * rig.LeftShoulder.c0).Position + Vector3.new(-0.42, -1.25, -0.1) * size
	local rest = (gun * fore):Lerp(free, state.show)
	local palm = aim:Lerp(Vector3.new(0, -1, -0.3).Unit, state.show)
	if fist > 0 then
		rest = rest:Lerp(Vector3.new(-0.42, 0.14, -0.98) * size + Vector3.new(0, ground, 0), fist)
		palm = palm:Lerp(-Vector3.yAxis, fist)
	end
	BodyRig.arm(
		rig,
		out,
		"Left",
		left,
		chest,
		rest,
		palm,
		Vector3.new(-0.7, -1, 0):Lerp(Vector3.new(-0.6, 0, 1), state.show)
	)
	return out, taken
end

return GunPose
