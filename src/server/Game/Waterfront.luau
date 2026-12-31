--!strict
-- Вход на причал (набросок, раздел 3.8): белая с красным деревянная арка с цветной надписью,
-- бочка с удочками у воды и широкий киоск снастей с торговцем. Киоск открывает магазин удочек
-- (ProximityPrompt «ShopPrompt», его ловит Controllers/ShopUi).
-- Это черновой вид для ориентира: размеры и места менять здесь, детали дорабатывать потом.
-- Модели — art/harbor/waterfront.py, ставятся вместо набросков (Shared/Skins). TODO: фото в рамке.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)

local Kit = require(script.Parent.Kit)

local Waterfront = {}

type Props = { [string]: any }

local WHITE = Color3.fromRGB(245, 242, 235)
local RED = Color3.fromRGB(210, 55, 50)
local OAK = Color3.fromRGB(238, 232, 220) -- белёный дуб

local function new(parent: Instance, props: Props, className: string?): BasePart
	local p = Instance.new((className or "Part") :: any) :: BasePart
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

local function box(
	parent: Instance,
	cf: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material?,
	name: string?
): BasePart
	return new(parent, {
		Name = name or "Part",
		CFrame = cf,
		Size = size,
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

-- Вертикальный цилиндр с центром в cf.
local function cyl(
	parent: Instance,
	cf: CFrame,
	h: number,
	d: number,
	color: Color3,
	material: Enum.Material?,
	name: string?
): BasePart
	return new(parent, {
		Name = name or "Part",
		Shape = Enum.PartType.Cylinder,
		CFrame = cf * CFrame.Angles(0, 0, math.pi / 2),
		Size = Vector3.new(h, d, d),
		Color = color,
		Material = material or Enum.Material.SmoothPlastic,
	})
end

local function ball(
	parent: Instance,
	pos: Vector3,
	d: number,
	color: Color3,
	name: string?
): BasePart
	return new(parent, {
		Name = name or "Part",
		Shape = Enum.PartType.Ball,
		CFrame = CFrame.new(pos),
		Size = Vector3.one * d,
		Color = color,
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
	})
end

-- Надпись на табличке: каждая буква своим цветом.
local function sign(
	board: BasePart,
	face: Enum.NormalId,
	text: string,
	colors: { Color3 }?
): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = board
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
	label.TextScaled = true
	label.RichText = colors ~= nil
	label.TextColor3 = RED
	label.TextStrokeColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0
	if colors then
		local out = {}
		local i = 0
		for _, ch in string.split(text, "") do
			if ch == " " then
				table.insert(out, " ")
			else
				i += 1
				local c = colors[(i - 1) % #colors + 1]
				table.insert(out, string.format('<font color="#%s">%s</font>', c:ToHex(), ch))
			end
		end
		label.Text = table.concat(out)
	else
		label.Text = text
	end
	label.Parent = gui
	return label
end

local RAINBOW = {
	Color3.fromRGB(230, 60, 60),
	Color3.fromRGB(255, 150, 30),
	Color3.fromRGB(240, 200, 30),
	Color3.fromRGB(60, 180, 90),
	Color3.fromRGB(40, 140, 230),
	Color3.fromRGB(150, 80, 210),
}

-- Ставит модель (art/harbor/waterfront.py) вместо деталей наброска. Надписи и рамка для фото
-- остаются: SurfaceGui видно и на прозрачной детали. false — модели нет, виден набросок.
local function dress(m: Model, name: string, at: CFrame): boolean
	if not Skins.has(name) then
		return false
	end
	for _, inst in m:GetDescendants() do
		if inst:IsA("BasePart") and not string.find(inst.Name, "^Photo") then
			Skins.hide(inst)
		end
	end
	return Skins.place(name, at, m) ~= nil
end

-- Тёплый свет подвесного фонарика модели. shine = false — только светится сам, без лампы.
local function glow(m: Model, at: CFrame, shine: boolean?, range: number?)
	local lamp = Instance.new("Part")
	lamp.Name = "LanternGlow"
	lamp.Shape = Enum.PartType.Ball
	lamp.Size = Vector3.new(0.36, 0.36, 0.36)
	lamp.CFrame = at
	lamp.Color = Color3.fromRGB(255, 214, 130)
	lamp.Material = Enum.Material.Neon
	lamp.Anchored = true
	lamp.CanCollide = false
	lamp.CanQuery = false
	lamp.CanTouch = false
	lamp.CastShadow = false
	Kit.nightBulb(lamp)
	if shine ~= false then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 176, 96)
		light.Range = range or 14
		light.Brightness = 0.6
		light.Shadows = false -- тени дают только два фонаря у линии заброса (World, buildLamp)
		Kit.nightLight(light)
		light.Parent = lamp
	end
	lamp.Parent = m
end

-- Арка ----------------------------------------------------------------------------------

-- Щупальце вокруг правого столба — твёрдое. Путь тот же, что в модели (waterfront.py, pier_arch).
local function coil(m: Model, at: CFrame)
	local function path(t: number): Vector3
		local a = 0.6 + t * (math.pi * 4 - 1.29)
		local away = 1 + 0.35 * t + 1.6 * (1 - math.min(1, t * 5)) ^ 2
		return Vector3.new(6.8 + math.cos(a) * away, -1.4 + 11 * t ^ 0.92, math.sin(a) * away)
	end
	local pieces = 16
	for i = 1, pieces do
		local from, to = path((i - 1) / pieces), path(i / pieces)
		local thick = 1.15 - 0.45 * i / pieces
		Kit.body(
			m,
			at * CFrame.lookAt((from + to) / 2, to),
			Vector3.new(thick, thick, (to - from).Magnitude + thick * 0.4)
		)
	end
end

local function arch(folder: Instance, at: CFrame, width: number): Model
	local m = Instance.new("Model")
	m.Name = "PierArch"
	m.Parent = folder
	local h = 11
	for _, s in { -1, 1 } do
		local x = s * (width / 2 + 0.8)
		box(
			m,
			at * CFrame.new(x, h / 2, 0),
			Vector3.new(1.2, h, 1.2),
			WHITE,
			Enum.Material.WoodPlanks,
			"Post"
		)
		-- Красные полосы на столбах.
		for y = 1.5, h - 1, 2.5 do
			box(
				m,
				at * CFrame.new(x, y, 0),
				Vector3.new(1.3, 0.5, 1.3),
				RED,
				Enum.Material.WoodPlanks,
				"Stripe"
			)
		end
		ball(m, (at * CFrame.new(x, h + 0.5, 0)).Position, 1.3, RED, "Cap")
	end
	box(
		m,
		at * CFrame.new(0, h - 0.4, 0),
		Vector3.new(width + 3.6, 0.8, 1.4),
		RED,
		Enum.Material.WoodPlanks,
		"Beam"
	)
	local board = box(
		m,
		at * CFrame.new(0, h + 1.8, 0),
		Vector3.new(width + 2, 3, 0.4),
		WHITE,
		Enum.Material.WoodPlanks,
		"Sign"
	)
	box(
		m,
		at * CFrame.new(0, h + 1.8, 0),
		Vector3.new(width + 2.6, 3.6, 0.3),
		RED,
		Enum.Material.WoodPlanks,
		"SignFrame"
	)
	-- Табличка смотрит на сушу (−Z арки) и на море.
	sign(board, Enum.NormalId.Front, "MONSTER PIER", RAINBOW)
	sign(board, Enum.NormalId.Back, "MONSTER PIER", RAINBOW)
	if dress(m, "pier_arch", at) then
		for _, s in { -1, 1 } do
			glow(m, at * CFrame.new(s * 4.2, 9.2, 0))
		end
		coil(m, at)
	end
	return m
end

-- Бочка с удочками ------------------------------------------------------------------------

local function barrel(folder: Instance, at: CFrame)
	local m = Instance.new("Model")
	m.Name = "RodBarrel"
	m.Parent = folder
	cyl(
		m,
		at * CFrame.new(0, 1.4, 0),
		2.8,
		2.4,
		Color3.fromRGB(150, 100, 60),
		Enum.Material.WoodPlanks,
		"Barrel"
	)
	for _, y in { 0.5, 2.3 } do
		cyl(
			m,
			at * CFrame.new(0, y, 0),
			0.25,
			2.55,
			Color3.fromRGB(70, 70, 76),
			Enum.Material.Metal,
			"Hoop"
		)
	end
	local tips = {
		RED,
		Color3.fromRGB(40, 140, 230),
		Color3.fromRGB(240, 200, 30),
		Color3.fromRGB(60, 180, 90),
	}
	for i = 1, 4 do
		local a = i / 4 * math.pi * 2
		local base = at * CFrame.new(math.cos(a) * 0.55, 2.6, math.sin(a) * 0.55)
		local rod = base * CFrame.Angles(math.sin(a) * 0.15, 0, -math.cos(a) * 0.15)
		cyl(
			m,
			rod * CFrame.new(0, 3, 0),
			6,
			0.16,
			Color3.fromRGB(60, 45, 35),
			Enum.Material.Wood,
			"Rod"
		)
		cyl(m, rod * CFrame.new(0, 5.6, 0), 0.8, 0.18, tips[i], nil, "RodTip")
		box(
			m,
			rod * CFrame.new(0.2, 1.2, 0),
			Vector3.new(0.35, 0.35, 0.35),
			Color3.fromRGB(190, 190, 200),
			Enum.Material.Metal,
			"Reel"
		)
	end
	dress(m, "rod_barrel", at)
end

-- Торговец (набросок по art/shop/merchant-ref.png) ----------------------------------------

local function merchant(parent: Instance, at: CFrame)
	local m = Instance.new("Model")
	m.Name = "Merchant"
	m.Parent = parent
	local skin = Color3.fromRGB(235, 180, 140)
	local boots = Color3.fromRGB(70, 95, 55)
	local pants = Color3.fromRGB(110, 90, 60)
	local shirt = Color3.fromRGB(200, 60, 55)
	local vest = Color3.fromRGB(105, 125, 70)
	local khaki = Color3.fromRGB(190, 170, 120)
	local brown = Color3.fromRGB(95, 60, 40)
	for _, s in { -1, 1 } do
		box(m, at * CFrame.new(s * 0.5, 0.6, 0), Vector3.new(0.9, 1.2, 1), boots, nil, "Boot")
		box(m, at * CFrame.new(s * 0.5, 1.9, 0), Vector3.new(0.85, 1.6, 0.85), pants, nil, "Leg")
		box(m, at * CFrame.new(s * 1.45, 3.7, 0), Vector3.new(0.75, 1.9, 0.75), shirt, nil, "Arm")
		box(m, at * CFrame.new(s * 1.45, 2.5, 0), Vector3.new(0.65, 0.6, 0.65), skin, nil, "Hand")
	end
	box(m, at * CFrame.new(0, 3.7, 0), Vector3.new(2.1, 2.2, 1.1), shirt, nil, "Torso")
	-- Жилет с карманами и ремень.
	box(
		m,
		at * CFrame.new(0, 3.75, 0),
		Vector3.new(2.15, 2.0, 1.15),
		vest,
		Enum.Material.Fabric,
		"Vest"
	)
	box(m, at * CFrame.new(0, 3.9, -0.56), Vector3.new(0.5, 2, 0.05), shirt, nil, "VestGap")
	for _, s in { -1, 1 } do
		box(
			m,
			at * CFrame.new(s * 0.6, 3.4, -0.6),
			Vector3.new(0.6, 0.55, 0.08),
			vest:Lerp(Color3.new(0, 0, 0), 0.2),
			Enum.Material.Fabric,
			"Pocket"
		)
	end
	box(
		m,
		at * CFrame.new(0, 2.65, 0),
		Vector3.new(2.2, 0.3, 1.2),
		brown,
		Enum.Material.Leather,
		"Belt"
	)
	ball(m, (at * CFrame.new(0.7, 4.3, -0.62)).Position, 0.3, RED, "Bobber")
	-- Голова, нос, усы, глаза.
	box(m, at * CFrame.new(0, 5.4, 0), Vector3.new(1.4, 1.3, 1.3), skin, nil, "Head")
	ball(m, (at * CFrame.new(0, 5.35, -0.7)).Position, 0.4, skin:Lerp(RED, 0.15), "Nose")
	box(m, at * CFrame.new(0, 5.05, -0.67), Vector3.new(0.9, 0.22, 0.12), brown, nil, "Mustache")
	for _, s in { -1, 1 } do
		ball(
			m,
			(at * CFrame.new(s * 0.32, 5.65, -0.64)).Position,
			0.2,
			Color3.new(0.1, 0.1, 0.1),
			"Eye"
		)
	end
	-- Панама с блёснами.
	cyl(m, at * CFrame.new(0, 6.15, 0), 0.7, 1.5, khaki, Enum.Material.Fabric, "Hat")
	cyl(m, at * CFrame.new(0, 5.85, 0), 0.12, 2.4, khaki, Enum.Material.Fabric, "HatBrim")
	for i, c in { RED, Color3.fromRGB(240, 200, 30), Color3.fromRGB(60, 180, 90) } do
		ball(m, (at * CFrame.new(-0.5 + i * 0.3, 6.2, -0.72)).Position, 0.18, c, "Lure")
	end
	-- Удочки за спиной.
	for _, x in { -0.3, 0.2 } do
		cyl(
			m,
			at * CFrame.new(x, 4.5, 0.7) * CFrame.Angles(0, 0, 0.3),
			6,
			0.12,
			Color3.fromRGB(90, 70, 50),
			Enum.Material.Wood,
			"BackRod"
		)
	end
	dress(m, "merchant", at)
end

-- Киоск снастей -----------------------------------------------------------------------------
-- at: центр пола; −Z (LookVector) смотрит на покупателя. Размеры — как в kiosk() модели:
-- справа от торговца витрина, слева длинный прилавок, снаружи по бокам стойка удочек и ящики.

-- Прежняя модель киоска узкая: пока её не заменили, она на это место не годится — виден набросок.
local function wideKiosk(m: Model, at: CFrame): boolean
	local skin = Skins.place("kiosk", at, m)
	if not skin then
		return false
	end
	local size = skin:GetExtentsSize()
	if size.X < size.Y * 1.3 then
		skin:Destroy()
		return false
	end
	-- Крыша (скат поднимается к вывеске) и верх вывески, измерены по модели.
	for _, spot in { { -6.5, 2.4 }, { 0, 3.2 }, { 6.5, 1.8 } } do
		local x, z = spot[1], spot[2]
		Kit.perch(m, at * CFrame.new(x, 9.85 - 0.163 * z, z), "shop", true)
	end
	Kit.perch(m, at * CFrame.new(0, 12.91, -3.45), "shop")
	return true
end

local function kiosk(folder: Instance, at: CFrame)
	local m = Instance.new("Model")
	m.Name = "TackleShop"
	m.Parent = folder
	local W, D, Hh = 18, 8, 8.6
	local MID = 2.6 -- столб между окнами
	local TEAL = Color3.fromRGB(46, 160, 166)
	local CREAM = Color3.fromRGB(248, 220, 170)
	local DARK = Color3.fromRGB(120, 80, 50)
	local PLANKS = Enum.Material.WoodPlanks
	box(m, at * CFrame.new(0, 0.25, 0), Vector3.new(W, 0.5, D), DARK, PLANKS, "Floor")
	local back = at * CFrame.new(0, Hh / 2, D / 2 - 0.25)
	box(m, back, Vector3.new(W, Hh, 0.5), CREAM, PLANKS, "BackWall")
	for _, s in { -1, 1 } do
		local x = s * (W / 2 - 0.3)
		box(m, at * CFrame.new(x, Hh / 2, 0), Vector3.new(0.5, Hh, D), TEAL, PLANKS, "SideWall")
		for _, z in { -D / 2, D / 2 } do
			local post = at * CFrame.new(x, Hh / 2, z)
			box(m, post, Vector3.new(0.85, Hh, 0.85), RED, PLANKS, "Corner")
		end
	end
	local middle = at * CFrame.new(MID, 6.1, -D / 2 + 0.65)
	box(m, middle, Vector3.new(0.5, 4.8, 0.5), RED, PLANKS, "MiddlePost")
	-- Прилавок во всю ширину.
	local counter = box(
		m,
		at * CFrame.new(0, 1.95, -D / 2 + 0.9),
		Vector3.new(W - 1, 3.3, 1.2),
		OAK,
		PLANKS,
		"Counter"
	)
	local top = at * CFrame.new(0, 3.64, -D / 2 + 0.9)
	box(m, top, Vector3.new(W - 0.6, 0.3, 1.9), RED, PLANKS, "CounterTop")
	-- Крыша и полосатый навес.
	local roof = at * CFrame.new(0, Hh + 0.3, 0)
	box(m, roof, Vector3.new(W + 1, 0.6, D + 1), WHITE, PLANKS, "Roof")
	local stripes = 15
	for i = 0, stripes - 1 do
		local x = ((i + 0.5) / stripes - 0.5) * (W + 1.2)
		new(m, {
			Name = "Awning",
			Size = Vector3.new((W + 1.2) / stripes, 0.25, 2.7),
			CFrame = at * CFrame.new(x, Hh - 0.05, -D / 2 - 0.95) * CFrame.Angles(-0.38, 0, 0),
			Color = if i % 2 == 0 then RED else WHITE,
			Material = Enum.Material.Fabric,
			CanCollide = false,
		})
	end
	-- Вывеска над навесом: доска чуть впереди досок модели, иначе надпись спрячется в них.
	local signAt = at * CFrame.new(0, 11, -3.45)
	local board = box(m, signAt, Vector3.new(15, 2.9, 0.38), WHITE, PLANKS, "ShopSign")
	box(m, signAt, Vector3.new(16, 3.8, 0.3), RED, PLANKS, "ShopSignFrame")
	local title = sign(board, Enum.NormalId.Front, "TACKLE SHOP", nil)
	title.TextColor3 = Color3.fromRGB(226, 40, 46)
	title.TextStrokeTransparency = 1
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.5)
	title.Size = UDim2.fromScale(0.94, 0.92)
	local ink = Instance.new("UIStroke")
	ink.Color = Color3.fromRGB(27, 35, 72)
	ink.Thickness = 5
	ink.LineJoinMode = Enum.LineJoinMode.Round
	ink.Parent = title

	-- Задняя стена: удочки, полка с наживкой, рыба на табличке.
	local wallZ = D / 2 - 0.6
	local PAINTS = {
		RED,
		Color3.fromRGB(60, 160, 230),
		Color3.fromRGB(240, 200, 30),
		Color3.fromRGB(60, 180, 90),
		Color3.fromRGB(150, 80, 210),
	}
	local wood = Enum.Material.Wood
	for i, color in PAINTS do
		cyl(m, at * CFrame.new(-8.5 + i * 0.5, 4.4, wallZ), 7, 0.16, color, wood, "WallRod")
		cyl(m, at * CFrame.new(-1.6 + i * 0.7, 5.2, wallZ - 0.2), 0.7, 0.6, color, nil, "Bait")
	end
	local shelf = at * CFrame.new(0.5, 4.75, wallZ - 0.2)
	box(m, shelf, Vector3.new(3.6, 0.2, 0.9), RED, PLANKS, "Shelf")
	local plaque = at * CFrame.new(0.55, 6.95, wallZ)
	box(m, plaque, Vector3.new(3.5, 1.7, 0.2), DARK, wood, "Plaque")
	local bass = new(m, {
		Name = "TrophyBass",
		Size = Vector3.new(2.4, 1, 0.4),
		CFrame = plaque * CFrame.new(0.2, 0, -0.25),
		Color = Color3.fromRGB(95, 140, 70),
		Material = Enum.Material.SmoothPlastic,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = bass
	-- Витрина ступенями: катушки, леска, поплавки.
	for row = 0, 2 do
		local step = at * CFrame.new(5.65, 3.85 + row, -2.3 + row)
		box(m, step, Vector3.new(5.5, 0.2, 1), OAK, PLANKS, "Shelf")
		for i, color in PAINTS do
			local spot = step * CFrame.new(-3 + i, 0.45, 0)
			if row == 1 then
				cyl(m, spot, 0.75, 0.7, color, nil, "Spool").CanCollide = false
			else
				ball(m, spot.Position, 0.7, color, "Lure")
			end
		end
	end
	-- Рамка для фото: картинку вставить Decal'ом на PhotoCanvas (лицом в магазин).
	local photo = at * CFrame.new(-1.9, 6.95, wallZ)
	box(m, photo, Vector3.new(1.2, 1.5, 0.12), Color3.fromRGB(60, 40, 30), wood, "PhotoFrame")
	box(
		m,
		photo * CFrame.new(0, 0, -0.07),
		Vector3.new(0.95, 1.25, 0.05),
		Color3.fromRGB(250, 248, 240),
		nil,
		"PhotoCanvas"
	)
	-- Снаружи: стойка удочек со стороны ворот, бочка и ящики со стороны доски заказов.
	box(m, at * CFrame.new(-9.8, 2.6, 0.3), Vector3.new(0.8, 5.2, 6.2), DARK, PLANKS, "RodRack")
	cyl(m, at * CFrame.new(10.5, 1.25, -3.1), 2.5, 2.2, OAK, PLANKS, "Barrel")
	box(m, at * CFrame.new(10.5, 0.95, -0.35), Vector3.new(2, 1.9, 2), OAK, PLANKS, "Crate")
	box(m, at * CFrame.new(10.4, 0.8, 2.2), Vector3.new(1.6, 1.6, 1.6), OAK, PLANKS, "Crate")

	if wideKiosk(m, at) then
		for _, inst in m:GetChildren() do
			if inst:IsA("BasePart") and not string.find(inst.Name, "^Photo") then
				Skins.hide(inst)
			end
		end
		-- Лампочки по раме вывески.
		for i = 0, 12 do
			for _, y in { 9.32, 12.68 } do
				local spot = at * CFrame.new(-6.9 + i * 1.15, y, -3.98)
				local bulb = ball(m, spot.Position, 0.36, Color3.fromRGB(210, 140, 60), "Bulb")
				bulb.Material = Enum.Material.Neon
				Kit.nightBulb(bulb, Color3.fromRGB(236, 214, 170))
				bulb.CastShadow = false
				bulb.CanQuery = false
				bulb.CanTouch = false
			end
		end
	end
	for _, x in { -7.4, MID, 7.4 } do
		glow(m, at * CFrame.new(x, 7.3, -5), x ~= MID)
	end
	-- Свет под потолком: товар и торговца видно в тени навеса.
	glow(m, at * CFrame.new(0, 8.2, -1), true, 16)
	merchant(m, at * CFrame.new(-3, 0.5, 0.6))

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Shop"
	prompt.ObjectText = "Tackle Shop"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 13 -- прилавок длинный: ловит и у его краёв
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter
end

-- Доска заказов рядом с киоском. Листки рисует клиент (Controllers/OrdersUi).
-- at: середина низа, −Z смотрит на покупателя.
local function orderBoard(folder: Instance, at: CFrame)
	local m = Instance.new("Model")
	m.Name = "OrderBoard"
	m.Parent = folder
	local panel = box(
		m,
		at * CFrame.new(0, 3.8, 0.1),
		Vector3.new(7.7, 7.6, 0.6),
		OAK,
		Enum.Material.WoodPlanks,
		"Panel"
	)
	local skin = Skins.place("order_board", at, m)
	if skin then
		Kit.perch(m, at * CFrame.new(0, 9.26, 0), "board", true)
		Skins.hide(panel)
		local paper = Color3.fromRGB(255, 244, 214)
		local looks: { [string]: { any } } = {
			Planks = { Color3.fromRGB(202, 148, 92), Enum.Material.Wood },
			Wood = { Color3.fromRGB(128, 84, 50), Enum.Material.Wood },
			Roof = { Color3.fromRGB(214, 58, 52), Enum.Material.SmoothPlastic },
			Rope = { Color3.fromRGB(226, 200, 150), Enum.Material.Fabric },
			Pins = { Color3.fromRGB(235, 40, 60), Enum.Material.SmoothPlastic },
			Sign = { paper, Enum.Material.SmoothPlastic },
			Paper1 = { paper, Enum.Material.SmoothPlastic },
			Paper2 = { paper, Enum.Material.SmoothPlastic },
			Paper3 = { paper, Enum.Material.SmoothPlastic },
		}
		for _, inst in skin:GetDescendants() do
			local look = looks[inst.Name]
			if look and inst:IsA("BasePart") then
				inst.Color, inst.Material = look[1], look[2]
				if inst.Name == "Sign" then
					-- Модель повёрнута при импорте на пол-оборота: лицо — задняя грань.
					sign(inst, Enum.NormalId.Back, "ORDERS", nil)
				end
			end
		end
	else
		sign(panel, Enum.NormalId.Front, "ORDERS", nil)
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "OrdersPrompt"
	prompt.ActionText = "Orders"
	prompt.ObjectText = "Fish Orders"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 11
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
end

-- Табло мировых лидеров (модель — art/harbor/leaderboard.py). Строки рисует клиент
-- (Controllers/Leaderboard) на детали BoardScreen. at: середина низа, −Z смотрит на игроков.
local function leaderboard(folder: Instance, at: CFrame)
	local K = 1.2 -- крупнее модели: строки читают с телефона
	local m = Instance.new("Model")
	m.Name = "Leaderboard"
	m.Parent = folder
	local skin = Skins.place("leaderboard", at, m, K)
	if skin then
		local looks: { [string]: { any } } = {
			Wood = { Color3.fromRGB(128, 84, 50), Enum.Material.Wood },
			Planks = { Color3.fromRGB(202, 148, 92), Enum.Material.Wood },
			Gold = { Color3.fromRGB(255, 196, 40), Enum.Material.SmoothPlastic },
			Rope = { Color3.fromRGB(226, 200, 150), Enum.Material.Fabric },
			Iron = { Color3.fromRGB(52, 66, 92), Enum.Material.SmoothPlastic },
			Screen = { Color3.fromRGB(16, 34, 78), Enum.Material.SmoothPlastic },
			Sign = { Color3.fromRGB(24, 60, 128), Enum.Material.SmoothPlastic },
			Tentacle = { Color3.fromRGB(142, 78, 200), Enum.Material.SmoothPlastic },
			Cream = { Color3.fromRGB(255, 240, 214), Enum.Material.SmoothPlastic },
			Coral = { Color3.fromRGB(255, 104, 84), Enum.Material.SmoothPlastic },
			Waves = { Color3.fromRGB(40, 176, 214), Enum.Material.SmoothPlastic },
		}
		for _, inst in skin:GetDescendants() do
			if inst:IsA("BasePart") then
				local look = looks[inst.Name]
				if look then
					inst.Color, inst.Material = look[1], look[2]
				elseif inst.Name == "Lamps" then
					inst.Material = Enum.Material.Neon
					inst.Color = Color3.fromRGB(255, 214, 120)
					Kit.nightBulb(inst, Color3.fromRGB(255, 226, 140))
				end
			end
		end
		for _, s in { -1, 1 } do
			Kit.perch(m, at * CFrame.new(s * 7.55 * K, 16.25 * K, 0), "leaders", true)
		end
	else
		box(
			m,
			at * CFrame.new(0, 7.6, 0.4),
			Vector3.new(14, 11, 0.8),
			OAK,
			Enum.Material.WoodPlanks
		)
		for _, s in { -1, 1 } do
			cyl(m, at * CFrame.new(s * 7.4, 6.5, 0.4), 14, 1.2, OAK, Enum.Material.Wood, "Post")
		end
	end
	Kit.body(m, at * CFrame.new(0, 7 * K, 0.4 * K), Vector3.new(16.4, 14, 1.6) * K)
	-- Невидимые листы перед доской: у модели лицо развёрнуто импортом, а здесь оно всегда спереди.
	local function pane(name: string, y: number, z: number, size: Vector3): BasePart
		local part = box(
			m,
			at * CFrame.new(0, y * K, z * K),
			size * K,
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic,
			name
		)
		part.Transparency = 1
		part.CanCollide = false
		part.CanQuery = false
		part.CastShadow = false
		return part
	end
	pane("BoardScreen", 7.6, -0.45, Vector3.new(13, 10, 0.05))
	local title = sign(
		pane("BoardSign", 13.93, -1.25, Vector3.new(11, 1.9, 0.05)),
		Enum.NormalId.Front,
		"LEADERBOARD"
	)
	title.TextColor3 = Color3.fromRGB(255, 226, 96)
	title.TextStrokeColor3 = Color3.fromRGB(74, 36, 12)
end

-- Ворота во всю ширину пирса: одна огромная арка с вывеской (владелец, 27.12.2026: раньше арок было две
-- и название повторялось), толстые тумбы, гирлянда, сверху флаги с рыбой. Издалека видно, куда идти.
local function gateway(folder: Instance, landY: number, deckStartZ: number, deckWidth: number)
	local m = Instance.new("Model")
	m.Name = "Gateway"
	m.Parent = folder
	local POST = 6.8 -- столбы набросочной арки стоят на ±6,8
	local side = deckWidth / 2 + 3 -- между тумбами весь настил свободен
	local scale = side / POST
	local z = deckStartZ + 1
	local at = CFrame.new(0, landY, z)
	local one = arch(m, at, 12)
	one.WorldPivot = at
	one:ScaleTo(scale)
	local high = landY + 9.8 * scale
	-- Верх вывески: любимое место птиц. Высота и ровный участок измерены по модели арки.
	for _, x in { -5.6, -3.4, -1.2, 1.2, 3.4 } do
		Kit.perch(m, at * CFrame.new(x * scale, 14.63 * scale, 0), "sign", true)
	end
	local PLANKS = Enum.Material.WoodPlanks
	for _, s in { -1, 1 } do
		-- Тумбы: белёный камень с красным поясом, столбы арки стоят в них.
		local base = CFrame.new(s * (side + 0.2), landY, z)
		box(
			m,
			base * CFrame.new(0, 2, 0),
			Vector3.new(5.6, 5.6, 8.6),
			Color3.fromRGB(206, 198, 184),
			Enum.Material.Limestone,
			"Plinth"
		)
		box(m, base * CFrame.new(0, 5.1, 0), Vector3.new(6.3, 0.8, 9.3), RED, PLANKS, "PlinthTop")
		box(m, base * CFrame.new(0, -0.3, 0), Vector3.new(6.3, 1.2, 9.3), OAK, PLANKS, "PlinthFoot")
		-- Флаг на верхушке: рыба видна с обеих сторон.
		local pole = CFrame.new(s * side, landY + 13.4 * scale, z)
		cyl(m, pole, 10, 0.55, OAK, Enum.Material.Wood, "FlagPole")
		ball(
			m,
			(pole * CFrame.new(0, 5.2, 0)).Position,
			1.2,
			Color3.fromRGB(255, 205, 70),
			"FlagKnob"
		)
		Kit.perch(m, pole * CFrame.new(0, 5.78, 0), "flags")
		local cloth = box(
			m,
			pole * CFrame.new(s * 3.3, 2.7, 0),
			Vector3.new(6.2, 4, 0.16),
			RED,
			Enum.Material.Fabric,
			"Flag"
		)
		cloth.CanCollide = false
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local gui = Instance.new("SurfaceGui")
			gui.Face = face
			gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			gui.PixelsPerStud = 40
			gui.Parent = cloth
			local fish = Instance.new("ImageLabel")
			fish.AnchorPoint = Vector2.new(0.5, 0.5)
			fish.Position = UDim2.fromScale(0.5, 0.5)
			fish.Size = UDim2.fromScale(0.9, 0.9)
			fish.BackgroundTransparency = 1
			fish.ScaleType = Enum.ScaleType.Fit
			fish.Image = "rbxassetid://102290259647555" -- рыба из значков (client/Ui, ICONS)
			fish.ImageRectOffset = Vector2.new(256, 0)
			fish.ImageRectSize = Vector2.new(256, 256)
			fish.Parent = gui
		end
	end
	-- Гирлянда из цветных лампочек под аркой.
	for k = 0, 18 do
		local u = k / 18 * 2 - 1
		local bulb = ball(
			m,
			Vector3.new(u * (side - 2), high - 1.8 - 3 * (1 - u * u), z),
			0.85,
			RAINBOW[k % #RAINBOW + 1],
			"Bulb"
		)
		bulb.Material = Enum.Material.Neon
		bulb.CastShadow = false
		Kit.nightBulb(bulb, bulb.Color:Lerp(Color3.new(1, 1, 1), 0.12))
	end
end

function Waterfront.build(folder: Instance, landY: number, deckStartZ: number, deckWidth: number)
	local m = Instance.new("Folder")
	m.Name = "Waterfront"
	m.Parent = folder
	gateway(m, landY, deckStartZ, deckWidth)
	-- На ровной земле: ближе к воде берег уже спускается и бочка висела бы в воздухе.
	barrel(m, CFrame.new(-deckWidth / 2 - 5, landY, deckStartZ - 9))
	-- Киоск справа от входа, прилавком к аквариумам (на сушу, −Z). Занимает x 23…46: между тумбой
	-- ворот и доской заказов, перед листьями пальмы у x = 44 (World.PALMS).
	local kioskAt = Vector3.new(deckWidth / 2 + 16, landY, deckStartZ - 15.5)
	kiosk(m, CFrame.lookAt(kioskAt, kioskAt - Vector3.new(0, 0, 1)))
	-- Доска заказов справа от киоска, чуть повёрнута к середине гавани.
	local boardAt = kioskAt + Vector3.new(17.8, 0, -3)
	orderBoard(m, CFrame.lookAt(boardAt, boardAt + Vector3.new(-0.3, 0, -1)))
	local B = Config.Harbor.Board
	local topAt = Vector3.new(B.X, landY, B.Z)
	leaderboard(m, CFrame.lookAt(topAt, topAt + Vector3.new(1, 0, -1)))
end

return Waterfront
