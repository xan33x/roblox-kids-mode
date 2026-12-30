--!strict
-- Сцена погружения: крючок висит на месте, а мимо вверх летят стены ущелья — так можно
-- «опуститься» на миллионы километров, не строя глубину. Живёт только у клиента, высоко над
-- картой, и показывается только на время катсцены (Controllers/Cast).
-- Модели — art/harbor/dive.py: у каждого биома две стены, два уступа с живностью, гнездо под
-- яйцо и достопримечательность вдали. Туман подменяет воду: даль тонет в цвете биома.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Ui)

local DiveScene = {}

local ORIGIN = Vector3.new(0, 2400, 0)
DiveScene.Origin = ORIGIN

local BAND = 34 -- высота одного яруса стен
local BANDS = 7
local TOP = ORIGIN.Y + BAND * 3
local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Вид биома: цвет воды и где он всё закрывает, рассеянный свет, солнце, лучи сверху, фонарь у
-- крючка (в темноте он показывает грани скал) и частицы в воде.
type Mood = {
	fog: Color3,
	near: number,
	far: number,
	ambient: Color3,
	sun: number,
	rays: number,
	lamp: Color3,
	power: number,
	motes: Color3,
	fall: number, -- частицы: плюс — всплывают, минус — падают
}
local MOODS: { Mood } = {
	{
		fog = rgb(40, 150, 200),
		near = 34,
		far = 150,
		ambient = rgb(108, 136, 148),
		sun = 1.7,
		rays = 0.6,
		lamp = rgb(255, 244, 214),
		power = 0.2,
		motes = rgb(236, 250, 255),
		fall = 1.5,
	},
	{
		fog = rgb(14, 112, 146),
		near = 26,
		far = 118,
		ambient = rgb(104, 126, 138),
		sun = 1.6,
		rays = 0.45,
		lamp = rgb(255, 236, 214),
		power = 0.25,
		motes = rgb(255, 224, 236),
		fall = 1.2,
	},
	{
		fog = rgb(18, 72, 54),
		near = 22,
		far = 122,
		ambient = rgb(92, 116, 92),
		sun = 1.4,
		rays = 0.32,
		lamp = rgb(236, 255, 190),
		power = 0.4,
		motes = rgb(214, 255, 120),
		fall = 0.8,
	},
	{
		fog = rgb(6, 20, 60),
		near = 24,
		far = 130,
		ambient = rgb(74, 88, 142),
		sun = 0.7,
		rays = 0.05,
		lamp = rgb(170, 214, 255),
		power = 0.7,
		motes = rgb(110, 236, 255),
		fall = 0.6,
	},
	{
		fog = rgb(40, 104, 168),
		near = 26,
		far = 130,
		ambient = rgb(100, 128, 166),
		sun = 1.2,
		rays = 0.16,
		lamp = rgb(222, 244, 255),
		power = 0.25,
		motes = rgb(255, 255, 255),
		fall = -2.4,
	},
	{
		fog = rgb(44, 10, 8),
		near = 24,
		far = 140,
		ambient = rgb(128, 88, 82),
		sun = 0.9,
		rays = 0,
		lamp = rgb(255, 190, 140),
		power = 0.8,
		motes = rgb(255, 146, 44),
		fall = 4,
	},
	{ -- город греется в золотом свету, будто над ним своё солнце
		fog = rgb(16, 104, 100),
		near = 26,
		far = 146,
		ambient = rgb(128, 146, 128),
		sun = 1.7,
		rays = 0.5,
		lamp = rgb(255, 232, 176),
		power = 0.6,
		motes = rgb(255, 222, 120),
		fall = 0.9,
	},
}

