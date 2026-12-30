--!strict
-- Тренировка «Вытащи со дна» (раздел 3.6, решено 21.12.2026).
-- У аквариума игрока — ведро, перед ним белый круг. Зашёл в круг — тянет из ведра удочкой сам (AFK):
-- каждый цикл из места вылетает предмет и растёт сила. Место улучшают за деньги: ведро → пруд →
-- разлом, внутри грейды. Опыт идёт с каждого рывка, предмет — прибавка сверху. Поймал кружок —
-- ускорение, ловишь подряд — ×2, ×3, ×4. Хватает денег на следующее место — оно стоит рядом.
-- Раз в 10–15 минут у всего сервера «2X TRAIN».
-- Удочку, леску и предмет на крючке рисует клиент (Controllers/TrainRod), табло над ведром —
-- Controllers/TrainingUi. Всё считает сервер; клиент шлёт только «стоп / улучшить / поймал».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Skins = require(ReplicatedStorage.Shared.Skins)
local TrainingStages = require(ReplicatedStorage.Shared.TrainingStages)
local Types = require(ReplicatedStorage.Shared.Types)
local Buckets = require(script.Parent.Parent.Game.Buckets)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Kit = require(script.Parent.Parent.Game.Kit)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local T = Config.Training
local LATE = 0.35 -- нажал в последний миг: столько прощаем задержку сети
local Training = {}

type State = {
	on: boolean,
	nextPull: number,
	boostUntil: number,
	offerUntil: number,
	nextOffer: number,
	streak: number, -- сколько кружков поймал подряд, не больше #Config.Training.Streak
	home: Types.AquariumInfo?, -- у какого аквариума стоит его следующее место
	told: number, -- про какое следующее место уже сказали
	tugs: number, -- рывков к текущему предмету
	armed: boolean, -- вышел из круга после прошлого раза: следующий вход начнёт тренировку
	spot: Vector3?, -- где стоит в круге
}

local states: { [Player]: State } = {}
local shown: { [number]: string } = {} -- какой вид места стоит у аквариума (stage:grade)
local waiting: { [number]: number } = {} -- какое следующее место стоит рядом с ним, 0 — никакого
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

-- Середина круга: перед ведром, со стороны пирса. Смотрит на ведро.
local function ringOf(info: Types.AquariumInfo): CFrame
	return info.training.CFrame * CFrame.new(0, 0, -T.Ahead) * CFrame.Angles(0, math.pi, 0)
end

-- radius — если нужно не «в самом круге», а рядом с ним.
local function inRing(player: Player, radius: number?): boolean
	local info, root = Harbor.aquariumOf(player), rootOf(player)
	if not info or not root then
		return false
	end
	local center = ringOf(info).Position
	return flat(root.Position, center) <= (radius or T.Ring)
		and math.abs(root.Position.Y - center.Y) < 9
end

-- Вид места ---------------------------------------------------------------------------
-- Ведро собирает Game/Buckets, остальное — модели pond_1…4, rift_1…4 и fountain_1…4
-- (art/harbor/training_spots.py). Нет модели — остаётся простой круг.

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

local M = Enum.Material
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Подробная модель места; Accent и Glow красит цвет грейда.
local function dressSpot(
	model: Model,
	base: CFrame,
	name: string,
	tier: TrainingStages.Tier,
	looks: { [string]: { any } }
): boolean
	local skin = Skins.place(name, base, model)
	if not skin then
		return false
	end
	looks.Glow = { tier.color, M.Neon }
	looks.Accent = looks.Accent or { tier.color:Lerp(Color3.new(1, 1, 1), 0.35), M.SmoothPlastic }
	Kit.paint(skin, looks)
	return true
end

-- Вода пруда по грейдам: мутная, чистая, светящаяся, хрустальная.
local POND_WATER: { { any } } = {
	{ rgb(116, 104, 58), M.SmoothPlastic, 0.18 },
	{ rgb(56, 176, 232), M.SmoothPlastic, 0.36 },
	{ rgb(40, 214, 170), M.Neon, 0.42 },
	{ rgb(176, 128, 255), M.SmoothPlastic, 0.3 },
}

