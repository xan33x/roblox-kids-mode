--!strict
-- Удочка из деталей: пробковая рукоять, катушка с ручкой, сужающееся удилище с кольцами.
-- Каждый тир заметно отличается: свой материал, накладки на удилище и живой эффект — искры,
-- снежинки, огонь, пузыри (FX ниже).
-- Одна и та же модель в руке (Systems/Shop), на стойке (Game/World) и в магазине (ShopUi).
-- Рукоять в нуле, кончик смотрит в −Z, катушка снизу. На кончике Attachment «RodTip».
-- Рукоять с катушкой заменяет модель (art/harbor/rods.py), если она загружена; удилище всегда
-- из деталей: оно гнётся. Имена Grip, Blank, Tip и длину читает client/RodBend.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local RodModel = {}

local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Look = {
	handle: string,
	blank: Color3,
	trim: Color3,
	grip: Color3,
	material: Enum.Material,
	glow: Color3?,
}
-- По одному виду на удочку из Config.Rods, цвета — по её названию. handle — модель рукояти.
local LOOKS: { Look } = {
	{
		handle = "rod_bamboo",
		blank = rgb(214, 180, 104),
		trim = rgb(150, 112, 62),
		grip = rgb(134, 92, 54),
		material = M.Wood,
	},
	{
		handle = "rod_driftwood",
		blank = rgb(170, 152, 130),
		trim = rgb(118, 88, 60),
		grip = rgb(120, 82, 54),
		material = M.Wood,
	},
	{
		handle = "rod_copper",
		blank = rgb(208, 120, 74),
		trim = rgb(240, 198, 122),
		grip = rgb(206, 164, 112),
		material = M.Metal,
	},
	{
		handle = "rod_coral",
		blank = rgb(240, 108, 122),
		trim = rgb(255, 228, 218),
		grip = rgb(255, 168, 190),
		material = M.SmoothPlastic,
	},
	{
		handle = "rod_tide",
		blank = rgb(34, 130, 150),
		trim = rgb(150, 240, 230),
		grip = rgb(28, 96, 116),
		material = M.SmoothPlastic,
	},
	{
		handle = "rod_storm",
		blank = rgb(118, 130, 152),
		trim = rgb(255, 214, 70),
		grip = rgb(44, 48, 60),
		material = M.Metal,
	},
	{
		handle = "rod_frost",
		blank = rgb(178, 226, 250),
		trim = rgb(255, 255, 255),
		grip = rgb(120, 180, 220),
		material = M.Ice,
	},
	{
		handle = "rod_magma",
		blank = rgb(56, 40, 42),
		trim = rgb(255, 132, 52),
		grip = rgb(40, 28, 32),
		material = M.Basalt,
		glow = rgb(255, 104, 30),
	},
	{
		handle = "rod_phantom",
		blank = rgb(52, 40, 86),
		trim = rgb(204, 164, 255),
		grip = rgb(34, 30, 44),
		material = M.SmoothPlastic,
		glow = rgb(170, 120, 255),
	},
	{
		handle = "rod_abyss",
		blank = rgb(24, 34, 64),
		trim = rgb(90, 255, 226),
		grip = rgb(28, 96, 116),
		material = M.SmoothPlastic,
		glow = rgb(70, 240, 220),
	},
	{
		handle = "rod_kraken",
		blank = rgb(104, 50, 132),
		trim = rgb(255, 176, 96),
		grip = rgb(80, 40, 110),
		material = M.SmoothPlastic,
		glow = rgb(255, 110, 190),
	},
	{
		handle = "rod_poseidon",
		blank = rgb(250, 212, 92),
		trim = rgb(86, 226, 255),
		grip = rgb(24, 80, 130),
		material = M.Metal,
		glow = rgb(90, 226, 255),
	},
	{
		handle = "rod_relic",
		blank = rgb(96, 66, 44),
		trim = rgb(226, 154, 66),
		grip = rgb(92, 60, 44),
		material = M.Metal,
		glow = rgb(90, 255, 236),
	},
	{
		handle = "rod_atlantis",
		blank = rgb(70, 220, 200),
		trim = rgb(255, 200, 60),
		grip = rgb(250, 246, 236),
		material = M.SmoothPlastic,
		glow = rgb(40, 255, 186),
	},
}

