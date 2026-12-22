--!strict
-- Удочка из деталей: пробковая рукоять, катушка с ручкой, сужающееся удилище с кольцами.
-- Каждый тир заметно отличается: дерево → металл → светящиеся кольца → искры.
-- Одна и та же модель в руке (Systems/Shop), на стойке (Game/World) и в магазине (ShopUi).
-- Рукоять в нуле, кончик смотрит в −Z, катушка снизу. На кончике Attachment «RodTip».

local RodModel = {}

local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Look = { blank: Color3, trim: Color3, grip: Color3, material: Enum.Material, glow: Color3? }
-- По одному виду на удочку из Config.Rods.
local LOOKS: { Look } = {
	{
		blank = rgb(206, 174, 104),
		trim = rgb(150, 112, 62),
		grip = rgb(134, 92, 54),
		material = M.Wood,
	},
	{
		blank = rgb(122, 78, 46),
		trim = rgb(196, 152, 82),
		grip = rgb(196, 158, 108),
		material = M.Wood,
	},
	{
		blank = rgb(60, 116, 172),
		trim = rgb(230, 234, 240),
		grip = rgb(196, 158, 108),
		material = M.SmoothPlastic,
	},
	{
		blank = rgb(224, 92, 74),
		trim = rgb(255, 214, 150),
		grip = rgb(60, 56, 60),
		material = M.SmoothPlastic,
	},
	{
		blank = rgb(40, 44, 52),
		trim = rgb(110, 222, 90),
		grip = rgb(32, 34, 40),
		material = M.SmoothPlastic,
	},
	{
		blank = rgb(150, 160, 174),
		trim = rgb(60, 190, 255),
		grip = rgb(40, 46, 60),
		material = M.Metal,
	},
	{
		blank = rgb(240, 186, 60),
		trim = rgb(255, 240, 176),
		grip = rgb(98, 40, 34),
		material = M.Metal,
	},
	{
		blank = rgb(66, 44, 116),
		trim = rgb(170, 130, 255),
		grip = rgb(30, 24, 48),
		material = M.SmoothPlastic,
		glow = rgb(170, 120, 255),
	},
	{
		blank = rgb(168, 226, 250),
		trim = rgb(255, 255, 255),
		grip = rgb(70, 110, 150),
		material = M.Ice,
		glow = rgb(140, 232, 255),
	},
	{
		blank = rgb(50, 34, 34),
		trim = rgb(255, 120, 40),
		grip = rgb(30, 22, 24),
		material = M.Basalt,
		glow = rgb(255, 104, 30),
	},
	{
		blank = rgb(26, 28, 44),
		trim = rgb(90, 255, 214),
		grip = rgb(20, 20, 32),
		material = M.SmoothPlastic,
		glow = rgb(80, 255, 210),
	},
	{
		blank = rgb(250, 212, 92),
		trim = rgb(86, 226, 255),
		grip = rgb(24, 80, 130),
		material = M.Metal,
		glow = rgb(90, 226, 255),
	},
}

function RodModel.build(tier: number): Model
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

	-- Удилище: четыре колена, каждое тоньше; на стыках обмотка и кольца для лески.
	local joints = { -1.15, -2.7, -4.1, -5.3, -6.3 }
	for i = 1, 4 do
		rod("Blank", joints[i], joints[i + 1] - 0.02, 0.21 - i * 0.034, look.blank, look.material)
		local d = 0.24 - i * 0.034
		rod("Wrap", joints[i] - 0.02, joints[i] - 0.2, d, accent, glowMaterial)
		add(
			"Guide",
			Enum.PartType.Cylinder,
			Vector3.new(0.05, 0.34 - i * 0.05, 0.34 - i * 0.05),
			CFrame.new(0, -d / 2 - 0.12, joints[i] - 0.12) * along,
			look.trim,
			M.Metal
		)
	end
	local tipPart = add(
		"Tip",
		Enum.PartType.Ball,
		Vector3.one * 0.14,
		CFrame.new(0, 0, -6.32),
		accent,
		glowMaterial
	)
	local tip = Instance.new("Attachment")
	tip.Name = "RodTip"
	tip.Parent = tipPart
	if look.glow then
		local light = Instance.new("PointLight")
		light.Color = look.glow
		light.Range = 7
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = tipPart
	end
	if tier >= 10 then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Color = ColorSequence.new(accent)
		sparks.LightEmission = 1
		sparks.Rate = 9
		sparks.Lifetime = NumberRange.new(0.5, 1)
		sparks.Speed = NumberRange.new(0.3, 0.9)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Size = NumberSequence.new(0.28, 0)
		sparks.Parent = tipPart
	end
	model.WorldPivot = CFrame.new()
	return model
end

return RodModel
