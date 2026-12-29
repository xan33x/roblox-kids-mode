--!strict
-- День и ночь в гавани: солнце, небо, дымка и цвет воды плавно идут по кругу (Config.Day).
-- Часы общие: сервер один раз пишет в workspace.DayStart, когда началось утро, дальше каждый
-- клиент считает сам. Ночью разгораются лампы с тегом NightLight, над травой летают светлячки,
-- у пирса качаются бумажные лотосы, над заливом поднимаются небесные фонарики.
-- На время погружения (DiveScene, атрибут Lighting.Dive) свет не трогаем: там он свой.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local SeaColors = require(ReplicatedStorage.Shared.SeaColors)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Parent.Ui)

local DayNight = {}

local H = Config.Harbor
local WATER = H.WaterLevel
local SUN_STEP = 1 -- секунд: каждый сдвиг солнца заново рисует все тени
local TONE_STEP = 0.2 -- секунд между обновлениями цвета
local FLOAT_STEP = 1 / 20 -- фонарики

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Вид неба в разные моменты круга. at — доля круга, clock — часы (больше 24 — уже завтра).
type Look = {
	at: number,
	clock: number,
	bright: number,
	exposure: number,
	ambient: Color3,
	outdoor: Color3,
	shift: Color3,
	density: number,
	haze: number,
	glare: number,
	air: Color3, -- цвет дымки
	decay: Color3,
	tint: Color3,
	warm: number, -- насыщенность
	water: Color3,
	clouds: Color3,
	low: Color3, -- небо у горизонта и туман у гор
	high: Color3, -- небо повыше
	dome: number, -- насколько наше небо закрывает обычное
	tilt: number, -- широта: ночью луна висит над заливом
	night: number, -- 0 — фонари днём, 1 — ночь
}

-- День повторяет свет из Game/World.setupLighting.
local function day(at: number, clock: number): Look
	return {
		at = at,
		clock = clock,
		bright = 2.1,
		exposure = -0.04,
		ambient = rgb(40, 44, 54),
		outdoor = rgb(104, 114, 130),
		shift = rgb(24, 14, 4),
		density = 0.36,
		haze = 1.9,
		glare = 0.35,
		air = rgb(199, 214, 226),
		decay = rgb(116, 140, 164),
		tint = rgb(255, 249, 240),
		warm = 0.08,
		water = SeaColors.HARBOR,
		clouds = rgb(255, 252, 246),
		low = rgb(176, 206, 232),
		high = rgb(120, 180, 226),
		dome = 0,
		tilt = 28,
		night = 0,
	}
end

local function dark(at: number, clock: number): Look
	return {
		at = at,
		clock = clock,
		bright = 1.6,
		exposure = 0.16,
		ambient = rgb(42, 48, 80),
		outdoor = rgb(70, 82, 134),
		shift = rgb(16, 32, 76),
		density = 0.3,
		haze = 1.2,
		glare = 0,
		air = rgb(74, 96, 160),
		decay = rgb(24, 30, 74),
		tint = rgb(226, 234, 255),
		warm = 0.14,
		water = rgb(8, 48, 95),
		clouds = rgb(96, 112, 170),
		low = rgb(58, 82, 170),
		high = rgb(18, 24, 78),
		dome = 0.92,
		tilt = 84,
		night = 1,
	}
end