-- Краски подробных накладок (art/harbor/rod_parts.py) и поплавка (client/Lure): корпус, отделка,
-- свечение, камни; spin — вращающаяся часть поплавка, без него она светится.
export type Palette = {
	body: Color3,
	trim: Color3,
	glow: Color3,
	gem: Color3,
	material: Enum.Material,
	shine: number,
	spin: Color3?,
}
local PALETTES: { Palette } = {
	{
		body = rgb(206, 178, 96),
		trim = rgb(150, 96, 52),
		glow = rgb(190, 255, 90),
		gem = rgb(96, 200, 70),
		material = M.Wood,
		shine = 0,
		spin = rgb(96, 200, 70),
	},
	{
		body = rgb(150, 122, 92),
		trim = rgb(232, 208, 160),
		glow = rgb(90, 240, 200),
		gem = rgb(80, 220, 190),
		material = M.Wood,
		shine = 0,
	},
	{
		body = rgb(224, 116, 62),
		trim = rgb(255, 206, 120),
		glow = rgb(120, 236, 255),
		gem = rgb(255, 255, 255),
		material = M.SmoothPlastic,
		shine = 0.16,
		spin = rgb(255, 196, 110),
	},
	{
		body = rgb(250, 92, 114),
		trim = rgb(255, 236, 214),
		glow = rgb(255, 214, 110),
		gem = rgb(255, 255, 255),
		material = M.SmoothPlastic,
		shine = 0.03,
	},
	{
		body = rgb(22, 142, 196),
		trim = rgb(150, 240, 232),
		glow = rgb(120, 255, 250),
		gem = rgb(200, 250, 255),
		material = M.SmoothPlastic,
		shine = 0.14,
		spin = rgb(70, 210, 240),
	},
	{
		body = rgb(92, 104, 136),
		trim = rgb(52, 58, 76),
		glow = rgb(255, 226, 50),
		gem = rgb(255, 255, 255),
		material = M.SmoothPlastic,
		shine = 0.2,
	},
	{
		body = rgb(172, 224, 252),
		trim = rgb(240, 250, 255),
		glow = rgb(130, 220, 255),
		gem = rgb(220, 246, 255),
		material = M.SmoothPlastic,
		shine = 0.18,
		spin = rgb(225, 248, 255),
	},
	{
		body = rgb(50, 40, 46),
		trim = rgb(150, 112, 96),
		glow = rgb(255, 96, 10),
		gem = rgb(255, 190, 40),
		material = M.Basalt,
		shine = 0,
	},
	{
		body = rgb(104, 74, 214),
		trim = rgb(220, 190, 255),
		glow = rgb(200, 110, 255),
		gem = rgb(230, 170, 255),
		material = M.SmoothPlastic,
		shine = 0.08,
	},
	{
		body = rgb(28, 50, 122),
		trim = rgb(40, 160, 180),
		glow = rgb(60, 255, 214),
		gem = rgb(120, 160, 255),
		material = M.SmoothPlastic,
		shine = 0.12,
	},
	{
		body = rgb(156, 54, 192),
		trim = rgb(255, 176, 96),
		glow = rgb(255, 100, 205),
		gem = rgb(255, 220, 90),
		material = M.SmoothPlastic,
		shine = 0.06,
	},
	{
		body = rgb(255, 190, 36),
		trim = rgb(255, 238, 206),
		glow = rgb(50, 190, 255),
		gem = rgb(30, 120, 255),
		material = M.SmoothPlastic,
		shine = 0.2,
		spin = rgb(255, 206, 70),
	},
	{
		body = rgb(58, 138, 118),
		trim = rgb(226, 154, 66),
		glow = rgb(90, 255, 236),
		gem = rgb(40, 220, 214),
		material = M.SmoothPlastic,
		shine = 0.1,
		spin = rgb(226, 154, 66),
	},
	{
		body = rgb(250, 246, 236),
		trim = rgb(255, 200, 60),
		glow = rgb(40, 255, 186),
		gem = rgb(0, 196, 140),
		material = M.SmoothPlastic,
		shine = 0.06,
		spin = rgb(255, 206, 70),
	},
}

