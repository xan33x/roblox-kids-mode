--!strict
-- Строит гавань Cast For Sea Monsters: океан и берег из Terrain, пирс буквой Т с местами
-- для заброса, 8 аквариумов полукругом входом к пирсу, буйки с дальностями зон,
-- пальмы, фонари, свет и границы площадки. Раскладка — Config.Harbor (раздел 3.8 GDD).
-- Берег вдоль z = 0, океан в сторону +z, уровень воды y = 0.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local SeaColors = require(ReplicatedStorage.Shared.SeaColors)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)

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

function World.label(adornee: BasePart, text: string, offsetY: number, color: Color3?): TextLabel
	local gui = World.create("BillboardGui", {
		Size = UDim2.fromOffset(260, 70),
		StudsOffset = Vector3.new(0, offsetY, 0),
		MaxDistance = 220,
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
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		Parent = gui,
	})
end

-- Свет и небо ----------------------------------------------------------------------

local SAND_COLOR = rgb(196, 174, 132)
local DEEP_COLOR = rgb(44, 72, 80) -- глубокое дно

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
	terrain:SetMaterialColor(Enum.Material.Sand, SAND_COLOR)
	terrain:SetMaterialColor(Enum.Material.Ground, DEEP_COLOR)
	terrain:SetMaterialColor(Enum.Material.Grass, rgb(104, 142, 68))
	if not terrain:FindFirstChildOfClass("Clouds") then
		World.create("Clouds", { Cover = 0.45, Density = 0.6, Parent = terrain })
	end
end

-- Океан и берег ----------------------------------------------------------------------

-- Terrain рисует поверхность залитого блока на 2 студа выше его верхней грани (замерено в Studio).
-- Без поправки берег вставал на 3,5 вместо 1,5 и хоронил основания аквариумов, арок и спавна.
local TERRAIN_LIFT = 2

-- Профиль берега от суши в море: { z, высота }. Сначала отмель, видная сквозь воду, потом свал.
local SHORE = {
	{ -12, H.LandHeight },
	{ H.ShoreZ, H.WaterLevel },
	{ 34, -5 },
	{ 74, -16 },
	{ 128, -30 },
}