local LOOKS: { Look } = {
	day(0, 7.6),
	day(0.5, 16.3),
	{ -- золотой час
		at = 0.585,
		clock = 17.2,
		bright = 2.1,
		exposure = -0.02,
		ambient = rgb(52, 44, 50),
		outdoor = rgb(114, 98, 106),
		shift = rgb(56, 28, 6),
		density = 0.38,
		haze = 2.3,
		glare = 0.6,
		air = rgb(255, 206, 156),
		decay = rgb(196, 120, 104),
		tint = rgb(255, 238, 216),
		warm = 0.16,
		water = rgb(14, 97, 127),
		clouds = rgb(255, 222, 186),
		low = rgb(255, 206, 142),
		high = rgb(150, 176, 204),
		dome = 0.55,
		tilt = 28,
		night = 0.25,
	},
	{ -- солнце у воды: розовое небо
		at = 0.64,
		clock = 17.85,
		bright = 1.7,
		exposure = 0.06,
		ambient = rgb(58, 46, 70),
		outdoor = rgb(106, 82, 116),
		shift = rgb(76, 28, 22),
		density = 0.38,
		haze = 2.4,
		glare = 0.5,
		air = rgb(255, 152, 138),
		decay = rgb(150, 76, 126),
		tint = rgb(255, 230, 226),
		warm = 0.2,
		water = rgb(31, 71, 117),
		clouds = rgb(255, 164, 158),
		low = rgb(255, 146, 116),
		high = rgb(158, 92, 164),
		dome = 0.96,
		tilt = 34,
		night = 0.75,
	},
	{ -- синие сумерки
		at = 0.685,
		clock = 18.9,
		bright = 1.5,
		exposure = 0.12,
		ambient = rgb(48, 48, 82),
		outdoor = rgb(76, 76, 126),
		shift = rgb(26, 26, 68),
		density = 0.34,
		haze = 1.7,
		glare = 0.1,
		air = rgb(118, 108, 176),
		decay = rgb(52, 44, 104),
		tint = rgb(236, 232, 255),
		warm = 0.16,
		water = rgb(14, 56, 107),
		clouds = rgb(138, 126, 188),
		low = rgb(168, 100, 172),
		high = rgb(48, 44, 118),
		dome = 0.96,
		tilt = 60,
		night = 1,
	},
	dark(0.74, 20.6),
	dark(0.91, 27.4),
	{ -- предрассветная синева
		at = 0.95,
		clock = 29.6,
		bright = 1.6,
		exposure = 0.1,
		ambient = rgb(48, 48, 76),
		outdoor = rgb(82, 82, 120),
		shift = rgb(40, 28, 48),
		density = 0.36,
		haze = 2,
		glare = 0.2,
		air = rgb(190, 146, 178),
		decay = rgb(92, 78, 134),
		tint = rgb(246, 236, 250),
		warm = 0.14,
		water = rgb(17, 68, 115),
		clouds = rgb(214, 162, 186),
		low = rgb(216, 138, 166),
		high = rgb(78, 80, 156),
		dome = 0.95,
		tilt = 50,
		night = 0.7,
	},
	{ -- розовый рассвет
		at = 0.98,
		clock = 30.6,
		bright = 1.9,
		exposure = 0,
		ambient = rgb(48, 47, 60),
		outdoor = rgb(106, 98, 116),
		shift = rgb(54, 30, 14),
		density = 0.37,
		haze = 2.1,
		glare = 0.4,
		air = rgb(248, 198, 180),
		decay = rgb(158, 128, 150),
		tint = rgb(255, 242, 232),
		warm = 0.12,
		water = rgb(11, 92, 127),
		clouds = rgb(255, 216, 202),
		low = rgb(255, 194, 156),
		high = rgb(134, 160, 212),
		dome = 0.75,
		tilt = 30,
		night = 0.15,
	},
	day(1, 31.6),
}

local NUMBERS =
	{ "clock", "bright", "exposure", "density", "haze", "glare", "warm", "dome", "tilt", "night" }
local COLORS =
	{ "ambient", "outdoor", "shift", "air", "decay", "tint", "water", "clouds", "low", "high" }

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Вид в момент p (0..1). Часы идут ровно, цвета — с мягким стыком.
local function lookAt(p: number, into: Look)
	local k = 1
	while k < #LOOKS - 1 and p >= LOOKS[k + 1].at do
		k += 1
	end
	local a, b = LOOKS[k] :: any, LOOKS[k + 1] :: any
	local t = math.clamp((p - a.at) / (b.at - a.at), 0, 1)
	local soft = smooth(t)
	local out = into :: any
	for _, name in NUMBERS do
		out[name] = a[name] + (b[name] - a[name]) * (if name == "clock" then t else soft)
	end
	for _, name in COLORS do
		out[name] = a[name]:Lerp(b[name], soft)
	end
end

