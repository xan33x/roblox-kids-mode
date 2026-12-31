--!strict
-- Яйцо вытаскивают из воды (Controllers/Cast). Всё само, тапать не нужно:
--   счёт (begin) — на каждый рывок добавляется икс: редкость, размер, мутация, удочка, серия, а
--     между ними — подарки ×2, пойманные по пути (client/GiftCatch);
--     пятна на яйце меняют цвет вместе со счётом. Идёт с поклёвки и весь подъём сквозь биомы
--     (client/ClimbScene);
--   пирс — удочка гнётся, яйцо подтягивают к кромке последними рывками;
--   прыжок — столб воды, яйцо летит дугой с замедлением и падает в поднятые руки;
--   вылупление — яйцо растёт вместе с иксом, стучится и трескается тем дольше, чем реже улов
--     (client/Suspense); видно только общий икс. Кубики разлетаются — рыба, имя и лишь тогда деньги. Камера отъезжает ровно настолько, чтобы улов влез в кадр целиком.
-- Все иксы и деньги приходят от сервера (Systems/Fishing).

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local CatchCard = require(script.Parent.CatchCard)
local Config = require(ReplicatedStorage.Shared.Config)
local Egg = require(script.Parent.Egg)
local FishFx = require(script.Parent.FishFx)
local FishHold = require(ReplicatedStorage.Shared.FishHold)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local LuckCount = require(script.Parent.LuckCount)
local HatchAct = require(script.Parent.HatchAct)
local Lure = require(script.Parent.Lure)
local RodBend = require(script.Parent.RodBend)
local ScreenFx = require(script.Parent.ScreenFx)
local SeaFx = require(script.Parent.SeaFx)
local Suspense = require(script.Parent.Suspense)
local Types = require(ReplicatedStorage.Shared.Types)
local Sprites = require(script.Parent.Sprites)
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
	fisher: Model, -- сам двойник
	land: Vector3, -- куда упал крючок
	hook: Lure.Lure, -- держит яйцо когтями, пока оно не окажется в руках
	rod: RodBend.Rod?,
	alive: () -> boolean,
	view: (frame: ((dt: number) -> ())?) -> (), -- кадр сцены
	tap: (action: (() -> ())?) -> (), -- что делает тап
	pose: (name: string) -> (),
	tug: (power: number) -> (), -- двойник дёрнул удочку
	catch: () -> (), -- яйцо упало в руки: он присел под весом (только старый R6)
	cut: () -> (), -- улов в руках: леска больше не нужна
}

-- Общий икс улова: набирается от поклёвки до поверхности.
export type Score = {
	left: () -> number, -- сколько иксов ещё не показано
	-- Следующий икс вылетает из яйца (at — где оно в мире). Возвращает силу рывка 0…1.
	step: (at: Vector3, egg: Egg.Egg) -> number,
	-- Поймал подарок ×2: общий икс и деньги удваиваются. from — где он был на экране.
	gift: (times: number, from: Vector3) -> (),
	haul: Types.HaulResult,
	dress: (egg: Egg.Egg) -> (), -- перекрасить другое яйцо в тот же цвет
	share: () -> number, -- насколько редкий цвет: 0…1
	color: () -> Color3,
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

-- Интерфейс --------------------------------------------------------------------------------------

local function buildUi(gui: ScreenGui)
	-- Счёт: одно число. Иксы вылетают из яйца и вливаются в него, без подписей.
	local score = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.945, -6), -- под «×2 CASH!», оно висит под кольцом
		Size = UDim2.fromOffset(760, 150),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = gui,
	})
	Ui.scaled(score)
	local count = LuckCount.new(gui, score)

	-- Кого поймал: редкость, имя, шанс, доход и деньги.
	local card = CatchCard.new(gui)
	Ui.tone(card.bottom, Ui.MONEY)
	return { count = count, card = card, cash = card.bottom }
end

-- Монеты -----------------------------------------------------------------------------------------

type Coin = {
	part: BasePart,
	image: ImageLabel,
	at: Vector3,
	speed: Vector3,
	turn: number,
	spin: number,
	floor: number,
}

