--!strict
-- Яйцо вытаскивают из воды (Controllers/Cast, после погружения). Всё само, тапать не нужно:
--   подъём — удочка гнётся, под водой светится яйцо из кубиков, на каждый рывок добавляется
--     икс: редкость, размер, мутация, точность, серия; пятна на яйце меняют цвет вместе со
--     счётом;
--   прыжок — столб воды, яйцо летит дугой с замедлением и падает в поднятые руки;
--   вылупление — яйцо растёт вместе с иксом, скорлупа трескается светом, кубики разлетаются,
--     рыба, имя, деньги. Камера отъезжает ровно настолько, чтобы улов влез в кадр целиком.
-- Все иксы и деньги приходят от сервера (Systems/Fishing).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Egg = require(script.Parent.Egg)
local FishFx = require(script.Parent.FishFx)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local RodBend = require(script.Parent.RodBend)
local ScreenFx = require(script.Parent.ScreenFx)
local SeaFx = require(script.Parent.SeaFx)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local HaulScene = {}

local H = Config.Haul
local WATER = Config.Harbor.WaterLevel
local WHITE = Color3.new(1, 1, 1)
local LEAP = 1.35 -- секунд летит яйцо
local EDGE = Config.Harbor.Pier.StemLength + Config.Harbor.Pier.BarWidth -- край пирса, дальше вода
local FOV = 50 -- в руках: и яйцо, и рыба

-- Что сцене нужно от катсцены заброса.
export type Stage = {
	gui: ScreenGui,
	stand: Vector3, -- точка на пирсе, где стоит двойник
	land: Vector3, -- куда упал крючок
	hook: Model,
	rod: RodBend.Rod?,
	alive: () -> boolean,
	view: (frame: ((dt: number) -> ())?) -> (), -- кадр сцены
	tap: (action: (() -> ())?) -> (), -- что делает тап
	pose: (name: string) -> (),
	tug: () -> (), -- двойник дёрнул удочку
	cut: () -> (), -- улов в руках: леска больше не нужна
	ask: () -> (), -- тянем: пусть сервер посчитает
	haul: () -> Types.HaulResult?, -- его ответ
}

local function sound(id: string, volume: number): Sound
	return Ui.new("Sound", {
		SoundId = "rbxasset://sounds/" .. id,
		Volume = volume,
		Parent = SoundService,
	})
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function times(value: number): string
	return "×" .. (if value >= 1000 then Format.big(value) else string.format("%.4g", value))
end

local BACK = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local function pop(scale: UIScale, from: number)
	scale.Scale = from
	TweenService:Create(scale, BACK, { Scale = 1 }):Play()
end

-- Интерфейс --------------------------------------------------------------------------------------

type Chip = { title: string, value: number, color: Color3 }

local function buildUi(gui: ScreenGui)
	-- Счёт: крупный общий икс, под ним ряд плашек, из которых он сложился.
	local score = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.91, -10),
		Size = UDim2.fromOffset(900, 190),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Ui.scaled(score)
	local center = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(450, 56),
		Size = UDim2.fromOffset(500, 104),
		BackgroundTransparency = 1,
		Parent = score,
	})
	local total = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		FontFace = Ui.GOTHAM,
		Text = "×1",
		Tone = Ui.GOLD,
		Edge = Color3.fromRGB(70, 34, 0),
		Outline = 6,
		Parent = center,
	})
	Ui.extrude(total, Color3.fromRGB(70, 34, 0), 5)
	local totalScale = Ui.new("UIScale", { Parent = center })
	local row = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromOffset(450, 116),
		Size = UDim2.fromOffset(900, 66),
		BackgroundTransparency = 1,
		Parent = score,
	})
	Ui.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = row,
	})

	-- Кого поймал: редкость, имя, шанс, доход и деньги.
	local card = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.91, -6),
		Size = UDim2.fromOffset(820, 200),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Ui.scaled(card)
	local function line(y: number, height: number, outline: number): TextLabel
		return Ui.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.fromOffset(820, height),
			Outline = outline,
			Parent = card,
		})
	end
	local rarity = line(0, 56, 5)
	local name = line(56, 48, 5)
	local info = line(105, 28, 3)
	local cash = line(134, 62, 5)
	cash.FontFace = Ui.GOTHAM
	Ui.tone(cash, Ui.MONEY)
	for _, label in { rarity, name, cash } do
		Ui.extrude(label, Ui.INK, 3)
	end
	return {
		score = score,
		total = total,
		totalScale = totalScale,
		row = row,
		card = card,
		cardScale = card:FindFirstChildOfClass("UIScale"),
		rarity = rarity,
		name = name,
		info = info,
		cash = cash,
	}
