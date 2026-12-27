--!strict
-- Живая вода в аквариумах: лучи света, столбы пузырей (тег AquariumVent), взвесь, волны и рябь на
-- глади, бегущие блики на песке, покачивание водорослей (тег SeaSway) и взгляд из-под воды, когда
-- камера внутри бака. Всё только на клиенте и только рядом с камерой. Сами детали воды ставит
-- сервер (Game/Aquariums). Лучи — это Beam без картинки: мягкие края дают градиенты прозрачности.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)

local AquariumFx = {}

local RAYS = 6
local TANK_RANGE = 130 -- от камеры до середины бака
-- Дальше мелкие украшения не бросают тень: в пяти баках это сотни тысяч треугольников. Сами
-- украшения не прячем: видно, как они пропадают, когда отходишь.
local SHADE_RANGE = 68
local WAVE_RANGE = 80 -- волны на костях видно только вблизи
local SWAY_RANGE = 90
local STEP = 1 / 30 -- тридцати кадров достаточно для медленного движения
local LIGHT = Color3.fromRGB(190, 240, 255)
local WAVE = 0.11 -- высота волны, студов
local COLUMNS = 7 -- костей глади в ряд, см. aquarium_water() в art/harbor/aquarium_decor.py
local PICTURE = Config.Harbor.Aquarium.Textures.Bubble
local BUBBLE = if PICTURE ~= "" then PICTURE else "rbxasset://textures/particles/sparkles_main.dds"
local BUBBLE_SPEED = 3.6
-- Под водой: лёгкая синева и чуть размытая даль.
local TINT = Color3.fromRGB(176, 226, 255)
local BLUR = 3
local DIVE_TIME = 0.35 -- секунд от воздуха до воды

type Ray = { top: Attachment, bottom: Attachment, beam: Beam, x: number, z: number, phase: number }
type Kelp = { model: Model, base: CFrame, offset: CFrame, phase: number, swing: number }
type Drift = { texture: Texture, u: number, v: number }
type Wave = { bone: Bone, i: number, j: number }
type Tank = {
	part: BasePart,
	rays: { Ray },
	emitters: { ParticleEmitter },
	drifts: { Drift },
	waves: { Wave },
	small: { BasePart }, -- мелкие украшения дна
	shaded: boolean,
	seen: boolean, -- собраны ли картинки, волны и украшения: бак приходит с сервера по частям
	on: boolean,
}

local function makeRays(part: BasePart): { Ray }
	local rays: { Ray } = {}
	local half = part.Size / 2
	for i = 1, RAYS do
		local top = Instance.new("Attachment")
		local bottom = Instance.new("Attachment")
		local x = (i - (RAYS + 1) / 2) / RAYS * half.X * 1.7
		local z = (if i % 2 == 0 then 0.45 else -0.2) * half.Z
		top.Position = Vector3.new(x, half.Y, z)
		bottom.Position = Vector3.new(x * 0.8, -half.Y, z)
		local beam = Instance.new("Beam")
		beam.Attachment0 = top
		beam.Attachment1 = bottom
		beam.Width0 = 1.6 + (i % 3) * 0.7
		beam.Width1 = 4 + (i % 2) * 2
		beam.FaceCamera = true
		beam.Segments = 1
		beam.LightEmission = 0.4
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(LIGHT)
		beam.Transparency = NumberSequence.new(1)
		beam.Enabled = false
		top.Parent = part
		bottom.Parent = part
		beam.Parent = part
		rays[i] = { top = top, bottom = bottom, beam = beam, x = x, z = z, phase = i * 1.9 }
	end
	return rays
end

