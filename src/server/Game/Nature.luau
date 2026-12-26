--!strict
-- Природа гавани: деревья, кусты, цветы, валуны и лианы на поляне, пляже и скалах, каменные
-- дорожки к аквариумам и водопады. Модели — art/harbor/nature.py, имена nature_*.
-- Всё расставлено правилами по высотам Game/Bay, случайность одна и та же при каждом запуске.
-- Нет модели — украшение просто не ставится, а водопад рисуют одни струи.
-- Раскладку без Studio смотрели прикидкой на тех же формулах: бюджет — 350 моделей.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)

local Bay = require(script.Parent.Bay)
local Kit = require(script.Parent.Kit)

local Nature = {}

local H = Config.Harbor
local A = H.Aquarium
local K = H.Kraken
local LIMIT = 350 -- больше моделей не ставим: телефон
local RIM = 24.6 -- внешний край обода ворот Кракена (nature_rim)

-- Случайность --------------------------------------------------------------------------

local seed = 1

local function random(from: number, to: number): number
	seed = seed * 16807 % 2147483647
	return from + (to - from) * seed / 2147483647
end

local function pick(list: { string }): string
	return list[math.floor(random(0, #list - 0.001)) + 1]
end

-- Установка ----------------------------------------------------------------------------

local folder: Folder
local placed = 0

-- Гнутся на ветру (Controllers/Nature). Камни, деревья и плотные кусты стоят.
local SWAYS = {
	nature_tuft = true,
	nature_reed = true,
	nature_flowers = true,
	nature_fern = true,
	nature_bigleaf = true,
	nature_vines = true,
}

-- shadow — отбрасывать ли тень.
local function put(name: string, frame: CFrame, scale: number, shadow: boolean): Model?
	if placed >= LIMIT then
		return nil
	end
	local model = Skins.place(name, frame, folder, scale)
	if not model then
		return nil
	end
	placed += 1
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CastShadow = shadow
			if SWAYS[name] then
				-- Метка на детали, а не на модели: детали приходят к клиенту по одной.
				inst:SetAttribute("Root", frame.Position)
				CollectionService:AddTag(inst, "Sway")
			end
		end
	end
	return model
end

local rays = RaycastParams.new()
rays.FilterType = Enum.RaycastFilterType.Include
rays.IgnoreWater = true

-- Готов ли рельеф отвечать на лучи. Если нет — верим формулам Game/Bay.
local solid = false

-- Настоящая поверхность рельефа: воксели округляют высоту. Третье значение — нашлась ли земля.
local function settle(x: number, y: number, z: number): (number, Vector3, boolean)
	local hit = workspace:Raycast(Vector3.new(x, y + 9, z), Vector3.new(0, -18, 0), rays)
	if hit then
		return hit.Position.Y, hit.Normal, true
	end
	return y, Vector3.yAxis, not solid
end

-- Стоит на земле, корни уходят на sink. tilt — насколько следовать наклону земли.
local function stand(x: number, y: number, z: number, sink: number, tilt: number): CFrame
	local ground, normal = settle(x, y, z)
	local up = (Vector3.yAxis * (1 - tilt) + normal * tilt).Unit
	local side = up:Cross(Vector3.zAxis).Unit
	return CFrame.fromMatrix(Vector3.new(x, ground - sink, z), side, up)
		* CFrame.Angles(0, random(0, math.pi * 2), 0)
end

-- Свободные места ------------------------------------------------------------------------

-- Дорожка: { x, z } через каждую секцию.
local routes: { { Vector2 } } = {}
local doors: { { at: Vector2, out: Vector2 } } = {}

for _, deg in A.AnglesDeg do
	local angle = math.rad(deg)
	local ray = Vector2.new(math.cos(angle), -math.sin(angle))
	table.insert(doors, { at = ray * (A.ArcRadius - A.Size.Z / 2), out = -ray })
end

local STEP = 5.8 -- длина секции дорожки

-- Плавная дуга от обода ворот к двери: последние студы идут прямо на вход.
local function route(from: Vector2, bend: Vector2, to: Vector2): { Vector2 }
	local points, last = { from }, from
	for i = 1, 400 do
		local t = i / 400
		local at = from * (1 - t) ^ 2 + bend * (2 * t * (1 - t)) + to * t ^ 2
		if (at - last).Magnitude >= STEP then
			table.insert(points, at)
			last = at
		end
	end
	if (to - last).Magnitude > 1.5 then
		table.insert(points, last + (to - last).Unit * STEP)
	end
	return points
end

local function planRoutes()
	local gate = Vector2.new(K.X, K.Z)
	for _, door in doors do
		local to = door.at + door.out * 2.6 -- край основания аквариума
		local bend = door.at + door.out * 32
		local from = gate + (bend - gate).Unit * (RIM - 0.6)
		-- Прямо за воротами изгибать нечего.
		if (bend - gate).Magnitude < RIM + 4 then
			from = gate + (to - gate).Unit * (RIM - 0.6)
			bend = (from + to) / 2
		end
		table.insert(routes, route(from, bend, to))
	end
end

-- Можно ли поставить предмет радиусом r: не на пути игрока и не внутри построек.
local function free(x: number, z: number, r: number): boolean
	if (x - K.X) ^ 2 + (z - K.Z) ^ 2 < (RIM + 0.8 + r) ^ 2 then
		return false
	elseif math.abs(x) < 20 + r and z > -34 - r and z < 40 then
		return false -- вход на пирс и площадка появления
	elseif x > 18 - r and x < 60 + r and z > -32 - r and z < r then
		return false -- киоск и доска заказов
	end
	-- Бочка, зонты, замок (Game/Waterfront, Game/SeaProps): { x, z, радиус }.
	for _, spot in { { -23, -13, 3 }, { -50, -19, 6 }, { 60, -19, 6 }, { -74, -11, 8 } } do
		if (x - spot[1]) ^ 2 + (z - spot[2]) ^ 2 < (spot[3] + r) ^ 2 then
			return false
		end
	end
	for _, door in doors do
		local rel = Vector2.new(x, z) - door.at
		local ahead = rel:Dot(door.out)
		local side = math.abs(rel.X * door.out.Y - rel.Y * door.out.X)
		if ahead > 0 then
			-- Перед входом: ведро, круг тренировки, стойка с сердцем.
			if ahead < 28 + r and side < 26 + r then
				return false
			end
		elseif ahead > -A.Size.Z - 3 - r and side < A.Size.X / 2 + 3 + r then
			return false
		end
	end
	for _, points in routes do
		for _, at in points do
			if (x - at.X) ^ 2 + (z - at.Y) ^ 2 < (4 + r) ^ 2 then
				return false
			end
		end
	end
	return true
end

-- Дорожки ---------------------------------------------------------------------------------

local function buildPaths()
	local function lay(at: Vector2, way: Vector2, i: number)
		-- Плиты утоплены, верх на 0,17 выше земли: ни ступеньки, ни щели. Соседние секции чуть
		-- разной высоты, иначе на поворотах они мерцали бы.
		local y = H.LandHeight + (if i % 2 == 0 then 0.04 else 0.015)
		local pos = Vector3.new(at.X, y, at.Y)
		put(
			if i % 3 == 1 then "nature_path_b" else "nature_path",
			CFrame.lookAt(pos, pos + Vector3.new(way.X, 0, way.Y)),
			1,
			false
		)
	end
	for _, points in routes do
		for i = 1, #points - 1 do
			local a, b = points[i], points[i + 1]
			lay((a + b) / 2, (b - a).Unit, i)
		end
	end
	-- От площадки появления к заходу на пирс.
	lay(Vector2.new(0, H.Pier.StemStart - 12.8), Vector2.yAxis, 2)
end

-- Водопады -----------------------------------------------------------------------------------

local FOAM = "rbxasset://textures/particles/smoke_main.dds"

local function buildFall(fall: Bay.Fall)
	local out = Vector3.new(fall.outX, 0, fall.outZ)
	local edge = Vector3.new(fall.x, fall.top, fall.z) + out * 2.5
	local frame = CFrame.lookAt(edge, edge + out)
	local scale = fall.top / 52.3 -- у модели 52,3 студа от кромки до пены
	local skinned = put("nature_waterfall", frame, scale, false) ~= nil
	local function invisible(name: string, size: Vector3, cf: CFrame): Part
		return Kit.part({
			Name = name,
			Size = size,
			CFrame = cf,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = folder,
		})
	end
	-- Бегущие струи поверх занавеса: без модели они и есть водопад.
	local anchor = invisible("WaterfallStreams", Vector3.one, frame)
	local streams = if skinned then { -2.6, 2.8 } else { -4, -2, 0, 2, 4 }
	for i, x in streams do
		local function point(y: number, z: number): Attachment
			return Kit.create("Attachment", {
				Position = Vector3.new(x * scale, y, z * scale),
				Parent = anchor,
			})
		end
		Kit.create("Beam", {
			Attachment0 = point(-1, -3.4),
			Attachment1 = point(-fall.top + 1, -5.6),
			Width0 = (if skinned then 3 else 4) * scale,
			Width1 = (if skinned then 4.4 else 5.4) * scale,
			Texture = FOAM,
			TextureMode = Enum.TextureMode.Static,
			TextureLength = 13 + i,
			TextureSpeed = 1.5 + i * 0.13,
			Color = ColorSequence.new(Color3.fromRGB(224, 248, 255), Color3.new(1, 1, 1)),
			Transparency = NumberSequence.new(if skinned then 0.45 else 0.1),
			LightInfluence = 1,
			FaceCamera = true,
			Segments = 1,
			Parent = anchor,
		})
	end
	-- Водяная пыль у подножия.
	local base = invisible(
		"WaterfallMist",
		Vector3.new(13 * scale, 1, 5 * scale),
		frame * CFrame.new(0, -fall.top + 1.5, -5 * scale)
	)
	Kit.create("ParticleEmitter", {
		Texture = FOAM,
		Rate = 9,
		Lifetime = NumberRange.new(2.4, 3.6),
		Speed = NumberRange.new(2, 5),
		SpreadAngle = Vector2.new(35, 35),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-16, 16),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 4 * scale),
			NumberSequenceKeypoint.new(1, 11 * scale),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.68),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Color = ColorSequence.new(Color3.fromRGB(240, 250, 255)),
		LightInfluence = 0.8,
		Parent = base,
	})
