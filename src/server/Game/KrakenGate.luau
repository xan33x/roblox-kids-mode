--!strict
-- Ворота Кракена, первый прототип (раздел «Ворота Кракена» дизайн-документа): круглый люк
-- из толстого стекла в полу между пирсом и аквариумами. Под стеклом тёмный колодец.
-- Щупальца, глаз и трещины рисует клиент (Controllers/Kraken); сервер ведёт только время
-- (Systems/Kraken). Колодец в рельефе вырезает Game/Bay. Обод — одна модель nature_rim
-- (art/harbor/nature.py): у стекла вровень с ним, наружу пологий скат ниже земли, шагать некуда.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)

local KrakenGate = {}

local H = Config.Harbor
local K = H.Kraken
local M = Enum.Material
local DEPTH = 30

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function part(model: Instance, props: { [string]: any }): BasePart
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = model
	return p
end

-- Плоский круг: верх на высоте top.
local function disc(model: Instance, top: number, height: number, radius: number, props: any)
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, radius * 2, radius * 2)
	props.CFrame = CFrame.new(K.X, top - height / 2, K.Z) * CFrame.Angles(0, 0, math.pi / 2)
	return part(model, props)
end

function KrakenGate.build(folder: Instance): Model
	local model = Instance.new("Model")
	model.Name = "KrakenGate"
	local center = CFrame.new(K.X, 0, K.Z)
	local top = H.LandHeight + 0.35
	local steel, brass, stone = rgb(58, 66, 78), rgb(196, 152, 74), rgb(120, 122, 126)

	-- Стенки колодца: чем глубже, тем темнее, поэтому кажется бездонным.
	local sides = 28
	for ring = 0, 2 do
		local tall = DEPTH / 3
		local shade = rgb(30, 50, 60):Lerp(rgb(4, 8, 14), ring / 2)
		for i = 1, sides do
			local a = i / sides * math.pi * 2
			part(model, {
				Name = "Well",
				Size = Vector3.new(2 * (K.Radius + 1) * math.tan(math.pi / sides) + 0.1, tall, 1),
				CFrame = center
					* CFrame.Angles(0, a, 0)
					* CFrame.new(0, top - 0.6 - tall * (ring + 0.5), K.Radius + 0.9),
				Color = shade,
				Material = M.Slate,
				CastShadow = false,
			})
		end
	end
	disc(model, top - DEPTH + 0.5, 1, K.Radius + 1, {
		Name = "WellFloor",
		Color = rgb(3, 6, 12),
		Material = M.SmoothPlastic,
	})
	-- Тусклый свет из глубины: на его фоне видны тени щупалец.
	local glow = disc(model, top - DEPTH + 1, 0.4, K.Radius * 0.72, {
		Name = "DeepGlow",
		Color = rgb(14, 74, 92),
		Material = M.Neon,
		CanCollide = false,
	})
	local light = Instance.new("PointLight")
	light.Name = "DeepLight"
	light.Color = rgb(60, 190, 210)
	light.Range = 34
	light.Brightness = 1.4
	light.Parent = glow

	-- Обод. По нему ходят, поэтому детали складываются в гладкий конус: полка вровень со стеклом
	-- и скат на 0,35 ниже земли. С моделью детали невидимы, без неё это и есть обод.
	local skin = Skins.place("nature_rim", CFrame.new(K.X, top, K.Z), model)
	local flat, out, drop = K.Radius + 2.3, K.Radius + 9.6, 0.65
	local slope = math.atan(drop / (out - flat))
	local long = (out - flat) / math.cos(slope)
	local rim = 36
	for i = 1, rim do
		local at = center * CFrame.Angles(0, i / rim * math.pi * 2, 0)
		local steelRing = part(model, {
			Name = "RimSteel",
			Size = Vector3.new(2 * flat * math.tan(math.pi / rim) + 0.05, 1.4, 2.7),
			CFrame = at * CFrame.new(0, top + 0.03 - 0.7, flat - 1.35),
			Color = steel,
			Material = M.DiamondPlate,
		})
		local stoneRing = part(model, {
			Name = "RimStone",
			Size = Vector3.new(2 * out * math.tan(math.pi / rim) + 0.05, 2.4, long),
			CFrame = at
				* CFrame.new(0, top + 0.03, flat)
				* CFrame.Angles(slope, 0, 0)
				* CFrame.new(0, -1.2, long / 2),
			Color = stone:Lerp(rgb(150, 146, 138), (i * 7 % 5) / 5),
			Material = M.Slate,
		})
		if skin then
			Skins.hide(steelRing)
			Skins.hide(stoneRing)
		elseif i % 3 == 0 then
			part(model, {
				Name = "Bolt",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 0.5,
				CFrame = at * CFrame.new(0, top, flat - 1.1),
				Color = brass,
				Material = M.Metal,
				CanCollide = false,
			})
		end
	end
	-- Восемь светящихся стёкол в оправах модели.
	for i = 1, 8 do
		local a = (i - 0.5) / 8 * math.pi * 2
		local r = K.Radius + 3.8
		part(model, {
			Name = "RimLamp",
			Size = Vector3.new(0.5, 0.2, 1.84),
			CFrame = center
				* CFrame.Angles(0, -a, 0)
				* CFrame.new(r, top + 0.03 - (r - flat) * drop / (out - flat) + 0.11, 0),
			Color = rgb(90, 230, 255),
			Material = M.Neon,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end

	-- Стекло: по нему ходят. Сквозь Material.Glass видно только непрозрачное — всё, что под ним,
	-- непрозрачное и есть.
	disc(model, top, 0.8, K.Radius, {
		Name = "Glass",
		Color = rgb(150, 225, 235),
		Material = M.Glass,
		Transparency = 0.55,
		CastShadow = false,
	})
	-- Створки: зубчатый шов посередине и рёбра жёсткости.
	local teeth = 14
	for i = 1, teeth do
		local x = -K.Radius + (i - 0.5) * K.Radius * 2 / teeth
		part(model, {
			Name = "Seam",
			Size = Vector3.new(K.Radius * 2 / teeth + 0.5, 0.3, 0.7),
			CFrame = center
				* CFrame.new(x, top + 0.04, if i % 2 == 0 then 0.55 else -0.55)
				* CFrame.Angles(0, if i % 2 == 0 then 0.65 else -0.65, 0),
			Color = steel,
			Material = M.Metal,
			CanCollide = false,
		})
	end
	for i = 0, 5 do
		local a = math.rad(30 + i * 60)
		part(model, {
			Name = "Rib",
			Size = Vector3.new(0.7, 0.3, K.Radius - 3),
			CFrame = center
				* CFrame.Angles(0, a, 0)
				* CFrame.new(0, top + 0.02, (K.Radius + 3) / 2),
			Color = steel,
			Material = M.Metal,
			CanCollide = false,
		})
	end
	disc(model, top + 0.22, 0.4, 3, {
		Name = "Lock",
		Color = brass,
		Material = M.Metal,
		CanCollide = false,
	})

	-- Таймер над люком: виден с пирса и от аквариумов.
	local anchor = part(model, {
		Name = "Clock",
		Size = Vector3.one,
		CFrame = center * CFrame.new(0, top + 9, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	})
	local gui = Instance.new("BillboardGui")
	gui.Name = "ClockGui"
	gui.Size = UDim2.fromScale(15, 4.6)
	gui.MaxDistance = 190
	gui.Parent = anchor
	local label = Instance.new("TextLabel")
	label.Name = "Time"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
	label.TextScaled = true
	label.TextColor3 = rgb(150, 240, 255)
	label.TextStrokeTransparency = 0.1
	label.Text = "🐙 KRAKEN\n5:00"
	label.Parent = gui

	model.Parent = folder
	return model
end

return KrakenGate
