--!strict
-- Строит гавань Cast For Sea Monsters: широкий пирс с белой линией заброса, 5 аквариумов
-- полукругом входом к пирсу, стекло Кракена, пальмы, фонари, свет и границы.
-- Рельеф (пляж, залив, скалы, горы) — Game/Bay, растения и дорожки — Game/Nature.
-- Раскладка — Config.Harbor (раздел 3.8 GDD).
-- Берег вдоль z = 0, океан в сторону +z, уровень воды y = 0.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local SeaColors = require(ReplicatedStorage.Shared.SeaColors)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)

local Bay = require(script.Parent.Bay)
local Crags = require(script.Parent.Crags)
local KrakenGate = require(script.Parent.KrakenGate)
local Nature = require(script.Parent.Nature)
local SeaProps = require(script.Parent.SeaProps)
local Reef = require(script.Parent.Reef)
local Waterfront = require(script.Parent.Waterfront)
local Aquariums = require(script.Parent.Aquariums)
local Kit = require(script.Parent.Kit)

local World = {}

local H = Config.Harbor
local part, pillar, ball = Kit.part, Kit.pillar, Kit.ball

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Свет и небо ----------------------------------------------------------------------

local function setupLighting()
	-- С этого мига клиенты отсчитывают время суток (client/Controllers/DayNight).
	workspace:SetAttribute("DayStart", workspace:GetServerTimeNow())
	-- Тёплое солнце после полудня: длинные чёткие тени. Яркость и рассеянный свет подобраны так,
	-- чтобы песок и лампы не засвечивались в белое пятно (Bloom начинается только с 2,2).
	-- Сам стиль (LightingStyle = Realistic, PrioritizeLightingQuality) сохранён в месте и в
	-- default.project.json: из скрипта Roblox его менять не даёт.
	Lighting.ClockTime = 15.6
	Lighting.GeographicLatitude = 28
	Lighting.Brightness = 2.1
	Lighting.ExposureCompensation = -0.04
	Lighting.Ambient = rgb(40, 44, 54)
	Lighting.OutdoorAmbient = rgb(104, 114, 130)
	Lighting.ColorShift_Top = rgb(24, 14, 4)
	Lighting.ShadowSoftness = 0.2
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.7
	Lighting.GlobalShadows = true
	for _, child in Lighting:GetChildren() do
		if child:GetAttribute("Harbor") then
			child:Destroy()
		end
	end
	local function effect(className: string, props: { [string]: any })
		local inst = Kit.create(className, props)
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
	effect("BloomEffect", { Intensity = 0.25, Size = 20, Threshold = 2.2 })
	effect(
		"ColorCorrectionEffect",
		{ Saturation = 0.08, Contrast = 0.1, TintColor = rgb(255, 249, 240) }
	)
	effect("SunRaysEffect", { Intensity = 0.09, Spread = 0.85 })

	local terrain = workspace.Terrain
	-- Чистая бирюзовая вода: с пирса видно песок, кораллы и рыб. Отражение слабее обычного,
	-- иначе скалы и небо закрывают дно.
	terrain.WaterColor = SeaColors.HARBOR
	terrain.WaterTransparency = 0.45
	terrain.WaterReflectance = 0.3
	terrain.WaterWaveSize = 0.05 -- на крупной волне дно рассыпается в рябь
	terrain.WaterWaveSpeed = 9
	terrain:SetMaterialColor(Enum.Material.Sand, Bay.SAND_COLOR)
	terrain:SetMaterialColor(Enum.Material.Ground, Bay.DEEP_COLOR)
	terrain:SetMaterialColor(Enum.Material.Grass, rgb(104, 148, 64))
	-- Высокие лёгкие облака неба. Пухлые облака пониже — модели, их ведёт Controllers/Clouds.
	local clouds = terrain:FindFirstChildOfClass("Clouds")
		or Kit.create("Clouds", { Parent = terrain })
	clouds.Cover = 0.4
	clouds.Density = 0.42
	clouds.Color = rgb(255, 252, 246)
end

-- Море за стеклом ---------------------------------------------------------------------

