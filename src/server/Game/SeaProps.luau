--!strict
-- Декор моря и пляжа. Ставятся модели из art/harbor (beach.py, ships.py), если они
-- загружены (Shared/Skins), иначе эскизы из деталей:
--   пляж (z < 0): песочные замки, вёдра с песком, детские формочки, лопатки, крабы, камушки;
--   близко (z 35–140, куда долетают первые забросы): надувные круги, фламинго, буйки,
--   собачка на каяке, мяч;
--   далеко (z 150–900): яхты, контейнеровозы, пиратские корабли, гидроциклы с ездоками,
--   спасательные плоты с вещами, нефтяные платформы, авианосец с истребителями,
--   торчащие крылья затонувших самолётов, вертолёты и самолёты в небе.
-- Плавающее помечено тегом SeaBob (качается), винты — тегом SeaSpin (Controllers/SeaProps).
-- Раскладка постоянная (свой seed), чтобы у всех игроков одинаково.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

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

local function mold(f: Instance, at: CFrame, shape: string, color: Color3)
	local m = model(f, "Mold")
	if skinned(m, "starfish", at) then
		return
	end
	if shape == "star" then
		for i = 0, 4 do
			p(
				m,
				"B",
				Vector3.new(0.5, 0.35, 1.1),
				at * CFrame.Angles(0, i / 5 * math.pi * 2, 0) * CFrame.new(0, 0.2, -0.55),
				color
			)
		end
	elseif shape == "heart" then
		p(m, "S", Vector3.new(0.9, 0.4, 0.9), at * CFrame.new(-0.3, 0.2, -0.2), color)
		p(m, "S", Vector3.new(0.9, 0.4, 0.9), at * CFrame.new(0.3, 0.2, -0.2), color)
		p(
			m,
			"B",
			Vector3.new(0.9, 0.38, 0.9),
			at * CFrame.new(0, 0.2, 0.25) * CFrame.Angles(0, math.pi / 4, 0),
			color
		)
	else -- рыбка
		p(m, "S", Vector3.new(1.2, 0.4, 0.7), at * CFrame.new(0, 0.2, 0), color)
		p(
			m,
			"W",
			Vector3.new(0.4, 0.4, 0.6),
			at * CFrame.new(-0.75, 0.2, 0) * CFrame.Angles(0, math.pi / 2, 0),
			color
		)
	end
end

local function shovel(f: Instance, at: CFrame, color: Color3)
	local m = model(f, "Shovel")
	local lie = at
		* CFrame.new(0, 0.15, 0)
		* CFrame.Angles(0, 0, math.pi / 2)
		* CFrame.Angles(0, 0, math.pi / 2)
	p(m, "B", Vector3.new(0.2, 2, 0.2), lie * CFrame.new(0, 1, 0), color)
	p(m, "B", Vector3.new(0.9, 0.9, 0.12), lie * CFrame.new(0, -0.4, 0), color)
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

local function rock(f: Instance, at: CFrame)
	local m = model(f, "Rock")
	local s = rng:NextNumber(0.6, 1.6)
	if skinned(m, "rock", at, 0.24 * s) then
		return
	end
	p(
		m,
		"S",
		Vector3.new(1.4 * s, 0.8 * s, 1.1 * s),
		at * CFrame.new(0, 0.25 * s, 0),
		c(140, 135, 130),
		M.Slate
	)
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
	end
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

local function pirateShip(f: Instance, at: CFrame)
	local m = model(f, "PirateShip", "SeaBob", 0.6)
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

local function jetSki(f: Instance, at: CFrame, color: Color3)
	local m = model(f, "JetSki", "SeaBob", 0.4)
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

local function helicopter(f: Instance, at: CFrame)
	local m = model(f, "Helicopter", "SeaBob", 2)
	if skinned(m, "helicopter", at) then
		local spin = model(m, "Rotor", "SeaSpin", 0)
		spin:SetAttribute("Speed", 14)
		skinned(spin, "helicopter_rotor", at * CFrame.new(0, 3.3, 0.6))
		return
	end
	p(m, "S", Vector3.new(6, 5, 9), at, RED)
	p(m, "B", Vector3.new(5.6, 2.4, 3), at * CFrame.new(0, 0.6, -3.2), c(60, 140, 220), M.Glass)
	p(m, "B", Vector3.new(1, 1, 10), at * CFrame.new(0, 0.8, 9), RED)
	p(m, "B", Vector3.new(0.3, 3, 1.4), at * CFrame.new(0, 2, 13.5), RED)
	for _, x in { -2.2, 2.2 } do
		p(m, "B", Vector3.new(0.3, 0.3, 8), at * CFrame.new(x, -3.4, 0), BLACK)
	end
	local rotor = model(m, "Rotor", "SeaSpin", 0)
	rotor:SetAttribute("Speed", 14)
	p(rotor, "B", Vector3.new(22, 0.2, 1), at * CFrame.new(0, 3, 0), BLACK)
	p(rotor, "B", Vector3.new(1, 0.2, 22), at * CFrame.new(0, 3, 0), BLACK)
end

local function plane(f: Instance, at: CFrame, color: Color3)
	local m = model(f, "Plane", "SeaBob", 3)
	if skinned(m, "airplane", at) then
		return
	end
	p(m, "S", Vector3.new(5, 5, 30), at, WHITE)
	p(m, "W", Vector3.new(34, 1, 8), at * CFrame.new(0, -0.5, 1), color)
	p(m, "W", Vector3.new(0.6, 7, 5), at * CFrame.new(0, 4, 13), color)
	p(m, "W", Vector3.new(12, 0.6, 4), at * CFrame.new(0, 0.5, 13), color)
