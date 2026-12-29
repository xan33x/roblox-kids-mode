--!strict
-- Эффекты боя с Кракеном (зовут client/KrakenActs и Controllers/KrakenFight): искры, ударные кольца,
-- волна рёва, чернильные бомбы, валуны, борозда под землёй, кляксы на экране, угли над водой.
-- Только вид и только у клиента. Времена — сервера, чтобы всё совпадало с ударами.

local Debris = game:GetService("Debris")
local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local KrakenStrike = require(script.Parent.KrakenStrike)
local Ui = require(script.Parent.Ui)

local KrakenFx = {}

local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight + 0.35, K.Z)
local TEXTURES = "rbxasset://textures/particles/"
local INK = Color3.fromRGB(38, 12, 62)
local POISON = Color3.fromRGB(196, 70, 255)
local HOT = Color3.fromRGB(255, 176, 70)
KrakenFx.Hot = HOT
KrakenFx.Poison = POISON
local ghost, keys = KrakenStrike.ghost, KrakenStrike.keys

local running: { [{}]: (t: number, dt: number) -> boolean } = {}
local made: { [Instance]: boolean } = {}

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Живёт, пока step не вернёт false.
local function run(step: (t: number, dt: number) -> boolean)
	running[{}] = step
end

local function keep(inst: Instance, seconds: number)
	made[inst] = true
	inst.Destroying:Once(function()
		made[inst] = nil
	end)
	Debris:AddItem(inst, seconds)
end

local function emit(parent: Instance, count: number, props: { [string]: any })
	props.Enabled = false
	props.Parent = parent
	Ui.new("ParticleEmitter", props):Emit(count)
end

-- Для client/KrakenAmmo и client/KrakenOrbit.
KrakenFx.run, KrakenFx.keep, KrakenFx.emit = run, keep, emit

-- Искры штрихами: вытянуты по полёту, падают и гаснут. out — куда летят.
function KrakenFx.sparks(
	at: Vector3,
	out: Vector3,
	count: number,
	color: Color3,
	speed: number,
	size: number?
)
	local fine = size or 0.55 -- мелкие ещё и цветные: крупные добела раскалены
	local dir = if out.Magnitude > 0.05 then out.Unit else Vector3.yAxis
	local up = if math.abs(dir.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	local holder = ghost({
		Size = Vector3.one * 0.3,
		CFrame = CFrame.lookAlong(at, dir, up),
		Transparency = 1,
	})
	emit(holder, count, {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(color:Lerp(Ui.WHITE, if size then 0.3 else 0.75), color),
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = if size then 1.6 else 3,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(2.2, 0.6),
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.new(52, 52),
		Speed = NumberRange.new(speed * 0.35, speed),
		Drag = 2.2,
		Acceleration = Vector3.new(0, -46, 0),
		Lifetime = NumberRange.new(0.25, 0.7),
		Size = keys({ { 0, fine }, { 0.6, fine * 0.7 }, { 1, 0 } }),
	})
	keep(holder, 1.2)
end

-- Кольцо по земле: светлая волна и пыль за ней.
function KrakenFx.ring(at: Vector3, size: number, color: Color3, seconds: number)
	local holder = ghost({ Size = Vector3.new(1, 0.1, 1), Position = at, Transparency = 1 })
	emit(holder, 1, {
		Texture = TEXTURES .. "explosion01_shockwave_main.dds",
		Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.5), color),
		LightEmission = 0.9,
		LightInfluence = 0,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.05),
		Lifetime = NumberRange.new(seconds),
		Size = keys({ { 0, size * 0.15 }, { 0.3, size * 0.7 }, { 1, size } }),
		Transparency = keys({ { 0, 0.1 }, { 0.6, 0.5 }, { 1, 1 } }),
	})
	keep(holder, seconds + 0.3)
end

-- Прозрачный пузырь удара: стекло преломляет картинку за собой, поэтому воздух «рвётся».
function KrakenFx.bubble(at: Vector3, radius: number, seconds: number)
	local ball = ghost({
		Name = "Shock",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.5,
		Position = at,
		Material = Enum.Material.Glass,
		Color = Color3.fromRGB(210, 240, 255),
		Transparency = 0.72,
	})
	TweenService
		:Create(ball, TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
			Size = Vector3.one * radius * 2,
			Transparency = 1,
		})
		:Play()
	keep(ball, seconds)
