--!strict
-- Аквариум игрока: основание с пандусом, стёкла с бликами, рама, вход, вода до ватерлинии, дно
-- с барханами и украшениями, табличка дохода, стойка для лайков и место тренировки.
-- Рыб сажает Systems/AquariumDisplay, воду оживляет Controllers/AquariumFx.
-- Раскладка — Config.Harbor.Aquarium (раздел 3.5 GDD), высоты воды и песка — Shared/FishHabits.
-- Стёкла — не Material.Glass: он не рисует прозрачное за собой, и вода внутри пропадала.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishHabits = require(ReplicatedStorage.Shared.FishHabits)
local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)
local Kit = require(script.Parent.Kit)

local Aquariums = {}

local H = Config.Harbor
local PICTURES = H.Aquarium.Textures
local FLOOR, SURFACE = FishHabits.FLOOR, FishHabits.SURFACE
local RAMP = 9.6 -- длина пандуса у входа: подъём 1,9 студа без прыжка
local SAND_LIFT = 0.15 -- на столько сетка песка поднята над своим нулём (LIFT в aquarium_decor.py)
local SILL_X, SILL = 15.4, 19.8 -- середина и длина передней нижней балки (aquarium_sill)
local part, ball = Kit.part, Kit.ball

type Place = (x: number, y: number, z: number) -> CFrame

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Украшения дна. Крупное — вдоль задней стенки и по бокам, середина свободна для игрока и рыб.
-- radius — круг, куда не садятся жители дна (0 — можно), sway — размах качания на клиенте,
-- solid — невидимые коробки, чтобы не ходить сквозь: { x, z, ширина, высота, глубина },
-- vent — откуда идут пузыри: { x, y, z }. Всё в координатах модели при масштабе 1.
type Decor = {
	name: string,
	x: number,
	z: number,
	turn: number,
	scale: number,
	radius: number,
	sway: number?,
	solid: { { number } }?,
	vent: { number }?,
}

