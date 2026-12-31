--!strict
-- Полоска биома в погружении (Controllers/Cast): слева начало биома, справа конец, две риски делят его
-- на секции. Где игрок ещё не был — чёрно-серая, где бывал — в цвете, пройденное сейчас — ярче и со
-- светящейся кромкой. Рекорд отмечен сияющим столбиком: проплыл глубже — столбик едет вместе с кромкой.
-- Сменился биом — полоска проворачивается и открывается уже в его наряде.
-- set только запоминает глубину, рисует всё один обработчик: искры и дыхание живут и без вызовов.

local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Config = require(Shared.Config)
local DiveMoods = require(script.Parent.DiveMoods)
local Fishing = require(Shared.Fishing)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local BiomeBar = {}

-- Рисунки (art/ui/biomebar). fill и dim — 1024×96, frame — 1152×224 с окном (64,64)–(1088,160).
-- Пустая строка или нет строки — рисуем сами из цветов секций (DiveMoods).
type Art = { fill: string, dim: string, frame: string }
local ART: { [string]: Art } = {
	pier = {
		fill = "rbxassetid://139977498975887",
		dim = "rbxassetid://78019651126203",
		frame = "rbxassetid://127420273282953",
	},
	reef = {
		fill = "rbxassetid://115018426079446",
		dim = "rbxassetid://114272802029902",
		frame = "rbxassetid://71694931677270",
	},
	mangrove = {
		fill = "rbxassetid://129471593201547",
		dim = "rbxassetid://86272028365593",
		frame = "rbxassetid://77063084584883",
	},
	ocean = {
		fill = "rbxassetid://89960694158996",
		dim = "rbxassetid://70535275196139",
		frame = "rbxassetid://121147640726259",
	},
	frozen = {
		fill = "rbxassetid://121635451916135",
		dim = "rbxassetid://102248465914221",
		frame = "rbxassetid://133285719274436",
	},
	volcanic = {
		fill = "rbxassetid://75561199032345",
		dim = "rbxassetid://110443463423416",
		frame = "rbxassetid://75911550039356",
	},
	atlantis = {
		fill = "rbxassetid://95640859306632",
		dim = "rbxassetid://94298960409787",
		frame = "rbxassetid://122764205288162",
	},
}
local NO_ART: Art = { fill = "", dim = "", frame = "" }
-- Общие: метка рекорда 96×192, мягкое сияние 128×128, кромка воды 64×96 (яркий край справа).
local MARK_ART: string = "rbxassetid://113461980778163"
local GLOW_ART: string = "rbxassetid://131936894251270"
local EDGE_ART: string = "rbxassetid://125716212291339"

local WIDE, TALL = 576, 54
local INK = Color3.fromRGB(10, 13, 20)
local GOLD = Color3.fromRGB(255, 214, 92)
local KNOWN = Color3.fromRGB(158, 158, 166) -- на сколько темнее открытое раньше
local LOCKED = Color3.fromRGB(128, 134, 146) -- риска на закрытой части
local ROUND = UDim.new(0, 10)

local FOLD_DOWN, FOLD_UP = 0.28, 0.13 -- проворот на смене биома, секунд
local HOP = 0.4 -- прыжок риски
local FLARE = 0.7 -- вспышка рекорда
local CALM = 0.36 -- между вспышками света не меньше: не чаще трёх в секунду
local SPARKS = 12

export type Bar = {
	frame: Frame,
	begin: (record: number) -> (),
	set: (depth: number, up: boolean) -> (),
	stop: () -> (),
}

type Picture = { image: ImageLabel, corner: UICorner, gradient: UIGradient }
type Tick = { at: number, bar: Frame, age: number, open: boolean? }
type Spark = {
	image: ImageLabel,
	live: boolean,
	age: number,
	life: number,
	size: number,
	at: Vector2,
	speed: Vector2,
	spin: number,
}
type Look = {
	open: ColorSequence,
	closed: ColorSequence,
	accent: Color3,
	sprite: string,
	bits: { Color3 },
}

local function grey(color: Color3): Color3
	local light = 0.3 * color.R + 0.59 * color.G + 0.11 * color.B
	local v = 0.035 + 0.17 * light
	return Color3.new(v, v, v * 1.12)
end

