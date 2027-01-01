--!strict
-- Сцена погружения: крючок висит на месте, а мимо вверх летят стены ущелья — так можно
-- «опуститься» на миллионы километров, не строя глубину. Живёт только у клиента, высоко над
-- картой, и показывается только на время катсцены (Controllers/Cast).
-- Каждый биом делится на три секции (client/DiveMoods): у каждой своя вода, свои уступы с живностью,
-- своё гнездо под яйцо, достопримечательность и житель вдали. Где и когда сменится секция, известно
-- заранее (route), поэтому навстречу крючку успевают выехать ворота (client/DiveGate), и новый мир
-- начинается ровно за ними.
-- В первых двух биомах на полках лежат находки (client/DiveFinds), а живность плавает по расписанию
-- (client/DiveActors). Модели — art/harbor/reefs.py, nests.py, finds.py, остальных — dive.py и depths.py. Туман подменяет воду: даль тонет в цвете секции.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DiveActors = require(script.Parent.DiveActors)
local DiveFinds = require(script.Parent.DiveFinds)
local DiveGate = require(script.Parent.DiveGate)
local DiveMoods = require(script.Parent.DiveMoods)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Sprites = require(script.Parent.Sprites)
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
	dive_shelf_ocean_a = rgb(255, 120, 232),
	dive_shelf_ocean_b = rgb(70, 255, 216),
	dive_nest_ocean = rgb(58, 224, 255),
	dive_land_ocean = rgb(140, 110, 255),
	dive_shelf_frozen_a = rgb(140, 232, 255),
	dive_nest_frozen = rgb(140, 232, 255),
	dive_land_frozen = rgb(110, 214, 255),
	-- Гнёзда мелководья и рифа (art/harbor/nests.py): у каждого свой свет.
	dive_nest_pier_1 = rgb(255, 214, 120),
	dive_nest_pier = rgb(255, 236, 150),
	dive_nest_pier_3 = rgb(255, 206, 90),
	dive_nest_reef_1 = rgb(255, 190, 240),
	dive_nest_reef = rgb(150, 255, 236),
	dive_nest_reef_3 = rgb(90, 250, 255),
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

-- Кто ходит стайкой и какого размера. Крупные жители вдали — в DiveMoods, свой у каждой секции.
local FISH: { { shoal: { string }, size: number } } = {
	{ shoal = { "sardine", "anchovy" }, size = 2.3 },
	{ shoal = { "clownfish", "angelfish", "damselfish" }, size = 2.6 },
	{ shoal = { "perch", "piranha", "archerfish" }, size = 2.6 },
	{ shoal = { "herring", "squid" }, size = 2.6 },
	{ shoal = { "ice_cod", "arctic_char" }, size = 2.6 },
	{ shoal = { "ember_guppy", "blaze_barracuda" }, size = 2.8 },
	{ shoal = { "marble_minnow", "mosaic_guppy", "coin_fish" }, size = 2.6 },
}

local root = Instance.new("Folder")
root.Name = "DiveScene"

local rng = Random.new()
local clock = 0
local falling = false -- мир едет вниз: тянем наверх

-- Модели секций (dive_spur_reef_3): цвет свечения один на биом.
local function shine(name: string): Color3?
	local id = string.match(name, "^dive_%a+_(%a+)_%d$")
	for i, zone in Config.Zones do
		if zone.id == id then
			return DiveMoods.theme(i).glow
		end
	end
	return nil
end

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
				local color = GLOW[name] or shine(name) or LAVA
				-- Шляпки грибов большие: в неоне они плоские пятна, а так видна форма.
				inst.Material = if name == "dive_shelf_ocean_a" then M.SmoothPlastic else M.Neon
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

-- Ярусы: по две стены с каждой стороны, дальняя стена и убранство секции — уступы и отроги. Стены
-- стоят лицом к крючку. Убранство всех трёх секций собрано заранее, в ярусе стоит только своё.
-- spot — полка под находку (DiveFinds): вещь на ней каждый раз новая.
type Band = {
	model: Model,
	decor: { Model },
	spot: CFrame?,
	find: DiveFinds.Find?,
	zone: number,
	section: number,
	y: number,
}
type Built = { model: Model, decor: { Model }, spot: CFrame? }
local pool: { { Built } } = {}
for i = 1, #Config.Zones do
	pool[i] = {}
end
local built = 0
local SHELVES = { "c", "a", "d", "b" }
local PERCH = { x = 31, y = 10, z = -15, turn = 0.9, scale = 1.35 }