function RodModel.palette(tier: number): Palette
	return PALETTES[math.clamp(tier, 1, #PALETTES)]
end

-- Толщина колена удилища: у рукояти 0,29, у кончика 0,14.
local function thick(i: number): number
	return 0.34 - i * 0.05
end

type Add = (string, Enum.PartType, Vector3, CFrame, Color3, Enum.Material) -> Part
type Tube = (string, number, number, number, Color3, Enum.Material) -> Part

-- Накладки на удилище: то, что отличает удочку издалека. Гнутся вместе с ним (client/RodBend).
local function decorate(tier: number, add: Add, rod: Tube, accent: Color3)
	local BALL, BLOCK = Enum.PartType.Ball, Enum.PartType.Block
	-- Чешуйка, шип или ветка вокруг удилища: место вдоль, угол вокруг, длина, наклон наружу.
	local function spike(z: number, turn: number, size: Vector3, lean: number, c: Color3, m: any)
		add(
			"Deco",
			BLOCK,
			size,
			CFrame.new(0, 0, z)
				* CFrame.Angles(0, 0, turn)
				* CFrame.new(0, 0.1, 0)
				* CFrame.Angles(lean, 0, 0)
				* CFrame.new(0, size.Y / 2, 0),
			c,
			m
		)
	end
	-- Бусины спиралью от рукояти к кончику.
	local function spiral(count: number, turns: number, size: number, c: Color3, m: any)
		for k = 0, count - 1 do
			local u = k / (count - 1)
			local turn = u * turns * math.pi * 2
			local far = 0.19 - 0.09 * u
			add(
				"Deco",
				BALL,
				Vector3.one * size * (1 - 0.45 * u),
				CFrame.new(math.cos(turn) * far, math.sin(turn) * far, -1.3 - 4.4 * u),
				c,
				m
			)
		end
	end
	if tier == 1 then
		for _, z in { -1.8, -2.5, -3.3, -4, -4.7, -5.4 } do -- узлы бамбука
			rod("Deco", z, z - 0.09, 0.36 + z * 0.032, rgb(158, 122, 62), M.Wood)
		end
		spike(-2.5, 0.8, Vector3.new(0.05, 0.5, 0.18), -0.9, rgb(104, 190, 74), M.Grass)
		spike(-4, -2, Vector3.new(0.05, 0.4, 0.15), -0.9, rgb(126, 206, 84), M.Grass)
	elseif tier == 2 then
		spiral(16, 4, 0.13, rgb(232, 208, 160), M.Fabric) -- верёвка
		spike(-3, 2.4, Vector3.new(0.12, 0.42, 0.12), -0.7, rgb(140, 118, 96), M.Wood)
		spike(-4.3, -0.7, Vector3.new(0.09, 0.32, 0.09), -0.7, rgb(140, 118, 96), M.Wood)
	elseif tier == 3 then
		for _, z in { -1.6, -2.2, -3.2, -4.5 } do -- начищенные муфты
			rod("Deco", z, z - 0.26, 0.4 + z * 0.035, rgb(255, 196, 120), M.Metal)
		end
	elseif tier == 4 then
		for k = 0, 8 do -- веточки коралла
			local z = -1.5 - k * 0.5
			local c = if k % 2 == 0 then rgb(255, 128, 150) else rgb(255, 206, 160)
			spike(z, k * 2.2, Vector3.new(0.11, 0.42 - k * 0.025, 0.11), -0.5, c, M.SmoothPlastic)
		end
	elseif tier == 5 then
		spiral(22, 3, 0.16, rgb(140, 250, 240), M.Glass)
	elseif tier == 6 then
		for k = 0, 5 do -- разряды
			local z = -1.6 - k * 0.72
			spike(z, k * 1.9, Vector3.new(0.07, 0.4, 0.16), -0.8, rgb(255, 226, 70), M.Neon)
		end
	elseif tier == 7 then
		for k = 0, 9 do -- сосульки
			local z = -1.4 - k * 0.46
			local size = Vector3.new(0.1, 0.46 - k * 0.03, 0.1)
			spike(z, k * 2.4, size, -0.65, rgb(222, 246, 255), M.Glass)
		end
	elseif tier == 8 then
		spiral(18, 2.5, 0.19, rgb(255, 118, 30), M.Neon)
		for k = 0, 4 do
			spike(
				-1.6 - k * 0.85,
				k * 2.6,
				Vector3.new(0.2, 0.24, 0.24),
				0,
				rgb(48, 36, 40),
				M.Basalt
			)
		end
	elseif tier == 9 then
		spiral(20, 5, 0.12, rgb(204, 164, 255), M.Neon)
	elseif tier == 10 then
		for k = 0, 6 do -- огоньки глубины на усиках
			local z = -1.5 - k * 0.66
			local turn = k * 2.1
			spike(z, turn, Vector3.new(0.05, 0.36, 0.05), -0.5, rgb(20, 60, 90), M.SmoothPlastic)
			add(
				"Deco",
				BALL,
				Vector3.one * 0.17,
				CFrame.new(0, 0, z) * CFrame.Angles(0, 0, turn) * CFrame.new(0, 0.42, 0.18),
				accent,
				M.Neon
			)
		end
	elseif tier == 11 then
		spiral(26, 3.5, 0.24, rgb(170, 78, 190), M.SmoothPlastic) -- щупальце
		spiral(13, 3.5, 0.13, rgb(255, 190, 226), M.Neon)
	elseif tier == 12 then
		for _, z in { -1.5, -2.7, -4.1, -5.3 } do
			rod("Deco", z, z - 0.2, 0.42 + z * 0.03, rgb(90, 226, 255), M.Neon)
		end
		for _, x in { -0.3, 0, 0.3 } do -- трезубец у кончика
			add(
				"Deco",
				BLOCK,
				Vector3.new(0.09, 0.09, if x == 0 then 0.8 else 0.56),
				CFrame.new(x, 0, if x == 0 then -5.9 else -5.8),
				rgb(255, 222, 110),
				M.Metal
			)
		end
		add(
			"Deco",
			BLOCK,
			Vector3.new(0.7, 0.1, 0.1),
			CFrame.new(0, 0, -5.54),
			rgb(255, 222, 110),
			M.Metal
		)
	end
end

-- Подробные накладки. bendable — короткие звенья, каждое гнётся вместе с удилищем
-- (client/RodBend): десятки сеток, только для двойника в катсцене. Иначе — цельные, по одной
-- сетке на материал: такая удочка в руках у всех и в магазине.
-- false — модель не загружена, остаются простые накладки decorate.
local function ornament(tier: number, model: Model, bendable: boolean): boolean
	local models = ReplicatedStorage.Shared:FindFirstChild("Models")
	local folder = if models then models:FindFirstChild("social") else nil
	local source = if folder then folder:FindFirstChild("rod_parts") else nil
	if not source then
		return false
	end
	local look = RodModel.palette(tier)
	local prefix = (if bendable then "R" else "W") .. tier .. "_"
	local found = false
	for _, inst in source:GetChildren() do
		if not inst:IsA("BasePart") or string.sub(inst.Name, 1, #prefix) ~= prefix then
			continue
		end
		local role = string.match(inst.Name, "%a+$")
		local part = inst:Clone()
		part.Name = "Deco"
		part.Anchored = false
		part.Massless = true
		part.CastShadow = false
		if role == "Glow" then
			part.Color, part.Material = look.glow, M.Neon
		elseif role == "Gem" then
			part.Color, part.Material, part.Reflectance = look.gem, M.SmoothPlastic, 0.22
		elseif role == "Trim" then
			part.Color, part.Material, part.Reflectance = look.trim, M.SmoothPlastic, 0.12
		else
			part.Color, part.Material, part.Reflectance = look.body, look.material, look.shine
		end
		part.Parent = model
		found = true
	end
	return found -- нет накладок этой удочки — соберём простую
end

-- Живой эффект: частицы вдоль удилища и у кончика. rate — штук в секунду.
type Fx = {
	texture: string,
	color: Color3,
	rate: number,
	size: number,
	up: number,
	life: number,
	spin: number?,
	light: number,
}
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local function fx(
	texture: string,
	color: Color3,
	rate: number,
	size: number,
	up: number,
	life: number,
	light: number
): Fx
	return {
		texture = texture,
		color = color,
		rate = rate,
		size = size,
		up = up,
		life = life,
		light = light,
	}
end
local FX: { Fx } = {
	fx(SPARK, rgb(190, 240, 120), 3, 0.22, -0.8, 1.2, 0.3),
	fx(SPARK, rgb(255, 226, 170), 4, 0.22, 0.4, 1, 0.4),
	fx(SPARK, rgb(255, 190, 110), 7, 0.28, 0.4, 0.8, 0.9),
	fx(SPARK, rgb(255, 170, 196), 8, 0.28, 1.4, 1, 0.6),
	fx(SPARK, rgb(130, 246, 240), 12, 0.3, -4, 0.9, 0.7),
	fx(SPARK, rgb(255, 232, 90), 16, 0.36, 0, 0.35, 1),
	fx(SPARK, rgb(224, 246, 255), 14, 0.3, -1.6, 1.4, 0.8),
	fx(FIRE, rgb(255, 130, 40), 20, 0.6, 3.4, 0.6, 1),
	fx(SMOKE, rgb(170, 110, 255), 12, 0.7, 1.2, 1.1, 0.8),
	fx(SPARK, rgb(80, 255, 226), 16, 0.36, 2.2, 1.2, 1),
	fx(SMOKE, rgb(230, 90, 200), 14, 0.7, 1, 1.1, 0.8),
	fx(SPARK, rgb(255, 226, 120), 24, 0.42, 1.4, 1.1, 1),
	fx(SPARK, rgb(110, 255, 236), 22, 0.32, 0.6, 0.9, 1),
	fx(SPARK, rgb(120, 255, 206), 28, 0.42, 1.8, 1.3, 1),
}

-- Искры, снежинки, огонь или пузыри этой удочки; их же носит её поплавок. share — доля частоты.
function RodModel.emit(tier: number, parent: Instance, share: number)
	local info = FX[math.clamp(tier, 1, #FX)]
	local e = Instance.new("ParticleEmitter")
	e.Texture = info.texture
	e.Color = ColorSequence.new(info.color:Lerp(Color3.new(1, 1, 1), 0.35), info.color)
	e.LightEmission = info.light
	e.LightInfluence = 0
	e.Rate = info.rate * share
	e.Lifetime = NumberRange.new(info.life * 0.6, info.life)
	e.Speed = NumberRange.new(0.2, 0.7)
	e.SpreadAngle = Vector2.new(180, 180)
	e.RotSpeed = NumberRange.new(-120, 120)
	e.Rotation = NumberRange.new(0, 360)
	e.Acceleration = Vector3.new(0, info.up, 0)
	e.Size = NumberSequence.new(info.size, 0)
	e.Transparency = NumberSequence.new(0.1, 1)
	e.Parent = parent
end

local function particles(tier: number, model: Model, tipPart: BasePart, accent: Color3)
	local function emit(parent: Instance, share: number)
		RodModel.emit(tier, parent, share)
	end
	emit(tipPart, 0.4)
	local blanks = {}
	for _, part in model:GetChildren() do
		if part.Name == "Blank" then
			table.insert(blanks, part)
		end
	end
	for _, part in blanks do
		emit(part, 0.6 / #blanks)
	end
	-- Кончик оставляет в воздухе светящийся след: виден взмах.
	local a, b = Instance.new("Attachment"), Instance.new("Attachment")
	a.Name, b.Name = "TrailA", "TrailB"
	a.Position, b.Position = Vector3.new(0, 0.16, 0), Vector3.new(0, -0.16, 0)
	a.Parent, b.Parent = tipPart, tipPart
	local trail = Instance.new("Trail")
	trail.Attachment0, trail.Attachment1 = a, b
	trail.Color = ColorSequence.new(accent)
	trail.LightEmission = 0.7
	trail.Lifetime = 0.28
	trail.MinLength = 0.05
	trail.Transparency = NumberSequence.new(0.35, 1)
	trail.WidthScale = NumberSequence.new(1, 0)
	trail.Parent = tipPart
end

-- Главный цвет удочки: фон карточки в магазине.
function RodModel.color(tier: number): Color3
	local look = LOOKS[math.clamp(tier, 1, #LOOKS)]
	return look.glow or look.blank
end

function RodModel.build(tier: number, bendable: boolean?): Model
	local look = LOOKS[math.clamp(tier, 1, #LOOKS)]
	local model = Instance.new("Model")
	model.Name = "Rod"
	local function add(
		name: string,
		shape: Enum.PartType,
		size: Vector3,
		cf: CFrame,
		color: Color3,
		material: Enum.Material
	): Part
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = shape
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = material
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Massless = true
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = model
		return p
	end
	local along = CFrame.Angles(0, math.pi / 2, 0) -- ось цилиндра вдоль удочки
	local function rod(
		name: string,
		from: number,
		to: number,
		d: number,
		color: Color3,
		material: Enum.Material
	): Part
		return add(
			name,
			Enum.PartType.Cylinder,
			Vector3.new(math.abs(to - from), d, d),
			CFrame.new(0, 0, (from + to) / 2) * along,
			color,
			material
		)
	end
	local glowMaterial = if look.glow then M.Neon else M.Metal
	local accent = look.glow or look.trim

	local grip = rod("Grip", 0.9, -0.5, 0.34, look.grip, M.Fabric)
	model.PrimaryPart = grip
	rod("Butt", 1.05, 0.88, 0.42, look.trim, M.Metal)
	rod("Collar", -0.48, -0.66, 0.38, look.trim, M.Metal)
	rod("Foregrip", -0.66, -1.15, 0.29, look.grip, M.Fabric)

	-- Катушка снизу: ножка, шпуля с леской, щёки, ручка.
	local reel = CFrame.new(0, -0.46, -0.3)
	add(
		"ReelFoot",
		Enum.PartType.Block,
		Vector3.new(0.12, 0.34, 0.2),
		reel * CFrame.new(0, 0.2, 0),
		look.trim,
		M.Metal
	)
	add(
		"Spool",
		Enum.PartType.Cylinder,
		Vector3.new(0.34, 0.42, 0.42),
		reel,
		rgb(236, 238, 242),
		M.Fabric
	)
	for _, x in { -0.21, 0.21 } do
		add(
			"Cheek",
			Enum.PartType.Cylinder,
			Vector3.new(0.08, 0.62, 0.62),
			reel * CFrame.new(x, 0, 0),
			look.blank,
			M.Metal
		)
	end
	add(
		"Crank",
		Enum.PartType.Block,
		Vector3.new(0.06, 0.08, 0.5),
		reel * CFrame.new(0.3, 0.1, 0.12) * CFrame.Angles(0.5, 0, 0),
		look.trim,
		M.Metal
	)
	add(
		"Knob",
		Enum.PartType.Ball,
		Vector3.one * 0.18,
		reel * CFrame.new(0.38, 0, 0.32),
		accent,
		glowMaterial
	)

	-- Модель рукояти вместо деталей. Сетки кладём прямо в удочку: Systems/Shop приваривает
	-- к руке только её непосредственные детали. Grip остаётся невидимым — за него держат.
	local skin = Skins.place(look.handle, CFrame.identity, model)
	if skin then
		for _, part in model:GetChildren() do
			if part ~= grip and part:IsA("BasePart") then
				part:Destroy()
			end
		end
		Skins.hide(grip)
		for _, part in skin:GetDescendants() do
			if part:IsA("BasePart") then
				part.Name = "Handle"
				part.Anchored = false
				part.Massless = true
				part.CastShadow = false
				part.Parent = model
			end
		end
		skin:Destroy()
	end

	-- Удилище: четыре колена, каждое тоньше; на стыках обмотка и кольца для лески.
	local joints = { -1.15, -2.7, -4.1, -5.3, -6.3 }
	for i = 1, 4 do
		rod("Blank", joints[i], joints[i + 1] - 0.02, thick(i), look.blank, look.material)
		local d = thick(i) + 0.07
		rod("Wrap", joints[i] - 0.02, joints[i] - 0.2, d, accent, glowMaterial)
		add(
			"Guide",
			Enum.PartType.Cylinder,
			Vector3.new(0.06, 0.46 - i * 0.06, 0.46 - i * 0.06),
			CFrame.new(0, -d / 2 - 0.15, joints[i] - 0.12) * along,
			look.trim,
			M.Metal
		)
	end
	local tipPart = add(
		"Tip",
		Enum.PartType.Ball,
		Vector3.one * 0.2,
		CFrame.new(0, 0, -6.34),
		accent,
		glowMaterial
	)
	local tip = Instance.new("Attachment")
	tip.Name = "RodTip"
	tip.Parent = tipPart
	do
		local light = Instance.new("PointLight")
		light.Color = RodModel.palette(tier).glow
		light.Range = 6 -- только сама удочка: персонажа не красит
		light.Brightness = 0.5
		light.Shadows = false
		light.Parent = tipPart
	end
	if ornament(tier, model, bendable == true) then
		-- Накладки закрывают обмотку и держат леску сами.
		for _, part in model:GetChildren() do
			if part.Name == "Wrap" or part.Name == "Guide" then
				part:Destroy()
			end
		end
	else
		decorate(tier, add, rod, accent)
	end
	particles(tier, model, tipPart, accent)
	-- Точка хвата — ноль модели, а не повёрнутый цилиндр рукояти: иначе удочка ложится поперёк.
	grip.PivotOffset = grip.CFrame:Inverse()
	return model
end

-- Где ноль удочки в системе кисти.
function RodModel.grip(hand: BasePart): CFrame
	return CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(-14), 0, 0)
end

-- Середина кулака, в системе кисти: рукоять внутри согнутых пальцев, а не на их кончиках. Так держит
-- удочку одна рука в катсцене заброса (client/RodBend, tuck).
function RodModel.fist(hand: BasePart): Vector3
	return hand.Size * Vector3.new(-0.09, -0.2, 0)
end

-- Вложить удочку рукоятью в кулак hand. Рука поднята вперёд (client/Poses, поза rod), удилище
-- смотрит от игрока вперёд и вверх.
function RodModel.weld(rod: Model, hand: BasePart)
	rod:PivotTo(hand.CFrame * RodModel.grip(hand))
	for _, part in rod:GetChildren() do
		if part:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = part
			weld.Parent = part
		end
	end
end

-- То же вместо прежней удочки персонажа или его двойника. nil — руки нет.
function RodModel.hold(character: Model, tier: number, bendable: boolean?): Model?
	local old = character:FindFirstChild("HeldRod")
	if old then
		old:Destroy()
	end
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	if not (hand and hand:IsA("BasePart")) then
		return nil
	end
	local rod = RodModel.build(tier, bendable)
	rod.Name = "HeldRod"
	RodModel.weld(rod, hand)
	rod.Parent = character
	return rod
end

return RodModel
