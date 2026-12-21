--!strict
-- Тренировка «Вытащи со дна» (раздел 3.6, решено 21.12.2026).
-- У аквариума игрока — место, которое растёт по уровню тренировки: ведро → пруд → разлом,
-- внутри этапа грейды. Игрок включает тренировку на мостках, дальше тянет сам (AFK):
-- каждый цикл из места вылетает предмет, +1 уровень и сила по грейду. Тап — лишний рывок,
-- иногда появляется кнопка ×2. Всё считает сервер; клиент шлёт только «вкл / тап / ×2».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local TrainingStages = require(ReplicatedStorage.Shared.TrainingStages)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local T = Config.Training
local Training = {}

type State = {
	on: boolean,
	nextPull: number,
	lastTap: number,
	boostUntil: number,
	offerUntil: number,
	nextOffer: number,
	roll: number,
}

local states: { [Player]: State } = {}
local shown: { [number]: string } = {} -- какой вид места стоит у аквариума (stage:grade)
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function nearSpot(player: Player): boolean
	local info = Harbor.aquariumOf(player)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not info or not root or not root:IsA("BasePart") then
		return false
	end
	return (root.Position - info.training.Position).Magnitude <= T.Range
end

-- Вид места ---------------------------------------------------------------------------
-- Простые детали-заглушки: финальные модели подставляются здесь по id этапа.
-- TODO: модели ведра, пруда и разлома из art/, искры и звук смены грейда.

