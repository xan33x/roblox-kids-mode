--!strict
-- Силовое поле во входе аквариума. Сервер ставит в проём панели с тегом AquariumDoorField
-- (Game/Aquariums), а весь вид собирается здесь, на клиенте. Поле держит воду в баке:
--   * подсветка — сама панель становится полупрозрачным неоном;
--   * вода — синева гуще к порогу и светлая кромка по краям проёма, как натянутая плёнка;
--   * соты — текстура на обеих сторонах, медленно плывёт и мерцает;
--   * дрожание — поверх тонкая копия панели из материала ForceField;
--   * проход — в точке касания расходится круг и летят пузыри, поле вспыхивает и плавно гаснет.
-- Поле ни на что в игре не влияет: проходимо, сеть не нагружает.
-- Финальная графика меняется только в CONFIG и функциях build / pulse / flash.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)

local DoorField = {}

local PICTURE = Config.Harbor.Aquarium.Textures.Bubble

local CONFIG = {
	Tag = "AquariumDoorField",
	-- Текстура сот из art/fx/hexfield (build.py). Пусто — поле без сот.
	HexTexture = "rbxassetid://70778530034026",
	HexStuds = 1.4, -- ширина соты; высота плитки = ширина * sqrt(3) (так нарисована текстура)
	HexScroll = 0.25, -- студов в секунду, соты медленно плывут вверх
	IdleColor = Color3.fromRGB(70, 200, 255),
	HexColor = Color3.fromRGB(215, 250, 255),
	FlashColor = Color3.fromRGB(240, 252, 255),
	TintTransparency = 0.87, -- подсветка в покое
	TintFlash = 0.45, -- подсветка в момент прохода
	HexTransparency = 0, -- соты в покое (плюс мерцание)
	Shimmer = 0.3, -- размах мерцания сот
	ShimmerSpeed = 1.6,
	FlashTime = 0.7, -- возврат к покою после прохода
	PulseColor = Color3.fromRGB(170, 245, 255),
	PulseStart = 1.5, -- диаметр круга в момент касания
	PulseEnd = 8,
	PulseTime = 0.45,
	Depth = 1.6, -- насколько близко к плоскости поля считается касанием
	MaxDistance = 140, -- дальше камеры поле не анимируется и не проверяется
	Bubble = if PICTURE ~= "" then PICTURE else "rbxasset://textures/particles/sparkles_main.dds",
	Splash = 16, -- пузырей за проход
	RimColor = Color3.fromRGB(206, 250, 255),
	Rim = 0.09, -- ширина светлой кромки, доля проёма
	-- TODO: звук «вжух» при проходе.
}

type Field = {
	panel: BasePart,
	hexes: { Texture },
	splash: ParticleEmitter,
	splashAt: Attachment,
	inside: { [Model]: boolean },
	flashUntil: number,
}

local fields: { [BasePart]: Field } = {}

-- Плёнка воды с одной стороны поля: синева к низу и светлая кромка по четырём краям.
local function film(panel: BasePart, face: Enum.NormalId)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "WaterFilm"
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 12
	gui.LightInfluence = 0
	gui.MaxDistance = CONFIG.MaxDistance
	gui.Active = false
	local function band(
		anchor: Vector2,
		size: UDim2,
		turn: number,
		color: ColorSequence,
		from: number
	)
		local frame = Instance.new("Frame")
		frame.AnchorPoint = anchor
		frame.Position = UDim2.fromScale(anchor.X, anchor.Y)
		frame.Size = size
		frame.BackgroundColor3 = Color3.new(1, 1, 1)
		frame.BorderSizePixel = 0
		local gradient = Instance.new("UIGradient")
		gradient.Rotation = turn
		gradient.Color = color
		gradient.Transparency = NumberSequence.new(from, 1)
		gradient.Parent = frame
		frame.Parent = gui
	end
	local blue = ColorSequence.new(Color3.fromRGB(16, 84, 176), Color3.fromRGB(90, 206, 240))
	local rim = ColorSequence.new(CONFIG.RimColor)
	band(Vector2.zero, UDim2.fromScale(1, 1), 270, blue, 0.6)
	band(Vector2.zero, UDim2.fromScale(CONFIG.Rim, 1), 0, rim, 0.25)
	band(Vector2.new(1, 0), UDim2.fromScale(CONFIG.Rim, 1), 180, rim, 0.25)
	band(Vector2.zero, UDim2.fromScale(1, CONFIG.Rim), 90, rim, 0.25)
	band(Vector2.new(0, 1), UDim2.fromScale(1, CONFIG.Rim), 270, rim, 0.35)
	gui.Parent = panel
end

-- Пузыри на случай прохода: один излучатель на поле, его точку переносим к месту касания.
local function splasher(panel: BasePart): (ParticleEmitter, Attachment)
	local at = Instance.new("Attachment")
	at.Name = "Splash"
	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Texture = CONFIG.Bubble
	bubbles.Color = ColorSequence.new(CONFIG.FlashColor)
	bubbles.LightEmission = 0.6
	bubbles.LightInfluence = 0
	bubbles.Rate = 0
	bubbles.Lifetime = NumberRange.new(0.5, 1.1)
	bubbles.Speed = NumberRange.new(3, 8)
	bubbles.SpreadAngle = Vector2.new(180, 180)
	bubbles.Acceleration = Vector3.new(0, 5, 0)
	bubbles.Drag = 3
	bubbles.Size = NumberSequence.new(0.42, 0.12)
	bubbles.Transparency = NumberSequence.new(0.05, 1)
	bubbles.Parent = at
	at.Parent = panel
	return bubbles, at