-- Свечение моделей (сетка Glow): лава, грибы, жилы. Нет в списке — светить нечему.
local GLOW: { [string]: Color3 } = {
	dive_cliff_mangrove_a = rgb(120, 190, 48),
	dive_cliff_mangrove_b = rgb(110, 255, 160),
	dive_shelf_mangrove_a = rgb(120, 190, 48),
	dive_shelf_mangrove_b = rgb(255, 206, 84),
	dive_nest_mangrove = rgb(92, 158, 38),
	dive_land_mangrove = rgb(110, 255, 140),
	dive_cliff_ocean_a = rgb(50, 214, 255),
	dive_cliff_ocean_b = rgb(176, 92, 255),
	dive_shelf_ocean_a = rgb(255, 84, 206),
	dive_shelf_ocean_b = rgb(70, 255, 216),
	dive_nest_ocean = rgb(58, 224, 255),
	dive_land_ocean = rgb(140, 110, 255),
	dive_shelf_frozen_a = rgb(140, 232, 255),
	dive_nest_frozen = rgb(140, 232, 255),
	dive_land_frozen = rgb(110, 214, 255),
}
-- Город светится бирюзой, а часы, рынок и врата — тёплым золотом.
for _, name in
	{
		"cliff_%s_a",
		"shelf_%s_a",
		"shelf_%s_b",
		"spur_%s_3",
		"nest_%s",
		"nest_%s_1",
		"nest_%s_3",
		"land_%s",
		"land_%s_3",
	}
do
	GLOW["dive_" .. string.format(name, "atlantis")] = rgb(52, 240, 186)
end
for _, name in { "cliff_%s_b", "spur_%s_1", "spur_%s_2", "land_%s_1" } do
	GLOW["dive_" .. string.format(name, "atlantis")] = rgb(255, 196, 84)
end
local LAVA = rgb(255, 98, 20)

-- Кто плавает в кадре: стайка, её размер и один крупный житель вдали.
local FISH: { { shoal: { string }, size: number, giant: string, big: number } } = {
	{ shoal = { "sardine", "anchovy" }, size = 2.3, giant = "sea_turtle", big = 8 },
	{
		shoal = { "clownfish", "angelfish", "damselfish" },
		size = 2.6,
		giant = "manta_ray",
		big = 13,
	},
	{ shoal = { "perch", "piranha", "archerfish" }, size = 2.6, giant = "electric_eel", big = 12 },
	{ shoal = { "herring", "squid" }, size = 2.6, giant = "hammerhead", big = 16 },
	{ shoal = { "ice_cod", "arctic_char" }, size = 2.6, giant = "beluga", big = 14 },
	{ shoal = { "ember_guppy", "blaze_barracuda" }, size = 2.8, giant = "lava_turtle", big = 9 },
	{
		shoal = { "marble_minnow", "mosaic_guppy", "coin_fish" },
		size = 2.6,
		giant = "golden_dolphin",
		big = 13,
	},
}

local root = Instance.new("Folder")
root.Name = "DiveScene"

local rng = Random.new()
local clock = 0

local function piece(parent: Instance, props: { [string]: any }): BasePart
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = parent
	return Ui.new("Part", props)
end

-- Модели ------------------------------------------------------------------------------------

-- Сетки, которые светятся: они слегка «дышат» (DiveScene.step).
type Light = { part: BasePart, color: Color3, phase: number }

local function put(
	name: string,
	frame: CFrame,
	parent: Instance,
	scale: number?,
	lights: { Light }?
): Model?
	local model = Skins.place(name, frame, parent, scale)
	if not model then
		return nil
	end
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CastShadow = false
			if inst.Name == "Glow" then
				for _, child in inst:GetChildren() do
					child:Destroy() -- карта цвета закрыла бы неон
				end
				local color = GLOW[name] or LAVA
				inst.Material = M.Neon
				inst.Color = color
				if lights then
					table.insert(
						lights,
						{ part = inst, color = color, phase = rng:NextNumber(0, 6) }
					)
				end
			end
		end
	end
	return model
end

local function yaw(x: number, y: number, z: number, turn: number): CFrame
	return CFrame.new(x, y, z) * CFrame.Angles(0, turn, 0)
end

-- Ярусы: по две стены с каждой стороны, уступы и дальняя стена. Стены стоят лицом к крючку.
type Band = { model: Model, zone: number, y: number }
local pool: { { Model } } = {}
for i = 1, #MOODS do
	pool[i] = {}
end
local built = 0

