--!strict
-- Вёдра тренировки (этап «Ведро», 5 грейдов) по картинкам art/training/bucket/ref.
-- Ведро собирается из деталей: кольцо наклонных досок или пластин даёт сужающийся книзу корпус,
-- поверх — обручи, заклёпки, ободок, вода и ручка. С медного ведра рядом лужа с золотой рыбкой.
-- Анимации (подскок, брызги, капли, щупальце, рыбка) делает клиент: Controllers/TrainingFx.
-- Имена деталей и атрибуты Bucket (Rim, Height) читает клиент — не менять без него.
-- Есть модель (art/harbor/buckets.py) — ставится она, а из деталей остаётся только вода.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local Buckets = {}

local H = 3.2 -- высота
local RB = 1.7 -- радиус дна
local RT = 2.1 -- радиус верха
local TILT = math.atan((RT - RB) / H)
local WATER = H - 0.35
local FACETS = 28 -- граней у металлических вёдер: с 18 были видны швы

Buckets.Radius = RT + 0.2

type Props = { [string]: any }

local function r(y: number): number
	return RB + (RT - RB) * y / H
end

local function new(parent: Instance, props: Props, className: string?): BasePart
	local p = Instance.new((className or "Part") :: any) :: BasePart
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in props do
		(p :: any)[key] = value
	end
	p.Parent = parent
	return p
end

-- Вертикальный цилиндр с центром в cf.
local function cyl(parent: Instance, cf: CFrame, h: number, d: number, props: Props): BasePart
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(h, d, d)
	props.CFrame = cf * CFrame.Angles(0, 0, math.pi / 2)
	return new(parent, props)
end

local function ball(parent: Instance, pos: Vector3, d: number, props: Props): BasePart
	props.Shape = Enum.PartType.Ball
	props.Size = Vector3.one * d
	props.CFrame = CFrame.new(pos)
	return new(parent, props)
end

-- Эллипсоид: блок с мешем-сферой.
local function blob(parent: Instance, cf: CFrame, size: Vector3, props: Props): BasePart
	props.Size = size
	props.CFrame = cf
	local p = new(parent, props)
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	return p
end

-- Кадр на стенке ведра: угол a вокруг оси, высота y, сдвиг наружу out. −Z кадра смотрит наружу.
local function wall(base: CFrame, a: number, y: number, out: number): CFrame
	return base
		* CFrame.Angles(0, a, 0)
		* CFrame.new(0, y, -(r(y) + out))
		* CFrame.Angles(-TILT, 0, 0)
end

-- Кольцо из n пластин вокруг ведра (корпус, обручи, ободок).
local function ring(
	parent: Instance,
	base: CFrame,
	n: number,
	y: number,
	height: number,
	thick: number,
	out: number,
	props: Props,
	phase: number?,
	each: ((i: number, p: BasePart) -> ())?
)
	for i = 0, n - 1 do
		local a = (i + 0.5 + (phase or 0)) / n * math.pi * 2
		local rad = r(y) + out
		local copy = table.clone(props)
		copy.Size = Vector3.new(2 * rad * math.tan(math.pi / n) * 1.04, height, thick)
		copy.CFrame = wall(base, a, y, out - thick / 2)
		local p = new(parent, copy)
		if each then
			each(i, p)
		end
	end
end

local function rivets(
	parent: Instance,
	base: CFrame,
	n: number,
	y: number,
	out: number,
	d: number,
	props: Props
)
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		ball(parent, wall(base, a, y, out).Position, d, table.clone(props))
	end
end

local function bottom(parent: Instance, base: CFrame, props: Props)
	cyl(parent, base * CFrame.new(0, 0.15, 0), 0.3, RB * 2, props)
end

local function water(parent: Instance, base: CFrame, props: Props): BasePart
	props.Name = "Water"
	return cyl(parent, base * CFrame.new(0, WATER, 0), 0.08, (r(WATER) - 0.12) * 2, props)
end