local looks: { [number]: Look } = {}
local function lookOf(zone: number): Look
	local ready = looks[zone]
	if ready then
		return ready
	end
	-- DiveMoods незнакомому биому отдаёт палитру последнего. Такой красим по цвету его воды.
	local own = zone == 1 or DiveMoods.of(zone, 1) ~= DiveMoods.of(zone - 1, 1)
	local water: Color3 = Config.Zones[zone].water or Ui.BLUE
	local open, closed = {}, {}
	for section = 1, 3 do
		local mood = DiveMoods.of(zone, section)
		local from: Color3 = if own
			then mood.top:Lerp(mood.accent, 0.15)
			else water:Lerp(Ui.WHITE, 0.5 - 0.15 * section)
		local to: Color3 = if own
			then mood.fog:Lerp(mood.accent, 0.5)
			else Ui.deep(water, 0.12 * section)
		-- Внутри секции цвет течёт, на границе меняется резко.
		local low = if section == 1 then 0 else (section - 1) / 3 + 0.002
		local high = if section == 3 then 1 else section / 3 - 0.002
		table.insert(open, ColorSequenceKeypoint.new(low, from))
		table.insert(open, ColorSequenceKeypoint.new(high, to))
		table.insert(closed, ColorSequenceKeypoint.new(low, grey(from)))
		table.insert(closed, ColorSequenceKeypoint.new(high, grey(to)))
	end
	local theme = DiveMoods.theme(zone)
	local look: Look = {
		open = ColorSequence.new(open),
		closed = ColorSequence.new(closed),
		accent = if own then DiveMoods.of(zone, 2).accent else water:Lerp(Ui.WHITE, 0.45),
		sprite = if own then theme.burst else "bubble",
		bits = if own then theme.bits else { water:Lerp(Ui.WHITE, 0.6), Ui.WHITE },
	}
	looks[zone] = look
	return look
end

local function artOf(zone: number): Art
	return ART[Config.Zones[zone].id] or NO_ART
end

-- Полоса целиком, всегда полной ширины: открывают её обрезкой, рисунок не сжимается.
local function picture(parent: Instance, z: number): Picture
	local image = Ui.new("ImageLabel", {
		Size = UDim2.new(0, WIDE, 1, 0),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		ScaleType = Enum.ScaleType.Stretch,
		ZIndex = z,
		Parent = parent,
	})
	return {
		image = image,
		corner = Ui.new("UICorner", { CornerRadius = ROUND, Parent = image }),
		gradient = Ui.new("UIGradient", { Parent = image }),
	}
end

local function paint(pic: Picture, art: string, colors: ColorSequence, shade: Color3, round: UDim)
	local drawn = art ~= ""
	pic.image.Image = art
	pic.image.ImageColor3 = shade
	pic.image.BackgroundColor3 = shade
	pic.image.BackgroundTransparency = if drawn then 1 else 0
	pic.gradient.Enabled = not drawn
	pic.gradient.Color = colors
	pic.corner.CornerRadius = round
end

local function clip(parent: Instance, z: number): Frame
	return Ui.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		ZIndex = z,
		Parent = parent,
	})
end

-- Мягкое пятно света; пока своего рисунка нет — из общего листа.
local function shine(props: { [string]: any }): ImageLabel
	props.AnchorPoint = Vector2.new(0.5, 0.5)
	local image: ImageLabel
	if GLOW_ART == "" then
		image = Ui.fx("glow", props)
	else
		props.BackgroundTransparency = 1
		props.Image = GLOW_ART
		image = Ui.new("ImageLabel", props)
	end
	image.ScaleType = Enum.ScaleType.Stretch
	return image
end

-- Рисунки скачиваем заранее: биом мелькает за секунду, ждать некогда.
local warmed = false
local function warm()
	if warmed then
		return
	end
	warmed = true
	local list = {}
	local function add(image: string)
		if image ~= "" then
			table.insert(list, Ui.new("ImageLabel", { Image = image }))
		end
	end
	for _, art in ART do
		add(art.fill)
		add(art.dim)
		add(art.frame)
	end
	add(MARK_ART)
	add(EDGE_ART)
	if #list == 0 then
		return
	end
	task.spawn(function()
		ContentProvider:PreloadAsync(list)
		for _, label in list do
			label:Destroy()
		end
	end)
end