-- Взвесь: редкие светлые крупинки во всём объёме, по ним видно, что внутри не воздух.
local function makeMotes(part: BasePart): ParticleEmitter
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "Motes"
	motes.Texture = BUBBLE
	motes.Shape = Enum.ParticleEmitterShape.Box
	motes.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	motes.Color = ColorSequence.new(Color3.fromRGB(214, 246, 255))
	motes.LightEmission = 0.5
	motes.LightInfluence = 0.2
	motes.Rate = 11
	motes.Lifetime = NumberRange.new(5, 8)
	motes.Speed = NumberRange.new(0.1, 0.5)
	motes.SpreadAngle = Vector2.new(180, 180)
	motes.Size = NumberSequence.new(0.13, 0.09)
	motes.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.25, 0.35),
		NumberSequenceKeypoint.new(0.75, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	motes.Enabled = false
	motes.Parent = part
	return motes
end

-- Столб пузырей: растут, пока поднимаются, и лопаются у самой глади.
local function makeBubbles(vent: BasePart, height: number): ParticleEmitter
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "Column"
	bubbles.Texture = BUBBLE
	bubbles.Color = ColorSequence.new(Color3.fromRGB(226, 250, 255))
	bubbles.LightEmission = 0.35
	bubbles.LightInfluence = 0.3
	bubbles.Rate = 5
	bubbles.Speed = NumberRange.new(BUBBLE_SPEED)
	bubbles.Lifetime = NumberRange.new(math.max(0.5, height / BUBBLE_SPEED))
	bubbles.EmissionDirection = Enum.NormalId.Top
	bubbles.SpreadAngle = Vector2.new(4, 4)
	bubbles.Rotation = NumberRange.new(-20, 20)
	bubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.16, 0.08),
		NumberSequenceKeypoint.new(0.9, 0.5, 0.2),
		NumberSequenceKeypoint.new(1, 0.75, 0.2),
	})
	bubbles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.1, 0.1),
		NumberSequenceKeypoint.new(0.92, 0.15),
		NumberSequenceKeypoint.new(1, 1),
	})
	bubbles.Enabled = false
	bubbles.Parent = vent
	return bubbles
end

-- Скорости двух слоёв бликов разные: перекрываясь, они переливаются, как на настоящем дне.
local SPEEDS = { { 0.5, 0.28 }, { -0.36, 0.42 }, { 0.3, -0.5 } }