end

-- Клубы: чернила, пар, пыль.
function KrakenFx.puff(at: Vector3, count: number, color: Color3, size: number, speed: number)
	local holder = ghost({ Size = Vector3.one * 0.5, Position = at, Transparency = 1 })
	emit(holder, count, {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(color),
		LightInfluence = 0.6,
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(speed * 0.3, speed),
		Drag = 4,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Lifetime = NumberRange.new(0.5, 1.1),
		Size = keys({ { 0, size * 0.35 }, { 0.3, size }, { 1, size * 1.5 } }),
		Transparency = keys({ { 0, 0.15 }, { 0.5, 0.45 }, { 1, 1 } }),
	})
	keep(holder, 1.4)
end

-- Удар о землю целиком: искры, кольцо, пузырь.
function KrakenFx.blast(at: Vector3, power: number, color: Color3)
	KrakenFx.sparks(at, Vector3.yAxis, math.floor(24 * power), color, 46)
	KrakenFx.ring(at + Vector3.new(0, 0.2, 0), 20 * power, color, 0.45)
	KrakenFx.bubble(at, 7 * power, 0.35)
end

-- Рёв: волны из пасти одна за другой и расходящийся воздух. aim — куда ревёт.
function KrakenFx.roar(mouth: () -> Vector3, aim: Vector3, begins: number, ends: number)
	local next = begins
	run(function(t)
		while t >= next and next < ends do
			next += 0.13
			local from = mouth()
			local way = (aim - from).Unit
			local holder = ghost({
				Size = Vector3.one * 0.2,
				CFrame = CFrame.lookAlong(from, way),
				Transparency = 1,
			})
			emit(holder, 1, {
				Texture = TEXTURES .. "explosion01_shockwave_main.dds",
				Color = ColorSequence.new(Color3.fromRGB(255, 240, 220), HOT),
				LightEmission = 0.7,
				LightInfluence = 0,
				Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
				EmissionDirection = Enum.NormalId.Front,
				SpreadAngle = Vector2.new(5, 5),
				Speed = NumberRange.new(46, 54),
				Lifetime = NumberRange.new(0.55),
				Size = keys({ { 0, 2.5 }, { 1, 24 } }),
				Transparency = keys({ { 0, 0.35 }, { 0.6, 0.72 }, { 1, 1 } }),
			})
			-- Слюна и брызги из пасти.
			emit(holder, 9, {
				Texture = TEXTURES .. "smoke_main.dds",
				Color = ColorSequence.new(
					Color3.fromRGB(210, 246, 240),
					Color3.fromRGB(120, 190, 200)
				),
				LightInfluence = 0.5,
				Orientation = Enum.ParticleOrientation.VelocityParallel,
				Squash = NumberSequence.new(1.6),
				EmissionDirection = Enum.NormalId.Front,
				SpreadAngle = Vector2.new(24, 24),
				Speed = NumberRange.new(30, 62),
				Acceleration = Vector3.new(0, -26, 0),
				Lifetime = NumberRange.new(0.4, 0.8),
				Size = keys({ { 0, 0.5 }, { 1, 0.1 } }),
				Transparency = keys({ { 0, 0.2 }, { 1, 1 } }),
			})
			keep(holder, 1)
		end
		return next < ends
	end)
end

-- Летит по дуге от from к to, приземляется ровно в lands; крутится, тянет след.
local function fly(
	inst: PVInstance,
	from: () -> Vector3,
	leaves: number,
	to: Vector3,
	lands: number,
	arc: number,
	onLand: () -> ()
)
	local start: Vector3? = nil
	local spin = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 22
	run(function(t)
		if not inst.Parent then
			return false
		end
		if t < leaves then
			inst:PivotTo(CFrame.new(from()) * inst:GetPivot().Rotation)
			return true
		end
		local origin = start or from()
		start = origin
		local u = math.clamp((t - leaves) / (lands - leaves), 0, 1)
		local at = origin:Lerp(to, u) + Vector3.new(0, arc * 4 * u * (1 - u), 0)
		local turn = spin * (t - leaves)
		inst:PivotTo(CFrame.new(at) * CFrame.Angles(turn.X, turn.Y, turn.Z))
		if u >= 1 then
			onLand()
			inst:Destroy()
			return false
		end
		return true
	end)
