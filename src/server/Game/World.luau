--!strict
-- Строит карту: огороженное поле, 8 баз в ряд, 3 зоны с плюшами, дорожки, фонари,
-- деревья, арки зон и свет с пост-обработкой. Логика игры берёт из карты только
-- площадку и полки баз и прямоугольники зон: их размеры и места не меняются.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Biomes = require(ReplicatedStorage.Shared.Biomes)

local World = {}

function World.create(className: string, props: { [string]: any }): any
	local inst: any = Instance.new(className :: any)
	for key, value in props do
		if key ~= "Parent" then
			inst[key] = value
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function World.label(adornee: BasePart, text: string, offsetY: number, color: Color3?): TextLabel
	local gui = World.create("BillboardGui", {
		Size = UDim2.fromOffset(240, 64),
		StudsOffset = Vector3.new(0, offsetY, 0),
		MaxDistance = 120,
		Adornee = adornee,
		Parent = adornee,
	})
	return World.create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = text,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		TextColor3 = color or Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.2,
		Parent = gui,
	})
end

local function block(props: { [string]: any }): Part
	props.Anchored = true
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	return World.create("Part", props)
end

-- Цилиндр, стоящий торцом вверх: height — высота, diameter — диаметр.
local function disc(props: { [string]: any }, at: Vector3, height: number, diameter: number): Part
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, diameter, diameter)
	props.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.pi / 2)
	return block(props)
end

local function ball(props: { [string]: any }, at: Vector3, diameter: number): Part
	props.Shape = Enum.PartType.Ball
	props.Size = Vector3.new(diameter, diameter, diameter)
	props.Position = at
	return block(props)
end

local function glow(parent: Instance, color: Color3, range: number, brightness: number)
	World.create("PointLight", {
		Color = color,
		Range = range,
		Brightness = brightness,
		Shadows = false,
		Parent = parent,
	})
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local CANDY = { rgb(255, 140, 190), rgb(120, 230, 210), rgb(255, 225, 110), rgb(140, 190, 255) }
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

-- Свет и пост-обработка: мягкий дневной свет, дымка вдали, свечение неона.
-- Технология освещения Future задаётся в default.project.json: из скрипта её не поставить.
local function setupLighting()
	local Lighting = game:GetService("Lighting")
	Lighting.ClockTime = 14.5
	Lighting.Brightness = 2.2
	Lighting.Ambient = rgb(80, 80, 100)
	Lighting.OutdoorAmbient = rgb(150, 150, 170)
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.GlobalShadows = true
	Lighting.ShadowSoftness = 0.3
	Lighting.ExposureCompensation = 0
	for _, child in Lighting:GetChildren() do
		if child:GetAttribute("PlushWorld") then
			child:Destroy()
		end
	end
	local function effect(className: string, props: { [string]: any })
		local inst = World.create(className, props)
		inst:SetAttribute("PlushWorld", true)
		inst.Parent = Lighting
	end
	effect("Atmosphere", {
		Density = 0.28,
		Offset = 0.25,
		Color = rgb(199, 226, 255),
		Decay = rgb(106, 140, 200),
		Glare = 0.3,
		Haze = 1.2,
	})
	-- Порог выше яркости белых поверхностей под солнцем: светится только неон.
	-- При 1.2 на высоком качестве графики белые полки и пастельные базы расплывались в сияние.
	effect("BloomEffect", { Intensity = 0.4, Size = 18, Threshold = 2 })
	effect("ColorCorrectionEffect", { Saturation = 0.12, Contrast = 0.06, Brightness = 0.02 })
	effect("SunRaysEffect", { Intensity = 0.05, Spread = 0.6 })
end

-- Границы поля по базам, зонам и лобби, с запасом по краям.
local function fieldBounds(): (number, number, number)
	local baseHalf = (Config.Base.Count - 1) * Config.Base.Spacing / 2 + 14
	local halfX = math.max(baseHalf + 14, 120 + 12)
	local maxZ = -math.huge
	for _, zc in Config.Zones do
		maxZ = math.max(maxZ, zc.z + zc.depth / 2)
	end
	return halfX, -52, maxZ + 7
end