-- Вода фонтана по грейдам: зеленоватая, лазурная, такая же с монетами, светящаяся.
local FOUNTAIN_WATER: { { any } } = {
	{ rgb(70, 150, 140), M.SmoothPlastic, 0.25 },
	{ rgb(40, 210, 220), M.SmoothPlastic, 0.35 },
	{ rgb(50, 215, 215), M.SmoothPlastic, 0.35 },
	{ rgb(40, 255, 205), M.Neon, 0.4 },
}
local FOUNTAIN_STONE: { { any } } = {
	{ rgb(158, 154, 142), M.Slate },
	{ rgb(250, 247, 238), M.Marble },
	{ rgb(250, 244, 228), M.Marble },
	{ rgb(252, 250, 244), M.Marble },
}
local FOUNTAIN_ACCENT = {
	rgb(255, 214, 120), -- цветы
	rgb(255, 190, 200), -- жемчуг
	rgb(255, 110, 110), -- коралловая плитка
	rgb(0, 206, 150), -- изумруды
}

local STAGE_BUILDERS: { [string]: Builder } = {
	bucket = {
		radius = Buckets.Radius,
		label = 6.8,
		build = function(model, base, tier)
			Buckets.build(model, base, tier.grade)
			Kit.body(model, base * CFrame.new(0, 1.6, 0), Vector3.new(3.4, 3.2, 3.4))
		end,
	},
	pond = {
		radius = 5,
		build = function(model, base, tier)
			local water = POND_WATER[tier.grade]
			local top = disc(model, base * CFrame.new(0, 0.12, 0), 0.14, 8, {
				Name = "Water",
				Color = water[1],
				Material = water[2],
				Transparency = water[3],
				Reflectance = 0.12,
			})
			if tier.grade >= 3 then
				local light = Instance.new("PointLight")
				light.Color = tier.color
				light.Range = 12
				light.Brightness = 0.5
				Kit.nightLight(light)
				light.Parent = top
			end
			dressSpot(model, base, "pond_" .. tier.grade, tier, {
				Bed = { rgb(134, 112, 78), M.Mud },
				Stone = { rgb(150, 150, 146), M.Slate },
				Moss = { rgb(92, 158, 62), M.Grass },
				Reed = { rgb(112, 170, 70), M.SmoothPlastic },
				Wood = { rgb(112, 76, 48), M.Wood },
				-- Лотосы розовые, ножки грибов кремовые, кристаллы прозрачнее свечения.
				Accent = if tier.grade == 2
					then { rgb(255, 150, 200), M.SmoothPlastic }
					elseif tier.grade == 3 then { rgb(236, 246, 226), M.SmoothPlastic }
					elseif tier.grade == 4 then { rgb(214, 180, 255), M.Glacier }
					else { rgb(150, 142, 126), M.Slate },
			})
		end,
	},
	rift = {
		radius = 5.2,
		build = function(model, base, tier)
			local dark = rgb(66, 58, 72)
			local done = dressSpot(model, base, "rift_" .. tier.grade, tier, {
				Ground = { dark, M.Basalt },
				Rock = { rgb(78, 68, 86), M.Rock },
				Accent = if tier.grade == 3
					then { rgb(120, 44, 168), M.SmoothPlastic }
					elseif tier.grade == 1 then { rgb(120, 104, 100), M.Rock }
					else { tier.color:Lerp(Color3.new(1, 1, 1), 0.3), M.Glacier },
			})
			if not done then
				disc(model, base, 0.2, 10, { Color = dark, Material = M.Slate })
			end
			-- Отсюда уходит леска: колодец посередине.
			local hole = disc(model, base * CFrame.new(0, 0.1, 0), 0.12, 1.7, {
				Name = "Water",
				Color = tier.color,
				Material = M.Neon,
			})
			local light = Instance.new("PointLight")
			light.Color = tier.color
			light.Range = 8 + 2 * tier.grade
			light.Brightness = 0.7
			light.Parent = hole
			local spark = Instance.new("ParticleEmitter")
			spark.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			spark.Color = ColorSequence.new(tier.color)
			spark.LightEmission = 0.8
			spark.Rate = 8
			spark.Lifetime = NumberRange.new(1.4, 2.4)
			spark.Speed = NumberRange.new(2, 5)
			spark.SpreadAngle = Vector2.new(24, 24)
			spark.EmissionDirection = Enum.NormalId.Right -- цилиндр лежит на боку: вверх — это X
			spark.Size = NumberSequence.new(0.35, 0)
			spark.Parent = hole
		end,
	},
	fountain = {
		radius = 5.2,
		label = 8.8, -- выше трезубца
		build = function(model, base, tier)
			local grade = tier.grade
			local water = FOUNTAIN_WATER[grade]
			local top = disc(model, base * CFrame.new(0, 0.56, 0), 0.12, 7.95, {
				Name = "Water",
				Color = water[1],
				Material = water[2],
				Transparency = water[3],
				Reflectance = 0.12,
			})
			if grade >= 2 then
				local light = Instance.new("PointLight")
				light.Color = tier.color
				light.Range = 8 + 2 * grade
				light.Brightness = 0.6
				Kit.nightLight(light)
				light.Parent = top
			end
			dressSpot(model, base, "fountain_" .. grade, tier, {
				Stone = FOUNTAIN_STONE[grade],
				Bed = if grade == 1
					then { rgb(96, 92, 80), M.Slate }
					else { rgb(52, 150, 150), M.SmoothPlastic },
				Moss = { rgb(98, 164, 70), M.Grass },
				Gold = { rgb(255, 190, 46), M.SmoothPlastic },
				Tile = { rgb(30, 190, 196), M.SmoothPlastic },
				Jet = { rgb(150, 240, 250), M.Neon },
				Dark = { rgb(30, 34, 50), M.SmoothPlastic },
				Accent = { FOUNTAIN_ACCENT[grade], M.SmoothPlastic },
			})
		end,
	},
}

