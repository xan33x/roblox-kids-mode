--!strict
-- Сцена погружения: крючок висит на месте, а мимо вверх летят скалы и живность биомов —
-- так можно «опуститься» на миллионы километров, не строя глубину. Живёт только у клиента,
-- высоко над картой, и показывается только на время катсцены (Controllers/Cast).
-- Туман подменяет воду: всё дальше VIEW студов тонет в цвете биома, задник не нужен.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Ui)

local DiveScene = {}

local ORIGIN = Vector3.new(0, 2400, 0)
DiveScene.Origin = ORIGIN

local VIEW = 135 -- дальше этого — сплошной цвет воды
local BAND = 34 -- высота одного яруса скал
local BANDS = 9
local TOP = ORIGIN.Y + BAND * 3.5
local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Вид биома: вода, рассеянный свет, яркость солнца, свет скал.
type Mood = { fog: Color3, ambient: Color3, sun: number, rays: number }
local MOODS: { Mood } = {
	{ fog = rgb(52, 158, 196), ambient = rgb(150, 190, 205), sun = 2.6, rays = 0.55 },
	{ fog = rgb(20, 128, 142), ambient = rgb(140, 178, 182), sun = 2, rays = 0.38 },
	{ fog = rgb(26, 84, 58), ambient = rgb(112, 146, 112), sun = 1.4, rays = 0.25 },
	{ fog = rgb(6, 24, 66), ambient = rgb(72, 96, 146), sun = 0.6, rays = 0.06 },
	{ fog = rgb(84, 146, 188), ambient = rgb(150, 182, 212), sun = 1.2, rays = 0.12 },
	{ fog = rgb(52, 12, 8), ambient = rgb(150, 84, 62), sun = 0.5, rays = 0 },
}

local root = Instance.new("Folder")
root.Name = "DiveScene"

local function piece(parent: Instance, props: { [string]: any }): BasePart
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = parent
	return Ui.new("Part", props)
end

-- Ярусы ------------------------------------------------------------------------------

type Band = { model: Model, zone: number, y: number }
local pool: { { Model } } = {}
for i = 1, #MOODS do
	pool[i] = {}
end
local rng = Random.new()

local ROCK_COLOR = {
	rgb(150, 138, 112),
	rgb(120, 112, 110),
	rgb(78, 92, 70),
	rgb(44, 54, 78),
	rgb(150, 184, 208),
	rgb(46, 34, 34),
}
local ROCK_MATERIAL = { M.Sandstone, M.Limestone, M.Slate, M.Slate, M.Ice, M.Basalt }

-- Глыба — меш камня без его текстуры, в материале биома; нет модели — обычный блок.
local function boulder(parent: Instance, zone: number, size: Vector3, cf: CFrame, color: Color3)
	local shared = ReplicatedStorage:WaitForChild("Shared")
	local models = shared:FindFirstChild("Models")
	local source: BasePart? = nil
	if models then
		for _, inst in models:GetDescendants() do
			if inst.Name == "rock" and inst:IsA("MeshPart") then
				source = inst
				break
			end
		end
	end
	local rock: BasePart = if source then source:Clone() else Instance.new("Part")
	rock:ClearAllChildren()
	rock.Name = "Wall"
	rock.Size = size
	rock.CFrame = cf
	rock.Color = color
	rock.Material = ROCK_MATERIAL[zone]
	rock.Anchored = true
	rock.CanCollide = false
	rock.CanQuery = false
	rock.CanTouch = false
	rock.CastShadow = false
	rock.Parent = parent
end

