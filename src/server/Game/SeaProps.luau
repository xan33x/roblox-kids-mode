--!strict
-- Декор моря и пляжа. Ставятся модели из art/harbor (beach.py, ships.py), если они
-- загружены (Shared/Skins), иначе эскизы из деталей:
--   пляж (z < 0): песочные замки, вёдра с песком, детские формочки, лопатки, крабы, камушки;
--   у пирса: причальные столбы, гребная лодка, ловушки для омаров, ящики с бочками, ковры
--   водорослей;
--   близко (z 35–140, вокруг места заброса): надувные круги, фламинго, буйки,
--   собачка на каяке, мяч;
--   далеко (z 150–900): яхты, контейнеровоз, пиратский корабль, гидроциклы с ездоками,
--   спасательный плот, торчащее крыло затонувшего самолёта;
--   в небе: вертолёт, гидросамолёт с флагами и дирижабль-рыба.
-- Двигает всё клиент (Controllers/SeaProps) по тегам: SeaBob — качается на месте, SeaRoute — ходит
-- по кругу, SeaTrail — флаг на его следу, SeaSpin — винт, SeaBlink — мигающий огонь.
-- BirdPerch — сюда садятся птицы (Controllers/Gulls).
-- Раскладка постоянная (свой seed), чтобы у всех игроков одинаково.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local Kit = require(script.Parent.Kit)

local SeaProps = {}

type Props = { [string]: any }

local rng = Random.new(2026)

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WHITE, BLACK, RED = c(245, 245, 245), c(30, 30, 35), c(220, 55, 50)
local PINK, YELLOW, ORANGE = c(255, 70, 160), c(255, 210, 40), c(255, 140, 30)
local SAND, WOOD, GREY = c(225, 195, 135), c(140, 95, 55), c(120, 125, 135)
local M = Enum.Material

-- Деталь модели. kind: "B" блок, "S" шар, "C" цилиндр по X, "W" клин.
local function p(
	m: Instance,
	kind: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?
): BasePart
	local part: BasePart = if kind == "W" then Instance.new("WedgePart") else Instance.new("Part")
	if kind == "S" then
		(part :: Part).Shape = Enum.PartType.Ball
	elseif kind == "C" then
		(part :: Part).Shape = Enum.PartType.Cylinder
	end
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material or M.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = m
	return part
end