-- Середина ведра на земле.
local function anchorFor(info: Types.AquariumInfo): CFrame
	return info.training.CFrame
end

-- Белый круг на земле перед ведром: видно, куда встать. Рисуется один раз.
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
	-- Четверть оборота: слово читается, когда смотришь на ведро.
	plate.CFrame = ringOf(info) * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, -math.pi / 2, 0)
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
	-- Внутри — тонкое кольцо, гантель и слово: понятно без чтения.
	local thin = circle:Clone()
	thin.Size = UDim2.new(1, -70, 1, -70)
	thin.BackgroundTransparency = 1
	local thinLine = thin:FindFirstChildOfClass("UIStroke")
	if thinLine then
		thinLine.Thickness = 4
		thinLine.Transparency = 0.4
	end
	thin.Parent = gui
	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.4)
	icon.Size = UDim2.fromScale(0.36, 0.36)
	icon.BackgroundTransparency = 1
	icon.Image = "rbxassetid://72595682159397" -- рука с мышцей (client/Ui, ICONS)
	icon.ImageRectOffset = Vector2.new(768, 512)
	icon.ImageRectSize = Vector2.new(256, 256)
	icon.Parent = gui
	local word = Instance.new("TextLabel")
	word.AnchorPoint = Vector2.new(0.5, 0.5)
	word.Position = UDim2.fromScale(0.5, 0.68)
	word.Size = UDim2.fromScale(0.6, 0.17)
	word.BackgroundTransparency = 1
	word.TextScaled = true
	word.TextColor3 = Color3.new(1, 1, 1)
	word.Text = "TRAIN"
	word.Parent = gui
	Kit.inked(word, 6)
	plate.Parent = info.model
end

-- Место вырастает из земли. Невидимое (Anchor) не трогаем: по нему ставят табло.
local function rise(model: Model, delayTime: number)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") and p.Name ~= "Anchor" then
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
				{ CFrame = target, Transparency = alpha }
			):Play()
		end
	end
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
	gui.Name = "StageLabel" -- хозяин видит вместо неё своё табло (Controllers/TrainingUi)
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
	Kit.inked(label, 3)
	-- Под именем — сколько опыта даёт предмет отсюда.
	local power = label:Clone()
	power:ClearAllChildren()
	power.Position = UDim2.fromScale(0, 0.52)
	power.Size = UDim2.fromScale(1, 0.44)
	power.TextColor3 = Color3.fromRGB(255, 214, 90)
	power.Text = "+" .. Format.big(tier.gain) .. " XP"
	power.Parent = gui
	Kit.inked(power, 3)

	if animate then
		rise(model, if old then 0.5 else 0)
	end
	model.Parent = info.model
end