local function buildBand(zone: number): Model
	local model = Instance.new("Model")
	model.Name = "Band" .. zone
	local function skin(name: string, x: number, y: number, z: number, scale: number)
		local turn = CFrame.Angles(0, rng:NextNumber(0, 6.28), 0)
		Skins.place(name, CFrame.new(x, y, z) * turn, model, scale)
	end
	-- Стенки ущелья: слева, справа и сзади. Глыбы повёрнуты, чтобы не читались кубами.
	for i = 1, 9 do
		local side = if i <= 3 then -1 elseif i <= 6 then 1 else 0
		local big = rng:NextNumber(18, 30)
		local x = if side == 0 then (i - 8) * 26 else side * rng:NextNumber(38, 47)
		local z = if side == 0 then -rng:NextNumber(62, 74) else 22 - (i - 1) % 3 * 26
		local y = ((i * 5) % 9 / 9 - 0.5) * BAND
		boulder(
			model,
			zone,
			Vector3.new(big, big * rng:NextNumber(0.8, 1.1), big) * 1.35,
			CFrame.new(x, y, z)
				* CFrame.Angles(
					rng:NextNumber(-0.5, 0.5),
					rng:NextNumber(0, 6),
					rng:NextNumber(-0.5, 0.5)
				),
			ROCK_COLOR[zone]:Lerp(Color3.new(0, 0, 0), rng:NextNumber(0, 0.3))
		)
		-- Уступ с живностью на боковых глыбах.
		if side ~= 0 and i % 3 ~= 1 then
			local ex, ey = x - side * big * 0.42, y + big * 0.3
			if zone <= 2 then
				local corals = { "coral_branch", "coral_brain", "coral_tube" }
				skin("rock", ex, ey - 2, z, 2.4)
				for k = 1, if zone == 2 then 3 else 1 do
					skin(
						corals[rng:NextInteger(1, 3)],
						ex - side * k * 2.2,
						ey,
						z + k * 2 - 4,
						rng:NextNumber(1.6, 2.8)
					)
				end
				if zone == 1 then
					skin("kelp", ex + side, ey, z + 3, 2)
				end
			elseif zone == 3 then
				for k = 1, 3 do
					skin("kelp", ex - side * k * 3, ey - 6, z + k * 5 - 10, rng:NextNumber(3, 5))
				end
			elseif zone == 4 then
				for _ = 1, 4 do
					local glow = Color3.fromHSV(rng:NextNumber(0.48, 0.78), 0.55, 1)
					piece(model, {
						Name = "Glow",
						Shape = Enum.PartType.Ball,
						Size = Vector3.one * rng:NextNumber(0.5, 1.3),
						Position = Vector3.new(
							ex - side * rng:NextNumber(0, 6),
							ey + rng:NextNumber(-8, 6),
							z + rng:NextNumber(-8, 8)
						),
						Color = glow,
						Material = M.Neon,
					})
				end
			elseif zone == 5 then
				for k = 1, 3 do
					piece(model, {
						Name = "Crystal",
						Size = Vector3.new(2.2, rng:NextNumber(9, 17), 2.2),
						CFrame = CFrame.new(ex - side * k * 1.6, ey, z + k * 3 - 6)
							* CFrame.Angles(
								rng:NextNumber(-0.5, 0.5),
								k,
								side * rng:NextNumber(0.2, 0.8)
							),
						Color = rgb(176, 232, 255),
						Material = if k == 2 then M.Neon else M.Ice,
					})
				end
			else
				for k = 1, 2 do
					piece(model, {
						Name = "Lava",
						Size = Vector3.new(1, big * 0.9, 1.6),
						CFrame = CFrame.new(x - side * big * 0.52, y + k * 4 - 6, z + k * 7 - 10)
							* CFrame.Angles(0.3 * k, 0.4, side * 0.35),
						Color = rgb(255, 104, 24),
						Material = M.Neon,
					})
				end
			end
		end
	end
	model.WorldPivot = CFrame.new()
	return model
end

local bands: { Band } = {}

local function take(zone: number): Model
	local free = table.remove(pool[zone])
	return free or buildBand(zone)
end

local function putBack(band: Band)
	band.model.Parent = nil
	table.insert(pool[band.zone], band.model)
end

local function placeBand(band: Band)
	-- Разворот на 180° через ярус: один и тот же набор глыб не бросается в глаза.
	band.model:PivotTo(CFrame.new(ORIGIN.X, band.y, ORIGIN.Z))
end

-- Гнездо и живность --------------------------------------------------------------------------

export type Nest = {
	place: (y: number) -> (), -- верх уступа на столько студов ниже поплавка (y < 0)
	puff: () -> (), -- яйцо сорвали: облако песка и пузыри
	destroy: () -> (),
}

