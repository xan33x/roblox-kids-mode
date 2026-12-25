--!strict
-- Круги боя с Кракеном, как в osu: на экране по очереди появляются круги с номерами, вокруг каждого
-- сжимается кольцо, и тапнуть надо в миг, когда оно сойдётся с кругом. Когда какой круг, решает
-- shared/KrakenFight; здесь — где он на экране, как выглядит и куда попал палец.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KrakenFight = require(ReplicatedStorage.Shared.KrakenFight)
local Ui = require(script.Parent.Ui)

local KrakenRings = {}

local F = Config.Kraken
local SIZE = 128 -- круг, точек макета
local TOUCH = 1.45 -- палец может промахнуться мимо круга во столько раз
local WIDE = 2.9 -- во сколько раз кольцо больше круга, когда появляется
local SPARKS, DOTS = 24, 5

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function pair(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new(a, b)
end

-- Каждый залп своего цвета: видно, где кончился один и начался другой.
local PAINT = {
	{ pair(rgb(150, 240, 255), rgb(20, 142, 240)), rgb(150, 236, 255) },
	{ pair(rgb(255, 226, 120), rgb(255, 128, 20)), rgb(255, 214, 96) },
	{ pair(rgb(255, 170, 226), rgb(232, 44, 142)), rgb(255, 164, 220) },
	{ pair(rgb(214, 255, 120), rgb(62, 190, 30)), rgb(206, 255, 128) },
}
local FAIL = pair(rgb(150, 158, 172), rgb(78, 86, 102))

-- Как называется попадание и какого оно цвета.
KrakenRings.Grades = {
	perfect = { text = "PERFECT!", color = rgb(255, 120, 220) },
	great = { text = "GREAT!", color = rgb(90, 210, 255) },
	good = { text = "GOOD", color = rgb(130, 240, 110) },
	miss = { text = "MISS", color = rgb(255, 104, 112) },
} :: { [string]: { text: string, color: Color3 } }

type Circle = {
	holder: Frame,
	scale: UIScale,
	paint: UIGradient,
	number: TextLabel,
	ring: Frame,
	edge: UIStroke,
	word: TextLabel,
	wordScale: UIScale,
	dots: { Frame }, -- дорожка от прошлого круга
	at: Vector2,
	note: number,
	state: string, -- wait / hit / miss
	doneAt: number,
	nudgeAt: number, -- тапнули слишком рано: круг качает головой
}

export type Rings = {
	-- Новый залп: круги разложены по экрану и ждут своего времени.
	start: (volley: KrakenFight.Volley, seed: number, round: number) -> (),
	-- t — секунд от начала залпа. Зовётся каждый кадр.
	step: (t: number) -> (),
	-- Тап в точку экрана at (nil — клавиша, целиться не надо). Возвращает номер круга.
	tap: (t: number, at: Vector2?) -> number?,
	clear: () -> (),
}

-- Где круги на экране: рядом с прошлым, но не поверх соседей.
local function layout(rng: Random, screen: Vector2, notes: { number }, k: number): { Vector2 }
	-- Сверху полоса здоровья, снизу подсказка: круги между ними.
	local top = (74 + SIZE * 0.6) * k
	local bottom = screen.Y - (90 + SIZE * 0.6) * k
	local middle = Vector2.new(screen.X / 2, (top + bottom) / 2)
	local half = Vector2.new(math.min(screen.X * 0.31, 390 * k), (bottom - top) / 2)
	local out: { Vector2 } = {}
	for i in notes do
		local best, room = middle, -math.huge
		for _ = 1, 24 do
			local at = middle
				+ Vector2.new(rng:NextNumber(-1, 1) * half.X, rng:NextNumber(-1, 1) * half.Y)
			-- Свободнее всего среди прошлых кругов, но и не на другом конце экрана от последнего.
			local gap = math.huge
			for j = math.max(1, i - 3), i - 1 do
				gap = math.min(gap, (at - out[j]).Magnitude)
			end
			local far = if i > 1 then (at - out[i - 1]).Magnitude else 0
			local score = math.min(gap, SIZE * k * 1.35) - math.max(0, far - SIZE * k * 2.6) * 0.5
			if score > room then
				best, room = at, score
			end
		end
		out[i] = best
	end
	return out
end

local function backOut(u: number): number
	u = math.clamp(u, 0, 1) - 1
	return 1 + 2.7 * u ^ 3 + 1.7 * u ^ 2
end

function KrakenRings.new(
	gui: ScreenGui,
	judged: (index: number, grade: string, t: number, at: Vector2) -> ()
): Rings
	local circles: { Circle } = {}
	local function round(props: { [string]: any }): Frame
		props.AnchorPoint = Vector2.new(0.5, 0.5)
		props.Position = props.Position or UDim2.fromScale(0.5, 0.5)
		props.BorderSizePixel = 0
		local frame = Ui.new("Frame", props)
		Ui.round(frame, UDim.new(0.5, 0))
		return frame
	end
	for i = 1, F.CirclesMost do
		local holder: Frame = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(SIZE, SIZE),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 20 - i, -- ранний круг поверх позднего
			Parent = gui,
		})
		round({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = Ui.INK, Parent = holder })
		round({
			Size = UDim2.new(1, -10, 1, -10),
			BackgroundColor3 = Ui.WHITE,
			ZIndex = 2,
			Parent = holder,
		})
		local face = round({
			Size = UDim2.new(1, -28, 1, -28),
			BackgroundColor3 = Ui.WHITE,
			ZIndex = 3,
			Parent = holder,
		})
		local paint = Ui.new("UIGradient", { Rotation = 90, Parent = face })
		round({
			Position = UDim2.fromScale(0.5, 0.25),
			Size = UDim2.fromScale(0.56, 0.24),
			BackgroundColor3 = Ui.WHITE,
			BackgroundTransparency = 0.55,
			ZIndex = 4,
			Parent = holder,
		})
		local number = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.7, 0.56),
			FontFace = Ui.GOTHAM,
			Outline = 4,
			ZIndex = 6,
			Text = tostring(i),
			Parent = holder,
		})
		Ui.extrude(number, Ui.INK, 3)
		local ring = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Visible = false,
			ZIndex = 21,
			Parent = gui,
		})
		Ui.round(ring, UDim.new(0.5, 0))
		local edge = Ui.new("UIStroke", { Thickness = 6, Color = Ui.WHITE, Parent = ring })
		local word = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Size = UDim2.fromOffset(250, 46),
			Outline = 4.5,
			Visible = false,
			ZIndex = 24,
			Parent = gui,
		})
		local dots: { Frame } = {}
		if i > 1 then
			for d = 1, DOTS do
				dots[d] = round({
					Size = UDim2.fromOffset(9, 9),
					BackgroundColor3 = Ui.WHITE,
					BackgroundTransparency = 0.25,
					Visible = false,
					ZIndex = 12,
					Parent = gui,
				})
			end
		end
		circles[i] = {
			holder = holder,
			scale = Ui.new("UIScale", { Parent = holder }),
			paint = paint,
			number = number,
			ring = ring,
			edge = edge,
			word = word,
			wordScale = Ui.new("UIScale", { Parent = word }),
			dots = dots,
			at = Vector2.zero,
			note = 0,
			state = "miss",
			doneAt = -10,
			nudgeAt = -10,
		}
	end

	-- Искры из-под пальца.
	type Spark = { image: ImageLabel, from: Vector2, way: Vector2, startAt: number, size: number }
	local sparks: { Spark } = {}
	for i = 1, SPARKS do
		sparks[i] = {
			image = Ui.fx("spark", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Visible = false,
				ZIndex = 23,
				Parent = gui,
			}),
			from = Vector2.zero,
			way = Vector2.zero,
			startAt = -10,
			size = 0,
		}
	end
	local nextSpark = 0
	local function burst(at: Vector2, color: Color3, count: number)
		for i = 1, count do
			nextSpark = nextSpark % SPARKS + 1
			local spark = sparks[nextSpark]
			local a = (i + math.random() * 0.6) / count * math.pi * 2
			local k = Ui.scale()
			spark.image.ImageColor3 = color:Lerp(Ui.WHITE, 0.35)
			spark.from, spark.startAt = at, os.clock()
			spark.way = Vector2.new(math.cos(a), math.sin(a)) * (95 + math.random() * 60) * k
			spark.size = (46 + math.random() * 22) * k
		end
	end

	local count, colour = 0, Ui.WHITE

	-- Раскладка под нынешний экран. Выключенный ScreenGui помнит старый размер, а телефон могут
	-- повернуть посреди боя, поэтому step сверяет размер каждый кадр и кладёт круги заново.
	local pattern: { seed: number, notes: { number } }? = nil
	local placedSize, placedScale = Vector2.zero, 0
	local function place()
		local now = pattern
		if not now then
			return
		end
		local k = Ui.scale()
		placedSize, placedScale = gui.AbsoluteSize, k
		local places = layout(Random.new(now.seed), placedSize, now.notes, k)
		for i, at in places do
			local c = circles[i]
			c.at = at
			c.holder.Position = UDim2.fromOffset(at.X, at.Y)
			c.ring.Position = c.holder.Position
			if i > 1 then
				local from, way = places[i - 1], at - places[i - 1]
				-- Дорожка между краями кругов, а не под ними.
				local edge = math.min(0.42, SIZE * k * 0.55 / math.max(1, way.Magnitude))
				for d, dot in c.dots do
					local on = from + way * (edge + (1 - 2 * edge) * (d - 0.5) / DOTS)
					dot.Position = UDim2.fromOffset(on.X, on.Y)
				end
			end
		end
	end

	local function judge(i: number, grade: string, t: number)
		local c = circles[i]
		local look = KrakenRings.Grades[grade]
		c.state, c.doneAt = if grade == "miss" then "miss" else "hit", os.clock()
		c.word.Text, c.word.TextColor3 = look.text, look.color
		c.word.Position =
			UDim2.fromOffset(c.at.X, c.at.Y - (if grade == "miss" then 0 else 74 * Ui.scale()))
		if grade == "miss" then
			c.paint.Color = FAIL
		else
			c.edge.Color = look.color
			burst(
				c.at,
				look.color,
				if grade == "perfect" then 9 elseif grade == "great" then 6 else 4
			)
		end
		judged(i, grade, t, c.at)
	end

	local function start(volley: KrakenFight.Volley, seed: number, number: number)
		pattern = { seed = seed * 131 + number, notes = volley.notes }
		local paint = PAINT[(number - 1) % #PAINT + 1]
		count = #volley.notes
		colour = paint[2] :: any
		for i, c in circles do
			local note = volley.notes[i]
			c.holder.Visible, c.ring.Visible, c.word.Visible = false, false, false
			for _, dot in c.dots do
				dot.Visible = false
			end
			if not note then
				continue
			end
			c.note, c.state, c.nudgeAt = note, "wait", -10
			c.paint.Color = paint[1] :: any
			c.edge.Color = colour
		end
		place()
	end

	local function step(t: number)
		local k, clock = Ui.scale(), os.clock()
		if gui.AbsoluteSize ~= placedSize or k ~= placedScale then
			place()
		end
		local last = F.Grades[#F.Grades].window
		for i = 1, count do
			local c = circles[i]
			local appears = c.note - F.Approach
			if c.state == "wait" then
				local live = t - appears
				c.holder.Visible, c.ring.Visible = live > 0, live > 0
				for d, dot in c.dots do
					dot.Visible = live > d * 0.03 and t < c.note - 0.1
				end
				if live <= 0 then
					continue
				end
				local left = (c.note - t) / F.Approach
				local shake = math.max(0, 1 - (clock - c.nudgeAt) / 0.22)
				c.scale.Scale = k * backOut(live / 0.2)
				c.holder.Position =
					UDim2.fromOffset(c.at.X + math.sin(clock * 60) * 7 * k * shake, c.at.Y)
				local size = SIZE * k * (if left > 0 then 1 + (WIDE - 1) * left else 1 + left * 0.8)
				c.ring.Size = UDim2.fromOffset(size, size)
				c.edge.Thickness = 6 * k
				c.edge.Transparency = math.clamp(left * 0.9 - 0.15, 0, 0.75)
				-- Самый миг: кольцо белеет.
				c.edge.Color = if math.abs(t - c.note) <= F.Grades[1].window
					then Ui.WHITE
					else colour
				if t - c.note > last then
					judge(i, "miss", t)
				end
				continue
			end
			local u = clock - c.doneAt
			for _, dot in c.dots do
				dot.Visible = false
			end
			local lasts = 0.62
			c.word.Visible = u < lasts
			c.wordScale.Scale = k
				* (if u < 0.16 then 0.4 + 0.6 * backOut(u / 0.16) else 1)
				* (1 - math.clamp((u - lasts + 0.12) / 0.12, 0, 1))
			if c.state == "hit" then
				c.holder.Visible = u < 0.16
				c.scale.Scale = k * (1 + 0.5 * u / 0.16) * (1 - (u / 0.16) ^ 3)
				c.ring.Visible = u < 0.3
				local size = SIZE * k * (1 + 1.3 * (1 - (1 - math.min(1, u / 0.3)) ^ 2))
				c.ring.Size = UDim2.fromOffset(size, size)
				c.edge.Thickness = 11 * k * math.max(0, 1 - u / 0.3)
				c.edge.Transparency = math.clamp(u / 0.3, 0, 1)
			else
				c.ring.Visible = false
				c.holder.Visible = u < 0.32
				c.scale.Scale = k * (1 - 0.45 * math.min(1, u / 0.32))
				c.holder.Position = UDim2.fromOffset(c.at.X, c.at.Y + 260 * k * u * u * 3)
			end
		end
		for _, spark in sparks do
			local u = (clock - spark.startAt) / 0.42
			spark.image.Visible = u < 1
			if u < 1 then
				local at = spark.from + spark.way * (1 - (1 - u) ^ 3)
				local size = spark.size * (1 - u)
				spark.image.Position = UDim2.fromOffset(at.X, at.Y)
				spark.image.Size = UDim2.fromOffset(size, size)
				spark.image.Rotation = u * 120
			end
		end
	end

	return {
		start = start,
		step = step,
		tap = function(t: number, at: Vector2?): number?
			for i = 1, count do
				local c = circles[i]
				if c.state ~= "wait" or t < c.note - F.Approach + 0.05 then
					continue
				end
				if at and (at - c.at).Magnitude > SIZE / 2 * TOUCH * Ui.scale() then
					continue
				end
				local grade = KrakenFight.grade(t - c.note)
				if grade == "miss" and t < c.note then
					c.nudgeAt = os.clock() -- рано: круг ещё ждёт
					return nil
				end
				judge(i, grade, t)
				return i
			end
			return nil
		end,
		clear = function()
			count, pattern = 0, nil
			for _, c in circles do
				c.holder.Visible, c.ring.Visible, c.word.Visible = false, false, false
				for _, dot in c.dots do
					dot.Visible = false
				end
			end
			for _, spark in sparks do
				spark.image.Visible = false
			end
		end,
	}
end

return KrakenRings
