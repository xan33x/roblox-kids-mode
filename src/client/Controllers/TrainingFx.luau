--!strict
-- Живое ведро тренировки (этап «Ведро»). Только вид, на игру не влияет:
--   * на каждый рывок ведро подскакивает и из него плещет вода, на предмет — сильнее;
--   * брызги падают на землю каплями, капли со временем высыхают;
--   * иногда из воды выглядывает щупальце, ложится на бортик и прячется;
--   * золотая рыбка в луже (с медного ведра) время от времени подпрыгивает.
-- Ведро и рыбку строит сервер (Game/Buckets.luau); здесь только движение.
-- TODO: звуки всплеска, шлепка рыбки и щупальца.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local TrainingFx = {}

local CONFIG = {
	Distance = 120, -- дальше камеры ничего не анимируем
	BounceHeight = 0.45,
	BounceTime = 0.28,
	Splash = 4, -- брызг за рывок
	SplashItem = 9, -- брызг, когда вылетел предмет
	Gravity = 45,
	MaxDrops = 40, -- капель на земле одновременно
	DryTime = { 4, 7 }, -- секунд до высыхания капли
	TentacleEvery = { 18, 40 },
	TentacleColor = Color3.fromRGB(185, 90, 205),
	TentacleTip = Color3.fromRGB(240, 160, 230),
	FishEvery = { 3, 7 },
}

local rng = Random.new()

-- Все брызги, капли и щупальца — в одной папке, чтобы луч к земле их не задевал.
local fxFolder = Instance.new("Folder")
fxFolder.Name = "TrainingFx"
fxFolder.Parent = workspace

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude

-- Высота земли под точкой (трава бывает выше песка).
local function groundAt(pos: Vector3, fallback: number, ignore: Instance?): number
	local list: { Instance } = { fxFolder }
	if ignore then
		table.insert(list, ignore)
	end
	local character = Players.LocalPlayer.Character
	if character then
		table.insert(list, character)
	end
	groundParams.FilterDescendantsInstances = list
	local hit = workspace:Raycast(
		Vector3.new(pos.X, fallback + 4, pos.Z),
		Vector3.new(0, -8, 0),
		groundParams
	)
	return if hit then hit.Position.Y else fallback
end

local function stageOf(owner: Player): Model?
	local index = owner:GetAttribute("Aquarium")
	local harbor = workspace:FindFirstChild("Harbor")
	local tanks = if harbor then harbor:FindFirstChild("Aquariums") else nil
	local tank = if tanks and typeof(index) == "number"
		then tanks:FindFirstChild("Aquarium" .. index)
		else nil
	local stage = if tank then tank:FindFirstChild("TrainStage") else nil
	return if stage and stage:IsA("Model") then stage else nil
end

local function near(pos: Vector3): boolean
	local camera = workspace.CurrentCamera
	return camera ~= nil and (camera.CFrame.Position - pos).Magnitude <= CONFIG.Distance
end

-- Пока новое место вырастает из земли (анимация сервера), его не трогаем.
local function settled(stage: Model): boolean
	local built = stage:GetAttribute("BuiltAt")
	return typeof(built) ~= "number" or workspace:GetServerTimeNow() >= built
end

local function groundY(stage: Model): number
	local anchor = stage:FindFirstChild("Anchor")
	return if anchor and anchor:IsA("BasePart") then anchor.Position.Y else 0
end

-- Подскок ------------------------------------------------------------------------------

local rest: { [Model]: CFrame } = {}
local bounceStart: { [Model]: number } = {}

local function bounce(bucket: Model)
	if not rest[bucket] then
		rest[bucket] = bucket:GetPivot()
		bucket.Destroying:Connect(function()
			rest[bucket] = nil
		end)
	end
	local first = bounceStart[bucket] == nil
	bounceStart[bucket] = os.clock()
	if not first then
		return -- уже прыгает: просто начать заново
	end
	local tx, tz = rng:NextNumber(-0.09, 0.09), rng:NextNumber(-0.09, 0.09)
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local start, base = bounceStart[bucket], rest[bucket]
		if not start or not base or not bucket.Parent then
			conn:Disconnect()
			bounceStart[bucket] = nil
			return
		end
		local a = (os.clock() - start) / CONFIG.BounceTime
		if a >= 1 then
			bucket:PivotTo(base)
			bounceStart[bucket] = nil
			conn:Disconnect()
			return
		end
		local s = math.sin(a * math.pi)
		bucket:PivotTo(
			base * CFrame.new(0, CONFIG.BounceHeight * s, 0) * CFrame.Angles(tx * s, 0, tz * s)
		)
	end)
end

-- Брызги и капли ------------------------------------------------------------------------

type Droplet = { part: BasePart, vel: Vector3, ground: number, stage: Model }
local droplets: { Droplet } = {}
local drops = 0