local function survey(tank: Tank)
	local model = tank.part.Parent
	if not model then
		return
	end
	for _, name in { "Caustics", "WaterTop" } do
		local sheet = model:FindFirstChild(name)
		local n = 0
		for _, inst in if sheet then sheet:GetChildren() else {} do
			if inst:IsA("Texture") then
				n += 1
				local speed = SPEEDS[(n - 1) % #SPEEDS + 1]
				table.insert(tank.drifts, { texture = inst, u = speed[1], v = speed[2] })
			end
		end
	end
	for _, inst in model:GetChildren() do
		if inst.Name == "Foam" then
			for _, texture in inst:GetChildren() do
				if texture:IsA("Texture") then
					table.insert(tank.drifts, { texture = texture, u = 0.22, v = 0 })
				end
			end
		end
	end
	for _, inst in model:GetChildren() do
		if inst:GetAttribute("Small") then
			for _, piece in inst:GetDescendants() do
				if piece:IsA("BasePart") and piece.CastShadow then
					table.insert(tank.small, piece)
				end
			end
		end
	end
	local water = model:FindFirstChild("Skin_aquarium_water")
	for _, inst in if water then water:GetDescendants() else {} do
		if inst:IsA("Bone") then
			local index = tonumber(inst.Name:match("^Wave(%d+)$"))
			if index then
				local i, j = (index - 1) % COLUMNS, (index - 1) // COLUMNS
				table.insert(tank.waves, { bone = inst, i = i, j = j })
			end
		end
	end
	tank.seen = true
end

local function switch(tank: Tank, on: boolean)
	tank.on = on
	for _, ray in tank.rays do
		ray.beam.Enabled = on
	end
	for _, emitter in tank.emitters do
		emitter.Enabled = on
	end
end

-- Взгляд из-под воды ----------------------------------------------------------------------

local function makeDive(): (inside: boolean, dt: number) -> ()
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "AquariumTint"
	tint.Enabled = false
	tint.Parent = Lighting
	local blur = Instance.new("BlurEffect")
	blur.Name = "AquariumBlur"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = Lighting
	local depth = 0
	return function(inside: boolean, dt: number)
		local goal = if inside then 1 else 0
		if depth == goal then
			return
		end
		local move = dt / DIVE_TIME
		depth = math.clamp(goal, depth - move, depth + move)
		tint.TintColor = Color3.new(1, 1, 1):Lerp(TINT, depth)
		tint.Saturation = 0.1 * depth
		tint.Contrast = 0.05 * depth
		blur.Size = BLUR * depth
		tint.Enabled = depth > 0
		blur.Enabled = depth > 0
	end
end

function AquariumFx.start()
	local tanks: { [Instance]: Tank } = {}
	local kelp: { [Instance]: Kelp } = {}

	local function addTank(inst: Instance)
		if inst:IsA("BasePart") and not tanks[inst] then
			tanks[inst] = {
				part = inst,
				rays = makeRays(inst),
				emitters = { makeMotes(inst) },
				drifts = {},
				waves = {},
				small = {},
				shaded = true,
				seen = false,
				on = false,
			}
		end
	end
	-- Пузыри включаются вместе со своим баком; если бак ещё не пришёл, ждём его.
	local function addVent(inst: Instance)
		task.spawn(function()
			local model = inst.Parent
			local inside = if model then model:WaitForChild("Inside", 20) else nil
			if not (inst:IsA("BasePart") and inside and inside:IsA("BasePart")) then
				return
			end
			addTank(inside)
			local tank = tanks[inside]
			local surface = inside.Position.Y + inside.Size.Y / 2
			local bubbles = makeBubbles(inst, surface - inst.Position.Y)
			bubbles.Enabled = tank.on
			table.insert(tank.emitters, bubbles)
		end)
	end
	local function addKelp(inst: Instance)
		if inst:IsA("Model") then
			-- Качаем вокруг основания куста, а не вокруг середины.
			local box, size = inst:GetBoundingBox()
			local base = box * CFrame.new(0, -size.Y / 2, 0)
			local swing = inst:GetAttribute("Sway")
			kelp[inst] = {
				model = inst,
				base = base,
				offset = base:ToObjectSpace(inst:GetPivot()),
				phase = base.X * 0.7 + base.Z * 0.4,
				swing = if typeof(swing) == "number" then swing else 1,
			}
		end
	end
	local function watch(tag: string, add: (Instance) -> ())
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	end
	watch("AquariumInside", addTank)
	watch("AquariumVent", addVent)
	watch("SeaSway", addKelp)
	CollectionService:GetInstanceRemovedSignal("AquariumInside"):Connect(function(inst)
		tanks[inst] = nil
	end)
	CollectionService:GetInstanceRemovedSignal("SeaSway"):Connect(function(inst)
		kelp[inst] = nil
	end)

	local READY = os.clock() + 4 -- к этому времени бак дошёл с сервера целиком
	local dive = makeDive()
	local player = Players.LocalPlayer
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		local camera = workspace.CurrentCamera
		if elapsed < STEP or not camera then
			return
		end
		local passed = elapsed
		elapsed = 0
		local eye = camera.CFrame.Position
		local t = os.clock()
		local under = false
		for _, tank in tanks do
			local part = tank.part
			local away = (part.Position - eye).Magnitude
			local near = away < TANK_RANGE
			if near ~= tank.on then
				switch(tank, near)
			end
			if tank.seen and (away < SHADE_RANGE) ~= tank.shaded then
				tank.shaded = not tank.shaded
				for _, piece in tank.small do
					piece.CastShadow = tank.shaded
				end
			end
			if not tank.seen and t > READY then
				survey(tank)
			end
			if not near then
				continue
			end
			local half = part.Size / 2
			local at = part.CFrame:PointToObjectSpace(eye)
			if math.abs(at.X) < half.X and math.abs(at.Y) < half.Y and math.abs(at.Z) < half.Z then
				under = true
			end
			for _, ray in tank.rays do
				local drift = math.sin(t * 0.23 + ray.phase) * half.X * 0.16
				ray.top.Position = Vector3.new(ray.x + drift * 0.4, half.Y, ray.z)
				ray.bottom.Position = Vector3.new(ray.x * 0.8 + drift, -half.Y, ray.z)
				-- Каждый луч медленно разгорается и гаснет, к дну сходит на нет.
				local glow = 0.9 + 0.05 * math.sin(t * 0.6 + ray.phase * 2)
				ray.beam.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, glow),
					NumberSequenceKeypoint.new(0.6, glow + (1 - glow) * 0.4),
					NumberSequenceKeypoint.new(1, 1),
				})
			end
			for _, drift in tank.drifts do
				local texture = drift.texture
				texture.OffsetStudsU = t * drift.u % texture.StudsPerTileU
				texture.OffsetStudsV = t * drift.v % texture.StudsPerTileV
			end
			if away < WAVE_RANGE then
				for _, wave in tank.waves do
					local height = math.sin(t * 1.3 + wave.i * 1.1 + wave.j * 0.6) * 0.6
						+ math.sin(t * 0.9 - wave.i * 0.7 + wave.j * 1.5) * 0.4
					wave.bone.Transform = CFrame.new(0, height * WAVE, 0)
				end
			end
		end
		-- В катсцене заброса камера своя, экран не трогаем.
		if player:GetAttribute("Casting") then
			dive(false, math.huge)
		else
			dive(under, passed)
		end
		for _, k in kelp do
			if (k.base.Position - eye).Magnitude < SWAY_RANGE then
				local lean = CFrame.Angles(
					math.sin(t * 0.9 + k.phase) * 0.07 * k.swing,
					0,
					math.cos(t * 0.7 + k.phase) * 0.06 * k.swing
				)
				k.model:PivotTo(k.base * lean * k.offset)
			end
		end
	end)
end

return AquariumFx