local function model(folder: Instance, name: string, tag: string?, amp: number?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = folder
	if tag then
		CollectionService:AddTag(m, tag)
		m:SetAttribute("Amp", amp or 0.4)
		m:SetAttribute("Phase", rng:NextNumber(0, math.pi * 2))
	end
	return m
end

-- Готовая модель вместо эскиза; false — модели нет, эскиз строится из деталей.
local function skinned(m: Model, name: string, at: CFrame, scale: number?): boolean
	m:SetAttribute("At", at)
	return Skins.place(name, at, m, scale) ~= nil
end

-- Кольцо из шаров (надувной круг) радиуса r, толщины t в плоскости XZ.
local function ring(m: Instance, at: CFrame, r: number, t: number, color: Color3, stripe: Color3?)
	local n = 14
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		p(
			m,
			"S",
			Vector3.one * t,
			at * CFrame.new(math.cos(a) * r, 0, math.sin(a) * r),
			if stripe and i % 2 == 1 then stripe else color
		)
	end
end

-- Опорная точка модели: вокруг неё качаются и по ней ведут. Без этого берётся середина габаритов.
local function anchor(m: Model, at: CFrame)
	m.WorldPivot = at
end

-- Винт: отдельная модель внутри судна, крутится вокруг своей оси axis ("X", "Y" или "Z").
local function spinner(m: Model, name: string, at: CFrame, axis: string, speed: number)
	local spin = Instance.new("Model")
	spin.Name = "Rotor"
	if skinned(spin, name, at) then
		anchor(spin, at)
		spin:SetAttribute("Axis", axis)
		spin:SetAttribute("Speed", speed)
		spin.Parent = m
		CollectionService:AddTag(spin, "SeaSpin")
	end
end

-- Бортовой огонь: вспыхивает реже раза в секунду.
local function beacon(m: Model, at: CFrame, color: Color3, size: number)
	local lamp = p(m, "S", Vector3.one * size, at, color, M.Neon)
	lamp.Name = "Beacon"
	lamp.CastShadow = false
	lamp:SetAttribute("Phase", rng:NextNumber(0, 1.4))
	CollectionService:AddTag(lamp, "SeaBlink")
end

type Route = {
	center: Vector3, -- середина круга, Y — высота
	wide: number, -- полуоси
	deep: number,
	speed: number, -- студов в секунду; минус — в другую сторону
	lift: number?, -- на сколько поднимается и опускается за круг
	bank: number?, -- крен в поворотах: 1 — как у самолёта, минус — наружу, как у корабля
	pitch: number?, -- постоянный наклон носа, радиан
	wake: number?, -- пена за кормой: расстояние от середины до кормы
}

-- Модель ходит по овалу; нос модели — в −Z.
local function sail(m: Model, route: Route)
	CollectionService:RemoveTag(m, "SeaBob")
	m:SetAttribute("Center", route.center)
	m:SetAttribute("Wide", route.wide)
	m:SetAttribute("Deep", route.deep)
	m:SetAttribute("Speed", route.speed)
	m:SetAttribute("Lift", route.lift or 0)
	m:SetAttribute("Bank", route.bank or 0)
	m:SetAttribute("Pitch", route.pitch or 0)
	m:SetAttribute("Wake", route.wake)
	CollectionService:AddTag(m, "SeaRoute")
end

-- Невидимая площадка для птицы: ноги встанут на её середину.
local function perch(m: Instance, at: CFrame)
	local spot = p(m, "B", Vector3.new(0.4, 0.1, 0.4), at, WHITE)
	spot.Name = "Perch"
	spot.Transparency = 1
	spot.CastShadow = false
	CollectionService:AddTag(spot, "BirdPerch")
end

local function yaw(): CFrame
	return CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

-- Пляж -----------------------------------------------------------------------------

local function sandCastle(f: Instance, at: CFrame)
	local m = model(f, "SandCastle")
	if skinned(m, "sand_castle", at) then
		return
	end
	p(m, "B", Vector3.new(5, 1.6, 5), at * CFrame.new(0, 0.8, 0), SAND, M.Concrete)
	for _, x in { -2, 2 } do
		for _, z in { -2, 2 } do
			p(
				m,
				"C",
				Vector3.new(3, 1.3, 1.3),
				at * CFrame.new(x, 2.2, z) * CFrame.Angles(0, 0, math.pi / 2),
				SAND,
				M.Sand
			)
			p(m, "S", Vector3.new(1.5, 0.8, 1.5), at * CFrame.new(x, 3.0, z), SAND, M.Concrete)
		end
	end
	p(m, "B", Vector3.new(2.4, 2.6, 2.4), at * CFrame.new(0, 2.9, 0), SAND, M.Concrete)
	p(m, "B", Vector3.new(0.08, 1.2, 0.08), at * CFrame.new(0, 4.8, 0), WOOD)
	p(m, "B", Vector3.new(0.8, 0.5, 0.05), at * CFrame.new(0.4, 5.2, 0), RED)
end

local function sandBucket(f: Instance, at: CFrame, color: Color3)
	local m = model(f, "SandBucket")
	if skinned(m, "sand_bucket", at) then
		return
	end
	p(
		m,
		"C",
		Vector3.new(1.6, 1.6, 1.6),
		at * CFrame.new(0, 0.8, 0) * CFrame.Angles(0, 0, math.pi / 2),
		color
	)
	p(
		m,
		"C",
		Vector3.new(0.1, 1.4, 1.4),
		at * CFrame.new(0, 1.62, 0) * CFrame.Angles(0, 0, math.pi / 2),
		SAND,
		M.Sand
	)
	p(m, "B", Vector3.new(1.7, 0.12, 0.12), at * CFrame.new(0, 2.2, 0), color)
end

local function crab(f: Instance, at: CFrame)
	local m = model(f, "Crab")
	if skinned(m, "beach_crab", at) then
		return
	end
	local red = c(235, 80, 50)
	p(m, "S", Vector3.new(1.4, 0.6, 1), at * CFrame.new(0, 0.4, 0), red)
	for _, s in { -1, 1 } do
		p(m, "S", Vector3.new(0.5, 0.4, 0.4), at * CFrame.new(s * 1.05, 0.5, -0.5), red)
		p(m, "B", Vector3.new(0.08, 0.4, 0.08), at * CFrame.new(s * 0.25, 0.85, -0.35), red)
		p(m, "S", Vector3.new(0.2, 0.2, 0.2), at * CFrame.new(s * 0.25, 1.1, -0.35), WHITE)
		for k = -1, 1 do
			p(
				m,
				"B",
				Vector3.new(0.5, 0.08, 0.08),
				at * CFrame.new(s * 0.8, 0.25, k * 0.3) * CFrame.Angles(0, 0, s * 0.5),
				red
			)
		end
	end
end

-- Место отдыха: зонт и два лежака. Есть только моделями, эскиза у него нет.
local function sunSpot(f: Instance, at: CFrame)
	if not Skins.has("parasol") or not Skins.has("lounger") then
		return
	end
	local m = model(f, "SunSpot")
	Skins.place("parasol", at * CFrame.Angles(0.08, 0, 0.06), m)
	for _, side in { -1, 1 } do
		-- Изголовьем к суше, ногами к морю.
		local bed = at * CFrame.new(side * 2.4, 0, 0) * CFrame.Angles(0, math.pi + side * 0.12, 0)
		Skins.place("lounger", bed, m)
		-- Лежак и поднятая спинка: изголовье в +Z модели.
		Kit.body(m, bed * CFrame.new(0, 0.75, -0.95), Vector3.new(2.3, 1.5, 4.1))
		Kit.body(
			m,
			bed * CFrame.new(0, 1.05, 1) * CFrame.Angles(-0.6, 0, 0) * CFrame.new(0, 0, 1.2),
			Vector3.new(2.2, 0.8, 2.6)
		)
	end
	Kit.body(m, at * CFrame.new(0, 4, 0), Vector3.new(0.8, 8, 0.8))
end

-- Близко в воде ------------------------------------------------------------------------

local function swimRing(f: Instance, at: CFrame, color: Color3)
	local m = model(f, "SwimRing", "SeaBob", 0.3)
	-- Полосатые круги вперемешку с пончиками.
	if skinned(m, if rng:NextNumber() < 0.5 then "swim_ring" else "donut_ring", at) then
		return
	end
	ring(m, at * CFrame.new(0, 0.3, 0), 1.6, 1.3, color, WHITE)
end

local function flamingo(f: Instance, at: CFrame)
	local m = model(f, "FlamingoFloat", "SeaBob", 0.3)
	if skinned(m, "flamingo", at) then
		return
	end
	ring(m, at * CFrame.new(0, 0.4, 0), 2.2, 1.6, PINK)
	-- Шея дугой из шаров, голова, глаз и чёрный клюв.
	for i = 0, 7 do
		local t = i / 7
		local pos = Vector3.new(0, 1 + t * 4.2, -2.2 + math.sin(t * math.pi) * -0.8 + t * 1.2)
		p(m, "S", Vector3.one * 1.1, at * CFrame.new(pos), PINK)
	end
	p(m, "S", Vector3.one * 1.5, at * CFrame.new(0, 5.6, -0.6), PINK)
	for _, s in { -1, 1 } do
		p(m, "S", Vector3.one * 0.55, at * CFrame.new(s * 0.6, 5.8, -0.5), WHITE)
		p(m, "S", Vector3.one * 0.25, at * CFrame.new(s * 0.78, 5.8, -0.55), BLACK)
	end
	p(m, "B", Vector3.new(0.5, 0.5, 0.8), at * CFrame.new(0, 5.4, 0.3), c(255, 205, 170))
	p(
		m,
		"W",
		Vector3.new(0.5, 1.4, 0.6),
		at * CFrame.new(0, 4.6, 0.5) * CFrame.Angles(math.pi, 0, 0),
		BLACK
	)
end

local function buoy(f: Instance, at: CFrame)
	local m = model(f, "Buoy", "SeaBob", 0.35)
	if skinned(m, "buoy", at, 0.75) then
		p(m, "S", Vector3.one * 0.9, at * CFrame.new(0, 3.9, 0), YELLOW, M.Neon)
		perch(m, at * CFrame.new(0, 4.6, 0))
		return
	end
	p(
		m,
		"C",
		Vector3.new(2.2, 1.8, 1.8),
		at * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, 0, math.pi / 2),
		RED
	)
	p(
		m,
		"C",
		Vector3.new(0.6, 1.85, 1.85),
		at * CFrame.new(0, 0.9, 0) * CFrame.Angles(0, 0, math.pi / 2),
		WHITE
	)
	p(m, "B", Vector3.new(0.2, 1.4, 0.2), at * CFrame.new(0, 2.4, 0), GREY, M.Metal)
	p(m, "S", Vector3.one * 0.5, at * CFrame.new(0, 3.2, 0), YELLOW, M.Neon)