local DECOR: { Decor } = {
	{
		name = "tank_castle",
		x = -1,
		z = 13.6,
		turn = 0,
		scale = 1,
		radius = 6.6,
		solid = { { 3.9, 0.3, 3, 8, 3 }, { -3.9, 0.1, 2.8, 4, 2.8 } },
		vent = { -3.9, 4.6, 0.1 },
	},
	{
		name = "tank_wreck",
		x = 15.4,
		z = 12.6,
		turn = 0.16,
		scale = 0.98,
		radius = 7,
		solid = { { 0.3, 0.2, 10.5, 4, 3.6 } },
		vent = { 0.4, 2.4, -0.6 },
	},
	{
		name = "tank_bell",
		x = -20.6,
		z = 12.6,
		turn = -0.5,
		scale = 1,
		radius = 4.2,
		solid = { { 0, 0, 3.8, 5.6, 3.8 } },
	},
	{
		name = "tank_chest",
		x = -12,
		z = 11,
		turn = -0.22,
		scale = 0.92,
		radius = 3.2,
		solid = { { 0, 0, 3.6, 2, 2.4 } },
		vent = { 0.4, 2, 0 },
	},
	{ name = "tank_clam", x = -21.4, z = 0.5, turn = -1.35, scale = 0.95, radius = 3.4 },
	{ name = "tank_driftwood", x = 21.6, z = 0.6, turn = 1.45, scale = 0.95, radius = 4 },
	{ name = "tank_amphora", x = 21.2, z = -11.6, turn = 0.9, scale = 0.95, radius = 3 },
	{ name = "rock", x = -22.4, z = -7.6, turn = 1.4, scale = 0.72, radius = 2.6 },
	{ name = "rock", x = 23, z = 7.4, turn = 2.2, scale = 0.66, radius = 2.4 },
	{ name = "rock", x = 7.6, z = 16, turn = 5.2, scale = 0.7, radius = 2.4 },
	{ name = "rock", x = -8.6, z = 16.8, turn = 0.4, scale = 0.62, radius = 2.2 },
	{ name = "coral_branch", x = -15.4, z = 15.6, turn = 0, scale = 1.25, radius = 2.4 },
	{ name = "coral_branch", x = 23, z = -4.6, turn = 2, scale = 0.85, radius = 1.8 },
	{ name = "coral_branch", x = 7, z = 10.6, turn = 3.4, scale = 0.72, radius = 1.6 },
	{ name = "coral_brain", x = -16.6, z = 8, turn = 1, scale = 0.72, radius = 1.6 },
	{ name = "coral_brain", x = 23.2, z = 11.6, turn = 3, scale = 0.8, radius = 1.8 },
	{ name = "coral_brain", x = -22.6, z = -15.4, turn = 2, scale = 0.8, radius = 1.8 },
	{ name = "coral_tube", x = -23.2, z = 6, turn = 2.6, scale = 1, radius = 1.8 },
	{ name = "coral_tube", x = 22.6, z = -16, turn = 1.4, scale = 0.8, radius = 1.6 },
	{ name = "coral_tube", x = -7.8, z = 11.8, turn = 0.5, scale = 0.6, radius = 1.2 },
	{ name = "anemone", x = -20, z = -11.8, turn = 0.4, scale = 0.8, radius = 1.8, sway = 0.35 },
	{ name = "anemone", x = 18.4, z = 6.6, turn = 2, scale = 0.7, radius = 1.6, sway = 0.35 },
	{ name = "anemone", x = 13.4, z = -16.6, turn = 4, scale = 0.5, radius = 1.2, sway = 0.35 },
	{ name = "sea_fan", x = -10.6, z = 16.9, turn = 0.1, scale = 1.25, radius = 0, sway = 0.5 },
	{ name = "sea_fan", x = 23.6, z = 3.8, turn = 1.4, scale = 0.95, radius = 0, sway = 0.5 },
	{ name = "sea_fan", x = -24, z = -4, turn = -1.45, scale = 0.9, radius = 0, sway = 0.5 },
	{ name = "tank_shells", x = 10.4, z = -15.8, turn = 0.3, scale = 0.85, radius = 0 },
	{ name = "tank_shells", x = -15.4, z = 4.6, turn = 2.4, scale = 0.8, radius = 0 },
	{ name = "tank_pebbles", x = -10.8, z = -16, turn = 0.2, scale = 1, radius = 0 },
	{ name = "tank_pebbles", x = 17.6, z = -8.4, turn = 1.3, scale = 1.1, radius = 0 },
	{ name = "tank_pebbles", x = -2, z = 8, turn = 2.9, scale = 1.1, radius = 0 },
	{ name = "kelp", x = -23, z = 16.2, turn = 0, scale = 1.4, radius = 1.2, sway = 1 },
	{ name = "kelp", x = 22.8, z = 16, turn = 1.2, scale = 1.35, radius = 1.2, sway = 1 },
	{ name = "kelp", x = 4.4, z = 16.3, turn = 3.14, scale = 1.2, radius = 1.2, sway = 1 },
	{ name = "kelp", x = -6.2, z = 16.2, turn = 0.1, scale = 1.25, radius = 1.2, sway = 1 },
	{ name = "kelp", x = -18.4, z = 16.4, turn = 1.6, scale = 1.15, radius = 1.2, sway = 1 },
	{ name = "kelp", x = 23.6, z = -8.4, turn = 5, scale = 0.9, radius = 1.2, sway = 1 },
	{ name = "kelp", x = -23.4, z = -12.4, turn = 1.6, scale = 1, radius = 1.2, sway = 1 },
}

-- Занятые места дна в координатах аквариума: X, Z — середина, Y — радиус (Systems/AquariumDisplay).
function Aquariums.obstacles(): { Vector3 }
	local found: { Vector3 } = {}
	for _, item in DECOR do
		if item.radius > 0 and Skins.has(item.name) then
			table.insert(found, Vector3.new(item.x, item.radius * item.scale, item.z))
		end
	end
	return found
end

-- Есть ли сетка барханов: без неё дно плоское.
function Aquariums.dunes(): boolean
	return Skins.has("aquarium_sand")
end

-- Модель загружена и подходит под нынешний размер бака: старое основание было короче.
local function fits(name: string, axis: string, size: number): boolean
	local info = ModelInfo[name]
	return info ~= nil and Skins.has(name) and math.abs((info.size :: any)[axis] - size) < 2.5
end

-- Деталь-украшение: не сталкивается, лучи и касания не ловит, тени не даёт.
local function veil(props: { [string]: any }): Part
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	return part(props)
end