local function buildBand(zone: number): Model
	local id = Config.Zones[zone].id
	local model = Instance.new("Model")
	model.Name = "Band" .. zone
	built += 1
	local odd = built % 2 == 1
	for side = -1, 1, 2 do
		local v = if (side == 1) == odd then "a" else "b"
		local w = if v == "a" then "b" else "a"
		put(`dive_cliff_{id}_{v}`, yaw(side * 41, 0, 6, -side * 1.42), model)
		put(`dive_cliff_{id}_{w}`, yaw(side * 34, 6, -34, -side * 0.95), model)
		-- Уступ — то у ближней стены, то у дальней.
		local close = (side == 1) == odd
		put(
			`dive_shelf_{id}_{v}`,
			if close
				then yaw(side * 35, rng:NextNumber(-8, 2), -4, -side * 1.05)
				else yaw(side * 29, rng:NextNumber(4, 12), -31, -side * 0.8),
			model,
			if close then 1.1 else 1.3
		)
	end
	-- Дальняя стена почти вся в тумане: через ярус, а на рифе, где туман ближе, её не видно совсем.
	if odd and zone ~= 2 then
		put(`dive_cliff_{id}_a`, CFrame.new(0, 3, -92), model, 1.5)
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
	band.model:PivotTo(CFrame.new(ORIGIN.X, band.y, ORIGIN.Z))
end

local function swap(band: Band, zone: number)
	putBack(band)
	band.zone = zone
	band.model = take(zone)
	band.model.Parent = root
	placeBand(band)
end

-- Достопримечательность: у последнего биома она стоит за гнездом (DiveScene.nest), мимо
-- остальных крючок пролетает один раз.
local function landmark(
	zone: number,
	parent: Instance,
	frame: CFrame,
	scale: number,
	lights: { Light }?
)
	put("dive_land_" .. Config.Zones[zone].id, frame, parent, scale, lights)
	if zone == 1 then
		-- Терраса мелководья держит обломок корабля и клад.
		put(
			"tank_wreck",
			frame * yaw(0.6 * scale, 0.1, 6.6 * scale, math.pi + 0.35),
			parent,
			1.75 * scale
		)
	end
end

local preparing = false -- идёт заброс: заготовленные модели не убирать
local goal = 1 -- биом, где крючок остановится
local lands: { [number]: Model } = {}
local passing: { model: Model, y: number }? = nil

local function pass(zone: number, y: number)
	if passing then
		passing.model.Parent = nil
		passing = nil
	end
	if zone >= goal then
		return
	end
	local model = lands[zone]
	if not model then
		model = Instance.new("Model")
		model.Name = "Land" .. zone
		landmark(zone, model, CFrame.new(0, 0, -66), 1.15)
		model.WorldPivot = CFrame.new()
		lands[zone] = model
	end
	model.Parent = root
	passing = { model = model, y = y }
end

-- Гнездо ------------------------------------------------------------------------------------

export type Nest = {
	place: (y: number) -> (), -- верх уступа на столько студов ниже поплавка (y < 0)
	puff: () -> (), -- яйцо сорвали: облако песка и пузыри
	destroy: () -> (),
}

local glowing: { Light } = {}
-- rest — где стоит модель относительно корня растения, пока оно не качается.
type Sway = { model: Model, frame: CFrame, rest: CFrame, phase: number, power: number }
local swaying: { Sway } = {}

local DUST = {
	rgb(250, 224, 168),
	rgb(250, 224, 168),
	rgb(214, 206, 150),
	rgb(120, 112, 140),
	rgb(255, 255, 255),
	rgb(110, 96, 100),
}

