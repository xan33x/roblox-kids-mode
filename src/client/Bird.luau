--!strict
-- Скелет птицы: чайка и пеликан из art/harbor/birds.py. Здесь только позы: как согнуто крыло на подъёме,
-- как оно складывается на спине, как шея держит голову ровно, пока корпус качается и кренится.
-- Куда птица летит и на что смотрит, решает Controllers/Gulls. Те же углы проверены рендерами:
-- art/harbor/bird_poses.py, листы — art/harbor/renders/bird_*_poses.jpg.
-- Углы в градусах, оси модели: x — вправо, y — вверх, клюв смотрит в −z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)

local Bird = {}

local LIFT = 4 -- «щит» сложенных крыльев лежит в модели на столько выше спины (birds.py)

-- Крыло: fold — сложено на спине (0…1), flex — согнуто в локте и кисти, up — подъём плеча,
-- twist — передний край вверх, bend — кисть вверх, sweep — всё крыло вперёд, fan — раскрыты ли пальцы.
export type Wing = {
	fold: number,
	flex: number,
	up: number,
	twist: number,
	bend: number,
	sweep: number,
	fan: number,
}

export type Shape = {
	model: string,
	neck: { string },
	rest: { number }, -- поворот плеча, предплечья и кисти в развёрнутом крыле
	T: { number }, -- повороты перьев: плечевые, второстепенные, первостепенные
	S: { number },
	P: { number },
	shutS: { number }, -- они же в сложенном крыле
	sink: Vector3, -- сложенное крыло прижимается к боку
	leg: Vector3,
	shin: Vector3,
	shank: Vector3,
	sole: number, -- от щиколотки до земли
	lean: number, -- наклон корпуса у сидящей
	fly: { number }, -- наклоны звеньев шеи относительно горизонта: в полёте, перед посадкой, сидя
	flare: { number },
	sit: { number },
	preen: { number }, -- клюв в спине: чистит перья, а ночью так спит
	preenYaw: { number },
}

local function turnOf(a: Vector3, b: Vector3): number
	return math.deg(math.atan2(a.Z - b.Z, b.X - a.X))
end

local function arm(points: { Vector3 }): { number }
	return {
		turnOf(points[1], points[2]),
		turnOf(points[2], points[3]),
		turnOf(points[3], points[4]),
	}
end

local SHUT = { -86, 92, -92 }
local SHUT_ROLL = -98
local SHUT_T = -98
local SHUT_P = { -101, -101.5, -102, -102.5, -103, -103.5, -104 }

local SHAPES: { [string]: Shape } = {
	gull = {
		model = "bird_gull",
		neck = { "Neck1", "Neck2", "Head" },
		rest = arm({
			Vector3.new(0.16, 0.12, -0.30),
			Vector3.new(0.62, 0.16, -0.17),
			Vector3.new(1.22, 0.19, -0.44),
			Vector3.new(1.62, 0.17, -0.31),
		}),
		T = { -92, -91, -90 },
		S = { -89, -88, -87, -86, -84 },
		P = { -80, -69, -57, -45, -34, -24, -15 },
		shutS = { -106, -106, -105, -104, -103 },
		sink = Vector3.new(-0.055, -0.16, 0.21),
		leg = Vector3.new(0.115, -0.19, 0.06),
		shin = Vector3.new(0, -0.23, 0.095),
		shank = Vector3.new(0, -0.235, -0.095),
		sole = 0.025,
		lean = 14,
		fly = { -14, -22, 2 },
		flare = { 30, 16, 2 },
		sit = { 40, 50, 0 },
		preen = { 62, 70, -48 },
		preenYaw = { 40, 95, 160 },
	},
	pelican = {
		model = "bird_pelican",
		neck = { "Neck1", "Neck2", "Neck3", "Neck4", "Head" },
		rest = arm({
			Vector3.new(0.27, 0.20, -0.46),
			Vector3.new(1.05, 0.27, -0.18),
			Vector3.new(1.98, 0.33, -0.62),
			Vector3.new(2.52, 0.30, -0.42),
		}),
		T = { -93, -92, -91 },
		S = { -90, -89, -88, -87, -86, -84 },
		P = { -82, -70, -57, -44, -31, -19, -8 },
		shutS = { -108, -108, -107, -106, -105, -104 },
		sink = Vector3.new(-0.11, -0.20, 0.30),
		leg = Vector3.new(0.19, -0.29, 0.16),
		shin = Vector3.new(0, -0.27, 0.11),
		shank = Vector3.new(0, -0.27, -0.11),
		sole = 0.04,
		lean = 30,
		fly = { 96, 130, 74, 0, 4 },
		flare = { 72, 82, 42, 2, -8 },
		sit = { 78, 100, 66, 26, -26 },
		preen = { 88, 112, 100, 70, -58 },
		preenYaw = { 15, 45, 80, 120, 165 },
	},
}