-- Невидимая опора для ног.
local function step(
	model: Model,
	className: string,
	name: string,
	size: Vector3,
	frame: CFrame
): any
	return Kit.create(className, {
		Name = name,
		Anchored = true,
		Size = size,
		CFrame = frame,
		Transparency = 1,
		CastShadow = false,
		Parent = model,
	})
end

-- Одевает набросок аквариума в модели из art/harbor/aquarium.py, если они загружены.
local function dressAquarium(model: Model, at: Place)
	local S = H.Aquarium.Size
	local function hideAll(name: string)
		for _, child in model:GetChildren() do
			if child.Name == name and child:IsA("BasePart") then
				Skins.hide(child)
			end
		end
	end
	if fits("aquarium_base", "Z", S.Z + 4) and Skins.place("aquarium_base", at(0, 0, 0), model) then
		hideAll("Base")
	end
	if Skins.place("aquarium_ramp", at(0, 0, -S.Z / 2), model) then
		hideAll("Ramp")
		hideAll("RampEdge")
	end
	if Skins.has("aquarium_column") then
		hideAll("Corner")
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				Skins.place("aquarium_column", at(sx * S.X / 2, 1, sz * S.Z / 2), model)
			end
		end
	end
	if fits("aquarium_rim", "X", S.Z - 1.4) and Skins.has("aquarium_rim_long") then
		hideAll("Rim")
		local quarter = CFrame.Angles(0, math.pi / 2, 0)
		for _, y in { 2, 1.5 + S.Y } do
			for _, side in { -1, 1 } do
				Skins.place("aquarium_rim", at(side * S.X / 2, y, 0) * quarter, model)
				-- Внизу спереди балки нет: там вход.
				if side == 1 or y > 2 then
					Skins.place("aquarium_rim_long", at(0, y, side * S.Z / 2), model)
				end
				if y > 2 then
					-- Края аквариума: сюда садятся птицы.
					Kit.perch(model, at(side * S.X / 2, y + 0.59, side * 5), "tanks", true)
					for _, x in { -17, -6, 7, 18 } do
						Kit.perch(model, at(x, y + 0.59, side * S.Z / 2), "tanks", true)
					end
				end
			end
		end
	end
	-- Спереди внизу две короткие балки по сторонам от входа.
	if Skins.has("aquarium_sill") then
		hideAll("Sill")
		for _, side in { -1, 1 } do
			Skins.place("aquarium_sill", at(side * SILL_X, 2, -S.Z / 2), model)
		end
	end
	Skins.place("aquarium_door", at(0, 1.5, -S.Z / 2), model)

	local dunes = Aquariums.dunes()
	if
		dunes and Skins.place("aquarium_sand", at(0, FLOOR - FishHabits.SINK - SAND_LIFT, 0), model)
	then
		hideAll("Sand")
		-- Подложка под сеткой: чтобы под край песка нельзя было заглянуть.
		veil({
			Name = "SandBed",
			Size = Vector3.new(S.X - 0.2, 0.26, S.Z - 0.2),
			CFrame = at(0, 1.61, 0),
			Color = rgb(222, 184, 124),
			Material = Enum.Material.Sand,
			Parent = model,
		})
	end
	-- Белый песок на солнце выгорал до сияния и подсвечивал рыб снизу: он темнее, декор — чуть-чуть.
	local function tint(skin: Instance, color: Color3)
		for _, inst in skin:GetDescendants() do
			if inst:IsA("SurfaceAppearance") then
				inst.Color = color
			end
		end
	end
	local bed = model:FindFirstChild("Skin_aquarium_sand")
	if bed then
		tint(bed, rgb(164, 158, 142))
	end
	for _, item in DECOR do
		local ground = FishHabits.floor(item.x, item.z, dunes) - 0.05
		local frame = at(item.x, ground, item.z) * CFrame.Angles(0, item.turn, 0)
		local decor = Skins.place(item.name, frame, model, item.scale)
		if not decor then
			continue
		end
		if string.match(item.name, "^tank_") then
			tint(decor, rgb(206, 203, 194)) -- у них под собой свой песок
		end
		-- Мелочь: издалека клиент снимает с неё тень (Controllers/AquariumFx).
		if item.radius < 4 then
			decor:SetAttribute("Small", true)
		end
		if item.sway then
			decor:SetAttribute("Sway", item.sway)
			CollectionService:AddTag(decor, "SeaSway")
		end
		local k = item.scale
		if item.solid then
			for _, box in item.solid do
				step(
					model,
					"Part",
					"DecorBlock",
					Vector3.new(box[3], box[4], box[5]) * k,
					frame * CFrame.new(box[1] * k, box[4] * k / 2, box[2] * k)
				)
			end
		end
		if item.vent then
			local v = item.vent
			local vent = veil({
				Name = "Vent",
				Size = Vector3.new(0.6, 0.2, 0.6),
				CFrame = at(0, 0, 0).Rotation
					+ (frame * CFrame.new(v[1] * k, v[2] * k, v[3] * k)).Position,
				Transparency = 1,
				Parent = model,
			})
			CollectionService:AddTag(vent, "AquariumVent")
		end
	end