-- Дно, где лежит яйцо: верх y = 0, яйцо в середине. За ним — достопримечательность биома.
function DiveScene.nest(zone: number): Nest
	local model = Instance.new("Model")
	model.Name = "Nest"
	table.clear(glowing)
	table.clear(swaying)
	put("dive_nest_" .. Config.Zones[zone].id, CFrame.new(), model, 1, glowing)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Glow" then
			part.CastShadow = true
		end
	end
	landmark(zone, model, CFrame.new(15, -7, -58) * CFrame.Angles(0, -0.22, 0), 1.1, glowing)

	-- Живое вокруг яйца качается в воде.
	local function plant(name: string, x: number, z: number, scale: number, power: number)
		local frame = yaw(x, -0.5, z, x * 0.7)
		local made = put(name, frame, model, scale)
		if made then
			table.insert(swaying, {
				model = made,
				frame = frame,
				rest = frame:Inverse() * made:GetPivot(),
				phase = x,
				power = power,
			})
		end
	end
	if zone == 1 then
		put("tank_chest", yaw(7.8, -0.35, 2, math.pi + 0.45), model, 1.05)
		for _, at in
			{ { -5.8, -7.2, 1.15 }, { -9.4, -5.2, 1.5 }, { 12.4, -3, 1.05 }, { -12.4, -1.6, 1.2 } }
		do
			plant("kelp", at[1], at[2], at[3], 0.07)
		end
	elseif zone == 2 then
		put("tank_clam", yaw(8.4, -0.5, 1.4, math.pi + 0.5), model, 1)
		plant("anemone", -6.8, 3.4, 1.5, 0.06)
		plant("sea_fan", 3.6, -6.4, 1.5, 0.05)
	elseif zone == 3 then
		for _, at in { { -8.4, -5.4, 1.7 }, { -12, -2.4, 1.5 }, { 12.6, -3, 1.3 } } do
			plant("kelp", at[1], at[2], at[3], 0.09)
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
		Color = ColorSequence.new(DUST[zone]),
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
		Brightness = 0.7,
		Shadows = false,
		Parent = fx,
	})
	-- По бокам из-под камней цепочками идут пузыри, а в разломе — искры.
	for side = -1, 1, 2 do
		local vent = piece(model, {
			Name = "Vent",
			Size = Vector3.new(0.6, 0.2, 0.6),
			Position = Vector3.new(side * 8.4, 0, -2.4),
			Transparency = 1,
		})
		Ui.new("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Rate = 7,
			Lifetime = NumberRange.new(2, 3.2),
			Speed = NumberRange.new(4, 6.5),
			SpreadAngle = Vector2.new(9, 9),
			Color = ColorSequence.new(MOODS[zone].motes),
			LightEmission = if zone >= 4 then 1 else 0.6,
			Size = NumberSequence.new(0.35, 0.6),
			Transparency = NumberSequence.new(0.2, 1),
			Parent = vent,
		})
	end
	model.WorldPivot = CFrame.new()
	return {
		place = function(y: number)
			local base = CFrame.new(ORIGIN + Vector3.new(0, y, 0))
			model:PivotTo(base)
			for _, s in swaying do
				local a = math.sin(clock * 1.5 + s.phase) * s.power
				local b = math.cos(clock * 1.1 + s.phase * 2) * s.power * 0.7
				s.model:PivotTo(base * s.frame * CFrame.Angles(b, 0, a) * s.rest)
			end
			if not model.Parent then
				model.Parent = root
			end
		end,
		puff = function()
			sand:Emit(34)
			foam:Emit(46)
		end,
		destroy = function()
			table.clear(glowing)
			table.clear(swaying)
			model:Destroy()
		end,
	}
end

-- Рыбы, пузыри, лучи --------------------------------------------------------------------------

type Swimmer = {
	model: Model,
	rig: FishModel.Rig,
	dir: number,
	x: number,
	y: number,
	z: number,
	speed: number,
	wide: number, -- на каком удалении от середины рыба разворачивается
	rest: number?, -- на какую высоту возвращается, когда крючок завис: крупную рыбу видно у гнезда
}
local shoals: { [number]: { Swimmer } } = {}
local shown = 0 -- чья стайка сейчас в воде

local bubbles: ParticleEmitter
local rush: ParticleEmitter
local falling = false -- мир едет вниз: тянем наверх
local motes: ParticleEmitter
local lamp: PointLight
local rays: { Beam } = {}
local holder: BasePart
local streams: BasePart -- пузыри и полосы скорости: наверх льются сверху, вниз — снизу
local ready = false