local function dropOnGround(pos: Vector3)
	if drops >= CONFIG.MaxDrops then
		return
	end
	drops += 1
	local d = rng:NextNumber(0.35, 0.85)
	local p = Instance.new("Part")
	p.Name = "WaterDrop"
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(0.04, d, d)
	p.CFrame = CFrame.new(pos + Vector3.new(0, 0.03, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	p.Color = Color3.fromRGB(80, 160, 225)
	p.Material = Enum.Material.Glass
	p.Transparency = 0.3
	p.Parent = fxFolder
	local dry = rng:NextNumber(CONFIG.DryTime[1], CONFIG.DryTime[2])
	TweenService:Create(p, TweenInfo.new(dry, Enum.EasingStyle.Sine, Enum.EasingDirection.In), {
		Size = Vector3.new(0.04, d * 0.3, d * 0.3),
		Transparency = 1,
	}):Play()
	task.delay(dry, function()
		p:Destroy()
		drops -= 1
	end)
end

local function splash(stage: Model, count: number, power: number)
	local bucket = stage:FindFirstChild("Bucket")
	local water = if bucket then bucket:FindFirstChild("Water") else nil
	if not (water and water:IsA("BasePart")) then
		return
	end
	local rim = bucket and bucket:GetAttribute("Rim")
	local radius = if typeof(rim) == "number" then rim else 2
	local ground = groundY(stage)
	for _ = 1, count do
		local angle = rng:NextNumber(0, math.pi * 2)
		local dir = Vector3.new(math.cos(angle), 0, math.sin(angle))
		local p = Instance.new("Part")
		p.Name = "Splash"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * rng:NextNumber(0.18, 0.32)
		p.Color = Color3.fromRGB(150, 210, 250)
		p.Material = Enum.Material.Glass
		p.Transparency = 0.2
		p.CFrame = CFrame.new(water.Position + dir * radius * rng:NextNumber(0.2, 0.7))
		p.Parent = fxFolder
		table.insert(droplets, {
			part = p,
			vel = dir * rng:NextNumber(3, 6) * power
				+ Vector3.new(0, rng:NextNumber(6, 10) * power, 0),
			ground = ground,
			stage = stage,
		})
	end
end

local function stepDroplets(dt: number)
	for i = #droplets, 1, -1 do
		local d = droplets[i]
		d.vel -= Vector3.new(0, CONFIG.Gravity * dt, 0)
		local pos = d.part.Position + d.vel * dt
		local floor = if d.vel.Y < 0 then groundAt(pos, d.ground, d.stage) else d.ground
		if pos.Y <= floor then
			table.remove(droplets, i)
			d.part:Destroy()
			dropOnGround(Vector3.new(pos.X, floor, pos.Z))
		else
			d.part.Position = pos
		end
	end
end

-- Щупальце ----------------------------------------------------------------------------

local SEGMENTS = 11

local function bezier(a: Vector3, b: Vector3, c: Vector3, t: number): Vector3
	return a:Lerp(b, t):Lerp(b:Lerp(c, t), t)
end

local function tentacle(stage: Model)
	local bucket = stage:FindFirstChild("Bucket")
	local anchor = stage:FindFirstChild("Anchor")
	if not (bucket and bucket:IsA("Model") and anchor and anchor:IsA("BasePart")) then
		return
	end
	local rim = bucket:GetAttribute("Rim")
	local height = bucket:GetAttribute("Height")
	if typeof(rim) ~= "number" or typeof(height) ~= "number" then
		return
	end
	-- Свешивается в сторону мостков (+Z места), с небольшим разбросом.
	local ang = rng:NextNumber(-1.1, 1.1)
	local dir = Vector3.new(math.sin(ang), 0, math.cos(ang))
	local side = Vector3.new(dir.Z, 0, -dir.X)
	local base = anchor.CFrame
	local p0 = base:PointToWorldSpace(dir * rim * 0.25 + Vector3.new(0, height - 1.2, 0))
	local p1 = base:PointToWorldSpace(dir * rim * 0.75 + Vector3.new(0, height + 2.4, 0))
	local p2 = base:PointToWorldSpace(dir * (rim + 0.9) + Vector3.new(0, height - 0.5, 0))
	local sideWorld = base:VectorToWorldSpace(side)

	local parts = {}
	for i = 1, SEGMENTS do
		local s = (i - 1) / (SEGMENTS - 1)
		local p = Instance.new("Part")
		p.Name = "Tentacle"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.one * (0.8 - 0.55 * s)
		p.Color = CONFIG.TentacleColor:Lerp(CONFIG.TentacleTip, s)
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = CFrame.new(p0)
		p.Parent = fxFolder
		parts[i] = p
	end
	splash(stage, 3, 0.6)

	local RISE, HOLD, HIDE = 0.8, 2.2, 0.7
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - t0
		local extend
		if t < RISE then
			local a = t / RISE
			extend = 1 - (1 - a) ^ 3
		elseif t < RISE + HOLD then
			extend = 1
		elseif t < RISE + HOLD + HIDE then
			local a = (t - RISE - HOLD) / HIDE
			extend = 1 - a * a
		else
			conn:Disconnect()
			for _, p in parts do
				p:Destroy()
			end
			splash(stage, 2, 0.5)
			return
		end
		for i, p in parts do
			local s = (i - 1) / (SEGMENTS - 1)
			local pos = bezier(p0, p1, p2, s * extend)
			-- Покачивание и постукивание кончиком по бортику.
			local wiggle = math.sin(t * 5 + s * 4) * 0.25 * s * extend
			local tap = if t > RISE and t < RISE + HOLD
				then math.max(0, math.sin(t * 9)) * 0.25 * s * s
				else 0
			p.Position = pos + sideWorld * wiggle + Vector3.new(0, tap, 0)
		end
	end)
end

-- Золотая рыбка ------------------------------------------------------------------------

local fishRest: { [Model]: CFrame } = {}

local function flop(fish: Model)
	local base = fishRest[fish]
	if not base then
		base = fish:GetPivot()
		fishRest[fish] = base
		fish.Destroying:Connect(function()
			fishRest[fish] = nil
		end)
	end
	local base0 = base :: CFrame
	local spin = rng:NextNumber(-0.6, 0.6)
	local t0 = os.clock()
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local a = (os.clock() - t0) / 0.45
		if a >= 1 or not fish.Parent then
			if fish.Parent then
				fish:PivotTo(base0 * CFrame.Angles(0, spin, 0))
				fishRest[fish] = base0 * CFrame.Angles(0, spin, 0)
			end
			conn:Disconnect()
			return
		end
		local s = math.sin(a * math.pi)
		fish:PivotTo(
			base0 * CFrame.new(0, 0.8 * s, 0) * CFrame.Angles(math.pi * a, spin * a, 0.3 * s)
		)
	end)
