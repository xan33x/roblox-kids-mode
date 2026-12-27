--!strict
-- Крабы на пляже, только на клиенте. Ходят боком, перебирают ногами, стоят и щёлкают клешнями; от
-- игрока убегают с поднятыми клешнями. На песке остаётся цепочка следов: у воды её быстро смывает.
-- Рывков нет нигде: разгон, торможение у цели, поворот и клешни ведут пружины, позы плавно
-- переходят одна в другую, а кадр считается каждый раз, когда рисуется экран.
-- Части — art/harbor/details.py: корпус, клешня, её верхний палец (он же плечо) и нога.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Beach = require(ReplicatedStorage.Shared.Beach)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Parent.Ui)

local Crab = {}

local TRACK = "rbxassetid://79106077282953" -- art/harbor/shore.py, crab_track
local RANGE = 140 -- дальше камеры стоят
local SNAP = 0.62 -- секунд длится один щелчок
local WALK, RUN = 2.6, 8.5 -- студов в секунду
local SCARE = 8
local STRIDE = 1.25 -- длина одного отпечатка
local TRACKS = 26 -- отпечатков у краба, дальше стирается самый старый
local DRY, WASHED = 45, 9 -- секунд живёт след: на сухом песке и у воды
local SURF = -8 -- ближе к воде след смывает

-- Где гуляет: { от x, до x, от z, до z, масштаб }.
local HOMES = {
	{ -62, -40, -9.5, -4.5, 1.15 },
	{ 49, 68, -10, -4.5, 1 },
}

type Spring = { at: number, speed: number }
type Piece = { part: BasePart, offset: CFrame }
type Track = { part: Part, decal: Decal, age: number, life: number }
type Walker = {
	home: { number },
	scale: number,
	x: number,
	z: number,
	goalX: number,
	goalZ: number,
	yaw: number,
	speed: number,
	wait: number,
	gait: number, -- фаза шага
	alarm: number, -- 0 — спокоен, 1 — напуган
	snap: number, -- до следующего щелчка
	clicks: number, -- сколько щелчков в нынешней серии осталось
	spin: number, -- скорость поворота, радиан в секунду
	raise: Spring, -- клешни подняты
	fear: Spring, -- тот же испуг, но плавный: по нему ставится поза
	arm: { Spring }, -- медленное покачивание каждой руки
	since: number, -- студов от прошлого следа
	body: Piece,
	legs: { Piece },
	arms: { Piece },
	claws: { Piece },
	pincers: { Piece },
	tracks: { Track },
	next: number,
}

local rng = Random.new()
local moved: { BasePart }, frames: { CFrame } = {}, {}

-- Пружина без раскачки: плавно трогается и плавно встаёт. rate — насколько быстро догоняет.
local function pull(spring: Spring, goal: number, rate: number, dt: number): number
	local e = math.exp(-rate * dt)
	local gap = spring.at - goal
	local push = (spring.speed + rate * gap) * dt
	spring.speed = (spring.speed - rate * push) * e
	spring.at = goal + (gap + push) * e
	return spring.at
end