Bird.SHAPES = SHAPES

local ORDER = Enum.RotationOrder.ZXY
local rad = math.rad

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Rz · Rx · Ry
local function turn(y: number, x: number, z: number): CFrame
	return CFrame.fromEulerAngles(rad(x), rad(y), rad(z), ORDER)
end

-- Где подошва относительно середины корпуса, если корпус наклонён на lean, а ноги присели на crouch.
function Bird.foot(shape: Shape, lean: number, crouch: number): Vector3
	local hip = CFrame.Angles(rad(lean), 0, 0) * (shape.leg * Vector3.new(0, 1, 1))
	local knee = CFrame.Angles(rad(-crouch), 0, 0) * shape.shin
	local ankle = CFrame.Angles(rad(crouch), 0, 0) * shape.shank
	return hip + knee + ankle - Vector3.new(0, shape.sole, 0)
end

type Joint = { bone: Bone, rest: CFrame, back: CFrame }
type WingBones = {
	k: number,
	arm: { Joint },
	T: { Joint },
	S: { Joint },
	P: { Joint },
	last: { number },
}

export type Rig = {
	shape: Shape,
	part: MeshPart,
	seat: CFrame, -- положение детали относительно середины корпуса
	wings: (w: Wing) -> (),
	neck: (lean: number, pitch: { number }, yaw: { number }, roll: number, jaw: number) -> (),
	legs: (lean: number, crouch: number, tuck: number, toes: number, reach: number) -> (),
	tail: (pitch: number, spread: number) -> (),
}