-- Сквозь Material.Glass (стёкла аквариумов) Roblox не рисует воду Terrain и прозрачные детали:
-- вместо океана был виден песок. Непрозрачная плоскость цвета воды под поверхностью видна
-- сквозь стекло, а снаружи её закрывает вода. Глубже 2,5 студа — иначе торчит во впадинах
-- волн и сквозь упрощённую дальнюю воду.
-- Клиент (Controllers/SeaView) прячет её, когда камера над морем или под водой.
local function buildWaterBehindGlass()
	Kit.create("Part", {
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

-- shadows — тени от фонаря: дорогие, поэтому только у двух, что стоят у линии заброса.
local function buildLamp(model: Model, at: Vector3, shadows: boolean?)
	local bulb = ball({
		Name = "LampBulb",
		Color = rgb(255, 196, 120),
		Material = Enum.Material.Neon,
		CastShadow = false, -- иначе лампочка закрывает собственный свет
		Parent = model,
	}, at + Vector3.new(0, 7.3, 0), 1.4)
	Kit.nightBulb(bulb)
	Kit.nightLight(Kit.create("PointLight", {
		Color = rgb(255, 190, 120),
		Range = 20,
		Brightness = 0.8,
		Shadows = shadows == true,
		Parent = bulb,
	}))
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
	-- Днём это краска на досках, ночью линия светится, но не слепит.
	local line = strip("CastLine", lineZ, 0.55, rgb(150, 160, 176))
	Kit.nightBulb(line, rgb(240, 240, 236))
	Kit.nightBulb(strip("CastEdge", lineZ + 0.62, 0.6, rgb(196, 84, 16)), rgb(214, 92, 22))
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
	local label = Kit.label(anchor, "🎣 CAST\n▼", 0)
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
		-- Бортик, рядом фонарь. Модель — брус на каменной подпорке, столбики с канатом; без неё
		-- бортик с круглым столбиком у песка.
		local x = side * (P.StemWidth / 2 + 0.1)
		local curb = part({
			Name = "RampCurb",
			Size = Vector3.new(0.7, 1.9, LONG + 0.2),
			CFrame = top * CFrame.new(x, -0.45, -LONG / 2),
			Color = rgb(146, 100, 64),
			Material = Enum.Material.Wood,
			Parent = model,
		})
		if Skins.place("nature_ramp_side", top * CFrame.new(x, 0, -LONG / 2), model) then
			Skins.hide(curb)
		else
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
		end
		buildLamp(
			model,
			Vector3.new(side * (P.StemWidth / 2 + 2.4), H.LandHeight, P.StemStart - LONG + 1.2)
		)
	end
end

local function buildPier(folder: Instance)
	local P = H.Pier
	local model: Model = Kit.create("Model", { Name = "Pier", Parent = folder })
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
		if Skins.place("pier_pile", CFrame.new(x, 0, z) * CFrame.Angles(0, turn, 0), model) then
			Kit.body(model, CFrame.new(x, -8, z), Vector3.new(1.4, 18, 1.4))
		else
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
		buildLamp(
			model,
			Vector3.new(side * (P.StemWidth / 2 - 1.2), P.DeckHeight, front - 1.4),
			true
		)
		buildLamp(model, Vector3.new(side * (P.StemWidth / 2 - 1.2), P.DeckHeight, 4))
	end
	for k, x in { -12, -4, 4, 12 } do
		pile(x, front + 0.45, k * 2.3)
	end
	buildRamp(model)
	buildCastLine(model)
end

-- Буйки ------------------------------------------------------------------------------

-- Четыре буйка вокруг места, куда у всех падает крючок.
local function buildBuoys(folder: Instance)
	for i, at in { { -13, -9 }, { 13, -9 }, { -16, 12 }, { 16, 12 } } do
		local x, z = H.Cast.X + at[1], H.Cast.LandZ + at[2]
		local at0 = CFrame.new(x, 0, z) * CFrame.Angles(0, i * 1.3, 0)
		local placed = Skins.place("buoy", at0, folder)
		local skin: Model = placed or Kit.create("Model", { Name = "Buoy", Parent = folder })
		Kit.body(folder, at0 * CFrame.new(0, 0.6, 0), Vector3.new(3, 3, 3))
		if not placed then
			pillar({
				Name = "Float",
				Color = rgb(235, 60, 60),
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				Parent = skin,
			}, Vector3.new(x, 0.6, z), 2.4, 3)
		end
		Kit.nightBulb(ball({
			Name = "BuoyLight",
			Color = rgb(255, 214, 90),
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = skin,
		}, Vector3.new(x, 5.2, z), 1.1))
		skin:SetAttribute("Amp", 0.35)
		skin:SetAttribute("Phase", i * 1.7)
		CollectionService:AddTag(skin, "SeaBob")
	end
end

-- Пальмы ---------------------------------------------------------------------------

-- Места (x, z) и вид пальмы. Крона радиусом около 7 наклонена к середине пляжа на 3 студа,
-- склонённая пальма тянется к воде на 9: рядом не должно быть аквариумов и мест тренировки.
local PALMS: { { at: Vector2, name: string } } = {
	{ at = Vector2.new(-134, -5), name = "nature_palm_lean" },
	{ at = Vector2.new(-66, -7), name = "palm" },
	{ at = Vector2.new(-34, -10), name = "nature_palm_fan" },
	{ at = Vector2.new(44, -7), name = "palm" },
	{ at = Vector2.new(72, -6), name = "nature_palm_fan" },
	{ at = Vector2.new(134, -6), name = "nature_palm_lean" },
}

local function buildPalm(folder: Instance, base: Vector3, lean: number, name: string)
	local turn = (if lean > 0 then 0 else math.pi) + (base.X % 7 - 3) * 0.15
	if name == "nature_palm_lean" then
		turn = -math.pi / 2 + (if lean > 0 then 0.45 else -0.45) -- к воде и чуть к середине
	end
	local frame = CFrame.new(base) * CFrame.Angles(0, turn, 0)
	-- Твёрдый только ствол. Сама модель сталкивается коробкой по габариту кроны (14×18×14): к
	-- пальме было не подойти.
	local skin = Skins.place(name, frame, folder) or Skins.place("palm", frame, folder)
	if name == "nature_palm_lean" and skin then
		-- Ствол дугой к воде: твёрдый по всей длине (nature.py, nature_palm_lean).
		local function path(t: number): Vector3
			return Vector3.new(
				8.6 * t ^ 1.25 - 0.9 * math.sin(t * math.pi),
				10.6 * (1 - (1 - t) ^ 1.7) - 0.3,
				0
			)
		end
		for i = 1, 4 do
			local from, to = path((i - 1) / 4), path(i / 4)
			Kit.body(
				folder,
				frame * CFrame.lookAt((from + to) / 2, to),
				Vector3.new(1.5, 1.5, (to - from).Magnitude + 0.3)
			)
		end
		return
	end
	if skin then
		local trunk = pillar(
			{ Name = "PalmTrunk", CanQuery = false, Parent = folder },
			base + Vector3.new(0, 4, 0),
			8,
			1.6
		)
		Skins.hide(trunk)
		return
	end
	local palm: Model = Kit.create("Model", { Name = "Palm", Parent = folder })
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
	-- «Голубая дыра» закрыта невидимым полом. До него пловца обычно не пускает течение
	-- (client/Controllers/Depths), пол — на случай, если оно не справилось.
	local B = H.BlueHole
	part({
		Name = "HoleFloor",
		Size = Vector3.new(B.Radius * 2 + 12, 2, B.Radius * 2 + 12),
		Position = Vector3.new(B.X, -28, B.Z),
		Transparency = 1,
		CastShadow = false,
		CanQuery = false,
		Parent = folder,
	})
	local A = H.PlayArea
	local width, depth = A.maxX - A.minX, A.maxZ - A.minZ
	local cx, cz = (A.minX + A.maxX) / 2, (A.minZ + A.maxZ) / 2
	local walls = {
		-- До самого дна: иначе под ними можно проплыть в пустую часть залива.
		{ Vector3.new(width, 120, 2), Vector3.new(cx, 20, A.minZ) },
		{ Vector3.new(width, 120, 2), Vector3.new(cx, 20, A.maxZ) },
		{ Vector3.new(2, 120, depth), Vector3.new(A.minX, 20, cz) },
		{ Vector3.new(2, 120, depth), Vector3.new(A.maxX, 20, cz) },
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

-- Площадка появления -------------------------------------------------------------------

-- Низкий круглый помост и пологий каменный скат вокруг: сходишь без прыжка в любую сторону.
local function buildSpawn(folder: Instance)
	local at = Vector3.new(0, H.LandHeight, -24)
	local frame = CFrame.lookAt(at, Vector3.new(0, H.LandHeight, 0))
	local inner, outer, high, low = 5.3, 8.4, 0.37, -0.21 -- радиусы и высоты ската над землёй
	local yellow = rgb(255, 225, 110)
	local pad = Kit.create("SpawnLocation", {
		Name = "Spawn",
		Anchored = true,
		Size = Vector3.new(7.4, 0.4, 7.4), -- углы не вылезают за круг
		CFrame = frame * CFrame.new(0, high - 0.21, 0),
		Transparency = 1,
		CastShadow = false,
		Neutral = true,
		Duration = 0,
		Parent = folder,
	})
	pad.TopSurface = Enum.SurfaceType.Smooth
	local floor = pillar({
		Name = "SpawnFloor",
		Color = yellow,
		Material = Enum.Material.SmoothPlastic,
		Parent = folder,
	}, at + Vector3.new(0, high - 0.5, 0), 1, inner * 2)
	if Skins.place("spawn_plaza", frame, folder) then
		Skins.hide(floor)
	end
	local collar: Model? = nil
	for i = 0, 3 do
		collar = Skins.place("den_collar", frame * CFrame.Angles(0, -i * math.pi / 2, 0), folder)
	end
	local slope = math.atan((high - low) / (outer - inner))
	local long = (outer - inner) / math.cos(slope)
	local sides = 24
	for i = 1, sides do
		local ring = part({
			Name = "SpawnSlope",
			Size = Vector3.new(2 * outer * math.tan(math.pi / sides) + 0.05, 1, long),
			CFrame = CFrame.new(at) * CFrame.Angles(0, i / sides * math.pi * 2, 0) * CFrame.new(
				0,
				high,
				inner
			) * CFrame.Angles(slope, 0, 0) * CFrame.new(0, -0.5, long / 2),
			Color = rgb(206, 192, 164),
			Material = Enum.Material.Limestone,
			Parent = folder,
		})
		if collar then
			Skins.hide(ring)
		end
	end
end

-- Сборка ------------------------------------------------------------------------------

function World.build(): { Types.AquariumInfo }
	local folder: Folder = Kit.create("Folder", { Name = "Harbor", Parent = workspace })
	setupLighting()
	Bay.build(folder, Crags.fills()) -- стены Crags считаются по формулам, рельеф им не нужен
	buildWaterBehindGlass()
	buildPier(folder)
	Waterfront.build(folder, H.LandHeight, H.Pier.StemStart, H.Pier.StemWidth)
	KrakenGate.build(folder)

	local aquariums: { Types.AquariumInfo } = {}
	local tanks: Folder = Kit.create("Folder", { Name = "Aquariums", Parent = folder })
	for i, deg in H.Aquarium.AnglesDeg do
		local angle = math.rad(deg)
		local center = Vector3.new(
			math.cos(angle) * H.Aquarium.ArcRadius,
			H.LandHeight,
			-math.sin(angle) * H.Aquarium.ArcRadius
		)
		aquariums[i] = Aquariums.build(tanks, i, center)
	end

	local scenery: Folder = Kit.create("Folder", { Name = "Scenery", Parent = folder })
	buildBuoys(scenery)
	local palms: { Vector2 } = {}
	for _, palm in PALMS do
		local x, z = palm.at.X, palm.at.Y
		table.insert(palms, palm.at)
		buildPalm(
			scenery,
			Vector3.new(x, Bay.shore(x, z), z), -- на склоне пляжа, а не над ним
			if x < 0 then 0.5 else -0.5,
			palm.name
		)
	end
	SeaProps.build(folder, Bay.shore, Bay.point)
	Nature.build(folder, palms)
	Reef.build(folder, Bay.shore, Bay.hole)
	buildBounds(folder)

	buildSpawn(folder)

	return aquariums
end

return World