end

-- Поляна и пляж ----------------------------------------------------------------------------

-- Невидимая опора: сквозь ствол и валун не ходят.
local function block(at: Vector3, height: number, wide: number)
	local post = Kit.pillar(
		{ Name = "NatureBlock", CanQuery = false, Parent = folder },
		at + Vector3.new(0, height / 2 - 1, 0),
		height,
		wide
	)
	Skins.hide(post)
end

type Spot = { x: number, z: number, r: number }
local taken: { Spot } = {}

local function clear(x: number, z: number, r: number): boolean
	for _, spot in taken do
		if (x - spot.x) ^ 2 + (z - spot.z) ^ 2 < (r + spot.r) ^ 2 then
			return false
		end
	end
	return true
end

local function claim(x: number, z: number, r: number)
	table.insert(taken, { x = x, z = z, r = r })
end

-- Деревья в просветах между аквариумами: { угол, радиус, модель, масштаб, толщина ствола }.
local GROVE: { { any } } = {
	{ 39, 136, "nature_tree", 0.95, 2 },
	{ 73, 138, "nature_pine", 1, 2 },
	{ 107, 138, "nature_tree", 1.05, 2 },
	{ 141, 136, "nature_pine", 1.05, 2 },
	{ 37, 126, "nature_bush_flower", 0.9, 0 },
	{ 75, 126, "nature_bush", 1, 0 },
	{ 105, 126, "nature_bush_flower", 0.95, 0 },
	{ 143, 126, "nature_bush", 0.9, 0 },
	{ 39, 112, "nature_bigleaf", 0.7, 0 },
	{ 73, 112, "nature_bigleaf", 0.75, 0 },
	{ 107, 112, "nature_bigleaf", 0.7, 0 },
	{ 141, 112, "nature_bigleaf", 0.75, 0 },
}