-- Ограда: столбики с цветными светящимися шариками, две перекладины
-- и невидимая высокая стена, чтобы никто не выпал и не выпрыгнул с поля.
local function buildFence(folder: Folder, halfX: number, minZ: number, maxZ: number)
	local fence: Model = World.create("Model", { Name = "Fence", Parent = folder })
	local corners = {
		Vector3.new(-halfX, 0, minZ),
		Vector3.new(halfX, 0, minZ),
		Vector3.new(halfX, 0, maxZ),
		Vector3.new(-halfX, 0, maxZ),
	}
	local postIndex = 0
	for side = 1, 4 do
		local a, b = corners[side], corners[side % 4 + 1]
		local length = (b - a).Magnitude
		local dir = (b - a).Unit
		local mid = (a + b) / 2
		local look = CFrame.lookAt(mid, mid + dir)
		for _, y in { 1.6, 3.6 } do
			block({
				Name = "Rail",
				Size = Vector3.new(0.5, 0.6, length),
				CFrame = look + Vector3.new(0, y, 0),
				Color = rgb(255, 250, 240),
				Material = Enum.Material.SmoothPlastic,
				Parent = fence,
			})
		end
		block({
			Name = "Wall",
			Size = Vector3.new(1, 60, length),
			CFrame = look + Vector3.new(0, 30, 0),
			Transparency = 1,
			CastShadow = false,
			Parent = fence,
		})
		local posts = math.floor(length / 8)
		for p = 0, posts - 1 do
			postIndex += 1
			local at = a + dir * (p * length / posts)
			disc({
				Name = "Post",
				Color = rgb(255, 250, 240),
				Material = Enum.Material.SmoothPlastic,
				Parent = fence,
			}, at + Vector3.new(0, 2.5, 0), 5, 1.1)
			local color = CANDY[postIndex % #CANDY + 1]
			local cap = ball({
				Name = "Cap",
				Color = color,
				Material = Enum.Material.Neon,
				Parent = fence,
			}, at + Vector3.new(0, 5.4, 0), 1.5)
			if postIndex % 5 == 0 then
				glow(cap, color, 10, 1)
			end
		end
	end
end

local function buildTree(folder: Instance, at: Vector3, scale: number, crown: Color3)
	local tree: Model = World.create("Model", { Name = "Tree", Parent = folder })
	disc({
		Name = "Trunk",
		Color = rgb(150, 105, 70),
		Material = Enum.Material.Wood,
		Parent = tree,
	}, at + Vector3.new(0, 3 * scale, 0), 6 * scale, 1.4 * scale)
	local offsets = { Vector3.new(0, 7, 0), Vector3.new(1.6, 6, 0.8), Vector3.new(-1.4, 6.2, -1) }
	for i, offset in offsets do
		ball({
			Name = "Crown",
			Color = crown:Lerp(Color3.new(1, 1, 1), (i - 1) * 0.08),
			Material = Enum.Material.SmoothPlastic,
			Parent = tree,
		}, at + offset * scale, (if i == 1 then 5.5 else 4) * scale)
	end
end

local function buildLamp(folder: Instance, at: Vector3)
	disc({
		Name = "LampPost",
		Color = rgb(70, 60, 90),
		Material = Enum.Material.Metal,
		Parent = folder,
	}, at + Vector3.new(0, 4, 0), 8, 0.6)
	local bulb = ball({
		Name = "LampBulb",
		Color = rgb(255, 235, 180),
		Material = Enum.Material.Neon,
		Parent = folder,
	}, at + Vector3.new(0, 8.4, 0), 1.6)
	glow(bulb, rgb(255, 225, 170), 16, 1.5)
end

local function surfaceText(part: Part, face: Enum.NormalId, text: string, color: Color3)
	local gui = World.create("SurfaceGui", {
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 30,
		LightInfluence = 0,
		Parent = part,
	})
	World.create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = color,
		TextStrokeTransparency = 0.3,
		Text = text,
		Parent = gui,
	})
end

