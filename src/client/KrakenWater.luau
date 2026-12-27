--!strict
-- Вода под воротами Кракена и само стекло. Мутная вода — стопка прозрачных кругов цвета мути:
-- чем глубже предмет, тем больше кругов над ним и тем хуже его видно. По ним плывут клубы ила.
-- На стекле — плоский экран (SurfaceGui): запотевшие края, капли, следы присосок, дыхание.
-- Когда Кракен снаружи — осколки, пена, всплески, водоворот. Ушёл — люк закрывается: лепестки по
-- кругу, один за другим, выезжают из-под обода, потом снизу вкручивается замок.
-- Кто и когда — решает Controllers/Kraken, здесь только рисование. Всё на клиенте.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KrakenCracks = require(script.Parent.KrakenCracks)
local Ui = require(script.Parent.Ui)

local KrakenWater = {}

local K = Config.Harbor.Kraken
local F = Config.Kraken
local TOP = Config.Harbor.LandHeight + 0.35
local CENTER = Vector3.new(K.X, TOP, K.Z)
local GLASS = -0.85 -- низ стекла, от TOP
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local RING = "rbxasset://textures/particles/explosion01_shockwave_main.dds"
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local FX = "rbxassetid://78942174966084" -- art/ui/fx.png: сияние, кольца, пузыри

local LAYERS = { 1, 1.8, 2.7, 3.7, 4.9, 6.3, 8, 10, 12.4 } -- глубина кругов мути
local MURK = 0.2 -- какую долю света съедает студ воды
local PANE = 30 -- сторона плоского экрана на стекле, студов
-- Люк закрывается: через сколько секунд трогается следующий лепесток, сколько едет, откуда и на
-- какой глубине. Замок идёт следом и вкручивается.
local NEXT, SLIDE, AWAY, UNDER = 0.36, 0.95, 15.8, 1.05
local SCREW, TURNS, WELL = 0.9, 1.25, 2.8
local PRINT_LIFE = 7 -- сколько секунд виден след присоски

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local CALM_TOP, CALM_DEEP = rgb(12, 48, 50), rgb(2, 14, 18)
local FURY_TOP, FURY_DEEP = rgb(66, 14, 28), rgb(16, 3, 8)
-- Свет из глубины: на нём видно тень, когда Кракен проплывает.
local CALM_GLOW, FURY_GLOW = rgb(30, 100, 94), rgb(140, 40, 40)

-- Настроение воды за кадр: злость (вода краснеет), открыт ли люк, бурление, водоворот, чернила,
-- свет из глубины.
export type Mood = {
	anger: number,
	open: number, -- 1 — открыт, 0 — закрыт, между ними закрывается
	churn: number,
	whirl: number,
	ink: number,
	glow: number,
}

export type Water = {
	root: Folder,
	step: (dt: number, now: number, mood: Mood) -> (),
	slap: (at: Vector3, force: number) -> (),
	print: (at: Vector3, size: number) -> (),
	crack: (at: Vector3, force: number, life: number) -> (),
	breath: (at: Vector3, amount: number) -> (),
	bubble: (at: Vector3, count: number) -> (),
	shatter: () -> (),
	splash: (at: Vector3, scale: number) -> (),
	wave: (scale: number) -> (),
}

local function keys(points: { { number } }): NumberSequence
	local list = {}
	for i, p in points do
		list[i] = NumberSequenceKeypoint.new(p[1], p[2])
	end
	return NumberSequence.new(list)
end

type Leaf =
	{ frame: CFrame, parts: { BasePart }, rest: { CFrame }, landed: boolean, shown: boolean }