-- Ручка-дуга от −X до +X над ведром. lean — наклон плоскости дуги к игроку (+Z), 0 — стоит.
local function handle(
	parent: Instance,
	base: CFrame,
	y: number,
	radius: number,
	lean: number,
	thick: number,
	props: Props,
	segments: number
): { Vector3 }
	local points = {}
	for i = 0, segments do
		local t = i / segments * math.pi
		local local3 = Vector3.new(-math.cos(t) * radius, math.sin(t) * radius, 0)
		local leaned = CFrame.Angles(lean, 0, 0) * local3
		table.insert(points, (base * CFrame.new(0, y, 0)).Position + base.Rotation * leaned)
	end
	for i = 1, segments do
		local a, b = points[i], points[i + 1]
		local copy = table.clone(props)
		copy.Size = Vector3.new(thick, thick, (b - a).Magnitude + thick * 0.6)
		copy.CFrame = CFrame.lookAt((a + b) / 2, b)
		new(parent, copy)
	end
	return points
end

local WATER_BLUE = {
	Color = Color3.fromRGB(46, 116, 160),
	Material = Enum.Material.SmoothPlastic,
	Reflectance = 0.18,
}

-- Грейды ------------------------------------------------------------------------------

local function wooden(m: Model, base: CFrame)
	local n = 12
	for i = 0, n - 1 do
		local a = (i + 0.5 - 0.5) / n * math.pi * 2 -- доска по центру на ±X держит ручку
		local ear = i == n / 4 or i == 3 * n / 4
		local len = H + (if ear then 0.6 else ((i * 7) % 3) * 0.08)
		new(m, {
			Name = "Stave",
			Size = Vector3.new(
				2 * r(H / 2) * math.tan(math.pi / n) * 1.03,
				len / math.cos(TILT),
				0.3
			),
			CFrame = wall(base, a, len / 2, -0.15),
			Color = if i % 2 == 0
				then Color3.fromRGB(165, 112, 66)
				else Color3.fromRGB(145, 96, 56),
			Material = Enum.Material.WoodPlanks,
		})
	end
	bottom(m, base, { Color = Color3.fromRGB(120, 80, 45), Material = Enum.Material.WoodPlanks })
	local iron =
		{ Name = "Hoop", Color = Color3.fromRGB(70, 70, 76), Material = Enum.Material.Metal }
	for _, y in { 0.75, 2.35 } do
		ring(m, base, n, y, 0.42, 0.12, 0.08, iron)
		rivets(
			m,
			base,
			4,
			y,
			0.12,
			0.2,
			{ Color = Color3.fromRGB(40, 40, 45), Material = Enum.Material.Metal }
		)
	end
	water(m, base, table.clone(WATER_BLUE))
	handle(m, base, H + 0.35, RT, 0.2, 0.24, {
		Name = "Handle",
		Color = Color3.fromRGB(196, 158, 100),
		Material = Enum.Material.Fabric,
	}, 12)
end

local TIN = Color3.fromRGB(150, 156, 162)

local function tin(m: Model, base: CFrame)
	local metal = { Name = "Wall", Color = TIN, Material = Enum.Material.Metal, Reflectance = 0.06 }
	ring(m, base, FACETS, H / 2, H / math.cos(TILT), 0.15, 0, metal)
	bottom(m, base, { Color = TIN:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Metal })
	local rib = {
		Name = "Rib",
		Color = TIN:Lerp(Color3.new(1, 1, 1), 0.15),
		Material = Enum.Material.Metal,
	}
	for _, y in { 1.7, 1.95, 2.2 } do
		ring(m, base, FACETS, y, 0.08, 0.08, 0.05, rib)
	end
	ring(m, base, FACETS, H - 0.05, 0.22, 0.22, 0.08, rib) -- закатанный край
	ring(m, base, FACETS, 0.12, 0.2, 0.14, 0.05, rib)
	-- Наклейка-рыбка спереди справа.
	local sticker = wall(base, math.pi - 0.55, 1.0, 0.03)
	blob(m, sticker * CFrame.new(0.1, 0, 0), Vector3.new(0.95, 0.5, 0.04), {
		Name = "Sticker",
		Color = Color3.fromRGB(70, 120, 170),
		Material = Enum.Material.SmoothPlastic,
	})
	new(m, {
		Name = "StickerTail",
		Size = Vector3.new(0.04, 0.45, 0.35),
		CFrame = sticker * CFrame.new(-0.5, 0, 0) * CFrame.Angles(0, math.pi / 2, 0),
		Color = Color3.fromRGB(70, 120, 170),
		Material = Enum.Material.SmoothPlastic,
	}, "WedgePart")
	ball(
		m,
		(sticker * CFrame.new(0.38, 0.06, -0.03)).Position,
		0.1,
		{ Color = Color3.new(1, 1, 1) }
	)
	water(m, base, table.clone(WATER_BLUE))
	local points = handle(m, base, H - 0.2, RT + 0.12, 0.25, 0.09, {
		Name = "Handle",
		Color = Color3.fromRGB(120, 125, 130),
		Material = Enum.Material.Metal,
	}, 14)
	-- Красная деревянная рукоятка на макушке дуги.
	local top = points[8]
	local dir = (points[9] - points[7]).Unit
	cyl(m, CFrame.lookAt(top, top + dir) * CFrame.Angles(math.pi / 2, 0, 0), 1.0, 0.36, {
		Name = "Grip",
		Color = Color3.fromRGB(190, 70, 55),
		Material = Enum.Material.Wood,
	})
	for _, s in { -1, 1 } do
		new(m, {
			Name = "Ear",
			Size = Vector3.new(0.12, 0.45, 0.35),
			CFrame = base * CFrame.new(s * (RT + 0.1), H - 0.25, 0),
			Color = TIN,
			Material = Enum.Material.Metal,
		})
	end
