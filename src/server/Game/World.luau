--!strict
-- Строит гавань Cast For Sea Monsters: широкий пирс с белой линией заброса, 5 аквариумов
-- полукругом входом к пирсу, стекло Кракена, пальмы, фонари, свет и границы.
-- Рельеф (пляж, залив, скалы, горы) — Game/Bay. Раскладка — Config.Harbor (раздел 3.8 GDD).
-- Берег вдоль z = 0, океан в сторону +z, уровень воды y = 0.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SeaColors = require(ReplicatedStorage.Shared.SeaColors)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)

local Bay = require(script.Parent.Bay)
local KrakenGate = require(script.Parent.KrakenGate)
local SeaProps = require(script.Parent.SeaProps)
local Reef = require(script.Parent.Reef)
local Waterfront = require(script.Parent.Waterfront)
local World = {}

local H = Config.Harbor
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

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

local function part(props: { [string]: any }): Part
	props.Anchored = true
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	return World.create("Part", props)
end

-- Вертикальный цилиндр: центр, высота, диаметр.
local function pillar(
	props: { [string]: any },
	center: Vector3,
	height: number,
	diameter: number
): Part
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, diameter, diameter)
	props.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2)
	return part(props)
end

local function ball(props: { [string]: any }, center: Vector3, diameter: number): Part
	props.Shape = Enum.PartType.Ball
	props.Size = Vector3.new(diameter, diameter, diameter)
	props.Position = center
	return part(props)
end

-- Надписи мира — тем же шрифтом и с тем же контуром, что интерфейс (client/Ui).
function World.inked(label: TextLabel, thickness: number): TextLabel
	label.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
	label.TextStrokeTransparency = 1
	World.create("UIStroke", {
		Color = Color3.fromRGB(27, 35, 72),
		Thickness = thickness,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = label,
	})
	return label
end

function World.label(adornee: BasePart, text: string, offsetY: number, color: Color3?): TextLabel
	local gui = World.create("BillboardGui", {
		Size = UDim2.fromOffset(260, 70),
		StudsOffset = Vector3.new(0, offsetY, 0),
		MaxDistance = 220,
		Adornee = adornee,
		Parent = adornee,
	})
	return World.inked(
		World.create("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = text,
			TextScaled = true,
			TextColor3 = color or Color3.new(1, 1, 1),
			Parent = gui,
		}),
		3
	)
end

local function surfaceText(target: BasePart, face: Enum.NormalId, text: string): TextLabel
	local gui = World.create("SurfaceGui", {
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		LightInfluence = 0,
		Parent = target,
	})
	return World.create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy),
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		Parent = gui,
	})
end

-- Свет и небо ----------------------------------------------------------------------

local function setupLighting()
	-- Тёплое солнце после полудня: длинные мягкие тени и блики на воде. Реалистичный стиль света
	-- задан в default.project.json (Technology = Future): из скрипта Roblox его менять не даёт,
	-- а LightingStyle из файла Rojo Studio 0.751 читает как Soft.
	Lighting.ClockTime = 15.6
	Lighting.GeographicLatitude = 28
	Lighting.Brightness = 3
	Lighting.ExposureCompensation = 0.05
	Lighting.Ambient = rgb(48, 54, 66)
	Lighting.OutdoorAmbient = rgb(112, 124, 142)
	Lighting.ColorShift_Top = rgb(60, 38, 14)
	Lighting.ShadowSoftness = 0.15
	Lighting.EnvironmentDiffuseScale = 1
	Lighting.EnvironmentSpecularScale = 1
	Lighting.GlobalShadows = true
	for _, child in Lighting:GetChildren() do
		if child:GetAttribute("Harbor") then
			child:Destroy()
		end
	end
	local function effect(className: string, props: { [string]: any })
		local inst = World.create(className, props)
		inst:SetAttribute("Harbor", true)
		inst.Parent = Lighting
	end
	-- Дымка скрывает край океана и даёт ощущение «очень далеко».
	effect("Atmosphere", {
		Density = 0.36,
		Offset = 0.12,
		Color = rgb(199, 214, 226),
		Decay = rgb(116, 140, 164),
		Glare = 0.35,
		Haze = 1.9,
	})
	effect("BloomEffect", { Intensity = 0.5, Size = 28, Threshold = 1.6 })
	effect(
		"ColorCorrectionEffect",
		{ Saturation = 0.08, Contrast = 0.1, TintColor = rgb(255, 249, 240) }
	)
	effect("SunRaysEffect", { Intensity = 0.09, Spread = 0.85 })

	local terrain = workspace.Terrain
	-- Чистая бирюзовая вода: с пирса видно песок, кораллы и рыб. Отражение слабее обычного,
	-- иначе скалы и небо закрывают дно.
	terrain.WaterColor = SeaColors.HARBOR
	terrain.WaterTransparency = 0.66
	terrain.WaterReflectance = 0.3
	terrain.WaterWaveSize = 0.05 -- на крупной волне дно рассыпается в рябь
	terrain.WaterWaveSpeed = 9
	terrain:SetMaterialColor(Enum.Material.Sand, Bay.SAND_COLOR)
	terrain:SetMaterialColor(Enum.Material.Ground, Bay.DEEP_COLOR)
	terrain:SetMaterialColor(Enum.Material.Grass, rgb(104, 142, 68))
	if not terrain:FindFirstChildOfClass("Clouds") then
		World.create("Clouds", { Cover = 0.45, Density = 0.6, Parent = terrain })
	end
