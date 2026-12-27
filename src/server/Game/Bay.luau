--!strict
-- Рельеф гавани из Terrain: сплошной песчаный берег с аквариумами, залив, который заворачивает вправо
-- и там кончается, скалы уступами с пещерами и водопадами, зелёные холмы над ними, арка
-- с каменной иглой, а за скалами — снежные горы в дымке с огоньками домиков.
-- Растения и камни по этим же функциям высоты расставляет Game/Nature.
-- Море не бесконечное: вода есть только внутри залива, это бережёт слабые телефоны.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(script.Parent.Kit)
local Config = require(ReplicatedStorage.Shared.Config)

local Bay = {}

local H = Config.Harbor
local CELL = 4
-- Terrain рисует поверхность на 2 студа выше залитой клетки (замерено в Studio).
Bay.TERRAIN_LIFT = 2

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Bay.SAND_COLOR = rgb(210, 180, 142)
Bay.DEEP_COLOR = rgb(44, 72, 80)

-- Свои слоты материалов (2–22 — стандартные): красят только наш рельеф. Четвёртое — свой камень
-- из MaterialService (default.project.json, текстуры — art/harbor/lagoon.py). Цвет породы весь здесь,
-- картинка только светлее и темнее: пока телефон её не загрузил, скала каменная, а не белая.
local M = Enum.Material
local SLOTS: { { any } } = {
	{ "DRY", M.Sand, Bay.SAND_COLOR },
	{ "WET", M.Sand, rgb(152, 124, 92) },
	{ "SHELF", M.Sand, rgb(122, 134, 118) },
	{ "DEEP", M.Ground, Bay.DEEP_COLOR },
	{ "MEADOW", M.Grass, rgb(126, 166, 72) }, -- светлые пятна травы на холмах
	{ "CHALK", M.Rock, rgb(204, 192, 170), "SeaWall" },
	{ "CREAM", M.Rock, rgb(200, 186, 160), "SeaWall" },
	{ "OCHRE", M.Rock, rgb(192, 174, 144), "SeaWall" },
	{ "FLINT", M.Rock, rgb(178, 172, 158), "SeaWall" },
	{ "ALGAE", M.Slate, rgb(80, 87, 68), "SeaWetWall" },
	{ "CAVE", M.Slate, rgb(66, 62, 52), "SeaWetWall" }, -- темноту даёт тень,
	{ "TURF", M.Grass, rgb(104, 150, 62) },
	{ "SNOW", M.Snow, rgb(238, 244, 252) },
	{ "GRANITE", M.Rock, rgb(142, 154, 178) },
	{ "FOREST", M.Grass, rgb(92, 122, 116) },
	{ "ABYSS", M.Rock, rgb(64, 96, 104) }, -- стены «Голубой дыры»
}
local SLOT: { [string]: number } = {}
for i, slot in SLOTS do
	SLOT[slot[1]] = 22 + i
end

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Форма залива ------------------------------------------------------------------------

-- Русло: от пляжа прямо в море до STRAIGHT, потом четверть круга радиуса TURN вправо и дальше вдоль +x.
local STRAIGHT, TURN = 170, 190
local WIDE, NARROW = 145, 95 -- полуширина у пляжа и в русле
local END_X = 460 -- тут вода кончается, с пирса не видно

local LAND = H.PlayArea

-- Сколько студов до края залива или поляны: меньше 0 — внутри, больше 0 — скала.
local function edge(x: number, z: number): number
	local channel: number
	if z < STRAIGHT then
		channel = math.abs(x) - (WIDE + (NARROW - WIDE) * smooth(0, STRAIGHT, z))
	elseif x < TURN then
		local r = math.sqrt((x - TURN) ^ 2 + (z - STRAIGHT) ^ 2)
		channel = math.abs(r - TURN) - NARROW
	else
		channel = math.max(math.abs(z - STRAIGHT - TURN) - NARROW, x - END_X)
	end
	if z < 0 then
		return math.max(math.abs(x) - LAND.maxX - 3, LAND.minZ - 3 - z)
	end
	return channel
end