-- Гроза, пока Кракен снаружи: атрибут Lighting.Storm от 0 до 1 (его ведёт client/KrakenStorm).
local STORM: { [string]: any } = {
	bright = 1,
	exposure = -0.02,
	ambient = rgb(50, 60, 84),
	outdoor = rgb(72, 88, 116),
	shift = rgb(12, 34, 56),
	density = 0.4,
	haze = 2.4,
	glare = 0,
	air = rgb(94, 118, 146),
	decay = rgb(46, 56, 84),
	tint = rgb(224, 238, 255),
	warm = 0.14,
	water = rgb(8, 52, 80),
	clouds = rgb(58, 66, 90),
	low = rgb(98, 122, 146),
	high = rgb(40, 50, 78),
	dome = 0.9,
	night = 0.55,
}
local function storm(into: Look, k: number)
	local out = into :: any
	for name, value in STORM do
		local from = out[name]
		if typeof(value) ~= "number" then
			out[name] = from:Lerp(value, k)
		elseif name == "night" then
			out[name] = math.max(from, value * k)
		else
			out[name] = from + (value - from) * k
		end
	end
end

-- Лампы -------------------------------------------------------------------------------------

-- Все лампы днём погашены. Лампочки и окна днём — просто стекло: Neon на солнце слепит.
-- ember — стекло, которое только начало светиться; late — насколько позже других зажигается (0..1).
type Bulb = {
	part: BasePart,
	day: Color3,
	ember: Color3,
	night: Color3,
	late: number,
	lit: number?,
}
local lamps: { [Instance]: { light: Light, bright: number } } = {}
local bulbs: { [Instance]: Bulb } = {}

local function addLamp(inst: Instance)
	if inst:IsA("Light") then
		lamps[inst] = { light = inst, bright = inst.Brightness }
	end
end

local function addBulb(inst: Instance)
	if inst:IsA("BasePart") then
		local pale = inst:GetAttribute("Day")
		local at = inst.Position
		-- Ночной цвет чуть теплее и бледнее исходного: чистый жёлтый Neon на закате отдавал зеленью.
		local night = inst.Color:Lerp(Color3.fromRGB(255, 206, 150), 0.25)
		bulbs[inst] = {
			part = inst,
			day = if typeof(pale) == "Color3" then pale else inst.Color,
			ember = night:Lerp(Color3.fromRGB(120, 62, 34), 0.5),
			night = night,
			late = (at.X * 0.137 + at.Z * 0.211) % 1,
		}
	end
end

local function tend(tag: string, add: (Instance) -> (), all: { [Instance]: any })
	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
		all[inst] = nil
	end)
end

-- wild — сила грозы: в тучах фонари горят и днём.
local function lightUp(night: number, wild: number)
	local k = math.clamp((night - 0.2) / 0.6, 0, 1)
	for _, lamp in lamps do
		lamp.light.Brightness = lamp.bright * k
		lamp.light.Enabled = k > 0
	end
	-- Раньше все лампочки разом вспыхивали в полную силу ещё на светлом закате: ядовито-жёлтые пятна,
	-- а света вокруг нет. Теперь они загораются почти вместе, с лёгким разнобоем, и разгораются со светом:
	-- сначала теплеет стекло, потом оно начинает светиться и доходит до ночного цвета.
	for _, bulb in bulbs do
		local own = math.clamp((night - 0.24 - bulb.late * 0.05) / 0.4, 0, 1)
		own = math.max(own, math.clamp((wild - bulb.late * 0.05) / 0.7, 0, 1))
		own = math.floor(own * 40 + 0.5) / 40 -- цвет меняем ступенями: у каждой лампочки это запись в деталь
		if bulb.lit ~= own then
			bulb.lit = own
			bulb.part.Material = if own > 0.3
				then Enum.Material.Neon
				else Enum.Material.SmoothPlastic
			bulb.part.Color = if own <= 0.3
				then bulb.day:Lerp(bulb.ember, own / 0.3)
				else bulb.ember:Lerp(bulb.night, (own - 0.3) / 0.7)
		end
	end
end

-- Небо --------------------------------------------------------------------------------------------

-- Обычное небо Roblox на закате уходит в грязно-зелёный, а дымкой его не покрасить. Поэтому
-- вокруг гавани стоит кольцо полотен с градиентом, как туман у гор (Game/Bay, buildMist).
-- Полотно — Beam: SurfaceGui движок дорисовывал по очереди, и часть неба секундами оставалась дневной.
type Card = { sheet: Beam, west: number }
local SKY_CARDS, SKY_RADIUS, SKY_BOTTOM, SKY_TOP = 16, 1500, -60, 1500