-- Следующее место, на которое уже хватает денег: стоит рядом, вполовину меньше. index 0 — убрать.
-- Табличку с кнопкой над ним рисует Controllers/TrainingUi, только хозяину.
local function showNext(info: Types.AquariumInfo, index: number)
	if (waiting[info.index] or 0) == index then
		return
	end
	waiting[info.index] = index
	local old = info.model:FindFirstChild("TrainNext")
	if old then
		old:Destroy()
	end
	if index == 0 then
		return
	end
	local tier, current = TrainingStages.tier(index), TrainingStages.tier(index - 1)
	local builder = STAGE_BUILDERS[T.Stages[tier.stage].id]
	local scale = T.NextScale[tier.stage]
	local aside = STAGE_BUILDERS[T.Stages[current.stage].id].radius
		+ builder.radius * scale
		+ T.NextGap
	local base = anchorFor(info) * CFrame.new(-aside, 0, 0.3)
	local model = Instance.new("Model")
	model.Name = "TrainNext"
	builder.build(model, base, tier)
	local anchor =
		piece(model, { Name = "Anchor", Size = Vector3.one, CFrame = base, Transparency = 1 })
	model.PrimaryPart = anchor
	model:ScaleTo(scale)
	model:PivotTo(base)
	for _, p in model:GetDescendants() do
		if p:IsA("BasePart") then
			p.CanCollide = false
		end
	end
	model:SetAttribute("Tier", index)
	rise(model, 0)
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
		state.offerUntil, state.boostUntil, state.streak = 0, 0, 0
		player:SetAttribute("TrainOffer", 0)
		player:SetAttribute("TrainBoost", 0)
		player:SetAttribute("TrainStreak", 0)
	end
end

-- Идёт ли сейчас общий «2X TRAIN».
local function rushing(): boolean
	local untilAt = workspace:GetAttribute("TrainRush")
	return typeof(untilAt) == "number" and now() < untilAt
end

-- Ускорение кружка: 1, 2, 3 или 4. Рывки чаще не больше чем вдвое — дальше растёт сам опыт.
local function boostOf(state: State): number
	return if now() < state.boostUntil then T.Streak[math.max(1, state.streak)] else 1
end

-- Опыт за один предмет вместе с рывками к нему.
local function worth(profile: Types.Profile, state: State): number
	local tier = TrainingStages.tier(profile.trainTier)
	return tier.gain
		* Fishing.rod(profile.equipped).xp
		* math.max(1, boostOf(state) / 2)
		* (if rushing() then 2 else 1)
end

