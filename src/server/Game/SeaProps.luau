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
--   в небе по очереди, раз в полторы минуты: гидросамолёт с баннером игры и дирижабль. Вертолёт
--   живёт на станции (Game/HeliStation).
-- Двигает всё клиент (Controllers/SeaProps) по тегам: SeaBob — качается на месте, SeaRoute — ходит
-- по кругу, SkyFlight — пролетает над бухтой по расписанию, SkyTow — баннер на тросе за ним,
-- SeaSpin — винт, SeaBlink — мигающий огонь.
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
local function spinner(
	m: Model,
	name: string,
	at: CFrame,
	axis: string,
	speed: number,
	scale: number?
)
	local spin = Instance.new("Model")
	spin.Name = "Rotor"
	if skinned(spin, name, at, scale) then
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
local function perch(m: Instance, at: CFrame, group: string?)
	Kit.perch(m, at, group or "posts")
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

-- Место отдыха: зонт и два лежака. Есть только моделями, эскиза у него нет.
local function sunSpot(f: Instance, at: CFrame)
	if not Skins.has("parasol") or not Skins.has("lounger") then
		return
	end
	local m = model(f, "SunSpot")
	-- Чуть больше модели: под краем купола проходит голова игрока.
	local shade = at * CFrame.Angles(0.08, 0, 0.06)
	Skins.place("parasol", shade, m, 1.16)
	-- Купол твёрдый: конус из трёх дисков, верхний уже нижнего.
	for _, disc in { { 6.45, 7.5, 1 }, { 7.45, 5.4, 1 }, { 8.25, 2.6, 0.8 } } do
		local dome = Kit.body(
			m,
			shade * CFrame.new(0, disc[1], 0) * CFrame.Angles(0, 0, math.pi / 2),
			Vector3.new(disc[3], disc[2], disc[2])
		)
		dome.Shape = Enum.PartType.Cylinder
	end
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
	Kit.body(m, shade * CFrame.new(0, 4, 0), Vector3.new(0.8, 8, 0.8))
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
		perch(m, at * CFrame.new(0, 4.58, 0), "buoys")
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
	-- Борта низкие: на сильной качке вода захлёстывает сиденье.
	local m = model(f, "DogKayak", "SeaBob", 0.08)
	m:SetAttribute("Tilt", 0.5)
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
	-- Качается слабо: настил лодки должен оставаться выше воды.
	local boat = small(
		f,
		"rowing_boat",
		at * CFrame.new(0, 0.12, 4.4) * CFrame.Angles(0, math.pi / 2, 0),
		0.1
	)
	if boat then
		boat:SetAttribute("Tilt", 0.5)
	end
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
	-- Пол почти вровень с морем: на сильной качке его заливает.
	local m = model(f, "LifeRaft", "SeaBob", 0.08)
	m:SetAttribute("Tilt", 0.4)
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

-- Пролёт над бухтой: по прямой от from до to раз в period секунд, со сдвигом offset. Время общее для
-- сервера, поэтому все игроки видят одно и то же. Нос модели — в −Z.
type Flight = {
	from: Vector3,
	to: Vector3,
	speed: number, -- студов в секунду
	offset: number, -- секунды от начала круга
	period: number,
	fore: number, -- где нос и хвост вместе с грузом (по Z): это место обходят птицы
	aft: number,
	girth: number,
	sway: number, -- покачивание: 1 — как у лёгкого самолёта
	scale: number, -- крупнее настоящих размеров: иначе с телефона надписи не прочесть
}

local function fly(m: Model, flight: Flight)
	m:SetAttribute("From", flight.from)
	m:SetAttribute("To", flight.to)
	m:SetAttribute("Speed", flight.speed)
	m:SetAttribute("Offset", flight.offset)
	m:SetAttribute("Period", flight.period)
	m:SetAttribute("Fore", flight.fore)
	m:SetAttribute("Aft", flight.aft)
	m:SetAttribute("Girth", flight.girth)
	m:SetAttribute("Sway", flight.sway)
	CollectionService:AddTag(m, "SkyFlight")