-- Точка на воде: s — путь вдоль русла от пляжа, side — в сторону от середины (плюс — вправо).
function Bay.point(s: number, side: number): Vector3
	if s < STRAIGHT then
		return Vector3.new(side, 0, s)
	end
	local a = (s - STRAIGHT) / TURN
	if a < math.pi / 2 then
		local r = TURN - side
		return Vector3.new(TURN - math.cos(a) * r, 0, STRAIGHT + math.sin(a) * r)
	end
	return Vector3.new(TURN + s - STRAIGHT - TURN * math.pi / 2, 0, STRAIGHT + TURN - side)
end

-- Профиль берега от суши в море: { z, высота }. Сначала отмель, видная сквозь воду, потом свал.
local SHORE = {
	{ -12, H.LandHeight },
	{ H.ShoreZ, H.WaterLevel },
	{ 34, -5 },
	{ 74, -16 },
	{ 128, -30 },
}

-- Высота берега в точке: профиль плюс неровности, которые растут с глубиной.
function Bay.shore(x: number, z: number): number
	if z <= SHORE[1][1] then
		return SHORE[1][2]
	end
	local height = SHORE[#SHORE][2]
	for i = 1, #SHORE - 1 do
		local from, to = SHORE[i], SHORE[i + 1]
		if z <= to[1] then
			height = from[2] + (to[2] - from[2]) * (z - from[1]) / (to[1] - from[1])
			break
		end
	end
	local rough = math.clamp((H.WaterLevel - height) / 6, 0, 1) * 2.2
	return height + math.noise(x / 31, z / 23, 4.7) * rough
end

-- Скалы ----------------------------------------------------------------------------------

local CLIFF_DEPTH = 58 -- толщина скал: спину никто не видит

-- Водопады: край обрыва, сторона к воде и высота кромки. Стена за струёй ровная, наверху русло.
export type Fall = { x: number, z: number, outX: number, outZ: number, top: number }
local function fall(x: number, z: number, top: number): Fall
	local gx = edge(x + 0.5, z) - edge(x - 0.5, z)
	local gz = edge(x, z + 0.5) - edge(x, z - 0.5)
	local long = math.sqrt(gx * gx + gz * gz)
	return { x = x, z = z, outX = -gx / long, outZ = -gz / long, top = top }
end
Bay.FALLS = {
	fall(-(WIDE + (NARROW - WIDE) * smooth(0, STRAIGHT, 128)), 128, 52), -- справа от пирса
	-- Вдали, прямо за пирсом: внешний берег поворота.
	fall(0, STRAIGHT + math.sqrt((TURN + NARROW) ^ 2 - TURN ^ 2), 66),
}

-- Пещеры: { x, y, z, полуоси }. Внутри тёмный камень.
local CAVES = {
	{ -131, 9, 62, 17, 11, 13 },
	{ 130, 5, 52, 16, 10, 10 },
	{ -103, 34, 158, 12, 8, 9 },
	{ -10, 7, 372, 20, 12, 18 },
}

-- Засыпка: порода за лепными скалами (Game/Crags) и в щелях между ними. Скалы — тонкие скорлупки,
-- и в пустоту за ними проваливался игрок. Каждая функция отвечает, до какой высоты сыпать в точке
-- (x, z); nil — не сыпать.
export type Fill = (x: number, z: number) -> number?
local fills: { Fill } = {}

-- Полка под гнездо чаек: ровный камень до верха, над ним вырез в стене.
Bay.NEST = { minX = -140, maxX = -132, minZ = 44, maxZ = 56, top = 20, low = 12, clear = 36 }

-- Слои породы: { толщина, цвет, насколько слой утоплен в стену }. Мягкие утоплены, твёрдые торчат.
local LAYERS = {
	{ 10, SLOT.CHALK, -0.8 },
	{ 3, SLOT.CREAM, 1.2 },
	{ 13, SLOT.CHALK, -0.4 },
	{ 5, SLOT.OCHRE, 1.6 },
	{ 7, SLOT.CREAM, 0.4 },
	{ 15, SLOT.CHALK, -0.9 },
	{ 3, SLOT.FLINT, 1.8 },
	{ 9, SLOT.CREAM, 0 },
	{ 6, SLOT.CHALK, -0.7 },
	{ 4, SLOT.OCHRE, 1.2 },
}
local LAYER_SLOT: { number }, LAYER_PUSH: { number } = {}, {}
for _, layer in LAYERS do
	for _ = 1, layer[1] do
		table.insert(LAYER_SLOT, layer[2])
		table.insert(LAYER_PUSH, layer[3])
	end
end
local LAYERS_TALL = #LAYER_SLOT

-- Скала в точке x, z. into — сколько студов вглубь от подножия стены (меньше 0 — перед ней).
-- Стена идёт уступами: до высоты low, потом отступ back1 до mid, потом ещё back2 до top.
export type Hill = {
	into: number,
	back1: number,
	back2: number,
	low: number,
	mid: number,
	top: number,
	calm: number, -- 1 — русло водопада
	sea: number, -- 0 — на поляне, 1 — у воды
}

local function hill(x: number, z: number, d: number): Hill
	local sea = smooth(-12, 16, z)
	local calm, bed = 0, 0
	for _, f in Bay.FALLS do
		local dx, dz = x - f.x, z - f.z
		local inward = -(dx * f.outX + dz * f.outZ)
		if inward > -20 and inward < 80 then
			local near = 1 - smooth(7, 17, math.abs(dz * f.outX - dx * f.outZ))
			if near > calm then
				calm, bed = near, f.top - 0.5
			end
		end
	end
	-- Контрфорсы и бухты. На поляне скала только отступает: рядом стоят аквариумы.
	local ribs = math.noise(x / 15, z / 15, 9.1) * 6
		+ math.noise(x / 43, z / 43, 2.2) * 15
		- math.abs(math.noise(x / 23, z / 23, 5.3)) * 18
		+ 5
	local shy = math.min(ribs - 5, -1)
	local into = d + (shy + (ribs - shy) * sea) * (1 - calm)
	local back1 = math.max(0, 6 + math.noise(x / 29, z / 29, 6.4) * 15) * (1 - calm)
	local back2 = math.max(0, 5 + math.noise(x / 25, z / 25, 8.8) * 15) * (1 - calm)
	local far = into - back1 - back2
	local top = 36
		+ 30 * smooth(-110, 50, z)
		+ math.noise(x / 66, z / 66, 7.7) * 30
		+ math.noise(x / 27, z / 27, 3.9) * 8
	local low = 0.36 * top + 4 + math.noise(x / 38, z / 38, 1.6) * 11
	local mid = low + 0.33 * top + math.noise(x / 33, z / 33, 4.6) * 8
	-- Верх — округлый холм: у края спуск, дальше подъём.
	top += 18 * smooth(8, 52, far) - 7 * (1 - smooth(-2, 16, far))
	top = math.min(top + (bed - top) * calm, 100)
	return {
		into = into,
		back1 = back1,
		back2 = back2,
		low = math.min(low, top - 5),
		mid = math.min(mid, top - 4),
		top = top,
		calm = calm,
		sea = sea,
	}
end

-- Берег — один сплошной песок (владелец, 27.12.2026). К скалам он плавно поднимается, как намело
-- ветром, и угла между землёй и стеной нет. У аквариумов ровно: дюна не засыпает их основания.
local APRON = 2.8
local function apron(x: number, z: number, into: number): number
	local A = H.Aquarium
	local keep = 1 - smooth(-14, -4, z) -- у воды склон свой
	if keep <= 0 then
		return 0
	end
	for _, deg in A.AnglesDeg do
		local a = math.rad(deg)
		local dx, dz = math.cos(a), -math.sin(a)
		-- Насколько точка вне бака: вдоль луча от середины гавани и вбок от него.
		local along = math.abs(x * dx + z * dz - A.ArcRadius) - A.Size.Z / 2
		local across = math.abs(x * dz - z * dx) - A.Size.X / 2
		local out = math.sqrt(math.max(along, 0) ^ 2 + math.max(across, 0) ^ 2)
		keep = math.min(keep, smooth(3, 11, out))
	end
	return APRON * smooth(-15, -1, into) * keep
end

-- Скала в точке или nil, если до неё далеко. Второе значение — высота земли с осыпью у стены.
function Bay.hill(x: number, z: number): (Hill?, number)
	local ground, d = Bay.shore(x, z), edge(x, z)
	if d < -34 or d > CLIFF_DEPTH + 12 then
		return nil, ground
	end
	local h = hill(x, z, d)
	if z > 4 then
		ground += (1.6 - ground) * smooth(-13, 0, h.into)
	else
		ground += apron(x, z, h.into)
	end
	return h, ground
end

-- Цвет камня: слои наклонены и изогнуты, местами потёки.
local function rockSlots(x: number, z: number): (y: number) -> (number, number)
	local warp = math.noise(x / 70, z / 70, 3.3) * 34 + math.noise(x / 19, z / 19, 6.6) * 7
	local stain = math.noise(x / 8, z / 8, 12.5)
	-- У самого пляжа стена чистая: зелёная полоса резала бы песок.
	local algae = if z > 34 then 5 - warp * 0.12 else -100
	return function(y: number): (number, number)
		local i = math.floor(y + warp) % LAYERS_TALL + 1
		local slot = LAYER_SLOT[i]
		if y < algae then
			slot = SLOT.ALGAE
		elseif stain > 0.28 and slot == SLOT.CHALK then
			slot = SLOT.CREAM
		elseif stain < -0.3 and slot == SLOT.CREAM then
			slot = SLOT.OCHRE
		end
		return slot, LAYER_PUSH[i]
	end
end

-- Сколько клетки высотой от bottom закрыто породой до высоты height.
local function filled(height: number, bottom: number): number
	return math.clamp((height - Bay.TERRAIN_LIFT - bottom) / CELL, 0, 1)
end

-- Арка: гребень от правой скалы в воду с проёмом; рядом отдельно стоит игла. Рельеф здесь — тонкая
-- сердцевина, снаружи её одевает лепная скала (Game/Crags).
local ARCH_FROM, ARCH_DIR, ARCH_LONG = Vector2.new(118, 128), Vector2.new(-0.96, 0.28).Unit, 62
Bay.ARCH = { from = ARCH_FROM, dir = ARCH_DIR }
local NEEDLE = Vector2.new(34, 158)
Bay.NEEDLE = NEEDLE

local function archSolid(x: number, y: number, z: number): number
	local best = 0
	local rel = Vector2.new(x, z) - ARCH_FROM
	local along = rel:Dot(ARCH_DIR)
	local across = math.abs(rel.X * ARCH_DIR.Y - rel.Y * ARCH_DIR.X)
	if along > -14 and along < ARCH_LONG and across < 16 then
		local top = 53 - along * 0.18 + math.noise(x / 17, z / 17, 1.1) * 7
		local half = 5.5 - y * 0.03 + math.noise(x / 9, y / 9, z / 9)
		-- Проём: высокий полукруг ближе к концу гребня.
		local u, v = (along - 39) / 17.5, y / 37
		local hole = if y > -40 then math.sqrt(u * u + math.max(0, v) ^ 2) - 1 else 1
		local solid =
			math.min((half - across) / 3, (top - y) / 3, (ARCH_LONG - along) / 3, hole * 5)
		best = math.clamp(solid, 0, 1)
	end
	local away = (Vector2.new(x, z) - NEEDLE).Magnitude
	if away < 16 and y < 50 then
		-- Тонкая сердцевина: снаружи её одевает лепная скала (Game/Crags).
		local r = 6.5 * (1 - math.max(0, y) / 60) ^ 0.7
			+ 0.6
			+ math.noise(x / 7, y / 9, z / 7) * 1.2
		best = math.max(best, math.clamp((r - away) / 3, 0, 1))
	end
	return best
end

-- Горы ------------------------------------------------------------------------------------

-- Вершины: { x, z, высота, радиус подножия }.
local PEAKS = {
	{ -470, -520, 300, 250 },
	{ -285, -560, 390, 270 },
	{ -120, -530, 285, 200 },
	{ 40, -585, 440, 300 },
	{ 205, -540, 320, 220 },
	{ 370, -565, 400, 280 },
	{ 540, -520, 290, 240 },
}
local RANGE = { minX = -640, maxX = 640, minZ = -660, maxZ = -328 }

local function mountain(x: number, z: number): number
	local best = 0
	-- Складки: рёбра и лощины от вершин вниз.
	local wx = x + math.noise(x / 70, z / 70, 5.5) * 46
	local wz = z + math.noise(x / 70, z / 70, 8.5) * 46
	for _, peak in PEAKS do
		local r = math.sqrt((wx - peak[1]) ^ 2 + (wz - peak[2]) ^ 2) / peak[4]
		if r < 1 then
			best = math.max(best, peak[3] * (1 - r) ^ 1.25)
		end
	end
	local ridge = 1 - math.abs(math.noise(x / 44, z / 44, 1.9)) * 2
	return best * (0.86 + 0.2 * ridge) + math.noise(x / 19, z / 19, 6.1) * 9 + 14
end

-- Запись вокселей -----------------------------------------------------------------------

-- Столбик заполняет solids и slots снизу вверх с высоты low и говорит, есть ли над ним вода.
type Column = (
	x: number,
	z: number,
	low: number,
	count: number,
	solids: { number },
	slots: { number }
) -> boolean

-- Пишет рельеф полосами по 32 клетки: одна большая таблица заняла бы слишком много памяти.
local function write(low: Vector3, high: Vector3, column: Column)
	local terrain = workspace.Terrain
	local size = (high - low) / CELL
	local tall = size.Y
	local solid, slot = table.create(tall, 0), table.create(tall, 0)
	for x0 = 0, size.X - 1, 32 do
		local wide = math.min(32, size.X - x0)
		local materials, solids, liquids = {}, {}, {}
		for xi = 1, wide do
			local x = low.X + (x0 + xi - 0.5) * CELL
			local materialX, solidX, liquidX = {}, {}, {}
			for yi = 1, tall do
				materialX[yi] = table.create(size.Z, 0)
				solidX[yi] = table.create(size.Z, 0)
				liquidX[yi] = table.create(size.Z, 0)
			end
			for zi = 1, size.Z do
				for yi = 1, tall do
					solid[yi] = 0
				end
				local wet = column(x, low.Z + (zi - 0.5) * CELL, low.Y, tall, solid, slot)
				for yi = 1, tall do
					local fill = solid[yi]
					if fill > 0 then
						materialX[yi][zi] = slot[yi]
						solidX[yi][zi] = fill
					end
					if wet and fill < 1 and low.Y + (yi - 1) * CELL < H.WaterLevel then
						liquidX[yi][zi] = 1
					end
				end
			end
			materials[xi], solids[xi], liquids[xi] = materialX, solidX, liquidX
		end
		local from = Vector3.new(low.X + x0 * CELL, low.Y, low.Z)
		terrain:WriteVoxelChannels(
			Region3.new(from, Vector3.new(from.X + wide * CELL, high.Y, high.Z)),
			CELL,
			{ SolidMaterialIndex = materials, SolidOccupancy = solids, LiquidOccupancy = liquids }
		)
	end
end

-- Цвет земли перед скалами.
local function groundSlot(x: number, z: number, height: number): number
	if z < -20 or height > 0.9 then
		return SLOT.DRY
	elseif height > -1.2 then
		return SLOT.WET
	end
	local patch = math.noise(x / 47, z / 29, 1.3) * 5
	if height + patch < -17 then
		return SLOT.DEEP
	elseif height + patch < -8 then
		return SLOT.SHELF
	end
	return SLOT.DRY
end

-- «Голубая дыра»: сколько студов до её кромки, меньше 0 — внутри. Край неровный.
function Bay.hole(x: number, z: number): number
	local B = H.BlueHole
	local away = math.sqrt((x - B.X) ^ 2 + (z - B.Z) ^ 2)
	return away - B.Radius - math.noise(x / 9, z / 9, 7.7) * 4
end

-- Ниже общего дна (y = −36) рельефа нет: под дырой свой участок — стены колодца и пол.
local function holeColumn(
	x: number,
	z: number,
	low: number,
	count: number,
	solids: { number },
	slots: { number }
): boolean
	local rim = Bay.hole(x, z)
	for yi = 1, count do
		local y = low + (yi - 0.5) * CELL
		-- Под горлом дыра расширяется в грот: там стоят стены первого биома.
		local wide = 9 * smooth(-36, -46, y)
		local wall = math.clamp((rim - wide) / CELL + 0.5, 0, 1)
		solids[yi] = if y < H.BlueHole.Floor then 1 else wall
		slots[yi] = SLOT.ABYSS
	end
	return true
end

local function bayColumn(
	x: number,
	z: number,
	low: number,
	count: number,
	solids: { number },
	slots: { number }
): boolean
	local d = edge(x, z)
	if d > CLIFF_DEPTH + 12 then
		return false
	end
	local ground = Bay.shore(x, z)
	local K = H.Kraken
	local pit = (x - K.X) ^ 2 + (z - K.Z) ^ 2 < (K.Radius + 5) ^ 2
	if pit then
		ground = -34 -- колодец под стеклом Кракена (Game/KrakenGate)
	end
	local slot = if pit then SLOT.DEEP else groundSlot(x, z, ground)
	local rim = Bay.hole(x, z)
	if rim < 0 then
		ground = -200
	elseif rim < 7 then
		slot = SLOT.ABYSS -- кромка дыры — голый камень
	end
	local h = if d > -34 then hill(x, z, d) else nil
	if h and z > 4 then
		ground += (1.6 - ground) * smooth(-13, 0, h.into)
	elseif h then
		ground += apron(x, z, h.into)
	end
	for yi = 1, count do
		local fill = filled(ground, low + (yi - 1) * CELL)
		if fill <= 0 then
			break
		end
		solids[yi], slots[yi] = fill, slot
	end
	-- Перед самыми выступающими слоями скалы (подножие 8 + уступ 3) стены ещё нет.
	if h and h.into > -14 then
		local caves: { { number } } = {}
		for _, cave in CAVES do
			if math.abs(x - cave[1]) < cave[4] * 1.4 and math.abs(z - cave[3]) < cave[6] * 1.4 then
				table.insert(caves, cave)
			end
		end
		local rock = rockSlots(x, z)
		local rough = 1 - h.calm
		local lip = if h.back1 > 2 then 3 else 0
		-- Трава свисает с кромок языками, а на холме лежит сплошь.
		local drip = 3 + 13 * math.max(0, math.noise(x / 6.5, z / 6.5, 13.7))
		local far = h.back1 + h.back2
		local cover, turf = drip + 2, SLOT.TURF
		if h.into - far > 6 then
			cover = 18
			turf = if math.noise(x / 21, z / 21, 14.2) > 0.14 then SLOT.MEADOW else SLOT.TURF
		end
		for yi = 1, count do
			local bottom = low + (yi - 1) * CELL
			local y = bottom + CELL / 2
			local roof = filled(h.top, bottom)
			if roof <= 0 then
				break
			end
			local color, push = rock(y)
			local flare = 8 * h.sea * math.max(0, 1 - (y + 2) / 16) ^ 2 * rough
			local deep = (h.into + flare - push * rough) / CELL + 0.5
			local under, below = filled(h.low, bottom), filled(h.mid, bottom)
			-- Ниже уступа стена нависает, выше — отступает.
			local fill = 0
			if under > 0 then
				local over = if y < h.low then lip * math.max(0, 1 - (h.low - y) / 9) else 0
				fill = under * math.clamp(deep + over / CELL, 0, 1)
			end
			if under < 1 then
				fill += (1 - under) * (below * math.clamp(deep - h.back1 / CELL, 0, 1) + (1 - below) * math.clamp(
					deep - far / CELL,
					0,
					1
				))
			end
			fill = math.min(fill, roof)
			if y > 9 and (y > h.top - cover or (y < h.mid and y > h.mid - drip * 0.8)) then
				color = turf
			elseif y > 6 and y < h.low and y > h.low - drip then
				-- Нижний уступ: за аквариумами на нём песок с пляжа, у воды — трава. Зелень начинается выше.
				color = if z > 26 then turf else SLOT.DRY
			end
			for _, cave in caves do
				local q = math.sqrt(
					((x - cave[1]) / cave[4]) ^ 2
						+ ((y - cave[2]) / cave[5]) ^ 2
						+ ((z - cave[3]) / cave[6]) ^ 2
				)
				local small = math.min(cave[4], cave[5], cave[6])
				fill = math.min(fill, math.clamp((q - 1) * small / CELL + 0.5, 0, 1))
				if q < 1.2 then
					color = SLOT.CAVE
				end
			end
			-- Совсем тонкие клетки висели бы в воздухе крошками.
			if fill > 0.12 and fill > solids[yi] then
				solids[yi], slots[yi] = fill, color
			end
		end
	end
	return z > -12 and ground < H.LandHeight - 0.2
end

-- Засыпка и полка гнезда поверх залива.
local function shoreColumn(
	x: number,
	z: number,
	low: number,
	count: number,
	solids: { number },
	slots: { number }
): boolean
	local wet = bayColumn(x, z, low, count, solids, slots)
	local pile = -math.huge
	for _, fill in fills do
		pile = math.max(pile, fill(x, z) or pile)
	end
	if pile > low then
		local rock = rockSlots(x, z)
		for yi = 1, count do
			local bottom = low + (yi - 1) * CELL
			local fill = filled(pile, bottom)
			if fill <= 0 then
				break
			end
			if fill > solids[yi] then
				local y = bottom + CELL / 2
				solids[yi] = fill
				slots[yi] = if y > 9 and y > pile - 5 then SLOT.TURF else (rock(y))
			end
		end
	end
	local N = Bay.NEST
	if x > N.minX and x < N.maxX and z > N.minZ and z < N.maxZ then
		for yi = 1, count do
			local bottom = low + (yi - 1) * CELL
			if bottom >= N.top and bottom < N.clear then
				solids[yi] = 0
			elseif bottom >= N.low and bottom < N.top then
				solids[yi] = 1
				slots[yi] = SLOT.TURF
			end
		end
	end
	return wet
end

-- Арка и игла поверх залива.
local function archColumn(
	x: number,
	z: number,
	low: number,
	count: number,
	solids: { number },
	slots: { number }
): boolean
	local wet = shoreColumn(x, z, low, count, solids, slots)
	local rock = rockSlots(x, z)
	for yi = 1, count do
		local y = low + (yi - 0.5) * CELL
		local fill = archSolid(x, y, z)
		if fill > solids[yi] then
			solids[yi] = fill
			slots[yi] = if y > 50 then SLOT.TURF else (rock(y))
		end
	end
	return wet
end

local function rangeColumn(
	x: number,
	z: number,
	low: number,
	count: number,
	solids: { number },
	slots: { number }
): boolean
	local height = mountain(x, z)
	-- Крутизна: на отвесах снег не держится.
	local steep = math.abs(mountain(x + CELL, z) - height)
		+ math.abs(mountain(x, z + CELL) - height)
	local snow = 178 + math.noise(x / 33, z / 33, 4.4) * 46 + steep * 5
	local stone = if steep > 13 then -1 else 104 + math.noise(x / 21, z / 21, 7.2) * 30
	for yi = 1, count do
		local fill = filled(height, low + (yi - 1) * CELL)
		if fill <= 0 then
			break
		end
		local y = low + (yi - 0.5) * CELL
		solids[yi] = fill
		slots[yi] = if y > snow then SLOT.SNOW elseif y > stone then SLOT.GRANITE else SLOT.FOREST
	end
	return false
end

-- Домики в горах ---------------------------------------------------------------------------

local function cabin(folder: Instance, at: CFrame, scale: number, glow: Color3)
	local function piece(
		class: string,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		material: any
	): BasePart
		local p = Instance.new(class :: any) :: BasePart
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Size = size * scale
		p.CFrame = at * CFrame.new(cf.Position * scale) * cf.Rotation
		p.Color = color
		p.Material = material
		p.Parent = folder
		return p
	end
	piece("Part", Vector3.new(9, 7, 7), CFrame.new(0, 2, 0), rgb(96, 66, 46), M.WoodPlanks)
	for _, side in { -1, 1 } do
		piece(
			"WedgePart",
			Vector3.new(10.4, 4.4, 4.4),
			CFrame.new(0, 7.6, side * 2.2) * CFrame.Angles(0, if side > 0 then math.pi else 0, 0),
			rgb(232, 238, 246),
			M.Snow
		)
	end
	-- Окна светятся: их видно с пляжа сквозь дымку.
	for _, x in { -2.3, 2.3 } do
		local pane = piece("Part", Vector3.new(2.6, 3, 0.4), CFrame.new(x, 2.4, 3.6), glow, M.Neon)
		Kit.nightBulb(pane, rgb(74, 92, 112))
	end
end

local function buildCabins(folder: Instance)
	local cabins = Instance.new("Folder")
	cabins.Name = "MountainCabins"
	local rng = Random.new(41)
	local placed = 0
	for _ = 1, 900 do
		if placed >= 34 then
			break
		end
		local x, z = rng:NextNumber(-430, 430), rng:NextNumber(-520, -350)
		local y = mountain(x, z)
		-- Только передние склоны выше кромки скал: ниже их не видно с поляны.
		if y > 104 and y < 205 and mountain(x, z - 8) > y then
			placed += 1
			local warm = Color3.fromRGB(255, 196 + rng:NextInteger(0, 24), 96)
			local turn = CFrame.Angles(0, -math.atan2(x, -z) * 0.7 + rng:NextNumber(-0.3, 0.3), 0)
			cabin(cabins, CFrame.new(x, y - 1, z) * turn, rng:NextNumber(1.05, 1.5), warm)
		end
	end
	cabins.Parent = folder
end

-- Дымка между хребтами: прозрачные полотна с градиентом, внизу плотнее. Горы прорастают
-- сквозь них, и дальний хребет бледнее ближнего. Atmosphere на слабых настройках графики
-- почти не видна, поэтому рисуем дымку сами.
local function buildMist(folder: Instance)
	-- { z, низ, верх, прозрачность внизу }
	for _, card in
		{
			{ -322, 30, 190, 0.3 },
			{ -392, 40, 290, 0.32 },
			{ -462, 50, 390, 0.36 },
			{ -532, 60, 440, 0.4 },
		}
	do
		local part = Instance.new("Part")
		part.Name = "MountainMist"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1
		part.Size = Vector3.new(2000, card[3] - card[2], 1)
		part.Position = Vector3.new(0, (card[2] + card[3]) / 2, card[1])
		part.Parent = folder
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Back -- к берегу
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(400, 100)
		gui.LightInfluence = 0
		gui.MaxDistance = 5000
		gui.Parent = part
		local fog = Instance.new("Frame")
		fog.Size = UDim2.fromScale(1, 1)
		fog.BorderSizePixel = 0
		fog.BackgroundColor3 = rgb(176, 206, 232)
		fog.Parent = gui
		local fade = Instance.new("UIGradient")
		fade.Rotation = 90
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.45, (1 + card[4]) / 2),
			NumberSequenceKeypoint.new(1, card[4]),
		})
		fade.Parent = fog
	end
