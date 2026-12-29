--!strict
-- Спасательная станция на дальнем гребне и вертолётная площадка (модель — art/harbor/helistation.py).
-- Стоит в 450 студах от пляжа, зайти на неё нельзя: здесь только вид. Стёкла днём тёмные, ночью за
-- ними свет (Kit.nightBulb), красные огни мигают в темноте (тег HeliLight). Сам вертолёт строит и
-- водит клиент — client/Controllers/Helicopter, место площадки он берёт из атрибута Pad.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local Kit = require(script.Parent.Kit)

local HeliStation = {}

-- Середина площадки, верх плиты. Здание смотрит окнами туда, где залив уходит за скалы.
local ACROSS = Vector3.new(0.94, 0, 0.34).Unit
local PAD =
	CFrame.fromMatrix(Vector3.new(128, 90, 484), ACROSS, Vector3.yAxis, ACROSS:Cross(Vector3.yAxis))
local LEFT, RIGHT = 18.5, 52 -- торцы здания
local TOWER = Vector3.new(24, 0, 2.5) -- ось башни управления

local rng = Random.new(78)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local DAY = rgb(34, 58, 74)
-- Neon сам светлее своего цвета: тона берём тёмные, иначе окна белые.
local WARM = { rgb(206, 138, 66), rgb(222, 160, 88), rgb(170, 108, 52), rgb(92, 62, 40) }

function HeliStation.build(folder: Instance)
	local station = Instance.new("Model")
	station.Name = "HeliStation"
	if not Skins.place("helistation", PAD, station) then
		return
	end

	local function pane(size: Vector3, at: CFrame, color: Color3)
		Kit.nightBulb(
			Kit.create("Part", {
				Name = "Pane",
				Size = size,
				CFrame = PAD * at,
				Color = color,
				Material = Enum.Material.SmoothPlastic,
				Reflectance = 0.18,
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Parent = station,
			}),
			DAY
		)
	end
	local function warm(): Color3
		return WARM[rng:NextInteger(1, #WARM)]
	end

	-- Панорамный этаж: стекло наклонено верхом вперёд, комнаты горят по-разному.
	local rooms = 6
	local wide = (RIGHT - LEFT - 0.4) / rooms
	for i = 1, rooms do
		pane(
			Vector3.new(wide, 6.9, 0.2),
			CFrame.new(LEFT + 0.2 + (i - 0.5) * wide, 11.8, -10.55)
				* CFrame.Angles(-math.atan2(2, 6.4), 0, 0),
			warm()
		)
	end
	for _, x in { LEFT + 0.05, RIGHT - 0.05 } do
		pane(Vector3.new(0.2, 6.4, 10), CFrame.new(x, 11.8, -4.8), warm())
	end
	pane(
		Vector3.new(RIGHT - LEFT - 4.6, 3, 0.16),
		CFrame.new((LEFT + RIGHT) / 2, 4.4, -6.82),
		WARM[4]
	)
	-- Башня: восемь стёкол по кругу, книзу сходятся.
	for i = 1, 8 do
		local a = (i - 0.5) / 8 * 2 * math.pi
		local r = 5.45 * math.cos(math.pi / 8)
		pane(
			Vector3.new(4.2, 4.3, 0.16),
			CFrame.new(TOWER + Vector3.new(math.cos(a) * r, 21.5, math.sin(a) * r))
				* CFrame.Angles(0, -a - math.pi / 2, 0)
				* CFrame.Angles(-math.atan2(1.1, 4.4), 0, 0),
			WARM[2]
		)
	end

	-- Красные огни. phase — доля круга мигания: площадка вспыхивает разом, мачта — навстречу ей.
	local function lamp(at: Vector3, size: number, phase: number)
		local part = Kit.ball({
			Name = "Lamp",
			Color = rgb(96, 26, 24),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = station,
		}, PAD * at, size)
		part:SetAttribute("Phase", phase)
		CollectionService:AddTag(part, "HeliLight")
	end
	for i = 0, 7 do
		local a = (i + 0.5) / 8 * 2 * math.pi
		lamp(Vector3.new(math.cos(a) * 17, 0.7, math.sin(a) * 17), 1.3, 0)
	end
	lamp(TOWER + Vector3.new(0, 40.3, 0), 1.3, 0.5)
	lamp(Vector3.new(RIGHT + 1.4, 17.6, -12.2), 1, 0.5)
	lamp(Vector3.new(LEFT - 1.2, 17.6, -12.2), 1, 0.5)

	station.WorldPivot = PAD
	station:SetAttribute("Pad", PAD)
	station.Parent = folder
	CollectionService:AddTag(station, "HeliStation")
end

return HeliStation