end

-- Стекло ------------------------------------------------------------------------------

local function fade(...: number): NumberSequence
	local list = { ... }
	local points = {}
	for i = 1, #list, 2 do
		table.insert(points, NumberSequenceKeypoint.new(list[i], list[i + 1]))
	end
	return NumberSequence.new(points)
end

-- Косые блики: широкая и узкая полоса рядом, дальше ещё пара.
local GLOSS = fade(
	0,
	1,
	0.13,
	1,
	0.135,
	0.76,
	0.24,
	0.88,
	0.245,
	1,
	0.27,
	1,
	0.275,
	0.84,
	0.3,
	0.88,
	0.305,
	1,
	0.62,
	1,
	0.625,
	0.82,
	0.7,
	0.9,
	0.705,
	1,
	1,
	1
)

local function sheet(gui: Instance, y: number, height: number, color: Color3): Frame
	return Kit.create("Frame", {
		Position = UDim2.fromScale(0, y),
		Size = UDim2.fromScale(1, height),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = gui,
	})
end

local function paneGui(pane: BasePart, face: Enum.NormalId): SurfaceGui
	return Kit.create("SurfaceGui", {
		Name = "Glaze",
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 10,
		LightInfluence = 0.8, -- вода не светится сама: иначе рыбы на её фоне бледные
		MaxDistance = 210,
		Active = false,
		Parent = pane,
	})
end

-- Вид стекла с одной стороны: блики, светлые фаски по краям, дымка сверху. water — насколько
-- густо сквозь него синеет вода (только изнутри бака): прозрачность сверху и у дна.
local function glaze(pane: BasePart, face: Enum.NormalId, low: number, water: { number }?)
	local gui = paneGui(pane, face)
	local tall = pane.Size.Y
	if water then
		local top = math.clamp((low + tall - SURFACE) / tall, 0, 1)
		if top < 1 then
			local blue = sheet(gui, top, 1 - top, Color3.new(1, 1, 1))
			Kit.create("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new(rgb(70, 170, 205), rgb(10, 58, 120)),
				Transparency = NumberSequence.new(water[1], water[2]),
				Parent = blue,
			})
		end
	end
	local gloss = sheet(gui, 0, 1, rgb(236, 250, 255))
	Kit.create("UIGradient", { Rotation = 34, Transparency = GLOSS, Parent = gloss })
	local haze = sheet(gui, 0, 0.3, rgb(240, 252, 255))
	Kit.create(
		"UIGradient",
		{ Rotation = 90, Transparency = NumberSequence.new(0.72, 1), Parent = haze }
	)
	-- Фаски: яркая кромка и мягкий свет от неё внутрь стекла.
	local wide = if face == Enum.NormalId.Left or face == Enum.NormalId.Right
		then pane.Size.Z
		else pane.Size.X
	for _, side in { 0, 1 } do
		local bar = sheet(gui, 0, 1, rgb(226, 250, 255))
		bar.AnchorPoint = Vector2.new(side, 0)
		bar.Position = UDim2.fromScale(side, 0)
		bar.Size = UDim2.fromScale(1.1 / wide, 1)
		Kit.create("UIGradient", {
			Rotation = if side == 0 then 0 else 180,
			Transparency = fade(0, 0.15, 0.28, 0.25, 0.32, 0.72, 1, 1),
			Parent = bar,
		})
		local flat = sheet(gui, side, 0.9 / tall, rgb(226, 250, 255))
		flat.AnchorPoint = Vector2.new(0, side)
		Kit.create("UIGradient", {
			Rotation = if side == 0 then 90 else 270,
			Transparency = fade(0, 0.2, 0.28, 0.3, 0.32, 0.76, 1, 1),
			Parent = flat,
		})
	end
	if PICTURES.Glass ~= "" then
		Kit.create("Texture", {
			Texture = PICTURES.Glass,
			Face = face,
			Color3 = rgb(240, 252, 255),
			StudsPerTileU = 13,
			StudsPerTileV = 13,
			Transparency = 0.12,
			Parent = pane,
		})
	end