end

local function dogKayak(f: Instance, at: CFrame)
	local m = model(f, "DogKayak", "SeaBob", 0.25)
	if skinned(m, "dog_kayak", at) then
		return
	end
	p(m, "S", Vector3.new(1.6, 0.8, 7), at * CFrame.new(0, 0.3, 0), YELLOW)
	p(
		m,
		"C",
		Vector3.new(0.3, 1.3, 1.3),
		at * CFrame.new(0, 0.75, 0) * CFrame.Angles(0, 0, math.pi / 2),
		BLACK
	)
	local fur = c(200, 140, 80)
	p(m, "S", Vector3.new(1, 1.1, 1.2), at * CFrame.new(0, 1.4, 0), fur)
	p(m, "S", Vector3.one * 0.9, at * CFrame.new(0, 2.2, -0.4), fur)
	p(m, "S", Vector3.new(0.5, 0.4, 0.5), at * CFrame.new(0, 2.05, -0.85), fur)
	p(m, "S", Vector3.one * 0.2, at * CFrame.new(0, 2.15, -1.1), BLACK)
	for _, s in { -1, 1 } do
		p(
			m,
			"B",
			Vector3.new(0.2, 0.6, 0.35),
			at * CFrame.new(s * 0.45, 2.4, -0.3),
			c(150, 100, 60)
		)
	end
	p(m, "B", Vector3.new(0.6, 0.5, 0.1), at * CFrame.new(0, 2.9, -0.4), RED) -- кепка
	p(
		m,
		"B",
		Vector3.new(4, 0.15, 0.15),
		at * CFrame.new(0, 1.5, -0.6) * CFrame.Angles(0, 0, 0.3),
		WOOD
	)
