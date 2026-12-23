--!strict
-- Вход на причал (набросок, раздел 3.8): белая с красным деревянная арка с цветной надписью,
-- бочка с удочками у воды и киоск снастей с торговцем. Киоск открывает магазин удочек
-- (ProximityPrompt «ShopPrompt», его ловит Controllers/ShopUi).
-- Это черновой вид для ориентира: размеры и места менять здесь, детали дорабатывать потом.
-- Модели — art/harbor/waterfront.py, ставятся вместо набросков (Shared/Skins). TODO: фото в рамке.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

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
local function sign(board: BasePart, face: Enum.NormalId, text: string, colors: { Color3 }?)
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

-- Тёплый свет подвесного фонарика модели.
local function glow(m: Model, at: CFrame)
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
	lamp.CastShadow = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 205, 130)
	light.Range = 11
	light.Brightness = 1.1
	light.Shadows = false
	light.Parent = lamp
	lamp.Parent = m
end

-- Арка ----------------------------------------------------------------------------------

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
-- at: центр пола; −Z (LookVector) смотрит на покупателя.

local function kiosk(folder: Instance, at: CFrame)
	local m = Instance.new("Model")
	m.Name = "TackleShop"
	m.Parent = folder
	local W, D, Hh = 10, 7, 8
	box(
		m,
		at * CFrame.new(0, 0.25, 0),
		Vector3.new(W, 0.5, D),
		OAK:Lerp(Color3.new(0.5, 0.4, 0.3), 0.3),
		Enum.Material.WoodPlanks,
		"Floor"
	)
	box(
		m,
		at * CFrame.new(0, Hh / 2, D / 2 - 0.25),
		Vector3.new(W, Hh, 0.5),
		OAK,
		Enum.Material.WoodPlanks,
		"BackWall"
	)
	for _, s in { -1, 1 } do
		box(
			m,
			at * CFrame.new(s * (W / 2 - 0.25), Hh / 2, 0),
			Vector3.new(0.5, Hh, D),
			OAK,
			Enum.Material.WoodPlanks,
			"SideWall"
		)
		box(
			m,
			at * CFrame.new(s * (W / 2 - 0.25), Hh / 2, -D / 2),
			Vector3.new(0.7, Hh, 0.7),
			RED,
			Enum.Material.WoodPlanks,
			"Corner"
		)
	end
	-- Прилавок спереди.
	local counter = box(
		m,
		at * CFrame.new(0, 1.9, -D / 2 + 1),
		Vector3.new(W - 1, 3.3, 1.2),
		OAK,
		Enum.Material.WoodPlanks,
		"Counter"
	)
	box(
		m,
		at * CFrame.new(0, 3.65, -D / 2 + 1),
		Vector3.new(W - 0.6, 0.25, 1.6),
		RED,
		Enum.Material.WoodPlanks,
		"CounterTop"
	)
	-- Крыша и полосатый навес.
	box(
		m,
		at * CFrame.new(0, Hh + 0.3, 0),
		Vector3.new(W + 1, 0.6, D + 1),
		OAK,
		Enum.Material.WoodPlanks,
		"Roof"
	)
	for i = 0, 7 do
		local x = -W / 2 - 0.25 + (i + 0.5) * (W + 0.5) / 8
		new(m, {
			Name = "Awning",
			Size = Vector3.new((W + 0.5) / 8, 0.3, 2.6),
			CFrame = at * CFrame.new(x, Hh - 0.4, -D / 2 - 1.1) * CFrame.Angles(-0.35, 0, 0),
			Color = if i % 2 == 0 then RED else WHITE,
			Material = Enum.Material.Fabric,
			CanCollide = false,
		})
	end
	-- Табличка на крыше.
	local board = box(
		m,
		at * CFrame.new(0, Hh + 2.2, -D / 2 + 1),
		Vector3.new(W - 1, 2.6, 0.4),
		WHITE,
		Enum.Material.WoodPlanks,
		"ShopSign"
	)
	box(
		m,
		at * CFrame.new(0, Hh + 2.2, -D / 2 + 1.05),
		Vector3.new(W - 0.5, 3.1, 0.3),
		RED,
		Enum.Material.WoodPlanks,
		"ShopSignFrame"
	)
	sign(board, Enum.NormalId.Front, "TACKLE SHOP", nil)

	-- Задняя стена: удочки, полка с улучшениями, рыба на табличке, рамка для фото.
	local wallZ = D / 2 - 0.55
	for i = 0, 4 do
		local x = -W / 2 + 1.2 + i * 0.55
		cyl(
			m,
			at * CFrame.new(x, 3.8, wallZ),
			6,
			0.16,
			Color3.fromRGB(70 + i * 20, 50, 40),
			Enum.Material.Wood,
			"WallRod"
		)
		box(
			m,
			at * CFrame.new(x, 2, wallZ - 0.2),
			Vector3.new(0.3, 0.3, 0.3),
			Color3.fromRGB(190, 190, 200),
			Enum.Material.Metal,
			"WallReel"
		)
	end
	box(
		m,
		at * CFrame.new(1.8, 3.2, wallZ - 0.2),
		Vector3.new(4, 0.25, 0.8),
		OAK:Lerp(Color3.new(0.4, 0.3, 0.2), 0.4),
		Enum.Material.WoodPlanks,
		"Shelf"
	)
	-- Катушки лески и банки с наживкой.
	for i, color in
		{
			Color3.fromRGB(60, 160, 230),
			Color3.fromRGB(240, 200, 30),
			Color3.fromRGB(200, 90, 50),
			Color3.fromRGB(150, 80, 210),
		}
	do
		cyl(
			m,
			at * CFrame.new(0.4 + (i - 1) * 0.95, 3.68, wallZ - 0.2),
			0.7,
			0.62,
			color,
			nil,
			"Tackle"
		)
	end
	-- Рыба на деревянной табличке (трофей).
	local plaque = at * CFrame.new(1.6, 5.6, wallZ - 0.05)
	box(
		m,
		plaque,
		Vector3.new(2.6, 1.4, 0.15),
		Color3.fromRGB(120, 80, 50),
		Enum.Material.Wood,
		"Plaque"
	)
	local bass = new(m, {
		Name = "TrophyBass",
		Size = Vector3.new(1.8, 0.8, 0.35),
		CFrame = plaque * CFrame.new(0.1, 0, -0.2),
		Color = Color3.fromRGB(95, 140, 70),
		Material = Enum.Material.SmoothPlastic,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = bass
	new(m, {
		Name = "TrophyTail",
		Size = Vector3.new(0.2, 0.8, 0.5),
		CFrame = plaque * CFrame.new(-1, 0, -0.2) * CFrame.Angles(0, math.pi / 2, math.pi / 2),
		Color = Color3.fromRGB(80, 120, 60),
	}, "WedgePart")
	-- Рамка для фото: картинку вставить Decal'ом на PhotoCanvas (лицом в магазин).
	box(
		m,
		at * CFrame.new(3.6, 5.6, wallZ - 0.05),
		Vector3.new(1.6, 1.9, 0.12),
		Color3.fromRGB(60, 40, 30),
		Enum.Material.Wood,
		"PhotoFrame"
	)
	box(
		m,
		at * CFrame.new(3.6, 5.6, wallZ - 0.12),
		Vector3.new(1.25, 1.55, 0.05),
		Color3.fromRGB(250, 248, 240),
		nil,
		"PhotoCanvas"
	)

	if dress(m, "kiosk", at) then
		for _, s in { -1, 1 } do
			glow(m, at * CFrame.new(s * 3.7, 6.65, -4.3))
		end
	end
	merchant(m, at * CFrame.new(-0.5, 0.5, 0.6))

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Shop"
	prompt.ObjectText = "Tackle Shop"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 12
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

-- Ворота во всю ширину пирса: две огромные арки, между ними полосатый навес, гирлянды и толстые
-- тумбы, сверху флаги с рыбой. Издалека видно, куда идти.
local function gateway(folder: Instance, landY: number, deckStartZ: number, deckWidth: number)
	local m = Instance.new("Model")
	m.Name = "Gateway"
	m.Parent = folder
	local DEEP = 9 -- между арками
	local scale = (deckWidth / 2 + 0.6) / 6.8 -- столбы набросочной арки стоят на ±6,8
	for i = 0, 1 do
		local at = CFrame.new(0, landY, deckStartZ - 1.5 + DEEP * i)
		local one = arch(m, at, 12)
		one.WorldPivot = at
		one:ScaleTo(scale)
	end
	local middle = deckStartZ - 1.5 + DEEP / 2
	local side = deckWidth / 2 + 0.6
	local high = landY + 9.8 * scale
	local PLANKS = Enum.Material.WoodPlanks
	for _, s in { -1, 1 } do
		-- Тумбы: белёный камень с красным поясом, столбы арок стоят в них.
		local x = s * (side + 0.3)
		local base = CFrame.new(x, landY, middle)
		box(
			m,
			base * CFrame.new(0, 1.7, 0),
			Vector3.new(4.6, 5, DEEP + 5),
			Color3.fromRGB(206, 198, 184),
			Enum.Material.Limestone,
			"Plinth"
		)
		box(
			m,
			base * CFrame.new(0, 4.5, 0),
			Vector3.new(5.2, 0.7, DEEP + 5.6),
			RED,
			PLANKS,
			"PlinthTop"
		)
		box(
			m,
			base * CFrame.new(0, -0.3, 0),
			Vector3.new(5.2, 1.2, DEEP + 5.6),
			OAK,
			PLANKS,
			"PlinthFoot"
		)
		-- Балка поверху связывает арки в одни ворота, под ней укосины.
		box(
			m,
			CFrame.new(s * side, high, middle),
			Vector3.new(1.5, 1.7, DEEP),
			RED,
			PLANKS,
			"TopBeam"
		)
		for _, e in { -1, 1 } do
			box(
				m,
				CFrame.new(s * side, high - 3.2, middle + e * (DEEP / 2 - 2))
					* CFrame.Angles(e * math.rad(45), 0, 0),
				Vector3.new(0.9, 5.4, 0.9),
				OAK,
				PLANKS,
				"Brace"
			)
		end
		-- Флаг на верхушке: рыба видна с обеих сторон.
		local pole = CFrame.new(s * side, landY + 13.4 * scale, deckStartZ - 1.5)
		cyl(m, pole, 9, 0.5, OAK, Enum.Material.Wood, "FlagPole")
		ball(
			m,
			(pole * CFrame.new(0, 4.7, 0)).Position,
			1.1,
			Color3.fromRGB(255, 205, 70),
			"FlagKnob"
		)
		local cloth = box(
			m,
			pole * CFrame.new(s * 3, 2.4, 0),
			Vector3.new(5.6, 3.6, 0.16),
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
			fish.Image = "rbxassetid://90496710740794" -- наклейка рыбы (art/ui/stickers.py)
			fish.ImageRectOffset = Vector2.new(256, 0)
			fish.ImageRectSize = Vector2.new(256, 256)
			fish.Parent = gui
		end
	end
	-- Навес между арками: полосы ткани провисают к середине.
	local count = math.floor(deckWidth / 3)
	for i = 0, count - 1 do
		local x = -deckWidth / 2 + (i + 0.5) * deckWidth / count
		local sag = 1 - (2 * x / deckWidth) ^ 2
		local strip = box(
			m,
			CFrame.new(x, high + 0.9 - 1.6 * sag, middle)
				* CFrame.Angles(0, 0, 3.2 * x / deckWidth ^ 2 * 3.2),
			Vector3.new(deckWidth / count + 0.25, 0.25, DEEP - 1),
			if i % 2 == 0 then RED else WHITE,
			Enum.Material.Fabric,
			"Canopy"
		)
		strip.CanCollide = false
	end
	-- Гирлянда из цветных лампочек под каждой аркой.
	for i = 0, 1 do
		for k = 0, 16 do
			local u = k / 16 * 2 - 1
			local bulb = ball(
				m,
				Vector3.new(
					u * (side - 1.5),
					high - 1.6 - 2.6 * (1 - u * u),
					deckStartZ - 1.5 + DEEP * i + (if i == 0 then -1.8 else 1.8)
				),
				0.75,
				RAINBOW[k % #RAINBOW + 1],
				"Bulb"
			)
			bulb.Material = Enum.Material.Neon
			bulb.CastShadow = false
		end
	end
end

function Waterfront.build(folder: Instance, landY: number, deckStartZ: number, deckWidth: number)
	local m = Instance.new("Folder")
	m.Name = "Waterfront"
	m.Parent = folder
	gateway(m, landY, deckStartZ, deckWidth)
	-- На ровной земле: ближе к воде берег уже спускается и бочка висела бы в воздухе.
	barrel(m, CFrame.new(-deckWidth / 2 - 5, landY, deckStartZ - 9))
	-- Киоск справа от входа, прилавком к аквариумам (на сушу, −Z).
	local kioskAt = Vector3.new(deckWidth / 2 + 13, landY, deckStartZ - 11)
	kiosk(m, CFrame.lookAt(kioskAt, kioskAt - Vector3.new(0, 0, 1)))
	-- Доска заказов справа от киоска, чуть повёрнута к середине гавани.
	local boardAt = kioskAt + Vector3.new(11.5, 0, -3.5)
	orderBoard(m, CFrame.lookAt(boardAt, boardAt + Vector3.new(-0.3, 0, -1)))
end

return Waterfront