-- Арка на входе в зону: название и нужная скорость видны издалека.
local function buildGate(folder: Instance, z: number, title: string, color: Color3)
	local gate: Model = World.create("Model", { Name = "Gate", Parent = folder })
	for _, x in { -10, 10 } do
		disc({
			Name = "Pillar",
			Color = rgb(255, 250, 240),
			Material = Enum.Material.SmoothPlastic,
			Parent = gate,
		}, Vector3.new(x, 5, z), 10, 1.8)
		local top = ball({
			Name = "PillarTop",
			Color = color,
			Material = Enum.Material.Neon,
			Parent = gate,
		}, Vector3.new(x, 10.6, z), 2.4)
		glow(top, color, 14, 1.2)
	end
	local beam = block({
		Name = "Beam",
		Size = Vector3.new(22, 3.2, 1.2),
		Position = Vector3.new(0, 11.5, z),
		Color = color:Lerp(Color3.new(0, 0, 0), 0.45),
		Material = Enum.Material.SmoothPlastic,
		Parent = gate,
	})
	block({
		Name = "BeamTrim",
		Size = Vector3.new(22.4, 0.35, 1.4),
		Position = Vector3.new(0, 9.8, z),
		Color = color,
		Material = Enum.Material.Neon,
		Parent = gate,
	})
	surfaceText(beam, Enum.NormalId.Front, title, Color3.new(1, 1, 1))
	surfaceText(beam, Enum.NormalId.Back, title, Color3.new(1, 1, 1))
	return beam
end

local ZONE_LOOK = {
	{
		color = rgb(240, 215, 160),
		material = Enum.Material.Pavement,
		trim = rgb(255, 200, 90),
		icon = "🏠",
	},
	{
		color = rgb(70, 165, 125), -- с бирюзой: обычная трава сливалась с полем
		material = Enum.Material.Grass,
		trim = rgb(120, 255, 150),
		icon = "🌳",
	},
	{
		color = rgb(200, 95, 85),
		material = Enum.Material.Slate,
		trim = rgb(255, 120, 200),
		icon = "⭐",
	},
	{
		color = rgb(235, 245, 255),
		material = Enum.Material.Snow,
		trim = rgb(150, 220, 255),
		icon = "❄️",
	},
	{
		color = rgb(232, 222, 255),
		material = Enum.Material.SmoothPlastic,
		trim = rgb(255, 170, 240),
		icon = "☁️",
	},
}

-- Кроны деревьев по биому: белые в Снежной долине, пастельные на Облачном острове.
local BIOME_CROWNS: { [number]: { Color3 } } = {
	[4] = { rgb(240, 250, 255), rgb(200, 230, 255) },
	[5] = { rgb(255, 200, 240), rgb(210, 200, 255) },
}

local function zoneAt(z: number): number?
	for zi, zc in Config.Zones do
		if math.abs(z - zc.z) <= zc.depth / 2 + 7 then
			return zi
		end
	end
	return nil
end

-- Барьер перед биомом: светящаяся стена во всю ширину поля. На сервере она
-- без столкновений; твёрдую копию для тех, кому не хватает кроссовок, делает
-- клиент (Controllers/BiomeBarriers), а сервер проверяет положение игроков.
local function buildBarrier(
	folder: Instance,
	zi: number,
	zc: Types.ZoneConfig,
	halfX: number,
	color: Color3
)
	local z = Biomes.barrierZ(zc)
	local wall = block({
		Name = "Barrier" .. zi,
		Size = Vector3.new(halfX * 2, 20, 1),
		Position = Vector3.new(0, 10, z),
		Color = color,
		Material = Enum.Material.ForceField,
		CanCollide = false,
		CastShadow = false,
		Parent = folder,
	})
	wall:SetAttribute("MinSpeed", zc.minSpeedLevel)
	wall:SetAttribute("BarrierZ", z)
	World.label(
		wall,
		string.format(
			"👟 %d · нужны кроссовки %d",
			zc.minSpeedLevel,
			zc.minSpeedLevel
		),
		-3,
		color
	)
end

local function buildSnowfall(folder: Instance, zc: Types.ZoneConfig)
	local sky = block({
		Name = "Snowfall",
		Size = Vector3.new(240, 1, zc.depth),
		Position = Vector3.new(0, 30, zc.z),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CastShadow = false,
		Parent = folder,
	})
	World.create("ParticleEmitter", {
		Texture = SPARKLE,
		Color = ColorSequence.new(Color3.new(1, 1, 1)),
		LightEmission = 0.6,
		Rate = 60,
		Lifetime = NumberRange.new(6, 8),
		Speed = NumberRange.new(3, 5),
		EmissionDirection = Enum.NormalId.Bottom,
		SpreadAngle = Vector2.new(15, 15),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		Size = NumberSequence.new(0.3),
		Parent = sky,
	})
end