end

local COPPER = Color3.fromRGB(206, 112, 64)

local function copper(m: Model, base: CFrame)
	local metal =
		{ Name = "Wall", Color = COPPER, Material = Enum.Material.Metal, Reflectance = 0.15 }
	ring(m, base, FACETS, H / 2, H / math.cos(TILT), 0.16, 0, metal)
	bottom(
		m,
		base,
		{ Color = COPPER:Lerp(Color3.new(0, 0, 0), 0.25), Material = Enum.Material.Metal }
	)
	local band = {
		Name = "Band",
		Color = COPPER:Lerp(Color3.new(1, 0.8, 0.6), 0.15),
		Material = Enum.Material.Metal,
	}
	local stud = {
		Color = COPPER:Lerp(Color3.new(1, 1, 1), 0.2),
		Material = Enum.Material.Metal,
		Reflectance = 0.2,
	}
	for _, y in { 0.35, H - 0.55 } do
		ring(m, base, FACETS, y, 0.5, 0.1, 0.06, band)
		rivets(m, base, 14, y, 0.12, 0.17, stud)
	end
	ring(m, base, FACETS, H - 0.05, 0.2, 0.22, 0.08, band)
	-- Пятна патины.
	for i, a in { 0.6, 2.4, 4.1 } do
		blob(m, wall(base, a, 0.9 + i * 0.4, 0.01), Vector3.new(0.8, 0.35, 0.04), {
			Name = "Patina",
			Color = Color3.fromRGB(95, 160, 130),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.25,
		})
	end
	-- Латунный краник внизу спереди справа.
	local brass = {
		Name = "Tap",
		Color = Color3.fromRGB(205, 170, 75),
		Material = Enum.Material.Metal,
		Reflectance = 0.2,
	}
	local tap = wall(base, math.pi + 0.7, 0.95, 0)
	cyl(
		m,
		tap * CFrame.new(0, 0, -0.3) * CFrame.Angles(math.pi / 2, 0, 0),
		0.6,
		0.24,
		table.clone(brass)
	)
	cyl(m, tap * CFrame.new(0, -0.2, -0.55), 0.45, 0.2, table.clone(brass))
	cyl(m, tap * CFrame.new(0, 0.22, -0.3), 0.25, 0.1, table.clone(brass))
	new(m, {
		Name = "TapKey",
		Size = Vector3.new(0.45, 0.08, 0.08),
		CFrame = tap * CFrame.new(0, 0.36, -0.3),
		Color = brass.Color,
		Material = Enum.Material.Metal,
	})
	water(m, base, table.clone(WATER_BLUE))
	handle(
		m,
		base,
		H - 0.55,
		RT + 0.2,
		1.75,
		0.18,
		{ Name = "Handle", Color = COPPER, Material = Enum.Material.Metal, Reflectance = 0.15 },
		14
	)
	for _, s in { -1, 1 } do
		cyl(
			m,
			base * CFrame.new(s * (RT - 0.05), H - 0.55, 0) * CFrame.Angles(0, 0, math.pi / 2),
			0.18,
			0.5,
			{
				Name = "Mount",
				Color = Color3.fromRGB(205, 170, 75),
				Material = Enum.Material.Metal,
			}
		)
	end
end

local GOLD = Color3.fromRGB(196, 134, 28)