local function piece(model: Model, props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = model
	return p
end

-- Вертикальный цилиндр: высота h, диаметр d, низ на base.
local function disc(
	model: Model,
	base: CFrame,
	h: number,
	d: number,
	props: { [string]: any }
): Part
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(h, d, d)
	props.CFrame = base * CFrame.new(0, h / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
	return piece(model, props)
end

local SHINE = { 0, 0.1, 0.2, 0.3, 0.45 }

type Builder = {
	radius: number,
	build: (model: Model, base: CFrame, tier: TrainingStages.Tier) -> (),
}

local STAGE_BUILDERS: { [string]: Builder } = {
	bucket = {
		radius = 2,
		build = function(model, base, tier)
			local mat = ({
				Enum.Material.WoodPlanks,
				Enum.Material.Metal,
				Enum.Material.Metal,
				Enum.Material.Foil,
				Enum.Material.Glass,
			})[tier.grade]
			disc(model, base, 3, 4, {
				Name = "Body",
				Color = tier.color,
				Material = mat,
				Reflectance = SHINE[tier.grade],
			})
			disc(model, base * CFrame.new(0, 2.75, 0), 0.3, 4.4, {
				Name = "Rim",
				Color = tier.color:Lerp(Color3.new(0, 0, 0), 0.3),
				Material = Enum.Material.Metal,
			})
			disc(model, base * CFrame.new(0, 3.02, 0), 0.06, 3.7, {
				Name = "Water",
				Color = Color3.fromRGB(70, 170, 240),
				Material = Enum.Material.SmoothPlastic,
			})
		end,
	},
	pond = {
		radius = 4.5,
		build = function(model, base, tier)
			disc(model, base, 0.25, 9, {
				Name = "Water",
				Color = Color3.fromRGB(50, 140, 220):Lerp(tier.color, 0.35),
				Material = Enum.Material.Glass,
				Transparency = 0.25,
			})
			for i = 1, 10 do
				local a = i / 10 * math.pi * 2
				piece(model, {
					Name = "Stone",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * (1.3 + (i % 3) * 0.3),
					CFrame = base * CFrame.new(math.cos(a) * 4.7, 0.3, math.sin(a) * 4.7),
					Color = tier.color,
					Material = if tier.grade >= 3 then Enum.Material.Neon else Enum.Material.Slate,
				})
			end
		end,
	},
	rift = {
		radius = 5,
		build = function(model, base, tier)
			disc(model, base, 0.2, 10, {
				Name = "Ground",
				Color = Color3.fromRGB(45, 40, 50),
				Material = Enum.Material.Slate,
			})
			for i = -2, 2 do
				piece(model, {
					Name = "Crack",
					Size = Vector3.new(0.6 + 0.3 * tier.grade, 0.3, 2.6),
					CFrame = base
						* CFrame.new(i * 1.7, 0.25, (i % 2) * 0.8 - 0.4)
						* CFrame.Angles(0, 0.5 * (i % 2 == 0 and 1 or -1), 0),
					Color = tier.color,
					Material = Enum.Material.Neon,
				})
			end
			local light = Instance.new("PointLight")
			light.Color = tier.color
			light.Range = 10 + 3 * tier.grade
			light.Brightness = 2
			light.Parent = model:FindFirstChild("Ground")
		end,
	},
}

local function anchorFor(info: Types.AquariumInfo, radius: number): CFrame
	local dock = info.training
	local ground = dock.Position - Vector3.new(0, dock.Size.Y / 2, 0)
	local pos = ground + dock.CFrame.LookVector * (dock.Size.Z / 2 + radius + 0.5)
	return CFrame.new(pos) * dock.CFrame.Rotation
end

-- Старое место улетает вверх и гаснет, новое вырастает из земли.
local function swap(info: Types.AquariumInfo, tier: TrainingStages.Tier, animate: boolean)
	local old = info.model:FindFirstChild("TrainStage")
	if old then
		old.Name = "TrainStageOld"
		for _, p in old:GetDescendants() do
			if p:IsA("BasePart") then
				TweenService
					:Create(p, TweenInfo.new(0.7, Enum.EasingStyle.Back, Enum.EasingDirection.In), {
						CFrame = p.CFrame + Vector3.new(0, 25, 0),
						Transparency = 1,
					})
					:Play()
			end
		end
		task.delay(0.75, function()
			old:Destroy()
		end)
	end

	local stage = T.Stages[tier.stage]
	local builder = STAGE_BUILDERS[stage.id]
	local model = Instance.new("Model")
	model.Name = "TrainStage"
	local base = anchorFor(info, builder.radius)
	builder.build(model, base, tier)
	model:SetAttribute("Stage", tier.stage)
	model:SetAttribute("Grade", tier.grade)
	model:SetAttribute("Radius", builder.radius)
	local anchor = piece(model, {
		Name = "Anchor",
		Size = Vector3.one,
		CFrame = base,
		Transparency = 1,
	})
	model.PrimaryPart = anchor
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 34)
	gui.StudsOffsetWorldSpace = Vector3.new(0, builder.radius + 3, 0)
	gui.MaxDistance = 80
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.TextColor3 = tier.color
	label.TextStrokeTransparency = 0
	label.Text = tier.name
	label.Parent = gui

	if animate then
		local delayTime = if old then 0.5 else 0
		for _, p in model:GetDescendants() do
			if p:IsA("BasePart") and p ~= anchor then
				local target, alpha = p.CFrame, p.Transparency
				p.CFrame = target - Vector3.new(0, 4, 0)
				p.Transparency = 1
				TweenService:Create(
					p,
					TweenInfo.new(
						0.6,
						Enum.EasingStyle.Back,
						Enum.EasingDirection.Out,
						0,
						false,
						delayTime
					),
					{
						CFrame = target,
						Transparency = alpha,
					}
				):Play()
			end
		end
	end
	model.Parent = info.model
end

local function refresh(info: Types.AquariumInfo, level: number, animate: boolean)
	local tier = TrainingStages.tier(level)
	local key = tier.stage .. ":" .. tier.grade
	if shown[info.index] ~= key then
		shown[info.index] = key
		swap(info, tier, animate)
	end
end

-- Тренировка --------------------------------------------------------------------------

local function setOn(player: Player, state: State, on: boolean)
	state.on = on
	player:SetAttribute("Training", on)
	if not on then
		state.offerUntil = 0
		player:SetAttribute("TrainOffer", 0)
	end
end

local function pull(player: Player, state: State)
	local profile = PlayerData.get(player)
	local info = Harbor.aquariumOf(player)
	if not profile or not info then
		return
	end
	local tier = TrainingStages.tier(profile.trainLevel)
	profile.trainLevel += 1
	profile.strength += tier.gain
	player:SetAttribute("Strength", profile.strength)
	player:SetAttribute("TrainLevel", profile.trainLevel)
	state.roll += 1
	Remotes.TrainItem:FireAllClients(
		player,
		TrainingStages.item(tier.stage, state.roll),
		tier.stage
	)
	refresh(info, profile.trainLevel, true)
end

local function stateOf(player: Player): State
	local state = states[player]
	if not state then
		state = {
			on = false,
			nextPull = 0,
			lastTap = 0,
			boostUntil = 0,
			offerUntil = 0,
			nextOffer = 0,
			roll = rng:NextInteger(0, 100),
		}
		states[player] = state
	end
	return state
end

local function tick()
	local t = now()
	for _, player in Players:GetPlayers() do
		local state = stateOf(player)
		local info = Harbor.aquariumOf(player)
		local profile = PlayerData.get(player)
		if info and profile then
			refresh(info, profile.trainLevel, false)
		end
		if not state.on then
			continue
		end
		if not nearSpot(player) then
			setOn(player, state, false)
			continue
		end
		local boosted = t < state.boostUntil
		if t >= state.nextPull then
			pull(player, state)
			state.nextPull = t + T.PullInterval / (if boosted then 2 else 1)
		end
		-- Кнопка ×2: появляется сама, ждёт BoostShow секунд, пропуск без штрафа.
		if not boosted and state.offerUntil < t and t >= state.nextOffer then
			state.offerUntil = t + T.BoostShow
			state.nextOffer = state.offerUntil + rng:NextNumber(T.BoostEvery[1], T.BoostEvery[2])
			player:SetAttribute("TrainOffer", state.offerUntil)
		end
	end
end

function Training.start()
	Remotes.TrainToggle.OnServerEvent:Connect(function(player: Player, on: any)
		local state = stateOf(player)
		if on == true and not state.on and nearSpot(player) then
			setOn(player, state, true)
			local t = now()
			state.nextPull = t + 0.6 -- стартовый рывок: схватил удочку и тянет
			state.nextOffer = t + rng:NextNumber(T.BoostEvery[1], T.BoostEvery[2])
		elseif on == false and state.on then
			setOn(player, state, false)
		end
	end)
	Remotes.TrainPull.OnServerEvent:Connect(function(player: Player)
		local state = stateOf(player)
		local t = now()
		if state.on and t - state.lastTap >= T.TapCooldown and nearSpot(player) then
			state.lastTap = t
			pull(player, state)
		end
	end)
	Remotes.TrainBoost.OnServerEvent:Connect(function(player: Player)
		local state = stateOf(player)
		local t = now()
		if state.on and t <= state.offerUntil then
			state.offerUntil = 0
			state.boostUntil = t + T.BoostTime
			player:SetAttribute("TrainOffer", 0)
			player:SetAttribute("TrainBoost", state.boostUntil)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.1)
			tick()
		end
	end)
end

return Training