-- Уступ на дне, где лежит яйцо: плита скалы, кольцо камней и живность биома.
function DiveScene.nest(zone: number): Nest
	local model = Instance.new("Model")
	model.Name = "Nest"
	local tone = ROCK_COLOR[zone]
	boulder(model, zone, Vector3.new(34, 15, 26), CFrame.new(0, -6.6, -3), tone)
	boulder(
		model,
		zone,
		Vector3.new(20, 13, 18),
		CFrame.new(-17, -10, -9) * CFrame.Angles(0.2, 1, 0.1),
		tone:Lerp(Color3.new(), 0.2)
	)
	boulder(
		model,
		zone,
		Vector3.new(22, 14, 18),
		CFrame.new(18, -11, -8) * CFrame.Angles(0.1, 2, -0.2),
		tone:Lerp(Color3.new(), 0.25)
	)
	for k = 0, 10 do
		local a = k / 11 * math.pi * 2
		local big = 1.7 + (k * 5 % 4) * 0.35
		boulder(
			model,
			zone,
			Vector3.new(big, big * 0.8, big) * 1.5,
			CFrame.new(math.sin(a) * 3.5, 0.5, math.cos(a) * 3.1) * CFrame.Angles(k, k * 2, 0),
			tone:Lerp(if k % 2 == 0 then Color3.new(1, 1, 1) else Color3.new(), 0.14)
		)
	end
	-- Пара вещей слева и справа, чтобы читался биом; перед яйцом пусто.
	for side = -1, 1, 2 do
		local x = side * 7.5
		if zone <= 2 then
			Skins.place("coral_branch", CFrame.new(x, 0, -2), model, 2.4)
			Skins.place("coral_tube", CFrame.new(x + side * 2.6, -0.6, 1), model, 1.9)
			Skins.place("kelp", CFrame.new(x + side * 1.5, -0.6, -5), model, 1.6)
		elseif zone == 3 then
			for k = 0, 2 do
				Skins.place(
					"kelp",
					CFrame.new(x + side * k * 2, -0.8, k * 2.4 - 5) * CFrame.Angles(0, k, 0),
					model,
					1.7 + k * 0.3
				)
			end
		elseif zone == 4 then
			for k = 0, 5 do
				piece(model, {
					Name = "Glow",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * (0.5 + k % 3 * 0.35),
					Position = Vector3.new(x + side * (k % 3) * 1.4, 0.4 + k * 0.5, k * 1.3 - 4),
					Color = Color3.fromHSV(0.48 + k * 0.05, 0.6, 1),
					Material = M.Neon,
				})
			end
		elseif zone == 5 then
			for k = 0, 3 do
				piece(model, {
					Name = "Crystal",
					Size = Vector3.new(1.3, 5 + k % 2 * 3, 1.3),
					CFrame = CFrame.new(x + side * k * 1.1, 1.4, k * 1.7 - 4)
						* CFrame.Angles(0.2 * k - 0.3, k, -side * (0.2 + 0.15 * k)),
					Color = rgb(176, 232, 255),
					Material = if k == 1 then M.Neon else M.Ice,
				})
			end
		else
			for k = 0, 3 do
				piece(model, {
					Name = "Lava",
					Size = Vector3.new(0.7, 0.5, 4 + k % 2 * 2),
					CFrame = CFrame.new(x + side * k * 0.9, -0.2 - k * 0.3, k * 2 - 3)
						* CFrame.Angles(0.1, 0.6 * k, 0.1),
					Color = rgb(255, 104, 24),
					Material = M.Neon,
				})
			end
		end
	end
	local fx = piece(model, {
		Name = "Puff",
		Size = Vector3.new(6, 0.4, 6),
		Position = Vector3.new(0, 0.4, 0),
		Transparency = 1,
	})
	local sand = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Enabled = false,
		Color = ColorSequence.new(tone:Lerp(Color3.new(1, 1, 1), 0.35)),
		LightInfluence = 0.6,
		Lifetime = NumberRange.new(0.7, 1.4),
		Speed = NumberRange.new(6, 13),
		SpreadAngle = Vector2.new(75, 75),
		Drag = 3,
		RotSpeed = NumberRange.new(-60, 60),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new(1.6, 5),
		Transparency = NumberSequence.new(0.35, 1),
		Parent = fx,
	})
	local foam = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Enabled = false,
		Color = ColorSequence.new(rgb(230, 248, 255)),
		LightEmission = 0.6,
		Lifetime = NumberRange.new(0.8, 1.6),
		Speed = NumberRange.new(10, 26),
		SpreadAngle = Vector2.new(28, 28),
		Size = NumberSequence.new(0.7, 0.2),
		Transparency = NumberSequence.new(0.1, 1),
		Parent = fx,
	})
	-- Яйцо в гнезде видно издалека: снизу поднимается свет.
	Ui.new("PointLight", {
		Color = rgb(255, 232, 170),
		Range = 20,
		Brightness = 1.8,
		Shadows = false,
		Parent = fx,
	})
	model.WorldPivot = CFrame.new()
	return {
		place = function(y: number)
			model:PivotTo(CFrame.new(ORIGIN + Vector3.new(0, y, 0)))
			if not model.Parent then
				model.Parent = root
			end
		end,
		puff = function()
			sand:Emit(34)
			foam:Emit(46)
		end,
		destroy = function()
			model:Destroy()
		end,
	}
