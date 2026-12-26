--!strict
-- Трещины на стекле Кракена, как у настоящего битого стекла: белая крошка в точке удара, от неё
-- ломаные лучи, которые ветвятся и сужаются к концу, между лучами — обрывки колец. Лучи бегут от
-- удара за доли секунды, а кончики ещё пару секунд ползут дальше. Новая трещина упирается в старую и
-- дальше не идёт. Рисуем полосками на плоском экране: картинки не нужны, края чёткие вблизи.

local Ui = require(script.Parent.Ui)

local KrakenCracks = {}

local DOTS = 40 -- точек экрана на студ
local LIMIT = 760 -- больше полосок на стекле не бывает: телефон
local SHARE = LIMIT // 10 -- на один удар: в последнюю минуту их десять, и хватить должно каждому
local SPEED = 60 -- студов в секунду бежит трещина
local MELT = 3 -- за сколько последних секунд трещина тает
local GLOW = "rbxassetid://78942174966084" -- art/ui/fx.png: сияние в левом верхнем углу
local LINE = Color3.fromRGB(232, 248, 250)
local EDGE = Color3.fromRGB(4, 22, 28) -- тёмная кромка: у стекла есть толщина

-- a и b — концы на стекле, студы от середины. wait — через сколько секунд после удара появится.
type Bit = { a: Vector2, b: Vector2, wide: number, wait: number, clear: number, dark: boolean }
type Line = { frame: Frame, wait: number, clear: number, shown: boolean }
type Web = {
	lines: { Line },
	bits: { Bit },
	dust: { ImageLabel },
	born: number,
	life: number,
	ready: boolean, -- все полоски уже появились
}

export type Cracks = {
	hit: (at: Vector3, force: number, life: number) -> (),
	step: (now: number) -> (),
	clear: () -> (),
}

local function cross(a: Vector2, b: Vector2): number
	return a.X * b.Y - a.Y * b.X
end

local function polar(angle: number, r: number): Vector2
	return Vector2.new(math.cos(angle), math.sin(angle)) * r
end

-- Где отрезок p–q впервые пересекает старые трещины: доля пути или nil.
local function blocked(p: Vector2, q: Vector2, webs: { Web }): number?
	local first: number? = nil
	local r = q - p
	for _, web in webs do
		for _, bit in web.bits do
			local s = bit.b - bit.a
			local d = cross(r, s)
			if math.abs(d) > 1e-6 then
				local gap = bit.a - p
				local t, u = cross(gap, s) / d, cross(gap, r) / d
				if t > 0.02 and t <= 1 and u >= 0 and u <= 1 and t < (first or 2) then
					first = t
				end
			end
		end
	end
	return first
end