local function buildSky(parent: Instance): { Card }
	local cards: { Card } = {}
	local wide = 2 * SKY_RADIUS * math.tan(math.pi / SKY_CARDS) + 0.3 -- шире нельзя: нахлёст виден полосой
	for i = 1, SKY_CARDS do
		local a = i / SKY_CARDS * 2 * math.pi
		local at = Vector3.new(math.cos(a), 0, math.sin(a)) * SKY_RADIUS
			+ Vector3.new(0, (SKY_BOTTOM + SKY_TOP) / 2, 0)
		local part = Ui.new("Part", {
			Name = "SkyCard",
			Size = Vector3.new(wide, SKY_TOP - SKY_BOTTOM, 1),
			CFrame = CFrame.lookAt(at, Vector3.new(0, at.Y, 0)),
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = parent,
		})
		-- Лента идёт сверху вниз, шириной вдоль полотна.
		local function edge(y: number): Attachment
			return Ui.new("Attachment", {
				CFrame = CFrame.fromMatrix(Vector3.new(0, y, 0), Vector3.yAxis, Vector3.xAxis),
				Parent = part,
			})
		end
		local half = part.Size.Y / 2
		local sheet = Ui.new("Beam", {
			Attachment0 = edge(half),
			Attachment1 = edge(-half),
			Width0 = wide,
			Width1 = wide,
			CurveSize0 = 0,
			CurveSize1 = 0,
			Segments = 30,
			FaceCamera = false,
			LightInfluence = 0,
			LightEmission = 0,
			Enabled = false,
			Parent = part,
		})
		-- Солнце садится за x = −∞ и встаёт из x = +∞.
		table.insert(cards, { sheet = sheet, west = -math.cos(a) })
	end
	return cards
end

local function paintSky(cards: { Card }, mists: { Frame }, look: Look, wild: number)
	local on = look.dome > 0.01
	-- В грозу солнечной стороны нет: все полотна одного цвета, стыков не видно.
	local sunny = (1 - look.night * 0.8) * (1 - wild)
	local rising = look.clock > 24
	for _, card in cards do
		card.sheet.Enabled = on
		if not on then
			continue
		end
		-- Сторона, где солнце, ярче, противоположная уходит в верхний цвет.
		local near = (if rising then -card.west else card.west) * 0.5 + 0.5
		local low = look.low:Lerp(look.high, (1 - near) * 0.45 * sunny)
		card.sheet.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, look.high),
			ColorSequenceKeypoint.new(0.55, look.high:Lerp(low, 0.25)),
			ColorSequenceKeypoint.new(0.86, low),
			ColorSequenceKeypoint.new(1, low),
		})
		local hide = 1 - look.dome
		card.sheet.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.12, 1 - look.dome * (0.29 + 0.6 * wild)),
			NumberSequenceKeypoint.new(0.3, 1 - look.dome * (0.72 + 0.28 * wild)),
			NumberSequenceKeypoint.new(0.62, hide),
			NumberSequenceKeypoint.new(1, hide),
		})
	end
	for _, mist in mists do
		mist.BackgroundColor3 = look.low
	end
end

-- Фонарики и светлячки --------------------------------------------------------------------------

type Floater = {
	model: Model,
	parts: { BasePart },
	light: PointLight?,
	at: Vector3,
	phase: number,
	flame: ParticleEmitter?,
	paper: SurfaceAppearance?, -- светится от пламени
	speed: number, -- небесный: студов вверх в секунду; у лотоса 0
	shown: number,
}

local LOTUS_GLOW, SKY_GLOW = rgb(255, 196, 108), rgb(255, 146, 58)
-- Лотосы по бокам от места, куда падает крючок.
local LOTUS: { Vector3 } = {
	Vector3.new(-37, 0, 15),
	Vector3.new(-31, 0, 36),
	Vector3.new(-20, 0, 47),
	Vector3.new(-52, 0, 42),
	Vector3.new(-37, 0, 56),
	Vector3.new(40, 0, 13),
	Vector3.new(33, 0, 33),
	Vector3.new(22, 0, 45),
	Vector3.new(44, 0, 24),
	Vector3.new(38, 0, 54),
}
local SKY_COUNT = 16
local SKY_LOW, SKY_HIGH = 14, 150