-- seal(i) — лепесток i поехал на место; после восьми — замок (9).
function KrakenWater.build(gate: Model, seal: (index: number) -> ()): Water
	local root = Instance.new("Folder")
	root.Name = "KrakenWater"
	local rng = Random.new(8)
	local floor = gate:WaitForChild("WellFloor") :: BasePart
	local walls: { BasePart } = {}
	local leaves: { Leaf } = {} -- восемь лепестков и замок
	local lamp: BasePart? = nil
	for _, inst in gate:GetChildren() do
		if inst:IsA("BasePart") then
			if inst.Name == "Well" then
				table.insert(walls, inst)
			end
		end
	end

	local hatch = gate:WaitForChild("Hatch")
	for i = 1, 9 do
		local model = hatch:WaitForChild(if i < 9 then "Petal" .. i else "Lock")
		local leaf: Leaf = {
			frame = model:GetAttribute("Frame") :: CFrame,
			parts = {},
			rest = {},
			landed = true,
			shown = true,
		}
		for _, inst in model:GetDescendants() do
			if inst:IsA("BasePart") then
				local rest = leaf.frame:ToObjectSpace(inst.CFrame)
				table.insert(leaf.parts, inst)
				table.insert(leaf.rest, rest)
				if inst.Name == "LockLamp" then
					lamp = inst
				end
			end
		end
		leaves[i] = leaf
	end
	-- Светильник напротив каждого лепестка.
	local lamps: { [number]: BasePart } = {}
	for _, inst in gate:GetChildren() do
		if inst.Name == "RimLamp" and inst:IsA("BasePart") then
			local out = inst.Position - CENTER
			lamps[math.floor(math.atan2(out.Z, out.X) / math.pi * 4 + 8) % 8 + 1] = inst
		end
	end

	local function piece(props: { [string]: any }): BasePart
		props.Anchored = true
		props.CanCollide = false
		props.CanQuery = false
		props.CanTouch = false
		props.CastShadow = false
		props.Parent = root
		return Ui.new("Part", props)
	end
	local function flat(name: string, y: number, radius: number, props: { [string]: any }): BasePart
		props.Name = name
		props.Shape = Enum.PartType.Cylinder
		props.Size = Vector3.new(0.05, radius * 2, radius * 2)
		props.CFrame = CFrame.new(CENTER + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.pi / 2)
		return piece(props)
	end

	-- Муть -------------------------------------------------------------------------------------

	floor.Material = Enum.Material.Neon
	for _, wall in walls do
		wall.Material = Enum.Material.Neon
	end
	local layers: { BasePart } = {}
	for i, depth in LAYERS do
		local gap = depth - (if i > 1 then LAYERS[i - 1] else 0)
		layers[i] = flat("Murk", -depth, K.Radius + 0.6, {
			Material = Enum.Material.Neon, -- без бликов: блик на каждом слое выдавал бы стопку
			Transparency = math.exp(-MURK * gap),
		})
	end
	-- Клубы ила лежат плашмя и медленно плывут: вода живая, а границы слоёв не видны.
	local silts: { ParticleEmitter } = {}
	for i, depth in { 1.6, 4.4 } do
		local holder = piece({
			Name = "Silt",
			Size = Vector3.new(K.Radius * 1.5, 1.4, K.Radius * 1.5),
			Position = CENTER - Vector3.new(0, depth, 0),
			Transparency = 1,
		})
		silts[i] = Ui.new("ParticleEmitter", {
			Texture = SMOKE,
			LightInfluence = 1,
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.zero,
			Speed = NumberRange.new(0.02),
			Lifetime = NumberRange.new(8, 12),
			Rate = 1.6,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-7, 7),
			Size = keys({ { 0, 6 }, { 1, 12 } }),
			Transparency = keys({ { 0, 1 }, { 0.25, 0.72 }, { 0.75, 0.78 }, { 1, 1 } }),
			Parent = holder,
		})
	end
	-- Пузыри поднимаются из глубины и лопаются о стекло.
	local bubbler = piece({ Name = "Bubbles", Size = Vector3.new(4, 0.5, 4), Transparency = 1 })
	local bubbles = Ui.new("ParticleEmitter", {
		Texture = Config.Harbor.Aquarium.Textures.Bubble,
		Color = ColorSequence.new(rgb(190, 240, 240)),
		LightInfluence = 0.6,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(14, 14),
		Speed = NumberRange.new(2.4, 4.4),
		Lifetime = NumberRange.new(1.2, 1.7),
		Rate = 0,
		Size = keys({ { 0, 0.3 }, { 0.9, 1.1 }, { 1, 1.6 } }),
		Transparency = keys({ { 0, 1 }, { 0.2, 0.35 }, { 0.9, 0.3 }, { 1, 1 } }),
		Parent = bubbler,
	})

	-- Стекло: экран для следов ---------------------------------------------------------------------

	local pane = piece({
		Name = "Pane",
		Size = Vector3.new(PANE, 0.05, PANE),
		Position = CENTER + Vector3.new(0, 0.01, 0),
		Transparency = 1,
	})
	local canvas = Ui.new("SurfaceGui", {
		Face = Enum.NormalId.Top,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 24,
		LightInfluence = 0.75,
		MaxDistance = 130,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = pane,
	})
	local function spot(at: Vector3): UDim2
		return UDim2.fromScale((at.X - K.X) / PANE + 0.5, (at.Z - K.Z) / PANE + 0.5)
	end
	local function stamp(rect: Vector2, size: Vector2, props: { [string]: any }): ImageLabel
		props.BackgroundTransparency = 1
		props.AnchorPoint = Vector2.new(0.5, 0.5)
		props.Image = FX
		props.ImageRectOffset = rect
		props.ImageRectSize = size
		props.Parent = canvas
		return Ui.new("ImageLabel", props)
	end
	local GLOW, GLOW_SIZE = Vector2.zero, Vector2.new(256, 256)
	local SUCKER, SUCKER_SIZE = Vector2.new(227, 269), Vector2.new(58, 58)
	local DROP, DROP_SIZE = Vector2.new(473, 565), Vector2.new(60, 60)

	-- Разводы испарины по всему стеклу, обрезаны по кругу.
	local mist = Ui.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Config.Harbor.Aquarium.Textures.Glass,
		ImageColor3 = rgb(196, 226, 226),
		ImageTransparency = 0.52,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromScale(0.62, 0.62),
		ZIndex = 1,
		Parent = canvas,
	})
	Ui.round(mist, UDim.new(0.5, 0))
	-- Запотевшие края: стекло у обода холоднее.
	local haze: { ImageLabel } = {}
	for i = 1, 14 do
		local a = i / 14 * math.pi * 2
		haze[i] = stamp(GLOW, GLOW_SIZE, {
			Position = spot(CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * (K.Radius - 1.2)),
			Size = UDim2.fromScale(11 / PANE, 11 / PANE),
			ImageColor3 = rgb(196, 224, 224),
			ImageTransparency = 0.66,
			ZIndex = 1,
		})
	end
	local breaths: { ImageLabel } = {}
	for i = 1, 2 do
		breaths[i] = stamp(GLOW, GLOW_SIZE, {
			ImageColor3 = rgb(226, 242, 240),
			ImageTransparency = 1,
			ZIndex = 2,
		})
	end

	type Drop = { image: ImageLabel, at: Vector2, size: number, slide: Vector2 }
	local drops: { Drop } = {}
	local function freshDrop(drop: Drop)
		-- К краям капель больше: там стекло холоднее.
		local a = rng:NextNumber(0, math.pi * 2)
		local r = (K.Radius - 0.8) * rng:NextNumber() ^ 0.42
		drop.at = Vector2.new(math.cos(a), math.sin(a)) * r
		drop.size = rng:NextNumber(0.12, 0.3)
		drop.slide = Vector2.zero
	end
	for i = 1, 90 do
		local drop: Drop = {
			image = stamp(DROP, DROP_SIZE, {
				ImageColor3 = rgb(214, 240, 242),
				ImageTransparency = 0.42,
				Rotation = 0,
				ZIndex = 4,
			}),
			at = Vector2.zero,
			size = 0.2,
			slide = Vector2.zero,
		}
		freshDrop(drop)
		drop.size = rng:NextNumber(0.14, 0.62)
		drops[i] = drop
	end
	local function showDrop(drop: Drop)
		drop.image.Position = UDim2.fromScale(drop.at.X / PANE + 0.5, drop.at.Y / PANE + 0.5)
		drop.image.Size = UDim2.fromScale(drop.size / PANE, drop.size / PANE)
	end
	for _, drop in drops do
		showDrop(drop)
	end

	type Print = { image: ImageLabel, born: number, size: number }
	local prints: { Print } = {}
	for i = 1, 150 do
		prints[i] = {
			image = stamp(SUCKER, SUCKER_SIZE, {
				ImageColor3 = rgb(226, 244, 244),
				ImageTransparency = 1,
				Visible = false,
				ZIndex = 3,
			}),
			born = -100,
			size = 1,
		}
	end
	local nextPrint = 1

	-- Круги от удара по стеклу.
	type Ripple = { image: ImageLabel, born: number, force: number }
	local ripples: { Ripple } = {}
	for i = 1, 4 do
		ripples[i] = {
			image = Ui.new("ImageLabel", {
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Image = RING,
				ImageColor3 = rgb(214, 246, 248),
				ImageTransparency = 1,
				ZIndex = 5,
				Parent = canvas,
			}),
			born = -100,
			force = 1,
		}
	end
	local nextRipple = 1

	local cracks = KrakenCracks.build(piece, CENTER, K.Radius)

	-- Люк открыт ----------------------------------------------------------------------------------

	local function foam(size: number, life: number, props: { [string]: any }): ParticleEmitter
		props.Texture = SMOKE
		props.Color = props.Color or ColorSequence.new(rgb(150, 198, 206))
		props.LightInfluence = 0.3
		props.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
		props.EmissionDirection = Enum.NormalId.Top
		props.SpreadAngle = Vector2.zero
		props.Speed = NumberRange.new(0.02)
		props.Lifetime = NumberRange.new(life * 0.7, life)
		props.Rotation = NumberRange.new(0, 360)
		props.Size = keys({ { 0, size * 0.4 }, { 1, size } })
		props.Transparency = keys({ { 0, 0.55 }, { 0.5, 0.7 }, { 1, 1 } })
		return Ui.new("ParticleEmitter", props)
	end
	local surface = piece({
		Name = "Surface",
		Size = Vector3.new(K.Radius * 1.4, 0.2, K.Radius * 1.4),
		Position = CENTER - Vector3.new(0, 0.35, 0),
		Transparency = 1,
	})
	local froth = foam(6, 1.8, {
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rate = 0,
		Parent = surface,
	})
	local spray = Ui.new("ParticleEmitter", {
		Texture = SMOKE,
		Color = ColorSequence.new(rgb(168, 212, 222)),
		LightInfluence = 0.3,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(24, 24),
		Speed = NumberRange.new(9, 19),
		Acceleration = Vector3.new(0, -44, 0),
		Lifetime = NumberRange.new(0.5, 0.9),
		Rate = 0,
		Size = NumberSequence.new(1, 0.2),
		Transparency = NumberSequence.new(0.2, 0.9),
		Parent = surface,
	})
	-- Чернила: чёрное облако в воде, когда Кракен удирает.
	local ink = foam(15, 3.4, {
		Color = ColorSequence.new(rgb(10, 8, 24)),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rate = 0,
		Parent = surface,
	})
	-- Водоворот: рукава пены бегут по спирали к середине.
	local arms: { { part: BasePart, foam: ParticleEmitter } } = {}
	for i = 1, 4 do
		local part = piece({ Name = "Whirl", Size = Vector3.one * 0.4, Transparency = 1 })
		arms[i] = { part = part, foam = foam(3, 1, { Rate = 0, Parent = part }) }
	end

	-- Люк ------------------------------------------------------------------------------------

	local dust: ParticleEmitter = Ui.new("ParticleEmitter", {
		Texture = SMOKE,
		Enabled = false,
		Color = ColorSequence.new(rgb(214, 190, 150)),
		LightInfluence = 0.9,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(70, 70),
		Speed = NumberRange.new(3, 9),
		Drag = 3,
		Acceleration = Vector3.new(0, -5, 0),
		Lifetime = NumberRange.new(0.5, 1.1),
		Rotation = NumberRange.new(0, 360),
		Size = keys({ { 0, 0.6 }, { 1, 2.6 } }),
		Transparency = keys({ { 0, 0.5 }, { 0.5, 0.75 }, { 1, 1 } }),
	})
	local sparks: ParticleEmitter = Ui.new("ParticleEmitter", {
		Texture = SPARK,
		Enabled = false,
		Color = ColorSequence.new(rgb(255, 236, 170), rgb(255, 150, 60)),
		LightEmission = 1,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(65, 65),
		Speed = NumberRange.new(8, 22),
		Acceleration = Vector3.new(0, -46, 0),
		Lifetime = NumberRange.new(0.25, 0.6),
		Size = NumberSequence.new(0.34, 0),
	})
	local LIT, ALERT = rgb(90, 230, 255), rgb(255, 70, 50)
	local flashes: { number } = table.create(8, -9)

	-- Пыль и искры у края каждого лепестка и вокруг замка: у каждого места свои, иначе все частицы
	-- кадра вылетают из последнего.
	type Vent = { dust: ParticleEmitter, sparks: ParticleEmitter }
	local vents: { Vent } = {}
	for i = 1, 16 do
		local a = ((i - 1) % 8 + 0.5) / 8 * math.pi * 2
		local radius = if i <= 8 then K.Radius - 0.1 else 3.1
		local mouth = Ui.new("Attachment", { Name = "HatchVent", Parent = workspace.Terrain })
		mouth.WorldPosition = CENTER + Vector3.new(math.cos(a) * radius, 0.15, math.sin(a) * radius)
		local vent = { dust = dust:Clone(), sparks = sparks:Clone() }
		vent.dust.Parent, vent.sparks.Parent = mouth, mouth
		vents[i] = vent
	end
	local function grit(i: number, sandy: number, fire: number)
		vents[i].dust:Emit(sandy)
		vents[i].sparks:Emit(fire)
	end

	local function show(leaf: Leaf, on: boolean)
		if leaf.shown ~= on then
			leaf.shown = on
			for _, part in leaf.parts do
				part.LocalTransparencyModifier = if on then 0 else 1
			end
		end
	end

	local function put(leaf: Leaf, move: CFrame)
		local frames: { CFrame } = {}
		for n, rest in leaf.rest do
			frames[n] = leaf.frame * move * rest
		end
		workspace:BulkMoveTo(leaf.parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end

	-- t — секунд с начала закрывания. Меньше нуля — люк открыт.
	local function close(t: number)
		for i, leaf in leaves do
			local at = t - (i - 1) * NEXT - (if i == 9 then SLIDE - NEXT else 0)
			local long = if i == 9 then SCREW else SLIDE
			local x = at / long
			if x <= 0 then
				leaf.landed = false
				show(leaf, false)
				continue
			end
			if leaf.landed then
				continue
			end
			if not leaf.shown then
				show(leaf, true)
				seal(i)
			end
			x = math.min(x, 1)
			if i == 9 then
				-- Поднимается, прокручиваясь, проскакивает чуть выше и с силой садится.
				local up = math.min(x / 0.8, 1)
				up = up * up * (3 - 2 * up)
				local over = 0.55 * math.sin(math.clamp((x - 0.45) / 0.55, 0, 1) * math.pi)
				put(
					leaf,
					CFrame.new(0, -WELL * (1 - up) + over, 0)
						* CFrame.Angles(0, (1 - up) * TURNS * math.pi * 2, 0)
				)
			else
				-- Едет низко, под ободом, у середины тормозит и поднимается вровень.
				local far = math.max(1 - x / 0.86, 0) ^ 2.2
				local low = 1 - math.clamp((x - 0.72) / 0.28, 0, 1)
				put(leaf, CFrame.new(AWAY * far, -UNDER * low * low * (3 - 2 * low), 0))
			end
			if x >= 1 then
				leaf.landed = true
				put(leaf, CFrame.identity)
				if i < 9 then
					flashes[i] = os.clock()
					grit(i, 10, 9)
				else
					for k = 1, 8 do
						grit(k, 7, 0)
						grit(k + 8, 3, 6)
					end
				end
			end
		end
	end

	-- Лампы: пока люк открыт — красные, встал лепесток — его лампа вспыхнула и снова бирюзовая.
	local function shine()
		for i, one in lamps do
			local since = os.clock() - (flashes[i] or -9)
			local color = if leaves[i] and leaves[i].landed then LIT else ALERT
			one.Color = color:Lerp(Color3.new(1, 1, 1), 0.85 * math.max(1 - since / 0.5, 0))
		end
	end

	local lastInk = 0
	local wasOpen = false
	local cursor = 0
	local lastTint = -1

	local function step(dt: number, now: number, mood: Mood)
		-- Цвет мути: спокойная — тёмная зелень, перед прорывом — бурая.
		-- Слои светятся сами, поэтому ночью их гасим.
		local day = math.clamp(Lighting:GetSunDirection().Y * 4 + 0.6, 0, 1)
		local tint = math.floor(mood.anger * 40 + 0.5)
			+ math.floor(mood.ink * 40 + 0.5) * 100
			+ math.floor(day * 20 + 0.5) * 10000
			+ math.floor(mood.glow * 60 + 0.5) * 1000000
		if tint ~= lastTint then
			lastTint = tint
			local black = rgb(4, 4, 12)
			local night = 0.45 + 0.55 * day
			local function tone(calm: Color3, fury: Color3): Color3
				return black:Lerp(calm:Lerp(fury, mood.anger):Lerp(black, mood.ink * 0.8), night)
			end
			local top, deep = tone(CALM_TOP, FURY_TOP), tone(CALM_DEEP, FURY_DEEP)
			if lamp then
				lamp.Color = rgb(90, 230, 255):Lerp(rgb(255, 60, 50), mood.anger)
			end
			local light = CALM_GLOW:Lerp(FURY_GLOW, mood.anger):Lerp(black, 1 - night)
			for i, layer in layers do
				local down = (i - 1) / (#layers - 1)
				layer.Color = top:Lerp(deep, down ^ 0.6)
					:Lerp(light, mood.glow * math.clamp(down * 1.5 - 0.35, 0, 1))
			end
			floor.Color = deep:Lerp(light, mood.glow)
			for _, wall in walls do
				wall.Color = deep:Lerp(top, 0.18):Lerp(light, mood.glow * 0.35)
			end
			for i, silt in silts do
				silt.Color =
					ColorSequence.new(top:Lerp(if i == 1 then rgb(86, 128, 118) else deep, 0.4))
			end
		end

		-- Люк: его нет, пока Кракен снаружи, потом он закрывается.
		local open = mood.open > 0
		if open or wasOpen then
			close(if open and mood.open >= 1 then -1 else (1 - mood.open) * F.Close)
			shine()
		end
		if open ~= wasOpen then
			wasOpen = open
			canvas.Enabled = not open
			cracks.clear()
		end
		froth.Rate = 18 * mood.churn
		spray.Rate = 40 * mood.churn
		if mood.ink > 0.05 and now - lastInk > 0.16 then
			lastInk = now
			ink:Emit(1)
		end
		for i, arm in arms do
			local spin = now * 3.4 + i / #arms * math.pi * 2
			local pull = (now * 0.55 + i * 0.37) % 1
			local r = (K.Radius - 2) * (1 - pull) ^ 0.8
			arm.part.Position = CENTER
				+ Vector3.new(math.cos(spin + pull * 5) * r, -0.3, math.sin(spin + pull * 5) * r)
			arm.foam.Rate = 34 * mood.whirl
		end

		if open then
			return
		end
		-- Конденсат: края дышат, капли понемногу растут; большая капля срывается вниз.
		for i, image in haze do
			image.ImageTransparency = 0.64 + 0.08 * math.sin(now * 0.4 + i * 1.7)
		end
		for _ = 1, 3 do
			cursor = cursor % #drops + 1
			local drop = drops[cursor]
			drop.size += rng:NextNumber(0, 0.012)
			if drop.size > 0.78 then
				freshDrop(drop)
			end
			showDrop(drop)
		end
		for _, drop in drops do
			if drop.slide.Magnitude > 0.02 then
				drop.at += drop.slide * dt
				drop.slide *= math.exp(-4 * dt)
				if drop.at.Magnitude > K.Radius - 0.6 then
					freshDrop(drop)
				end
				showDrop(drop)
			end
		end
		for _, ripple in ripples do
			local t = (now - ripple.born) / 0.7
			if t >= 0 and t < 1 then
				local size = (4 + 22 * (1 - (1 - t) ^ 2)) * ripple.force / PANE
				ripple.image.Size = UDim2.fromScale(size, size)
				ripple.image.ImageTransparency = 0.35 + 0.65 * t
			elseif ripple.image.ImageTransparency < 1 then
				ripple.image.ImageTransparency = 1
			end
		end
		for _, mark in prints do
			if mark.image.Visible then
				local t = (now - mark.born) / PRINT_LIFE
				if t >= 1 then
					mark.image.Visible = false
				else
					-- Отлипла: кольцо чуть сжимается, потом медленно тает.
					local pop = 1 + 0.35 * math.exp(-t * PRINT_LIFE * 9)
					mark.image.Size =
						UDim2.fromScale(mark.size * pop / PANE, mark.size * pop / PANE)
					mark.image.ImageTransparency = 0.38 + 0.62 * t ^ 1.4
				end
			end
		end
		cracks.step(now)
	end

	local water: Water = {
		root = root,
		step = step,
		slap = function(at: Vector3, force: number)
			local ripple = ripples[nextRipple]
			nextRipple = nextRipple % #ripples + 1
			ripple.image.Position = spot(at)
			ripple.born, ripple.force = workspace:GetServerTimeNow(), force
			local p = Vector2.new(at.X - K.X, at.Z - K.Z)
			for _, drop in drops do
				local away = drop.at - p
				local far = away.Magnitude
				if far < 9 * force then
					local dir = if far > 0.1 then away.Unit else Vector2.new(1, 0)
					drop.slide = dir * (9 * force - far) * rng:NextNumber(0.6, 1.4)
				end
			end
		end,
		print = function(at: Vector3, size: number)
			local mark = prints[nextPrint]
			nextPrint = nextPrint % #prints + 1
			mark.born, mark.size = workspace:GetServerTimeNow(), size
			mark.image.Position = spot(at)
			mark.image.Rotation = rng:NextNumber(0, 360)
			mark.image.Visible = true
		end,
		crack = function(at: Vector3, force: number, life: number)
			cracks.hit(at, force, life)
		end,
		breath = function(at: Vector3, amount: number)
			for i, image in breaths do
				local size = (6 + 5 * amount) * (if i == 1 then 1 else 0.7)
				image.Position =
					spot(at + Vector3.new(if i == 1 then 1.2 else -2.4, 0, i * 1.4 - 2))
				image.Size = UDim2.fromScale(size / PANE, size / PANE)
				image.ImageTransparency = 1 - 0.55 * amount
			end
		end,
		bubble = function(at: Vector3, count: number)
			bubbler.Position = Vector3.new(at.X, TOP + GLASS - 5, at.Z)
			bubbles:Emit(count)
		end,
		-- Прорыв: балки и стекло разлетаются, вода бьёт столбом.
		shatter = function()
			local function fling(part: BasePart, out: Vector3, power: number)
				part.Anchored = false
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.CastShadow = false
				part.LocalTransparencyModifier = 0
				part.Parent = root
				part.AssemblyLinearVelocity = out * rng:NextNumber(14, 34) * power
					+ Vector3.new(0, rng:NextNumber(46, 84) * power, 0)
				part.AssemblyAngularVelocity = Vector3.new(
					rng:NextNumber(-12, 12),
					rng:NextNumber(-12, 12),
					rng:NextNumber(-12, 12)
				)
				Debris:AddItem(part, 2.6)
			end
			for i, leaf in leaves do
				for n, part in leaf.parts do
					if part.Name ~= "Pane" then
						local copy = part:Clone()
						copy.CFrame = leaf.frame * leaf.rest[n]
						fling(copy, if i < 9 then leaf.frame.XVector else Vector3.zAxis, 1.1)
					end
				end
			end
			for i = 1, 22 do
				local a = i / 22 * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
				local out = Vector3.new(math.cos(a), 0, math.sin(a))
				local shard = Ui.new("WedgePart", {
					Name = "Shard",
					Size = Vector3.new(0.25, rng:NextNumber(1.4, 3.4), rng:NextNumber(1.2, 3)),
					CFrame = CFrame.new(CENTER + out * rng:NextNumber(3, K.Radius - 2))
						* CFrame.Angles(rng:NextNumber(0, 6), rng:NextNumber(0, 6), 0),
					Color = rgb(170, 232, 240),
					Material = Enum.Material.SmoothPlastic,
					Transparency = 0.45,
					Reflectance = 0.25,
				})
				fling(shard, out, 1)
			end
		end,
		-- Взлетает на четыре студа за единицу силы, поэтому скорость растёт как корень из неё.
		splash = function(at: Vector3, scale: number)
			local lift = math.sqrt(scale)
			local size = 1.25 * scale ^ 0.8
			-- Большой всплеск — это много слоёв: каждый прозрачнее, иначе в середине белая клякса.
			local thin = math.clamp((scale - 1.5) / 6, 0, 0.5)
			local holder = piece({
				Name = "Splash",
				Size = Vector3.new(1.6, 0.1, 1.6) * scale,
				Position = Vector3.new(at.X, TOP - 0.2, at.Z),
				Transparency = 1,
			})
			-- Струи вытянуты по полёту. Вода мутная и на солнце не белеет, иначе это облако.
			local column = Ui.new("ParticleEmitter", {
				Texture = SMOKE,
				Enabled = false,
				Color = ColorSequence.new(rgb(178, 216, 224), rgb(96, 152, 166)),
				LightInfluence = 0.5 + thin,
				Orientation = Enum.ParticleOrientation.VelocityParallel,
				Squash = NumberSequence.new(0.6, 0),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(14, 14),
				Speed = NumberRange.new(6 * lift, 21 * lift),
				Acceleration = Vector3.new(0, -52, 0),
				Lifetime = NumberRange.new(0.45 * lift, 0.8 * lift),
				Size = keys({ { 0, 0.5 * size }, { 0.5, size }, { 1, 0.7 * size } }),
				Transparency = keys({ { 0, 0.12 + thin }, { 0.6, 0.35 + thin }, { 1, 1 } }),
				Parent = holder,
			})
			local beads = Ui.new("ParticleEmitter", {
				Texture = SPARK,
				Enabled = false,
				Color = ColorSequence.new(rgb(214, 240, 246)),
				LightInfluence = 0.5,
				SpreadAngle = Vector2.new(34, 34),
				EmissionDirection = Enum.NormalId.Top,
				Speed = NumberRange.new(9 * lift, 24 * lift),
				Acceleration = Vector3.new(0, -52, 0),
				Lifetime = NumberRange.new(0.6 * lift, 0.9 * lift),
				Size = NumberSequence.new(0.5 * scale ^ 0.4, 0.1),
				Parent = holder,
			})
			local pool = foam(4.5 * scale, 1.5, { Enabled = false, Parent = holder })
			column:Emit(math.floor(15 * scale))
			beads:Emit(math.floor(18 * scale))
			pool:Emit(math.floor(2 + scale))
			Debris:AddItem(holder, 2.4)
		end,
		-- Кольцо пены от люка наружу, по ободу.
		wave = function(scale: number)
			for i = 1, 26 do
				local a = i / 26 * math.pi * 2
				local out = Vector3.new(math.cos(a), 0, math.sin(a))
				local at = CENTER + out * (K.Radius - 1.5) + Vector3.new(0, 0.5, 0)
				local holder = piece({
					Name = "Wave",
					Size = Vector3.one * 0.4,
					CFrame = CFrame.lookAlong(at, out),
					Transparency = 1,
				})
				local puff = Ui.new("ParticleEmitter", {
					Texture = SMOKE,
					Enabled = false,
					Color = ColorSequence.new(rgb(176, 214, 222)),
					LightInfluence = 0.3,
					EmissionDirection = Enum.NormalId.Front,
					SpreadAngle = Vector2.new(8, 5),
					Speed = NumberRange.new(11 * scale, 17 * scale),
					Drag = 1.6,
					Acceleration = Vector3.new(0, -4, 0),
					Lifetime = NumberRange.new(0.8, 1.3),
					Rotation = NumberRange.new(0, 360),
					Size = keys({ { 0, 1.4 * scale }, { 1, 3.4 * scale } }),
					Transparency = keys({ { 0, 0.45 }, { 0.6, 0.72 }, { 1, 1 } }),
					Parent = holder,
				})
				puff:Emit(3)
				Debris:AddItem(holder, 1.6)
			end
		end,
	}
	return water
end

return KrakenWater