-- Рисунок одной трещины. Число полосок — до сотни с небольшим при полной силе.
local function draw(center: Vector2, force: number, radius: number, webs: { Web }, rng: Random)
	local bits: { Bit } = {}
	local count = math.floor(5 + 6 * force + 0.5)
	local reach = 3.4 + 8.6 * force
	local turn = rng:NextNumber(0, math.pi * 2)

	local function ray(
		from: Vector2,
		angle: number,
		long: number,
		wide: number,
		wait: number,
		branch: boolean
	): { Vector2 }
		local path = { from }
		local at, heading, gone = from, angle, 0
		local pause = 0 -- кончик ползёт с остановками
		while gone < long do
			-- Идёт почти прямо и резко меняет угол, а не виляет.
			local step = math.min(rng:NextNumber(0.6, 1.5), long - gone + 0.05)
			local sharp = if rng:NextNumber() < 0.3 then 0.42 else 0.13
			heading = angle + (heading - angle) * 0.55 + rng:NextNumber(-sharp, sharp)
			local to = at + polar(heading, step)
			local stop = blocked(at, to, webs)
			if stop then
				to = at + (to - at) * stop
			end
			if to.Magnitude > radius then
				break
			end
			local left = 1 - gone / long
			if left < 0.3 then
				pause += rng:NextNumber(0.1, 0.55)
			end
			local size = wide * (0.28 + 0.72 * left)
			local when = wait + gone / SPEED + pause
			if size > 0.05 then
				local shift = Vector2.new(0.035, 0.05)
				table.insert(bits, {
					a = at + shift,
					b = to + shift,
					wide = size * 1.2,
					wait = when,
					clear = 0.5,
					dark = true,
				})
			end
			table.insert(bits, {
				a = at,
				b = to,
				wide = size,
				wait = when,
				clear = 0.06 + 0.42 * (1 - left) + rng:NextNumber(0, 0.14),
				dark = false,
			})
			if branch and gone > 0.8 and left > 0.25 and rng:NextNumber() < 0.24 then
				local away = rng:NextNumber(0.45, 0.95) * (if rng:NextNumber() < 0.5 then -1 else 1)
				ray(
					at,
					heading + away,
					(long - gone) * rng:NextNumber(0.3, 0.6),
					size * 0.65,
					when,
					false
				)
			end
			table.insert(path, to)
			at = to
			gone += step
			if stop then
				break
			end
		end
		return path
	end

	local rays: { { Vector2 } } = {}
	for i = 1, count do
		local angle = turn + (i + rng:NextNumber(-0.32, 0.32)) / count * math.pi * 2
		-- Пара лучей длинных, остальные короче: ровная звезда выглядит нарисованной.
		local long = reach
			* (if i % 4 == 1 then rng:NextNumber(0.8, 1.1) else rng:NextNumber(0.35, 0.7))
		rays[i] = ray(center + polar(angle, 0.2), angle, long, 0.07 + 0.06 * force, 0, true)
	end

	-- Точка луча на расстоянии r от удара.
	local function on(path: { Vector2 }, r: number): Vector2?
		for i = 2, #path do
			local near, far = (path[i - 1] - center).Magnitude, (path[i] - center).Magnitude
			if near <= r and far > r then
				return path[i - 1]:Lerp(path[i], (r - near) / (far - near))
			end
		end
		return nil
	end
	-- Кольца: чем дальше от удара, тем больше в них пропусков.
	for ring, spec in { { 0.55, 0.95 }, { 1.15, 0.8 }, { 2.1, 0.5 }, { 3.5, 0.28 } } do
		for i = 1, count do
			if rng:NextNumber() < spec[2] then
				local r = spec[1] * (0.55 + 0.6 * force)
				local a = on(rays[i], r * rng:NextNumber(0.85, 1.15))
				local b = on(rays[i % count + 1], r * rng:NextNumber(0.85, 1.15))
				if a and b then
					local middle = (a + b) / 2
					local out = middle - center
					middle += out * rng:NextNumber(0.02, 0.14)
					for _, pair in { { a, middle }, { middle, b } } do
						table.insert(bits, {
							a = pair[1],
							b = pair[2],
							wide = 0.075 - 0.009 * ring,
							wait = 0.03 + r / SPEED * 1.6,
							clear = 0.14 + 0.1 * ring + rng:NextNumber(0, 0.16),
							dark = false,
						})
					end
				end
			end
		end
	end
	-- Крошка в самой точке удара.
	for _ = 1, math.floor(8 + 10 * force) do
		local r = rng:NextNumber() ^ 1.4 * (0.35 + 0.45 * force)
		local at = center + polar(rng:NextNumber(0, math.pi * 2), r)
		local half = polar(rng:NextNumber(0, math.pi), rng:NextNumber(0.06, 0.2))
		table.insert(bits, {
			a = at - half,
			b = at + half,
			wide = rng:NextNumber(0.04, 0.12),
			wait = 0,
			clear = rng:NextNumber(0, 0.4),
			dark = false,
		})
	end
	return bits
end

-- Оставляет самые заметные полоски: сначала уходят тёмные кромки и тонкие кончики лучей.
local function thin(bits: { Bit }): { Bit }
	if #bits <= SHARE then
		return bits
	end
	local order: { number } = {}
	for i in bits do
		order[i] = i
	end
	local function weight(i: number): number
		return bits[i].wide * (if bits[i].dark then 0.5 else 1)
	end
	table.sort(order, function(a, b)
		local x, y = weight(a), weight(b)
		return if x == y then a < b else x > y
	end)
	local kept: { Bit } = {}
	for i = 1, SHARE do
		kept[i] = bits[order[i]]
	end
	return kept
end