end

local function trail(part: BasePart, color: Color3, wide: number, seconds: number)
	local ends = {}
	for i, y in { wide, -wide } do
		ends[i] = Ui.new("Attachment", { Position = Vector3.new(0, y, 0), Parent = part })
	end
	Ui.new("Trail", {
		Attachment0 = ends[1],
		Attachment1 = ends[2],
		FaceCamera = true,
		Color = ColorSequence.new(color),
		LightEmission = 0.6,
		LightInfluence = 0,
		Lifetime = seconds,
		WidthScale = NumberSequence.new(1, 0),
		Transparency = NumberSequence.new(0.2, 1),
		Parent = part,
	})
end

-- Чернильная бомба: тёмный ком с ядовитой сердцевиной.
function KrakenFx.bomb(from: () -> Vector3, leaves: number, to: Vector3, lands: number)
	task.delay(math.max(0, leaves - now()), function()
		local model = Ui.new("Model", { Name = "InkBomb", Parent = workspace })
		local core = ghost({
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 2.3,
			Color = INK,
			Material = Enum.Material.SmoothPlastic,
			Reflectance = 0.15,
			Parent = model,
		})
		for i = 1, 5 do
			local a = i / 5 * math.pi * 2
			ghost({
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * (0.7 + 0.12 * i),
				Position = Vector3.new(math.cos(a), math.sin(a * 2) * 0.7, math.sin(a)) * 0.85,
				Color = POISON,
				Material = Enum.Material.Neon,
				Parent = model,
			})
		end
		model.PrimaryPart = core
		trail(core, POISON, 0.9, 0.3)
		Ui.new("PointLight", { Color = POISON, Range = 14, Brightness = 2, Parent = core })
		keep(model, 3)
		KrakenFx.puff(from(), 6, INK, 2.4, 14)
		fly(model, from, leaves, to, lands, 4, function()
			KrakenFx.puff(to + Vector3.new(0, 1, 0), 14, INK, 3.4, 20)
			KrakenFx.blast(to, 0.9, POISON)
			KrakenStrike.chunks(to + Vector3.new(0, 0.6, 0), Vector3.yAxis, 8, POISON)
			-- Лужа: растеклась и впиталась.
			for i = 1, 5 do
				local a, far = math.random() * 6.28, if i == 1 then 0 else 1.4 + math.random() * 1.6
				local wide = if i == 1 then 5 else 1.2 + math.random() * 1.6
				local pool = ghost({
					Shape = Enum.PartType.Cylinder,
					Size = Vector3.new(0.08, 0.5, 0.5),
					CFrame = CFrame.new(
						to + Vector3.new(math.cos(a) * far, 0.05, math.sin(a) * far)
					) * CFrame.Angles(0, 0, math.pi / 2),
					Color = INK,
					Material = Enum.Material.Glass,
					Reflectance = 0.2,
				})
				TweenService:Create(pool, TweenInfo.new(0.25, Enum.EasingStyle.Back), {
					Size = Vector3.new(0.08, wide, wide),
				}):Play()
				task.delay(3.4, function()
					TweenService:Create(pool, TweenInfo.new(0.7), { Transparency = 1 }):Play()
				end)
				keep(pool, 4.2)
			end
		end)
	end)
end

