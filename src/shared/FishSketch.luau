--!strict
-- Набросок существа из простых деталей, пока для него нет модели в FishModels: у каждого вида
-- узнаваемый силуэт (рыба, угорь, скат, медуза, краб, кракен, звезда, черепаха, титан).
-- Силуэт важен: при вылуплении из икринки игрок сначала видит только чёрную фигуру.
-- Морда смотрит в −Z, как у моделей. Глаза называются …Eyes: мутация их не красит.

local FishSketch = {}

type Spec = { kind: string, body: Color3, accent: Color3, long: number?, tall: number? }

local function c(hex: number): Color3
	return Color3.fromRGB(hex // 65536, hex // 256 % 256, hex % 256)
end

local function spec(kind: string, body: number, accent: number, long: number?, tall: number?): Spec
	return { kind = kind, body = c(body), accent = c(accent), long = long, tall = tall }
end

local SPECS: { [string]: Spec } = {
	sardine = spec("fish", 0x9FB4C8, 0x4F7FA8, 1.2, 0.7),
	crab = spec("crab", 0xE2553A, 0xF4A06B),
	pufferfish = spec("fish", 0xF2C14E, 0xFFF1C9, 0.8, 1.5),
	seahorse = spec("eel", 0xF2A03D, 0xFFE08A, 0.7),
	jellyfish = spec("jelly", 0xD98CF0, 0xF7D9FF),
	baby_shark = spec("shark", 0x7FA3BD, 0xF0F6FA),
	ghost_shrimp = spec("eel", 0xDDEBF2, 0x9FD8E8, 0.6),
	dock_kraken = spec("kraken", 0x7A3E8E, 0xE59AC4),
	clownfish = spec("fish", 0xFF7A1F, 0xFFFFFF, 1, 1),
	starfish = spec("star", 0xFF8A5C, 0xFFD0A6),
	sea_turtle = spec("turtle", 0x4E8F4A, 0xB8D67A),
	lionfish = spec("fish", 0xB5342E, 0xF7E3D0, 1, 1.3),
	manta_ray = spec("ray", 0x2F4358, 0xDCE8F0),
	reef_dragon = spec("eel", 0x2FC7A0, 0xFFC94A, 1.2),
	rainbow_eel = spec("eel", 0xFF5FA8, 0x5FD8FF, 1.3),
	coral_golem = spec("titan", 0xFF7F87, 0xFFD3A8),
	mudskipper = spec("fish", 0x8A6B45, 0xC9A97A, 1.2, 0.8),
	catfish = spec("fish", 0x6B6152, 0xC4B69A, 1.2, 0.8),
	piranha = spec("fish", 0x51707A, 0xE0533B, 0.9, 1.2),
	electric_eel = spec("eel", 0x3D5A48, 0xF7F05A, 1.3),
	gator_gar = spec("shark", 0x5F7A3F, 0xCBD38A),
	swamp_serpent = spec("eel", 0x3F6B3A, 0xB5E05A, 1.5),
	bog_hydra = spec("kraken", 0x55793A, 0xC3E06E),
	mangrove_titan = spec("titan", 0x5C4A35, 0x7FC25B),
	tuna = spec("fish", 0x2D5C8F, 0xD9E6F0, 1.4, 0.9),
	flying_fish = spec("ray", 0x4F9ED6, 0xE8F7FF, 1.2),
	swordfish = spec("sword", 0x35588A, 0xDCE6EE),
	hammerhead = spec("hammer", 0x6E8496, 0xE8EEF2),
	orca = spec("shark", 0x1B1F28, 0xFFFFFF),
	sea_serpent = spec("eel", 0x2B8C9E, 0xF5D76E, 1.6),
	storm_whale = spec("whale", 0x40557F, 0xBFD9FF),
	leviathan = spec("kraken", 0x1F4E6B, 0x6BE0E8),
	ice_cod = spec("fish", 0xA9DDF0, 0xF3FCFF, 1.1, 0.9),
	penguin = spec("penguin", 0x23303D, 0xFFFFFF),
	walrus = spec("walrus", 0x8B6A55, 0xF6EFD9),
	narwhal = spec("sword", 0x8FA7BD, 0xF7F2DF),
	frost_shark = spec("shark", 0x8FD0F2, 0xFFFFFF),
	ice_kraken = spec("kraken", 0x6FC3F0, 0xE8FBFF),
	aurora_whale = spec("whale", 0x4AA6A0, 0xB8FF9E),
	glacier_leviathan = spec("titan", 0xA9E2FA, 0xFFFFFF),
	lava_eel = spec("eel", 0x3A2724, 0xFF7A1F, 1.4),
	magma_crab = spec("crab", 0x4A2A26, 0xFF8A2B),
	obsidian_ray = spec("ray", 0x251F2E, 0xFF5A3C),
	fire_angler = spec("angler", 0x5A221D, 0xFFB23E),
	phoenix_fish = spec("fish", 0xFF6A2B, 0xFFD84A, 1.1, 1.3),
	molten_megalodon = spec("shark", 0x47302C, 0xFF7F2E),
	volcano_kraken = spec("kraken", 0x6B1F1A, 0xFF9A3D),
	rift_titan = spec("titan", 0x33262B, 0xFF5A2A),
}

local BLACK, WHITE = Color3.fromRGB(18, 20, 28), Color3.new(1, 1, 1)

local function piece(m: Model, name: string, size: Vector3, cf: CFrame, color: Color3): BasePart
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.Parent = m
	return p
end

local V = Vector3.new

local function eyes(m: Model, x: number, y: number, z: number, d: number)
	for _, s in { -1, 1 } do
		piece(m, "WhiteEyes", V(d * 0.5, d, d), CFrame.new(s * x, y, z), WHITE)
		piece(
			m,
			"PupilEyes",
			V(d * 0.4, d * 0.6, d * 0.6),
			CFrame.new(s * (x + d * 0.14), y, z - d * 0.12),
			BLACK
		)
	end
end

-- Плавник: приплюснутый овал, наклонённый назад.
local function fin(m: Model, at: CFrame, size: Vector3, color: Color3)
	piece(m, "Fin", size, at, color)
end

local function tail(m: Model, z: number, size: number, color: Color3, flat: boolean?)
	for _, s in { -1, 1 } do
		local cf = CFrame.new(0, 0, z)
			* (if flat then CFrame.Angles(0, 0, math.pi / 2) else CFrame.identity)
			* CFrame.Angles(s * 0.75, 0, 0)
			* CFrame.new(0, 0, size * 0.42)
		fin(m, cf, V(size * 0.14, size * 0.42, size), color)
	end
end

local BUILD: { [string]: (m: Model, s: Spec) -> () } = {}

function BUILD.fish(m, s)
	local long, tall = s.long or 1, s.tall or 1
	piece(m, "Body", V(0.7, 0.95 * tall, 1.7 * long), CFrame.new(), s.body)
	piece(m, "Belly", V(0.66, 0.6 * tall, 1.3 * long), CFrame.new(0, -0.17 * tall, -0.05), s.accent)
	for _, z in { -0.18, 0.28 } do
		piece(m, "Stripe", V(0.72, 0.86 * tall, 0.14), CFrame.new(0, 0, z * long), s.accent)
	end
	tail(m, 0.75 * long, 0.75 * tall ^ 0.5, s.body)
	fin(m, CFrame.new(0, 0.5 * tall, 0.1) * CFrame.Angles(-0.4, 0, 0), V(0.1, 0.5, 0.8), s.accent)
	for _, x in { -1, 1 } do
		fin(
			m,
			CFrame.new(x * 0.42, -0.1, 0) * CFrame.Angles(0, 0, x * 0.9) * CFrame.Angles(0.3, 0, 0),
			V(0.5, 0.08, 0.36),
			s.accent
		)
	end
	eyes(m, 0.29, 0.14 * tall, -0.52 * long, 0.27)
end

function BUILD.shark(m, s)
	piece(m, "Body", V(0.75, 0.8, 2.3), CFrame.new(), s.body)
	piece(m, "Belly", V(0.68, 0.55, 1.9), CFrame.new(0, -0.16, -0.05), s.accent)
	tail(m, 1, 0.9, s.body)
	fin(m, CFrame.new(0, 0.55, 0) * CFrame.Angles(-0.9, 0, 0), V(0.12, 0.45, 0.85), s.body)
	for _, x in { -1, 1 } do
		fin(
			m,
			CFrame.new(x * 0.6, -0.15, -0.1) * CFrame.Angles(0, -x * 0.6, x * -0.25),
			V(0.95, 0.1, 0.4),
			s.body
		)
	end
	eyes(m, 0.29, 0.12, -0.75, 0.2)
end

function BUILD.whale(m, s)
	piece(m, "Body", V(1.3, 1.2, 2.2), CFrame.new(0, 0, -0.1), s.body)
	piece(m, "Belly", V(1.2, 0.8, 1.8), CFrame.new(0, -0.26, -0.2), s.accent)
	piece(m, "Stem", V(0.55, 0.5, 1.2), CFrame.new(0, 0.1, 1) * CFrame.Angles(0.15, 0, 0), s.body)
	tail(m, 1.4, 0.95, s.body, true)
	for _, x in { -1, 1 } do
		fin(
			m,
			CFrame.new(x * 0.8, -0.3, -0.2) * CFrame.Angles(0, -x * 0.5, x * -0.5),
			V(0.9, 0.12, 0.42),
			s.body
		)
	end
	eyes(m, 0.56, 0, -0.7, 0.22)
end

function BUILD.sword(m, s)
	BUILD.shark(m, s)
	piece(m, "Sword", V(0.12, 0.12, 1.5), CFrame.new(0, 0.05, -1.7), s.accent)
end

function BUILD.hammer(m, s)
	BUILD.shark(m, s)
	piece(m, "Hammer", V(1.8, 0.22, 0.45), CFrame.new(0, 0.05, -1.1), s.body)
	eyes(m, 0.8, 0.1, -1.15, 0.2)
end

function BUILD.angler(m, s)
	BUILD.fish(m, { kind = "fish", body = s.body, accent = s.accent, long = 0.95, tall = 1.4 })
	for i = 1, 4 do
		piece(
			m,
			"Rod",
			V(0.07, 0.07, 0.3),
			CFrame.new(0, 0.62 + i * 0.09, -0.3 - i * 0.2) * CFrame.Angles(0.4, 0, 0),
			s.body
		)
	end
	piece(m, "Lure", V(0.3, 0.3, 0.3), CFrame.new(0, 0.9, -1.3), s.accent).Material =
		Enum.Material.Neon
end

function BUILD.eel(m, s)
	local n = 11
	for i = 0, n - 1 do
		local u = i / (n - 1)
		local z = (u - 0.45) * 2.6 * (s.long or 1)
		local fat = 0.55 * (1 - u * 0.72)
		local at = CFrame.new(math.sin(u * 7) * 0.32, math.cos(u * 5) * 0.16, z)
		piece(
			m,
			"Body",
			V(fat, fat, 0.5 * (s.long or 1)),
			at * CFrame.Angles(0, math.cos(u * 7) * 0.6, 0),
			if i % 2 == 0 then s.body else s.body:Lerp(s.accent, 0.35)
		)
		if i > 0 and i % 2 == 0 then
			fin(
				m,
				at * CFrame.new(0, fat * 0.6, 0) * CFrame.Angles(-0.5, 0, 0),
				V(0.07, 0.24, 0.36),
				s.accent
			)
		end
	end
	local head = -0.45 * 2.6 * (s.long or 1)
	piece(m, "Head", V(0.62, 0.56, 0.8), CFrame.new(0, 0.18, head - 0.15), s.body)
	eyes(m, 0.25, 0.28, head - 0.3, 0.2)
end

function BUILD.ray(m, s)
	piece(m, "Body", V(0.8, 0.4, 1.4), CFrame.new(), s.body)
	for _, x in { -1, 1 } do
		piece(
			m,
			"Wing",
			V(1.5, 0.16, 0.95),
			CFrame.new(x * 0.8, 0.08, 0) * CFrame.Angles(0, x * -0.35, x * 0.18),
			s.body
		)
		piece(
			m,
			"WingTip",
			V(0.6, 0.14, 0.4),
			CFrame.new(x * 1.4, 0.2, 0.22) * CFrame.Angles(0, x * -0.6, x * 0.3),
			s.accent
		)
		piece(m, "Horn", V(0.16, 0.16, 0.5), CFrame.new(x * 0.24, 0, -0.8), s.body)
	end
	piece(m, "Belly", V(0.7, 0.3, 1.2), CFrame.new(0, -0.09, 0), s.accent)
	piece(m, "Tail", V(0.09, 0.09, 1.5), CFrame.new(0, 0, 1.2), s.body)
	eyes(m, 0.3, 0.14, -0.5, 0.18)
end

function BUILD.jelly(m, s)
	piece(m, "Bell", V(1.3, 1, 1.3), CFrame.new(0, 0.35, 0), s.body).Transparency = 0.15
	piece(m, "Skirt", V(1.42, 0.3, 1.42), CFrame.new(0, 0.05, 0), s.accent)
	for i = 1, 8 do
		local a = i / 8 * math.pi * 2
		local long = 1 + (i % 3) * 0.25
		piece(
			m,
			"Arm",
			V(0.13, long, 0.13),
			CFrame.new(math.cos(a) * 0.42, -long / 2 + 0.05, math.sin(a) * 0.42)
				* CFrame.Angles(math.sin(a) * 0.15, 0, -math.cos(a) * 0.15),
			if i % 2 == 0 then s.body else s.accent
		)
	end
	eyes(m, 0.24, 0.3, -0.58, 0.2)
end

function BUILD.crab(m, s)
	piece(m, "Shell", V(1.6, 0.75, 1.1), CFrame.new(), s.body)
	piece(m, "Belly", V(1.4, 0.5, 0.95), CFrame.new(0, -0.16, 0), s.accent)
	for _, x in { -1, 1 } do
		piece(
			m,
			"Arm",
			V(0.6, 0.22, 0.22),
			CFrame.new(x * 0.95, 0.05, -0.45) * CFrame.Angles(0, x * 0.7, 0),
			s.body
		)
		piece(
			m,
			"Claw",
			V(0.42, 0.5, 0.7),
			CFrame.new(x * 1.2, 0.18, -0.9) * CFrame.Angles(0.2, x * 0.3, 0),
			s.body
		)
		piece(
			m,
			"Pincer",
			V(0.16, 0.2, 0.5),
			CFrame.new(x * 0.98, 0.22, -1.15) * CFrame.Angles(0.2, -x * 0.5, 0),
			s.accent
		)
		for k = 0, 2 do
			piece(
				m,
				"Leg",
				V(0.85, 0.15, 0.17),
				CFrame.new(x * 0.98, -0.28, -0.1 + k * 0.32)
					* CFrame.Angles(0, x * (k - 1) * -0.35, x * -0.55),
				s.body
			)
		end
		piece(m, "Stalk", V(0.1, 0.4, 0.1), CFrame.new(x * 0.24, 0.42, -0.42), s.body)
	end
	eyes(m, 0.24, 0.64, -0.45, 0.22)
end

function BUILD.kraken(m, s)
	piece(
		m,
		"Head",
		V(1.2, 1.5, 1.2),
		CFrame.new(0, 0.55, 0.1) * CFrame.Angles(-0.25, 0, 0),
		s.body
	)
	piece(m, "Brow", V(1.24, 0.4, 1), CFrame.new(0, 0.42, -0.12), s.body:Lerp(s.accent, 0.25))
	for i = 1, 8 do
		local a = (i + 0.5) / 8 * math.pi * 2
		for k = 0, 4 do
			local u = k / 4
			local r = 0.35 + u * 0.95
			local y = -0.15 - math.sin(u * math.pi * 0.8) * 0.55 + u * u * 0.42
			local fat = 0.36 * (1 - u * 0.66)
			piece(
				m,
				"Arm",
				V(fat, fat, 0.46),
				CFrame.new(math.cos(a + u * 0.5) * r, y, math.sin(a + u * 0.5) * r)
					* CFrame.Angles(0, -a - u * 0.5 + math.pi / 2, 0),
				if k % 2 == 0 then s.body else s.body:Lerp(s.accent, 0.4)
			)
		end
	end
	eyes(m, 0.34, 0.38, -0.5, 0.3)
end

function BUILD.star(m, s)
	piece(m, "Core", V(0.9, 0.9, 0.5), CFrame.new(), s.body)
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		local turn = CFrame.Angles(0, 0, a)
		piece(m, "Ray", V(0.55, 1.3, 0.36), turn * CFrame.new(0, 0.62, 0), s.body)
		piece(m, "Dots", V(0.16, 0.7, 0.2), turn * CFrame.new(0, 0.6, -0.14), s.accent)
	end
	eyes(m, 0.17, 0.08, -0.24, 0.2)
end

function BUILD.turtle(m, s)
	piece(m, "Shell", V(1.4, 0.75, 1.7), CFrame.new(0, 0.12, 0.05), s.body)
	piece(m, "Belly", V(1.3, 0.4, 1.5), CFrame.new(0, -0.1, 0), s.accent)
	for k = -1, 1 do
		piece(
			m,
			"Plate",
			V(0.6, 0.2, 0.42),
			CFrame.new(0, 0.42 - math.abs(k) * 0.08, k * 0.45),
			s.accent:Lerp(s.body, 0.35)
		)
	end
	piece(m, "Head", V(0.5, 0.46, 0.65), CFrame.new(0, 0.1, -1.05), s.accent)
	for _, x in { -1, 1 } do
		piece(
			m,
			"Flipper",
			V(1.1, 0.13, 0.42),
			CFrame.new(x * 0.95, 0, -0.45) * CFrame.Angles(0, x * -0.6, x * -0.2),
			s.accent
		)
		piece(
			m,
			"Foot",
			V(0.5, 0.12, 0.34),
			CFrame.new(x * 0.62, -0.02, 0.8) * CFrame.Angles(0, x * -0.9, 0),
			s.accent
		)
	end
	eyes(m, 0.21, 0.2, -1.18, 0.16)
end

function BUILD.penguin(m, s)
	piece(m, "Body", V(0.95, 1.35, 0.85), CFrame.new(), s.body)
	piece(m, "Belly", V(0.72, 1.05, 0.6), CFrame.new(0, -0.08, -0.18), s.accent)
	piece(m, "Head", V(0.74, 0.7, 0.7), CFrame.new(0, 0.8, -0.03), s.body)
	piece(m, "Beak", V(0.24, 0.16, 0.4), CFrame.new(0, 0.74, -0.45), c(0xF2A03D))
	for _, x in { -1, 1 } do
		piece(
			m,
			"Wing",
			V(0.16, 0.9, 0.42),
			CFrame.new(x * 0.53, 0.08, 0) * CFrame.Angles(0, 0, x * 0.4),
			s.body
		)
		piece(m, "Foot", V(0.36, 0.13, 0.5), CFrame.new(x * 0.24, -0.7, -0.14), c(0xF2A03D))
	end
	eyes(m, 0.2, 0.9, -0.28, 0.17)
end

function BUILD.walrus(m, s)
	BUILD.whale(m, { kind = "whale", body = s.body, accent = s.body:Lerp(s.accent, 0.3) })
	for _, x in { -1, 1 } do
		piece(m, "Cheek", V(0.5, 0.4, 0.4), CFrame.new(x * 0.22, -0.12, -1.12), s.accent)
		piece(m, "Tusk", V(0.13, 0.8, 0.13), CFrame.new(x * 0.24, -0.6, -1.2), s.accent)
	end
end

function BUILD.titan(m, s)
	piece(m, "Chest", V(1.5, 1.2, 1), CFrame.new(0, 0.3, 0), s.body)
	piece(m, "Hips", V(1, 0.7, 0.75), CFrame.new(0, -0.42, 0), s.body)
	piece(m, "Head", V(0.7, 0.66, 0.7), CFrame.new(0, 1.05, -0.12), s.body)
	piece(m, "Core", V(0.42, 0.42, 0.3), CFrame.new(0, 0.35, -0.45), s.accent).Material =
		Enum.Material.Neon
	for _, x in { -1, 1 } do
		piece(
			m,
			"Shoulder",
			V(0.75, 0.7, 0.75),
			CFrame.new(x * 0.9, 0.62, 0),
			s.body:Lerp(s.accent, 0.3)
		)
		piece(
			m,
			"Arm",
			V(0.42, 1, 0.42),
			CFrame.new(x * 1.08, 0.05, -0.08) * CFrame.Angles(0.25, 0, x * 0.15),
			s.body
		)
		piece(
			m,
			"Fist",
			V(0.6, 0.6, 0.6),
			CFrame.new(x * 1.15, -0.5, -0.25),
			s.body:Lerp(s.accent, 0.3)
		)
		piece(m, "Leg", V(0.5, 0.8, 0.55), CFrame.new(x * 0.34, -0.95, 0), s.body)
		piece(
			m,
			"Horn",
			V(0.16, 0.6, 0.16),
			CFrame.new(x * 0.3, 1.45, 0) * CFrame.Angles(0, 0, x * -0.5),
			s.accent
		)
	end
	eyes(m, 0.16, 1.1, -0.42, 0.17)
end

function FishSketch.has(id: string): boolean
	return SPECS[id] ~= nil
end

-- Модель величиной около size студов по самой длинной стороне, центр в нуле.
function FishSketch.create(id: string, size: number): Model?
	local s = SPECS[id]
	local build = if s then BUILD[s.kind] else nil
	if not s or not build then
		return nil
	end
	local model = Instance.new("Model")
	build(model, s)
	local cf, extents = model:GetBoundingBox()
	model.WorldPivot = cf.Rotation + cf.Position
	model:PivotTo(CFrame.new())
	model:ScaleTo(size / math.max(extents.X, extents.Y, extents.Z))
	return model
end

return FishSketch
