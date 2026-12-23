--!strict
-- Тренировка «Вытащи со дна» (раздел 3.6, решено 21.12.2026).
-- У аквариума игрока — ведро в белом круге. Зашёл в круг — встал к ведру и тянет сам (AFK):
-- каждый цикл из места вылетает предмет и растёт сила. Место улучшают за деньги: ведро → пруд →
-- разлом, внутри грейды. Тап — лишний рывок, иногда появляется кнопка ×2.
-- Всё считает сервер; клиент шлёт только «стоп / улучшить / тап / ×2».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local TrainingStages = require(ReplicatedStorage.Shared.TrainingStages)
local Types = require(ReplicatedStorage.Shared.Types)
local Buckets = require(script.Parent.Parent.Game.Buckets)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local World = require(script.Parent.Parent.Game.World)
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
	tugs: number, -- рывков к текущему предмету
	armed: boolean, -- вышел из круга после прошлого раза: следующий вход начнёт тренировку
	spot: Vector3?, -- где стоит у ведра
}

local states: { [Player]: State } = {}
local shown: { [number]: string } = {} -- какой вид места стоит у аквариума (stage:grade)
local rng = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function flat(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function inRing(player: Player): boolean
	local info, root = Harbor.aquariumOf(player), rootOf(player)
	if not info or not root then
		return false
	end
	local center = info.training.Position
	return flat(root.Position, center) <= T.Ring and math.abs(root.Position.Y - center.Y) < 9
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

type Builder = {
	radius: number,
	label: number?,
	build: (model: Model, base: CFrame, tier: TrainingStages.Tier) -> (),
}

local STAGE_BUILDERS: { [string]: Builder } = {
	bucket = {
		radius = Buckets.Radius,
		label = 6.8,
		build = function(model, base, tier)
			Buckets.build(model, base, tier.grade)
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

-- Середина круга на земле.
local function anchorFor(info: Types.AquariumInfo): CFrame
	return info.training.CFrame
end

-- Белый круг на земле: видно, куда встать. Рисуется один раз.
local function buildRing(info: Types.AquariumInfo)
	local side = T.Ring * 2 + 1
	local plate = Instance.new("Part")
	plate.Name = "TrainRing"
	plate.Anchored = true
	plate.CanCollide = false
	plate.CanQuery = false
	plate.CanTouch = false
	plate.CastShadow = false
	plate.Transparency = 1
	plate.Size = Vector3.new(side, 0.1, side)
	plate.CFrame = anchorFor(info) * CFrame.new(0, 0.12, 0)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 24
	gui.LightInfluence = 0
	gui.Brightness = 1.6
	gui.MaxDistance = 260
	gui.Parent = plate
	local circle = Instance.new("Frame")
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.5)
	circle.Size = UDim2.new(1, -24, 1, -24)
	circle.BackgroundColor3 = Color3.new(1, 1, 1)
	circle.BackgroundTransparency = 0.88
	circle.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = circle
	local line = Instance.new("UIStroke")
	line.Color = Color3.new(1, 1, 1)
	line.Thickness = 12
	line.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	line.Parent = circle
	plate.Parent = info.model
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
	local base = anchorFor(info)
	builder.build(model, base, tier)
	model:SetAttribute("Stage", tier.stage)
	model:SetAttribute("BuiltAt", workspace:GetServerTimeNow() + (if animate then 1.3 else 0))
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
	gui.Size = UDim2.fromOffset(230, 62)
	gui.StudsOffsetWorldSpace = Vector3.new(0, builder.label or (builder.radius + 3), 0)
	gui.MaxDistance = 90
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 0.5)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.TextColor3 = tier.color:Lerp(Color3.new(1, 1, 1), 0.5) -- медь и дерево темны для надписи
	label.Text = tier.name
	label.Parent = gui
	World.inked(label, 3)
	-- Под именем — цена следующего улучшения.
	local cost = label:Clone()
	cost:ClearAllChildren()
	cost.Position = UDim2.fromScale(0, 0.52)
	cost.Size = UDim2.fromScale(1, 0.44)
	cost.TextColor3 = Color3.fromRGB(126, 255, 128)
	cost.Text = if tier.index < TrainingStages.count
		then "UPGRADE $" .. Format.big(TrainingStages.tier(tier.index + 1).price)
		else "MAX!"
	cost.Parent = gui
	World.inked(cost, 3)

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

local function refresh(info: Types.AquariumInfo, index: number, animate: boolean)
	local tier = TrainingStages.tier(index)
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
		local root = rootOf(player)
		if root then
			root.Anchored = false
		end
		state.offerUntil = 0
		player:SetAttribute("TrainOffer", 0)
	end
end

local function reward(player: Player, tap: boolean)
	local profile = PlayerData.get(player)
	local info = Harbor.aquariumOf(player)
	if not profile or not info then
		return
	end
	local tier = TrainingStages.tier(profile.trainTier)
	profile.trainLevel += 1
	profile.strength += tier.gain
	player:SetAttribute("Strength", profile.strength)
	-- Предмет решает сервер; редко вместо него мешок с деньгами.
	local item: string
	local bonus = 0
	if rng:NextNumber() < T.MoneyBagChance then
		item = "Money Bag"
		bonus =
			math.max(T.MoneyBagMin, math.floor(PlayerData.totalIncome(profile) * T.MoneyBagSeconds))
		profile.money += bonus
		PlayerData.changed(player)
		PlayerData.toast(player, "MONEY BAG! +$" .. bonus, "big")
	else
		local pool = TrainingStages.items(tier)
		item = pool[rng:NextInteger(1, #pool)]
	end
	Remotes.TrainItem:FireAllClients(player, item, tier.stage, tap, bonus)
end

-- Рывок: шкала растёт, полная шкала — предмет и сила.
local function tug(player: Player, state: State, tap: boolean)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local tier = TrainingStages.tier(profile.trainTier)
	local need = T.TugsPerItem[math.clamp(tier.stage, 1, #T.TugsPerItem)]
	-- Удочка сильнее — рывок двигает шкалу дальше, предмет вылетает быстрее.
	state.tugs += Fishing.rod(profile.equipped).pull
	Remotes.TrainTug:FireAllClients(player, tier.stage, tap)
	if state.tugs >= need then
		state.tugs -= need
		reward(player, tap)
	end
	player:SetAttribute("TrainProgress", state.tugs / need)
end

local function stateOf(player: Player): State
	local old = states[player]
	if old then
		return old
	end
	local state: State = {
		on = false,
		nextPull = 0,
		lastTap = 0,
		boostUntil = 0,
		offerUntil = 0,
		nextOffer = 0,
		tugs = 0,
		armed = true,
		spot = nil,
	}
	states[player] = state
	return state
end

-- Поставить игрока к ведру, лицом к нему и к своему аквариуму.
local function stand(player: Player, state: State): boolean
	local info, root, character = Harbor.aquariumOf(player), rootOf(player), player.Character
	local profile = PlayerData.get(player)
	if not info or not root or not character or not profile then
		return false
	end
	local tier = TrainingStages.tier(profile.trainTier)
	local radius = STAGE_BUILDERS[T.Stages[tier.stage].id].radius
	local center = info.training.Position
	local out = info.training.CFrame.LookVector
	local at = center + out * (radius + 1.6)
	-- Высота от земли, а не как вошёл: в прыжке игрок завис бы над ведром.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local tall = if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15
		then humanoid.HipHeight + root.Size.Y / 2
		else 3
	at = Vector3.new(at.X, center.Y + tall, at.Z)
	local toRoot = root.CFrame:ToObjectSpace(character:GetPivot())
	character:PivotTo(CFrame.lookAt(at, at - out) * toRoot)
	root.AssemblyLinearVelocity = Vector3.zero
	-- Закреплён: в круг часто заходят с зажатым джойстиком, и игрока уносило бы от ведра.
	-- Отпускает клиент: сдвинул джойстик заново или нажал STOP (Controllers/TrainingUi).
	root.Anchored = true
	state.spot = at
	return true
end

local function begin(player: Player, state: State)
	if not stand(player, state) then
		return
	end
	state.armed = false
	setOn(player, state, true)
	local t = now()
	state.nextPull = t + 0.6 -- стартовый рывок: схватил удочку и тянет
	state.nextOffer = t + rng:NextNumber(T.BoostEvery[1], T.BoostEvery[2])
end

local function upgrade(player: Player)
	local profile, info = PlayerData.get(player), Harbor.aquariumOf(player)
	if not profile or not info or profile.trainTier >= TrainingStages.count then
		return
	end
	if not inRing(player) then
		return
	end
	local tier = TrainingStages.tier(profile.trainTier + 1)
	if profile.money < tier.price then
		PlayerData.toast(player, "Not enough money", "info")
		return
	end
	profile.money -= tier.price
	profile.trainTier = tier.index
	stateOf(player).tugs = 0
	player:SetAttribute("TrainProgress", 0)
	PlayerData.changed(player)
	PlayerData.toast(player, string.upper(tier.name) .. "!", "big")
	refresh(info, tier.index, true)
	-- Новое место бывает шире: отодвинуть, чтобы игрок не стоял в пруду.
	local state = stateOf(player)
	if state.on then
		stand(player, state)
	end
end

local function tick()
	local t = now()
	for _, player in Players:GetPlayers() do
		local state = stateOf(player)
		local info = Harbor.aquariumOf(player)
		local profile = PlayerData.get(player)
		if info and profile then
			refresh(info, profile.trainTier, false)
		end
		if not profile then
			continue
		end
		local inside = inRing(player)
		if not state.on then
			if not inside then
				state.armed = true
			elseif profile.carry then
				state.armed = false -- пришёл с рыбой: убрал её в рюкзак — ещё не значит, что хочет тренироваться
			elseif state.armed and not player:GetAttribute("Casting") then
				begin(player, state)
			end
			continue
		end
		-- Отошёл от своего места — закончил. Начать снова: выйти из круга и зайти.
		local root, spot = rootOf(player), state.spot
		if not inside or not root or not spot or flat(root.Position, spot) > T.Step then
			setOn(player, state, false)
			continue
		end
		local boosted = t < state.boostUntil
		if t >= state.nextPull then
			tug(player, state, false)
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
	Remotes.TrainStop.OnServerEvent:Connect(function(player: Player)
		local state = stateOf(player)
		if state.on then
			setOn(player, state, false)
		end
	end)
	Remotes.TrainUpgrade.OnServerEvent:Connect(upgrade)
	Remotes.TrainPull.OnServerEvent:Connect(function(player: Player)
		local state = stateOf(player)
		local t = now()
		if state.on and t - state.lastTap >= T.TapCooldown then
			state.lastTap = t
			tug(player, state, true)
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
	for _, spot in workspace:WaitForChild("Harbor"):WaitForChild("Aquariums"):GetChildren() do
		local center = spot:FindFirstChild("TrainingSpot")
		if center and center:IsA("BasePart") then
			buildRing({ training = center, model = spot } :: any)
		end
	end
	task.spawn(function()
		while true do
			task.wait(0.1)
			tick()
		end
	end)
end

return Training