-- Валун: пока его несёт рука, висит у from(), потом летит. Разбивается в to.
function KrakenFx.rock(
	from: () -> Vector3,
	appears: number,
	leaves: number,
	to: Vector3,
	lands: number,
	size: number,
	onLand: () -> ()
)
	task.delay(math.max(0, appears - now()), function()
		local model = Ui.new("Model", { Name = "Boulder", Parent = workspace })
		local first: BasePart? = nil
		for i = 1, 6 do
			local k = if i == 1 then 1 else 0.5 + math.random() * 0.25
			local part = ghost({
				Size = Vector3.new(1, 0.86, 0.94) * size * k,
				CFrame = CFrame.new(
					if i == 1 then Vector3.zero else Random.new():NextUnitVector() * size * 0.36
				) * CFrame.Angles(math.random() * 6, math.random() * 6, math.random() * 6),
				Color = Color3.fromRGB(96, 92, 98):Lerp(Color3.fromRGB(58, 74, 66), math.random()),
				Material = Enum.Material.Slate,
				Parent = model,
			})
			part.CastShadow = true
			first = first or part
		end
		model.PrimaryPart = first
		if first then
			trail(first, Color3.fromRGB(220, 230, 235), size * 0.4, 0.22)
			-- С него льётся вода: только что со дна.
			Ui.new("ParticleEmitter", {
				Texture = TEXTURES .. "smoke_main.dds",
				Color = ColorSequence.new(Color3.fromRGB(190, 226, 234)),
				Size = NumberSequence.new(0.5, 0.1),
				Transparency = NumberSequence.new(0.2, 1),
				Lifetime = NumberRange.new(0.4, 0.7),
				Speed = NumberRange.new(1, 4),
				Acceleration = Vector3.new(0, -50, 0),
				Rate = 60,
				Parent = first,
			})
		end
		keep(model, 4)
		fly(model, from, leaves, to, lands, 2.5, function()
			KrakenStrike.chunks(to, Vector3.new(0, 0.6, 0), 14, Color3.fromRGB(104, 100, 106), true)
			KrakenFx.puff(to, 10, Color3.fromRGB(190, 176, 156), 3, 18)
			KrakenFx.sparks(to, Vector3.yAxis, 24, HOT, 44)
			onLand()
		end)
	end)
end

-- Под землёй что-то ползёт: бугры встают один за другим от from к to.
function KrakenFx.burrow(from: Vector3, to: Vector3, begins: number, ends: number, color: Color3)
	local count, done = 9, 0
	run(function(t)
		while done < count and t >= begins + (ends - begins) * done / count do
			done += 1
			local at = from:Lerp(to, done / count)
			for i = 1, 2 do
				local size = 1 + math.random() * 1.3
				local spot = at + Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 2.4
				local clod = ghost({
					Size = Vector3.new(size, size * 0.8, size),
					CFrame = CFrame.new(spot - Vector3.new(0, 1.2, 0))
						* CFrame.Angles(math.random() * 0.8, math.random() * 6, math.random() * 0.8),
					Color = color:Lerp(Color3.fromRGB(74, 56, 44), math.random() * 0.6),
					Material = if i == 1 then Enum.Material.Ground else Enum.Material.Slate,
				})
				local info =
					TweenInfo.new(0.13, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true, 0)
				TweenService:Create(clod, info, { CFrame = clod.CFrame + Vector3.new(0, 1.9, 0) })
					:Play()
				keep(clod, 0.3)
			end
			KrakenFx.puff(at + Vector3.new(0, 0.5, 0), 2, Color3.fromRGB(196, 178, 150), 1.7, 7)
		end
		return done < count
	end)
end