local function buildGrove()
	for _, item in GROVE do
		local angle = math.rad(item[1])
		local x, z = math.cos(angle) * item[2], -math.sin(angle) * item[2]
		local frame = stand(x, H.LandHeight, z, 0.15, 0)
		local trunk = item[5] > 0
		if put(item[3], frame, item[4], true) and trunk then
			block(frame.Position, 9, item[5])
		end
		claim(x, z, if trunk then 4 else 2.5)
	end
end

-- Случайные места: count предметов из list, каждому нужен круг радиусом r.
type Rule = {
	list: { string },
	count: number,
	r: number,
	low: number, -- масштаб от и до
	high: number,
	sink: number,
	tilt: number?,
	shadow: boolean?,
	solid: number?, -- толщина опоры
	at: () -> (number, number),
	fits: (x: number, z: number) -> boolean,
}

local function scatter(rule: Rule)
	local left = rule.count
	for _ = 1, rule.count * 25 do
		if left <= 0 then
			return
		end
		local x, z = rule.at()
		if rule.fits(x, z) and free(x, z, rule.r) and clear(x, z, rule.r) then
			local hill, ground = Bay.hill(x, z)
			if not hill or hill.into < 0 then
				left -= 1
				claim(x, z, rule.r)
				local scale = random(rule.low, rule.high)
				local frame = stand(x, ground, z, rule.sink * scale, rule.tilt or 0)
				local name = pick(rule.list)
				local model = put(name, frame, scale, rule.shadow == true)
				if model and rule.solid then
					block(frame.Position, 5 * scale, rule.solid * scale)
				elseif model and name == "nature_driftwood" then
					Kit.bodyOf(name, frame, folder, scale, Vector3.new(0.85, 0.6, 0.5))
				end
			end
		end
	end