local floaters: { Floater } = {}
local folder = Instance.new("Folder")
folder.Name = "NightLights"

local function floater(
	name: string,
	scale: number,
	glow: Color3,
	at: Vector3,
	lamp: boolean
): Floater?
	local model = Skins.place(name, CFrame.identity, folder, scale)
	if not model then
		return nil
	end
	local parts: { BasePart } = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CastShadow = false
			inst.Transparency = 1
			if inst.Name == "Glow" then
				inst.Material = Enum.Material.Neon
				inst.Color = glow
			end
			table.insert(parts, inst)
		end
	end
	model.WorldPivot = CFrame.identity
	-- Лампа лотоса стоит на месте, качается только сам лотос: свет, который двигается, Roblox
	-- пересчитывает заново.
	local light: PointLight? = nil
	if lamp then
		local post = Ui.new("Part", {
			Name = "LotusLamp",
			Size = Vector3.one * 0.2,
			Position = at + Vector3.new(0, 1.4, 0),
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = folder,
		})
		light = Ui.new("PointLight", {
			Color = glow,
			Range = 13,
			Brightness = 0,
			Enabled = false,
			Shadows = false,
			Parent = post,
		})
	end
	-- Небесный фонарик поднимает огонь: пламя в горелке и отсвет на бумаге, который дрожит.
	local flame: ParticleEmitter? = nil
	local paper: SurfaceAppearance? = nil
	local bag = model:FindFirstChildWhichIsA("MeshPart", true)
	if not lamp and bag then
		paper = bag:FindFirstChildOfClass("SurfaceAppearance")
		local burner = Instance.new("Attachment")
		burner.CFrame = bag.CFrame:ToObjectSpace(CFrame.new(0, -1.55 * scale, 0))
		burner.Parent = bag
		flame = Ui.new("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/fire_main.dds",
			Enabled = false,
			LockedToPart = true,
			LightEmission = 0.9,
			LightInfluence = 0,
			Brightness = 2.2,
			Rate = 11,
			Lifetime = NumberRange.new(0.45, 0.75),
			Speed = NumberRange.new(1.1 * scale, 1.7 * scale),
			SpreadAngle = Vector2.new(6, 6),
			Rotation = NumberRange.new(-12, 12),
			EmissionDirection = Enum.NormalId.Top,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 236, 170)),
				ColorSequenceKeypoint.new(0.5, rgb(255, 176, 70)),
				ColorSequenceKeypoint.new(1, rgb(255, 96, 24)),
			}),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.85 * scale),
				NumberSequenceKeypoint.new(0.35, 0.7 * scale),
				NumberSequenceKeypoint.new(1, 0.1 * scale),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.5),
				NumberSequenceKeypoint.new(0.25, 0.1),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = burner,
		})
	end
	return {
		model = model,
		parts = parts,
		light = light,
		flame = flame,
		paper = paper,
		at = at,
		phase = math.random() * 6.28,
		speed = 0,
		shown = 0,
	}
end

local function skyPlace(): (number, number)
	-- Над открытой водой за местом заброса: по бокам скалы, справа арка и каменная игла.
	return math.random(-80, 15), math.random(105, 215)
end

local function buildFloaters()
	for _, at in LOTUS do
		local home = Vector3.new(at.X, WATER + 0.02, at.Z)
		local made = floater("night_lotus", 1 + math.random() * 0.35, LOTUS_GLOW, home, true)
		if made then
			table.insert(floaters, made)
		end
	end
	for i = 1, SKY_COUNT do
		local x, z = skyPlace()
		local at = Vector3.new(x, SKY_LOW + (SKY_HIGH - SKY_LOW) * i / SKY_COUNT, z)
		local made = floater("night_sky", 1.2 + math.random() * 0.7, SKY_GLOW, at, false)
		if made then
			made.speed = 2.2 + math.random() * 1.4
			table.insert(floaters, made)
		end
	end
	folder.Parent = workspace
end