end

-- Плашка икса: цветной кубик с подписью и числом.
local function chip(parent: Instance, order: number)
	local frame = Ui.new("Frame", {
		Size = UDim2.fromOffset(150, 62),
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	})
	local scale = Ui.new("UIScale", { Parent = frame })
	local body: Frame? = nil
	return function(info: Chip)
		if body then
			body:Destroy()
		end
		local panel = Ui.panel({
			Size = UDim2.fromScale(1, 1),
			Parent = frame,
		}, Ui.theme(info.color).face)
		body = panel
		local edge = Ui.deep(info.color, 0.84)
		Ui.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 6),
			Size = UDim2.new(1, -16, 0, 20),
			Text = info.title,
			Edge = edge,
			Outline = 2.4,
			ZIndex = 3,
			Parent = panel,
		})
		Ui.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -5),
			Size = UDim2.new(1, -16, 0, 32),
			FontFace = Ui.GOTHAM,
			Text = times(info.value),
			Edge = edge,
			Outline = 3,
			ZIndex = 3,
			Parent = panel,
		})
		pop(scale, 1.5)
	end
end

-- Монеты -----------------------------------------------------------------------------------------

type Coin = { part: BasePart, at: Vector3, speed: Vector3, spin: Vector3, floor: number }

local function burst(folder: Instance, at: Vector3, count: number, floor: number): { Coin }
	local coins: { Coin } = {}
	for _ = 1, count do
		local d = 0.55 + math.random() * 0.4
		local part = Ui.new("Part", {
			Name = "Coin",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.14, d, d),
			Position = at,
			Color = Color3.fromRGB(255, 200 + math.random(-20, 20), 54),
			Material = Enum.Material.Metal,
			Reflectance = 0.25,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = folder,
		})
		local a = math.random() * math.pi * 2
		local out = 3 + math.random() * 7
		table.insert(coins, {
			part = part,
			at = at,
			speed = Vector3.new(
				math.cos(a) * out,
				9 + math.random() * 10,
				math.sin(a) * out * 0.7 + 2
			),
			spin = Vector3.new(
				math.random() * 14 - 7,
				math.random() * 14 - 7,
				math.random() * 14 - 7
			),
			floor = floor,
		})
	end
	return coins
end

local function moveCoins(coins: { Coin }, dt: number)
	for _, coin in coins do
		coin.speed -= Vector3.new(0, 38 * dt, 0)
		coin.at += coin.speed * dt
		if coin.at.Z > EDGE then
			if coin.at.Y < WATER then
				coin.part.Transparency = 1 -- улетела за край и утонула
			end
		elseif coin.at.Y < coin.floor and coin.speed.Y < 0 then
			coin.at = Vector3.new(coin.at.X, coin.floor, coin.at.Z)
			coin.speed *= Vector3.new(0.55, -0.38, 0.55)
			coin.spin *= 0.6
		end
		local turn = coin.spin * dt
		coin.part.CFrame = CFrame.new(coin.at)
			* coin.part.CFrame.Rotation
			* CFrame.Angles(turn.X, turn.Y, turn.Z)
	end
end

-- Сцена ------------------------------------------------------------------------------------------

local ui: any = nil
local sounds: { [string]: Sound } = {}
local folder: Folder? = nil
local churn: SeaFx.Churn? = nil

-- Убрать всё, что сцена поставила в мир. Зовётся и при обычном конце, и при обрыве.
function HaulScene.clear()
	if ui then
		ui.score.Visible = false
		ui.card.Visible = false
	end
	if churn then
		churn.stop()
		churn = nil
	end
	if folder then
		folder:Destroy()
		folder = nil
	end
end