-- Высота берега в точке: профиль плюс неровности, которые растут с глубиной.
local function shoreHeight(x: number, z: number): number
	local height = SHORE[#SHORE][2]
	if z <= SHORE[1][1] then
		return SHORE[1][2]
	end
	for i = 1, #SHORE - 1 do
		local from, to = SHORE[i], SHORE[i + 1]
		if z <= to[1] then
			height = from[2] + (to[2] - from[2]) * (z - from[1]) / (to[1] - from[1])
			break
		end
	end
	local rough = math.clamp((H.WaterLevel - height) / 6, 0, 1) * 2.2
	return height + math.noise(x / 31, z / 23, 4.7) * rough
end

-- Склон пишем вокселями, а не плитами FillBlock: на стыках плит под водой оставались щели до −8.
local function buildShore(terrain: Terrain)
	-- Свои слоты материалов красят только берег; номера 23–63 свободны (2–22 — стандартные).
	local DRY, WET, SHELF, DEEP = 23, 24, 25, 26
	terrain:SetMaterialSlot(DRY, Enum.Material.Sand, "", SAND_COLOR)
	terrain:SetMaterialSlot(WET, Enum.Material.Sand, "", rgb(150, 126, 90))
	terrain:SetMaterialSlot(SHELF, Enum.Material.Sand, "", rgb(122, 134, 118))
	terrain:SetMaterialSlot(DEEP, Enum.Material.Ground, "", DEEP_COLOR)

	local cell = 4
	local low, high = Vector3.new(-1504, -36, -12), Vector3.new(1504, 8, 132)
	local size = (high - low) / cell
	local materials, solids, liquids = {}, {}, {}
	for xi = 1, size.X do
		local x = low.X + (xi - 0.5) * cell
		local materialX, solidX, liquidX = {}, {}, {}
		for yi = 1, size.Y do
			materialX[yi] = table.create(size.Z, 0)
			solidX[yi] = table.create(size.Z, 0)
			liquidX[yi] = table.create(size.Z, 0)
		end
		for zi = 1, size.Z do
			local z = low.Z + (zi - 0.5) * cell
			local height = shoreHeight(x, z)
			local patch = math.noise(x / 47, z / 29, 1.3) * 5
			local slot = DRY
			if height + patch < -17 then
				slot = DEEP
			elseif height + patch < -8 then
				slot = SHELF
			elseif height < 0.9 and height > -1.2 then
				slot = WET
			end
			for yi = 1, size.Y do
				local bottom = low.Y + (yi - 1) * cell
				local solid = math.clamp((height - TERRAIN_LIFT - bottom) / cell, 0, 1)
				if solid > 0 then
					materialX[yi][zi] = slot
					solidX[yi][zi] = solid
				end
				if solid < 1 and bottom < H.WaterLevel and height < H.LandHeight - 0.2 then
					liquidX[yi][zi] = 1
				end
			end
		end
		materials[xi], solids[xi], liquids[xi] = materialX, solidX, liquidX
	end
	terrain:WriteVoxelChannels(Region3.new(low, high), cell, {
		SolidMaterialIndex = materials,
		SolidOccupancy = solids,
		LiquidOccupancy = liquids,
	})
end

local function buildTerrain()
	local terrain = workspace.Terrain
	local seabed = -30
	-- Вода: широкая полоса перед берегом. Дальше её прячет дымка.
	-- 3000 студов: с высоты край воды уходит в дымку, а не обрывается в небо.
	terrain:FillBlock(
		CFrame.new(0, (seabed + H.WaterLevel) / 2, 1500),
		Vector3.new(3000, H.WaterLevel - seabed, 3000),
		Enum.Material.Water
	)
	-- Сквозь Material.Glass (стёкла аквариумов) Roblox не рисует воду Terrain и прозрачные детали:
	-- вместо океана был виден песок. Непрозрачная плоскость цвета воды под поверхностью видна
	-- сквозь стекло, а снаружи её закрывает вода. Глубже 2,5 студа — иначе торчит во впадинах
	-- волн и сквозь упрощённую дальнюю воду.
	-- Клиент (Controllers/SeaView) прячет её, когда камера над морем или под водой.
	World.create("Part", {
		Name = "WaterBehindGlass",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Size = Vector3.new(1400, 0.2, 1000),
		Position = Vector3.new(0, H.WaterLevel - 2.8, 520),
		Color = SeaColors.water(Config.Zones[1].water),
		Material = Enum.Material.SmoothPlastic,
		Parent = workspace,
	})
	-- Дно океана.
	terrain:FillBlock(
		CFrame.new(0, seabed - 4 - TERRAIN_LIFT, 1500),
		Vector3.new(3000, 8, 3000),
		Enum.Material.Ground
	)
	-- Суша: песок, сверху трава дальше от воды.
	local landTop = H.LandHeight - TERRAIN_LIFT
	local landEnd = SHORE[1][1]
	terrain:FillBlock(
		CFrame.new(0, (seabed + landTop) / 2, landEnd - 400),
		Vector3.new(3000, landTop - seabed, 800),
		Enum.Material.Sand
	)
	terrain:FillBlock(
		CFrame.new(0, landTop - 4, -420),
		Vector3.new(3000, 8, 760),
		Enum.Material.Grass
	)
	buildShore(terrain)
	-- Холмы за площадкой: вместо плоской травы до горизонта.
	local hills = {
		{ -430, -330, 150, 34 },
		{ -250, -400, 170, 46 },
		{ -60, -430, 160, 38 },
		{ 130, -410, 170, 50 },
		{ 320, -360, 150, 36 },
		{ 460, -220, 130, 26 },
		{ -480, -170, 130, 24 },
	}
	for _, hill in hills do
		local radius, height = hill[3], hill[4]
		terrain:FillBall(
			Vector3.new(hill[1], height - radius, hill[2]),
			radius,
			Enum.Material.Grass
		)
	end
end

-- Пирс буквой Т ------------------------------------------------------------------------

-- Одевает набросок пирса в модели из art/harbor/pier.py, если они загружены.
local function dressPier(model: Model, stemStart: number, barZ: number)
	local P = H.Pier
	local top = P.DeckHeight
	local quarter = CFrame.Angles(0, math.pi / 2, 0)
	local function hideAll(name: string)
		for _, child in model:GetChildren() do
			if child.Name == name and child:IsA("BasePart") then
				Skins.hide(child)
			end
		end
	end
	if Skins.has("pier_deck") then
		hideAll("Stem")
		hideAll("Bar")
		-- Каждая вторая секция развёрнута, чтобы рисунок досок не повторялся подряд.
		for _, sx in { 0, -P.SideStemsX, P.SideStemsX } do
			for k = 0, (P.StemLength - stemStart) / 10 - 1 do
				local at = CFrame.new(sx, top, stemStart + 5 + 10 * k)
				Skins.place("pier_deck", at * CFrame.Angles(0, math.pi * (k % 2), 0), model)
			end
		end
		for k = 0, P.BarLength / 10 - 1 do
			local at = CFrame.new(-P.BarLength / 2 + 5 + 10 * k, top, barZ) * quarter
			Skins.place("pier_deck", at * CFrame.Angles(0, math.pi * (k % 2), 0), model)
		end
	end
	if Skins.has("pier_pile") then
		hideAll("Pile")
		-- Сваи стоят снаружи кромки, верхушки видны над настилом.
		local edge = P.BarWidth / 2 + 0.45
		for i = 0, math.floor((P.BarLength - 6) / 15) do
			local x = -P.BarLength / 2 + 3 + 15 * i
			for _, dz in { -edge, edge } do
				-- Со стороны берега сваи не ставим там, где к перекладине подходят ножки.
				local blocked = false
				for _, sx in { 0, -P.SideStemsX, P.SideStemsX } do
					if dz < 0 and math.abs(x - sx) < P.StemWidth / 2 + 1 then
						blocked = true
					end
				end
				if not blocked then
					local at = CFrame.new(x, 0, barZ + dz) * CFrame.Angles(0, i * 1.9 + dz, 0)
					Skins.place("pier_pile", at, model)
				end
			end
		end
	end
	if Skins.has("pier_rail") then
		hideAll("Rail")
		for _, sx in { 0, -P.SideStemsX, P.SideStemsX } do
			for _, side in { -1, 1 } do
				for k = 0, (P.StemLength - stemStart) / 10 - 1 do
					Skins.place(
						"pier_rail",
						CFrame.new(
							sx + side * (P.StemWidth / 2 - 0.35),
							top,
							stemStart + 5 + 10 * k
						),
						model
					)
				end
			end
		end
	end
	if Skins.has("pier_lamp") then
		hideAll("LampPost")
		for _, child in model:GetChildren() do
			if child.Name == "LampBulb" and child:IsA("BasePart") then
				local at = child.Position
				Skins.place("pier_lamp", CFrame.new(at.X, top, at.Z), model)
			end
		end
	end
	-- Кнехты с канатом между местами заброса.
	for _, x in { -75, -25, 25, 75 } do
		Skins.place("bollard", CFrame.new(x, top, barZ + P.BarWidth / 2 - 1.4) * quarter, model)
	end
end

local function buildPier(folder: Instance): { Types.CastSpotInfo }
	local P = H.Pier
	local model: Model = World.create("Model", { Name = "Pier", Parent = folder })
	local deckY = P.DeckHeight - 0.5
	local wood = rgb(170, 120, 80)
	local stemStart = -6
	local stemEnd = P.StemLength
	-- Три ножки: по центру и две ближе к краям перекладины.
	for _, sx in { 0, -P.SideStemsX, P.SideStemsX } do
		part({
			Name = "Stem",
			Size = Vector3.new(P.StemWidth, 1, stemEnd - stemStart),
			Position = Vector3.new(sx, deckY, (stemStart + stemEnd) / 2),
			Color = wood,
			Material = Enum.Material.WoodPlanks,
			Parent = model,
		})
	end
	local barZ = stemEnd + P.BarWidth / 2
	part({
		Name = "Bar",
		Size = Vector3.new(P.BarLength, 1, P.BarWidth),
		Position = Vector3.new(0, deckY, barZ),
		Color = wood,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	-- Сваи под перекладиной.
	for x = -P.BarLength / 2 + 3, P.BarLength / 2 - 3, 15 do
		for _, dz in { -P.BarWidth / 2 + 1, P.BarWidth / 2 - 1 } do
			pillar({
				Name = "Pile",
				Color = rgb(120, 85, 60),
				Material = Enum.Material.Wood,
				Parent = model,
			}, Vector3.new(x, -14, barZ + dz), 32, 1.2)
		end
	end
	-- Невысокие перила по бокам ножки и концам перекладины.
	for _, x in
		{
			-P.StemWidth / 2 + 0.3,
			P.StemWidth / 2 - 0.3,
			-P.SideStemsX - P.StemWidth / 2 + 0.3,
			-P.SideStemsX + P.StemWidth / 2 - 0.3,
			P.SideStemsX - P.StemWidth / 2 + 0.3,
			P.SideStemsX + P.StemWidth / 2 - 0.3,
		}
	do
		part({
			Name = "Rail",
			Size = Vector3.new(0.4, 0.4, stemEnd - stemStart - 2),
			Position = Vector3.new(x, P.DeckHeight + 2.2, (stemStart + stemEnd) / 2 - 1),
			Color = rgb(250, 245, 235),
			Parent = model,
		})
	end
	-- Фонари на перекладине.
	for x = -P.BarLength / 2 + 8, P.BarLength / 2 - 8, 35 do
		local at = Vector3.new(x, P.DeckHeight, barZ - P.BarWidth / 2 + 0.8)
		pillar({
			Name = "LampPost",
			Color = rgb(60, 60, 80),
			Material = Enum.Material.Metal,
			Parent = model,
		}, at + Vector3.new(0, 3.5, 0), 7, 0.5)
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
	end
	dressPier(model, stemStart, barZ)
	-- Места для заброса вдоль передней кромки перекладины.
	local spots: { Types.CastSpotInfo } = {}
	local step = P.BarLength / P.CastSpots
	for i = 1, P.CastSpots do
		local x = -P.BarLength / 2 + (i - 0.5) * step
		local spot = pillar({
			Name = "CastSpot" .. i,
			Color = rgb(255, 220, 90),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		}, Vector3.new(x, P.DeckHeight + 0.05, barZ + P.BarWidth / 2 - 3), 0.1, 5)
		spot:SetAttribute("CastSpot", i)
		World.label(spot, tostring(i), 3, rgb(255, 240, 150))
		spots[i] = { index = i, part = spot }
	end
	return spots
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
	for i = 0, 4 do
		part({
			Name = "RackRod",
			Size = Vector3.new(0.16, 5.2, 0.16),
			CFrame = rackAt
				* CFrame.new(-1.6 + i * 0.8, 2.9, 0.15)
				* CFrame.Angles(math.rad(-6), 0, 0),
			Color = Color3.fromHSV(i / 5, 0.65, 0.95),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = model,
		})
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
	pillar(
		{ Name = "Winch", Color = rgb(70, 70, 90), Material = Enum.Material.Metal, Parent = model },
		trainCenter + Vector3.new(0, 3, 0),
		2.4,
		1.6
	)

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

-- Буйки с дальностями зон -------------------------------------------------------------

local function buildBuoys(folder: Instance)
	local B = H.Buoys
	local marks: { { distance: number, title: string, color: Color3 } } =
		{ { distance = 100, title = "", color = rgb(255, 255, 255) } }
	for i = 2, #Config.Zones do
		local zone = Config.Zones[i]
		table.insert(
			marks,
			{ distance = zone.distance, title = string.upper(zone.name), color = zone.water }
		)
	end
	for i, mark in marks do
		local z = B.StartZ + B.StudsPerDecade * math.log10(mark.distance / 100)
		local x = if i % 2 == 0 then B.SideX else -B.SideX
		local float = pillar({
			Name = "Buoy",
			Color = rgb(235, 60, 60),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = folder,
		}, Vector3.new(x, 0.6, z), 2.4, 3)
		pillar({
			Name = "BuoyStripe",
			Color = rgb(255, 255, 255),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = folder,
		}, Vector3.new(x, 2.1, z), 0.8, 2.6)
		local top = ball({
			Name = "BuoyLight",
			Color = mark.color,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = folder,
		}, Vector3.new(x, 3.2, z), 1.2)
		World.create(
			"PointLight",
			{ Color = mark.color, Range = 12, Brightness = 1, Shadows = false, Parent = top }
		)
		local text = if mark.title ~= ""
			then mark.title .. "\n" .. Format.meters(mark.distance)
			else Format.meters(mark.distance)
		local label = World.label(float, text, 6, mark.color:Lerp(Color3.new(1, 1, 1), 0.5))
		-- Меньше обычной подписи: с берега буйки не закрывают номера мест на пирсе.
		local gui = label.Parent :: BillboardGui
		gui.Size = UDim2.fromOffset(170, 46)
		float:SetAttribute("Distance", mark.distance)
		local skin = Skins.place("buoy", CFrame.new(x, 0, z) * CFrame.Angles(0, i * 1.3, 0), folder)
		if skin then
			-- Буй качается на волнах целиком, вместе с лампой и подписью.
			top.Position = Vector3.new(x, 5.2, z)
			Skins.hide(float)
			float.Parent = skin
			top.Parent = skin
			local stripe = folder:FindFirstChild("BuoyStripe")
			if stripe then
				stripe:Destroy()
			end
			skin:SetAttribute("Amp", 0.35)
			skin:SetAttribute("Phase", i * 1.7)
			CollectionService:AddTag(skin, "SeaBob")
		end
	end
end

-- Пальмы ---------------------------------------------------------------------------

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
	-- Забор по краю суши: видно, где кончается площадка. Упирается игрок по-прежнему в Bound.
	if Skins.has("fence") then
		local fences: Folder = World.create("Folder", { Name = "Fence", Parent = folder })
		local inset = 1.4
		for k = 0, math.floor(width / 8) - 1 do
			local at = Vector3.new(A.minX + 6 + 8 * k, H.LandHeight, A.minZ + inset)
			Skins.place("fence", CFrame.new(at) * CFrame.Angles(0, math.pi, 0), fences)
		end
		for k = 0, math.floor((SHORE[1][1] - A.minZ) / 8) - 1 do
			local z = A.minZ + 5 + 8 * k
			local left = CFrame.new(A.minX + inset, H.LandHeight, z)
			local right = CFrame.new(A.maxX - inset, H.LandHeight, z)
			Skins.place("fence", left * CFrame.Angles(0, -math.pi / 2, 0), fences)
			Skins.place("fence", right * CFrame.Angles(0, math.pi / 2, 0), fences)
		end
	end
end

-- Сборка ------------------------------------------------------------------------------

function World.build(): ({ Types.AquariumInfo }, { Types.CastSpotInfo }, Folder)
	local folder: Folder = World.create("Folder", { Name = "Harbor", Parent = workspace })
	setupLighting()
	buildTerrain()
	local spots = buildPier(folder)
	Waterfront.build(folder, H.LandHeight, -6, H.Pier.StemWidth, H.Pier.SideStemsX)
	SeaProps.build(folder, shoreHeight, H.Pier.SideStemsX)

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
	for k, x in { -195, -160, -100, -55, 55, 100, 160, 195 } do
		local z = -6 - (k % 2) * 6
		buildPalm(
			scenery,
			Vector3.new(x, shoreHeight(x, z), z), -- на склоне пляжа, а не над ним
			if x < 0 then 0.5 else -0.5
		)
	end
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

	return aquariums, spots, folder
end

return World