local function setShown(f: Floater, shown: number)
	if math.abs(shown - f.shown) < 0.02 and shown ~= 0 and shown ~= 1 or shown == f.shown then
		return
	end
	f.shown = shown
	for _, part in f.parts do
		part.Transparency = 1 - shown
	end
	if f.flame then
		f.flame.Enabled = shown > 0.3
	end
	if f.light then
		f.light.Brightness = 1.5 * shown
		f.light.Enabled = shown > 0
	end
end

-- Светлячки над берегом и искорки планктона у воды: два облака вокруг камеры.
local function cloud(name: string, color: Color3, size: number, props: { [string]: any })
	local part = Ui.new("Part", {
		Name = name,
		Size = Vector3.new(70, props.Tall, 46),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = folder,
	})
	local emitter = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/forcefield_glow_main.dds",
		Enabled = false,
		Rate = props.Rate,
		Lifetime = NumberRange.new(3.5, 6),
		Speed = NumberRange.new(0.3, 1.1),
		SpreadAngle = Vector2.new(180, 180),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Color = ColorSequence.new(color),
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = 2,
		-- Огонёк загорается и гаснет дважды за полёт: медленно, это не мигание.
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, size),
			NumberSequenceKeypoint.new(0.45, size * 0.25),
			NumberSequenceKeypoint.new(0.7, size),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = NumberSequence.new(0.1),
		Parent = part,
	})
	return part, emitter
end

-- Ход -------------------------------------------------------------------------------------------

-- Камера в воде аквариума: там светлячкам не место.
local function inTank(eye: Vector3): boolean
	for _, inst in CollectionService:GetTagged("AquariumInside") do
		if inst:IsA("BasePart") then
			local p, half = inst.CFrame:PointToObjectSpace(eye), inst.Size / 2
			if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
				return true
			end
		end
	end
	return false
end

-- Доля круга сейчас. Проверка: workspace.DayPhase (0..1) останавливает время.
local function phase(): number
	local fixed = workspace:GetAttribute("DayPhase")
	if typeof(fixed) == "number" then
		return fixed % 1
	end
	local start = workspace:GetAttribute("DayStart")
	local since = workspace:GetServerTimeNow() - (if typeof(start) == "number" then start else 0)
	return (since / Config.Day.Length + Config.Day.Start) % 1
end

