--!strict
-- Птицы над пирсом: чайки и пеликаны. Машут, планируют, кренятся в поворотах, ныряют за рыбой,
-- садятся на столбики (тег BirdPerch) и взлетают, когда рядом игрок. Только на клиенте.
-- Скалы и берег облетают: смотрят вперёд сферой (rocky) и сворачивают к открытой воде.
-- Модели — art/harbor/creatures.py: корпус, крыло, кисть крыла и сидящая птица. Нет кисти —
-- крыло целиком, нет моделей вовсе — простые фигуры, такие птицы только летают.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local SeaFx = require(script.Parent.Parent.SeaFx)
local Skins = require(ReplicatedStorage.Shared.Skins)

local Gulls = {}

local RANGE = 420 -- дальше камеры птиц не двигаем
local SCARE = 13 -- ближе игрока сидящая птица не терпит
local WATER = Config.Harbor.WaterLevel
local OPEN = Vector3.new(0, 26, 56) -- середина залива: отсюда до скал далеко
local GIRTH, AHEAD = 2.2, 26 -- радиус птицы с крыльями и насколько вперёд она смотрит
local LOOK = 0.15 -- секунд между взглядами
local FLIP = CFrame.Angles(0, 0, math.pi) -- левое крыло — это правое, повёрнутое вокруг оси полёта

type Kind = {
	name: string,
	count: number,
	scale: number,
	shoulder: Vector3,
	wing: number, -- длина плечевой части: здесь крепится кисть
	speed: number, -- студов в секунду
	beat: number, -- взмахи, радиан в секунду
	dives: number, -- доля полётов, которые кончаются нырком
}
local KINDS: { Kind } = {
	{
		name = "gull",
		count = 7,
		scale = 1.5,
		shoulder = Vector3.new(0.2, 0.12, -0.15),
		wing = 1.2,
		speed = 15,
		beat = 11,
		dives = 0.16,
	},
	{
		name = "pelican",
		count = 2,
		scale = 1.3,
		shoulder = Vector3.new(0.36, 0.2, -0.25),
		wing = 2.1,
		speed = 13,
		beat = 6.5,
		dives = 0.3,
	},
}

-- Все детали всех птиц двигаются одним вызовом BulkMoveTo.
local moved: { BasePart }, frames: { CFrame } = {}, {}

type Limb = { root: Instance, parts: { BasePart }, offsets: { CFrame } }
type Leg = { a: Vector3, b: Vector3, c: Vector3, d: Vector3, long: number, t: number }
type Mode = "cruise" | "dive" | "climb" | "land" | "sit"
type Bird = {
	kind: Kind,
	body: Limb,
	right: Limb,
	left: Limb,
	rightTip: Limb?,
	leftTip: Limb?,
	sit: Limb?,
	mode: Mode,
	at: Vector3,
	yaw: number,
	pitch: number,
	bank: number,
	turning: number, -- скорость поворота, радиан в секунду
	goal: Vector3,
	timer: number,
	leg: Leg?,
	perch: BasePart?,
	beat: number, -- фаза взмаха
	effort: number, -- 0 — планирует, 1 — машет в полную силу
	flapping: number, -- сколько ещё секунд машет (меньше нуля — планирует)
	fold: number, -- крылья отведены назад: нырок
	glance: number, -- куда повёрнута сидящая птица
	look: number, -- через сколько снова смотреть вперёд
	dodge: number, -- куда сворачивает от скалы: −1, 0 или 1
}

local function move(limb: Limb, frame: CFrame)
	for i, part in limb.parts do
		table.insert(moved, part)
		table.insert(frames, frame * limb.offsets[i])
	end
end

