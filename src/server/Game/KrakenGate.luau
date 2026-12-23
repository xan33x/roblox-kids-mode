--!strict
-- Ворота Кракена, первый прототип (раздел «Ворота Кракена» дизайн-документа): круглый люк
-- из толстого стекла в полу между пирсом и аквариумами. Под стеклом тёмный колодец.
-- Щупальца, глаз и трещины рисует клиент (Controllers/Kraken); сервер ведёт только время
-- (Systems/Kraken). Колодец в рельефе вырезает Game/Bay.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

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

	-- Обод: каменное кольцо, стальной обруч с болтами и восемь фонарей.
	local rim = 40
	for i = 1, rim do
		local a = i / rim * math.pi * 2
		local at = center * CFrame.Angles(0, a, 0)
		part(model, {
			Name = "RimStone",
			Size = Vector3.new(2 * (K.Radius + 7) * math.tan(math.pi / rim) - 0.08, 1.4, 6),
			CFrame = at * CFrame.new(0, top - 0.55, K.Radius + 4.2),
			Color = stone:Lerp(rgb(150, 146, 138), (i * 7 % 5) / 5),
			Material = M.Slate,
		})
		part(model, {
			Name = "RimSteel",
			Size = Vector3.new(2 * (K.Radius + 1.6) * math.tan(math.pi / rim) + 0.05, 1.2, 1.5),
			CFrame = at * CFrame.new(0, top - 0.3, K.Radius + 0.8),
			Color = steel,
			Material = M.DiamondPlate,
		})
		if i % 2 == 0 then
			part(model, {
				Name = "Bolt",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 0.6,
				CFrame = at * CFrame.new(0, top + 0.28, K.Radius + 0.8),
				Color = brass,
				Material = M.Metal,
				CanCollide = false,
			})
		end
		if i % 5 == 0 then
			part(model, {
				Name = "RimLamp",
				Size = Vector3.new(1, 0.5, 0.6),
				CFrame = at * CFrame.new(0, top + 0.1, K.Radius + 2.8),
				Color = rgb(90, 230, 255),
				Material = M.Neon,
				CanCollide = false,
			})
		end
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