end

type Swimmer = {
	model: Model,
	rig: FishModel.Rig,
	dir: number,
	z: number,
	y: number,
	x: number,
	speed: number,
}
local swimmers: { Swimmer } = {}

local bubbles: ParticleEmitter
local rush: ParticleEmitter
local rays: { Beam } = {}
local holder: BasePart
local built = false

local function build()
	if built then
		return
	end
	built = true
	holder = piece(root, {
		Name = "Fx",
		Size = Vector3.new(60, 1, 44),
		Position = ORIGIN - Vector3.new(0, 34, 0),
		Transparency = 1,
	})
	bubbles = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Rate = 40,
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(40, 70),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(4, 4),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Color = ColorSequence.new(rgb(225, 245, 255)),
		LightEmission = 0.5,
		Size = NumberSequence.new(0.5),
		Transparency = NumberSequence.new(0.35, 1),
		Parent = holder,
	})
	-- Полосы скорости.
	rush = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Rate = 26,
		Lifetime = NumberRange.new(0.5, 0.8),
		Speed = NumberRange.new(120, 170),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(3),
		Color = ColorSequence.new(rgb(235, 250, 255)),
		LightEmission = 0.6,
		Size = NumberSequence.new(0.35),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = holder,
	})
	-- Короб вокруг сцены: он целиком в тумане, поэтому между скалами видна вода, а не небо.
	for _, turn in
		{
			CFrame.identity,
			CFrame.Angles(0, math.pi / 2, 0),
			CFrame.Angles(0, -math.pi / 2, 0),
			CFrame.Angles(0, math.pi, 0),
			CFrame.Angles(math.pi / 2, 0, 0),
			CFrame.Angles(-math.pi / 2, 0, 0),
		}
	do
		piece(root, {
			Name = "Backdrop",
			Size = Vector3.new(420, 420, 1),
			CFrame = CFrame.new(ORIGIN + Vector3.new(0, 0, 30)) * turn * CFrame.new(0, 0, -200),
			Color = rgb(40, 90, 120),
			Material = M.SmoothPlastic,
		})
	end
	-- Лучи солнца сверху: гаснут с глубиной.
	for i = 1, 5 do
		local x = (i - 3) * 17
		local from = Ui.new("Attachment", { WorldPosition = Vector3.zero, Parent = holder })
		local to = Ui.new("Attachment", { Parent = holder })
		from.WorldPosition = ORIGIN + Vector3.new(x + 26, 74, -34 - i * 3)
		to.WorldPosition = ORIGIN + Vector3.new(x - 8, -48, -30 - i * 3)
		rays[i] = Ui.new("Beam", {
			Attachment0 = from,
			Attachment1 = to,
			Width0 = 5 + i % 3 * 3,
			Width1 = 15 + i % 2 * 6,
			FaceCamera = true,
			LightEmission = 1,
			LightInfluence = 0,
			Color = ColorSequence.new(rgb(220, 245, 255)),
			Transparency = NumberSequence.new(0.8, 1),
			Parent = holder,
		})
	end
	-- Стайка сардин, мимо которой проносится крючок.
	for i = 1, 7 do
		local model = FishModel.create("sardine", rng:NextNumber(1.6, 2.8))
		model.Parent = root
		table.insert(swimmers, {
			model = model,
			rig = FishModel.rig(model),
			dir = if i % 2 == 0 then 1 else -1,
			x = rng:NextNumber(-40, 40),
			y = rng:NextNumber(-50, 50),
			z = rng:NextNumber(-34, 0),
			speed = rng:NextNumber(5, 11),
		})
	end
end

-- Показ -----------------------------------------------------------------------------------------

type Saved = { [string]: any }
local saved: Saved? = nil
local atmosphere: Atmosphere? = nil
local LIGHT = {
	"FogColor",
	"FogStart",
	"FogEnd",
	"Ambient",
	"OutdoorAmbient",
	"Brightness",
	"ExposureCompensation",
	"ColorShift_Top",
}

function DiveScene.show()
	build()
	if saved then
		return
	end
	local keep: Saved = {}
	for _, name in LIGHT do
		keep[name] = (Lighting :: any)[name]
	end
	saved = keep
	-- Atmosphere отключает обычный туман, поэтому на время сцены её убираем.
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Parent = nil
	end
	Lighting.FogStart = 14
	Lighting.FogEnd = VIEW
	Lighting.ExposureCompensation = 0
	Lighting.ColorShift_Top = Color3.new()
	for i = 1, BANDS do
		local band = { model = take(1), zone = 1, y = TOP - (i - 1) * BAND }
		band.model.Parent = root
		placeBand(band)
		bands[i] = band
	end
	root.Parent = workspace
	DiveScene.mood(1, 1)