function DayNight.start()
	tend("NightLight", addLamp, lamps)
	tend("NightBulb", addBulb, bulbs)
	buildFloaters()
	local bugsAt, bugs = cloud("Fireflies", rgb(214, 255, 96), 0.55, { Tall = 7, Rate = 26 })
	local seaAt, sea = cloud("SeaGlow", rgb(90, 236, 255), 0.3, { Tall = 0.4, Rate = 34 })

	local terrain = workspace.Terrain
	local behind = workspace:WaitForChild("WaterBehindGlass") :: BasePart
	local look = table.clone(LOOKS[1])
	local cards = buildSky(folder)
	local mists: { Frame } = {}
	local function addMist(inst: Instance)
		if inst:IsA("Frame") and inst:FindFirstAncestor("MountainMist") then
			table.insert(mists, inst)
		end
	end
	local harbor = workspace:WaitForChild("Harbor")
	for _, inst in harbor:GetDescendants() do
		addMist(inst)
	end
	harbor.DescendantAdded:Connect(addMist)
	local sunAge, toneAge, floatAge = SUN_STEP, TONE_STEP, 0
	local lastStorm = 0

	local function effect(className: string): any
		for _, inst in Lighting:GetChildren() do
			if inst:IsA(className) and inst:GetAttribute("Harbor") then
				return inst
			end
		end
		return nil
	end

	local function tone()
		Lighting.Brightness = look.bright
		Lighting.ExposureCompensation = look.exposure
		Lighting.Ambient = look.ambient
		Lighting.OutdoorAmbient = look.outdoor
		Lighting.ColorShift_Top = look.shift
		local air = effect("Atmosphere")
		if air then
			air.Density = look.density
			air.Haze = look.haze
			air.Glare = look.glare
			air.Color = look.air
			air.Decay = look.decay
		end
		local grade = effect("ColorCorrectionEffect")
		if grade then
			grade.TintColor = look.tint
			grade.Saturation = look.warm
		end
		terrain.WaterColor = look.water
		behind.Color = look.water
		local clouds = terrain:FindFirstChildOfClass("Clouds")
		if clouds then
			clouds.Color = look.clouds
		end
		paintSky(cards, mists, look, lastStorm)
		lightUp(look.night, lastStorm)
		-- Для огней вертолёта (Controllers/Helicopter): насколько сейчас темно.
		workspace:SetAttribute("NightLevel", math.max(look.night, lastStorm))
	end

	RunService.Heartbeat:Connect(function(dt: number)
		sunAge += dt
		toneAge += dt
		floatAge += dt
		local diving = Lighting:GetAttribute("Dive") == true
		-- Гроза приходит и уходит за секунды: обновляем чаще, чтобы не было ступенек.
		local rough = Lighting:GetAttribute("Storm")
		local wild = if typeof(rough) == "number" then rough else 0
		if toneAge >= (if wild ~= lastStorm then 1 / 30 else TONE_STEP) and not diving then
			toneAge, lastStorm = 0, wild
			lookAt(phase(), look)
			if wild > 0 then
				storm(look, wild)
			end
			tone()
			if sunAge >= SUN_STEP then
				sunAge = 0
				Lighting.ClockTime = look.clock % 24
				Lighting.GeographicLatitude = look.tilt
			end
			local eye = workspace.CurrentCamera.CFrame.Position
			local lit = look.night > 0.6
			-- Светлячки — над травой, где стоит камера; у воды и под водой их нет.
			local wet = inTank(eye)
			if wet and bugs.Enabled then
				bugs:Clear()
			end
			bugs.Enabled = lit and not wet and eye.Z < H.ShoreZ + 4 and eye.Y > WATER
			sea.Enabled = lit and eye.Z > -45 and eye.Y > WATER
			bugsAt.Position = Vector3.new(eye.X, H.LandHeight + 5, math.min(eye.Z, H.ShoreZ - 40))
			seaAt.Position = Vector3.new(eye.X, WATER + 0.5, math.max(eye.Z + 30, 38))
		end
		if floatAge < FLOAT_STEP then
			return
		end
		local step = floatAge
		floatAge = 0
		local t = os.clock()
		local night = smooth((look.night - 0.45) / 0.5)
		for _, f in floaters do
			if f.speed == 0 then
				setShown(f, night)
				if f.shown > 0 then
					local drift = Vector3.new(
						math.sin(t * 0.11 + f.phase) * 2,
						0,
						math.cos(t * 0.09 + f.phase) * 1.6
					)
					f.model:PivotTo(
						CFrame.new(
							f.at + drift + Vector3.new(0, math.sin(t * 1.3 + f.phase) * 0.12, 0)
						)
							* CFrame.Angles(
								math.sin(t + f.phase) * 0.05,
								t * 0.06 + f.phase,
								math.cos(t * 0.8 + f.phase) * 0.05
							)
					)
				end
			else
				local y = f.at.Y + f.speed * step
				if y > SKY_HIGH then
					local x, z = skyPlace()
					f.at = Vector3.new(x, SKY_LOW, z)
				else
					f.at = Vector3.new(f.at.X + 0.5 * step, y, f.at.Z)
				end
				-- Проявляется у воды и тает в вышине.
				local edge = smooth((f.at.Y - SKY_LOW) / 14) * smooth((SKY_HIGH - f.at.Y) / 30)
				setShown(f, night * edge)
				if f.shown > 0 then
					if f.paper then
						-- Медленное дыхание и мелкая дрожь огня, без вспышек.
						f.paper.EmissiveStrength = 1.15
							+ 0.16 * math.sin(t * 1.9 + f.phase)
							+ 0.22 * math.noise(t * 3.1, f.phase)
					end
					f.model:PivotTo(
						CFrame.new(f.at + Vector3.new(math.sin(t * 0.3 + f.phase) * 2.5, 0, 0))
							* CFrame.Angles(
								math.sin(t * 0.7 + f.phase) * 0.08,
								f.phase,
								math.cos(t * 0.6 + f.phase) * 0.08
							)
					)
				end
			end
		end
	end)
end

return DayNight