end

local function beachBall(f: Instance, at: CFrame)
	local m = model(f, "BeachBall", "SeaBob", 0.35)
	if skinned(m, "beach_ball", at) then
		return
	end
	local colors = { RED, YELLOW, c(60, 140, 230), WHITE }
	for i, col in colors do
		p(
			m,
			"S",
			Vector3.new(1.6, 1.6 - i * 0.01, 1.6),
			at * CFrame.new(0, 0.6, 0) * CFrame.Angles(0, i * 0.8, 0),
			col
		)
	end
end

-- Мелочь у пирса. Есть только моделями: из простых фигур она хуже, чем пустая вода.
local function small(f: Instance, name: string, at: CFrame, amp: number, scale: number?): Model?
	if not Skins.has(name) then
		return nil
	end
	local m = model(f, name, if amp > 0 then "SeaBob" else nil, amp)
	skinned(m, name, at, scale)
	anchor(m, at)
	return m
end

-- Два причальных столба с канатом и лодка между ними. На столбах сидят птицы.
local function mooring(f: Instance, at: CFrame)
	local posts = small(f, "mooring_posts", at, 0)
	if posts then
		perch(posts, at * CFrame.new(-3.2, 3.9, 0))
		perch(posts, at * CFrame.new(3.2, 4.6, 0))
	end
	small(f, "rowing_boat", at * CFrame.new(0, 0, 4.4) * CFrame.Angles(0, math.pi / 2, 0), 0.16)
end

-- Далеко -----------------------------------------------------------------------------

local function yacht(f: Instance, at: CFrame)
	local m = model(f, "Yacht", "SeaBob", 0.5)
	if skinned(m, "yacht", at) then
		return
	end
	p(m, "B", Vector3.new(8, 3, 26), at * CFrame.new(0, 1, 0), WHITE)
	p(
		m,
		"W",
		Vector3.new(8, 3, 6),
		at * CFrame.new(0, 1, -16) * CFrame.Angles(0, math.pi, 0),
		WHITE
	)
	p(m, "B", Vector3.new(8.1, 0.6, 26), at * CFrame.new(0, 0, 0), c(40, 70, 140))
	p(m, "B", Vector3.new(6, 3, 10), at * CFrame.new(0, 4, 3), WHITE)
	p(m, "B", Vector3.new(6.1, 1, 9), at * CFrame.new(0, 4.5, 3), c(40, 50, 70), M.Glass)
	p(m, "B", Vector3.new(4, 2, 6), at * CFrame.new(0, 6.5, 4), WHITE)
end