local function buildBand(zone: number): Built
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
	end
	-- Дальняя стена почти вся в тумане: через ярус, а на рифе, где туман ближе, её не видно совсем.
	if odd and zone ~= 2 then
		put(`dive_cliff_{id}_a`, CFrame.new(0, 3, -92), model, 1.5)
	end
	local near = if odd then 1 else -1 -- с какой стороны уступ ближе
	-- Напротив уступа — полка с находкой.
	local spot: CFrame? = nil
	if Skins.has(`dive_perch_{id}`) then
		local at = yaw(-near * PERCH.x, PERCH.y + rng:NextNumber(-1, 1), PERCH.z, near * PERCH.turn)
		put(`dive_perch_{id}`, at, model, PERCH.scale)
		spot = at * CFrame.new(0, 0.1, 4.2 * PERCH.scale)
	end
	model.WorldPivot = CFrame.new()

	-- Четыре разных уступа по кругу: у соседних ярусов они не совпадают.
	local kinds = if Skins.has(`dive_shelf_{id}_d`) then SHELVES else { "a", "b" }
	local turnOf = built
	local decor: { Model } = {}
	for section = 1, 3 do
		local set = Instance.new("Model")
		set.Name = "Decor" .. section
		local function shelf(side: number, close: boolean, scale: number)
			turnOf += 1
			put(
				`dive_shelf_{id}_{if #kinds > 2
					then kinds[turnOf % #kinds + 1]
					elseif close then "a"
					else "b"}`,
				if close
					then yaw(side * 35, rng:NextNumber(-8, 0), -4, -side * 1.05)
					else yaw(side * 29, rng:NextNumber(4, 12), -31, -side * 0.8),
				set,
				scale
			)
		end
		-- Начало — почти голые скалы, середина — как было, конец — тесно от живности.
		shelf(near, true, if section == 1 then 0.95 else 1.1)
		if section > 1 then
			shelf(-near, false, 1.3)
		end
		if section == 3 then
			put(
				`dive_shelf_{id}_{kinds[turnOf % #kinds + 1]}`,
				yaw(near * 27, rng:NextNumber(12, 18), -40, -near * 0.7),
				set,
				1.2
			)
		end
		-- Ниже −11 лава и завитки сияния третьих секций задевают уступ соседнего яруса.
		local spur = `dive_spur_{id}_{section}`
		put(spur, yaw(-near * 34, rng:NextNumber(-11, -6), -3, near * 1.05), set, 1.05)
		put(spur, yaw(near * 25, rng:NextNumber(-10, -2), -38, -near * 0.6), set, 1.35)
		set.WorldPivot = CFrame.new()
		decor[section] = set
	end
	return { model = model, decor = decor, spot = spot }
end

local bands: { Band } = {}

-- Граница секций на пути крючка: на какой секунде и что за ней.
type Stop = { at: number, zone: number, section: number, big: boolean }
-- Какие ярусы ещё переодеть: по одному за кадр, ближние первыми.
local waiting: { [Band]: Stop } = {}

local function take(zone: number): Built
	local free = table.remove(pool[zone])
	return free or buildBand(zone)
end

-- Кладёт на полку следующую вещь; прежняя уходит в запас.
local function dropFind(band: Band)
	if band.find then
		band.find.free()
		band.find = nil
	end
end
local function layFind(band: Band)
	dropFind(band)
	if band.spot then
		band.find = DiveFinds.draw(root)
	end
end

local function putBack(band: Band)
	dropFind(band)
	band.decor[band.section].Parent = nil
	band.model.Parent = nil
	table.insert(pool[band.zone], { model = band.model, decor = band.decor, spot = band.spot })
end

local function placeBand(band: Band)
	band.model:PivotTo(CFrame.new(ORIGIN.X, band.y, ORIGIN.Z))
end

local function dressBand(band: Band, section: number)
	band.decor[band.section].Parent = nil
	band.section = section
	local set = band.decor[section]
	set:PivotTo(band.model:GetPivot())
	set.Parent = band.model
end

local function swap(band: Band, zone: number, section: number)
	if band.zone == zone then
		if band.section ~= section then
			dressBand(band, section)
		end
		return
	end
	putBack(band)
	local fresh = take(zone)
	band.zone, band.model, band.decor, band.spot = zone, fresh.model, fresh.decor, fresh.spot
	placeBand(band)
	layFind(band)
	dressBand(band, section)
	band.model.Parent = root
end

-- Ярус уехал за край и встаёт с другой стороны: на полке уже новая находка.
local function recycle(band: Band, zone: number, section: number)
	waiting[band] = nil
	if band.zone == zone then
		layFind(band)
	end
	swap(band, zone, section)
end

-- Модель секции, если она уже есть в игре: гнездо, достопримечательность. Середина биома — прежняя.
local function sectioned(kind: string, zone: number, section: number): (string, boolean)
	local base = `dive_{kind}_{Config.Zones[zone].id}`
	local own = `{base}_{section}`
	if section ~= 2 and Skins.has(own) then
		return own, true
	end
	return base, false
end

-- Достопримечательность: у последней секции она стоит за гнездом (DiveScene.nest), мимо
-- остальных крючок пролетает один раз.
local function landmark(
	zone: number,
	section: number,
	parent: Instance,
	frame: CFrame,
	scale: number,
	lights: { Light }?
)
	local name, own = sectioned("land", zone, section)
	put(name, frame, parent, scale, lights)
	if zone == 1 and not own then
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
local goal, goalSection = 1, 1 -- где крючок остановится
local lands: { [number]: Model } = {}
local passing: { model: Model, y: number }? = nil

local function buildLand(zone: number, section: number): Model
	local key = zone * 10 + section
	local model = lands[key]
	if not model then
		model = Instance.new("Model")
		model.Name = "Land" .. key
		-- То слева, то справа: два подряд не стоят на одном месте.
		local side = if section % 2 == 0 then 1 else -1
		landmark(zone, section, model, yaw(13 * side, 0, -66, -0.2 * side), 1.15)
		model.WorldPivot = CFrame.new()
		lands[key] = model
	end
	return model
end

local function pass(zone: number, section: number, y: number)
	if passing then
		passing.model.Parent = nil
		passing = nil
	end
	if zone > goal or (zone == goal and section == goalSection) then
		return
	end
	local _, own = sectioned("land", zone, section)
	if section ~= 2 and not own then
		return -- модели этой секции ещё нет, а два одинаковых острова подряд — скучно
	end
	local model = buildLand(zone, section)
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
	rgb(236, 214, 158),
}