local function reward(player: Player, state: State)
	local profile = PlayerData.get(player)
	local info = Harbor.aquariumOf(player)
	if not profile or not info then
		return
	end
	local tier = TrainingStages.tier(profile.trainTier)
	profile.trainLevel += 1
	-- Опыт: место даёт базу, удочка её умножает. Часть уже пришла с рывками.
	local gain = math.max(1, math.floor(worth(profile, state) * (1 - T.TugShare) + 0.5))
	PlayerData.addXp(player, gain)
	-- Предмет решает сервер; редко вместо него мешок с деньгами.
	local item: string
	local bonus = 0
	if rng:NextNumber() < T.MoneyBagChance then
		item = "Money Bag"
		bonus =
			math.max(T.MoneyBagMin, math.floor(PlayerData.totalIncome(profile) * T.MoneyBagSeconds))
		profile.money += bonus
		PlayerData.changed(player)
		PlayerData.toast(player, "MONEY BAG! +$" .. Format.big(bonus), "big")
	else
		local pool = TrainingStages.items(tier)
		item = pool[rng:NextInteger(1, #pool)]
	end
	Remotes.TrainItem:FireAllClients(player, item, tier.stage, gain, bonus)
end

-- Рывок: шкала растёт, полная шкала — предмет и опыт.
local function tug(player: Player, state: State)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local tier = TrainingStages.tier(profile.trainTier)
	local need = T.TugsPerItem[math.clamp(tier.stage, 1, #T.TugsPerItem)]
	state.tugs += 1
	local gain = math.max(1, math.floor(worth(profile, state) * T.TugShare / need + 0.5))
	PlayerData.addXp(player, gain)
	Remotes.TrainTug:FireAllClients(player, tier.stage, gain, boostOf(state))
	if state.tugs >= need then
		state.tugs -= need
		reward(player, state)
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
		boostUntil = 0,
		offerUntil = 0,
		nextOffer = 0,
		streak = 0,
		home = nil,
		told = 0,
		tugs = 0,
		armed = true,
		spot = nil,
	}
	states[player] = state
	return state
end

-- Поставить игрока в середину круга, лицом к ведру и к своему аквариуму.
local function stand(player: Player, state: State): boolean
	local info, root, character = Harbor.aquariumOf(player), rootOf(player), player.Character
	if not info or not root or not character then
		return false
	end
	local ring = ringOf(info)
	local center = ring.Position
	-- Высота от земли, а не как вошёл: в прыжке игрок завис бы над ведром.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local tall = if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15
		then humanoid.HipHeight + root.Size.Y / 2
		else 3
	local at = Vector3.new(center.X, center.Y + tall, center.Z)
	local toRoot = root.CFrame:ToObjectSpace(character:GetPivot())
	character:PivotTo(CFrame.lookAlong(at, ring.LookVector) * toRoot)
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
	state.nextOffer = t + rng:NextNumber(T.BoostFirst[1], T.BoostFirst[2])
end

-- Закончить тренировку из другой системы (Systems/Kraken): дальше персонажем управляет она.
function Training.stop(player: Player)
	local state = states[player]
	if state and state.on then
		setOn(player, state, false)
	end
end

local function upgrade(player: Player)
	local profile, info = PlayerData.get(player), Harbor.aquariumOf(player)
	if not profile or not info or profile.trainTier >= TrainingStages.count then
		return
	end
	if not inRing(player, T.Reach) then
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
end

-- Хватает на следующее место — оно появляется рядом. Если игрок не у себя, один раз говорим об этом.
local function offerNext(
	player: Player,
	state: State,
	info: Types.AquariumInfo,
	profile: Types.Profile
)
	local index = profile.trainTier + 1
	if index > TrainingStages.count or profile.money < TrainingStages.tier(index).price then
		showNext(info, 0)
		return
	end
	showNext(info, index)
	state.home = info
	if state.told < index and not player:GetAttribute("Casting") then
		state.told = index
		if not inRing(player, T.Reach) then
			local tier = TrainingStages.tier(index)
			PlayerData.toast(player, string.upper(tier.name) .. " IS READY! TRAIN FASTER!", "good")
		end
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
			offerNext(player, state, info, profile)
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
		local boosted = boostOf(state) > 1
		if t >= state.nextPull then
			tug(player, state)
			state.nextPull = t + T.PullInterval / (if boosted then 2 else 1)
		end
		-- Кружок появляется сам и ждёт BoostShow секунд. Не поймал — серия начинается сначала.
		if state.offerUntil > 0 then
			if t > state.offerUntil + LATE then
				state.offerUntil, state.streak = 0, 0
				state.nextOffer = t + rng:NextNumber(T.BoostEvery[1], T.BoostEvery[2])
				player:SetAttribute("TrainStreak", 0)
				player:SetAttribute("TrainOffer", 0)
			end
		elseif not boosted and t >= state.nextOffer then
			state.offerUntil = t + T.BoostShow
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
	Remotes.TrainBoost.OnServerEvent:Connect(function(player: Player)
		local state = stateOf(player)
		local t = now()
		if state.on and t <= state.offerUntil + LATE then
			state.offerUntil = 0
			state.streak = math.min(state.streak + 1, #T.Streak)
			state.boostUntil = t + T.BoostTime
			state.nextOffer = state.boostUntil + rng:NextNumber(T.BoostEvery[1], T.BoostEvery[2])
			player:SetAttribute("TrainStreak", state.streak)
			player:SetAttribute("TrainBoost", state.boostUntil)
			player:SetAttribute("TrainOffer", 0)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		local state = states[player]
		if state and state.home then
			showNext(state.home, 0) -- его деньги ушли вместе с ним
		end
		states[player] = nil
	end)
	for _, tank in workspace:WaitForChild("Harbor"):WaitForChild("Aquariums"):GetChildren() do
		local center = tank:FindFirstChild("TrainingSpot")
		if center and center:IsA("BasePart") then
			buildRing({ training = center, model = tank } :: any)
		end
	end
	task.spawn(function()
		while true do
			task.wait(0.1)
			tick()
		end
	end)
	-- Общий «2X TRAIN»: начало и конец лежат в атрибутах, отсчёт рисует Controllers/Hud.
	task.spawn(function()
		local R = T.Rush
		local wait = R.First
		while true do
			local from = now() + wait
			workspace:SetAttribute("TrainRushNext", from)
			while now() < from do
				task.wait(0.5)
			end
			workspace:SetAttribute("TrainRush", from + R.Time)
			for _, player in Players:GetPlayers() do
				if not player:GetAttribute("Casting") then
					PlayerData.toast(player, "2X TRAIN! " .. R.Time // 60 .. " MINUTES!", "big")
				end
			end
			while rushing() do
				task.wait(0.5)
			end
			wait = rng:NextNumber(R.Every[1], R.Every[2])
		end
	end)
end

return Training
