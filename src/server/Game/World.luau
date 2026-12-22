--!strict
-- Строит гавань Cast For Sea Monsters: пирс с белой линией заброса и двумя закрученными
-- входами, 8 аквариумов полукругом входом к пирсу, стекло Кракена, пальмы, фонари, свет и границы.
-- Рельеф (пляж, залив, скалы, горы) — Game/Bay. Раскладка — Config.Harbor (раздел 3.8 GDD).
-- Берег вдоль z = 0, океан в сторону +z, уровень воды y = 0.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local SeaColors = require(ReplicatedStorage.Shared.SeaColors)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)

local Bay = require(script.Parent.Bay)
local KrakenGate = require(script.Parent.KrakenGate)
local SeaProps = require(script.Parent.SeaProps)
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
	label.Font = Enum.Font.FredokaOne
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
		Font = Enum.Font.FredokaOne,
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
	terrain.WaterColor = SeaColors.water(Config.Zones[1].water)
	terrain.WaterTransparency = 0.3
	terrain.WaterReflectance = 0.9
	terrain.WaterWaveSize = 0.28
	terrain.WaterWaveSpeed = 14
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
		Size = Vector3.new(400, 0.2, 440),
		Position = Vector3.new(0, H.WaterLevel - 2.8, 240),
		Color = SeaColors.water(Config.Zones[1].water),
		Material = Enum.Material.SmoothPlastic,
		Parent = workspace,
	})
end

-- Пирс --------------------------------------------------------------------------------

local ARC = math.pi / 2
-- Боковой вход: четверть круга от пляжа к концу перекладины. t = 0 у берега, 1 у перекладины.
local SIDE_RADIUS = H.Pier.StemLength + H.Pier.BarWidth / 2 - H.Pier.StemStart
-- Где на пляже начинаются боковые входы (x = ±SIDE_X).
local SIDE_X = H.Pier.BarLength / 2 + SIDE_RADIUS

-- Точка на дуге: side −1 / 1, radius от центра дуги; −Z кадра смотрит по ходу к перекладине.
local function onArc(side: number, t: number, radius: number, y: number): CFrame
	local a = t * ARC
	local center = Vector3.new(side * H.Pier.BarLength / 2, y, H.Pier.StemStart)
	local at = center + Vector3.new(side * math.cos(a) * radius, 0, math.sin(a) * radius)
	local ahead = Vector3.new(-side * math.sin(a), 0, math.cos(a))
	return CFrame.lookAt(at, at + ahead)
end

-- Закрученный вход: доски веером, перила хордами, сваи снаружи.
local function buildSpiral(model: Model, side: number)
	local P = H.Pier
	local outer = SIDE_RADIUS + P.SideWidth / 2
	local count = 38
	local wide = outer * ARC / count + 0.04
	for i = 1, count do
		-- Соседние доски чуть разной высоты: у внутреннего края они заходят друг на друга.
		local frame = onArc(side, (i - 0.5) / count, SIDE_RADIUS, P.DeckHeight - 0.3)
		part({
			Name = "Plank",
			Size = Vector3.new(P.SideWidth + (i * 7 % 3) * 0.12, 0.6, wide),
			CFrame = frame * CFrame.new(0, if i % 2 == 0 then 0 else -0.035, 0),
			Color = rgb(150, 112, 78):Lerp(rgb(118, 86, 60), (i * 5 % 4) / 4),
			Material = Enum.Material.WoodPlanks,
			Parent = model,
		})
	end
	-- Балки под настилом по краям дуги, чтобы пирс не выглядел листом.
	for _, r in { SIDE_RADIUS - P.SideWidth / 2 + 0.6, outer - 0.6 } do
		for k = 1, 9 do
			part({
				Name = "Joist",
				Size = Vector3.new(0.7, 0.8, r * ARC / 9 + 0.3),
				CFrame = onArc(side, (k - 0.5) / 9, r, P.DeckHeight - 1),
				Color = rgb(96, 70, 50),
				Material = Enum.Material.Wood,
				Parent = model,
			})
		end
	end
	for _, rail in { { outer - 0.35, 5 }, { SIDE_RADIUS - P.SideWidth / 2 + 0.35, 3 } } do
		local radius, pieces = rail[1], rail[2]
		for k = 1, pieces do
			local frame = onArc(side, (k - 0.5) / pieces, radius, P.DeckHeight)
			local chord = 2 * radius * math.sin(ARC / pieces / 2)
			local bar = part({
				Name = "Rail",
				Size = Vector3.new(0.4, 0.4, chord),
				CFrame = frame * CFrame.new(0, 2.2, 0),
				Color = rgb(250, 245, 235),
				Parent = model,
			})
			if Skins.place("pier_rail", frame, model, math.min(1, chord / 10)) then
				Skins.hide(bar)
			end
		end
	end
	for k = 1, 4 do
		for _, r in { SIDE_RADIUS - P.SideWidth / 2 - 0.45, outer + 0.45 } do
			local at = onArc(side, k / 4.6, r, 0)
			if not Skins.place("pier_pile", at, model) then
				pillar({
					Name = "Pile",
					Color = rgb(120, 85, 60),
					Material = Enum.Material.Wood,
					Parent = model,
				}, at.Position + Vector3.new(0, -12, 0), 30, 1.2)
			end
		end
	end