local function burst(folder: Instance, at: Vector3, count: number, floor: number): { Coin }
	local coins: { Coin } = {}
	for _ = 1, count do
		local d = 0.5 + math.random() * 0.25
		local part = Sprites.ghost(CFrame.new(at), Vector3.one * 0.2, folder)
		local gui = Ui.new("BillboardGui", {
			Size = UDim2.fromScale(d, d),
			LightInfluence = 0,
			Brightness = 1.1,
			Parent = part,
		})
		local image = Ui.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = Sprites.Id.coin,
			Parent = gui,
		})
		local a = math.random() * math.pi * 2
		local out = 3 + math.random() * 7
		table.insert(coins, {
			part = part,
			image = image,
			at = at,
			speed = Vector3.new(
				math.cos(a) * out,
				9 + math.random() * 10,
				math.sin(a) * out * 0.7 + 2
			),
			turn = math.random() * 6,
			spin = 7 + math.random() * 7,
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
				coin.image.Visible = false -- улетела за край и утонула
			end
		elseif coin.at.Y < coin.floor and coin.speed.Y < 0 then
			coin.at = Vector3.new(coin.at.X, coin.floor, coin.at.Z)
			coin.speed *= Vector3.new(0.55, -0.38, 0.55)
			coin.spin *= 0.6
		end
		coin.turn += coin.spin * dt
		coin.part.Position = coin.at
		coin.image.Size = UDim2.fromScale(math.max(0.14, math.abs(math.cos(coin.turn))), 1)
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
		ui.count.hide()
		ui.card.hide()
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

local function play(name: string, speed: number)
	sounds[name].PlaybackSpeed = speed
	sounds[name]:Play()
end

-- Начать счёт иксов: зовётся, когда яйцо зацепили.
function HaulScene.begin(gui: ScreenGui, caught: Types.CatchResult, haul: Types.HaulResult): Score
	HaulScene.clear()
	ui = ui or buildUi(gui)
	if not next(sounds) then
		sounds.tug = sound("clickfast.wav", 0.5)
		sounds.step = sound("electronicpingshort.wav", 0.6)
		sounds.whoosh = sound("swoosh.wav", 0.8)
		sounds.water = sound("impact_water.mp3", 1)
		sounds.slam = sound("bass.wav", 0.9)
		sounds.win = sound("victory.wav", 0.55)
	end
	local rarity = Config.FishById[caught.fish.id].rarity
	local mutation = Fishing.mutationById(caught.fish.mutation)
	-- gem — цвет пятен яйца; share — насколько это редко.
	type Chip = { value: number, color: Color3, gem: Color3?, share: number, power: number }
	local chips: { Chip } = {}
	-- Редкость поднимается по ступеням до настоящей: чем реже, тем дольше надежда. Ступень — тоже
	-- икс: во сколько раз она дороже прошлой.
	local last = 1
	for i, r in Config.Rarities do
		local color = FishFx.color(r.id)
		local share = (i - 1) / (#Config.Rarities - 1)
		table.insert(chips, {
			value = r.income / last,
			color = color:Lerp(WHITE, 0.15),
			gem = color,
			share = share,
			power = share,
		})
		last = r.income
		if r.id == rarity then
			break
		end
	end
	local function more(value: number, color: Color3)
		if value > 1 then
			local power = math.clamp(math.log(value, 2) / 5, 0.15, 1)
			table.insert(chips, { value = value, color = color, share = 0, power = power })
		end
	end
	more(haul.size, Ui.PINK)
	if mutation then
		more(haul.mutation, mutation.color:Lerp(WHITE, 0.2))
	end
	more(haul.cast, Color3.fromRGB(196, 150, 255))
	more(haul.rod, Color3.fromRGB(80, 236, 222))
	more(haul.streak, Color3.fromRGB(255, 160, 70))

	local shown, total = 0, 1
	local gem, rare = WHITE, 0
	return {
		haul = haul,
		left = function()
			return #chips - shown
		end,
		step = function(at: Vector3, egg: Egg.Egg)
			local chip = chips[shown + 1]
			if not chip then
				return 0
			end
			shown += 1
			total *= chip.value
			ui.count.add(
				chip.value,
				total,
				chip.color,
				workspace.CurrentCamera:WorldToViewportPoint(at)
			)
			play("step", 0.8 + shown * 0.09)
			if chip.gem then
				gem, rare = chip.gem, chip.share
				egg.gems(gem, rare > 0.25)
				if rare > 0.5 then
					if ScreenFx.spaced() then
						ScreenFx.flash(gem, 0.12 + 0.12 * rare, 0.3)
					end
					ScreenFx.darken((rare - 0.4) * 0.8, gem, 0.25)
				end
			end
			return chip.power
		end,
		gift = function(times: number, from: Vector3)
			total *= times
			-- То же самое сервер уже сделал у себя (Systems/Fishing.onGift).
			haul.gifts *= times
			haul.total *= times
			haul.cash *= times
			ui.count.add(times, total, Ui.GOOD, from)
		end,
		dress = function(egg: Egg.Egg)
			egg.gems(gem, rare > 0.25)
		end,
		share = function()
			return rare
		end,
		color = function()
			return gem
		end,
	}
end

-- Скачать модель улова заранее. Деталь, которой нет в игре, сама не грузится.
function HaulScene.preload(caught: Types.CatchResult)
	local model = FishModel.create(caught.fish.id, 1, caught.fish.mutation)
	ContentProvider:PreloadAsync({ model })
	model:Destroy()
end

-- Последние рывки у пирса, прыжок из воды и вылупление.
function HaulScene.play(stage: Stage, caught: Types.CatchResult, extra: any, score: Score)
	local haul = score.haul
	local alive = stage.alive
	local rod = stage.rod
	local camera = workspace.CurrentCamera
	local place: Folder = Ui.new("Folder", { Name = "Haul", Parent = workspace })
	folder = place

	local species = Config.FishById[caught.fish.id]
	local tint = FishFx.color(species.rarity)
	local hype = ScreenFx.hype(species.rarity)

	-- Рыба ждёт внутри: строим заранее, чтобы в миг раскрытия кадр не дёрнулся. Та же величина, что
	-- потом у игрока в руках (Systems/Carry): подмены не видно.
	local fish = FishModel.held(caught.fish)
	local extents = fish:GetExtentsSize()
	local tilt = FishModel.tilt(fish)
	local long = math.max(extents.X, extents.Y, extents.Z)
	local full = fish:GetScale()

	local egg = Egg.build(place, caught.zone)
	-- Из воды выходит яйцо по рыбе, а в воздухе перед рыбаком дорастает по общему иксу.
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
	score.dress(egg)
	local glow = Ui.new("PointLight", {
		Color = score.color(),
		Brightness = 0.6 + 0.9 * score.share(),
		Range = 16 + 10 * score.share(),
		Shadows = false,
		Parent = glowPart,
	})
	-- Поплавок сидит на макушке яйца и держит его когтями.
	local function putHook(at: CFrame, high: number)
		stage.hook.grip(at, egg.height, high)
	end

	-- 1. Пирс. Камера за плечом: видно залив, удочку и яйцо уже у самой поверхности.
	local stand = stage.stand
	local far = stage.land:Lerp(stand * Vector3.new(1, 0, 1), 0.2)
	local near = Vector3.new(stand.X, WATER, stand.Z + 15)
	local goal, pulled = 0.25, 0.2 -- 0 — далеко, 1 — у пирса; догоняет рывки плавно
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
		local now = eggSize * (1 + 0.16 * shake)
		egg.place(CFrame.new(at) * wobble, now)
		glowPart.CFrame = CFrame.new(at)
		wet.part.Position = Vector3.new(spot.X, WATER + 0.7, spot.Z)
		wet.power(0.2 + 0.6 * pulled + shake * 0.4)
		putHook(CFrame.new(at) * wobble, now)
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
	-- Два рывка: яйцо у самой кромки.
	for i, power in { 0.35, 0.75 } do
		task.wait(if i == 1 then H.PierTime * 0.16 else H.PierTime * 0.42)
		if not alive() then
			return
		end
		goal = if i == 1 then 0.62 else 1
		stage.tug(power)
		shake = math.min(1.2, shake + 0.45 + 0.4 * power)
		if rod then
			rod.kick(7 + 5 * power)
		end
		SeaFx.splash(spot, 1 + power)
		play("tug", 0.8 + power * 0.4)
		ScreenFx.shake(0.5 * power)
	end
	task.wait(H.PierTime * 0.42)
	if not alive() then
		return
	end
	local total = haul.total

	-- 2. Прыжок: столб воды, дуга с зависанием наверху, поднятые руки.
	play("water", 0.7)
	play("whoosh", 0.7)
	ScreenFx.shake(0.5 + 0.7 * hype)
	ScreenFx.flash(tint:Lerp(WHITE, 0.5), 0.2 + 0.3 * hype, 0.4)
	local out = Vector3.new(spot.X, WATER, spot.Z)
	SeaFx.geyser(out, math.clamp(0.9 + long * 0.1, 1.1, 1.9))
	wet.stop()
	churn = nil
	stage.tug(1)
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

	-- Кадр: всё от bottom высотой high и шириной wide вокруг center встаёт целиком между
	-- верхней чёрной полосой и надписями, которым внизу оставлена доля room.
	local function shot(bottom: number, high: number, wide: number, room: number, center: Vector3?)
		local view = camera.ViewportSize
		local half = math.tan(math.rad(FOV / 2))
		local top = 0.13
		local usable = 1 - top - room
		local away = math.max(
			high / (2 * half * usable),
			wide / (2 * half * 0.78 * view.X / math.max(1, view.Y)),
			13
		) + wide * (if center then 0.08 else 0.3)
		local drop = (0.5 - top - usable / 2) * 2 * away * half
		local at = center or stand
		local aim = Vector3.new(at.X, bottom + high / 2 - drop, at.Z)
		local eye = aim + Vector3.new(-0.38, 0, 0.925) * away
		return Vector3.new(eye.X, math.max(eye.Y, WATER + 3), eye.Z), aim
	end
	local HANDS = stand.Y + 7.3 -- поднятые ладони
	-- Рыбак у яйца (client/HatchAct): отскакивает от него, таращится, а потом прыгает за рыбой.
	-- У старого R6 сценки нет: он по-старому держит яйцо и рыбу над головой.
	local fisherRoot = stage.fisher:FindFirstChild("HumanoidRootPart")
	local act = if fisherRoot and fisherRoot:IsA("BasePart")
		then HatchAct.new(stage.fisher, fisherRoot, {
			sound = function(name, speed)
				play(name, speed)
			end,
			shake = ScreenFx.shake,
		})
		else nil
	if act then
		place.Destroying:Connect(act.stop)
	end
	local under = if act then stand.Y + HatchAct.BASE else HANDS -- где низ яйца
	local function framed(room: number): (Vector3, Vector3)
		local f = (act :: HatchAct.Act).frame()
		return shot(f.bottom, f.high, f.wide, room, f.center)
	end
	local eggTop = Vector3.new(stand.X, under + tall / 2, stand.Z)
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
		local turned = CFrame.new(at) * CFrame.Angles(roll, t * 5, roll * 0.5)
		egg.place(turned, grown)
		wake.CFrame = CFrame.new(at)
		glowPart.CFrame = CFrame.new(at)
		putHook(turned, grown)
		if act then
			act.watch(at, tall * 0.4, tall)
			act.step(dt)
			eggEye, eggAim = framed(0.3)
		end
		if t > (if act then 0.46 else 0.62) and pose == "haul" then
			pose = "carry"
			if act then
				act.startle()
			end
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
	stage.hook.hide()
	if not act then
		stage.catch()
		play("slam", 0.8)
	end
	ScreenFx.shake(0.3)
	SeaFx.splash(stand + Vector3.new(0, 0, 6), 1)
	local crackAt = os.clock()
	-- Икс ×1 — яйцо почти не растёт, ×1000 — в полтора раза, миллион — вдвое. Камера отъезжает
	-- вместе с ним, но рыбак рядом не должен стать муравьём.
	local power = math.clamp(math.log(math.max(1, total), 10) / 6, 0, 1)
	local final = grown * (if act then 1.08 + 1.05 * power else 1.12 + 2 * power)
	local crackTime = Suspense.seconds(caught.fish)
	local swell = grown
	local bump = 0 -- толчок изнутри
	stage.view(function(dt: number)
		local t = os.clock() - crackAt
		local k = math.min(1, t / crackTime)
		-- Растёт толчками, на каждую трещину; дрожит всё сильнее, а перед раскрытием замирает.
		local tremble = Suspense.tremble(k)
		bump *= math.exp(-9 * dt)
		swell += (grown + (final - grown) * Suspense.swell(k) - swell) * (1 - math.exp(-12 * dt))
		local high = egg.height * swell
		local jitter = Vector3.new(math.noise(t * 30, 2), math.noise(t * 30, 9), 0)
			* tremble
			* 0.45
			* swell
		-- Висит перед ним и чуть плавает вверх-вниз.
		local drift = if act then math.sin(t * 2.2) * 0.16 else 0
		local middle = Vector3.new(stand.X, under + high / 2 + drift, stand.Z)
		if act then
			act.watch(middle, high * 0.4, high)
			act.tension(k)
			act.step(dt)
		end
		spot = middle
		egg.place(
			CFrame.new(middle + jitter)
				* CFrame.Angles(0, t * 0.9, math.sin(t * 28) * 0.06 * tremble + 0.16 * bump),
			swell * (1 + math.sin(t * 24) * 0.02 * tremble + 0.07 * math.abs(bump))
		)
		glowPart.CFrame = CFrame.new(middle)
		glow.Brightness = 0.7 + 1.3 * k
		local eye, aim
		if act then
			eye, aim = framed(0.3)
		else
			eye, aim = shot(HANDS - 1, high + 1.5, high * 0.95, 0.36)
		end
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, aim), 1 - math.exp(-9 * dt))
		camera.FieldOfView += (FOV - camera.FieldOfView) * (1 - math.exp(-6 * dt))
	end)
	-- Сколько это денег, до раскрытия не показываем: на экране только общий икс.
	local side = 1
	local whole = Suspense.run(crackTime, alive, function(i)
		egg.crack(i)
		if act then
			act.crack()
		end
		play("tug", 0.7 + i * 0.15)
		play("slam", 0.9 + i * 0.12)
		ScreenFx.shake(0.15 + 0.12 * i + 0.4 * power)
		if hype > 0.4 then
			ScreenFx.darken(hype * i / 3, tint, 0.25)
		end
	end, function(strong)
		side = -side
		bump = side * (0.5 + 0.5 * strong)
		if act then
			act.knock(strong)
		end
		play("tug", 0.55 + 0.35 * strong)
		ScreenFx.shake(0.06 + 0.16 * strong)
	end)
	if not whole then
		return
	end

	-- 4. Раскрылось: рыба, имя, деньги.
	egg.burst(0.9 + 0.5 * hype)
	glow:Destroy() -- вблизи он выжигает руки и пирс; дальше светит только FishFx
	ui.count.hide()
	ScreenFx.flash(tint:Lerp(WHITE, 0.3), 0.4 + 0.45 * hype, 0.45 + 0.4 * hype)
	ScreenFx.shake(0.5 + 1.5 * hype)
	ScreenFx.darken(if hype > 0.5 then 0.3 else 0, tint, 0.5)
	if hype > 0.5 or power > 0.4 then
		ScreenFx.confetti(math.floor(40 + 80 * math.max(hype, power)))
	end
	play("slam", 1 + 0.2 * hype)
	play("win", 0.9 + 0.3 * hype)
	local hold = if act then FishHold.of(fish, stage.fisher) else nil
	fish:PivotTo(CFrame.new(spot))
	fish.Parent = place
	FishFx.attach(fish, true, 1.6)
	if act and hold then
		act.release(fish, hold, spot)
	end
	local rig = FishModel.rig(fish)
	local top = Vector3.new(stand.X, HANDS + 0.7 + extents.Y / 2, stand.Z)
	local room = ui.card.room(caught.oneIn)
	local hero, focus = shot(HANDS - 1, extents.Y * 1.16 + 2.5, long, room)
	local coins =
		burst(place, if act then spot else top, math.floor(10 + 20 * power), stand.Y + 0.1)
	local heroAt = os.clock()
	local space = 0.3 -- доля экрана под надписями
	local cuts = 0 -- сколько смен кадра уже было
	local punch = 0.6 + hype
	stage.view(function(dt: number)
		local t = os.clock() - heroAt
		punch *= math.exp(-6 * dt)
		if t < 0.5 then
			-- «Выпрыгивает» из скорлупы: сжата, больше обычного, на месте.
			local u = t / 0.5
			fish:ScaleTo(full * math.max(0.2, 1 - (1 - u) ^ 3 + math.sin(u * math.pi) * 0.28))
		end
		FishModel.animate(rig, t * 1.6)
		moveCoins(coins, dt)
		local jolt = Vector3.new(math.noise(t * 25, 2), math.noise(t * 25, 8), 0) * punch * 0.7
		if act then
			-- Рыбу ведёт сам рыбак: сначала она висит, потом у него в руке и в двух руках.
			act.step(dt)
			-- Пока прыгает — крупно, во весь экран; карточке место нужно, когда рыба уже в руках.
			space += ((if act.caught() then room else 0.14) - space) * (1 - math.exp(-6 * dt))
			local cut = act.cuts() ~= cuts
			cuts = act.cuts()
			local film, fov = act.shot()
			if film then
				camera.CFrame, camera.FieldOfView = film, fov
				return
			end
			if cut then
				space = room
			end
			local eye, aim = framed(space)
			local quick = if cut then 1 else 1 - math.exp(-7 * dt)
			camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye + jolt, aim), quick)
			local lens = FOV - 3 * punch + (if cut then 7 else 0)
			camera.FieldOfView += (lens - camera.FieldOfView) * (if cut then 1 else quick)
			return
		end
		local bob = math.sin(t * 2.4) * 0.18
		local cf = CFrame.lookAt(top, top + Vector3.new(-0.42, 0, 1))
			* CFrame.Angles(0, math.sin(t * 1.1) * 0.55, 0)
		-- Плоских — ската, мант — показываем спиной к камере, а не ребром.
		cf = CFrame.new(top) * CFrame.Angles(tilt * smooth(t / 0.4), 0, 0) * cf.Rotation
		fish:PivotTo(cf + Vector3.new(0, bob, 0))
		local eye = hero + Vector3.new(math.sin(t * 0.5) * 1.6, 0, -t * 0.35) + jolt
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, focus), 1 - math.exp(-9 * dt))
		camera.FieldOfView += (FOV - 3 * punch - camera.FieldOfView) * (1 - math.exp(-9 * dt))
	end)

	-- Кто это и сколько стоит — в миг, когда он её поймал.
	while act and alive() and not act.held() and os.clock() - heroAt < 5 do
		task.wait()
	end
	if not alive() then
		return
	end
	ui.cash.Text = "+$0"
	ui.card.show(
		caught.fish,
		"",
		extra.isNew == true,
		caught.oneIn,
		tonumber(extra.luck),
		haul ~= nil and haul.twin == true
	)

	-- Деньги набегают; тап пролистывает.
	local done = false
	stage.tap(nil)
	task.spawn(function()
		-- Пролистать можно, когда он уже схватил рыбу: ради этого прыжка сцена и есть.
		local since = os.clock()
		local fisher = act
		while alive() and os.clock() - since < (if fisher then 5 else 0.6) do
			if fisher and fisher.held() then
				break
			end
			task.wait()
		end
		if alive() and not done then
			stage.tap(function()
				done = true
			end)
		end
	end)
	local countAt = os.clock()
	local lasts = (if act then 2.5 else 1.9) + 1.4 * math.max(hype, power)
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