end

-- Вода --------------------------------------------------------------------------------

local function buildWater(model: Model, at: Place)
	local S = H.Aquarium.Size
	local wide, deep = S.X - 0.75, S.Z - 0.75
	local depth = SURFACE - FLOOR
	-- Толща: снаружи бак выглядит налитым до ватерлинии, у дна вода темнее.
	local body = veil({
		Name = "Water",
		Size = Vector3.new(wide, depth - 0.08, deep),
		CFrame = at(0, FLOOR + depth / 2 - 0.04, 0),
		Color = rgb(36, 150, 226),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.84,
		Parent = model,
	})
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Left, Enum.NormalId.Right } do
		local shade = sheet(paneGui(body, face), 0, 1, Color3.new(1, 1, 1))
		Kit.create("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(rgb(84, 184, 212), rgb(8, 48, 110)),
			Transparency = fade(0, 0.8, 0.06, 0.94, 0.4, 0.96, 1, 0.84),
			Parent = shade,
		})
	end

	-- Гладь: видна и сверху, и снизу. Рябь по ней гонит клиент.
	local top = veil({
		Name = "WaterTop",
		Size = Vector3.new(wide, 0.06, deep),
		CFrame = at(0, SURFACE, 0),
		Color = rgb(142, 228, 250),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.5,
		Reflectance = 0.12,
		Parent = model,
	})
	-- Блики на песке: невидимая плоскость с картинкой чуть выше дна.
	local caustics = veil({
		Name = "Caustics",
		Size = Vector3.new(wide, 0.05, deep),
		CFrame = at(0, FLOOR + 0.16, 0),
		Transparency = 1,
		Parent = model,
	})
	if PICTURES.Caustics ~= "" then
		local function light(target: Part, face: Enum.NormalId, tile: number, clear: number)
			Kit.create("Texture", {
				Name = "Drift", -- по имени её двигает Controllers/AquariumFx
				Texture = PICTURES.Caustics,
				Face = face,
				Color3 = rgb(190, 230, 236),
				StudsPerTileU = tile,
				StudsPerTileV = tile,
				Transparency = clear,
				Parent = target,
			})
		end
		light(caustics, Enum.NormalId.Top, 13, 0.84)
		light(caustics, Enum.NormalId.Top, 19, 0.88)
		light(top, Enum.NormalId.Top, 16, 0.76)
		light(top, Enum.NormalId.Bottom, 16, 0.76)
		light(top, Enum.NormalId.Bottom, 23, 0.84)
	end
	local waves = Skins.place("aquarium_water", at(0, SURFACE, 0), model)
	if waves then
		for _, inst in waves:GetDescendants() do
			if inst:IsA("BasePart") then
				inst.Color = rgb(58, 140, 170)
				inst.Material = Enum.Material.SmoothPlastic
				inst.Transparency = 0.62
				inst.Reflectance = 0.03
				inst.CastShadow = false
			end
		end
		top.Transparency = 1 -- картинки ряби на ней остаются видны
	end

	-- Ватерлиния: светлая полоска по стеклу и пена вдоль стенок.
	for _, side in
		{
			{ 0, -1, S.X },
			{ 0, 1, S.X },
			{ -1, 0, S.Z },
			{ 1, 0, S.Z },
		}
	do
		local along = side[3] - 0.7
		local frame = at(side[1] * (S.X / 2 - 0.36), SURFACE, side[2] * (S.Z / 2 - 0.36))
		-- Длинная сторона полоски идёт вдоль стенки, рваный край пены — к середине бака.
		if side[1] ~= 0 then
			frame *= CFrame.Angles(0, side[1] * math.pi / 2, 0)
		elseif side[2] < 0 then
			frame *= CFrame.Angles(0, math.pi, 0)
		end
		veil({
			Name = "Waterline",
			Size = Vector3.new(along, 0.2, 0.08),
			CFrame = frame,
			Color = rgb(150, 205, 215),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.55,
			Parent = model,
		})
		if PICTURES.Foam ~= "" then
			local foam = veil({
				Name = "Foam",
				Size = Vector3.new(along, 0.05, 1.5),
				CFrame = frame * CFrame.new(0, 0.1, -0.7),
				Transparency = 1,
				Parent = model,
			})
			for _, face in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
				Kit.create("Texture", {
					Name = "Foam",
					Texture = PICTURES.Foam,
					Face = face,
					StudsPerTileU = 6,
					StudsPerTileV = 1.5,
					Transparency = 0.55,
					Parent = foam,
				})
			end
		end
	end