local function ease(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Деталь модели и её место от нулевой точки. stretch растягивает: из пальца выходит плечо.
local function piece(name: string, scale: number, folder: Folder, stretch: Vector3?): Piece?
	local model = Skins.place(name, CFrame.identity, folder, scale)
	local part = if model then model:FindFirstChildWhichIsA("BasePart", true) else nil
	if not part then
		return nil
	end
	local offset = part.CFrame
	if stretch then
		-- Модель повёрнута на пол-оборота вокруг Y, поэтому растяжение по осям то же.
		part.Size *= stretch
		offset = CFrame.new(offset.Position * stretch) * offset.Rotation
	end
	return { part = part, offset = offset }
end

local function set(one: Piece, at: CFrame)
	table.insert(moved, one.part)
	table.insert(frames, at * one.offset)
end

local function make(home: { number }, folder: Folder): Walker?
	local k = home[5]
	local body = piece("crab_body", k, folder)
	if not body then
		return nil
	end
	local legs: { Piece }, arms: { Piece } = {}, {}
	local claws: { Piece }, pincers: { Piece } = {}, {}
	for i = 1, 8 do
		local leg = piece("crab_leg", k, folder)
		if leg then
			table.insert(legs, leg)
		end
		if i <= 2 then
			local arm = piece("crab_pincer", k, folder, Vector3.new(1.05, 1.05, 1))
			local claw = piece("crab_claw", k, folder)
			local pincer = piece("crab_pincer", k, folder)
			if arm and claw and pincer then
				table.insert(arms, arm)
				table.insert(claws, claw)
				table.insert(pincers, pincer)
			end
		end
	end
	if #legs < 8 or #claws < 2 then
		return nil
	end
	local tracks: { Track } = {}
	for _ = 1, TRACKS do
		local part = Ui.new("Part", {
			Name = "CrabTrack",
			Size = Vector3.new(1.55 * k, 0.05, STRIDE),
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Position = Vector3.new(home[1], -20, home[3]),
			Parent = folder,
		})
		local decal = Ui.new("Decal", {
			Face = Enum.NormalId.Top,
			Texture = TRACK,
			Transparency = 1,
			Parent = part,
		})
		table.insert(tracks, { part = part, decal = decal, age = 0, life = 0 })
	end
	local x, z = rng:NextNumber(home[1], home[2]), rng:NextNumber(home[3], home[4])
	return {
		home = home,
		scale = k,
		x = x,
		z = z,
		goalX = x,
		goalZ = z,
		yaw = rng:NextNumber(0, 6.28),
		speed = 0,
		wait = rng:NextNumber(0.5, 3),
		gait = 0,
		alarm = 0,
		snap = 1,
		clicks = 1,
		spin = 0,
		raise = { at = 0, speed = 0 },
		fear = { at = 0, speed = 0 },
		arm = { { at = 0, speed = 0 }, { at = 0, speed = 0 } },
		since = 0,
		body = body,
		legs = legs,
		arms = arms,
		claws = claws,
		pincers = pincers,
		tracks = tracks,
		next = 1,
	}
end

local function stamp(crab: Walker, dir: Vector3)
	local track = crab.tracks[crab.next]
	crab.next = crab.next % TRACKS + 1
	local at = Vector3.new(crab.x, Beach.height(crab.z), crab.z)
	-- Ряды уколов тянутся вдоль хода.
	local up = Vector3.new(0, 1, Beach.SLOPE).Unit
	track.part.CFrame = CFrame.lookAt(at + up * 0.03, at + up * 0.03 + dir, up)
	track.age, track.life = 0, if crab.z > SURF then WASHED else DRY
end

-- Куда идти дальше: обычно недалеко, от игрока — прочь от него.
local function plan(crab: Walker, away: Vector3?)
	local home = crab.home
	local x: number, z: number
	if away then
		x, z = crab.x + away.X * 9, crab.z + away.Z * 5
	else
		x = crab.x + rng:NextNumber(-9, 9)
		z = crab.z + rng:NextNumber(-2.5, 2.5)
	end
	crab.goalX = math.clamp(x, home[1], home[2])
	crab.goalZ = math.clamp(z, home[3], home[4])
end

local function think(crab: Walker, near: Vector3?, dt: number)
	if near then
		local away = Vector3.new(crab.x - near.X, 0, crab.z - near.Z)
		if away.Magnitude < SCARE then
			away = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
			-- Прижали к краю — проскакивает мимо игрока вдоль берега.
			local x = crab.x + away.X * 9
			if x < crab.home[1] - 6 or x > crab.home[2] + 6 then
				away = Vector3.new(-away.X, 0, away.Z)
			end
			if crab.alarm < 0.5 or crab.wait > 0 then
				plan(crab, away)
			end
			crab.alarm, crab.wait = 1, 0
		end
	end
	crab.alarm = math.max(crab.alarm - dt * 0.4, 0)
	local way = Vector3.new(crab.goalX - crab.x, 0, crab.goalZ - crab.z)
	local left = way.Magnitude
	local want = 0
	if crab.wait > 0 then
		crab.wait -= dt
		if crab.wait <= 0 then
			plan(crab, nil)
		end
	elseif left < 0.12 then
		crab.wait = if crab.alarm > 0.5 then 0.3 else rng:NextNumber(1.2, 5)
	else
		-- Идёт боком: смотрит поперёк хода, из двух сторон — на ту, что ближе.
		local side = math.atan2(-way.X, -way.Z) + math.pi / 2
		local turn = (side - crab.yaw + math.pi / 2) % math.pi - math.pi / 2
		crab.spin += (math.clamp(turn * 7, -5, 5) - crab.spin) * (1 - math.exp(-12 * dt))
		-- Перед целью тормозит заранее, а пока поворачивается — не спешит.
		want = math.min(if crab.alarm > 0.3 then RUN else WALK, 0.25 + left * 2.6)
			* (1 - 0.75 * math.min(math.abs(turn), 1))
	end
	if want == 0 then
		crab.spin *= math.exp(-10 * dt)
	end
	crab.yaw += crab.spin * dt
	crab.speed += (want - crab.speed) * (1 - math.exp(-(if want > crab.speed then 5 else 9) * dt))
	if left > 0.01 and crab.speed > 0.01 then
		local dir = way.Unit
		local go = math.min(crab.speed * dt, left)
		crab.x += dir.X * go
		crab.z += dir.Z * go
		crab.gait += go * 4.2 / crab.scale
		crab.since += go
		if crab.since > STRIDE * 0.96 then
			crab.since = 0
			stamp(crab, dir)
		end
	end
	-- Щёлкает сериями по одному-три раза; напуган — без остановки.
	crab.snap -= dt
	if crab.snap < -SNAP then
		crab.clicks -= 1
		if crab.alarm > 0.3 then
			crab.snap = 0
		elseif crab.clicks > 0 then
			crab.snap = 0.12
		else
			crab.clicks = rng:NextInteger(1, 3)
			crab.snap = rng:NextNumber(1.4, 4)
		end
	end
end

local function pose(crab: Walker, t: number, dt: number)
	local k = crab.scale
	local moving = ease(crab.speed / WALK)
	local fear = pull(crab.fear, crab.alarm, 9, dt)
	local raise = pull(crab.raise, math.max(crab.alarm, if crab.snap < 0.5 then 0.4 else 0), 7, dt)
	local up = Vector3.new(0, 1, Beach.SLOPE).Unit
	local ground = CFrame.new(crab.x, Beach.height(crab.z), crab.z)
		* CFrame.fromAxisAngle(Vector3.xAxis, math.asin(up.Z))
		* CFrame.Angles(0, crab.yaw, 0)
	local bob = 0.05 * math.sin(crab.gait * 2) * moving + 0.025 * math.sin(t * 2.2)
	local body = ground
		* CFrame.new(0, (bob - 0.08) * k, 0)
		* CFrame.Angles(-0.12 * fear, 0, 0.04 * math.sin(crab.gait) * moving)
	set(crab.body, body)
	for i, leg in crab.legs do
		local side = if i <= 4 then 1 else -1
		local row = (i - 1) % 4 -- от передней к задней
		-- Соседние ноги и противоположные стороны — в разной фазе.
		local phase = crab.gait + (row % 2) * math.pi + (if side > 0 then 0 else math.pi)
		-- Квадрат синуса: нога отрывается и ложится мягко, без излома.
		local lift = math.max(math.sin(phase), 0) ^ 2 * 0.36 * moving
		local reach = math.cos(phase) * 0.13 * moving
		local hip = body
			* CFrame.new(side * (0.66 + reach) * k, 0.52 * k, (-0.2 + row * 0.2) * k)
			* CFrame.Angles(0, if side > 0 then 0 else math.pi, 0)
			* CFrame.Angles(0, side * (0.42 - row * 0.34), 0)
			* CFrame.Angles(0, 0, lift)
		set(leg, hip)
	end
	-- Щелчок: палец не спеша раскрывается, захлопывается быстрее и чуть замирает закрытым.
	local click = 0
	if crab.snap < 0 then
		local x = -crab.snap / SNAP
		click = if x < 0.55 then ease(x / 0.55) else 1 - ease((x - 0.55) / 0.25)
	end
	for i, claw in crab.claws do
		local side = if i == 1 then 1 else -1
		-- Две волны разной длины: качание не повторяется. На бегу клешни чуть отстают от тела.
		local drift = math.sin(t * 1.3 + i * 2.1) * 0.06 + math.sin(t * 0.7 + i * 4.3) * 0.05
		local sway = pull(crab.arm[i], drift - side * crab.spin * 0.03 - 0.08 * moving, 6, dt)
		local shoulder = body
			* CFrame.new(side * 0.72 * k, 0.6 * k, -0.34 * k)
			* CFrame.Angles(0.35 + raise * 0.5 + sway, -side * 0.95, 0)
		set(crab.arms[i], shoulder)
		local wrist = shoulder
			* CFrame.new(0, 0, -0.52 * k)
			* CFrame.Angles(0.25 + raise * 0.55 + sway, side * (1.15 - raise * 0.3), 0)
		set(claw, wrist)
		set(
			crab.pincers[i],
			wrist
				* CFrame.new(0, 0.16 * k, -0.5 * k)
				* CFrame.Angles(0.12 + click * 0.55 + fear * 0.3, 0, 0)
		)
	end
end

function Crab.start()
	local folder = Instance.new("Folder")
	folder.Name = "Crabs"
	local crabs: { Walker } = {}
	for _, home in HOMES do
		local crab = make(home, folder)
		if crab then
			table.insert(crabs, crab)
		end
	end
	folder.Parent = workspace

	RunService.PreRender:Connect(function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local step, t = math.min(dt, 0.1), os.clock()
		table.clear(moved)
		table.clear(frames)
		local eye = camera.CFrame.Position
		for _, crab in crabs do
			local here = Vector3.new(crab.x, 1, crab.z)
			if (eye - here).Magnitude > RANGE then
				continue
			end
			local near: Vector3?, best = nil, SCARE
			for _, player in Players:GetPlayers() do
				local character = player.Character
				local root = if character then character.PrimaryPart else nil
				if root and (root.Position - here).Magnitude < best then
					near, best = root.Position, (root.Position - here).Magnitude
				end
			end
			think(crab, near, step)
			pose(crab, t, step)
			for _, track in crab.tracks do
				if track.life > 0 then
					track.age += step
					local left = 1 - track.age / track.life
					track.decal.Transparency = 1 - 0.85 * math.clamp(left * 2.2, 0, 1)
					if left <= 0 then
						track.life = 0
					end
				end
			end
		end
		if #moved > 0 then
			workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
	end)
end

return Crab