end

-- Море за стеклом ---------------------------------------------------------------------

-- Сквозь Material.Glass (стёкла аквариумов) Roblox не рисует воду Terrain и прозрачные детали:
-- вместо океана был виден песок. Непрозрачная плоскость цвета воды под поверхностью видна
-- сквозь стекло, а снаружи её закрывает вода. Глубже 2,5 студа — иначе торчит во впадинах
-- волн и сквозь упрощённую дальнюю воду.
-- Клиент (Controllers/SeaView) прячет её, когда камера над морем или под водой.
local function buildWaterBehindGlass()
	World.create("Part", {
		Name = "WaterBehindGlass",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Size = Vector3.new(300, 0.2, 440),
		Position = Vector3.new(0, H.WaterLevel - 2.8, 240),
		Color = SeaColors.HARBOR,
		Material = Enum.Material.SmoothPlastic,
		Parent = workspace,
	})
end

-- Пирс --------------------------------------------------------------------------------

local function buildLamp(model: Model, at: Vector3)
	local bulb = ball({
		Name = "LampBulb",
		Color = rgb(255, 235, 180),
		Material = Enum.Material.Neon,
		Parent = model,
	}, at + Vector3.new(0, 7.3, 0), 1.4)
	World.create("PointLight", {
		Color = rgb(255, 225, 170),
		Range = 16,
		Brightness = 1.2,
		Shadows = false,
		Parent = bulb,
	})
	local post = pillar({
		Name = "LampPost",
		Color = rgb(60, 60, 80),
		Material = Enum.Material.Metal,
		Parent = model,
	}, at + Vector3.new(0, 3.5, 0), 7, 0.5)
	if Skins.place("pier_lamp", CFrame.new(at), model) then
		Skins.hide(post)
	end
end