end

local function buildGround()
	local area = H.PlayArea
	local function lawn(): (number, number)
		return random(area.minX - 24, area.maxX + 24), random(area.minZ - 26, -14)
	end
	-- Граница песка и травы.
	local function border(): (number, number)
		return random(area.minX, area.maxX), random(-56, -28)
	end
	local function onBorder(x: number, z: number): boolean
		return math.abs(Bay.lawn(x, z) - 1) < 4
	end
	-- Подножие скал: в шести студах от стены.
	local function foot(x: number, z: number): boolean
		local hill = Bay.hill(x, z)
		return hill ~= nil and hill.into > -7 and hill.into < -1
	end
	local function always(): boolean
		return true
	end
	-- Валуны у стен на суше и вдоль воды.
	scatter({
		list = { "nature_boulder_a", "nature_boulder_b", "nature_boulder_c" },
		count = 13,
		r = 4.5,
		low = 0.6,
		high = 1,
		sink = 0.7,
		shadow = true,
		solid = 6,
		at = lawn,
		fits = foot,
	})
	scatter({
		list = { "nature_boulder_a", "nature_boulder_b", "nature_boulder_c", "nature_boulder_b" },
		count = 13,
		r = 5,
		low = 0.9,
		high = 1.9,
		sink = 1.1,
		solid = 6,
		at = function()
			return (if random(0, 1) < 0.5 then -1 else 1) * random(88, 152), random(-14, 165)
		end,
		fits = foot,
	})
	scatter({
		list = { "nature_bush", "nature_bush_flower", "nature_bigleaf", "nature_fern" },
		count = 22,
		r = 3,
		low = 0.75,
		high = 1.15,
		sink = 0.2,
		at = lawn,
		fits = foot,
	})
	scatter({
		list = { "nature_reed", "nature_tuft", "nature_tuft", "nature_pebbles", "nature_flowers" },
		count = 48,
		r = 1.6,
		low = 0.75,
		high = 1.25,
		sink = 0.12,
		tilt = 1,
		at = border,
		fits = onBorder,
	})
	scatter({
		list = { "nature_tuft", "nature_tuft", "nature_flowers" },
		count = 34,
		r = 2.2,
		low = 0.7,
		high = 1.1,
		sink = 0.12,
		tilt = 1,
		at = lawn,
		fits = function(x, z)
			return Bay.lawn(x, z) > 7
		end,
	})
	-- Пляж: коряги и галька у воды, пучки травы у ворот пирса.
	scatter({
		list = { "nature_driftwood", "nature_pebbles", "nature_pebbles" },
		count = 9,
		r = 4,
		low = 0.8,
		high = 1.1,
		sink = 0.1,
		tilt = 1,
		at = function()
			return random(area.minX, area.maxX), random(-14, -4)
		end,
		fits = always,
	})
end

-- Скалы ----------------------------------------------------------------------------------------

local FAR_TREES = {
	"nature_tree_far",
	"nature_pine_far",
	"nature_pine_far",
	"nature_tree_far",
	"nature_palm_far",
}

