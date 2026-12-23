--!strict
-- Живые рыбы. Сервер выбирает место, дорожку и повадку (Systems/AquariumDisplay, Shared/FishHabits)
-- и помечает рыбу тегом AquariumFish, а движение рисует клиент: пловцы ходят петлями и ложатся
-- в поворот, сидячие дышат и подпрыгивают на песке, ходоки гуляют по дну с остановками. Рыба над
-- головой игрока (тег CarriedFish) только машет хвостом. Сеть не нагружается; дальние не двигаются.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FishFx = require(script.Parent.Parent.FishFx)
local FishHabits = require(ReplicatedStorage.Shared.FishHabits)
local FishModel = require(ReplicatedStorage.Shared.FishModel)

local AquariumSwim = {
	veiled = false, -- идёт катсцена: рыбы над головами не светятся (Controllers/Cast)
}

local FX_DISTANCE = 90 -- дальше сияния и искр не видно, выключаем
local MAX_DISTANCE = 140 -- дальше камеры рыбы стоят на месте (раздел 3.5, производительность)
local HALF_RATE = 75 -- дальше этого хватает каждого второго кадра
local TURN = 2.4 -- радиан в секунду: так быстро поворачивается ходок

type Swimmer = {
	rig: FishModel.Rig,
	carried: boolean, -- рыбу несёт игрок, сама она не двигается
	fx: FishFx.Handle?, -- сияние редкости и искры мутации
	phase: number,
	odd: boolean, -- через кадр издалека: одни в чётный кадр, другие в нечётный
	move: string,
	style: string,
	tank: CFrame, -- середина бака на земле, вход в сторону −Z
	home: Vector3, -- где бак в мире: по ней считаем расстояние
	pose: CFrame,
	at: Vector3,
	yaw: number,
	lift: number, -- от опоры до точки поворота модели
	tall: number,
	long: number,
	dunes: boolean,
	-- Пловец: полуоси петли, размах по высоте, рисунок петли, скорость по кругу со знаком.
	wide: number,
	deep: number,
	rise: number,
	path: number,
	pace: number,
	wag: number,
	-- Ходок.
	way: { Vector3 },
	goal: number,
	spot: Vector3,
	heading: number,
	rest: number,
	stride: number,
}

-- Вызывать, когда рыба дошла с сервера целиком: до этого и кости, и место неизвестны.
local function settle(model: Model, swims: boolean): Swimmer
	local function read(name: string, default: any): any
		local value = model:GetAttribute(name)
		return if typeof(value) == typeof(default) then value else default
	end
	local lo: Vector3 = read("Lo", -Vector3.one)
	local hi: Vector3 = read("Hi", Vector3.one)
	local body = hi - lo
	local long = math.max(body.X, body.Z)
	local wide: number, deep: number = read("SwimX", 4), read("SwimZ", 3)
	local style: string = read("Style", "cruise")
	local tank: CFrame = read("Tank", model:GetPivot())
	-- Мелочь шустрая, гиганты плывут плавно.
	local speed = if style == "hover" then 0.8 else math.clamp(4.6 - long * 0.17, 2.2, 4.4)
	local way: { Vector3 } = {}
	for i = 1, 6 do
		local point = model:GetAttribute("Way" .. i)
		if typeof(point) == "Vector3" then
			table.insert(way, point)
		end
	end
	local move: string = read("Move", "swim")
	local rig = FishModel.rig(model)
	if swims and move ~= "swim" then
		-- Сидячих и ходоков кости хвоста сдвигали бы с места: ноги скользят по песку.
		rig.body = nil
		if move == "sit" or style ~= "step" then
			rig.tail = nil
		end
	end
	return {
		rig = rig,
		carried = not swims,
		fx = FishFx.attach(model, not swims, if swims then 0.6 else 1),
		phase = math.random() * math.pi * 2,
		odd = math.random() < 0.5,
		move = move,
		style = style,
		tank = tank,
		home = tank.Position,
		pose = read("Pose", CFrame.identity),
		at = read("At", way[1] or Vector3.new(0, FishHabits.FLOOR, 0)),
		yaw = read("Yaw", 0),
		lift = -lo.Y - 0.03 * body.Y, -- ступни чуть утоплены в песок
		tall = body.Y,
		long = long,
		dunes = read("Dunes", false),
		wide = wide,
		deep = deep,
		rise = read("SwimRise", 0.8),
		path = read("SwimPath", 1),
		pace = read("SwimDir", 1) * speed * (0.85 + 0.3 * math.random()) / ((wide + deep) / 2),
		wag = if style == "hover" then 0.55 else math.clamp(1.25 - long * 0.04, 0.6, 1.15),
		way = way,
		goal = 2,
		spot = way[1] or Vector3.zero,
		heading = math.random() * math.pi * 2,
		rest = math.random() * 3,
		stride = 0,
	}