-- piece — кусок мира в папке воды; center — середина стекла, radius — его радиус.
function KrakenCracks.build(
	piece: ({ [string]: any }) -> BasePart,
	center: Vector3,
	radius: number
): Cracks
	local side = radius * 2
	-- Свой экран, отдельно от капель: те меняются каждый кадр, а готовые трещины стоят.
	local canvas = Ui.new("SurfaceGui", {
		Face = Enum.NormalId.Top,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = DOTS,
		LightInfluence = 0.45,
		MaxDistance = 130,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = piece({
			Name = "Cracks",
			Size = Vector3.new(side, 0.05, side),
			Position = center + Vector3.new(0, 0.03, 0),
			Transparency = 1,
		}),
	})
	local free: { Frame } = {}
	local made = 0
	local webs: { Web } = {}

	local function take(): Frame?
		local ready = table.remove(free)
		if ready then
			return ready
		end
		if made >= LIMIT then
			return nil
		end
		made += 1
		return Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BorderSizePixel = 0,
			Visible = false,
			Parent = canvas,
		})
	end
	local function drop(web: Web)
		for _, line in web.lines do
			line.frame.Visible = false
			table.insert(free, line.frame)
		end
		for _, dust in web.dust do
			dust:Destroy()
		end
	end
	local function spot(at: Vector2): UDim2
		return UDim2.fromScale(at.X / side + 0.5, at.Y / side + 0.5)
	end

	return {
		hit = function(at: Vector3, force: number, life: number)
			local where = Vector2.new(at.X - center.X, at.Z - center.Z)
			if where.Magnitude > radius - 3 then
				where = where.Unit * (radius - 3)
			end
			-- От места удара, поэтому рисунок у всех игроков одинаковый.
			local rng = Random.new(math.floor(where.X * 97) * 1009 + math.floor(where.Y * 97))
			local bits = thin(draw(where, force, radius - 0.3, webs, rng))
			local lines: { Line } = {}
			for _, bit in bits do
				local frame = take()
				if not frame then
					break
				end
				local along = bit.b - bit.a
				frame.Position = spot((bit.a + bit.b) / 2)
				-- Чуть длиннее, чтобы на изломе не было просвета.
				frame.Size =
					UDim2.fromScale((along.Magnitude + bit.wide * 0.5) / side, bit.wide / side)
				frame.Rotation = math.deg(math.atan2(along.Y, along.X))
				frame.BackgroundColor3 = if bit.dark then EDGE else LINE
				frame.BackgroundTransparency = bit.clear
				frame.ZIndex = if bit.dark then 1 else 2
				table.insert(
					lines,
					{ frame = frame, wait = bit.wait, clear = bit.clear, shown = false }
				)
			end
			-- Матовое пятно: вокруг удара стекло побелело.
			local dust: { ImageLabel } = {}
			for i, size in { 1.5 + 1.6 * force, 4 + 5 * force } do
				dust[i] = Ui.new("ImageLabel", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = spot(where),
					Size = UDim2.fromScale(size / side, size / side),
					BackgroundTransparency = 1,
					Image = GLOW,
					ImageRectSize = Vector2.new(256, 256),
					ImageColor3 = LINE,
					ImageTransparency = if i == 1 then 0.72 else 0.9,
					ZIndex = 1,
					Parent = canvas,
				})
			end
			table.insert(webs, {
				lines = lines,
				bits = bits,
				dust = dust,
				born = workspace:GetServerTimeNow(),
				life = life,
				ready = false,
			})
		end,
		step = function(now: number)
			for i = #webs, 1, -1 do
				local web = webs[i]
				local age = now - web.born
				if age > web.life then
					drop(web)
					table.remove(webs, i)
					continue
				end
				if not web.ready then
					web.ready = true
					for _, line in web.lines do
						if not line.shown then
							if age >= line.wait then
								line.shown, line.frame.Visible = true, true
							else
								web.ready = false
							end
						end
					end
				end
				local fade = 1 - (web.life - age) / MELT
				if fade > 0 then
					for _, line in web.lines do
						line.frame.BackgroundTransparency = line.clear + (1 - line.clear) * fade
					end
					for n, dust in web.dust do
						local clear = if n == 1 then 0.72 else 0.9
						dust.ImageTransparency = clear + (1 - clear) * fade
					end
				end
			end
		end,
		clear = function()
			for _, web in webs do
				drop(web)
			end
			table.clear(webs)
		end,
	}
end

return KrakenCracks