end

-- Дно: плита, пологие невидимые откосы под намытым песком и пандус у входа.
local function buildFloor(model: Model, at: Place)
	local S = H.Aquarium.Size
	part({
		Name = "Sand",
		Size = Vector3.new(S.X, 0.4, S.Z),
		CFrame = at(0, FLOOR - 0.2, 0),
		Color = rgb(240, 220, 170),
		Material = Enum.Material.Sand,
		Parent = model,
	})
	if Aquariums.dunes() then
		step(model, "WedgePart", "Slope", Vector3.new(S.X, 1, 7), at(0, FLOOR + 0.5, S.Z / 2 - 3.5))
		for _, side in { -1, 1 } do
			step(
				model,
				"WedgePart",
				"Slope",
				Vector3.new(S.Z, 0.8, 6),
				at(side * (S.X / 2 - 3), FLOOR + 0.4, 0) * CFrame.Angles(0, side * math.pi / 2, 0)
			)
		end
	end
	local ramp = step(
		model,
		"WedgePart",
		"Ramp",
		Vector3.new(10, FLOOR, RAMP),
		at(0, FLOOR / 2, -S.Z / 2 - RAMP / 2)
	)
	ramp.Transparency = 0
	ramp.Material = Enum.Material.WoodPlanks
	ramp.Color = rgb(176, 124, 78)
	for _, side in { -1, 1 } do
		local edge = step(
			model,
			"WedgePart",
			"RampEdge",
			Vector3.new(0.7, FLOOR + 0.25, RAMP),
			at(side * 5.2, FLOOR / 2 + 0.125, -S.Z / 2 - RAMP / 2)
		)
		edge.Transparency = 0
		edge.Color = rgb(45, 55, 80)
		edge.Material = Enum.Material.Metal
	end
end

