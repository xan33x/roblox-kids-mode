--!strict
-- Ворота Кракена (раздел 3.7 дизайн-документа): круглый люк из толстого стекла в полу между
-- пирсом и аквариумами. Под стеклом мутная тёмная вода: здесь стенки и дно, а слои мути, ил,
-- конденсат, самого Кракена и бой рисует клиент (client/KrakenWater, Controllers/Kraken).
-- Время, здоровье и награды ведёт Systems/Kraken. Колодец в рельефе вырезает Game/Bay. Обод —
-- одна модель nature_rim (art/harbor/nature.py): у стекла вровень с ним, наружу пологий скат.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)

local KrakenGate = {}

local H = Config.Harbor
local K = H.Kraken
local M = Enum.Material
local DEPTH = 15 -- глубже сквозь муть всё равно ничего не видно; Кракен прячется под дном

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

	-- Стенки колодца и дно цвета самой мути: края и глубины не видно, вода кажется бездонной.
	local sides = 28
	for ring = 0, 1 do
		local tall = DEPTH / 2
		for i = 1, sides do
			local a = i / sides * math.pi * 2
			part(model, {
				Name = "Well",
				Size = Vector3.new(2 * (K.Radius + 1) * math.tan(math.pi / sides) + 0.1, tall, 1),
				CFrame = center
					* CFrame.Angles(0, a, 0)
					* CFrame.new(0, top - 0.6 - tall * (ring + 0.5), K.Radius + 0.9),
				Color = rgb(13, 34, 38):Lerp(rgb(5, 15, 20), ring),
				Material = M.SmoothPlastic,
				CastShadow = false,
			})
		end
	end
	disc(model, top - DEPTH + 0.5, 1, K.Radius + 1, {
		Name = "WellFloor",
		Color = rgb(4, 14, 19),
		Material = M.SmoothPlastic,
		CastShadow = false,
	})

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

	-- Стекло: по нему ходят. Не Material.Glass: сквозь него не видно прозрачного, а муть под
	-- стеклом — это прозрачные слои.
	disc(model, top, 0.8, K.Radius, {
		Name = "Glass",
		Color = rgb(150, 214, 222),
		Material = M.SmoothPlastic,
		Transparency = 0.86,
		Reflectance = 0.1,
		CastShadow = false,
	})
	-- Пока Кракен снаружи, внутрь люка не войти (включает Systems/Kraken).
	disc(model, top + 16, 16, K.Radius + 1.2, {
		Name = "Fence",
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	})
	-- Крышка люка: шесть стальных балок с латунными кантами сходятся к замку. При прорыве клиент
	-- разбрасывает их вместе со стеклом, поэтому всё лежит в Hatch.
	local hatch = Instance.new("Folder")
	hatch.Name = "Hatch"
	hatch.Parent = model
	local navy, gold = rgb(36, 54, 108), rgb(222, 170, 62)
	local function plate(name: string, frame: CFrame, size: Vector3, color: Color3): BasePart
		return part(hatch, {
			Name = name,
			Size = size,
			CFrame = frame,
			Color = color,
			Material = M.Metal,
			CanCollide = false,
			CanQuery = false,
			CastShadow = false,
		})
	end
	local function cap(
		name: string,
		up: number,
		tall: number,
		radius: number,
		color: Color3
	): BasePart
		local lid = plate(
			name,
			CFrame.new(K.X, top + up - tall / 2, K.Z) * CFrame.Angles(0, 0, math.pi / 2),
			Vector3.new(tall, radius * 2, radius * 2),
			color
		) :: Part
		lid.Shape = Enum.PartType.Cylinder
		return lid
	end
	local inner, outer = 2.3, K.Radius + 0.4
	for i = 1, 6 do
		local beam = center
			* CFrame.Angles(0, math.rad(i * 60), 0)
			* CFrame.new(0, top, (inner + outer) / 2)
		plate("Beam", beam * CFrame.new(0, 0.12, 0), Vector3.new(0.9, 0.3, outer - inner), navy)
		for _, side in { -1, 1 } do
			plate(
				"Edge",
				beam * CFrame.new(side * 0.52, 0.14, 0),
				Vector3.new(0.18, 0.38, outer - inner),
				gold
			)
		end
		for k = -1, 1 do
			local bolt = plate(
				"Bolt",
				beam * CFrame.new(0, 0.3, k * 4.2) * CFrame.Angles(0, 0, math.pi / 2),
				Vector3.new(0.22, 0.5, 0.5),
				gold
			) :: Part
			bolt.Shape = Enum.PartType.Cylinder
		end
	end
	cap("Lock", 0.42, 0.5, 2.9, gold)
	cap("Lock", 0.52, 0.5, 2.45, navy)
	cap("Lock", 0.64, 0.5, 1.5, gold)
	-- Лампа замка: спокойно — бирюзовая, перед прорывом краснеет (Controllers/Kraken).
	cap("LockLamp", 0.72, 0.5, 1.12, rgb(90, 230, 255)).Material = M.Neon
	for i = 1, 6 do
		local bolt = plate(
			"Bolt",
			center
				* CFrame.Angles(0, math.rad(i * 60 + 30), 0)
				* CFrame.new(0, top + 0.56, 1.98)
				* CFrame.Angles(0, 0, math.pi / 2),
			Vector3.new(0.2, 0.42, 0.42),
			gold
		) :: Part
		bolt.Shape = Enum.PartType.Cylinder
	end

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