function HaulScene.play(stage: Stage, caught: Types.CatchResult, extra: any)
	HaulScene.clear()
	ui = ui or buildUi(stage.gui)
	if not next(sounds) then
		sounds.tug = sound("clickfast.wav", 0.5)
		sounds.step = sound("electronicpingshort.wav", 0.6)
		sounds.whoosh = sound("swoosh.wav", 0.8)
		sounds.water = sound("impact_water.mp3", 1)
		sounds.slam = sound("bass.wav", 0.9)
		sounds.win = sound("victory.wav", 0.55)
	end
	local function play(name: string, speed: number)
		sounds[name].PlaybackSpeed = speed
		sounds[name]:Play()
	end
	local alive = stage.alive
	local rod = stage.rod
	local camera = workspace.CurrentCamera
	local place: Folder = Ui.new("Folder", { Name = "Haul", Parent = workspace })
	folder = place

	local species = Config.FishById[caught.fish.id]
	local rank = 1
	for i, r in Config.Rarities do
		if r.id == species.rarity then
			rank = i
		end
	end
	local size = Fishing.sizeById(caught.fish.size)
	local mutation = Fishing.mutationById(caught.fish.mutation)
	local tint = FishFx.color(species.rarity)
	local hype = ScreenFx.hype(species.rarity)

	-- Рыба ждёт внутри: строим заранее, чтобы в миг раскрытия кадр не дёрнулся.
	local fish = FishModel.create(
		caught.fish.id,
		math.max(Fishing.girth(caught.fish.id, caught.fish.size, 16), 2.4),
		caught.fish.mutation
	)
	local extents = fish:GetExtentsSize()
	local tilt = FishModel.tilt(fish)
	local long = math.max(extents.X, extents.Y, extents.Z)
	local full = fish:GetScale()

	local egg = Egg.build(place, caught.zone)
	-- Из воды выходит яйцо по рыбе, а в руках дорастает по общему иксу.
	local grown = math.clamp(0.66 + long * 0.045, 0.8, 1.25)
	local eggSize = 0.7
	local glowPart = Ui.new("Part", {
		Name = "EggLight",
		Size = Vector3.one * 0.2,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = place,
	})
	local glow = Ui.new("PointLight", {
		Color = WHITE,
		Brightness = 1.4,
		Range = 16,
		Shadows = false,
		Parent = glowPart,
	})
	local function putHook(at: Vector3)
		stage.hook:PivotTo(CFrame.new(at + Vector3.new(0, 1.6, 0)))
	end

	-- 1. Подъём. Камера за плечом: видно залив, удочку и яйцо под водой.
	stage.ask()
	local stand = stage.stand
	local far = stage.land:Lerp(stand * Vector3.new(1, 0, 1), 0.2)
	local near = Vector3.new(stand.X, WATER, stand.Z + 15)
	local goal, pulled = 0, 0 -- 0 — далеко, 1 — у пирса; догоняет рывки плавно
	local shake = 0
	local from = os.clock()
	local spot = far
	local wet = SeaFx.churn(1.2)
	churn = wet
	stage.pose("haul")
	if rod then
		rod.goal = 0.9
		rod.kick(6)
	end
	for _, old in ui.row:GetChildren() do
		if old:IsA("Frame") then
			old:Destroy()
		end
	end
	ui.total.Text = "×1"
	ui.totalScale.Scale = 0.01
	ui.score.Visible = true

	local eyeA = stand + Vector3.new(6.2, 6.4, -8.5)
	camera.CFrame = CFrame.lookAt(eyeA, stand + Vector3.new(-1.5, 0.5, 16))
	camera.FieldOfView = 64
	local rippleAt = 0
	stage.view(function(dt: number)
		local t = os.clock() - from
		pulled += (goal - pulled) * (1 - math.exp(-4 * dt))
		shake *= math.exp(-8 * dt)
		eggSize += ((0.7 + (grown - 0.7) * pulled) - eggSize) * (1 - math.exp(-6 * dt))
		-- Яйцо ходит восьмёркой и с каждым рывком всплывает ближе к пирсу.
		local wide = 4.2 - 3 * pulled
		local a = t * 2.3
		spot = far:Lerp(near, pulled)
			+ Vector3.new(math.sin(a) * wide, 0, math.sin(a * 2) * wide * 0.4)
		local depth = 0.9 + 2.4 * (1 - pulled) - 0.9 * shake
		local at = Vector3.new(spot.X, WATER - depth, spot.Z)
		local wobble = CFrame.Angles(math.sin(t * 5) * 0.16, t * 1.5, math.sin(t * 6.1) * 0.2)
		egg.place(CFrame.new(at) * wobble, eggSize * (1 + 0.16 * shake))
		glowPart.CFrame = CFrame.new(at)
		wet.part.Position = Vector3.new(spot.X, WATER + 0.7, spot.Z)
		wet.power(0.2 + 0.6 * pulled + shake * 0.4)
		putHook(at + Vector3.new(0, egg.height * eggSize * 0.45, 0))
		if t > rippleAt then
			rippleAt = t + 0.5 - 0.2 * pulled
			SeaFx.splash(spot, 0.7 + 0.6 * pulled)
		end
		if rod then
			-- Кончик смотрит на яйцо и вверх; рывок задирает удочку.
			local flat = (spot - stand) * Vector3.new(1, 0, 1)
			rod.aim = flat.Unit + Vector3.new(0, 0.85 + 0.5 * shake, 0)
			rod.goal = 1.05 + 0.5 * pulled + math.noise(t * 5, 3) * 0.18
		end
		local jolt = Vector3.new(math.noise(t * 22, 1), math.noise(t * 22, 7), 0) * shake * 0.5
		local eye = eyeA + Vector3.new(-1.2 * pulled, 0.4 * pulled, 2.4 * pulled) + jolt
		local aim = stand + Vector3.new(-1.5, 0.5, 16):Lerp(Vector3.new(0, -1.2, 14), pulled)
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, aim), 1 - math.exp(-8 * dt))
		camera.FieldOfView += (64 - 10 * pulled - 4 * shake - camera.FieldOfView) * (1 - math.exp(
			-8 * dt
		))
	end)
	task.wait(H.PullStart)
	local waited = os.clock()
	while alive() and not stage.haul() and os.clock() - waited < 2 do
		task.wait()
	end
	local haul = stage.haul()
	if not alive() or not haul then
		return
	end

	-- Рывок: удочка дёрнулась, счёт вырос. power — насколько громко.
	local total = 1
	local function tug(power: number)
		stage.tug()
		shake = math.min(1.2, shake + 0.45 + 0.4 * power)
		if rod then
			rod.kick(7 + 5 * power)
		end
		SeaFx.splash(spot, 1 + power)
		ui.total.Text = times(total)
		pop(ui.totalScale, 1.35 + 0.35 * power)
		if power > 0.35 then
			ScreenFx.shake(0.5 * power)
		end
	end

	-- Редкость поднимается по ступеням до настоящей: чем реже, тем дольше надежда.
	local others: { Chip } = {}
	if haul.size > 1 then
		table.insert(
			others,
			{ title = string.upper(size.name), value = haul.size, color = Ui.PINK }
		)
	end
	if mutation and haul.mutation > 1 then
		table.insert(others, {
			title = string.upper(mutation.name),
			value = haul.mutation,
			color = mutation.color,
		})
	end
	if haul.timing > 1 then
		table.insert(others, {
			title = if caught.timing == "frame"
				then "FRAME PERFECT"
				elseif caught.timing == "perfect" then "PERFECT"
				else "GOOD",
			value = haul.timing,
			color = Color3.fromRGB(40, 214, 200),
		})
	end
	if haul.streak > 1 then
		table.insert(others, {
			title = "STREAK " .. tostring(extra.streak or 2),
			value = haul.streak,
			color = Color3.fromRGB(255, 140, 50),
		})
	end
	local steps = rank + #others
	local first = chip(ui.row, 0)
	for i = 1, rank do
		local r = Config.Rarities[i]
		local color = FishFx.color(r.id)
		local share = (i - 1) / (#Config.Rarities - 1)
		first({ title = string.upper(r.name), value = r.income, color = color })
		total = r.income
		egg.gems(color, share > 0.25)
		glow.Color = color
		glow.Brightness = 1.4 + 2.4 * share
		glow.Range = 16 + 10 * share
		goal = i / steps
		tug(share)
		play("step", 0.8 + i * 0.1)
		if i >= 5 then
			ScreenFx.flash(color, 0.12 + 0.12 * share, 0.3)
			ScreenFx.darken((share - 0.4) * 0.8, color, 0.25)
		end
		task.wait(H.RarityStep + (if i >= rank - 1 then 0.1 else 0))
		if not alive() then
			return
		end
	end
	for k, one in others do
		chip(ui.row, k)(one)
		total *= one.value
		goal = (rank + k) / steps
		tug(math.clamp(math.log(one.value, 2) / 5, 0.15, 1))
		play("step", 1 + (rank + k) * 0.08)
		task.wait(H.ChipStep)
		if not alive() then
			return
		end
	end
	total = haul.total
	ui.total.Text = times(total)
	task.wait(0.3)
	if not alive() then
		return
	end

	-- 2. Прыжок: столб воды, дуга с зависанием наверху, поднятые руки.
	play("water", 0.7)
	play("whoosh", 0.7)
	ScreenFx.shake(0.5 + 0.7 * hype)
	ScreenFx.flash(tint:Lerp(WHITE, 0.5), 0.2 + 0.3 * hype, 0.4)
	local out = Vector3.new(spot.X, WATER, spot.Z)
	SeaFx.geyser(out, math.clamp(0.9 + long * 0.1, 1.1, 1.9))
	wet.stop()
	churn = nil
	if rod then
		rod.aim = Vector3.new(0, 1, 0.35)
		rod.goal = 0.15
		rod.kick(-26)
	end
	local wake = Ui.new("Part", {
		Name = "Wake",
		Size = Vector3.one * 0.2,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = place,
	})
	local tall = egg.height * grown
	Ui.new("Trail", {
		Attachment0 = Ui.new(
			"Attachment",
			{ Position = Vector3.new(0, tall * 0.3, 0), Parent = wake }
		),
		Attachment1 = Ui.new(
			"Attachment",
			{ Position = Vector3.new(0, -tall * 0.3, 0), Parent = wake }
		),
		Lifetime = 0.45,
		LightEmission = 0.7,
		Color = ColorSequence.new(WHITE, tint),
		Transparency = NumberSequence.new(0.45, 1),
		WidthScale = NumberSequence.new(1, 0.2),
		Parent = wake,
	})
	-- Вода стекает, пока оно летит.
	local drip = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(230, 248, 255)),
		LightEmission = 0.4,
		Rate = 70,
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -40, 0),
		Size = NumberSequence.new(0.34, 0.08),
		Parent = wake,
	})

	-- Кадр для улова в руках: предмет от bottom высотой high и шириной wide встаёт целиком между
	-- верхней чёрной полосой и надписями, которым внизу оставлена доля room.
	local function shot(bottom: number, high: number, wide: number, room: number)
		local view = camera.ViewportSize
		local half = math.tan(math.rad(FOV / 2))
		local top = 0.13
		local usable = 1 - top - room
		local away = math.max(
			high / (2 * half * usable),
			wide / (2 * half * 0.78 * view.X / math.max(1, view.Y)),
			13
		) + wide * 0.3
		local drop = (0.5 - top - usable / 2) * 2 * away * half
		local aim = Vector3.new(stand.X, bottom + high / 2 - drop, stand.Z)
		local eye = aim + Vector3.new(-0.38, 0, 0.925) * away
		return Vector3.new(eye.X, math.max(eye.Y, WATER + 3), eye.Z), aim
	end
	local HANDS = stand.Y + 7.3 -- поднятые ладони
	local eggTop = Vector3.new(stand.X, HANDS + tall / 2, stand.Z)
	local eggEye, eggAim = shot(HANDS - 1, tall + 1.5, tall, 0.36)
	local leapAt = os.clock()
	local eyeB = camera.CFrame.Position
	local start = out - Vector3.new(0, 1.5, 0)
	local pose = "haul"
	stage.view(function(dt: number)
		local t = math.clamp((os.clock() - leapAt) / LEAP, 0, 1)
		-- Быстро вырвалось, зависло наверху, быстро упало в руки.
		local u = 0.42 * t + 0.58 * (0.5 + 4 * (t - 0.5) ^ 3)
		local at = start:Lerp(eggTop, u) + Vector3.new(0, math.sin(u * math.pi) * 9, 0)
		local roll = (1 - smooth(t * 1.15)) * math.pi * 3
		egg.place(CFrame.new(at) * CFrame.Angles(roll, t * 5, roll * 0.5), grown)
		wake.CFrame = CFrame.new(at)
		glowPart.CFrame = CFrame.new(at)
		putHook(at + Vector3.new(0, tall * 0.45, 0))
		if t > 0.62 and pose == "haul" then
			pose = "carry"
			stage.pose("carry")
			if rod then
				rod.aim = Vector3.new(-0.75, 1, -0.15) -- в отведённой руке, улов не закрывает
			end
		end
		-- Камера перелетает со спины на сторону моря и смотрит на яйцо.
		local k = smooth(t * 1.05)
		local side = Vector3.new(-11 * math.sin(k * math.pi), 2.5 * math.sin(k * math.pi), 0)
		local eye = eyeB:Lerp(eggEye, k) + side
		local aim = at:Lerp(eggAim, smooth((t - 0.55) / 0.45))
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, aim), 1 - math.exp(-14 * dt))
		camera.FieldOfView += (52 - camera.FieldOfView) * (1 - math.exp(-5 * dt))
	end)
	task.wait(LEAP)
	if not alive() then
		return
	end

	-- 3. Скорлупа трескается: свет изнутри, яйцо дрожит всё сильнее.
	drip.Rate = 0
	stage.cut()
	play("slam", 0.8)
	ScreenFx.shake(0.4)
	SeaFx.splash(stand + Vector3.new(0, 0, 6), 1)
	local crackAt = os.clock()
	-- Икс ×1 — яйцо почти не растёт, ×1000 — вдвое, миллион — втрое. Камера отъезжает вместе с ним.
	local power = math.clamp(math.log(math.max(1, total), 10) / 6, 0, 1)
	local final = grown * (1.12 + 2 * power)
	local crackTime = 1 + 0.9 * math.max(hype, power)
	local swell = grown
	stage.view(function(dt: number)
		local t = os.clock() - crackAt
		local k = math.min(1, t / crackTime)
		-- Растёт толчками, на каждую трещину; к концу дрожит всё сильнее.
		local steps3 = math.min(3, math.floor(k * 3) + smooth((k * 3 % 1) * 2.2)) / 3
		swell += (grown + (final - grown) * steps3 - swell) * (1 - math.exp(-12 * dt))
		local high = egg.height * swell
		local jitter = Vector3.new(math.noise(t * 30, 2), math.noise(t * 30, 9), 0)
			* k
			* 0.5
			* swell
		local middle = Vector3.new(stand.X, HANDS + high / 2, stand.Z)
		egg.place(
			CFrame.new(middle + jitter) * CFrame.Angles(0, t * 0.9, math.sin(t * 28) * 0.07 * k),
			swell * (1 + math.sin(t * 24) * 0.02 * k)
		)
		glowPart.CFrame = CFrame.new(middle)
		glow.Brightness = 2 + 4 * k
		local eye, aim = shot(HANDS - 1, high + 1.5, high * 0.95, 0.36)
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, aim), 1 - math.exp(-9 * dt))
		camera.FieldOfView += (FOV - camera.FieldOfView) * (1 - math.exp(-6 * dt))
	end)
	for i = 1, 3 do
		egg.crack(i)
		play("tug", 0.7 + i * 0.15)
		play("slam", 0.9 + i * 0.12)
		ScreenFx.shake(0.15 + 0.12 * i + 0.4 * power)
		if hype > 0.4 then
			ScreenFx.darken(hype * i / 3, tint, 0.25)
		end
		task.wait(crackTime / 3)
		if not alive() then
			return
		end
	end

	-- 4. Раскрылось: рыба, имя, деньги.
	egg.burst(0.9 + 0.5 * hype)
	glow:Destroy() -- вблизи он выжигает руки и пирс; дальше светит только FishFx
	ui.score.Visible = false
	ScreenFx.flash(tint:Lerp(WHITE, 0.3), 0.4 + 0.45 * hype, 0.45 + 0.4 * hype)
	ScreenFx.shake(0.5 + 1.5 * hype)
	ScreenFx.darken(if hype > 0.5 then 0.3 else 0, tint, 0.5)
	if hype > 0.5 or power > 0.4 then
		ScreenFx.confetti(math.floor(40 + 80 * math.max(hype, power)))
	end
	play("slam", 1 + 0.2 * hype)
	play("win", 0.9 + 0.3 * hype)
	fish.Parent = place
	FishFx.attach(fish, true, 1.6)
	local rig = FishModel.rig(fish)
	local top = Vector3.new(stand.X, HANDS + 0.7 + extents.Y / 2, stand.Z)
	local hero, focus = shot(HANDS - 1, extents.Y * 1.16 + 2.5, long, 0.4)
	local coins = burst(place, top, math.floor(16 + 34 * power), stand.Y + 0.1)
	local heroAt = os.clock()
	local punch = 0.6 + hype
	stage.view(function(dt: number)
		local t = os.clock() - heroAt
		punch *= math.exp(-6 * dt)
		if t < 0.5 then
			-- «Выпрыгивает» из скорлупы: сжата, больше обычного, на месте.
			local u = t / 0.5
			fish:ScaleTo(full * math.max(0.2, 1 - (1 - u) ^ 3 + math.sin(u * math.pi) * 0.28))
		end
		local bob = math.sin(t * 2.4) * 0.18
		local cf = CFrame.lookAt(top, top + Vector3.new(-0.42, 0, 1))
			* CFrame.Angles(0, math.sin(t * 1.1) * 0.55, 0)
		-- Плоских — ската, мант — показываем спиной к камере, а не ребром.
		cf = CFrame.new(top) * CFrame.Angles(tilt * smooth(t / 0.4), 0, 0) * cf.Rotation
		fish:PivotTo(cf + Vector3.new(0, bob, 0))
		FishModel.animate(rig, t * 1.6)
		local jolt = Vector3.new(math.noise(t * 25, 2), math.noise(t * 25, 8), 0) * punch * 0.7
		local eye = hero + Vector3.new(math.sin(t * 0.5) * 1.6, 0, -t * 0.35) + jolt
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, focus), 1 - math.exp(-9 * dt))
		camera.FieldOfView += (FOV - 3 * punch - camera.FieldOfView) * (1 - math.exp(-9 * dt))
		moveCoins(coins, dt)
	end)

	ui.rarity.Text = string.upper(Config.Rarities[rank].name)
		.. "  1 in "
		.. Format.big(caught.oneIn)
	Ui.tone(ui.rarity, Ui.theme(tint).face)
	ui.name.Text = (if size.id == "normal" then "" else string.upper(size.name) .. " ")
		.. (if mutation then mutation.name .. " " else "")
		.. species.name
	ui.name.TextColor3 = if mutation then mutation.color:Lerp(WHITE, 0.35) else WHITE
	ui.info.Text = (if extra.isNew then "NEW!   " else "")
		.. "+$"
		.. Format.big(caught.fish.income)
		.. "/s in your aquarium"
	ui.info.TextColor3 = if extra.isNew then Ui.ACCENT else Ui.SOFT
	ui.cash.Text = "+$0"
	ui.card.Visible = true
	local rest = Ui.scale()
	ui.cardScale.Scale = rest * 1.5
	TweenService:Create(ui.cardScale, BACK, { Scale = rest }):Play()

	-- Деньги набегают; тап пролистывает.
	local done = false
	stage.tap(nil)
	task.delay(0.6, function()
		if alive() then
			stage.tap(function()
				done = true
			end)
		end
	end)
	local countAt = os.clock()
	local lasts = 1.9 + 1.4 * math.max(hype, power)
	while alive() and not done and os.clock() - countAt < lasts do
		local k = smooth((os.clock() - countAt - 0.15) / 0.8)
		ui.cash.Text = "+$" .. Format.big(math.floor(haul.cash * k + 0.5))
		task.wait()
	end
	if not alive() then
		return
	end
	ui.cash.Text = "+$" .. Format.big(haul.cash)
	stage.tap(nil)
end

return HaulScene