end

-- Раскладка ----------------------------------------------------------------------------

-- Точка в стороне от пирсов и киоска: на пляже по x, z.
local function free(x: number, z: number, sideX: number): boolean
	for _, sx in { 0, -sideX, sideX } do
		if math.abs(x - sx) < 11 then
			return false
		end
	end
	-- Лежаки под зонтами (sunSpot).
	for _, sx in { -104, -62, -36, 36, 62, 104 } do
		if math.abs(x - sx) < 6 and math.abs(z + 20) < 6 then
			return false
		end
	end
	return not (x > 8 and x < 28 and z > -24)
end

function SeaProps.build(
	folder: Instance,
	groundAt: (number, number) -> number, -- высота берега в точке: у воды он уже идёт вниз
	sideX: number
)
	local f = Instance.new("Folder")
	f.Name = "SeaProps"
	f.Parent = folder
	local bright = { RED, YELLOW, c(60, 140, 230), c(60, 200, 110), ORANGE, PINK, c(150, 90, 220) }
	local function pick(): Color3
		return bright[rng:NextInteger(1, #bright)]
	end

	-- Пляж: полоса песка z от -36 до -6.
	local beach: { (CFrame) -> () } = {
		function(at)
			sandCastle(f, at)
		end,
		function(at)
			sandBucket(f, at, pick())
		end,
		function(at)
			mold(f, at, ({ "star", "heart", "fish" })[rng:NextInteger(1, 3)], pick())
		end,
		function(at)
			shovel(f, at, pick())
		end,
		function(at)
			crab(f, at)
		end,
		function(at)
			rock(f, at)
		end,
	}
	local placed = 0
	while placed < 42 do
		local x = rng:NextNumber(-140, 140)
		local z = rng:NextNumber(-36, -6)
		if free(x, z, sideX) then
			placed += 1
			beach[(placed - 1) % #beach + 1](CFrame.new(x, groundAt(x, z), z) * yaw())
		end
	end

	for _, x in { -104, -62, -36, 36, 62, 104 } do
		sunSpot(f, CFrame.new(x, groundAt(x, -20), -20))
	end

	-- Близко: куда долетают первые забросы.
	for i = 1, 26 do
		local at = CFrame.new(rng:NextNumber(-110, 110), 0, rng:NextNumber(36, 140)) * yaw()
		local k = i % 6
		if k == 0 then
			flamingo(f, at)
		elseif k == 1 or k == 2 then
			swimRing(f, at, pick())
		elseif k == 3 then
			buoy(f, at)
		elseif k == 4 then
			beachBall(f, at)
		else
			dogKayak(f, at)
		end
	end

	-- Далеко: чем дальше, тем крупнее. Не прямо на линии заброса — по бокам.
	local function side(min: number, max: number): number
		return (if rng:NextNumber() < 0.5 then -1 else 1) * rng:NextNumber(min, max)
	end
	local far: { { z: number, build: (CFrame) -> () } } = {
		{
			z = 160,
			build = function(at)
				jetSki(f, at, pick())
			end,
		},
		{
			z = 175,
			build = function(at)
				lifeRaft(f, at)
			end,
		},
		{
			z = 190,
			build = function(at)
				jetSki(f, at, pick())
			end,
		},
		{
			z = 210,
			build = function(at)
				yacht(f, at)
			end,
		},
		{
			z = 230,
			build = function(at)
				lifeRaft(f, at)
			end,
		},
		{
			z = 250,
			build = function(at)
				sunkenWing(f, at)
			end,
		},
		{
			z = 270,
			build = function(at)
				yacht(f, at)
			end,
		},
		{
			z = 300,
			build = function(at)
				pirateShip(f, at)
			end,
		},
		{
			z = 330,
			build = function(at)
				jetSki(f, at, pick())
			end,
		},
		{
			z = 360,
			build = function(at)
				containerShip(f, at)
			end,
		},
		{
			z = 400,
			build = function(at)
				sunkenWing(f, at)
			end,
		},
		{
			z = 430,
			build = function(at)
				oilRig(f, at)
			end,
		},
		{
			z = 470,
			build = function(at)
				pirateShip(f, at)
			end,
		},
		{
			z = 520,
			build = function(at)
				lifeRaft(f, at)
			end,
		},
		{
			z = 560,
			build = function(at)
				carrier(f, at)
			end,
		},
		{
			z = 620,
			build = function(at)
				containerShip(f, at)
			end,
		},
		{
			z = 680,
			build = function(at)
				oilRig(f, at)
			end,
		},
		{
			z = 740,
			build = function(at)
				yacht(f, at)
			end,
		},
		{
			z = 800,
			build = function(at)
				sunkenWing(f, at)
			end,
		},
		{
			z = 860,
			build = function(at)
				carrier(f, at)
			end,
		},
	}
	for i, item in far do
		local spread = 30 + item.z * 0.12
		item.build(CFrame.new(side(spread, spread + 70), 0, item.z) * yaw())
		-- В небе: вертолёты и самолёты.
		if i % 4 == 0 then
			helicopter(f, CFrame.new(side(20, 80), rng:NextNumber(35, 60), item.z + 20) * yaw())
		elseif i % 4 == 2 then
			plane(f, CFrame.new(side(0, 120), rng:NextNumber(70, 110), item.z) * yaw(), pick())
		end
	end
end

return SeaProps