-- Деревья на холмах и уступах. Дешёвые модели: до зрителя десятки студов.
local function buildHills()
	local trees, bushes = 78, 58
	for _ = 1, 9000 do
		if trees <= 0 and bushes <= 0 then
			break
		end
		-- Три места из четырёх — у пляжа и поляны, остальное — дальние берега залива.
		local near = random(0, 1) < 0.72
		local x = if near then random(-215, 215) else random(-120, 240)
		local z = if near then random(-222, 200) else random(200, 452)
		local hill = Bay.hill(x, z)
		if hill and hill.into > 0 and hill.calm < 0.05 then
			local far = hill.into - hill.back1 - hill.back2
			local y, wide: number = 0, 0
			if far > 3.5 then
				y, wide = hill.top, 99
			elseif hill.into - hill.back1 > 2.5 then
				y, wide = hill.mid, hill.back2
			elseif hill.into > 2.5 then
				y, wide = hill.low, hill.back1
			end
			local tree = trees > 0 and wide > 9 and random(0, 1) < 0.62
			local r = if tree then 5 else 3
			-- С пляжа видна только кромка холма: глубже сорока студов сажать незачем.
			if wide > 5 and far < 40 and (tree or bushes > 0) and clear(x, z, r) then
				local ground, normal, landed = settle(x, y, z)
				if landed and normal.Y > 0.55 then
					claim(x, z, r)
					local turn = CFrame.Angles(0, random(0, math.pi * 2), 0)
					if tree then
						trees -= 1
						local scale = if wide < 99 then random(0.55, 0.75) else random(0.75, 1.25)
						put(pick(FAR_TREES), CFrame.new(x, ground - 0.8, z) * turn, scale, true)
					else
						bushes -= 1
						local frame = CFrame.new(x, ground - 0.4, z) * turn
						put("nature_bush_far", frame, random(0.9, 1.7), false)
					end
				end
			end
		end
	end
end

-- Лианы свисают с кромок: ищем край стены и вешаем их лицом к заливу или поляне.
local function buildVines()
	local left = 18
	for _ = 1, 500 do
		if left <= 0 then
			break
		end
		local x, z = random(-160, 160), random(-168, 150)
		local onTop = random(0, 1) < 0.5
		-- Насколько глубже кромки стоит точка: её и сводим к нулю.
		local function over(px: number, pz: number): (number?, number, number)
			local hill = Bay.hill(px, pz)
			if not hill or hill.calm > 0 then
				return nil, 0, 0
			end
			if onTop then
				return hill.into - hill.back1 - hill.back2, hill.top, hill.top - hill.mid
			end
			return hill.into, hill.low, hill.low
		end
		local out, found, y, tall = Vector3.zAxis, true, 0, 0
		for _ = 1, 6 do
			local here, lip, drop = over(x, z)
			local dx, dz = over(x + 1, z), over(x, z + 1)
			if not here or not dx or not dz then
				found = false
				break
			end
			local slope = Vector3.new(dx - here, 0, dz - here)
			if slope.Magnitude < 0.2 then
				found = false
				break
			end
			out, y, tall = -slope.Unit, lip, drop
			local move = slope.Unit * math.clamp(here / slope.Magnitude, -12, 12)
			x -= move.X
			z -= move.Z
		end
		local rest = over(x, z)
		if found and rest and math.abs(rest) < 1.5 and tall > 9 and clear(x, z, 6) then
			local scale = math.min(random(0.9, 1.3), tall / 11)
			local at = Vector3.new(x, y, z) + out * (if onTop then 1.6 else 4)
			if solid then
				-- Лучом снаружи находим стену чуть ниже кромки, потом саму кромку над ней.
				local from = at + out * 12 - Vector3.new(0, 3, 0)
				local wall = workspace:Raycast(from, out * -26, rays)
				if not wall or math.abs(wall.Normal.Y) > 0.75 then
					continue
				end
				local behind = wall.Position - out * 1.2
				local lip, _, landed = settle(behind.X, y, behind.Z)
				if not landed then
					continue
				end
				at = Vector3.new(wall.Position.X, math.min(lip, y + 3), wall.Position.Z) + out * 0.3
			end
			claim(x, z, 6)
			left -= 1
			put("nature_vines", CFrame.lookAt(at, at + out), scale, false)
		end
	end
end

function Nature.build(parent: Instance, palms: { Vector2 })
	folder = Instance.new("Folder")
	folder.Name = "Nature"
	seed, placed, taken, routes = 20261223, 0, {}, {}
	rays.FilterDescendantsInstances = { workspace.Terrain }
	folder.Parent = parent
	solid = workspace:Raycast(Vector3.new(0, 40, -95), Vector3.new(0, -80, 0), rays) ~= nil
	for _, at in palms do
		claim(at.X, at.Y, 3)
	end
	planRoutes()
	for _, fall in Bay.FALLS do
		buildFall(fall)
	end
	buildPaths()
	buildGrove()
	buildGround()
	buildVines()
	buildHills()
end

return Nature