function Aquariums.build(folder: Instance, index: number, center: Vector3): Types.AquariumInfo
	local A = H.Aquarium
	local S = A.Size
	local model: Model = Kit.create("Model", { Name = "Aquarium" .. index, Parent = folder })
	-- Вход смотрит на пирс: локальная ось -Z направлена к центру гавани.
	local cf = CFrame.lookAt(center, Vector3.new(0, center.Y, 0))
	local function at(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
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
	buildFloor(model, at)

	-- Стенка из стекла: outer — лицо наружу, inner — внутрь бака.
	local function glass(
		name: string,
		size: Vector3,
		frame: CFrame,
		outer: any,
		inner: any,
		far: boolean
	)
		local pane = part({
			Name = name,
			Size = size,
			CFrame = frame,
			Color = rgb(206, 240, 255),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 0.89,
			Reflectance = 0.06,
			CastShadow = false,
			Parent = model,
		})
		local low = cf:PointToObjectSpace(frame.Position).Y - size.Y / 2
		if outer then
			glaze(pane, outer, low)
		end
		-- Дальние стенки синее: рыбы плывут на фоне воды, а не гавани за баком.
		glaze(pane, inner, low, if far then { 0.5, 0.14 } else { 0.9, 0.76 })
	end
	local Face = Enum.NormalId
	local wallY = 1.5 + S.Y / 2
	glass("GlassBack", Vector3.new(S.X, S.Y, t), at(0, wallY, S.Z / 2), nil, Face.Front, true)
	glass(
		"GlassLeft",
		Vector3.new(t, S.Y, S.Z),
		at(-S.X / 2, wallY, 0),
		Face.Left,
		Face.Right,
		true
	)
	glass(
		"GlassRight",
		Vector3.new(t, S.Y, S.Z),
		at(S.X / 2, wallY, 0),
		Face.Right,
		Face.Left,
		true
	)
	local side = (S.X - A.DoorWidth) / 2
	for _, sx in { -1, 1 } do
		glass(
			if sx < 0 then "GlassFrontL" else "GlassFrontR",
			Vector3.new(side, S.Y, t),
			at(sx * (A.DoorWidth / 2 + side / 2), wallY, -S.Z / 2),
			Face.Front,
			Face.Back,
			false
		)
	end
	local lintelH = S.Y - A.DoorHeight
	glass(
		"GlassLintel",
		Vector3.new(A.DoorWidth, lintelH, t),
		at(0, 1.5 + A.DoorHeight + lintelH / 2, -S.Z / 2),
		Face.Front,
		Face.Back,
		false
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
	for _, sx in { -1, 1 } do
		part({
			Name = "Sill",
			Size = Vector3.new(SILL, 1, 1.2),
			CFrame = at(sx * SILL_X, 2, -S.Z / 2),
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
			Color = rgb(20, 88, 120),
			Material = Enum.Material.Neon,
			Parent = model,
		})
	end
	part({
		Name = "DoorTrim",
		Size = Vector3.new(A.DoorWidth + 0.5, 0.5, 0.8),
		CFrame = at(0, 1.5 + A.DoorHeight, -S.Z / 2),
		Color = rgb(20, 88, 120),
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
	Kit.create("ProximityPrompt", {
		Name = "FishesPrompt",
		ActionText = "My Fish",
		ObjectText = "Aquarium",
		HoldDuration = 0,
		MaxActivationDistance = 13,
		RequiresLineOfSight = false,
		Enabled = false,
		Parent = field,
	})

	buildWater(model, at)
	dressAquarium(model, at)

	-- Дно: камни, кораллы и водоросли.
	local decor = { rgb(255, 120, 140), rgb(255, 170, 90), rgb(150, 110, 220), rgb(120, 125, 135) }
	for k = 1, if Skins.has("coral_branch") then 0 else 6 do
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
	Kit.nightLight(Kit.create("PointLight", {
		Color = rgb(110, 180, 230),
		Range = 30,
		Brightness = 0.35,
		Shadows = false,
		Parent = Kit.create("Attachment", {
			Name = "Glow",
			Position = Vector3.new(0, S.Y / 2, 0),
			Parent = model:FindFirstChild("Base"),
		}),
	}))

	-- Зона «внутри» — ровно объём воды: по ней работают эффекты под водой и рассадка рыб.
	local inside = part({
		Name = "Inside",
		Size = Vector3.new(S.X - 1.2, SURFACE - FLOOR, S.Z - 1.2),
		CFrame = at(0, (FLOOR + SURFACE) / 2, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	inside:SetAttribute("Aquarium", index)
	CollectionService:AddTag(inside, "AquariumInside") -- лучи, пузыри и рябь — Controllers/AquariumFx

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
	local sign = Kit.surfaceText(plate, Enum.NormalId.Front, "+$0/s")
	Kit.inked(sign, 5)
	sign.AnchorPoint = Vector2.new(0.5, 0.5)
	sign.Position = UDim2.fromScale(0.56, 0.5)
	sign.Size = UDim2.fromScale(0.72, 0.74)
	sign.TextColor3 = rgb(126, 255, 128)
	local coin = Kit.create("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.03, 0.5),
		Size = UDim2.fromScale(0.21, 0.84),
		BackgroundTransparency = 1,
		Image = "rbxassetid://102290259647555", -- монета из атласа значков (client/Ui)
		ImageRectOffset = Vector2.new(512, 768),
		ImageRectSize = Vector2.new(256, 256),
		ScaleType = Enum.ScaleType.Fit,
		Parent = sign.Parent,
	})
	sign:GetPropertyChangedSignal("Text"):Connect(function()
		coin.Visible = sign.Text ~= "FREE"
	end)
	Kit.create("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = sign.Parent })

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
		Kit.paint(stand, {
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

return Aquariums