end

-- Точка петли по углу a. Рисунки: овал, восьмёрка, овал с волной.
local function loop(s: Swimmer, a: number): Vector3
	local x, z
	if s.path == 2 then
		x, z = math.sin(a), math.sin(2 * a + 0.5) * 0.9
	elseif s.path == 3 then
		x, z = math.cos(a), math.sin(a) * 0.8 + math.sin(3 * a + s.phase) * 0.16
	else
		x, z = math.cos(a), math.sin(a)
	end
	local y = math.sin(a * 0.63 + s.phase) * 0.7 + math.sin(a * 1.7 + s.phase * 2) * 0.3
	return s.at + Vector3.new(x * s.wide, y * s.rise, z * s.deep)
end

local function swim(s: Swimmer, t: number): CFrame
	local a = t * s.pace + s.phase
	local ahead = if s.pace < 0 then -0.06 else 0.06
	local here, near, far = loop(s, a), loop(s, a + ahead), loop(s, a + 2 * ahead)
	local d1, d2 = near - here, far - near
	local yaw = math.atan2(-d1.X, -d1.Z)
	if s.style == "hover" then
		-- Висит стоймя и покачивается; медузу чуть подбрасывает на каждом толчке.
		local bob = math.sin(t * 1.6 + s.phase) * 0.22
		return CFrame.new(here + Vector3.new(0, bob, 0))
			* CFrame.fromOrientation(
				math.sin(t * 0.8 + s.phase) * 0.07,
				yaw,
				math.sin(t * 0.6) * 0.06
			)
	end
	-- Крен внутрь поворота: насколько курс уходит за один шаг вперёд.
	local turn = math.atan2(-d2.X, -d2.Z) - yaw
	turn = (turn + math.pi) % (2 * math.pi) - math.pi
	local bank = math.clamp(turn * 3.4, -0.5, 0.5)
	local flat = math.sqrt(d1.X * d1.X + d1.Z * d1.Z)
	local pitch = math.clamp(math.atan2(d1.Y, flat), -0.4, 0.4)
	return CFrame.new(here) * CFrame.fromOrientation(pitch, yaw, bank)
end

local function sit(s: Swimmer, t: number): CFrame
	local yaw, up = s.yaw, 0
	local lean = 0.014
	if s.style == "turn" or s.style == "hop" then
		-- Раз в несколько секунд — новый поворот; лягушка меняет его прыжком.
		local period = 8 + s.phase * 0.9
		local clock = t / period + s.phase
		local n, u = math.floor(clock), (clock % 1) * period
		local span = if s.style == "hop" then 0.55 else 1.8
		local k = math.clamp(u / span, 0, 1)
		local before, after = math.sin((n - 1) * 2.4) * 0.6, math.sin(n * 2.4) * 0.6
		yaw += before + (after - before) * k * k * (3 - 2 * k)
		if s.style == "hop" then
			up = 4 * k * (1 - k) * math.min(1.6, s.tall * 0.4)
			lean = 0.028
		end
	end
	local breath = t * 1.7 + s.phase
	return CFrame.new(s.at + Vector3.new(0, up, 0))
		* CFrame.fromOrientation(math.sin(breath) * lean, yaw, math.sin(breath * 0.6) * lean)
		* CFrame.new(0, s.lift, 0)
end