local function buildShoal(zone: number)
	if shoals[zone] then
		return
	end
	local list: { Swimmer } = {}
	shoals[zone] = list
	local kind = FISH[zone]
	local function add(
		id: string,
		size: number,
		z: number,
		y: number,
		speed: number,
		wide: number,
		rest: number?
	)
		if not FishModel.has(id) then
			return
		end
		local model = FishModel.create(id, size)
		table.insert(list, {
			model = model,
			rig = FishModel.rig(model),
			dir = if #list % 2 == 0 then 1 else -1,
			x = rng:NextNumber(-wide, wide),
			y = y,
			z = z,
			speed = speed,
			wide = wide,
			rest = rest,
		})
	end
	for i = 1, 9 do
		local id = kind.shoal[(i - 1) // 3 % #kind.shoal + 1]
		add(
			id,
			kind.size * rng:NextNumber(0.8, 1.3),
			rng:NextNumber(-34, -9),
			rng:NextNumber(-40, 40),
			rng:NextNumber(5, 10),
			34
		)
	end
	add(kind.giant, kind.big, -46, 4, 6, 40, 5)
end

local function school(zone: number)
	if shown == zone then
		return
	end
	for _, s in shoals[shown] or {} do
		s.model.Parent = nil
	end
	buildShoal(zone)
	shown = zone
	for _, s in shoals[zone] do
		s.model.Parent = root
	end
end

local function build()
	if ready then
		return
	end
	ready = true
	holder = piece(root, {
		Name = "Fx",
		Size = Vector3.new(60, 1, 44),
		Position = ORIGIN - Vector3.new(0, 34, 0),
		Transparency = 1,
	})
	streams = piece(root, {
		Name = "Streams",
		Size = holder.Size,
		Position = holder.Position,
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
		Parent = streams,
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
		Parent = streams,
	})
	-- Взвесь в воде: планктон, снег или искры — по биому.
	local cloud = piece(root, {
		Name = "Motes",
		Size = Vector3.new(70, 46, 50),
		Position = ORIGIN + Vector3.new(0, -4, -8),
		Transparency = 1,
	})
	motes = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Rate = 30,
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(0.2, 1),
		SpreadAngle = Vector2.new(180, 180),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		LightEmission = 0.9,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.34),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = NumberSequence.new(0.25),
		Parent = cloud,
	})
	-- Фонарь чуть перед крючком: в тёмных биомах без него скалы сливаются.
	lamp = Ui.new("PointLight", {
		Range = 60,
		Shadows = false,
		Parent = piece(root, {
			Name = "Lamp",
			Size = Vector3.one * 0.2,
			Position = ORIGIN + Vector3.new(3, 5, 12),
			Transparency = 1,
		}),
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
	for i = 1, 7 do
		local x = (i - 4) * 14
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
end

-- Показ -----------------------------------------------------------------------------------------

type Saved = { [string]: any }
local saved: Saved? = nil
local atmosphere: Atmosphere? = nil
local grade: { effect: ColorCorrectionEffect, tint: Color3, warm: number }? = nil
-- Свет сцены не зависит от времени суток на берегу: всё это возвращается в hide.
local LIGHT = {
	"FogColor",
	"FogStart",
	"FogEnd",
	"Ambient",
	"OutdoorAmbient",
	"Brightness",
	"ExposureCompensation",
	"ColorShift_Top",
	"ClockTime",
	"GeographicLatitude",
	"EnvironmentDiffuseScale",
	"EnvironmentSpecularScale",
}

-- Файлы моделей и картинок Roblox готовит к показу, только когда деталь стоит в мире: в запасе
-- вне мира они не грузятся, и на первом погружении скалы проявлялись бы на глазах. Поэтому по
-- одной копии каждой модели биома заранее ставим глубоко под гавань, откуда их не видно.
local STASH = Vector3.new(0, -420, -60)
local PIECES = { "cliff_%s_a", "cliff_%s_b", "shelf_%s_a", "shelf_%s_b", "nest_%s", "land_%s" }
local stash: { [number]: Model } = {}

local function warmUp(zone: number)
	if stash[zone] then
		return
	end
	local model = Instance.new("Model")
	model.Name = "DiveStash" .. zone
	stash[zone] = model
	for i, piece_ in PIECES do
		local name = "dive_" .. string.format(piece_, Config.Zones[zone].id)
		put(name, CFrame.new(STASH + Vector3.new(i * 45 - 160, 0, zone * 45 - 160)), model)
	end
	model.Parent = workspace
end

local function coolDown()
	for zone, model in stash do
		model:Destroy()
		stash[zone] = nil
	end
end

-- Готовит биомы, до которых игрок уже достаёт: при входе и когда открылся новый. Копии стоят
-- несколько секунд и убираются.
function DiveScene.warm(deepest: number)
	for zone = 1, math.min(deepest, #MOODS) do
		warmUp(zone)
		task.wait(1)
	end
	task.wait(12)
	if not saved and not preparing then
		coolDown()
	end
end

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
	Lighting:SetAttribute("Dive", true) -- Controllers/DayNight пока не трогает свет
	-- Atmosphere отключает обычный туман, поэтому на время сцены её убираем.
	atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Parent = nil
	end
	-- Ночной или закатный тон гавани под водой не нужен: ставим дневной.
	for _, inst in Lighting:GetChildren() do
		if inst:IsA("ColorCorrectionEffect") and inst:GetAttribute("Harbor") then
			grade = { effect = inst, tint = inst.TintColor, warm = inst.Saturation }
			inst.TintColor, inst.Saturation = rgb(255, 249, 240), 0.2
		end
	end
	Lighting.ExposureCompensation = 0
	Lighting.ColorShift_Top = Color3.new()
	Lighting.ClockTime = 12.6
	Lighting.GeographicLatitude = 38 -- солнце из-за камеры: лица скал освещены
	Lighting.EnvironmentDiffuseScale = 0.25
	Lighting.EnvironmentSpecularScale = 0.5
	for i = 1, BANDS do
		local band = { model = take(1), zone = 1, y = TOP - (i - 1) * BAND }
		band.model.Parent = root
		placeBand(band)
		bands[i] = band
	end
	pass(1, ORIGIN.Y - 34)
	school(1)
	root.Parent = workspace
	DiveScene.mood(1, 1)
end

function DiveScene.hide()
	root.Parent = nil
	for _, band in bands do
		putBack(band)
	end
	table.clear(bands)
	pass(math.huge, 0)
	preparing = false
	coolDown()
	local keep = saved
	if keep then
		for name, value in keep do
			(Lighting :: any)[name] = value
		end
		saved = nil
		Lighting:SetAttribute("Dive", nil)
	end
	if grade then
		grade.effect.TintColor, grade.effect.Saturation = grade.tint, grade.warm
		grade = nil
	end
	if atmosphere then
		atmosphere.Parent = Lighting
		atmosphere = nil
	end
end

-- Заранее строит ярусы биомов, через которые пройдёт крючок: по одному за кадр, без рывков.
function DiveScene.prepare(deepest: number)
	goal = deepest
	preparing = true
	for zone = deepest, 1, -1 do
		warmUp(zone)
	end
	for zone = 1, deepest do
		while #pool[zone] < (if zone == 1 or zone == deepest then BANDS else 5) and not saved do
			table.insert(pool[zone], buildBand(zone))
			task.wait()
		end
		buildShoal(zone)
		task.wait()
	end
end

-- Граница биома: всё, что ниже крючка, сразу становится новым биомом (вспышка это прячет).
function DiveScene.cross(zone: number)
	-- На последней границе крючок уже почти стоит: новые ярусы сами не подъедут, меняем все.
	local limit = if zone >= goal then math.huge else ORIGIN.Y - BAND * 0.4
	for _, band in bands do
		if band.zone ~= zone and band.y < limit then
			swap(band, zone)
		end
	end
	pass(zone, ORIGIN.Y - 62)
	school(zone)
end

-- То же на пути наверх: новый биом приходит сверху, старый остаётся под яйцом.
function DiveScene.rise(zone: number)
	for _, band in bands do
		if band.zone ~= zone and band.y > ORIGIN.Y + BAND * 0.4 then
			swap(band, zone)
		end
	end
	pass(zone, ORIGIN.Y + 62)
	school(zone)
end

-- Свет и туман биома; k — доля перехода за этот кадр.
function DiveScene.mood(zone: number, k: number)
	local mood = MOODS[math.clamp(zone, 1, #MOODS)]
	Lighting.FogColor = Lighting.FogColor:Lerp(mood.fog, k)
	Lighting.FogStart += (mood.near - Lighting.FogStart) * k
	Lighting.FogEnd += (mood.far - Lighting.FogEnd) * k
	Lighting.Ambient = Lighting.Ambient:Lerp(mood.ambient, k)
	Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(mood.ambient, k)
	Lighting.Brightness += (mood.sun - Lighting.Brightness) * k
	lamp.Color = lamp.Color:Lerp(mood.lamp, k)
	lamp.Brightness += (mood.power - lamp.Brightness) * k
	motes.Color = ColorSequence.new(mood.motes)
	motes.Acceleration = Vector3.new(0, mood.fall, 0)
	for _, ray in rays do
		local now = 1 - ray.Transparency.Keypoints[1].Value
		local value = 1 - (now + (mood.rays * 0.5 - now) * k)
		ray.Transparency = NumberSequence.new(value, 1)
		ray.Enabled = value < 0.99
	end
end

-- Кадр: speed — студов в секунду вверх мимо крючка, zone — биом, из которого берутся новые ярусы.
function DiveScene.step(dt: number, speed: number, zone: number, t: number)
	clock = t
	local span = BAND * BANDS
	local moved = math.abs(speed) > 0.01
	for _, band in bands do
		if not moved then
			break
		end
		band.y += speed * dt
		if speed < 0 and band.y < TOP + BAND - span then
			band.y += span -- тянем наверх: ярусы идут вниз и появляются сверху
			if band.zone ~= zone then
				swap(band, zone)
			end
		elseif speed >= 0 and band.y > TOP + BAND then
			band.y -= span
			if band.zone ~= zone then
				swap(band, zone)
			end
		end
		placeBand(band)
	end
	if passing then
		passing.y += speed * dt
		if math.abs(passing.y - ORIGIN.Y) > 150 then
			passing.model.Parent = nil
			passing = nil
		else
			passing.model:PivotTo(CFrame.new(ORIGIN.X, passing.y, ORIGIN.Z))
		end
	end
	for _, s in shoals[shown] or {} do
		s.x += s.dir * s.speed * dt
		s.y += speed * dt * 0.8
		if s.rest and math.abs(speed) < 40 then
			s.y += (s.rest - s.y) * (1 - math.exp(-1.6 * dt))
		end
		if s.x * s.dir > s.wide then
			s.dir = -s.dir
		end
		if s.y > 55 then
			s.y -= 110
		elseif s.y < -55 then
			s.y += 110
		end
		local at = ORIGIN + Vector3.new(s.x, s.y + math.sin(t + s.z) * 0.8, s.z)
		s.model:PivotTo(CFrame.lookAt(at, at + Vector3.new(s.dir, 0.05, 0.12)))
		FishModel.animate(s.rig, t + s.speed)
	end
	-- Свечение «дышит»: медленно, без мигания.
	for _, light in glowing do
		local k = 0.86 + 0.14 * math.sin(t * 2 + light.phase)
		light.part.Color = Color3.new(light.color.R * k, light.color.G * k, light.color.B * k)
	end
	local fast = math.clamp(math.abs(speed) / 200, 0, 1)
	bubbles.Rate = 8 + 46 * fast
	bubbles.Color =
		ColorSequence.new(if zone == #Config.Zones then rgb(255, 150, 60) else rgb(225, 245, 255))
	-- Вниз полосы бегут вверх мимо крючка, на пути наверх — вниз мимо яйца.
	local down = speed < 0
	if down ~= falling then
		falling = down
		streams.Position = ORIGIN + Vector3.new(0, if down then 34 else -34, 0)
		rush.EmissionDirection = if down then Enum.NormalId.Bottom else Enum.NormalId.Top
		bubbles.EmissionDirection = rush.EmissionDirection
		bubbles.Speed = if down then NumberRange.new(60, 100) else NumberRange.new(40, 70)
	end
	rush.Rate = 34 * fast
end

return DiveScene