end

-- Показ рыбы: даль сильнее тонет в воде, и рыба на ней выделяется.
local focusing: Tween? = nil

function DiveScene.focus(on: boolean)
	-- Старый переход гасим всегда: иначе он допишет подводный туман уже поверх берега.
	if focusing then
		focusing:Cancel()
		focusing = nil
	end
	if not saved then
		return
	end
	if on then
		local tween =
			TweenService:Create(Lighting, TweenInfo.new(0.35), { FogStart = 25, FogEnd = 78 })
		focusing = tween
		tween:Play()
	else
		Lighting.FogStart, Lighting.FogEnd = 14, VIEW
	end
end

function DiveScene.hide()
	DiveScene.focus(false)
	root.Parent = nil
	for _, band in bands do
		putBack(band)
	end
	table.clear(bands)
	local keep = saved
	if keep then
		for name, value in keep do
			(Lighting :: any)[name] = value
		end
		saved = nil
	end
	if atmosphere then
		atmosphere.Parent = Lighting
		atmosphere = nil
	end
end

-- Заранее строит ярусы биомов, через которые пройдёт крючок: по одному за кадр, без рывков.
function DiveScene.prepare(deepest: number)
	for zone = 1, deepest do
		while #pool[zone] < (if zone == 1 then BANDS else 6) and not saved do
			table.insert(pool[zone], buildBand(zone))
			task.wait()
		end
	end
end

-- Граница биома: всё, что ниже крючка, сразу становится новым биомом (вспышка это прячет).
function DiveScene.cross(zone: number)
	for _, band in bands do
		if band.zone ~= zone and band.y < ORIGIN.Y - BAND * 0.4 then
			putBack(band)
			band.zone = zone
			band.model = take(zone)
			band.model.Parent = root
			placeBand(band)
		end
	end
end

-- Свет и туман биома; k — доля перехода за этот кадр.
function DiveScene.mood(zone: number, k: number)
	local mood = MOODS[math.clamp(zone, 1, #MOODS)]
	Lighting.FogColor = Lighting.FogColor:Lerp(mood.fog, k)
	Lighting.Ambient = Lighting.Ambient:Lerp(mood.ambient, k)
	Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(mood.ambient, k)
	Lighting.Brightness += (mood.sun - Lighting.Brightness) * k
	for _, ray in rays do
		local now = 1 - ray.Transparency.Keypoints[1].Value
		local value = 1 - (now + (mood.rays * 0.5 - now) * k)
		ray.Transparency = NumberSequence.new(value, 1)
		ray.Enabled = value < 0.99
	end
end

-- Кадр: speed — студов в секунду вверх мимо крючка, zone — биом, из которого берутся новые ярусы.
function DiveScene.step(dt: number, speed: number, zone: number, t: number)
	local span = BAND * BANDS
	for _, band in bands do
		band.y += speed * dt
		if speed < 0 and band.y < TOP + BAND - span then
			band.y += span -- тянем наверх: ярусы идут вниз и появляются сверху
		elseif speed >= 0 and band.y > TOP + BAND then
			band.y -= span
			if band.zone ~= zone then
				putBack(band)
				band.zone = zone
				band.model = take(zone)
				band.model.Parent = root
			end
		end
		placeBand(band)
	end
	for _, s in swimmers do
		s.x += s.dir * s.speed * dt
		s.y += speed * dt * 0.8
		if math.abs(s.x) > 48 then
			s.x = -s.dir * 48
		end
		if s.y > 60 then
			s.y -= 130
			s.x = rng:NextNumber(-40, 40)
		end
		local visible = zone <= 4
		local at = ORIGIN + Vector3.new(s.x, if visible then s.y else 400, s.z)
		s.model:PivotTo(CFrame.lookAt(at, at + Vector3.new(s.dir, 0.05, 0)))
		FishModel.animate(s.rig, t + s.speed)
	end
	local fast = math.clamp(math.abs(speed) / 200, 0, 1)
	bubbles.Rate = 14 + 40 * fast
	bubbles.Color =
		ColorSequence.new(if zone == #Config.Zones then rgb(255, 150, 60) else rgb(225, 245, 255))
	rush.Rate = if speed > 0 then 34 * fast else 0
end

return DiveScene