local function sparkles(part: BasePart, color: Color3, rate: number)
	local e = Instance.new("ParticleEmitter")
	e.Name = "Sparkles"
	e.Color = ColorSequence.new(color)
	e.LightEmission = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(0.8, 1.4)
	e.Speed = NumberRange.new(0.6, 1.2)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	e.Parent = part
end

local function golden(m: Model, base: CFrame)
	local metal = { Name = "Wall", Color = GOLD, Material = Enum.Material.Foil, Reflectance = 0.05 }
	ring(m, base, FACETS, H / 2, H / math.cos(TILT), 0.18, 0, metal)
	bottom(m, base, { Color = GOLD:Lerp(Color3.new(0, 0, 0), 0.2), Material = Enum.Material.Metal })
	local trim = {
		Name = "Trim",
		Color = GOLD:Lerp(Color3.new(1, 1, 1), 0.2),
		Material = Enum.Material.Metal,
		Reflectance = 0.08,
	}
	ring(m, base, FACETS, H - 0.1, 0.35, 0.28, 0.1, trim)
	ring(m, base, FACETS, 0.25, 0.4, 0.14, 0.06, trim)
	-- Волна по кругу из выпуклых бусин.
	local wave = {
		Name = "Wave",
		Color = Color3.fromRGB(222, 158, 44),
		Material = Enum.Material.Metal,
		Reflectance = 0.08,
	}
	for i = 0, 47 do
		local a = i / 48 * math.pi * 2
		local y = 1.45 + 0.28 * math.sin(a * 6)
		ball(m, wall(base, a, y, 0.05).Position, 0.24, table.clone(wave))
	end
	local w = water(m, base, {
		Color = Color3.fromRGB(40, 150, 150),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.15,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 255, 230)
	light.Range = 7
	light.Brightness = 0.35
	light.Parent = w
	sparkles(w, Color3.fromRGB(255, 240, 150), 4)
	local points = handle(m, base, H - 0.1, RT + 0.15, 0.2, 0.34, {
		Name = "Handle",
		Color = GOLD,
		Material = Enum.Material.Metal,
		Reflectance = 0.08,
	}, 12)
	local top = points[7]
	local dir = (points[8] - points[6]).Unit
	cyl(m, CFrame.lookAt(top, top + dir) * CFrame.Angles(math.pi / 2, 0, 0), 1.1, 0.55, {
		Name = "Grip",
		Color = GOLD:Lerp(Color3.new(1, 1, 1), 0.15),
		Material = Enum.Material.Metal,
		Reflectance = 0.08,
	})
end

local function diamond(m: Model, base: CFrame)
	local crystal = {
		Name = "Wall",
		Color = Color3.fromRGB(96, 170, 222),
		Material = Enum.Material.Ice,
		Transparency = 0.12,
		Reflectance = 0.1,
	}
	ring(m, base, 10, H / 2, H / math.cos(TILT), 0.3, 0, crystal)
	ring(m, base, 10, H - 0.3, 0.7, 0.5, 0.12, {
		Name = "Facet",
		Color = Color3.fromRGB(140, 202, 236),
		Material = Enum.Material.Ice,
		Reflectance = 0.14,
	}, 0.5)
	ring(m, base, 10, 0.2, 0.4, 0.4, 0.05, {
		Name = "Facet",
		Color = Color3.fromRGB(80, 150, 210),
		Material = Enum.Material.Ice,
	}, 0.5)
	bottom(m, base, {
		Color = Color3.fromRGB(140, 205, 255),
		Material = Enum.Material.Glass,
		Transparency = 0.3,
	})
	local w = water(m, base, {
		Color = Color3.fromRGB(70, 170, 205),
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.2,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(140, 230, 255)
	light.Range = 9
	light.Brightness = 0.45
	light.Parent = w
	sparkles(w, Color3.new(1, 1, 1), 7)
	local points = handle(m, base, H - 0.6, RT + 0.3, 1.8, 0.18, {
		Name = "Handle",
		Color = Color3.fromRGB(190, 195, 205),
		Material = Enum.Material.Metal,
		Reflectance = 0.3,
	}, 14)
	for _, i in { 3, 4, 5 } do
		ball(
			m,
			points[i],
			0.32,
			{ Name = "Gem", Color = Color3.fromRGB(90, 200, 235), Material = Enum.Material.Neon }
		)
	end
end

-- Лужа с золотой рыбкой рядом с ведром (с медного и выше).
local function puddle(m: Model, base: CFrame)
	local spot = base * CFrame.new(RT + 1.9, 0, 0.6)
	-- Рядом может быть трава выше песка: ставим лужу на настоящую землю.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { m }
	local hit =
		workspace:Raycast(spot.Position + Vector3.new(0, 6, 0), Vector3.new(0, -12, 0), params)
	if hit then
		spot = spot.Rotation + hit.Position
	end
	for i, d in { 3.0, 1.8, 1.4 } do
		local off = ({ Vector3.zero, Vector3.new(1.2, 0, 0.7), Vector3.new(-0.9, 0, -0.9) })[i]
		cyl(m, spot * CFrame.new(off.X, 0.03, off.Z), 0.05, d, {
			Name = "Puddle",
			Color = Color3.fromRGB(70, 124, 150),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.35,
			Reflectance = 0.3,
		})
	end
	local fish = Instance.new("Model")
	fish.Name = "GoldFish"
	local gold = Color3.fromRGB(226, 122, 14)
	-- Лежит на боку: длина по X, «высота» рыбы по Z, толщина по Y.
	local body = blob(fish, spot * CFrame.new(0, 0.22, 0), Vector3.new(1.7, 0.5, 0.95), {
		Name = "Body",
		Color = gold,
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.05,
	})
	new(fish, {
		Name = "Tail",
		Size = Vector3.new(0.12, 0.7, 0.55),
		CFrame = spot * CFrame.new(-0.85, 0.22, 0) * CFrame.Angles(0, math.pi / 2, math.pi / 2),
		Color = Color3.fromRGB(255, 140, 30),
		Material = Enum.Material.SmoothPlastic,
	}, "WedgePart")
	ball(
		fish,
		(spot * CFrame.new(0.42, 0.42, -0.12)).Position,
		0.16,
		{ Name = "Eye", Color = Color3.new(1, 1, 1) }
	)
	ball(
		fish,
		(spot * CFrame.new(0.45, 0.48, -0.13)).Position,
		0.08,
		{ Name = "Pupil", Color = Color3.new(0, 0, 0) }
	)
	fish.PrimaryPart = body
	fish.Parent = m
end

local GRADES = { wooden, tin, copper, golden, diamond }

type Skin = { model: string, water: Color3, light: Color3?, glow: number?, sparkles: number? }
-- Модели грейдов; у золотого и алмазного вода светится и искрится, как в наброске.
local SKINS: { Skin } = {
	{ model = "bucket_wooden", water = WATER_BLUE.Color },
	{ model = "bucket_tin", water = WATER_BLUE.Color },
	{ model = "bucket_copper", water = WATER_BLUE.Color },
	{
		model = "bucket_golden",
		water = Color3.fromRGB(40, 150, 150),
		light = Color3.fromRGB(120, 255, 230),
		glow = 0.35,
		sparkles = 4,
	},
	{
		model = "bucket_diamond",
		water = Color3.fromRGB(70, 170, 205),
		light = Color3.fromRGB(140, 230, 255),
		glow = 0.45,
		sparkles = 7,
	},
}

local function modelled(m: Model, base: CFrame, skin: Skin): boolean
	if not Skins.place(skin.model, base, m) then
		return false
	end
	local w = water(m, base, {
		Color = skin.water,
		Material = Enum.Material.SmoothPlastic,
		Reflectance = 0.18,
	})
	if skin.light then
		local light = Instance.new("PointLight")
		light.Color = skin.light
		light.Range = 8
		light.Brightness = skin.glow or 0.4
		light.Shadows = false
		light.Parent = w
		sparkles(w, Color3.new(1, 1, 0.9), skin.sparkles or 4)
	end
	return true
end

-- Строит ведро грейда grade: подмодель Bucket (её подбрасывает клиент) и, с медного, лужу.
function Buckets.build(stage: Model, base: CFrame, grade: number)
	local bucket = Instance.new("Model")
	bucket.Name = "Bucket"
	bucket:SetAttribute("Rim", RT)
	bucket:SetAttribute("Height", H)
	local i = math.clamp(grade, 1, #GRADES)
	if not modelled(bucket, base, SKINS[i]) then
		GRADES[i](bucket, base)
	end
	bucket.Parent = stage
	if grade >= 3 then
		puddle(stage, base)
	end
end

return Buckets