local function skin(name: string, parent: Instance, scale: number): Limb?
	local model = Skins.place(name, CFrame.identity, parent, scale)
	if not model then
		return nil
	end
	local parts: { BasePart }, offsets: { CFrame } = {}, {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CastShadow = false
			table.insert(parts, inst)
			table.insert(offsets, inst.CFrame)
		end
	end
	return { root = model, parts = parts, offsets = offsets }
end

local function sketch(size: Vector3, color: Color3, offset: CFrame, parent: Instance): Limb
	local part = Instance.new("Part")
	part.Size = size
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = parent
	return { root = part, parts = { part }, offsets = { offset } }
end

local function curve(leg: Leg, t: number): Vector3
	local k = 1 - t
	return leg.a * (k * k * k)
		+ leg.b * (3 * k * k * t)
		+ leg.c * (3 * k * t * t)
		+ leg.d * (t * t * t)
end

local function slope(leg: Leg, t: number): Vector3
	local k = 1 - t
	return (leg.b - leg.a) * (3 * k * k)
		+ (leg.c - leg.b) * (6 * k * t)
		+ (leg.d - leg.c) * (3 * t * t)
end

local function angle(value: number): number
	return (value + math.pi) % (2 * math.pi) - math.pi
end

-- Плавно тянет значение к цели одинаково при любой частоте кадров.
local function ease(from: number, to: number, rate: number, dt: number): number
	return to + (from - to) * math.exp(-rate * dt)
end

local rng = Random.new()

local function heading(bird: Bird): Vector3
	local flat = math.cos(bird.pitch)
	return Vector3.new(-math.sin(bird.yaw) * flat, math.sin(bird.pitch), -math.cos(bird.yaw) * flat)
end

-- Скалы и рельеф. Стены мира невидимы, и птицам они не мешают, поэтому список — только камни.
local rocks = RaycastParams.new()
rocks.FilterType = Enum.RaycastFilterType.Include
rocks.IgnoreWater = true
local crags: { Instance } = { workspace.Terrain }

local function rocky(from: Vector3, to: Vector3): boolean
	local way = to - from
	return way.Magnitude > 0.1 and workspace:Spherecast(from, GIRTH, way, rocks) ~= nil
end

-- Новая цель над заливом; ниже 13 студов не летают: там пирс, лодки и люди.
local function wander(bird: Bird)
	bird.mode = "cruise"
	bird.goal = OPEN
	for _ = 1, 8 do
		local goal =
			Vector3.new(rng:NextNumber(-84, 84), rng:NextNumber(14, 40), rng:NextNumber(10, 116))
		if not rocky(bird.at, goal) then
			bird.goal = goal
			break
		end
	end
	bird.timer = rng:NextNumber(5, 11)
end

local function leg(bird: Bird, c: Vector3, d: Vector3, speed: number): Leg
	local span = (d - bird.at).Magnitude
	return {
		a = bird.at,
		b = bird.at + heading(bird) * span * 0.35,
		c = c,
		d = d,
		long = math.max(0.7, span * 1.1 / speed),
		t = 0,
	}
end

local function show(bird: Bird, sitting: boolean, folder: Instance)
	for _, limb in { bird.body, bird.right, bird.left, bird.rightTip, bird.leftTip } :: { any } do
		if limb then
			limb.root.Parent = if sitting then nil else folder
		end
	end
	if bird.sit then
		bird.sit.root.Parent = if sitting then folder else nil
	end
end

function Gulls.start()
	local folder = Instance.new("Folder")
	folder.Name = "Gulls"
	folder.Parent = workspace

	local white, grey = Color3.fromRGB(248, 248, 246), Color3.fromRGB(176, 186, 198)
	local birds: { Bird } = {}
	for _, kind in KINDS do
		-- Пеликаны бывают только моделями, вместо них добавляются чайки-наброски.
		local real = Skins.has(kind.name .. "_body")
		if not real and kind.name ~= "gull" then
			continue
		end
		for _ = 1, kind.count do
			local k = kind.scale
			local function wing(): Limb
				return skin(kind.name .. "_wing", folder, k)
					or sketch(
						Vector3.new(2.5, 0.12, 0.75) * k,
						grey,
						CFrame.new(1.25 * k, 0, 0),
						folder
					)
			end
			local bird: Bird = {
				kind = kind,
				body = skin(kind.name .. "_body", folder, k)
					or sketch(Vector3.new(0.6, 0.6, 2.4) * k, white, CFrame.identity, folder),
				right = wing(),
				left = wing(),
				rightTip = skin(kind.name .. "_wing_tip", folder, k),
				leftTip = skin(kind.name .. "_wing_tip", folder, k),
				sit = skin(kind.name .. "_sit", folder, k),
				mode = "cruise",
				at = Vector3.new(
					rng:NextNumber(-90, 90),
					rng:NextNumber(16, 38),
					rng:NextNumber(15, 110)
				),
				yaw = rng:NextNumber(-math.pi, math.pi),
				pitch = 0,
				bank = 0,
				turning = 0,
				goal = Vector3.zero,
				timer = 0,
				leg = nil,
				perch = nil,
				beat = rng:NextNumber(0, 6),
				effort = 1,
				flapping = rng:NextNumber(-2, 2),
				fold = 0,
				glance = 0,
				look = rng:NextNumber(0, LOOK),
				dodge = 0,
			}
			show(bird, false, folder)
			wander(bird)
			table.insert(birds, bird)
		end
	end

	local function addCrag(inst: Instance)
		table.insert(crags, inst)
		rocks.FilterDescendantsInstances = crags
	end
	rocks.FilterDescendantsInstances = crags
	for _, inst in CollectionService:GetTagged("Crag") do
		addCrag(inst)
	end
	CollectionService:GetInstanceAddedSignal("Crag"):Connect(addCrag)

	-- Столбики: список обновляется сам, когда мир догружается.
	local perches: { BasePart } = {}
	local function addPerch(inst: Instance)
		if inst:IsA("BasePart") then
			table.insert(perches, inst)
		end
	end
	for _, inst in CollectionService:GetTagged("BirdPerch") do
		addPerch(inst)
	end
	CollectionService:GetInstanceAddedSignal("BirdPerch"):Connect(addPerch)
	CollectionService:GetInstanceRemovedSignal("BirdPerch"):Connect(function(inst)
		local i = table.find(perches, inst :: BasePart)
		if i then
			table.remove(perches, i)
		end
	end)

	local people: { Vector3 } = {}
	local function crowded(at: Vector3): boolean
		for _, one in people do
			if (one - at).Magnitude < SCARE then
				return true
			end
		end
		return false
	end
	local function freePerch(): BasePart?
		if #perches == 0 then
			return nil
		end
		local perch = perches[rng:NextInteger(1, #perches)]
		-- В гнездо на скале тянет чаще, чем на случайный столбик.
		if rng:NextNumber() < 0.3 then
			for _, one in perches do
				if one:GetAttribute("Nest") then
					perch = one
					break
				end
			end
		end
		for _, bird in birds do
			if bird.perch == perch then
				return nil
			end
		end
		return if crowded(perch.Position) then nil else perch
	end

	-- Первые секунды: пара птиц уже сидит на своих местах.
	task.delay(3, function()
		for i = 2, #birds, 3 do
			local perch = freePerch()
			local bird = birds[i]
			if perch and bird.sit and bird.mode == "cruise" then
				bird.perch, bird.mode, bird.timer = perch, "sit", rng:NextNumber(12, 40)
				bird.at = perch.Position
				show(bird, true, folder)
			end
		end
	end)

	local function decide(bird: Bird)
		local dice = rng:NextNumber()
		local kind = bird.kind
		if dice < kind.dives and bird.at.Z > 34 then
			-- Нырок: вперёд по ходу и вниз к воде, потом свеча вверх.
			local ahead = heading(bird) * Vector3.new(1, 0, 1)
			local spot = bird.at + ahead.Unit * (bird.at.Y * 0.9 + 8)
			-- Не на берег, не в скалы и не туда, куда падают крючки.
			local hook = Vector3.new(Config.Harbor.Cast.X, 0, Config.Harbor.Cast.LandZ)
			if
				spot.Z > 36
				and math.abs(spot.X) < 105
				and (spot * Vector3.new(1, 0, 1) - hook).Magnitude > 22
				-- После нырка птица уходит вперёд и вверх: там тоже должно быть чисто.
				and not rocky(bird.at, Vector3.new(spot.X, WATER + 4, spot.Z))
				and not rocky(
					Vector3.new(spot.X, WATER + 4, spot.Z),
					Vector3.new(spot.X, WATER + 18, spot.Z) + ahead.Unit * 34
				)
			then
				local water = Vector3.new(spot.X, WATER + 0.6, spot.Z)
				bird.mode = "dive"
				bird.leg = leg(bird, water + Vector3.new(0, 9, 0) - ahead.Unit * 5, water, 25)
				return
			end
		elseif dice < kind.dives + 0.24 and bird.sit then
			local perch = freePerch()
			if perch then
				local spot = perch.Position
				local ahead = (spot - bird.at) * Vector3.new(1, 0, 1)
				ahead = if ahead.Magnitude > 1 then ahead.Unit else Vector3.zAxis
				if perch:GetAttribute("Nest") then
					-- К гнезду — только со стороны воды: сзади и сбоку скала.
					ahead = ((spot - OPEN) * Vector3.new(1, 0, 1)).Unit
				end
				local gate = spot + Vector3.new(0, 6, 0) - ahead * 10
				if not rocky(bird.at, gate) and not rocky(gate, spot + Vector3.new(0, 3.4, 0)) then
					bird.mode, bird.perch = "land", perch
					bird.leg = leg(bird, gate, spot + Vector3.new(0, 0.5, 0), kind.speed * 0.85)
					return
				end
			end
		end
		wander(bird)
	end

	-- Куда взлетать: от игрока и к открытой воде, но туда, где весь подъём свободен от скал.
	local function escape(from: Vector3): Vector3
		local sea = (OPEN - from) * Vector3.new(1, 0, 1)
		sea = if sea.Magnitude > 1 then sea.Unit else Vector3.zAxis
		local fear = Vector3.zero
		for _, one in people do
			local gap = (from - one) * Vector3.new(1, 0, 1)
			if gap.Magnitude < SCARE * 1.5 and gap.Magnitude > 0.5 then
				fear = gap.Unit
			end
		end
		local best, bestScore = sea, -math.huge
		for i = 0, 15 do
			local a = i / 16 * 2 * math.pi
			local way = Vector3.new(math.cos(a), 0, math.sin(a))
			local score = way:Dot(sea) + way:Dot(fear) * 0.8
			if score > bestScore then
				local low = from + Vector3.new(0, 3, 0)
				local high = from + way * 24 + Vector3.new(0, 13, 0)
				if not rocky(low, high) and not rocky(high, high + way * 30) then
					best, bestScore = way, score
				end
			end
		end
		return best
	end

	local function takeOff(bird: Bird)
		local perch = bird.perch
		if perch then
			bird.at = perch.Position + Vector3.new(0, 0.6, 0)
		end
		local away = escape(bird.at)
		bird.perch = nil
		bird.yaw, bird.pitch = math.atan2(-away.X, -away.Z), 0.7
		bird.mode = "climb"
		bird.leg = leg(
			bird,
			bird.at + away * 12 + Vector3.new(0, 9, 0),
			bird.at + away * 24 + Vector3.new(0, 13, 0),
			bird.kind.speed * 1.15
		)
		bird.flapping = 3
		show(bird, false, folder)
	end

	local function follow(bird: Bird, path: Leg, dt: number)
		path.t = math.min(1, path.t + dt / path.long)
		local before = bird.yaw
		bird.at = curve(path, path.t)
		local dir = slope(path, path.t)
		if dir.Magnitude > 0.01 then
			dir = dir.Unit
			if Vector3.new(dir.X, 0, dir.Z).Magnitude > 0.05 then
				bird.yaw = math.atan2(-dir.X, -dir.Z)
			end
			bird.pitch = ease(bird.pitch, math.asin(math.clamp(dir.Y, -1, 1)), 9, dt)
		end
		bird.turning =
			ease(bird.turning, math.clamp(angle(bird.yaw - before) / dt, -1.4, 1.4), 5, dt)
		if path.t < 1 then
			return
		end
		bird.leg = nil
		if bird.mode == "dive" then
			SeaFx.splash(Vector3.new(bird.at.X, WATER, bird.at.Z), 0.8)
			local ahead = Vector3.new(-math.sin(bird.yaw), 0, -math.cos(bird.yaw))
			bird.pitch = 0.4
			bird.mode = "climb"
			bird.leg = leg(
				bird,
				bird.at + ahead * 14 + Vector3.new(0, 5, 0),
				bird.at + ahead * 24 + Vector3.new(0, 15, 0),
				bird.kind.speed * 1.2
			)
			bird.flapping = 3
		elseif bird.mode == "land" then
			bird.mode, bird.timer = "sit", rng:NextNumber(14, 45)
			if bird.perch and bird.perch:GetAttribute("Nest") then
				bird.timer += 20
			end
			bird.pitch, bird.bank, bird.turning = 0, 0, 0
			bird.glance = bird.yaw
			show(bird, true, folder)
		else
			wander(bird)
		end
	end

	local function cruise(bird: Bird, dt: number)
		bird.timer -= dt
		local way = bird.goal - bird.at
		if way.Magnitude < 12 or bird.timer < 0 then
			decide(bird)
			return
		end
		local turn = angle(math.atan2(-way.X, -way.Z) - bird.yaw)
		bird.look -= dt
		if bird.look < 0 then
			bird.look = LOOK
			local flat = heading(bird) * Vector3.new(1, 0, 1)
			if not rocky(bird.at, bird.at + flat.Unit * AHEAD) then
				bird.dodge = 0
			elseif bird.dodge == 0 then
				-- Скала впереди: дальше летим к середине залива, туда и поворот.
				bird.goal, bird.timer = OPEN, 6
				local home = OPEN - bird.at
				bird.dodge = if angle(math.atan2(-home.X, -home.Z) - bird.yaw) > 0 then 1 else -1
			end
		end
		if bird.dodge ~= 0 then
			bird.turning = ease(bird.turning, bird.dodge * 1.9, 6, dt)
		else
			bird.turning = ease(bird.turning, math.clamp(turn * 1.1, -0.95, 0.95), 2.2, dt)
		end
		bird.yaw += bird.turning * dt
		local rise = math.clamp(way.Y / math.max(8, way.Magnitude) * 1.2, -0.34, 0.34)
		bird.pitch = ease(bird.pitch, rise, 1.6, dt)
		-- Вниз быстрее, вверх медленнее.
		bird.at += heading(bird) * bird.kind.speed * (1 - 0.55 * math.sin(bird.pitch)) * dt
	end

	local function pose(bird: Bird, dt: number)
		local kind = bird.kind
		bird.flapping -= dt
		if bird.flapping < -2.8 then
			bird.flapping = rng:NextNumber(0.8, 3)
		end
		local braking = bird.mode == "land" and bird.leg ~= nil and bird.leg.t > 0.72
		local power = if braking or bird.mode == "climb"
			then 1
			elseif bird.mode == "dive" then 0
			elseif bird.pitch > 0.1 then 0.85
			elseif bird.flapping > 0 then 0.75
			else 0
		bird.effort = ease(bird.effort, power, 3.5, dt)
		bird.fold = ease(bird.fold, if bird.mode == "dive" then 1 else 0, 5, dt)
		bird.bank = ease(bird.bank, math.clamp(bird.turning * 0.85, -0.85, 0.85), 5, dt)
		bird.beat += kind.beat * (0.55 + 0.45 * bird.effort) * dt

		-- Кисть отстаёт от плеча, а на подъёме крыла ещё и складывается.
		local wave = math.sin(bird.beat)
		local up = math.max(0, math.cos(bird.beat))
		local inner = 0.13 + wave * 0.6 * bird.effort + 0.35 * bird.fold
		local outer = -0.13
			+ (math.sin(bird.beat - 0.95) * 0.55 - up * 0.42) * bird.effort
			- 0.3 * bird.fold
		local sweep = 0.95 * bird.fold + 0.16 * up * bird.effort
		local flare = if braking then 0.55 else 0
		local body = CFrame.new(bird.at - Vector3.new(0, wave * 0.2 * bird.effort, 0))
			* CFrame.Angles(0, bird.yaw, 0)
			* CFrame.Angles(bird.pitch + flare, 0, 0)
			* CFrame.Angles(0, 0, bird.bank)
		local k = kind.scale
		local s = kind.shoulder * k
		move(bird.body, body)
		local right = body
			* CFrame.new(s)
			* CFrame.Angles(0, -sweep, 0)
			* CFrame.Angles(0, 0, inner)
		local left = body
			* CFrame.new(-s.X, s.Y, s.Z)
			* CFrame.Angles(0, sweep, 0)
			* CFrame.Angles(0, 0, -inner)
			* FLIP
		move(bird.right, right)
		move(bird.left, left)
		local wrist = CFrame.new(kind.wing * k, 0, 0)
		if bird.rightTip and bird.leftTip then
			move(
				bird.rightTip,
				right * wrist * CFrame.Angles(0, -sweep * 0.6, 0) * CFrame.Angles(0, 0, outer)
			)
			move(
				bird.leftTip,
				left * wrist * CFrame.Angles(0, -sweep * 0.6, 0) * CFrame.Angles(0, 0, -outer)
			)
		end
	end

	local nextLook = 0
	RunService.RenderStepped:Connect(function(step)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local dt = math.clamp(step, 0.001, 0.1)
		local eye = camera.CFrame.Position
		local now = os.clock()
		if now > nextLook then
			nextLook = now + 0.25
			table.clear(people)
			for _, player in Players:GetPlayers() do
				local character = player.Character
				if character then
					table.insert(people, character:GetPivot().Position)
				end
			end
		end
		table.clear(moved)
		table.clear(frames)
		for _, bird in birds do
			if (bird.at - eye).Magnitude > RANGE then
				continue
			end
			if bird.mode == "sit" then
				local perch = bird.perch
				bird.timer -= dt
				if
					not perch
					or not bird.sit
					or not perch:IsDescendantOf(workspace)
					or bird.timer < 0
					or crowded(perch.Position)
				then
					takeOff(bird)
				else
					bird.at = perch.Position
					if rng:NextNumber() < dt * 0.35 then
						bird.glance = bird.yaw + rng:NextNumber(-1, 1)
					end
					bird.yaw = ease(bird.yaw, bird.glance, 7, dt)
					-- Дышит и изредка кланяется.
					local nod = math.max(0, math.sin(now * 0.8 + bird.beat) - 0.93) * 3
					move(
						bird.sit,
						perch.CFrame
							* CFrame.Angles(0, bird.yaw, 0)
							* CFrame.Angles(-nod, 0, math.sin(now * 1.7 + bird.beat) * 0.02)
					)
					continue
				end
			end
			if bird.leg then
				follow(bird, bird.leg, dt)
			elseif bird.mode == "cruise" then
				cruise(bird, dt)
			end
			if bird.mode ~= "sit" then
				pose(bird, dt)
			end
		end
		if #moved > 0 then
			workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return Gulls