end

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
	-- Стрелки над линией: видно, куда идти, даже если не умеешь читать.
	for _, x in { -44, 0, 44 } do
		local anchor = part({
			Name = "CastArrow",
			Size = Vector3.one,
			Position = Vector3.new(x, P.DeckHeight + 5.4, lineZ),
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			Parent = model,
		})
		local label = World.label(anchor, "🎣 CAST\n▼", 0)
		local gui = label.Parent :: BillboardGui
		gui.Size = UDim2.fromScale(7, 3.4)
		gui.MaxDistance = 130
	end
	-- Место катсцены: круг в середине, откуда у всех летит крючок.
	pillar({
		Name = "CastPlate",
		Color = rgb(255, 205, 80),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	}, Vector3.new(H.Cast.X, P.DeckHeight + 0.03, lineZ + 2.3), 0.08, 2.4)
end

local function buildPier(folder: Instance)
	local P = H.Pier
	local model: Model = World.create("Model", { Name = "Pier", Parent = folder })
	local wood = rgb(170, 120, 80)
	local deckY = P.DeckHeight - 0.5
	local barZ = P.StemLength + P.BarWidth / 2
	local quarter = CFrame.Angles(0, math.pi / 2, 0)
	local stem = part({
		Name = "Stem",
		Size = Vector3.new(P.StemWidth, 1, P.StemLength - P.StemStart),
		Position = Vector3.new(0, deckY, (P.StemStart + P.StemLength) / 2),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	local bar = part({
		Name = "Bar",
		Size = Vector3.new(P.BarLength, 1, P.BarWidth),
		Position = Vector3.new(0, deckY, barZ),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	-- Модели из art/harbor/pier.py поверх набросков, если они загружены.
	if Skins.has("pier_deck") then
		Skins.hide(stem)
		Skins.hide(bar)
		-- Каждая вторая секция развёрнута, чтобы рисунок досок не повторялся подряд.
		for k = 0, (P.StemLength - P.StemStart) / 10 - 1 do
			local at = CFrame.new(0, P.DeckHeight, P.StemStart + 5 + 10 * k)
			Skins.place("pier_deck", at * CFrame.Angles(0, math.pi * (k % 2), 0), model)
		end
		for k = 0, P.BarLength / 10 - 1 do
			local at = CFrame.new(-P.BarLength / 2 + 5 + 10 * k, P.DeckHeight, barZ) * quarter
			Skins.place("pier_deck", at * CFrame.Angles(0, math.pi * (k % 2), 0), model)
		end
	end
	-- Сваи снаружи кромки, верхушки видны над настилом.
	local edge = P.BarWidth / 2 + 0.45
	for i = 0, math.floor((P.BarLength - 6) / 15) do
		local x = -P.BarLength / 2 + 5 + 15 * i
		for _, dz in { -edge, edge } do
			-- Со стороны берега сваи не ставим там, где подходит ножка.
			if dz > 0 or math.abs(x) > P.StemWidth / 2 + 1 then
				local at = CFrame.new(x, 0, barZ + dz) * CFrame.Angles(0, i * 1.9 + dz, 0)
				if not Skins.place("pier_pile", at, model) then
					pillar({
						Name = "Pile",
						Color = rgb(120, 85, 60),
						Material = Enum.Material.Wood,
						Parent = model,
					}, Vector3.new(x, -14, barZ + dz), 32, 1.2)
				end
			end
		end
	end
	for _, side in { -1, 1 } do
		local x = side * (P.StemWidth / 2 - 0.35)
		local rail = part({
			Name = "Rail",
			Size = Vector3.new(0.4, 0.4, P.StemLength - P.StemStart - 2),
			Position = Vector3.new(x, P.DeckHeight + 2.2, (P.StemStart + P.StemLength) / 2 - 1),
			Color = rgb(250, 245, 235),
			Parent = model,
		})
		for k = 0, (P.StemLength - P.StemStart) / 10 - 1 do
			local at = CFrame.new(x, P.DeckHeight, P.StemStart + 5 + 10 * k)
			if Skins.place("pier_rail", at, model) then
				Skins.hide(rail)
			end
		end
		buildSpiral(model, side)
	end
	for _, x in { -52, -18, 18, 52 } do
		buildLamp(model, Vector3.new(x, P.DeckHeight, barZ - P.BarWidth / 2 + 0.8))
	end
	-- Кнехты с канатом у воды, по бокам от середины.
	for _, x in { -58, -30, 30, 58 } do
		local at = CFrame.new(x, P.DeckHeight, barZ + P.BarWidth / 2 - 1.2)
		Skins.place("bollard", at * quarter, model)
	end
	buildCastLine(model)
end

-- Аквариумы ------------------------------------------------------------------------

-- Дно аквариума: модель, место (x, z), поворот и масштаб. Середина свободна для игрока и рыб.
local AQUARIUM_DECOR: { { any } } = {
	{ "rock", -10, 10.5, 0.4, 1 },
	{ "rock", 11, 8, 2.2, 0.8 },
	{ "rock", 10.5, -10, 4, 0.6 },
	{ "coral_branch", -6, 11.5, 0, 1.1 },
	{ "coral_branch", 12, 2.5, 2, 0.8 },
	{ "coral_brain", 6, 11, 1, 1 },
	{ "coral_brain", -12, -8, 3, 0.8 },
	{ "coral_tube", 1, 12, 0.5, 1.1 },
	{ "coral_tube", -12, 3, 2.6, 0.9 },
	{ "kelp", -12.5, 12.5, 0, 1.5 },
	{ "kelp", 12.5, 12.5, 1.2, 1.7 },
	{ "kelp", -12.5, -3, 2.4, 1.1 },
	{ "kelp", 12.5, -5, 3.6, 1.2 },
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
	if Skins.has("aquarium_rim") then
		hideAll("Rim")
		local quarter = CFrame.Angles(0, math.pi / 2, 0)
		for _, y in { 2, 1.5 + S.Y } do
			for _, side in { -1, 1 } do
				Skins.place("aquarium_rim", at(side * S.X / 2, y, 0) * quarter, model)
				-- Внизу спереди балки нет: там вход.
				if side == 1 or y > 2 then
					Skins.place("aquarium_rim", at(0, y, side * S.Z / 2), model)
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

	-- Табло у входа и подпись над дверью.
	local board = part({
		Name = "Board",
		Size = Vector3.new(7, 5, 0.6),
		CFrame = at(-(A.DoorWidth / 2 + 10), 5.5, -S.Z / 2 - 2.5) * CFrame.Angles(0, math.pi, 0),
		Color = rgb(30, 40, 70),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	surfaceText(board, Enum.NormalId.Back, "AQUARIUM\n$0/s")
	part({
		Name = "BoardLeg",
		Size = Vector3.new(0.6, 3, 0.6),
		CFrame = at(-(A.DoorWidth / 2 + 10), 1.5 + 1.5, -S.Z / 2 - 2.5),
		Color = frameColor,
		Material = Enum.Material.Metal,
		Parent = model,
	})
	-- Табличка с именем над аквариумом: прибита к верху передней стенки, не прячется за стеклом.
	local nameBoard = part({
		Name = "NameBoard",
		Size = Vector3.new(S.X * 0.9, 7, 0.6),
		CFrame = at(0, 1.5 + S.Y + 3.8, -S.Z / 2 - 0.2),
		Color = rgb(30, 50, 95),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	part({
		Name = "NameBoardFrame",
		Size = Vector3.new(S.X * 0.9 + 1, 8, 0.4),
		CFrame = at(0, 1.5 + S.Y + 3.8, -S.Z / 2 + 0.15),
		Color = rgb(90, 220, 255),
		Material = Enum.Material.Neon,
		Parent = model,
	})
	local sign = surfaceText(nameBoard, Enum.NormalId.Front, "Free Aquarium")

	-- Экран справа от входа (если смотреть на дверь): меню рыб аквариума (Controllers/AquariumUi).
	local tabletAt = at(-(A.DoorWidth / 2 + 3.2), 5.2, -S.Z / 2 - 1.2)
		* CFrame.Angles(math.rad(10), 0, 0)
	local tablet = part({
		Name = "Tablet",
		Size = Vector3.new(4.2, 3, 0.35),
		CFrame = tabletAt,
		Color = rgb(35, 38, 45),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	tablet:SetAttribute("Aquarium", index)
	local screen = part({
		Name = "TabletScreen",
		Size = Vector3.new(3.8, 2.6, 0.05),
		CFrame = tabletAt * CFrame.new(0, 0, -0.18),
		Color = rgb(70, 170, 240),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	surfaceText(screen, Enum.NormalId.Front, "🐟 MY FISH")
	part({
		Name = "TabletStand",
		Size = Vector3.new(0.35, 3.6, 0.35),
		CFrame = at(-(A.DoorWidth / 2 + 3.2), 1.5 + 1.8, -S.Z / 2 - 1.0),
		Color = rgb(90, 95, 105),
		Material = Enum.Material.Metal,
		Parent = model,
	})
	World.create(
		"ClickDetector",
		{ Name = "TabletClick", MaxActivationDistance = 24, Parent = tablet }
	)
	World.create("ProximityPrompt", {
		Name = "TabletPrompt",
		ActionText = "My Fish",
		ObjectText = "Aquarium",
		HoldDuration = 0,
		MaxActivationDistance = 10,
		RequiresLineOfSight = false,
		Parent = tablet,
	})

	-- Стойка с удочками слева от входа (если смотреть на дверь): сменить удочку (Controllers/RodRackUi).
	local rackAt = at(A.DoorWidth / 2 + 3.6, 1.5, -S.Z / 2 - 1.6)
	local rackWood = rgb(130, 85, 50)
	local rackBase = part({
		Name = "RodRack",
		Size = Vector3.new(4.4, 0.5, 1.4),
		CFrame = rackAt * CFrame.new(0, 0.25, 0),
		Color = rackWood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	rackBase:SetAttribute("Aquarium", index)
	for _, x in { -2, 2 } do
		part({
			Name = "RackPost",
			Size = Vector3.new(0.4, 4.6, 0.4),
			CFrame = rackAt * CFrame.new(x, 2.8, 0.4),
			Color = rackWood,
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end
	part({
		Name = "RackBar",
		Size = Vector3.new(4.4, 0.35, 0.5),
		CFrame = rackAt * CFrame.new(0, 4.6, 0.4),
		Color = rackWood,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	-- На стойке пять настоящих удочек, рукоятью вниз.
	for i, tier in { 1, 3, 5, 7, 9 } do
		local rod = RodModel.build(tier)
		rod.Name = "RackRod"
		for _, piece in rod:GetDescendants() do
			if piece:IsA("BasePart") then
				piece.Anchored = true
			elseif piece:IsA("Light") then
				piece:Destroy()
			end
		end
		rod:PivotTo(
			rackAt
				* CFrame.new(-1.6 + (i - 1) * 0.8, 1.55, -0.1)
				* CFrame.Angles(math.rad(84), 0, 0)
		)
		rod.Parent = model
	end
	local rackSign = part({
		Name = "RackSign",
		Size = Vector3.new(3.6, 0.9, 0.15),
		CFrame = rackAt * CFrame.new(0, 5.4, 0.3),
		Color = rgb(245, 242, 235),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})
	surfaceText(rackSign, Enum.NormalId.Front, "🎣 RODS").TextColor3 = rgb(200, 60, 55)
	World.create(
		"ClickDetector",
		{ Name = "RackClick", MaxActivationDistance = 24, Parent = rackBase }
	)
	World.create("ProximityPrompt", {
		Name = "RodRackPrompt",
		ActionText = "Change Rod",
		ObjectText = "Rods",
		HoldDuration = 0,
		MaxActivationDistance = 10,
		RequiresLineOfSight = false,
		Parent = rackBase,
	})

	-- Место для тренировки «Вытащи со дна»: мостки с лебёдкой у небольшого пруда.
	local trainCenter = at(S.X / 2 - 3, 0, -S.Z / 2 - 11).Position
	local training = part({
		Name = "TrainingSpot",
		Size = Vector3.new(8, 0.6, 6),
		CFrame = CFrame.new(trainCenter + Vector3.new(0, 1.8, 0)) * cf.Rotation,
		Color = rgb(170, 120, 80),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	training:SetAttribute("Aquarium", index)
	-- Само место (ведро, пруд, разлом) строит Systems/Training по уровню владельца.
	local winch = pillar(
		{ Name = "Winch", Color = rgb(70, 70, 90), Material = Enum.Material.Metal, Parent = model },
		trainCenter + Vector3.new(0, 3, 0),
		2.4,
		1.6
	)
	if Skins.place("bollard", CFrame.new(trainCenter + Vector3.new(0, 2.1, 0)), model) then
		Skins.hide(winch)
	end

	model.PrimaryPart = model:FindFirstChild("Base") :: BasePart
	return {
		index = index,
		model = model,
		inside = inside,
		board = board,
		sign = sign,
		training = training,
		spawn = CFrame.lookAt(at(0, 4, -S.Z / 2 - 7).Position, center + Vector3.new(0, 4, 0)),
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
-- быть аквариумов, мест тренировки и боковых входов на пирс (x = ±91).
local PALMS = {
	Vector2.new(-176, -12),
	Vector2.new(-150, -6),
	Vector2.new(-112, -5),
	Vector2.new(-50, -6),
	Vector2.new(50, -12),
	Vector2.new(112, -6),
	Vector2.new(136, -4),
	Vector2.new(176, -6),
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
	Waterfront.build(folder, H.LandHeight, H.Pier.StemStart, H.Pier.StemWidth, SIDE_X)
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
	-- Занятые места пляжа (x, радиус, z): пальмы, аквариумы и их тренировка.
	local reserved: { Vector3 } = {}
	for _, at in PALMS do
		local x, z = at.X, at.Y
		buildPalm(
			scenery,
			Vector3.new(x, Bay.shore(x, z), z), -- на склоне пляжа, а не над ним
			if x < 0 then 0.5 else -0.5
		)
		table.insert(reserved, Vector3.new(x, 1.5, z))
	end
	for _, info in aquariums do
		local tank, training = info.inside.Position, info.training.Position
		table.insert(reserved, Vector3.new(tank.X, 25, tank.Z))
		table.insert(reserved, Vector3.new(training.X, 9, training.Z))
	end
	SeaProps.build(folder, Bay.shore, Bay.point, SIDE_X, reserved)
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