end

function Bay.build(folder: Instance, banks: { Fill })
	fills = banks
	local terrain = workspace.Terrain
	for i, slot in SLOTS do
		terrain:SetMaterialSlot(22 + i, slot[2], slot[4] or "", slot[3])
	end
	local B = H.Bay
	write(Vector3.new(B.minX, -36, -260), Vector3.new(180, 108, 260), shoreColumn)
	write(Vector3.new(180, -36, -260), Vector3.new(280, 108, 260), bayColumn)
	write(Vector3.new(B.minX, -36, 260), Vector3.new(B.maxX, 108, 532), bayColumn)
	write(Vector3.new(280, -36, 176), Vector3.new(B.maxX, 108, 260), bayColumn)
	write(Vector3.new(-40, -92, 32), Vector3.new(40, -36, 116), holeColumn)
	-- Арка и игла: отдельный участок поверх, с проёмами.
	write(Vector3.new(8, -36, 100), Vector3.new(148, 108, 184), archColumn)
	-- Луг между скалами и горами и сами горы.
	terrain:FillBlock(CFrame.new(0, 6, -300), Vector3.new(1280, 16, 80), Enum.Material.Grass)
	write(
		Vector3.new(RANGE.minX, 0, RANGE.minZ),
		Vector3.new(RANGE.maxX, 480, RANGE.maxZ),
		rangeColumn
	)
	buildCabins(folder)
	buildMist(folder)
end

return Bay