local function buildClouds(folder: Instance, zc: Types.ZoneConfig)
	for i = 0, 5 do
		local side = if i % 2 == 0 then -1 else 1
		local center =
			Vector3.new(side * (108 + (i % 3) * 4), 3 + (i % 3), zc.z - zc.depth / 2 + 8 + i * 7)
		for k = 0, 2 do
			ball({
				Name = "Cloud",
				Color = Color3.new(1, 1, 1),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				CastShadow = false,
				Parent = folder,
			}, center + Vector3.new((k - 1) * 3.2, (k % 2) * 1.2, 0), 4.5 + (k % 2) * 1.5)
		end
	end
end

function World.build(): ({ Types.BaseInfo }, { Types.ZoneInfo }, Folder)
	local folder: Folder = World.create("Folder", { Name = "PlushWorld", Parent = workspace })
	setupLighting()
	local halfX, minZ, maxZ = fieldBounds()
	local centerZ = (minZ + maxZ) / 2

	-- Луг вокруг поля и само поле, чуть светлее.
	block({
		Name = "Meadow",
		Size = Vector3.new(800, 1, 800),
		Position = Vector3.new(0, -0.55, centerZ),
		Color = rgb(95, 170, 85),
		Material = Enum.Material.Grass,
		Parent = folder,
	})
	block({
		Name = "Ground",
		Size = Vector3.new(halfX * 2, 1, maxZ - minZ),
		Position = Vector3.new(0, -0.5, centerZ),
		Color = rgb(125, 205, 110),
		Material = Enum.Material.Grass,
		Parent = folder,
	})
	buildFence(folder, halfX, minZ, maxZ)

	-- Холмы за оградой, чтобы горизонт не был пустым.
	local scenery: Folder = World.create("Folder", { Name = "Scenery", Parent = folder })
	for i = 0, 9 do
		local angle = i / 10 * math.pi * 2
		local radius = 300 + (i % 3) * 40
		ball(
			{
				Name = "Hill",
				Color = rgb(90, 165 + (i % 3) * 10, 85),
				Material = Enum.Material.Grass,
				CastShadow = false,
				Parent = scenery,
			},
			Vector3.new(math.cos(angle) * radius, -30, centerZ + math.sin(angle) * radius),
			110 + (i % 4) * 25
		)
	end

	-- Дорожки: площадь лобби, аллея к зонам и поперечная дорожка за базами.
	local pathColor = rgb(245, 225, 185)
	disc(
		{ Name = "Plaza", Color = pathColor, Material = Enum.Material.Pavement, Parent = folder },
		Vector3.new(0, 0.1, -30),
		0.2,
		30
	)
	local firstZone = Config.Zones[1]
	local avenueEnd = firstZone.z - firstZone.depth / 2
	block({
		Name = "Avenue",
		Size = Vector3.new(12, 0.2, avenueEnd - -30),
		Position = Vector3.new(0, 0.1, (avenueEnd - 30) / 2),
		Color = pathColor,
		Material = Enum.Material.Pavement,
		Parent = folder,
	})
	block({
		Name = "CrossPath",
		Size = Vector3.new(halfX * 2 - 4, 0.2, 10),
		Position = Vector3.new(0, 0.1, 32),
		Color = pathColor,
		Material = Enum.Material.Pavement,
		Parent = folder,
	})
	-- Фонари вдоль аллеи, кроме полосы баз (там стоят полы соседних баз).
	for z = -18, avenueEnd - 6, 12 do
		if math.abs(z) > 16 then
			for _, x in { -9, 9 } do
				buildLamp(scenery, Vector3.new(x, 0, z))
			end
		end
	end

	World.create("SpawnLocation", {
		Name = "Lobby",
		Anchored = true,
		Size = Vector3.new(10, 1, 10),
		Position = Vector3.new(0, 0.5, -30),
		Color = rgb(255, 225, 110),
		Material = Enum.Material.SmoothPlastic,
		Neutral = true,
		Duration = 0,
		Parent = folder,
	})

	local bases: { Types.BaseInfo } = {}
	local startX = -((Config.Base.Count - 1) * Config.Base.Spacing) / 2
	for i = 1, Config.Base.Count do
		local x = startX + (i - 1) * Config.Base.Spacing
		local hue = (i - 1) / Config.Base.Count
		local baseColor = Color3.fromHSV(hue, 0.35, 1)
		local glowColor = Color3.fromHSV(hue, 0.6, 1)
		local model: Model = World.create("Model", { Name = "Base" .. i, Parent = folder })
		local floor = disc({
			Name = "Floor",
			Color = baseColor,
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		}, Vector3.new(x, 0.5, 0), 1, 27)
		disc({
			Name = "Rim",
			Color = glowColor,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		}, Vector3.new(x, 0.35, 0), 0.7, 28.2)
		local pad = disc({
			Name = "Pad",
			Color = rgb(255, 240, 140),
			Material = Enum.Material.Neon,
			Parent = model,
		}, Vector3.new(x, 1.2, 0), 0.4, 7)
		glow(pad, rgb(255, 235, 150), 12, 1.2)
		local padPoint = World.create("Attachment", { Parent = pad })
		World.create("ParticleEmitter", {
			Texture = SPARKLE,
			Color = ColorSequence.new(rgb(255, 240, 150), glowColor),
			LightEmission = 1,
			Rate = 4,
			Lifetime = NumberRange.new(1.5, 2.5),
			Speed = NumberRange.new(1.5, 3),
			SpreadAngle = Vector2.new(25, 25),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.2, 0.35),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Parent = padPoint,
		})
		local slots: { Part } = {}
		for s = 1, Config.Base.SlotCount do
			local angle = (s - 1) / Config.Base.SlotCount * math.pi * 2
			local px, pz = x + math.cos(angle) * 9, math.sin(angle) * 9
			slots[s] = block({
				Name = "Slot" .. s,
				Size = Vector3.new(3, 1, 3),
				Position = Vector3.new(px, 1.5, pz),
				Color = rgb(255, 252, 245),
				Material = Enum.Material.SmoothPlastic,
				Parent = model,
			})
			disc({
				Name = "SlotRing" .. s,
				Color = glowColor,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = model,
			}, Vector3.new(px, 1.08, pz), 0.18, 4.2)
		end
		model.PrimaryPart = floor
		bases[i] = {
			index = i,
			floor = floor,
			pad = pad,
			slots = slots,
			sign = World.label(pad, "Свободная база", 7),
		}
	end

	local zones: { Types.ZoneInfo } = {}
	local barriers: Folder = World.create("Folder", { Name = "Barriers", Parent = folder })
	for zi, zc in Config.Zones do
		local look = ZONE_LOOK[zi] or ZONE_LOOK[1]
		local size = Vector3.new(240, 0.2, zc.depth)
		local center = Vector3.new(0, 0.11, zc.z)
		block({
			Name = "Zone" .. zi,
			Size = size,
			Position = center,
			Color = look.color,
			Material = look.material,
			Parent = folder,
		})
		-- Светящиеся бортики по краям зоны.
		for _, dz in { -zc.depth / 2, zc.depth / 2 } do
			block({
				Name = "ZoneTrim" .. zi,
				Size = Vector3.new(240, 0.25, 0.5),
				Position = Vector3.new(0, 0.3, zc.z + dz),
				Color = look.trim,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Parent = folder,
			})
		end
		local requirement = if zc.minSpeedLevel > 0
			then string.format("👟 %d", zc.minSpeedLevel)
			else "для всех"
		local beam = buildGate(
			folder,
			zc.z - zc.depth / 2,
			string.format("%s %s · %s", look.icon, string.upper(zc.name), requirement),
			look.trim
		)
		beam.Name = "ZoneSign" .. zi
		if zc.minSpeedLevel > 0 then
			buildBarrier(barriers, zi, zc, halfX, look.trim)
		end
		if zi == 4 then
			buildSnowfall(scenery, zc)
		elseif zi == 5 then
			buildClouds(scenery, zc)
		end
		zones[zi] = { index = zi, config = zc, center = center, size = size }
	end

	-- Деревья вдоль ограды, по обе стороны поля.
	local crowns = { rgb(110, 200, 100), rgb(255, 170, 200), rgb(140, 220, 160) }
	local n = 0
	for z = minZ + 20, maxZ - 10, 24 do
		for _, x in { -halfX + 6, halfX - 6 } do
			n += 1
			local biome = zoneAt(z)
			local palette = if biome and BIOME_CROWNS[biome] then BIOME_CROWNS[biome] else crowns
			buildTree(
				scenery,
				Vector3.new(x, 0, z),
				0.9 + (n % 3) * 0.15,
				palette[n % #palette + 1]
			)
		end
	end

	return bases, zones, folder
end

return World
