--!strict
-- Рельеф гавани из Terrain одной картой высот: пляж и поляна с аквариумами, залив, который
-- заворачивает вправо и там кончается, белые меловые скалы вокруг, арка с каменной иглой,
-- а за скалами — снежные горы в дымке с огоньками домиков.
-- Море не бесконечное: вода есть только внутри залива, это бережёт слабые телефоны.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Bay = {}

local H = Config.Harbor
local CELL = 4
-- Terrain рисует поверхность на 2 студа выше залитой клетки (замерено в Studio).
Bay.TERRAIN_LIFT = 2

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Bay.SAND_COLOR = rgb(196, 174, 132)
Bay.DEEP_COLOR = rgb(44, 72, 80)

-- Свои слоты материалов (2–22 — стандартные): красят только наш рельеф.
local M = Enum.Material
local SLOTS: { { any } } = {
	{ "DRY", M.Sand, Bay.SAND_COLOR },
	{ "WET", M.Sand, rgb(150, 126, 90) },
	{ "SHELF", M.Sand, rgb(122, 134, 118) },
	{ "DEEP", M.Ground, Bay.DEEP_COLOR },
	{ "LAWN", M.Grass, rgb(104, 142, 68) },
	{ "CHALK", M.Limestone, rgb(236, 230, 214) },
	{ "CREAM", M.Sandstone, rgb(222, 208, 180) },
	{ "FLINT", M.Limestone, rgb(188, 178, 160) },
	{ "ALGAE", M.Limestone, rgb(98, 104, 80) },
	{ "TURF", M.Grass, rgb(96, 136, 62) },
	{ "SNOW", M.Snow, rgb(238, 244, 252) },
	{ "GRANITE", M.Rock, rgb(142, 154, 178) },
	{ "FOREST", M.Grass, rgb(92, 122, 116) },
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
local WIDE, NARROW = 200, 95 -- полуширина у пляжа и в русле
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

-- Высота скалы в точке за краем и сколько от стены до точки: отвес с рёбрами, наверху трава.
local function cliff(x: number, z: number, d: number, ground: number): (number, number)
	local ribs = math.noise(x / 13, z / 13, 9.1) * 5 + math.noise(x / 37, z / 37, 2.2) * 9
	local into = d + ribs
	-- У подножия — осыпь из гальки.
	local toe = ground + (1.6 - ground) * smooth(-13, 0, into) * (if z > 4 then 1 else 0)
	if into <= 0 then
		return math.max(ground, toe), into
	end
	local sea = smooth(-110, 50, z)
	local top = 34 + 36 * sea + math.noise(x / 61, z / 61, 7.7) * 22
	-- Уступ на середине высоты, чтобы стена не была гладкой.
	local face = 0.55 * smooth(0, 5, into) + 0.45 * smooth(9, 15, into)
	return toe + (top - toe) * face + smooth(15, CLIFF_DEPTH, into) * 8, into
end

-- Полосы мела: светлые слои с тонкими прослойками кремня; у воды водоросли, наверху дёрн.
local function cliffSlot(x: number, y: number, z: number, turf: boolean): number
	if turf then
		return SLOT.TURF
	end
	local wave = y + math.noise(x / 45, z / 45, 3.3) * 6
	if wave < 4 and z > 0 then
		return SLOT.ALGAE
	end
	local band = wave % 21
	if band < 4 then
		return SLOT.FLINT
	elseif band < 11 then
		return SLOT.CREAM
	end
	return SLOT.CHALK
end

-- Арка: гребень от правой скалы в воду с проёмом; рядом отдельно стоит игла.
local ARCH_FROM, ARCH_DIR, ARCH_LONG = Vector2.new(118, 128), Vector2.new(-0.96, 0.28).Unit, 66
local NEEDLE = Vector2.new(34, 158)

local function archSolid(x: number, y: number, z: number): number
	local best = 0
	local rel = Vector2.new(x, z) - ARCH_FROM
	local along = rel:Dot(ARCH_DIR)
	local across = math.abs(rel.X * ARCH_DIR.Y - rel.Y * ARCH_DIR.X)
	if along > -14 and along < ARCH_LONG and across < 16 then
		local top = 58 - along * 0.16 + math.noise(x / 17, z / 17, 1.1) * 7
		local half = 8.5 - y * 0.03 + math.noise(x / 9, y / 9, z / 9) * 3
		-- Проём: высокий полукруг ближе к концу гребня.
		local u, v = (along - 39) / 14, y / 33
		local hole = if y > -40 then math.sqrt(u * u + math.max(0, v) ^ 2) - 1 else 1
		local solid =
			math.min((half - across) / 3, (top - y) / 3, (ARCH_LONG - along) / 3, hole * 5)
		best = math.clamp(solid, 0, 1)
	end
	local away = (Vector2.new(x, z) - NEEDLE).Magnitude
	if away < 16 and y < 62 then
		local r = 10.5 * (1 - math.max(0, y) / 60) ^ 0.7
			+ 0.6
			+ math.noise(x / 7, y / 9, z / 7) * 2.4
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

type Column = (x: number, z: number) -> (number, (y: number) -> number, boolean)
type Extra = ((x: number, y: number, z: number) -> number)?

-- Пишет карту высот полосами по 32 клетки: одна большая таблица заняла бы слишком много памяти.
local function write(low: Vector3, high: Vector3, column: Column, extra: Extra)
	local terrain = workspace.Terrain
	local size = (high - low) / CELL
	for x0 = 0, size.X - 1, 32 do
		local wide = math.min(32, size.X - x0)
		local materials, solids, liquids = {}, {}, {}
		for xi = 1, wide do
			local x = low.X + (x0 + xi - 0.5) * CELL
			local materialX, solidX, liquidX = {}, {}, {}
			for yi = 1, size.Y do
				materialX[yi] = table.create(size.Z, 0)
				solidX[yi] = table.create(size.Z, 0)
				liquidX[yi] = table.create(size.Z, 0)
			end
			for zi = 1, size.Z do
				local z = low.Z + (zi - 0.5) * CELL
				local height, slotAt, wet = column(x, z)
				for yi = 1, size.Y do
					local bottom = low.Y + (yi - 1) * CELL
					local y = bottom + CELL / 2
					local solid = math.clamp((height - Bay.TERRAIN_LIFT - bottom) / CELL, 0, 1)
					local slot = 0
					if solid > 0 then
						slot = slotAt(y)
					end
					if extra then
						local more = extra(x, y, z)
						if more > solid then
							solid = more
							slot = cliffSlot(x, y, z, y > 53)
						end
					end
					if solid > 0 then
						materialX[yi][zi] = slot
						solidX[yi][zi] = solid
					elseif bottom >= math.max(height, H.WaterLevel) and not extra then
						break
					end
					if wet and solid < 1 and bottom < H.WaterLevel then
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

local function bayColumn(x: number, z: number): (number, (number) -> number, boolean)
	local K = H.Kraken
	if (x - K.X) ^ 2 + (z - K.Z) ^ 2 < (K.Radius + 5) ^ 2 then
		-- Колодец под стеклом Кракена (Game/KrakenGate).
		return -34, function()
			return SLOT.DEEP
		end, false
	end
	local ground = Bay.shore(x, z)
	local d = edge(x, z)
	if d > CLIFF_DEPTH + 12 then
		return -100, function()
			return 0
		end, false
	end
	local height, into = ground, -1
	if d > -30 then
		height, into = cliff(x, z, d, ground)
	end
	local patch = math.noise(x / 47, z / 29, 1.3) * 5
	local grassy = z < -42 + math.noise(x / 25, z / 25, 2.4) * 9
	local rocky = height > ground + 1.5
	return height,
		function(y: number): number
			if rocky then
				return cliffSlot(x, y, z, into > 14 and y > height - 9)
			elseif grassy then
				return SLOT.LAWN
			elseif height + patch < -17 then
				return SLOT.DEEP
			elseif height + patch < -8 then
				return SLOT.SHELF
			elseif height < 0.9 and height > -1.2 then
				return SLOT.WET
			end
			return SLOT.DRY
		end,
		z > -12 and height < H.LandHeight - 0.2
end

local function rangeColumn(x: number, z: number): (number, (number) -> number, boolean)
	local height = mountain(x, z)
	-- Крутизна: на отвесах снег не держится.
	local steep = math.abs(mountain(x + CELL, z) - height)
		+ math.abs(mountain(x, z + CELL) - height)
	local line = 178 + math.noise(x / 33, z / 33, 4.4) * 46
	return height,
		function(y: number): number
			if y > line + steep * 5 then
				return SLOT.SNOW
			elseif y > 104 + math.noise(x / 21, z / 21, 7.2) * 30 or steep > 13 then
				return SLOT.GRANITE
			end
			return SLOT.FOREST
		end,
		false
end

-- Домики в горах ---------------------------------------------------------------------------

local function cabin(folder: Instance, at: CFrame, scale: number, glow: Color3)
	local function piece(class: string, size: Vector3, cf: CFrame, color: Color3, material: any)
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
		piece("Part", Vector3.new(2.6, 3, 0.4), CFrame.new(x, 2.4, 3.6), glow, M.Neon)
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

function Bay.build(folder: Instance)
	local terrain = workspace.Terrain
	for i, slot in SLOTS do
		terrain:SetMaterialSlot(22 + i, slot[2], "", slot[3])
	end
	local B = H.Bay
	write(Vector3.new(B.minX, -36, -260), Vector3.new(180, 108, 260), bayColumn, nil)
	write(Vector3.new(180, -36, -260), Vector3.new(280, 108, 260), bayColumn, nil)
	write(Vector3.new(B.minX, -36, 260), Vector3.new(B.maxX, 108, 532), bayColumn, nil)
	write(Vector3.new(280, -36, 176), Vector3.new(B.maxX, 108, 260), bayColumn, nil)
	-- Арка и игла: отдельный участок поверх, с проёмами.
	write(Vector3.new(8, -36, 100), Vector3.new(148, 108, 184), bayColumn, archSolid)
	-- Луг между скалами и горами и сами горы.
	terrain:FillBlock(CFrame.new(0, 6, -300), Vector3.new(1280, 16, 80), Enum.Material.Grass)
	write(
		Vector3.new(RANGE.minX, 0, RANGE.minZ),
		Vector3.new(RANGE.maxX, 480, RANGE.maxZ),
		rangeColumn,
		nil
	)
	buildCabins(folder)
	buildMist(folder)
end

return Bay