end

-- Запуск -------------------------------------------------------------------------------

function TrainingFx.start()
	local TrainItem =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TrainItem") :: RemoteEvent
	local TrainTug =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TrainTug") :: RemoteEvent
	-- Рывок: ведро подскакивает, вода плещет; вылет предмета — тот же эффект сильнее.
	local function onPull(owner: Instance?, stage: any, item: boolean)
		if not (owner and owner:IsA("Player")) or stage ~= 1 then
			return
		end
		local model = stageOf(owner :: Player)
		local bucket = if model then model:FindFirstChild("Bucket") else nil
		if
			not (model and bucket and bucket:IsA("Model")) or not near(bucket:GetPivot().Position)
		then
			return
		end
		if not settled(model) then
			return
		end
		bounce(bucket)
		splash(model, if item then CONFIG.SplashItem else CONFIG.Splash, if item then 1.2 else 1)
	end
	TrainTug.OnClientEvent:Connect(function(owner: Instance?, stage: any)
		onPull(owner, stage, false)
	end)
	TrainItem.OnClientEvent:Connect(function(owner: Instance?, _item: any, stage: any)
		onPull(owner, stage, true)
	end)
	RunService.Heartbeat:Connect(stepDroplets)

	-- Редкие события: щупальце и рыбка. Своё расписание у каждого места.
	local nextTentacle: { [Model]: number } = {}
	local nextFlop: { [Model]: number } = {}
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				local model = stageOf(player)
				local bucket = if model then model:FindFirstChild("Bucket") else nil
				if
					not (model and bucket and bucket:IsA("Model"))
					or not near(bucket:GetPivot().Position)
				then
					continue
				end
				if not settled(model) then
					continue
				end
				local due = nextTentacle[model]
				if not due then
					nextTentacle[model] = now + rng:NextNumber(4, 15)
					model.Destroying:Connect(function()
						nextTentacle[model] = nil
						nextFlop[model] = nil
					end)
				elseif now >= due then
					nextTentacle[model] = now
						+ rng:NextNumber(CONFIG.TentacleEvery[1], CONFIG.TentacleEvery[2])
					tentacle(model)
				end
				local fish = model:FindFirstChild("GoldFish")
				if fish and fish:IsA("Model") then
					if not nextFlop[model] then
						nextFlop[model] = now
							+ rng:NextNumber(CONFIG.FishEvery[1], CONFIG.FishEvery[2])
					elseif now >= nextFlop[model] then
						nextFlop[model] = now
							+ rng:NextNumber(CONFIG.FishEvery[1], CONFIG.FishEvery[2])
						flop(fish)
					end
				end
			end
		end
	end)
end

return TrainingFx
