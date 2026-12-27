--!strict
-- Ворота Кракена (раздел 3.7 дизайн-документа): круглый люк из толстого стекла в полу между
-- пирсом и аквариумами. Под стеклом мутная тёмная вода: здесь стенки и дно, а слои мути, ил,
-- конденсат, самого Кракена и бой рисует клиент (client/KrakenWater, Controllers/Kraken).
-- Время, здоровье и награды ведёт Systems/Kraken. Колодец в рельефе вырезает Game/Bay. Модели —
-- art/harbor/rim.py: обод из четырёх четвертей den_rim (у стекла вровень с ним, наружу пологий
-- скат под песок), восемь лепестков den_petal и замок den_lock. Лепестки двигает клиент.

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
	local skin: Model? = nil
	for i = 0, 3 do
		local at = CFrame.new(K.X, top, K.Z) * CFrame.Angles(0, -i * math.pi / 2, 0)
		skin = Skins.place("den_rim", at, model)
	end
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

	-- По люку ходят по этому невидимому кругу, а само стекло — в лепестках.
	disc(model, top, 0.8, K.Radius, {
		Name = "Glass",
		Transparency = 1,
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
	-- Крышка люка: восемь лепестков со стеклом сходятся к замку. Лепесток — модель, его ось — +X от
	-- середины люка. При прорыве клиент их разбрасывает, а потом по одному выдвигает из-под обода.
	local hatch = Instance.new("Folder")
	hatch.Name = "Hatch"
	hatch.Parent = model
	local heart = CFrame.new(K.X, top, K.Z)
	local petals = 8
	local half = math.pi / petals
	local reach = K.Radius * math.cos(half)
	local wide = K.Radius * math.sin(half)
	for i = 1, petals do
		local frame = heart * CFrame.Angles(0, -(i - 0.5) / petals * math.pi * 2, 0)
		local petal = Instance.new("Model")
		petal.Name = "Petal" .. i
		petal:SetAttribute("Frame", frame)
		Skins.place("den_petal", frame * CFrame.new(0, -0.02, 0), petal)
		-- Два клина стекла. Не Material.Glass: сквозь него не видно прозрачного, а муть под
		-- стеклом — это прозрачные слои.
		for _, side in { -1, 1 } do
			local pane = Instance.new("WedgePart")
			pane.Name = "Pane"
			pane.Anchored = true
			pane.CanCollide = false
			pane.CanQuery = false
			pane.CanTouch = false
			pane.CastShadow = false
			pane.Size = Vector3.new(0.05, wide, reach)
			pane.CFrame = frame
				* CFrame.fromMatrix(
					Vector3.new(reach / 2, -0.14, side * wide / 2),
					Vector3.new(0, side, 0),
					Vector3.new(0, 0, side),
					Vector3.xAxis
				)
			pane.Color = rgb(150, 214, 222)
			pane.Material = M.SmoothPlastic
			pane.Transparency = 0.86
			pane.Reflectance = 0.1
			pane.Parent = petal
		end
		petal.Parent = hatch
	end
	local lock = Instance.new("Model")
	lock.Name = "Lock"
	lock:SetAttribute("Frame", heart)
	Skins.place("den_lock", heart * CFrame.new(0, 0.12, 0), lock)
	-- Лампа замка: спокойно — бирюзовая, перед прорывом краснеет (Controllers/Kraken).
	disc(lock, top + 0.38, 0.3, 1.27, {
		Name = "LockLamp",
		Color = rgb(90, 230, 255),
		Material = M.Neon,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
	})
	lock.Parent = hatch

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