end

local function build(panel: BasePart): Field
	panel.Material = Enum.Material.Neon
	panel.Color = CONFIG.IdleColor
	panel.Transparency = CONFIG.TintTransparency

	-- Дрожание силового поля поверх подсветки.
	local wobble = panel:Clone()
	wobble.Name = "DoorFieldWobble"
	wobble:ClearAllChildren()
	for _, tag in wobble:GetTags() do
		wobble:RemoveTag(tag)
	end
	wobble.Material = Enum.Material.ForceField
	wobble.Transparency = 0
	wobble.Size = panel.Size + Vector3.new(0, 0, 0.05)
	wobble.Parent = panel

	local hexes = {}
	if CONFIG.HexTexture ~= "" then
		for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
			local tex = Instance.new("Texture")
			tex.Texture = CONFIG.HexTexture
			tex.Face = face
			tex.Color3 = CONFIG.HexColor
			tex.StudsPerTileU = CONFIG.HexStuds
			tex.StudsPerTileV = CONFIG.HexStuds * math.sqrt(3)
			tex.Transparency = CONFIG.HexTransparency
			tex.Parent = panel
			table.insert(hexes, tex)
		end
	end
	film(panel, Enum.NormalId.Front)
	film(panel, Enum.NormalId.Back)
	local splash, splashAt = splasher(panel)
	return {
		panel = panel,
		hexes = hexes,
		splash = splash,
		splashAt = splashAt,
		inside = {},
		flashUntil = 0,
	}
end

-- Расходящийся круг в точке касания.
local function pulse(panel: BasePart, point: Vector3)
	local disc = Instance.new("Part")
	disc.Name = "DoorPulse"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = CONFIG.PulseColor
	disc.Transparency = 0.15
	disc.Size = Vector3.new(0.1, CONFIG.PulseStart, CONFIG.PulseStart)
	-- Ось цилиндра — X; разворачиваем её по нормали поля.
	disc.CFrame = CFrame.lookAt(point, point + panel.CFrame.LookVector)
		* CFrame.Angles(0, math.pi / 2, 0)
	disc.Parent = workspace
	TweenService:Create(
		disc,
		TweenInfo.new(CONFIG.PulseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			Size = Vector3.new(0.1, CONFIG.PulseEnd, CONFIG.PulseEnd),
			Transparency = 1,
		}
	):Play()
	task.delay(CONFIG.PulseTime, function()
		disc:Destroy()
	end)
end

-- Поле целиком вспыхивает и плавно гаснет.
local function flash(field: Field)
	local info = TweenInfo.new(CONFIG.FlashTime, Enum.EasingStyle.Sine)
	field.panel.Color = CONFIG.FlashColor
	field.panel.Transparency = CONFIG.TintFlash
	TweenService:Create(field.panel, info, {
		Color = CONFIG.IdleColor,
		Transparency = CONFIG.TintTransparency,
	}):Play()
	for _, tex in field.hexes do
		tex.Color3 = CONFIG.FlashColor
		TweenService:Create(tex, info, { Color3 = CONFIG.HexColor }):Play()
	end
	field.flashUntil = os.clock() + CONFIG.FlashTime
end

local function touch(field: Field, point: Vector3)
	local panel = field.panel
	local loc = panel.CFrame:PointToObjectSpace(point)
	local half = panel.Size / 2
	local x = math.clamp(loc.X, -half.X, half.X)
	local y = math.clamp(loc.Y, -half.Y, half.Y)
	pulse(panel, panel.CFrame:PointToWorldSpace(Vector3.new(x, y, 0)))
	field.splashAt.Position = Vector3.new(x, y, 0)
	field.splash:Emit(CONFIG.Splash)
	flash(field)
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local now = os.clock()
	for panel, field in fields do
		if (panel.Position - eye).Magnitude > CONFIG.MaxDistance then
			continue
		end
		-- Соты плывут и мерцают; во время вспышки ярче.
		local glow = if now < field.flashUntil then 0 else CONFIG.HexTransparency
		for i, tex in field.hexes do
			tex.OffsetStudsV = now * CONFIG.HexScroll
			tex.Transparency = glow
				+ CONFIG.Shimmer * (0.5 + 0.5 * math.sin(now * CONFIG.ShimmerSpeed + i))
		end
		-- Проход персонажа через плоскость поля.
		local half = panel.Size / 2
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not (character and root and root:IsA("BasePart")) then
				continue
			end
			local loc = panel.CFrame:PointToObjectSpace(root.Position)
			local hit = math.abs(loc.Z) < CONFIG.Depth
				and math.abs(loc.X) < half.X + 1
				and math.abs(loc.Y) < half.Y + 3
			if hit and not field.inside[character] then
				touch(field, root.Position)
			end
			field.inside[character] = if hit then true else nil
		end
	end
end

function DoorField.start()
	local function add(inst: Instance)
		if inst:IsA("BasePart") and not fields[inst] then
			fields[inst] = build(inst)
		end
	end
	for _, inst in CollectionService:GetTagged(CONFIG.Tag) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(CONFIG.Tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(CONFIG.Tag):Connect(function(inst)
		if inst:IsA("BasePart") then
			fields[inst] = nil
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return DoorField