-- Подсветка места, куда сейчас ударит: круг наливается. Мигания нет.
function KrakenFx.warn(at: Vector3, radius: number, lands: number, color: Color3)
	local from = now()
	local plate = ghost({
		Name = "Warn",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(0.06, 0.2, 0.2),
		CFrame = CFrame.new(at + Vector3.new(0, 0.1, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		Color = color,
		Material = Enum.Material.Neon,
		Transparency = 0.85,
	})
	keep(plate, math.max(0.1, lands - from) + 0.3)
	run(function(t)
		local u = math.clamp((t - from) / math.max(0.05, lands - from), 0, 1)
		local wide = radius * 2 * (0.35 + 0.65 * u)
		plate.Size = Vector3.new(0.06, wide, wide)
		plate.Transparency = 0.88 - 0.4 * u
		if u >= 1 then
			plate:Destroy()
		end
		return u < 1
	end)
end

-- Кляксы чернил на «объективе»: прилетают, сползают, тают. По краям — середину не закрывают.
local lens: ScreenGui? = nil
function KrakenFx.lens(count: number)
	local gui = lens
	if not gui then
		gui = Ui.screen("KrakenLens", 9)
		gui.IgnoreGuiInset = true
		lens = gui
	end
	for i = 1, count do
		local side = if i % 2 == 0 then 1 else -1
		local x = 0.5 + side * (0.3 + math.random() * 0.16)
		local y = 0.12 + math.random() * 0.6
		local wide = (90 + math.random() * 90) * Ui.scale()
		local blot = Ui.new("CanvasGroup", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, y),
			Size = UDim2.fromOffset(wide * 1.6, wide * 1.9),
			BackgroundTransparency = 1,
			GroupTransparency = 0.12,
			Parent = gui,
		})
		for k = 1, 9 do
			local a = k / 8 * math.pi * 2
			local far = if k == 9 then 0 else 0.2 + math.random() * 0.1
			local d = if k == 9 then 0.5 else 0.12 + math.random() * 0.2
			local drop = Ui.new("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 + math.cos(a) * far, 0.36 + math.sin(a) * far * 0.8),
				Size = UDim2.fromOffset(wide * d, wide * d * (if k % 3 == 0 then 1.9 else 1)),
				BackgroundColor3 = INK:Lerp(POISON, if k == 9 then 0.05 else 0.14),
				BorderSizePixel = 0,
				Parent = blot,
			})
			Ui.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = drop })
		end
		local pop = Ui.new("UIScale", { Scale = 0.2, Parent = blot })
		TweenService:Create(pop, TweenInfo.new(0.14, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		TweenService
			:Create(blot, TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromScale(x, y + 0.16),
				GroupTransparency = 1,
			})
			:Play()
		keep(blot, 1.6)
	end
end

-- Воздух боя: угли и туман над люком, а чем злее Кракен, тем теплее и гуще свет.
local air: { part: Part, embers: ParticleEmitter, mist: ParticleEmitter, tone: ColorCorrectionEffect }? =
	nil
function KrakenFx.air(rage: number, dt: number)
	local now_ = air
	if not now_ then
		local part = ghost({
			Name = "KrakenAir",
			Size = Vector3.new(34, 1, 34),
			Position = CENTER,
			Transparency = 1,
		})
		now_ = {
			part = part,
			embers = Ui.new("ParticleEmitter", {
				Texture = TEXTURES .. "sparkles_main.dds",
				LightEmission = 1,
				LightInfluence = 0,
				Brightness = 2,
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(30, 30),
				Speed = NumberRange.new(4, 11),
				Acceleration = Vector3.new(0, 3, 0),
				Lifetime = NumberRange.new(1.4, 2.8),
				Size = keys({ { 0, 0 }, { 0.2, 0.42 }, { 1, 0 } }),
				Parent = part,
			}),
			mist = Ui.new("ParticleEmitter", {
				Texture = TEXTURES .. "smoke_main.dds",
				Color = ColorSequence.new(Color3.fromRGB(150, 190, 206)),
				LightInfluence = 0.7,
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(70, 70),
				Speed = NumberRange.new(2, 5),
				Lifetime = NumberRange.new(2, 3.4),
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-14, 14),
				Size = keys({ { 0, 3 }, { 1, 9 } }),
				Transparency = keys({ { 0, 1 }, { 0.3, 0.86 }, { 1, 1 } }),
				Rate = 9,
				Parent = part,
			}),
			tone = Ui.new("ColorCorrectionEffect", { Name = "KrakenTone", Parent = Lighting }),
		}
		air = now_
	end
	local this = now_ :: any
	local tone = Color3.fromRGB(120, 230, 255)
		:Lerp(Color3.fromRGB(255, 96, 70), math.clamp(rage * 1.3, 0, 1))
	this.embers.Color = ColorSequence.new(tone:Lerp(Ui.WHITE, 0.4), tone)
	this.embers.Rate = 10 + 34 * rage
	local k = 1 - math.exp(-2 * dt)
	local look: ColorCorrectionEffect = this.tone
	look.Contrast += (0.1 + 0.08 * rage - look.Contrast) * k
	look.Saturation += (0.08 - look.Saturation) * k
	look.TintColor = look.TintColor:Lerp(
		Color3.fromRGB(232, 240, 255):Lerp(Color3.fromRGB(255, 226, 214), rage),
		k
	)
end

function KrakenFx.clear()
	table.clear(running)
	for inst in table.clone(made) do
		inst:Destroy()
	end
	local this = air
	if this then
		air = nil
		this.part:Destroy()
		this.tone:Destroy()
	end
end

RunService.RenderStepped:Connect(function(dt: number)
	if next(running) == nil then
		return
	end
	local t = now()
	for key, step in table.clone(running) do
		if not step(t, dt) then
			running[key] = nil
		end
	end
end)

return KrakenFx