function Bird.new(kind: string, parent: Instance): Rig?
	local shape: Shape = SHAPES[kind]
	local info = ModelInfo[shape.model]
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local models = shared and shared:FindFirstChild("Models")
	local folder = models and info and models:FindFirstChild(info.category)
	local source = folder and folder:FindFirstChild(shape.model)
	if not source then
		return nil
	end
	local copy = source:Clone()
	local found = if copy:IsA("MeshPart")
		then copy
		else copy:FindFirstChildWhichIsA("MeshPart", true)
	if not found then
		copy:Destroy()
		return nil
	end
	local part: MeshPart = found
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Name = kind
	-- Модель приходит из GLB повёрнутой на пол-оборота, а её середина — не середина корпуса.
	local seat = CFrame.new(info.center) * CFrame.Angles(0, math.pi, 0)
	part.CFrame = seat
	part.Parent = parent
	if copy ~= part then
		copy:Destroy()
	end

	local bones: { [string]: Joint } = {}
	for _, inst in part:GetDescendants() do
		if inst:IsA("Bone") then
			local rest = inst.WorldCFrame.Rotation
			bones[inst.Name] = { bone = inst, rest = rest, back = rest:Inverse() }
		end
	end
	local function set(joint: Joint, move: CFrame)
		joint.bone.Transform = joint.back * move * joint.rest
	end
	local function shift(joint: Joint, move: CFrame, by: Vector3)
		joint.bone.Transform = joint.back * (CFrame.new(by) * move) * joint.rest
	end
	local function row(letter: string, count: number, side: string): { Joint }
		local list = {}
		for i = 1, count do
			table.insert(list, bones[letter .. i .. side])
		end
		return list
	end
	local sides: { WingBones } = {}
	for _, side in { "R", "L" } do
		table.insert(sides, {
			k = if side == "R" then 1 else -1,
			arm = { bones["Arm" .. side], bones["Fore" .. side], bones["Hand" .. side] },
			T = row("T", #shape.T, side),
			S = row("S", #shape.S, side),
			P = row("P", #shape.P, side),
			last = {} :: { number },
		})
	end
	local neckBones: { Joint } = {}
	for _, name in shape.neck do
		table.insert(neckBones, bones[name])
	end
	local tails: { Joint } = {}
	for i = 1, 6 do
		table.insert(tails, bones["Tail" .. i])
	end
	local shut = -1

	local rig: Rig
	rig = {
		shape = shape,
		part = part,
		seat = seat,
		wings = function(w: Wing)
			-- Крыло сперва складывается в своей плоскости и только потом прижимается к боку: иначе
			-- на полпути оно висело бы вниз, сквозь то, на чём птица стоит.
			local fold = smooth(0, 0.72, w.fold)
			local press = smooth(0.42, 1, w.fold)
			local open, free = 1 - fold, 1 - press
			for _, wing in sides do
				-- У сидящей птицы крылья не меняются: 34 кости не трогаем.
				local now = { w.fold, w.flex, w.up, w.twist, w.bend, w.sweep, w.fan }
				local same = #wing.last == 7
				for i, value in now do
					if w.fold > 0.999 and i > 1 then
						break
					end
					if not same or math.abs(wing.last[i] - value) > 0.002 then
						same = false
						break
					end
				end
				if same then
					continue
				end
				wing.last = now
				local k, rest = wing.k, shape.rest
				-- Полусогнутое крыло: плечо назад, предплечье вперёд, кисть назад.
				local bent = { rest[1] - 26 * w.flex, rest[2] + 24 * w.flex, rest[3] - 34 * w.flex }
				local move = {}
				for i = 1, 3 do
					move[i] = bent[i] + (SHUT[i] - bent[i]) * fold + w.sweep * open - rest[i]
				end
				shift(
					wing.arm[1],
					turn(move[1] * k, w.twist * open, (w.up * free + SHUT_ROLL * press) * k),
					shape.sink * Vector3.new(k, 1, 1) * press
				)
				set(wing.arm[2], turn((move[2] - move[1]) * k, 0, 0))
				set(wing.arm[3], turn((move[3] - move[2]) * k, 0, w.bend * open * k))
				-- Перья почти не поворачиваются вслед за звеном: веер складывается сам.
				for n, joint in wing.T do
					local yaw = shape.T[n]
					local aim = (yaw + (bent[1] - rest[1]) * 0.1) * open + SHUT_T * fold
					set(joint, turn((aim - yaw - move[1]) * k, 0, 0))
				end
				for n, joint in wing.S do
					local yaw = shape.S[n]
					local aim = (yaw + (bent[2] - rest[2]) * 0.12) * open + shape.shutS[n] * fold
					set(joint, turn((aim - yaw - move[2]) * k, 0, 0))
				end
				for n, joint in wing.P do
					local yaw = shape.P[n]
					local aim = (yaw + (bent[3] - rest[3]) * 0.62) * open + SHUT_P[n] * fold
					aim += (1 - w.fan) * (-60 - aim) * 0.35 * open
					set(
						joint,
						turn((aim - yaw - move[3]) * k, 0, w.bend * 0.12 * (n - 1) * open * k)
					)
				end
			end
			-- Кроющие перья сложенного крыла: в полёте они схлопнуты внутрь корпуса.
			local cover = smooth(0.8, 1, w.fold)
			if math.abs(cover - shut) > 0.002 then
				shut = cover
				local a = 90 * (1 - cover)
				local down = Vector3.new(0, -LIFT, 0)
				shift(bones.ShieldA, turn(0, 0, a), down)
				shift(bones.ShieldB, turn(0, 0, -a), down)
			end
		end,
		-- Наклоны и повороты звеньев заданы относительно горизонта, а не корпуса.
		neck = function(
			lean: number,
			pitch: { number },
			yaw: { number },
			roll: number,
			jaw: number
		)
			local before = CFrame.Angles(rad(lean), 0, 0)
			local count = #neckBones
			for i, joint in neckBones do
				local now = CFrame.fromEulerAngles(
					rad(pitch[i]),
					rad(yaw[i]),
					rad(roll * i / count),
					Enum.RotationOrder.YXZ
				)
				set(joint, before:Inverse() * now)
				before = now
			end
			set(bones.Jaw, CFrame.Angles(rad(-jaw), 0, 0))
		end,
		-- tuck — поджаты под хвост, reach — вытянуты вперёд, toes — пальцы вверх.
		legs = function(lean: number, crouch: number, tuck: number, toes: number, reach: number)
			local down = 1 - tuck
			local a = CFrame.Angles(rad((-lean - crouch) * down - 62 * tuck + reach), 0, 0)
			local b = CFrame.Angles(rad(2 * crouch * down - 46 * tuck - reach * 0.3), 0, 0)
			local c = CFrame.Angles(rad(-crouch * down - 62 * tuck + toes), 0, 0)
			set(bones.LegR, a)
			set(bones.LegL, a)
			set(bones.ShankR, b)
			set(bones.ShankL, b)
			set(bones.FootR, c)
			set(bones.FootL, c)
		end,
		tail = function(pitch: number, spread: number)
			set(bones.Tail, CFrame.Angles(rad(pitch), 0, 0))
			for i, joint in tails do
				set(joint, CFrame.Angles(0, rad((3.5 - i) * spread), 0))
			end
		end,
	}
	return rig
end

return Bird