-- Белая линия вдоль всей перекладины: зашёл за неё из любого места — начался заброс.
local function buildCastLine(model: Model)
	local P = H.Pier
	local y = P.DeckHeight + 0.07
	local lineZ = P.StemLength + P.BarWidth - P.LineInset
	local function strip(name: string, z: number, wide: number, color: Color3)
		return part({
			Name = name,
			Size = Vector3.new(P.BarLength - 1.5, 0.12, wide),
			Position = Vector3.new(0, y, z),
			Color = color,
			Material = Enum.Material.Neon,
			CanCollide = false,
			CastShadow = false,
			Parent = model,
		})
	end
	local line = strip("CastLine", lineZ, 0.55, rgb(255, 255, 255))
	strip("CastEdge", lineZ + 0.62, 0.6, rgb(226, 96, 14))
	CollectionService:AddTag(line, "CastLine")
	-- Стрелка над линией: видно, куда идти, даже если не умеешь читать.
	local anchor = part({
		Name = "CastArrow",
		Size = Vector3.one,
		Position = Vector3.new(0, P.DeckHeight + 6, lineZ),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	local label = World.label(anchor, "🎣 CAST\n▼", 0)
	local gui = label.Parent :: BillboardGui
	gui.Size = UDim2.fromScale(9, 4.4)
	gui.MaxDistance = 160
	-- Место катсцены: круг в середине, откуда у всех летит крючок.
	pillar({
		Name = "CastPlate",
		Color = rgb(255, 205, 80),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	}, Vector3.new(H.Cast.X, P.DeckHeight + 0.03, P.StemLength + P.BarWidth - 1.4), 0.08, 2.4)
end

-- Пологий деревянный заход с песка на настил во всю ширину пирса. Нижний край утоплен в песок:
-- ни ступеньки, ни щели. Секции те же, что у пирса, только наклонены.
local function buildRamp(model: Model)
	local P = H.Pier
	local LONG = 10 -- длина секции настила
	local drop = P.DeckHeight - (H.LandHeight - 0.06)
	local slope = math.asin(drop / LONG)
	-- Верхний край ровно у начала настила, поверхность уходит вниз к суше (−Z).
	local top = CFrame.new(0, P.DeckHeight, P.StemStart) * CFrame.Angles(-slope, 0, 0)
	local wood = rgb(170, 120, 80)
	local body = part({
		Name = "Ramp",
		Size = Vector3.new(P.StemWidth, 1, LONG),
		CFrame = top * CFrame.new(0, -0.5, -LONG / 2),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	if Skins.has("pier_deck") then
		Skins.hide(body)
		for i = 0, P.StemWidth / 12 - 1 do
			local at = top * CFrame.new(-P.StemWidth / 2 + 6 + 12 * i, 0, -LONG / 2)
			Skins.place("pier_deck", at * CFrame.Angles(0, math.pi * (i % 2), 0), model)
		end
	end
	for _, side in { -1, 1 } do
		-- Бортик с круглым столбиком у песка, рядом фонарь.
		local x = side * (P.StemWidth / 2 + 0.1)
		part({
			Name = "RampCurb",
			Size = Vector3.new(0.7, 1.9, LONG + 0.2),
			CFrame = top * CFrame.new(x, -0.45, -LONG / 2),
			Color = rgb(146, 100, 64),
			Material = Enum.Material.Wood,
			Parent = model,
		})
		pillar({
			Name = "RampPost",
			Color = rgb(128, 86, 54),
			Material = Enum.Material.Wood,
			Parent = model,
		}, Vector3.new(x, H.LandHeight + 0.5, P.StemStart - LONG - 0.1), 3.4, 1.3)
		ball({
			Name = "RampKnob",
			Color = rgb(255, 205, 70),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		}, Vector3.new(x, H.LandHeight + 2.4, P.StemStart - LONG - 0.1), 1.2)
		buildLamp(
			model,
			Vector3.new(side * (P.StemWidth / 2 + 2.4), H.LandHeight, P.StemStart - LONG + 1.2)
		)
	end
end

local function buildPier(folder: Instance)
	local P = H.Pier
	local model: Model = World.create("Model", { Name = "Pier", Parent = folder })
	local front = P.StemLength + P.BarWidth
	local long = front - P.StemStart
	local deck = part({
		Name = "Deck",
		Size = Vector3.new(P.StemWidth, 1, long),
		Position = Vector3.new(0, P.DeckHeight - 0.5, P.StemStart + long / 2),
		Color = rgb(170, 120, 80),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	-- Модели из art/harbor/pier.py поверх набросков, если они загружены. Секция 12×10.
	if Skins.has("pier_deck") then
		Skins.hide(deck)
		for i = 0, P.StemWidth / 12 - 1 do
			for k = 0, long / 10 - 1 do
				local at = CFrame.new(
					-P.StemWidth / 2 + 6 + 12 * i,
					P.DeckHeight,
					P.StemStart + 5 + 10 * k
				)
				-- Каждая вторая секция развёрнута, чтобы рисунок досок не повторялся подряд.
				Skins.place("pier_deck", at * CFrame.Angles(0, math.pi * ((i + k) % 2), 0), model)
			end
		end
	end
	local function pile(x: number, z: number, turn: number)
		if not Skins.place("pier_pile", CFrame.new(x, 0, z) * CFrame.Angles(0, turn, 0), model) then
			pillar({
				Name = "Pile",
				Color = rgb(120, 85, 60),
				Material = Enum.Material.Wood,
				Parent = model,
			}, Vector3.new(x, -14, z), 32, 1.2)
		end
	end
	-- Сваи снаружи кромки: по бокам и у воды.
	local out = P.StemWidth / 2 + 0.45
	for _, side in { -1, 1 } do
		for k, z in { 5, 15, front - 0.6 } do
			pile(side * out, z, k * 1.9 + side)
		end
		local x = side * (P.StemWidth / 2 - 0.35)
		local rail = part({
			Name = "Rail",
			Size = Vector3.new(0.4, 2.4, long),
			Position = Vector3.new(x, P.DeckHeight + 1.2, P.StemStart + long / 2),
			Color = rgb(250, 245, 235),
			Parent = model,
		})
		for k = 0, long / 10 - 1 do
			local at = CFrame.new(x, P.DeckHeight, P.StemStart + 5 + 10 * k)
			if Skins.place("pier_rail", at, model) then
				Skins.hide(rail)
			end
		end
		buildLamp(model, Vector3.new(side * (P.StemWidth / 2 - 1.2), P.DeckHeight, front - 1.4))
		buildLamp(model, Vector3.new(side * (P.StemWidth / 2 - 1.2), P.DeckHeight, 4))
	end
	for k, x in { -12, -4, 4, 12 } do
		pile(x, front + 0.45, k * 2.3)
	end
	buildRamp(model)
	buildCastLine(model)
end

-- Аквариумы ------------------------------------------------------------------------

-- Дно аквариума: модель, место (x, z), поворот и масштаб. Середина свободна для игрока и рыб.
local AQUARIUM_DECOR: { { any } } = {
	{ "rock", -20, 10.5, 0.4, 1.1 },
	{ "rock", 21, 9, 2.2, 0.9 },
	{ "rock", 22, -9.5, 4, 0.6 },
	{ "rock", 2, 12, 5.2, 0.7 },
	{ "coral_branch", -15, 11.5, 0, 1.2 },
	{ "coral_branch", 23, 2, 2, 0.9 },
	{ "coral_branch", 9, 12, 3.4, 1 },
	{ "coral_branch", -23, -2, 4.4, 0.8 },
	{ "coral_brain", 15, 11, 1, 1.1 },
	{ "coral_brain", -22.5, -9, 3, 0.8 },
	{ "coral_brain", -6, 12.4, 2, 0.8 },
	{ "coral_tube", -10, 12, 0.5, 1.1 },
	{ "coral_tube", -23, 4, 2.6, 1 },
	{ "coral_tube", 22.5, -4, 1.4, 0.8 },
	{ "kelp", -23.5, 12.5, 0, 1.5 },
	{ "kelp", 23.5, 12.5, 1.2, 1.6 },
	{ "kelp", -2, 13, 2.4, 1.3 },
	{ "kelp", 19, 13, 3.6, 1.2 },
	{ "kelp", -18.5, 13, 4.1, 1.4 },
}

-- Одевает набросок аквариума в модели из art/harbor/aquarium.py, если они загружены.
local function dressAquarium(model: Model, at: (number, number, number) -> CFrame)
	local A = H.Aquarium
	local S = A.Size
	local function hideAll(name: string)
		for _, child in model:GetChildren() do
			if child.Name == name and child:IsA("BasePart") then
				Skins.hide(child)
			end
		end
	end
	if Skins.place("aquarium_base", at(0, 0, 0), model) then
		hideAll("Base")
	end
	if Skins.has("aquarium_column") then
		hideAll("Corner")
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				Skins.place("aquarium_column", at(sx * S.X / 2, 1, sz * S.Z / 2), model)
			end
		end
	end
	if Skins.has("aquarium_rim") and Skins.has("aquarium_rim_long") then
		hideAll("Rim")
		local quarter = CFrame.Angles(0, math.pi / 2, 0)
		for _, y in { 2, 1.5 + S.Y } do
			for _, side in { -1, 1 } do
				Skins.place("aquarium_rim", at(side * S.X / 2, y, 0) * quarter, model)
				-- Внизу спереди балки нет: там вход.
				if side == 1 or y > 2 then
					Skins.place("aquarium_rim_long", at(0, y, side * S.Z / 2), model)
				end
			end
		end
	end
	Skins.place("aquarium_door", at(0, 1.5, -S.Z / 2), model)
	for _, item in AQUARIUM_DECOR do
		local frame = at(item[2], 1.85, item[3]) * CFrame.Angles(0, item[4], 0)
		local decor = Skins.place(item[1], frame, model, item[5])
		if decor and item[1] == "kelp" then
			CollectionService:AddTag(decor, "SeaSway")
		end
	end
end

-- Красит детали модели без текстур: имя детали → цвет и материал.
function World.paint(model: Instance, looks: { [string]: { any } })
	for _, inst in model:GetDescendants() do
		local look = looks[inst.Name]
		if look and inst:IsA("BasePart") then
			inst.Color, inst.Material = look[1], look[2]
		end
	end
end

local function buildAquarium(folder: Instance, index: number, center: Vector3): Types.AquariumInfo
	local A = H.Aquarium
	local S = A.Size
	local model: Model = World.create("Model", { Name = "Aquarium" .. index, Parent = folder })
	-- Вход смотрит на пирс: локальная ось -Z направлена к центру гавани.
	local cf = CFrame.lookAt(center, Vector3.new(0, center.Y, 0))
	local function at(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	local glassColor = rgb(185, 230, 255)
	local frameColor = rgb(45, 55, 80)
	local t = 0.6

	part({
		Name = "Base",
		Size = Vector3.new(S.X + 4, 1.5, S.Z + 4),
		CFrame = at(0, 0.75, 0),
		Color = rgb(225, 225, 230),
		Material = Enum.Material.Concrete,
		Parent = model,
	})
	part({
		Name = "Sand",
		Size = Vector3.new(S.X, 0.4, S.Z),
		CFrame = at(0, 1.7, 0),
		Color = rgb(240, 220, 170),
		Material = Enum.Material.Sand,
		Parent = model,
	})

	local function glass(name: string, size: Vector3, frame: CFrame)
		part({
			Name = name,
			Size = size,
			CFrame = frame,
			Color = glassColor,
			Material = Enum.Material.Glass,
			Transparency = 0.6,
			CastShadow = false,
			Parent = model,
		})
	end
	local wallY = 1.5 + S.Y / 2
	glass("GlassBack", Vector3.new(S.X, S.Y, t), at(0, wallY, S.Z / 2))
	glass("GlassLeft", Vector3.new(t, S.Y, S.Z), at(-S.X / 2, wallY, 0))
	glass("GlassRight", Vector3.new(t, S.Y, S.Z), at(S.X / 2, wallY, 0))
	local side = (S.X - A.DoorWidth) / 2
	glass(
		"GlassFrontL",
		Vector3.new(side, S.Y, t),
		at(-(A.DoorWidth / 2 + side / 2), wallY, -S.Z / 2)
	)
	glass("GlassFrontR", Vector3.new(side, S.Y, t), at(A.DoorWidth / 2 + side / 2, wallY, -S.Z / 2))
	local lintelH = S.Y - A.DoorHeight
	glass(
		"GlassLintel",
		Vector3.new(A.DoorWidth, lintelH, t),
		at(0, 1.5 + A.DoorHeight + lintelH / 2, -S.Z / 2)
	)

	-- Рама: стойки по углам и обод сверху.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part({
				Name = "Corner",
				Size = Vector3.new(1.4, S.Y + 1, 1.4),
				CFrame = at(sx * S.X / 2, wallY, sz * S.Z / 2),
				Color = frameColor,
				Material = Enum.Material.Metal,
				Parent = model,
			})
		end
	end
	for _, sz in { -1, 1 } do
		part({
			Name = "Rim",
			Size = Vector3.new(S.X + 1.4, 1, 1.4),
			CFrame = at(0, 1.5 + S.Y, sz * S.Z / 2),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end
	for _, sx in { -1, 1 } do
		part({
			Name = "Rim",
			Size = Vector3.new(1.4, 1, S.Z),
			CFrame = at(sx * S.X / 2, 1.5 + S.Y, 0),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end
	-- Светящаяся рамка входа.
	for _, sx in { -1, 1 } do
		part({
			Name = "DoorTrim",
			Size = Vector3.new(0.5, A.DoorHeight, 0.8),
			CFrame = at(sx * A.DoorWidth / 2, 1.5 + A.DoorHeight / 2, -S.Z / 2),
			Color = rgb(90, 220, 255),
			Material = Enum.Material.Neon,
			Parent = model,
		})
	end
	part({
		Name = "DoorTrim",
		Size = Vector3.new(A.DoorWidth + 0.5, 0.5, 0.8),
		CFrame = at(0, 1.5 + A.DoorHeight, -S.Z / 2),
		Color = rgb(90, 220, 255),
		Material = Enum.Material.Neon,
		Parent = model,
	})

	-- Силовое поле во входе: проходимое, вспышки при проходе рисует клиент (Controllers/DoorField).
	local field = part({
		Name = "DoorField",
		Size = Vector3.new(A.DoorWidth - 0.5, A.DoorHeight - 0.3, 0.2),
		CFrame = at(0, 1.5 + A.DoorHeight / 2, -S.Z / 2),
		Color = rgb(90, 220, 255),
		Material = Enum.Material.ForceField,
		Transparency = 0,
		CastShadow = false,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	field:AddTag("AquariumDoorField")
	-- Рюкзак и аквариум рядом: включает у себя хозяин (Controllers/FishesUi).
	World.create("ProximityPrompt", {
		Name = "FishesPrompt",
		ActionText = "My Fish",
		ObjectText = "Aquarium",
		HoldDuration = 0,
		MaxActivationDistance = 13,
		RequiresLineOfSight = false,
		Enabled = false,
		Parent = field,
	})

	-- Вода внутри: снаружи аквариум выглядит наполненным, изнутри стенки воды не видны.
	part({
		Name = "Water",
		Size = Vector3.new(S.X - 1, S.Y - 3, S.Z - 1),
		CFrame = at(0, 1.9 + (S.Y - 3) / 2, 0),
		Color = rgb(40, 140, 220),
		Transparency = 0.8,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = model,
	})

	dressAquarium(model, at)

	-- Дно: камни, кораллы и водоросли.
	local decor = { rgb(255, 120, 140), rgb(255, 170, 90), rgb(150, 110, 220), rgb(120, 125, 135) }
	for k = 1, if Skins.has("coral_branch") then 0 else 5 do
		local angle = k * 1.3
		ball(
			{
				Name = "Coral",
				Color = decor[k % #decor + 1],
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				Parent = model,
			},
			(at(math.cos(angle) * (S.X / 2 - 4), 2.4, math.sin(angle) * (S.Z / 2 - 4) + 2)).Position,
			2 + (k % 3)
		)
		part({
			Name = "Seaweed",
			Size = Vector3.new(0.4, 6 + k, 0.4),
			CFrame = at(
				math.sin(angle * 2) * (S.X / 2 - 3),
				1.9 + (6 + k) / 2,
				math.cos(angle * 2) * (S.Z / 2 - 3)
			),
			Color = rgb(60, 170, 90),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = model,
		})
	end
	local bubbles = part({
		Name = "Bubbles",
		Size = Vector3.new(S.X - 4, 0.2, S.Z - 4),
		CFrame = at(0, 2, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	World.create("ParticleEmitter", {
		Texture = SPARKLE,
		Color = ColorSequence.new(rgb(220, 245, 255)),
		LightEmission = 0.5,
		Rate = 10,
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(3, 6),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(5, 5),
		Size = NumberSequence.new(0.35),
		Parent = bubbles,
	})
	World.create("PointLight", {
		Color = rgb(120, 200, 255),
		Range = 30,
		Brightness = 0.8,
		Shadows = false,
		Parent = bubbles,
	})

	-- Зона «внутри»: по ней сервер надевает костюм и показывает табло.
	local inside = part({
		Name = "Inside",
		Size = Vector3.new(S.X - 2, S.Y - 3, S.Z - 2),
		CFrame = at(0, 1.9 + (S.Y - 3) / 2, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	inside:SetAttribute("Aquarium", index)
	CollectionService:AddTag(inside, "AquariumInside") -- лучи и блики рисует Controllers/AquariumFx

	-- Прозрачная табличка на стекле над входом: доход в секунду. Чей аквариум, видно и так.
	local plate = part({
		Name = "IncomeSign",
		Size = Vector3.new(15, 3.7, 0.2),
		CFrame = at(0, 1.5 + S.Y - 2.9, -S.Z / 2 - 0.75),
		Color = rgb(18, 34, 78),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.45,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	local sign = surfaceText(plate, Enum.NormalId.Front, "+$0/s")
	World.inked(sign, 5)
	sign.AnchorPoint = Vector2.new(0.5, 0.5)
	sign.Position = UDim2.fromScale(0.56, 0.5)
	sign.Size = UDim2.fromScale(0.72, 0.74)
	sign.TextColor3 = rgb(126, 255, 128)
	local coin = World.create("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.03, 0.5),
		Size = UDim2.fromScale(0.21, 0.84),
		BackgroundTransparency = 1,
		Image = "rbxassetid://119303969434934", -- монета из атласа значков (client/Ui)
		ImageRectSize = Vector2.new(256, 256),
		ScaleType = Enum.ScaleType.Fit,
		Parent = sign.Parent,
	})
	sign:GetPropertyChangedSignal("Text"):Connect(function()
		coin.Visible = sign.Text ~= "FREE"
	end)
	World.create("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = sign.Parent })

	-- Стойка для лайков слева от входа: гость ставит сердце (Systems/Likes, Controllers/LikesFx).
	local likeAt = at(-A.LikeSide, 0, -S.Z / 2 - A.LikeAhead)
	part({
		Name = "LikeSpot",
		Size = Vector3.new(2.4, 4, 2.4),
		CFrame = likeAt * CFrame.new(0, 2, 0),
		Transparency = 1,
		CastShadow = false,
		Parent = model,
	})
	local stand = Skins.place("like_stand", likeAt, model)
	if stand then
		World.paint(stand, {
			Stone = { rgb(214, 206, 192), Enum.Material.Limestone },
			Post = { rgb(168, 112, 66), Enum.Material.Wood },
			Rope = { rgb(226, 200, 150), Enum.Material.Fabric },
			Frame = { rgb(128, 84, 50), Enum.Material.Wood },
			Plate = { rgb(255, 244, 214), Enum.Material.SmoothPlastic },
			Heart = { rgb(150, 156, 168), Enum.Material.SmoothPlastic },
		})
	end

	-- Место тренировки «Вытащи со дна»: сервер (Systems/Training) ставит на землю ведро
	-- и рисует вокруг белый круг. Зашёл в круг — тренировка началась.
	local training = part({
		Name = "TrainingSpot",
		Size = Vector3.new(1, 0.2, 1),
		CFrame = at(A.TrainSide, 0, -S.Z / 2 - A.TrainAhead),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	training:SetAttribute("Aquarium", index)

	model.PrimaryPart = model:FindFirstChild("Base") :: BasePart
	return {
		index = index,
		model = model,
		inside = inside,
		sign = sign,
		training = training,
		spawn = CFrame.lookAt(
			at(0, 4, -S.Z / 2 - A.ReturnAhead).Position,
			center + Vector3.new(0, 4, 0)
		),
	}
end

-- Буйки ------------------------------------------------------------------------------

-- Четыре буйка вокруг места, куда у всех падает крючок.
local function buildBuoys(folder: Instance)
	for i, at in { { -13, -9 }, { 13, -9 }, { -16, 12 }, { 16, 12 } } do
		local x, z = H.Cast.X + at[1], H.Cast.LandZ + at[2]
		local at0 = CFrame.new(x, 0, z) * CFrame.Angles(0, i * 1.3, 0)
		local placed = Skins.place("buoy", at0, folder)
		local skin: Model = placed or World.create("Model", { Name = "Buoy", Parent = folder })
		if not placed then
			pillar({
				Name = "Float",
				Color = rgb(235, 60, 60),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				Parent = skin,
			}, Vector3.new(x, 0.6, z), 2.4, 3)
		end
		ball({
			Name = "BuoyLight",
			Color = rgb(255, 214, 90),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = skin,
		}, Vector3.new(x, 5.2, z), 1.1)
		skin:SetAttribute("Amp", 0.35)
		skin:SetAttribute("Phase", i * 1.7)
		CollectionService:AddTag(skin, "SeaBob")
	end
end

-- Пальмы ---------------------------------------------------------------------------

-- Места (x, z). Крона радиусом около 7 наклонена к середине пляжа на 3 студа: рядом не должно
-- быть аквариумов и мест тренировки.
local PALMS = {
	Vector2.new(-134, -5),
	Vector2.new(-66, -7),
	Vector2.new(-34, -10),
	Vector2.new(44, -7),
	Vector2.new(72, -6),
	Vector2.new(134, -6),
}

local function buildPalm(folder: Instance, base: Vector3, lean: number)
	local turn = CFrame.Angles(0, (if lean > 0 then 0 else math.pi) + (base.X % 7 - 3) * 0.15, 0)
	if Skins.place("palm", CFrame.new(base) * turn, folder) then
		local trunk = pillar(
			{ Name = "PalmTrunk", CanQuery = false, Parent = folder },
			base + Vector3.new(0, 4, 0),
			8,
			1.6
		)
		Skins.hide(trunk)
		return
	end
	local palm: Model = World.create("Model", { Name = "Palm", Parent = folder })
	local top = base
	for k = 0, 3 do
		local center = base + Vector3.new(lean * k * 0.6, 2 + k * 3.6, 0)
		pillar({
			Name = "Trunk",
			Color = rgb(160, 115, 75),
			Material = Enum.Material.Wood,
			Parent = palm,
		}, center, 3.8, 1.5 - k * 0.12)
		top = center + Vector3.new(0, 1.9, 0)
	end
	for k = 0, 5 do
		local angle = k / 6 * math.pi * 2
		part({
			Name = "Leaf",
			Size = Vector3.new(1.6, 0.3, 7),
			CFrame = CFrame.new(top)
				* CFrame.Angles(0, angle, 0)
				* CFrame.Angles(math.rad(-25), 0, 0)
				* CFrame.new(0, 0, -3.2),
			Color = rgb(70, 170, 80),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = palm,
		})
	end
	ball({
		Name = "Coconuts",
		Color = rgb(110, 80, 50),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = palm,
	}, top - Vector3.new(0, 0.6, 0), 1.4)
end

-- Границы площадки --------------------------------------------------------------

local function buildBounds(folder: Instance)
	local A = H.PlayArea
	local width, depth = A.maxX - A.minX, A.maxZ - A.minZ
	local cx, cz = (A.minX + A.maxX) / 2, (A.minZ + A.maxZ) / 2
	local walls = {
		{ Vector3.new(width, 80, 2), Vector3.new(cx, 40, A.minZ) },
		{ Vector3.new(width, 80, 2), Vector3.new(cx, 40, A.maxZ) },
		{ Vector3.new(2, 80, depth), Vector3.new(A.minX, 40, cz) },
		{ Vector3.new(2, 80, depth), Vector3.new(A.maxX, 40, cz) },
	}
	for _, wall in walls do
		part({
			Name = "Bound",
			Size = wall[1],
			Position = wall[2],
			Transparency = 1,
			CastShadow = false,
			Parent = folder,
		})
	end
end

-- Сборка ------------------------------------------------------------------------------

function World.build(): { Types.AquariumInfo }
	local folder: Folder = World.create("Folder", { Name = "Harbor", Parent = workspace })
	setupLighting()
	Bay.build(folder)
	buildWaterBehindGlass()
	buildPier(folder)
	Waterfront.build(folder, H.LandHeight, H.Pier.StemStart, H.Pier.StemWidth)
	KrakenGate.build(folder)

	local aquariums: { Types.AquariumInfo } = {}
	local tanks: Folder = World.create("Folder", { Name = "Aquariums", Parent = folder })
	for i, deg in H.Aquarium.AnglesDeg do
		local angle = math.rad(deg)
		local center = Vector3.new(
			math.cos(angle) * H.Aquarium.ArcRadius,
			H.LandHeight,
			-math.sin(angle) * H.Aquarium.ArcRadius
		)
		aquariums[i] = buildAquarium(tanks, i, center)
	end

	local scenery: Folder = World.create("Folder", { Name = "Scenery", Parent = folder })
	buildBuoys(scenery)
	for _, at in PALMS do
		local x, z = at.X, at.Y
		buildPalm(
			scenery,
			Vector3.new(x, Bay.shore(x, z), z), -- на склоне пляжа, а не над ним
			if x < 0 then 0.5 else -0.5
		)
	end
	SeaProps.build(folder, Bay.shore, Bay.point)
	Reef.build(folder, Bay.shore)
	buildBounds(folder)

	-- Площадка появления: низкая, чтобы с неё сходить без прыжка.
	local spawnFrame =
		CFrame.lookAt(Vector3.new(0, H.LandHeight, -24), Vector3.new(0, H.LandHeight, 0))
	local pad = World.create("SpawnLocation", {
		Name = "Spawn",
		Anchored = true,
		Size = Vector3.new(10, 0.4, 10),
		CFrame = spawnFrame * CFrame.new(0, 0.2, 0),
		Color = rgb(255, 225, 110),
		Material = Enum.Material.SmoothPlastic,
		Neutral = true,
		Duration = 0,
		Parent = folder,
	})
	if Skins.place("spawn_plaza", spawnFrame, folder) then
		Skins.hide(pad)
	end

	return aquariums
end

return World