end

-- Гидросамолёт (art/harbor/aircraft.py) тянет на тросе баннер с названием игры (banner.py).
local HOOK = Vector3.new(0, 0.95, 10.3)
local function seaplane(f: Instance, flight: Flight)
	if not Skins.has("plane_body") then
		return
	end
	local m = model(f, "Seaplane")
	local at, k = CFrame.new(flight.from), flight.scale
	anchor(m, at)
	skinned(m, "plane_body", at, k)
	spinner(m, "plane_prop", at * CFrame.new(0, 0.2 * k, -8.35 * k), "Z", 24, k)
	beacon(m, at * CFrame.new(11.6 * k, 2.9 * k, -1.6 * k), c(60, 230, 90), 0.7)
	beacon(m, at * CFrame.new(-11.6 * k, 2.9 * k, -1.6 * k), RED, 0.7)
	local banner = Instance.new("Model")
	banner.Name = "Banner"
	local hook = CFrame.new(HOOK * k)
	if skinned(banner, "plane_banner", at * hook, k) then
		anchor(banner, at * hook)
		banner:SetAttribute("Hook", hook)
		banner.Parent = m
		CollectionService:AddTag(banner, "SkyTow")
	end
	fly(m, flight)
end

local function airship(f: Instance, flight: Flight)
	if not Skins.has("airship_hull") then
		return
	end
	local m = model(f, "Airship")
	local at, k = CFrame.new(flight.from), flight.scale
	anchor(m, at)
	skinned(m, "airship_hull", at, k)
	skinned(m, "airship_cabin", at, k)
	for _, side in { -1, 1 } do
		spinner(m, "airship_prop", at * CFrame.new(side * 5.5 * k, -9.5 * k, 2 * k), "Z", 14, k)
	end
	beacon(m, at * CFrame.new(0, -13.9 * k, -1 * k), RED, 0.8)
	fly(m, flight)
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
		{ Vector3.new(3.6, 0.8, 7.6), Vector3.new(0, -0.05, 0) },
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

	-- Пляж почти пустой: два места отдыха, один замок с ведёрком. Всё твёрдое.
	-- Крабов водит клиент (client/Controllers/Crab).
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
	-- На воде у пирса — по одной яркой вещи, далеко друг от друга и не на пути крючка.
	flamingo(f, CFrame.new(-34, 0, 44) * yaw())
	swimRing(f, CFrame.new(30, 0, 40) * yaw(), pick())
	dogKayak(f, CFrame.new(52, 0.06, 70) * yaw())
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
		local at = CFrame.new(spot[1], 0.12, spot[2]) * CFrame.Angles(0, i * 1.9, 0)
		local mat = small(f, "weed_mat", at, 0.03, 0.85 + (i % 3) * 0.2)
		if mat then
			mat:SetAttribute("Tilt", 0.15) -- при сильном крене края листьев уходят под воду
		end
	end
	-- Сваи пирса у воды: на них тоже садятся птицы (у боковых мешают перила). Верх — y = 3.4 (Game/World).
	for _, x in { -12, -4, 4, 12 } do
		perch(f, CFrame.new(x, 3.42, 26.45))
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
	lifeRaft(f, at(200, -66, 0.3) + Vector3.new(0, 0.3, 0))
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

	-- Небо: из-за скал слева направо и обратно, боком к пляжу. Холмы с деревьями там до 103 студов.
	-- Сначала самолёт, через полторы минуты дирижабль, и снова.
	seaplane(f, {
		from = Vector3.new(600, 140, 217),
		to = Vector3.new(-740, 140, 217),
		speed = 44,
		offset = 0,
		period = 180,
		fore = -11,
		aft = 148,
		girth = 15,
		sway = 1,
		scale = 1.35,
	})
	airship(f, {
		from = Vector3.new(-620, 146, 223),
		to = Vector3.new(620, 146, 223),
		speed = 24,
		offset = 90,
		period = 180,
		fore = -35,
		aft = 35,
		girth = 20,
		sway = 0.35,
		scale = 1.25,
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