local function containerShip(f: Instance, at: CFrame)
	local m = model(f, "ContainerShip", "SeaBob", 0.3)
	m:SetAttribute("Tilt", 0.25)
	if skinned(m, "container_ship", at) then
		return
	end
	p(m, "B", Vector3.new(22, 8, 110), at * CFrame.new(0, 1, 0), c(40, 50, 70))
	p(m, "B", Vector3.new(22.2, 2, 110), at * CFrame.new(0, -2.5, 0), RED)
	p(
		m,
		"W",
		Vector3.new(22, 8, 14),
		at * CFrame.new(0, 1, -62) * CFrame.Angles(0, math.pi, 0),
		c(40, 50, 70)
	)
	p(m, "B", Vector3.new(18, 14, 10), at * CFrame.new(0, 12, 48), WHITE)
	local colors = { RED, c(40, 120, 200), ORANGE, c(60, 160, 80), YELLOW }
	for row = 0, 6 do
		for col = -1, 1 do
			for h = 0, rng:NextInteger(0, 2) do
				p(
					m,
					"B",
					Vector3.new(6, 3.5, 12),
					at * CFrame.new(col * 6.5, 6.8 + h * 3.6, -40 + row * 13),
					colors[rng:NextInteger(1, #colors)],
					M.CorrodedMetal
				)
			end
		end
	end
end

local function pirateShip(f: Instance, route: Route)
	local m = model(f, "PirateShip")
	local at = CFrame.new(route.center)
	anchor(m, at)
	sail(m, route)
	if skinned(m, "pirate_ship", at) then
		return
	end
	local hull = c(90, 55, 30)
	p(m, "B", Vector3.new(12, 6, 36), at * CFrame.new(0, 1.5, 0), hull, M.WoodPlanks)
	p(
		m,
		"W",
		Vector3.new(12, 6, 8),
		at * CFrame.new(0, 1.5, -22) * CFrame.Angles(0, math.pi, 0),
		hull,
		M.WoodPlanks
	)
	p(m, "B", Vector3.new(12, 4, 8), at * CFrame.new(0, 6.5, 14), hull, M.WoodPlanks)
	for i, z in { -8, 6 } do
		p(
			m,
			"C",
			Vector3.new(28 - i * 4, 1, 1),
			at * CFrame.new(0, 16, z) * CFrame.Angles(0, 0, math.pi / 2),
			WOOD
		)
		p(
			m,
			"B",
			Vector3.new(14, 11, 0.3),
			at * CFrame.new(0, 17, z - 0.6),
			c(240, 235, 215),
			M.Fabric
		)
	end
	p(m, "B", Vector3.new(4, 2.6, 0.2), at * CFrame.new(0, 31, -8), BLACK, M.Fabric)
	p(m, "S", Vector3.one * 1, at * CFrame.new(0, 31.2, -8.2), WHITE)
	for k = -1, 1 do
		p(m, "C", Vector3.new(2, 0.8, 0.8), at * CFrame.new(6.5, 2.5, k * 7), BLACK, M.Metal)
	end
end

local function jetSki(f: Instance, route: Route, color: Color3)
	local m = model(f, "JetSki")
	local at = CFrame.new(route.center)
	anchor(m, at)
	sail(m, route)
	if skinned(m, "jet_ski", at) then
		return
	end
	p(m, "S", Vector3.new(2.4, 1.2, 6), at * CFrame.new(0, 0.5, 0), color)
	p(m, "B", Vector3.new(1.2, 0.6, 2.4), at * CFrame.new(0, 1.2, 0.6), BLACK)
	p(m, "B", Vector3.new(2, 0.2, 0.2), at * CFrame.new(0, 2, -1.4), BLACK)
	-- Ездок: оригинальный человечек в жилете.
	p(m, "B", Vector3.new(1.4, 1.6, 0.9), at * CFrame.new(0, 2.5, 0.3), ORANGE)
	p(m, "S", Vector3.one * 1.1, at * CFrame.new(0, 3.8, 0.2), c(235, 185, 145))
	p(m, "B", Vector3.new(1.15, 0.3, 1.15), at * CFrame.new(0, 4.25, 0.2), color)
end

local function lifeRaft(f: Instance, at: CFrame)
	local m = model(f, "LifeRaft", "SeaBob", 0.4)
	if skinned(m, "life_raft", at) then
		return
	end
	ring(m, at * CFrame.new(0, 0.5, 0), 3, 1.6, YELLOW, ORANGE)
	p(
		m,
		"C",
		Vector3.new(0.4, 6, 6),
		at * CFrame.new(0, 0, 0) * CFrame.Angles(0, 0, math.pi / 2),
		YELLOW
	)
	-- Вещи внутри: ящик, бочка, сундучок.
	p(m, "B", Vector3.new(1.4, 1.2, 1.4), at * CFrame.new(-1, 0.8, 0.4), WOOD, M.WoodPlanks)
	p(
		m,
		"C",
		Vector3.new(1.6, 1.1, 1.1),
		at * CFrame.new(1, 1, -0.6) * CFrame.Angles(0, 0, math.pi / 2),
		c(60, 120, 200)
	)
	p(m, "B", Vector3.new(1.2, 0.9, 0.8), at * CFrame.new(0.3, 0.7, 1.2), YELLOW, M.Metal)
end

local function oilRig(f: Instance, at: CFrame)
	local m = model(f, "OilPlatform")
	if skinned(m, "oil_rig", at) then
		return
	end
	for _, x in { -14, 14 } do
		for _, z in { -14, 14 } do
			p(
				m,
				"C",
				Vector3.new(30, 3, 3),
				at * CFrame.new(x, 5, z) * CFrame.Angles(0, 0, math.pi / 2),
				YELLOW,
				M.Metal
			)
		end
	end
	p(m, "B", Vector3.new(36, 3, 36), at * CFrame.new(0, 20, 0), GREY, M.DiamondPlate)
	p(m, "B", Vector3.new(14, 8, 12), at * CFrame.new(-8, 25.5, -6), WHITE)
	p(m, "B", Vector3.new(4, 34, 4), at * CFrame.new(10, 38, 8), RED, M.Metal)
	p(
		m,
		"C",
		Vector3.new(1.5, 14, 14),
		at * CFrame.new(-8, 30.5, 10) * CFrame.Angles(0, 0, math.pi / 2),
		c(60, 160, 80)
	)
	p(m, "S", Vector3.new(3, 5, 3), at * CFrame.new(10, 57, 8), ORANGE, M.Neon) -- факел
end

local function carrier(f: Instance, at: CFrame)
	local m = model(f, "AircraftCarrier", "SeaBob", 0.15)
	m:SetAttribute("Tilt", 0.15)
	if skinned(m, "aircraft_carrier", at) then
		return
	end
	p(m, "B", Vector3.new(40, 12, 160), at * CFrame.new(0, 2, 0), c(110, 115, 125))
	p(m, "B", Vector3.new(44, 1, 164), at * CFrame.new(0, 8.5, 0), c(70, 72, 80))
	p(m, "B", Vector3.new(0.4, 0.1, 150), at * CFrame.new(0, 9.05, 0), WHITE)
	p(m, "B", Vector3.new(8, 18, 22), at * CFrame.new(16, 18, 20), c(110, 115, 125))
	for i = 0, 3 do
		local jet = at * CFrame.new(-10 + (i % 2) * 14, 10, -50 + i * 22)
		p(m, "S", Vector3.new(2.4, 2, 14), jet, c(150, 160, 170))
		p(m, "W", Vector3.new(12, 0.5, 6), jet * CFrame.new(0, 0, 1.5), c(140, 150, 160))
		p(m, "W", Vector3.new(0.4, 3, 3), jet * CFrame.new(0, 1.6, 6), c(140, 150, 160))
	end
end

local function sunkenWing(f: Instance, at: CFrame)
	local m = model(f, "SunkenPlane", "SeaBob", 0.1)
	if skinned(m, "sunken_plane", at) then
		return
	end
	p(
		m,
		"B",
		Vector3.new(1.2, 14, 5),
		at * CFrame.new(0, 3, 0) * CFrame.Angles(0, 0, 0.35),
		c(170, 175, 180),
		M.CorrodedMetal
	)
	p(
		m,
		"W",
		Vector3.new(0.6, 6, 5),
		at * CFrame.new(8, 2, 3) * CFrame.Angles(0, math.pi / 2, 0),
		c(170, 175, 180),
		M.CorrodedMetal
	)
	p(m, "C", Vector3.new(4, 3, 3), at * CFrame.new(2, 0.5, -2), c(90, 90, 95), M.CorrodedMetal)
end

local function helicopter(f: Instance, route: Route)
	local m = model(f, "Helicopter")
	local at = CFrame.new(route.center)
	anchor(m, at)
	if not skinned(m, "helicopter", at) then
		p(m, "S", Vector3.new(6, 5, 9), at, RED)
		p(m, "B", Vector3.new(1, 1, 10), at * CFrame.new(0, 0.8, 9), RED)
		p(m, "B", Vector3.new(0.3, 3, 1.4), at * CFrame.new(0, 2, 13.5), RED)
		for _, x in { -2.2, 2.2 } do
			p(m, "B", Vector3.new(0.3, 0.3, 8), at * CFrame.new(x, -3.4, 0), BLACK)
		end
	end
	-- На скорости лопасти сливаются в круг: крутим медленнее настоящего, чтобы не рябило.
	spinner(m, "helicopter_rotor", at * CFrame.new(0, 3.3, 0.6), "Y", 17)
	spinner(m, "helicopter_tail_rotor", at * CFrame.new(0.62, 4, 13.6), "X", 23)
	beacon(m, at * CFrame.new(0, 5.2, 14.2), RED, 0.5)
	beacon(m, at * CFrame.new(0, -2.5, 1.5), WHITE, 0.5)
	sail(m, route)
end

-- Гидросамолёт тянет на тросе три флага с рыбами: каждый идёт по следу самолёта сам.
local function seaplane(f: Instance, route: Route)
	if not Skins.has("airplane") or not Skins.has("airplane_prop") then
		return
	end
	local m = model(f, "Seaplane")
	local at = CFrame.new(route.center)
	anchor(m, at)
	skinned(m, "airplane", at)
	spinner(m, "airplane_prop", at * CFrame.new(0, 0.2, -8.2), "Z", 24)
	beacon(m, at * CFrame.new(11.4, 2.9, -1.6), c(60, 230, 90), 0.5)
	beacon(m, at * CFrame.new(-11.4, 2.9, -1.6), RED, 0.5)
	if Skins.has("airplane_banner") then
		for i = 1, 3 do
			local flag = Instance.new("Model")
			flag.Name = "Trail"
			skinned(flag, "airplane_banner", at)
			anchor(flag, at)
			flag:SetAttribute("Lag", 15 + (i - 1) * 8.2)
			flag:SetAttribute("Order", i)
			flag.Parent = m
			CollectionService:AddTag(flag, "SeaTrail")
		end
	end
	sail(m, route)
end

local function blimp(f: Instance, route: Route)
	if not Skins.has("fish_blimp") then
		return
	end
	local m = model(f, "FishBlimp")
	local at = CFrame.new(route.center)
	anchor(m, at)
	skinned(m, "fish_blimp", at)
	for _, side in { -1, 1 } do
		spinner(m, "blimp_prop", at * CFrame.new(side * 4.4, -7.2, 5), "Z", 12)
	end
	beacon(m, at * CFrame.new(0, -10.3, -1), RED, 0.6)
	sail(m, route)
end

-- Раскладка ----------------------------------------------------------------------------

-- Невидимое тело: стоит на земле в точке at.
local function solid(f: Instance, size: Vector3, at: CFrame)
	Kit.body(f, at * CFrame.new(0, size.Y / 2, 0), size)
end

-- Тело вещи на воде: { размер, середина от её нулевой точки }. Лежит отдельно от модели: ту качает
-- клиент, а тело стоит на месте.
local FLOATS: { [string]: { { Vector3 } } } = {
	-- В лодке можно стоять: дно и борта.
	rowing_boat = {
		{ Vector3.new(3.6, 0.8, 7.6), Vector3.new(0, -0.2, 0) },
		{ Vector3.new(0.5, 2, 6.8), Vector3.new(-2, 0.7, 0) },
		{ Vector3.new(0.5, 2, 6.8), Vector3.new(2, 0.7, 0) },
		{ Vector3.new(3.4, 2.2, 0.7), Vector3.new(0, 0.8, -3.8) },
		{ Vector3.new(3.4, 2.2, 0.7), Vector3.new(0, 0.8, 3.6) },
	},
	mooring_posts = {
		{ Vector3.new(1.5, 10, 1.5), Vector3.new(-3.2, -1, 0) },
		{ Vector3.new(1.5, 10.6, 1.5), Vector3.new(3.2, -0.7, 0) },
	},
	lobster_pots = { { Vector3.new(5, 3.9, 4), Vector3.new(0, 1.4, 0) } },
	sea_crates = { { Vector3.new(4.9, 3.4, 4.9), Vector3.new(0, 0.9, 0.5) } },
	FlamingoFloat = {
		{ Vector3.new(5.4, 1.8, 5.4), Vector3.new(0, 0.5, 0) },
		{ Vector3.new(1.8, 5, 2.4), Vector3.new(0, 3.6, -2.4) },
	},
	SwimRing = { { Vector3.new(4.2, 1.3, 4.2), Vector3.new(0, 0.4, 0) } },
	DogKayak = {
		{ Vector3.new(2.3, 1.5, 7), Vector3.new(0, 0.3, 0) },
		{ Vector3.new(1.5, 2.2, 1.8), Vector3.new(0, 1.9, 0) },
	},
	BeachBall = { { Vector3.new(1.6, 1.6, 1.6), Vector3.new(0, 0.55, 0) } },
	Buoy = { { Vector3.new(2.4, 5, 2.4), Vector3.new(0, 1.4, 0) } },
}
local function firm(f: Instance)
	local bodies = Instance.new("Folder")
	bodies.Name = "Floats"
	for _, inst in f:GetChildren() do
		local shapes = FLOATS[inst.Name]
		local base = if inst:IsA("Model") then inst:GetAttribute("At") else nil
		if shapes and typeof(base) == "CFrame" then
			for _, shape in shapes do
				Kit.body(bodies, base * CFrame.new(shape[2]), shape[1])
			end
		end
	end
	bodies.Parent = f
end

function SeaProps.build(
	folder: Instance,
	groundAt: (number, number) -> number, -- высота берега в точке: у воды он уже идёт вниз
	bayAt: (number, number) -> Vector3 -- точка на воде залива: путь от пляжа, сдвиг вбок
)
	local f = Instance.new("Folder")
	f.Name = "SeaProps"
	f.Parent = folder
	local bright = { RED, YELLOW, c(60, 140, 230), c(60, 200, 110), ORANGE, PINK, c(150, 90, 220) }
	local function pick(): Color3
		return bright[rng:NextInteger(1, #bright)]
	end
	local function beach(x: number, z: number, turn: number): CFrame
		return CFrame.new(x, groundAt(x, z), z) * CFrame.Angles(0, turn, 0)
	end

	-- Пляж почти пустой: два места отдыха, один замок с ведёрком и два краба. Всё твёрдое.
	for _, x in { -50, 60 } do
		local at = beach(x, -19, 0)
		sunSpot(f, at)
	end
	local castle = beach(-50, -13, 0.5)
	sandCastle(f, castle)
	solid(f, Vector3.new(6.4, 4.4, 6.2), castle)
	local bucket = beach(-44, -16, 0.9)
	sandBucket(f, bucket, RED)
	solid(f, Vector3.new(1.8, 2, 1.8), bucket)
	for _, spot in { { -22, -7, 0.6 }, { 56, -7, 2.6 } } do
		local at = beach(spot[1], spot[2], spot[3])
		crab(f, at)
		solid(f, Vector3.new(2.6, 1.1, 1.6), at)
	end

	-- На воде у пирса — по одной яркой вещи, далеко друг от друга и не на пути крючка.
	flamingo(f, CFrame.new(-34, 0, 44) * yaw())
	swimRing(f, CFrame.new(30, 0, 40) * yaw(), pick())
	dogKayak(f, CFrame.new(52, 0, 70) * yaw())
	beachBall(f, CFrame.new(-54, 0, 66) * yaw())
	swimRing(f, CFrame.new(-40, 0, 104) * yaw(), pick())
	flamingo(f, CFrame.new(44, 0, 100) * yaw())
	for _, x in { -70, 70 } do
		buoy(f, CFrame.new(x, 0, 92))
	end
	-- Рыбацкое хозяйство по бокам пирса: справа лодка, слева ловушки.
	mooring(f, CFrame.new(29, 0, 14) * CFrame.Angles(0, -0.25, 0))
	small(f, "lobster_pots", CFrame.new(-27, 0, 17) * CFrame.Angles(0, 0.5, 0), 0.14)
	small(f, "sea_crates", CFrame.new(-48, 0, 28) * CFrame.Angles(0, 0.9, 0), 0.2)
	for i, spot in { { -25, 58 }, { 48, 34 } } do
		local at = CFrame.new(spot[1], 0.02, spot[2]) * CFrame.Angles(0, i * 1.9, 0)
		small(f, "weed_mat", at, 0.07, 0.85 + (i % 3) * 0.2)
	end
	-- Сваи пирса спереди и сбоку: на них тоже садятся птицы. Верх сваи — y = 3.4 (Game/World).
	for _, spot in { { -12, 26.45 }, { 12, 26.45 }, { -18.45, 15 }, { 18.45, 15 } } do
		perch(f, CFrame.new(spot[1], 3.42, spot[2]))
	end

	firm(f) -- всё, до чего можно доплыть, твёрдое
	-- Дальше по заливу до поворота: путь от пляжа, сдвиг вбок, разворот. За поворотом не видно,
	-- туда ничего не ставим.
	local function at(s: number, side: number, turn: number): CFrame
		return CFrame.new(bayAt(s, side)) * CFrame.Angles(0, turn, 0)
	end
	-- Первый гидроцикл кружит слева от каменной иглы, второй — за ней.
	jetSki(f, {
		center = Vector3.new(-48, 0, 178),
		wide = 30,
		deep = 22,
		speed = 24,
		bank = 0.8,
		pitch = 0.07,
		wake = 3,
	}, pick())
	lifeRaft(f, at(200, -66, 0.3))
	jetSki(f, {
		center = bayAt(240, 12),
		wide = 24,
		deep = 26,
		speed = -21,
		bank = 0.8,
		pitch = 0.07,
		wake = 3,
	}, pick())
	sunkenWing(f, at(262, -58, 0.7))
	yacht(f, at(290, 52, 2.1))
	pirateShip(f, {
		center = bayAt(345, -14),
		wide = 44,
		deep = 30,
		speed = 6,
		bank = -0.5,
		wake = 20,
	})
	containerShip(f, at(505, 10, 1.62))

	-- Небо. Скалы по бокам залива до 100 студов, игла и арка — до 65: пути выше них.
	helicopter(f, {
		center = Vector3.new(-6, 72, 122),
		wide = 70,
		deep = 78,
		speed = 32,
		lift = 5,
		bank = 1,
		pitch = -0.12,
	})
	blimp(f, {
		center = Vector3.new(-26, 98, 178),
		wide = 52,
		deep = 40,
		speed = -8,
		lift = 3,
		bank = 0.4,
	})
	seaplane(f, {
		center = Vector3.new(0, 126, 120),
		wide = 165,
		deep = 125,
		speed = 50,
		lift = 7,
		bank = 1,
	})
	-- Опорную точку записываем явно: клиент берёт её сразу, не дожидаясь всех деталей.
	for _, inst in f:GetChildren() do
		if inst:IsA("Model") then
			inst.WorldPivot = inst:GetPivot()
		end
	end
end

-- Нефтяная платформа и авианосец в залив не помещаются: ждут мира с открытым морем.
SeaProps.OpenSea = { oilRig = oilRig, carrier = carrier }

return SeaProps