function BiomeBar.new(parent: Instance, position: UDim2, z: number): Bar
	warm()
	-- Корень — сама полоса; рамка и метка рекорда выступают за него сверху и снизу.
	local root: Frame = Ui.new("Frame", {
		Name = "BiomeBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = position,
		Size = UDim2.fromOffset(WIDE, TALL),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = z,
		Parent = parent,
	})
	-- Всё, что проворачивается: высоты внутри — долями, поэтому сжать можно одним свойством.
	local body: Frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = root,
	})

	-- Скачать рисунок мало: распаковывает его движок, только когда видит на экране, а это полсекунды.
	-- Поэтому все наряды лежат почти прозрачной стопкой под полосой и готовы к смене биома.
	local stack: Frame = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 0,
		Parent = body,
	})
	for _, art in ART do
		for _, image in { art.fill, art.dim, art.frame } do
			if image ~= "" then
				Ui.new("ImageLabel", {
					Size = UDim2.fromScale(1, 1),
					BackgroundTransparency = 1,
					Image = image,
					ImageTransparency = 0.97,
					ScaleType = Enum.ScaleType.Stretch,
					Parent = stack,
				})
			end
		end
	end

	local closed = picture(body, 1)
	local knownClip = clip(body, 2)
	local known = picture(knownClip, 1)
	local nowClip = clip(body, 3)
	local now = picture(nowClip, 1)
	-- Кромка воды: внутри обрезки, поэтому сама едет с её правым краем.
	local edge: ImageLabel = Ui.new("ImageLabel", {
		AnchorPoint = Vector2.new(1, 0),
		-- Яркая линия рисунка — на 55-й точке из 64: её и ставим на край открытой части.
		Position = UDim2.new(1, if EDGE_ART == "" then 0 else TALL * 6 / 96, 0, 0),
		Size = UDim2.new(0, TALL * 64 / 96, 1, 0),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = if EDGE_ART == "" then 0 else 1,
		BorderSizePixel = 0,
		Image = EDGE_ART,
		ScaleType = Enum.ScaleType.Stretch,
		ZIndex = 2,
		Parent = nowClip,
	})
	if EDGE_ART == "" then
		Ui.new("UIGradient", {
			Transparency = Sprites.keys({
				{ 0, 1 },
				{ 0.6, 0.62 },
				{ 0.84, 0.3 },
				{ 0.86, 0 },
				{ 1, 0 },
			}),
			Parent = edge,
		})
	end

	-- Запасной вид: объём трубки и двойная рамка.
	local gloss: Frame = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		ZIndex = 4,
		Parent = body,
	})
	Ui.round(gloss, ROUND)
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Ui.WHITE),
			ColorSequenceKeypoint.new(0.42, Ui.WHITE),
			ColorSequenceKeypoint.new(0.44, INK),
			ColorSequenceKeypoint.new(1, INK),
		}),
		Transparency = Sprites.keys({ { 0, 0.62 }, { 0.42, 0.86 }, { 0.44, 1 }, { 1, 0.55 } }),
		Parent = gloss,
	})
	local function outline(grow: number, thick: number, color: Color3, order: number): Frame
		local line = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, grow * 2, 1, grow * 2),
			BackgroundTransparency = 1,
			ZIndex = order,
			Parent = body,
		})
		Ui.round(line, UDim.new(0, ROUND.Offset + grow))
		Ui.border(line, color, thick)
		return line
	end
	local lip = outline(2, 5, Ui.WHITE, 5)
	local rim = outline(0, 4, INK, 6)

	local framed: ImageLabel = Ui.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(0, WIDE * 1152 / 1024, 224 / 96, 0),
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Stretch,
		ZIndex = 6,
		Parent = body,
	})

	local ticks: { Tick } = {}
	for i = 1, 2 do
		local bar = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(i / 3, 0.5),
			Size = UDim2.new(0, 4, 1, 0),
			BackgroundColor3 = LOCKED,
			BorderSizePixel = 0,
			ZIndex = 7,
			Parent = body,
		})
		Ui.border(bar, INK, 1.5)
		ticks[i] = { at = i / 3, bar = bar, age = HOP }
	end

	local glow = shine({
		Size = UDim2.new(0, 84, 2.1, 0),
		ImageTransparency = 0.5,
		Visible = false,
		ZIndex = 8,
		Parent = body,
	})
	-- Одна вспышка на обе риски и на рекорд: двух сразу не бывает.
	local ping = shine({ ImageTransparency = 1, Visible = false, ZIndex = 8, Parent = body })

	-- Метка рекорда: рисунок 96×192, без него — золотой столбик с ромбом.
	local mark: Frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.new(0, TALL, 2, 0),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 9,
		Parent = body,
	})
	local markScale: UIScale = Ui.new("UIScale", { Parent = mark })
	local halo = shine({
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.7, 1.15),
		ImageColor3 = GOLD,
		ImageTransparency = 0.4,
		ZIndex = 1,
		Parent = mark,
	})
	if MARK_ART == "" then
		local column = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, 6, 0.72, 0),
			BackgroundColor3 = Ui.WHITE,
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = mark,
		})
		Ui.round(column, UDim.new(0.5, 0))
		Ui.border(column, INK, 2)
		Ui.new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, GOLD),
				ColorSequenceKeypoint.new(0.5, Ui.WHITE),
				ColorSequenceKeypoint.new(1, GOLD),
			}),
			Parent = column,
		})
		local gem = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.12),
			Size = UDim2.fromOffset(12, 12),
			Rotation = 45,
			BackgroundColor3 = GOLD,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = mark,
		})
		Ui.border(gem, INK, 2)
	else
		Ui.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = MARK_ART,
			ScaleType = Enum.ScaleType.Stretch,
			ZIndex = 2,
			Parent = mark,
		})
	end
	-- Блик пробегает по столбику снизу вверх.
	local glint: ImageLabel = Ui.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(26, 26),
		BackgroundTransparency = 1,
		Image = Sprites.Id.glint,
		ImageTransparency = 1,
		ZIndex = 4,
		Parent = mark,
	})

	local sparks: { Spark } = {}
	for i = 1, SPARKS do
		sparks[i] = {
			image = Ui.new("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundTransparency = 1,
				Visible = false,
				ZIndex = 10,
				Parent = root,
			}),
			live = false,
			age = 0,
			life = 1,
			size = 10,
			at = Vector2.zero,
			speed = Vector2.zero,
			spin = 0,
		}
	end

	-- Где крючок: пишет set.
	local zone, part, rising = 1, 0, false
	local depth, record = 0, 0
	local best, bestZone, bestPart = 0, 0, 0 -- самая глубокая точка, прошлая или уже сегодняшняя
	local broken, flarePending = false, false
	-- Что нарисовано: меняет step.
	local shown = 1
	local look = lookOf(1)
	local fold: number? = nil -- доля проворота; nil — полоска раскрыта
	local fresh, heard = true, false -- наряд ещё не выбран; set уже звали
	local lastFill = 0
	local clock, flashed = 0, -1
	local pingAge, flareAge = 1, FLARE
	local drip, twinkle = 0, 0
	local link: RBXScriptConnection? = nil

	-- Пишем свойство, только когда число сдвинулось заметно.
	local drawn: { [string]: number } = {}
	local function moved(key: string, value: number, step: number): boolean
		local was = drawn[key]
		if was and math.abs(was - value) < step then
			return false
		end
		drawn[key] = value
		return true
	end

	local function dress(new: number)
		shown = new
		look = lookOf(new)
		local art = artOf(new)
		local round = if art.frame == "" then ROUND else UDim.new()
		paint(closed, art.dim, look.closed, Ui.WHITE, round)
		paint(known, art.fill, look.open, KNOWN, round)
		paint(now, art.fill, look.open, Ui.WHITE, round)
		gloss.Visible = art.fill == ""
		framed.Image = art.frame
		framed.Visible = art.frame ~= ""
		lip.Visible, rim.Visible = art.frame == "", art.frame == ""
		Ui.border(lip, look.accent, 5)
		local light = look.accent:Lerp(Ui.WHITE, 0.55)
		edge.ImageColor3, edge.BackgroundColor3 = light, light
		glow.ImageColor3 = look.accent
		for _, tick in ticks do
			tick.open = nil
		end
	end

	-- Искра из запаса: свободной нет — обойдёмся.
	local function fling(at: Vector2, speed: Vector2, sprite: string, color: Color3, size: number)
		for _, spark in sparks do
			if spark.live then
				continue
			end
			spark.live = true
			spark.age, spark.life = 0, 0.45 + 0.35 * math.random()
			spark.size = size
			spark.at, spark.speed = at, speed
			spark.spin = math.random(-160, 160)
			spark.image.Image = Sprites.Id[sprite] or Sprites.Id.glint
			spark.image.ImageColor3 = color
			spark.image.Rotation = math.random(0, 360)
			spark.image.Position = UDim2.fromOffset(at.X, at.Y)
			spark.image.Size = UDim2.new()
			spark.image.ImageTransparency = 0
			spark.image.Visible = true
			return
		end
	end

	local function flash(x: number, color: Color3, wide: number)
		flashed, pingAge = clock, 0
		ping.Position = UDim2.new(0, x, 0.5, 0)
		ping.Size = UDim2.new(0, wide, 2.6, 0)
		ping.ImageColor3 = color
		ping.Visible = true
	end

	-- Проворот по вертикали; на середине, когда полоски не видно, меняем наряд.
	local function turn(dt: number)
		if not fold and shown ~= zone then
			fold = 0
		end
		if not fold then
			return
		end
		local k = fold + dt / (if rising then FOLD_UP else FOLD_DOWN)
		if fold < 0.5 and k >= 0.5 then
			dress(zone)
			lastFill = part
		end
		fold = k
		local high = 1
		if k >= 1 then
			fold = nil
		elseif k < 0.5 then
			high = 1 - (k * 2) ^ 2
		else
			-- Раскрывается с небольшим перелётом.
			local left = 1 - (k - 0.5) * 2
			high = 1 - left ^ 3 + 2 * left ^ 2 * (1 - left)
		end
		if moved("high", high, 0.005) then
			body.Size = UDim2.fromScale(1, high)
		end
	end

	local function drawTicks(fill: number, open: number, dt: number)
		for _, tick in ticks do
			local at = tick.at - 1e-6
			if (lastFill >= at) ~= (fill >= at) then
				tick.age = 0
				if not rising and clock - flashed >= CALM then
					flash(tick.at * WIDE, look.accent:Lerp(Ui.WHITE, 0.4), 70)
				end
			end
			if tick.age < HOP then
				tick.age = math.min(tick.age + dt, HOP)
				local u = tick.age / HOP
				local jump = math.sin(math.pi * u) * (1 - 0.4 * u)
				tick.bar.Position = UDim2.new(tick.at, 0, 0.5, -7 * jump)
				tick.bar.Size = UDim2.new(0, 4 + 3 * jump, 1 + 0.35 * jump, 0)
			end
			local lit = open >= at
			if tick.open ~= lit then
				tick.open = lit
				tick.bar.BackgroundColor3 = if lit then look.accent:Lerp(Ui.WHITE, 0.7) else LOCKED
				tick.bar.BackgroundTransparency = if lit then 0.05 else 0.5
			end
		end
	end

	local function drawMark(x: number, dt: number)
		if flarePending and not (fold or rising) and clock - flashed >= CALM then
			flarePending = false
			flareAge = 0
			flash(x, GOLD, 150)
			for i = 1, 8 do
				local way = math.rad(i * 45 + math.random(-14, 14))
				local speed = Vector2.new(math.cos(way), math.sin(way)) * math.random(70, 130)
				fling(Vector2.new(x, TALL / 2), speed, "glint", GOLD, math.random(14, 22))
			end
		end
		if moved("mark", x, 0.25) then
			mark.Position = UDim2.new(0, x, 0.5, 0)
		end
		if flareAge < FLARE then
			flareAge = math.min(flareAge + dt, FLARE)
			markScale.Scale = 1 + 0.45 * (1 - flareAge / FLARE) ^ 2
		end
		-- Медленное дыхание света и редкий блик.
		local breath = 0.42 - 0.18 * math.sin(clock * 2.1)
		if moved("halo", breath, 0.015) then
			halo.ImageTransparency = breath
		end
		local run = math.min((clock % 2.4) / 0.7, 1)
		if moved("glint", run, 0.01) then
			glint.Position = UDim2.fromScale(0.5, 0.82 - 0.66 * run)
			glint.ImageTransparency = 1 - 0.95 * math.sin(math.pi * run)
		end
		twinkle += dt
		if twinkle >= 0.9 and not rising and not fold then
			twinkle = 0
			local at = Vector2.new(x + math.random(-9, 9), TALL * (math.random() * 1.4 - 0.2))
			fling(at, Vector2.new(0, -22), "glint", GOLD:Lerp(Ui.WHITE, 0.5), 13)
		end
	end

	local function drawSparks(dt: number)
		for _, spark in sparks do
			if not spark.live then
				continue
			end
			spark.age += dt
			local k = spark.age / spark.life
			if k >= 1 then
				spark.live = false
				spark.image.Visible = false
				continue
			end
			spark.speed *= math.exp(-2.4 * dt)
			spark.at += spark.speed * dt
			local size = spark.size * math.min(k / 0.2, 1) * (1 - 0.4 * k)
			spark.image.Position = UDim2.fromOffset(spark.at.X, spark.at.Y)
			spark.image.Size = UDim2.fromOffset(size, size)
			spark.image.Rotation += spark.spin * dt
			spark.image.ImageTransparency = math.clamp((k - 0.4) / 0.6, 0, 1)
		end
	end

	local function step(dt: number)
		if not heard then
			return
		end
		dt = math.min(dt, 0.1)
		clock += dt
		if fresh then
			-- Начало пути: сразу нужный биом, полоска только раскрывается.
			fresh = false
			dress(zone)
			lastFill, fold = part, 0.5
		end
		turn(dt)
		-- Старый биом перед сменой закрывается полным, на подъёме — пустым.
		local fill = if shown == zone then part elseif zone > shown then 1 else 0
		local open = if shown < bestZone then 1 elseif shown == bestZone then bestPart else 0
		open = math.max(open, fill)
		local x = fill * WIDE
		if moved("fill", x, 0.2) then
			nowClip.Size = UDim2.new(0, x, 1, 0)
			glow.Position = UDim2.new(0, x, 0.5, 0)
			glow.Visible = x > 0
		end
		if moved("open", open * WIDE, 0.2) then
			knownClip.Size = UDim2.new(0, open * WIDE, 1, 0)
		end
		local shimmer = 0.52 + 0.1 * math.sin(clock * 5)
		if moved("glow", shimmer, 0.015) then
			glow.ImageTransparency = shimmer
		end
		drawTicks(fill, open, dt)

		-- Глубже рекорда: закрытое открывается прямо под кромкой, с искрами биома.
		if not rising and not fold and depth > record and fill > lastFill then
			drip += dt
			if drip >= 0.09 then
				drip = 0
				local at = Vector2.new(x, TALL * (0.1 + 0.8 * math.random()))
				local speed = Vector2.new(math.random(10, 60), math.random(-50, 50))
				local color = look.bits[math.random(#look.bits)]
				fling(at, speed, look.sprite, color, math.random(11, 18))
			end
		end
		lastFill = fill

		local marked = shown == bestZone and open > 0
		if mark.Visible ~= marked then
			mark.Visible = marked
		end
		if marked then
			drawMark(bestPart * WIDE, dt)
		end
		if pingAge < 1 then
			pingAge = math.min(pingAge + dt / 0.5, 1)
			ping.ImageTransparency = 0.15 + 0.85 * pingAge
			ping.Visible = pingAge < 1
		end
		drawSparks(dt)
	end

	local function stop()
		if link then
			link:Disconnect()
			link = nil
		end
		root.Visible = false
	end
	root.Destroying:Connect(stop)

	return {
		frame = root,
		begin = function(was: number)
			stop()
			record = math.max(0, was)
			best, bestZone, bestPart = record, 0, 0
			if record > 0 then
				bestZone, bestPart = Fishing.progress(record)
			end
			zone, part, depth, rising = 1, 0, 0, false
			broken, flarePending = false, false
			fresh, heard = true, false
			pingAge, flareAge, flashed = 1, FLARE, -1
			clock, drip, twinkle = 0, 0, 0
			ping.Visible = false
			markScale.Scale = 1
			for _, tick in ticks do
				tick.age = HOP
				tick.bar.Position = UDim2.fromScale(tick.at, 0.5)
				tick.bar.Size = UDim2.new(0, 4, 1, 0)
			end
			for _, spark in sparks do
				spark.live = false
				spark.image.Visible = false
			end
			drawn.high = 0
			body.Size = UDim2.fromScale(1, 0)
			root.Visible = true
			link = RunService.RenderStepped:Connect(step)
		end,
		set = function(new: number, up: boolean)
			heard, depth, rising = true, new, up
			zone, part = Fishing.progress(new)
			if new > best then
				best, bestZone, bestPart = new, zone, part
			end
			-- Полметра запаса: рекорд и глубина могут разойтись на округлении.
			if not broken and not up and record > 0 and new > record + 0.5 then
				broken, flarePending = true, true
			end
		end,
		stop = stop,
	}
end

return BiomeBar