local function walk(s: Swimmer, t: number, dt: number): CFrame
	local goal = s.way[s.goal]
	local moving = false
	if s.rest > 0 then
		s.rest -= dt
	elseif goal then
		local to = goal - s.spot
		local left = Vector3.new(to.X, 0, to.Z).Magnitude
		if left < 0.15 then
			s.goal = s.goal % #s.way + 1
			s.rest = 1.2 + math.random() * 4
		else
			-- Краб смотрит вбок от дороги, остальные — вперёд.
			local course = math.atan2(-to.X, -to.Z) + (if s.style == "side" then math.pi / 2 else 0)
			local off = (course - s.heading + math.pi) % (2 * math.pi) - math.pi
			s.heading += math.clamp(off, -TURN * dt, TURN * dt)
			if math.abs(off) < 0.35 then
				local speed = math.clamp(1.1 + s.long * 0.12, 1.2, 2.4)
				if s.style == "crawl" then
					speed *= 0.4 + 0.6 * math.abs(math.sin(t * 1.6 + s.phase)) -- толчками
				end
				s.spot += Vector3.new(to.X, 0, to.Z).Unit * math.min(left, speed * dt)
			end
			moving = true
		end
	end
	if moving then
		s.stride += dt
	end
	local gait = s.stride * 8 + s.phase
	local up, roll = 0, 0
	if moving and s.style == "skip" then
		up = math.abs(math.sin(gait * 0.6)) * math.min(0.9, s.tall * 0.35)
	elseif moving and s.style ~= "crawl" then
		up = math.abs(math.sin(gait)) * 0.03 * s.tall
		roll = math.sin(gait) * 0.035
	end
	-- Тело ложится по склону: высота песка под носом и под хвостом.
	local x, z = s.spot.X, s.spot.Z
	local dx, dz = -math.sin(s.heading) * s.long * 0.35, -math.cos(s.heading) * s.long * 0.35
	local nose = FishHabits.floor(x + dx, z + dz, s.dunes)
	local rear = FishHabits.floor(x - dx, z - dz, s.dunes)
	local ground = math.max(FishHabits.floor(x, z, s.dunes), (nose + rear) / 2)
	local pitch = math.atan2(nose - rear, math.max(s.long * 0.7, 0.1))
	return CFrame.new(x, ground + up, z)
		* CFrame.fromOrientation(pitch, s.heading, roll)
		* CFrame.new(0, s.lift, 0)
end

function AquariumSwim.start()
	local waiting: { [Model]: boolean } = {} -- ещё в пути; значение — живёт ли в баке
	local swimmers: { [Model]: Swimmer } = {}

	local function add(inst: Instance, swims: boolean)
		if inst:IsA("Model") then
			waiting[inst] = swims
		end
	end
	local tags: { [string]: boolean } = { AquariumFish = true, CarriedFish = false }
	for tag, swims in tags do
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst, swims)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			add(inst, swims)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			if inst:IsA("Model") then
				waiting[inst] = nil
				swimmers[inst] = nil
			end
		end)
	end

	local even = false
	RunService.RenderStepped:Connect(function(dt)
		even = not even
		local eye = workspace.CurrentCamera.CFrame.Position
		local t = os.clock()
		for model, swims in waiting do
			if FishModel.arrived(model) then
				waiting[model] = nil
				swimmers[model] = settle(model, swims)
			end
		end
		for model, s in swimmers do
			local away = ((if s.carried then model:GetPivot().Position else s.home) - eye).Magnitude
			if s.fx then
				s.fx.enable(away < FX_DISTANCE and not (s.carried and AquariumSwim.veiled))
			end
			if away > MAX_DISTANCE then
				continue
			end
			local step = math.min(dt, 0.1)
			if away > HALF_RATE and not s.carried then
				if s.odd ~= even then
					continue
				end
				step *= 2
			end
			if s.carried then
				FishModel.animate(s.rig, t + s.phase)
				continue
			end
			FishModel.animate(s.rig, t * s.wag + s.phase)
			local place = if s.move == "sit"
				then sit(s, t)
				elseif s.move == "walk" then walk(s, t, step)
				else swim(s, t)
			model:PivotTo(s.tank * place * s.pose)
		end
	end)
end

return AquariumSwim