-- Дно, где лежит яйцо: верх y = 0, яйцо в середине. За ним — достопримечательность биома.
function DiveScene.nest(zone: number, section: number): Nest
	local bed, own = sectioned("nest", zone, section)
	local mood, theme = DiveMoods.of(zone, section), DiveMoods.theme(zone)
	local model = Instance.new("Model")
	model.Name = "Nest"
	table.clear(glowing)
	table.clear(swaying)
	put(bed, CFrame.new(), model, 1, glowing)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Glow" then
			part.CastShadow = true
		end
	end
	landmark(
		zone,
		section,
		model,
		CFrame.new(15, -7, -58) * CFrame.Angles(0, -0.22, 0),
		1.1,
		glowing
	)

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
	-- У гнёзд начала и конца биома всё своё уже на модели.
	if zone == 3 and not own then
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
	local foam = Sprites.emitter(fx, theme.burst, {
		Enabled = false,
		Color = ColorSequence.new(mood.accent:Lerp(Ui.WHITE, 0.3)),
		LightEmission = if theme.flat then 0.15 else 0.7,
		Lifetime = NumberRange.new(0.8, 1.7),
		Speed = NumberRange.new(10, 26),
		SpreadAngle = Vector2.new(34, 34),
		Drag = 1.4,
		Rotation = NumberRange.new(0, if theme.spin then 360 else 0),
		RotSpeed = NumberRange.new(if theme.spin then -160 else 0, if theme.spin then 160 else 0),
		Size = Sprites.swell(0.85),
	})
	local rise = Sprites.emitter(fx, "bubble", {
		Enabled = false,
		Color = ColorSequence.new(mood.top:Lerp(Ui.WHITE, 0.5)),
		Lifetime = NumberRange.new(1, 2),
		Speed = NumberRange.new(9, 24),
		SpreadAngle = Vector2.new(22, 22),
		Size = Sprites.swell(0.9),
	})
	-- Луч сверху: на гнездо смотрит весь кадр.
	local high: Attachment =
		Ui.new("Attachment", { Position = Vector3.new(6, 40, -6), Parent = fx })
	local low: Attachment =
		Ui.new("Attachment", { Position = Vector3.new(0, -0.5, -1), Parent = fx })
	Ui.new("Beam", {
		Attachment0 = high,
		Attachment1 = low,
		Texture = Sprites.Id.godray,
		TextureMode = Enum.TextureMode.Stretch,
		TextureLength = 1,
		TextureSpeed = 0,
		Width0 = 9,
		Width1 = 22,
		FaceCamera = true,
		LightEmission = 1,
		LightInfluence = 0,
		Color = ColorSequence.new(mood.top, mood.accent),
		Transparency = Sprites.keys({ { 0, 0.72 }, { 0.75, 0.78 }, { 1, 1 } }),
		Parent = fx,
	})
	-- Яйцо в гнезде видно издалека: снизу поднимается свет.
	Ui.new("PointLight", {
		Color = mood.accent:Lerp(rgb(255, 232, 170), 0.4),
		Range = 22,
		Brightness = if zone <= 2 then 0.35 else 0.9, -- у новых гнёзд светлый песок: ярче он выгорает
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
		Sprites.emitter(vent, if Config.Zones[zone].id == "volcanic" then "ember" else "bubble", {
			Rate = 7,
			Lifetime = NumberRange.new(2, 3.2),
			Speed = NumberRange.new(4, 6.5),
			SpreadAngle = Vector2.new(9, 9),
			Color = ColorSequence.new(mood.accent:Lerp(Ui.WHITE, 0.4)),
			Size = Sprites.swell(0.6),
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
			foam:Emit(24)
			rise:Emit(26)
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
	seat: number, -- место в хороводе, 0…1
	at: Vector3?, -- где сейчас: смена танца плавная
}
type Shoal = { fish: { Swimmer }, giants: { [number]: Swimmer } }
local shoals: { [number]: Shoal } = {}
local shown = 0 -- чья стайка сейчас в воде
local dance = "stream"
local giant: Swimmer? = nil
local giantZone, giantAt = 0, 0 -- чей он и когда появился

local bubbles: ParticleEmitter
local closeBy: ParticleEmitter -- крупные пузыри у самой камеры
local rush: ParticleEmitter
local drifts: { { emitter: ParticleEmitter, zone: number, rise: number, own: boolean } } = {}
local lamp: PointLight
local rays: { Beam } = {}
local holder: BasePart
local veil: { frame: Frame, shade: UIGradient }? = nil
local tone: ColorCorrectionEffect? = nil
local streams: BasePart -- пузыри и полосы скорости: наверх льются сверху, вниз — снизу
local ready = false

local function swimmer(
	id: string,
	size: number,
	x: number,
	y: number,
	z: number,
	seat: number
): Swimmer?
	if not FishModel.has(id) then
		return nil
	end
	local model = FishModel.create(id, size)
	return {
		model = model,
		rig = FishModel.rig(model),
		dir = if rng:NextNumber() < 0.5 then 1 else -1,
		x = x,
		y = y,
		z = z,
		speed = rng:NextNumber(5, 10),
		seat = seat,
		at = nil,
	}
end

local SHOAL = 10
local function buildShoal(zone: number): Shoal
	local ready_ = shoals[zone]
	if ready_ then
		return ready_
	end
	local made: Shoal = { fish = {}, giants = {} }
	shoals[zone] = made
	local kind = FISH[zone]
	for i = 1, SHOAL do
		local fish = swimmer(
			kind.shoal[(i - 1) // 3 % #kind.shoal + 1],
			kind.size * rng:NextNumber(0.8, 1.3),
			rng:NextNumber(-34, 34),
			rng:NextNumber(-40, 40),
			rng:NextNumber(-34, -9),
			i / SHOAL
		)
		if fish then
			table.insert(made.fish, fish)
		end
	end
	return made
end

local function buildGiant(zone: number, section: number): Swimmer?
	local shoal = buildShoal(zone)
	if not shoal.giants[section] then
		local mood = DiveMoods.of(zone, section)
		local made = swimmer(mood.giant, mood.big, 0, 0, -15 - mood.big * 0.42, 0)
		if made then
			made.speed = 11
			shoal.giants[section] = made
		end
	end
	return shoal.giants[section]
end

-- Стайки меняются по несколько рыб за кадр: вся сразу — заметная заминка на телефоне. По порядку,
-- чтобы рыба, которую убрали и тут же вернули, не потерялась.
local traffic: { { model: Model, home: Instance? } } = {}
local function ferry(count: number)
	for _ = 1, math.min(count, #traffic) do
		local one = table.remove(traffic, 1) :: { model: Model, home: Instance? }
		one.model.Parent = one.home
	end
end

-- Кто плавает в этой секции. Крупный житель приплывает сбоку, а не возникает посреди кадра.
local function school(zone: number, section: number)
	local fresh = shown ~= zone
	if fresh then
		for _, s in if shoals[shown] then shoals[shown].fish else {} do
			table.insert(traffic, { model = s.model, home = nil })
		end
		shown = zone
	end
	if fresh and not DiveActors.schools(zone) then
		for _, s in buildShoal(zone).fish do
			s.at = nil
			table.insert(traffic, { model = s.model, home = root })
		end
	end
	dance = DiveMoods.of(zone, section).shoal
	if DiveActors.owns(zone, section) then
		-- Здесь крупный житель плавает по расписанию (DiveActors.plan).
		if giant then
			giant.model.Parent = nil
			giant = nil
		end
		return
	end
	-- Секции у поверхности мелькают быстро: жителя меняем, только если его уже успели рассмотреть.
	local old = giant
	if old and giantZone == zone and clock - giantAt < 1.3 then
		return
	end
	if old then
		old.model.Parent = nil
	end
	giant, giantZone, giantAt = buildGiant(zone, section), zone, clock
	local now = giant
	if now then
		-- Поднимается из глубины вместе со скалами и сразу плывёт через кадр.
		now.dir = if section % 2 == 0 then -1 else 1
		now.x, now.y, now.at = -now.dir * 24, if falling then 46 else -46, nil
		now.model.Parent = root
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
	local volume = {
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	}
	local function flow(parent: Instance, sprite: string, props: { [string]: any }): ParticleEmitter
		props.Shape, props.ShapeStyle = volume.Shape, volume.ShapeStyle
		props.EmissionDirection = Enum.NormalId.Top
		return Sprites.emitter(parent, sprite, props)
	end
	bubbles = flow(streams, "bubble", {
		Rate = 40,
		Lifetime = NumberRange.new(1.2, 2),
		Speed = NumberRange.new(40, 70),
		SpreadAngle = Vector2.new(4, 4),
		Color = ColorSequence.new(rgb(225, 245, 255)),
		LightEmission = 0.5,
		Size = Sprites.keys({ { 0, 0.4, 0.2 }, { 1, 1.1, 0.5 } }),
	})
	-- Полосы скорости.
	rush = flow(streams, "streak", {
		Rate = 26,
		Lifetime = NumberRange.new(0.5, 0.8),
		Speed = NumberRange.new(120, 170),
		SpreadAngle = Vector2.zero,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(-1.2),
		Color = ColorSequence.new(rgb(235, 250, 255)),
		Size = NumberSequence.new(1.6),
		Transparency = Sprites.keys({ { 0, 1 }, { 0.3, 0.45 }, { 1, 1 } }),
	})
	-- Крупные размытые пузыри пролетают у самой камеры: кадр получает глубину.
	closeBy = flow(
		piece(root, {
			Name = "Close",
			Size = Vector3.new(34, 1, 6),
			Position = ORIGIN + Vector3.new(0, -20, 21),
			Transparency = 1,
		}),
		"bubble",
		{
			Rate = 3,
			Lifetime = NumberRange.new(0.8, 1.1),
			Speed = NumberRange.new(34, 52),
			SpreadAngle = Vector2.new(6, 6),
			Color = ColorSequence.new(rgb(235, 250, 255)),
			Size = NumberSequence.new(0.4, 0.75), -- крупнее — мыльные
			Transparency = Sprites.keys({ { 0, 1 }, { 0.2, 0.5 }, { 0.8, 0.55 }, { 1, 1 } }),
		}
	)
	-- Взвесь в воде своя у каждого биома: пылинки, лепестки, листья, снег, угольки.
	local cloud = piece(root, {
		Name = "Motes",
		Size = Vector3.new(74, 70, 54),
		Position = ORIGIN + Vector3.new(0, -10, -8),
		Transparency = 1,
	})
	for zone = 1, #Config.Zones do
		local theme = DiveMoods.theme(zone)
		for _, bit in theme.drift do
			local spin = bit.spin or 0
			table.insert(drifts, {
				zone = zone,
				rise = bit.rise,
				own = bit.color == nil,
				emitter = flow(cloud, bit.sprite, {
					Enabled = false,
					Rate = bit.rate,
					Lifetime = NumberRange.new(1.5, 2.6),
					SpreadAngle = Vector2.new(9, 9),
					Color = ColorSequence.new(bit.color or Ui.WHITE),
					LightEmission = if bit.sprite == "leaf" or bit.sprite == "petal"
						then 0.1
						else 0.8,
					Rotation = NumberRange.new(0, if spin > 0 then 360 else 0),
					RotSpeed = NumberRange.new(-spin, spin),
					Size = Sprites.swell(bit.size),
				}),
			})
		end
	end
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
	for i = 1, 6 do
		local x = (i - 3.5) * 17
		local from = Ui.new("Attachment", { WorldPosition = Vector3.zero, Parent = holder })
		local to = Ui.new("Attachment", { Parent = holder })
		from.WorldPosition = ORIGIN + Vector3.new(x + 26, 74, -34 - i * 3)
		to.WorldPosition = ORIGIN + Vector3.new(x - 8, -48, -30 - i * 3)
		rays[i] = Ui.new("Beam", {
			Attachment0 = from,
			Attachment1 = to,
			Width0 = 9 + i % 3 * 4,
			Width1 = 24 + i % 2 * 9,
			FaceCamera = true,
			Texture = Sprites.Id.godray,
			TextureMode = Enum.TextureMode.Stretch,
			TextureLength = 1,
			TextureSpeed = 0,
			LightEmission = 1,
			LightInfluence = 0,
			Color = ColorSequence.new(rgb(220, 245, 255)),
			Transparency = NumberSequence.new(0.8, 1),
			Parent = holder,
		})
	end
	-- Вуаль на весь экран: сверху свет секции, снизу её глубина. Лежит под надписями катсцены.
	local gui = Ui.screen("DiveVeil", 4)
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	local frame = Ui.new("Frame", {
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		Parent = gui,
	})
	Ui.fullBleed(gui, frame)
	veil = { frame = frame, shade = Ui.new("UIGradient", { Rotation = 90, Parent = frame }) }
	tone = Ui.new("ColorCorrectionEffect", {
		Name = "DiveTone",
		Enabled = false,
		Saturation = 0.14,
		Contrast = 0.07,
		Parent = Lighting,
	})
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
for _, extra in
	{
		"spur_%s_1",
		"spur_%s_2",
		"spur_%s_3",
		"nest_%s_1",
		"nest_%s_3",
		"land_%s_1",
		"land_%s_3",
		"shelf_%s_c",
		"shelf_%s_d",
		"perch_%s",
	}
do
	table.insert(PIECES, extra)
end
local WARM: { string } = {}
for name, info in ModelInfo :: { [string]: { category: string } } do
	if info.category == "dive" and (name == "sea_octopus" or string.match(name, "^find_")) then
		table.insert(WARM, name)
	end
end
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
	-- Живность и находки: своя копия каждой модели, чтобы текстуры успели приехать.
	for i, name in if zone == 1 then WARM else {} do
		Skins.place(name, CFrame.new(STASH + Vector3.new(i * 14 - 160, 0, 200)), model)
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
	for zone = 1, math.min(deepest, #Config.Zones) do
		warmUp(zone)
		task.wait(1)
	end
	task.wait(12)
	if not saved and not preparing then
		coolDown()
	end
end

local raised = false
-- Ставит ущелье заранее, пока игрок смотрит на бросок: оно высоко над гаванью, его не видно. К миг
-- нырка всё уже в мире, и кадр не дёргается.
function DiveScene.raise()
	build()
	if raised then
		return
	end
	raised = true
	DiveFinds.shuffle(BANDS - 1)
	for i = 1, BANDS do
		local fresh = take(1)
		local band: Band = {
			model = fresh.model,
			decor = fresh.decor,
			spot = fresh.spot,
			find = nil,
			zone = 1,
			section = 1,
			y = TOP - (i - 1) * BAND,
		}
		placeBand(band)
		dressBand(band, 1)
		layFind(band)
		band.model.Parent = root
		bands[i] = band
	end
	pass(1, 1, ORIGIN.Y - 60)
	school(1, 1)
	ferry(#traffic) -- сцена ещё не видна: всех сразу
	root.Parent = workspace
end

-- Мутная вода у самой поверхности: 0 — видно только поплавок, 1 — обычная дымка секции.
local clearness = 1
-- Камера падает отвесно, и вода под ней темнеет: сверху цвет моря гавани (ночью он лиловый: в море
-- отражается небо), ниже — густая синева. sunk: 0 — у самой поверхности, 1 — уже в темноте.
local MURK = {
	day = rgb(20, 84, 116),
	night = rgb(18, 24, 60),
	abyss = rgb(9, 42, 76),
	near = 4,
	far = 44,
}
local murky = MURK.day
local sunk = 0
function DiveScene.clear(k: number, deep: number?)
	clearness = math.clamp(k, 0, 1)
	sunk = math.clamp(deep or sunk, 0, 1)
end

-- Свет и дымка погружения вместо света гавани.
function DiveScene.show()
	DiveScene.raise()
	if saved then
		return
	end
	local keep: Saved = {}
	for _, name in LIGHT do
		keep[name] = (Lighting :: any)[name]
	end
	saved = keep
	murky = MURK.day:Lerp(MURK.night, tonumber(workspace:GetAttribute("NightLevel")) or 0)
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
	if veil then
		(veil.frame.Parent :: ScreenGui).Enabled = true
	end
	if tone then
		tone.Enabled = true
	end
	DiveScene.mood(1)
end

function DiveScene.hide()
	root.Parent = nil
	for _, band in bands do
		putBack(band)
	end
	table.clear(bands)
	raised, clearness, sunk = false, 1, 0
	DiveScene.route(nil)
	DiveActors.clear()
	if passing then
		passing.model.Parent = nil
		passing = nil
	end
	if veil then
		(veil.frame.Parent :: ScreenGui).Enabled = false
	end
	if tone then
		tone.Enabled = false
	end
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
function DiveScene.prepare(deepest: number, section: number)
	goal, goalSection = deepest, section
	preparing = true
	for zone = deepest, 1, -1 do
		warmUp(zone)
	end
	for zone = 1, deepest do
		while #pool[zone] < (if zone == 1 or zone == deepest then BANDS else 5) and not saved do
			table.insert(pool[zone], buildBand(zone))
			task.wait()
		end
		if zone <= 2 then
			DiveActors.prepare(zone)
			DiveFinds.prepare()
		end
		if not DiveActors.schools(zone) then
			buildShoal(zone)
		end
		task.wait()
		for part = 1, if zone == deepest then section else 3 do
			if not DiveActors.owns(zone, part) then
				buildGiant(zone, part)
			end
			local _, land = sectioned("land", zone, part)
			if land or part == 2 then
				buildLand(zone, part)
			end
			task.wait()
		end
	end
end

-- Маршрут: где и когда сменится секция. Вниз — от поверхности до глубины depth, вверх — обратно.
export type Route = {
	up: boolean,
	depth: number,
	zone: number, -- самый глубокий биом пути
	seconds: number,
	-- С какой скоростью летит мир в секунду t. По ней видно, где сейчас ворота: они едут вместе со
	-- скалами, а скорость под них никто не подгоняет — иначе крючок дёргается на каждой границе.
	pace: (t: number) -> number,
	-- Крючок вошёл в секцию; big — это ещё и новый биом.
	entered: (zone: number, section: number, big: boolean) -> (),
}
type Coming = { stop: Stop, gate: DiveGate.Gate, y: number, lead: number }

local LEAD = 0.85 -- за сколько секунд до встречи показываются ворота
local NEAREST = 36 -- и не ближе стольких студов: у дна крючок медленный
local stops: { Stop } = {}
local coming: { Coming } = {}
local journey: Route? = nil
local place, placeSection = 1, 1 -- где крючок сейчас
local swapped: Stop? = nil -- какая вода уже приехала за воротами
-- Ворота рисуются из сорока картинок, поэтому собраны заранее, по одним за кадр.
local spare: { [Stop]: DiveGate.Gate } = {}

function DiveScene.route(new: Route?)
	for _, item in coming do
		item.gate.destroy()
	end
	for _, gate in spare do
		gate.destroy()
	end
	table.clear(coming)
	table.clear(stops)
	table.clear(spare)
	table.clear(waiting)
	journey, swapped = new, nil
	if not new then
		return
	end
	local function at(x: number): (number, number)
		local u = Fishing.rush(x, new.zone, new.up)
		local zone, section =
			Fishing.sectionFor(Fishing.depthAt(new.depth, if new.up then 1 - u else u))
		if zone > new.zone then
			return new.zone, 3
		end
		return zone, section
	end
	local zone, section = at(0)
	if new.up then
		zone, section = Fishing.sectionFor(new.depth)
	end
	place, placeSection = zone, section
	local STEPS = 480
	local legs: { DiveActors.Leg } =
		{ { zone = zone, section = section, from = 0, to = new.seconds } }
	for i = 1, STEPS do
		local z, part = at(i / STEPS)
		if i == STEPS and not new.up then
			z, part = Fishing.sectionFor(new.depth)
		end
		if z ~= zone or part ~= section then
			local stop: Stop =
				{ at = i / STEPS * new.seconds, zone = z, section = part, big = z ~= zone }
			zone, section = z, part
			legs[#legs].to = stop.at
			table.insert(legs, { zone = z, section = part, from = stop.at, to = new.seconds })
			if new.up then
				-- Наверх быстро: на каждый биом одни ворота и его самая нарядная секция.
				if not stop.big then
					continue
				end
				stop.section = if z == 1 then 1 else 3
			end
			-- Ворота чаще трёх раз в секунду рябят: из двух близких остаётся биом, а не секция.
			local before = stops[#stops]
			if before and stop.at - before.at < 0.36 then
				if before.big and not stop.big then
					before.section = part
				else
					stops[#stops] = stop
				end
			else
				table.insert(stops, stop)
			end
		end
	end
	DiveActors.plan(legs, new.seconds, new.up, ORIGIN)
	local list = table.clone(stops)
	task.spawn(function()
		for _, stop in list do
			task.wait()
			if journey ~= new then
				return
			end
			if table.find(stops, stop) then
				spare[stop] = DiveGate.new(root, stop.zone, stop.section, stop.big)
			end
		end
	end)
end

-- Сколько студов мир проедет с секунды from до секунды to.
local function stretch(way: Route, from: number, to: number): number
	local STEPS = 12
	local step = math.max(to - from, 0) / STEPS
	local sum = 0
	for i = 1, STEPS do
		sum += way.pace(from + (i - 0.5) * step)
	end
	return sum * step
end

-- Где сейчас крючок: биом и секция.
function DiveScene.where(): (number, number)
	return place, placeSection
end

-- Новый мир за воротами: всё, что дальше limit студов по ходу, уже он.
local function reveal(stop: Stop, limit: number)
	local up = journey ~= nil and journey.up
	for _, band in bands do
		local off = (band.y - ORIGIN.Y) * (if up then 1 else -1)
		if off > limit then
			waiting[band] = stop
		end
	end
	swapped = stop
end

-- Переодевает один ярус за кадр: все разом — это заметная заминка на телефоне.
local function dress()
	ferry(3)
	local best: Band?, near = nil, math.huge
	for band, stop in waiting do
		local off = math.abs(band.y - ORIGIN.Y)
		if band.zone == stop.zone and band.section == stop.section then
			waiting[band] = nil
		elseif off < near then
			best, near = band, off
		end
	end
	if best then
		local stop = waiting[best]
		waiting[best] = nil
		swap(best, stop.zone, stop.section)
	end
end

local function enter(stop: Stop)
	local way = journey
	place, placeSection = stop.zone, stop.section
	-- На последней границе крючок уже почти стоит: новые ярусы сами не подъедут, меняем все. Внутри
	-- биома скалы те же, и старые полки над головой никому не мешают.
	local late = stop.big and way ~= nil and way.seconds - stop.at < 2.4
	reveal(stop, if late then -math.huge else BAND * 0.4)
	school(stop.zone, stop.section)
	pass(stop.zone, stop.section, ORIGIN.Y + (if way and way.up then 70 else -70))
	if way then
		way.entered(stop.zone, stop.section, stop.big)
	end
end

-- Свет, дымка и вуаль секции; без k — сразу.
function DiveScene.mood(k: number?)
	local mood = DiveMoods.of(place, placeSection)
	local e = k or 1
	local murk = 1 - clearness
	Lighting.FogColor = Lighting.FogColor:Lerp(mood.fog:Lerp(murky:Lerp(MURK.abyss, sunk), murk), e)
	Lighting.FogStart += (mood.near + (MURK.near - mood.near) * murk - Lighting.FogStart) * e
	Lighting.FogEnd += (mood.far + (MURK.far - mood.far) * murk - Lighting.FogEnd) * e
	Lighting.Ambient = Lighting.Ambient:Lerp(mood.ambient, e)
	Lighting.OutdoorAmbient = Lighting.OutdoorAmbient:Lerp(mood.ambient, e)
	Lighting.Brightness += (mood.sun - Lighting.Brightness) * e
	lamp.Color = lamp.Color:Lerp(mood.lamp, e)
	lamp.Brightness += (mood.power - lamp.Brightness) * e
	for _, item in drifts do
		local here = item.zone == place
		if item.emitter.Enabled ~= here then
			item.emitter.Enabled = here
		end
		if here and item.own then
			item.emitter.Color = ColorSequence.new(mood.accent)
		end
	end
	for _, ray in rays do
		local now = 1 - ray.Transparency.Keypoints[1].Value
		local value = 1 - (now + (mood.rays * 0.75 - now) * e)
		ray.Transparency = NumberSequence.new(value, 1)
		ray.Color = ColorSequence.new(ray.Color.Keypoints[1].Value:Lerp(mood.top, e))
		ray.Enabled = value < 0.99
	end
	local film = veil
	if film then
		local shade = film.shade
		local colors = shade.Color.Keypoints
		local top, low = colors[1].Value, colors[#colors].Value
		shade.Color = if k
			then ColorSequence.new(top:Lerp(mood.top, e), low:Lerp(mood.deep, e))
			else ColorSequence.new(mood.top, mood.deep)
		shade.Transparency = Sprites.keys({
			{ 0, 1 - 0.3 * clearness },
			{ 0.3, 1 - 0.05 * clearness },
			{ 0.52, 1 - 0.05 * clearness },
			{ 1, 1 - 0.74 * clearness },
		})
	end
end

-- Рыбы: стайка идёт мимо или кружит хороводом вокруг крючка, вдали плывёт крупный житель.
local function swim(dt: number, speed: number, t: number)
	local list = shoals[shown]
	for i, s in if list then list.fish else {} do
		local goalAt: Vector3
		s.x += s.dir * s.speed * dt
		s.y += speed * dt * 0.8
		if s.x * s.dir > 34 then
			s.dir = -s.dir
		end
		if s.y > 55 then
			s.y -= 110
			s.at = if dance == "stream" then nil else s.at
		elseif s.y < -55 then
			s.y += 110
			s.at = if dance == "stream" then nil else s.at
		end
		if dance == "swirl" then
			local a = t * 0.9 + s.seat * math.pi * 2
			local radius = 15 + 2.5 * math.sin(t * 0.8 + s.seat * 9)
			goalAt = Vector3.new(
				math.cos(a) * radius,
				math.sin(a * 2 + t * 0.4) * 4 + (i % 3 - 1) * 3.2,
				math.sin(a) * radius - 13
			)
		else
			goalAt = Vector3.new(s.x, s.y + math.sin(t + s.z) * 0.8, s.z)
		end
		local was: Vector3 = s.at or goalAt
		local at = was:Lerp(goalAt, 1 - math.exp(-3.2 * dt))
		s.at = at
		local way = at - was
		local face = if way.Magnitude > 0.004
			then Vector3.new(way.X, math.clamp(way.Y, -0.5, 0.5) * 0.4, way.Z)
			else Vector3.new(s.dir, 0, 0.12)
		if dance == "stream" then
			face = Vector3.new(s.dir, 0.05, 0.12)
		end
		if face.Magnitude > 0.001 then
			s.model:PivotTo(CFrame.lookAt(ORIGIN + at, ORIGIN + at + face))
		end
		FishModel.animate(s.rig, t + s.speed)
	end
	local big = giant
	if big then
		-- Едет мимо медленнее скал и дугой огибает крючок сзади.
		big.x += big.dir * big.speed * dt
		if big.x * big.dir > 30 then
			big.dir = -big.dir
		end
		big.y += speed * dt * 0.16
		big.y += (4 - big.y) * (1 - math.exp(-3 * dt))
		local deep = big.z + 9 * (big.x / 30) ^ 2
		local at = ORIGIN + Vector3.new(big.x, big.y + math.sin(t * 0.7) * 1.6, deep)
		local turn = -big.dir * big.x / 30 * 0.7
		local goalFrame = CFrame.lookAt(at, at + Vector3.new(big.dir, 0.04, turn))
		big.model:PivotTo(
			big.model:GetPivot():Lerp(goalFrame, if big.at then 1 - math.exp(-4 * dt) else 1)
		)
		big.at = at
		FishModel.animate(big.rig, t * 0.7)
	end
end

-- Ворота: едут навстречу вместе со скалами и встречаются с крючком ровно в свой миг. На рывках
-- подъёма мир чуть обгоняет расчёт, и ворота плавно догоняют его сами.
local function approach(dt: number, speed: number, t: number)
	local way = journey
	if not way then
		return
	end
	local side = if way.up then 1 else -1
	while stops[1] and (stops[1].at - t <= LEAD or stretch(way, t, stops[1].at) <= NEAREST) do
		local stop = table.remove(stops, 1) :: Stop
		local far = stretch(way, t, stop.at)
		table.insert(coming, {
			stop = stop,
			y = far,
			lead = math.max(stop.at - t, 0.05),
			gate = spare[stop] or DiveGate.new(root, stop.zone, stop.section, stop.big),
		})
		spare[stop] = nil
		if #coming == 1 then
			reveal(stop, far + BAND * 0.5)
		end
	end
	local first = coming[1]
	for _, item in coming do
		item.y -= math.abs(speed) * dt
		item.y += (stretch(way, t, item.stop.at) - item.y) * (1 - math.exp(-7 * dt))
		local near = 1 - math.clamp((item.stop.at - t) / item.lead, 0, 1)
		item.gate.place(ORIGIN + Vector3.new(0, side * item.y, 0), t, near)
	end
	if first and first.stop.at <= t then
		table.remove(coming, 1)
		enter(first.stop)
		first.gate.burst(ORIGIN)
		local gate = first.gate
		-- Пробитые ворота уезжают за спину ещё мгновение.
		local y, flying = 0, math.abs(speed)
		task.spawn(function()
			for _ = 1, 20 do
				local step_ = task.wait()
				y -= flying * step_
				gate.place(ORIGIN + Vector3.new(0, side * y, 0), t, 1 + y / 60)
			end
			gate.destroy()
		end)
		local after = coming[1]
		if after then
			reveal(after.stop, after.y + BAND * 0.5)
		end
	end
	dress()
end

-- Кадр: speed — студов в секунду вверх мимо крючка (минус — тянем наверх), t — секунд с начала
-- маршрута.
function DiveScene.step(dt: number, speed: number, t: number)
	clock = t
	approach(dt, speed, t)
	local span = BAND * BANDS
	local zone, section = place, placeSection
	local ahead = swapped
	if ahead and #coming > 0 then
		zone, section = ahead.zone, ahead.section
	end
	if math.abs(speed) > 0.01 then
		for _, band in bands do
			band.y += speed * dt
			if speed < 0 and band.y < TOP + BAND - span then
				band.y += span -- тянем наверх: ярусы идут вниз и появляются сверху
				recycle(band, zone, section)
			elseif speed >= 0 and band.y > TOP + BAND then
				band.y -= span
				recycle(band, zone, section)
			end
			placeBand(band)
		end
	end
	for _, band in bands do
		local find, spot = band.find, band.spot
		if find and spot then
			find.step(CFrame.new(ORIGIN.X, band.y, ORIGIN.Z) * spot, t, math.abs(band.y - ORIGIN.Y))
		end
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
	swim(dt, speed, t)
	DiveActors.step(t, dt, place, root)
	-- Свечение «дышит»: медленно, без мигания.
	for _, light in glowing do
		local k = 0.86 + 0.14 * math.sin(t * 2 + light.phase)
		light.part.Color = Color3.new(light.color.R * k, light.color.G * k, light.color.B * k)
	end
	-- Лучи медленно водят по воде, каждый в своём ритме.
	for i, ray in rays do
		local to = ray.Attachment1
		if to then
			to.WorldPosition = ORIGIN
				+ Vector3.new(
					(i - 3.5) * 17 - 8 + 5 * math.sin(t * 0.5 + i * 1.9),
					-48,
					-30 - i * 3
				)
		end
	end
	local fast = math.clamp(math.abs(speed) / 200, 0, 1)
	bubbles.Rate = 7 + 30 * fast
	closeBy.Rate = 2 + 9 * fast
	-- Вниз полосы бегут вверх мимо крючка, на пути наверх — вниз мимо яйца.
	local down = speed < 0
	local way = if down then Enum.NormalId.Bottom else Enum.NormalId.Top
	if down ~= falling then
		falling = down
		streams.Position = ORIGIN + Vector3.new(0, if down then 34 else -34, 0)
		rush.EmissionDirection, bubbles.EmissionDirection, closeBy.EmissionDirection = way, way, way
		bubbles.Speed = if down then NumberRange.new(60, 100) else NumberRange.new(40, 70)
		local close = closeBy.Parent :: BasePart
		close.Position = ORIGIN + Vector3.new(0, if down then 20 else -20, 21)
	end
	-- Взвесь несёт мимо вместе с водой.
	local stream = math.abs(speed) * 0.42
	for _, item in drifts do
		if item.zone == place then
			item.emitter.EmissionDirection = way
			item.emitter.Speed = NumberRange.new(stream * 0.7 + 0.4, stream * 1.15 + 1.6)
			item.emitter.Acceleration = Vector3.new(0, item.rise, 0)
		end
	end
	rush.Rate = 40 * fast
end

return DiveScene
