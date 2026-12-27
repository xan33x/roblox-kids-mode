--!strict
-- Крабы на пляже, только на клиенте. Ходят боком, перебирают ногами, стоят и щёлкают клешнями; от
-- игрока убегают с поднятыми клешнями. На песке остаётся цепочка следов: у воды её быстро смывает.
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
local STEP = 1 / 30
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
	alarm: number, -- 0 — спокоен, 1 — клешни вверх
	snap: number, -- до следующего щелчка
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
	if crab.wait > 0 then
		crab.wait -= dt
		crab.speed *= math.exp(-10 * dt)
		if crab.wait <= 0 then
			plan(crab, nil)
		end
	elseif way.Magnitude < 0.15 then
		crab.wait = if crab.alarm > 0.5 then 0.3 else rng:NextNumber(1.2, 5)
	else
		local want = if crab.alarm > 0.3 then RUN else WALK
		crab.speed += (want - crab.speed) * math.min(dt * 6, 1)
		local dir = way.Unit
		local go = math.min(crab.speed * dt, way.Magnitude)
		crab.x += dir.X * go
		crab.z += dir.Z * go
		crab.gait += go * 4.2 / crab.scale
		crab.since += go
		if crab.since > STRIDE * 0.96 then
			crab.since = 0
			stamp(crab, dir)
		end
		-- Идёт боком: смотрит поперёк хода, из двух сторон — на ту, что ближе.
		local side = math.atan2(-dir.X, -dir.Z) + math.pi / 2
		local turn = (side - crab.yaw + math.pi / 2) % math.pi - math.pi / 2
		crab.yaw += turn * math.min(dt * 7, 1)
	end
	crab.snap -= dt
	if crab.snap < -0.5 then
		crab.snap = if crab.alarm > 0.3 then 0.1 else rng:NextNumber(0.4, 3)
	end
end

local function pose(crab: Walker, t: number)
	local k = crab.scale
	local moving = math.clamp(crab.speed / WALK, 0, 1)
	local up = Vector3.new(0, 1, Beach.SLOPE).Unit
	local ground = CFrame.new(crab.x, Beach.height(crab.z), crab.z)
		* CFrame.fromAxisAngle(Vector3.xAxis, math.asin(up.Z))
		* CFrame.Angles(0, crab.yaw, 0)
	local bob = 0.05 * math.sin(crab.gait * 2) * moving + 0.025 * math.sin(t * 2.2)
	local body = ground
		* CFrame.new(0, (bob - 0.08) * k, 0)
		* CFrame.Angles(-0.12 * crab.alarm, 0, 0.04 * math.sin(crab.gait) * moving)
	set(crab.body, body)
	for i, leg in crab.legs do
		local side = if i <= 4 then 1 else -1
		local row = (i - 1) % 4 -- от передней к задней
		-- Соседние ноги и противоположные стороны — в разной фазе.
		local phase = crab.gait + (row % 2) * math.pi + (if side > 0 then 0 else math.pi)
		local lift = math.max(math.sin(phase), 0) * 0.32 * moving
		local reach = math.cos(phase) * 0.13 * moving
		local hip = body
			* CFrame.new(side * (0.66 + reach) * k, 0.52 * k, (-0.2 + row * 0.2) * k)
			* CFrame.Angles(0, if side > 0 then 0 else math.pi, 0)
			* CFrame.Angles(0, side * (0.42 - row * 0.34), 0)
			* CFrame.Angles(0, 0, lift)
		set(leg, hip)
	end
	-- Щелчок: палец быстро раскрывается и захлопывается.
	local click = if crab.snap < 0 then math.abs(math.sin(crab.snap * 4 * math.pi)) else 0
	local raise = math.max(crab.alarm, if crab.snap < 0.25 then 0.35 else 0)
	for i, claw in crab.claws do
		local side = if i == 1 then 1 else -1
		local sway = math.sin(t * 1.7 + i * 2.1) * 0.09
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
				* CFrame.Angles(0.12 + click * 0.6 + crab.alarm * 0.3, 0, 0)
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

	local since = 0
	RunService.Heartbeat:Connect(function(dt: number)
		since += dt
		local camera = workspace.CurrentCamera
		if since < STEP or not camera then
			return
		end
		local step, t = math.min(since, 0.1), os.clock()
		since = 0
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
			pose(crab, t)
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
