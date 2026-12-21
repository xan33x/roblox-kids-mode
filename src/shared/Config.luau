--!strict
-- Числа и справочники Cast For Sea Monsters. Источник — ideas/cast-for-sea-monsters-gdd.md.
-- Все числа стартовые, для балансировки. Текст внутри игры на английском:
-- Roblox сам переводит интерфейс на другие языки.

local Types = require(script.Parent.Types)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Редкости внутри зоны (раздел 4.2). Вес = шанс в процентах.
local Rarities: { Types.Rarity } = {
	{ id = "common", name = "Common", weight = 55, income = 1, color = rgb(200, 205, 215) },
	{ id = "uncommon", name = "Uncommon", weight = 25, income = 2.5, color = rgb(110, 220, 120) },
	{ id = "rare", name = "Rare", weight = 12, income = 6, color = rgb(80, 160, 255) },
	{ id = "epic", name = "Epic", weight = 5, income = 15, color = rgb(170, 90, 255) },
	{ id = "legendary", name = "Legendary", weight = 2.4, income = 40, color = rgb(255, 180, 40) },
	{ id = "mythic", name = "Mythic", weight = 0.5, income = 120, color = rgb(255, 70, 120) },
	{ id = "secret", name = "Secret", weight = 0.09, income = 500, color = rgb(40, 40, 40) },
	{ id = "monster", name = "Monster", weight = 0.01, income = 2500, color = rgb(255, 40, 40) },
}

-- Зоны океана (раздел 4.1). Дальность выбирает зону.
local Zones: { Types.Zone } = {
	{ id = "pier", name = "Pier", distance = 0, income = 1, water = rgb(60, 170, 220) },
	{ id = "reef", name = "Coral Reef", distance = 1e3, income = 20, water = rgb(40, 210, 200) },
	{
		id = "mangrove",
		name = "Mangrove Swamp",
		distance = 2.5e4,
		income = 400,
		water = rgb(90, 140, 90),
	},
	{ id = "ocean", name = "Open Ocean", distance = 5e5, income = 8e3, water = rgb(30, 80, 170) },
	{
		id = "frozen",
		name = "Frozen Sea",
		distance = 1e7,
		income = 1.6e5,
		water = rgb(170, 220, 245),
	},
	{
		id = "volcanic",
		name = "Volcanic Rift",
		distance = 2.5e8,
		income = 3.2e6,
		water = rgb(200, 70, 40),
	},
}

-- 48 видов: по 8 на зону, в порядке редкостей Common → Monster (раздел 4.4).
local FISH_NAMES: { [string]: { string } } = {
	pier = {
		"Sardine",
		"Crab",
		"Pufferfish",
		"Seahorse",
		"Jellyfish",
		"Baby Shark",
		"Ghost Shrimp",
		"Dock Kraken",
	},
	reef = {
		"Clownfish",
		"Starfish",
		"Sea Turtle",
		"Lionfish",
		"Manta Ray",
		"Reef Dragon",
		"Rainbow Eel",
		"Coral Golem",
	},
	mangrove = {
		"Mudskipper",
		"Catfish",
		"Piranha",
		"Electric Eel",
		"Gator Gar",
		"Swamp Serpent",
		"Bog Hydra",
		"Mangrove Titan",
	},
	ocean = {
		"Tuna",
		"Flying Fish",
		"Swordfish",
		"Hammerhead",
		"Orca",
		"Sea Serpent",
		"Storm Whale",
		"Leviathan",
	},
	frozen = {
		"Ice Cod",
		"Penguin",
		"Walrus",
		"Narwhal",
		"Frost Shark",
		"Ice Kraken",
		"Aurora Whale",
		"Glacier Leviathan",
	},
	volcanic = {
		"Lava Eel",
		"Magma Crab",
		"Obsidian Ray",
		"Fire Angler",
		"Phoenix Fish",
		"Molten Megalodon",
		"Volcano Kraken",
		"Rift Titan",
	},
}

local Fish: { Types.Fish } = {}
for _, zone in Zones do
	for i, name in FISH_NAMES[zone.id] do
		local id = string.lower((string.gsub(name, "%s+", "_")))
		table.insert(Fish, { id = id, name = name, zone = zone.id, rarity = Rarities[i].id })
	end
end

local Sizes: { Types.Size } = {
	{ id = "normal", name = "Normal", weight = 85, income = 1 },
	{ id = "big", name = "Big", weight = 10, income = 2 },
	{ id = "huge", name = "Huge", weight = 4, income = 5 },
	{ id = "colossal", name = "Colossal", weight = 0.9, income = 15 },
	{ id = "titanic", name = "Titanic", weight = 0.1, income = 50 },
}

local Mutations: { Types.Mutation } = {
	{ id = "gold", name = "Gold", oneIn = 50, income = 3 },
	{ id = "diamond", name = "Diamond", oneIn = 250, income = 8 },
	{ id = "rainbow", name = "Rainbow", oneIn = 1000, income = 20 },
	{ id = "abyssal", name = "Abyssal", oneIn = 5000, income = 50, onlyLayer = "abyss" },
}

-- Раскладка гавани (раздел 3.8). Берег вдоль z = 0, океан в сторону +z, уровень воды y = 0.
local Harbor = {
	WaterLevel = 0,
	LandHeight = 1.5, -- высота берега над водой
	ShoreZ = -2, -- кромка воды на пляже (замерено в Studio): здесь накатывает прибой
	PlayArea = { minX = -210, maxX = 210, minZ = -210, maxZ = 90 },
	-- Пирс буквой Т: короткая ножка от берега и длинная перекладина вдоль воды.
	Pier = {
		StemWidth = 12,
		StemLength = 14,
		BarLength = 200,
		SideStemsX = 84, -- ещё два входа ближе к краям: ножки на x = ±84
		BarWidth = 12,
		DeckHeight = 2.5,
		CastSpots = 8,
	},
	-- Аквариумы полукругом вокруг пирса, по 4 с каждой стороны, входом к пирсу.
	Aquarium = {
		Count = 8,
		-- Радиус и шаг 20° дают между центрами 52 студа: соседние баки (диагональ 42) не задевают углами.
		ArcRadius = 150,
		-- Углы от оси +x по часовой стрелке в сторону суши; пропуск в середине — проход к пирсу.
		AnglesDeg = { 12, 32, 52, 72, 108, 128, 148, 168 },
		Size = Vector3.new(30, 44, 30),
		DoorWidth = 8,
		DoorHeight = 10,
	},
	-- Буйки с дальностями зон в воде перед пирсом (логарифмическая шкала).
	Buoys = { StartZ = 60, StudsPerDecade = 55, SideX = 26 },
}

-- Заброс (раздел 3.1). Полоса силы ходит вверх-вниз; фаза 0..1 — её высота.
local Cast = {
	BarPeriod = 1.6, -- секунд на полный ход вверх и вниз
	Good = 0.72, -- от этой высоты — Good
	Perfect = 0.88, -- PERFECT (Прицел удочки опускает порог)
	FramePerfect = 0.97, -- FRAME PERFECT
	Bonus = { normal = 1, good = 1.1, perfect = 1.25, frame = 1.5 } :: { [string]: number },
	Luck = { normal = 1, good = 1, perfect = 1.1, frame = 1.25 } :: { [string]: number },
	MinHold = 0.15, -- короче — не заброс, а случайный тап
	MaxHold = 8,
	HoldTolerance = 0.35, -- насколько время удержания у клиента может отличаться от сервера
	Cooldown = 0.8,
}

-- Погружение (раздел 3.2) и слои глубины (4.2).
local Sink = {
	FastZones = 2, -- в зонах 1–2 погружение почти мгновенное (решение 2)
	FastTime = 0.5,
	MinTime = 1.5,
	MaxTime = 3,
	ShadowChance = 0.2, -- шанс светящейся тени при полном погружении
	ShadowWindow = 0.35, -- ± секунд на тап (решение 3)
}
local Layers = {
	{ id = "surface", name = "Surface", luck = 1 },
	{ id = "midwater", name = "Midwater", luck = 1.5 },
	{ id = "deep", name = "Deep", luck = 2.5 },
	{ id = "abyss", name = "Abyss", luck = 5 },
}

-- Вытягивание (раздел 3.3): рыба не срывается, быстрое вытягивание даёт переброс размера.
local Reel = {
	SkipBelow = 0.4, -- если вытягивание короче, рыба ловится сразу
	MaxTime = 3,
	TapsPerSecondCap = 15,
	FastShare = 0.7, -- быстрым считается вытягивание, если набрано ≥ 70% нужных тапов
}

-- Удочки (раздел 4.5): 12 тиров. Цена первой 0, дальше ×11 за тир.
local Rods = {}
for tier = 1, 12 do
	table.insert(Rods, {
		tier = tier,
		name = if tier == 1 then "Bamboo Rod" else "Rod Mk." .. tier,
		price = if tier == 1 then 0 else 150 * 11 ^ (tier - 2),
		distance = 1.8 ^ (tier - 1),
		luck = 1 + 0.15 * (tier - 1),
	})
end

-- Детали удочки (решено 21.12.2026): 4 детали по 5 уровней, новая удочка сбрасывает уровни.
local Parts = {
	MaxLevel = 5,
	List = {
		{ id = "aim", name = "Sight" }, -- шире PERFECT
		{ id = "line", name = "Line" }, -- глубже: открывает слои
		{ id = "handle", name = "Handle" }, -- дальше
		{ id = "reel", name = "Reel" }, -- тяга: быстрее вытягивание
	},
	AimPerLevel = 0.015, -- на столько опускается порог PERFECT за уровень
	HandlePerLevel = 0.12, -- +12% дальности за уровень
	ReelPerLevel = 0.25, -- +25% тяги за уровень
	-- Уровень лески → сколько слоёв открыто: 0 — только поверхность, 5 — до бездны.
	LineLayers = { [0] = 1, [1] = 2, [2] = 2, [3] = 3, [4] = 3, [5] = 4 },
	-- Все 5 уровней всех 4 деталей вместе стоят как следующая удочка; каждый уровень ×2.
	CostShare = 0.25,
	MinCost = 25,
}

-- Тренировка «Вытащи со дна» (решено 21.12.2026): прибавка силы за рывок по лучшей зоне.
-- Тренировка «Вытащи со дна» (раздел 3.6). Место у аквариума растёт по уровню тренировки:
-- 1 вытянутый предмет = +1 уровень. Этапы идут по порядку, внутри этапа — грейды.
-- grade.level — с какого уровня тренировки открывается грейд, gain — сила за предмет.
-- Новый этап добавляется сюда же: вид места рисует Systems/Training (STAGE_BUILDERS по id).
local Training = {
	PullInterval = 1.1, -- секунд на предмет в AFK
	TapCooldown = 0.2, -- тап — лишний рывок, не чаще этого
	Range = 9, -- студов от мостков
	BoostEvery = { 15, 30 }, -- через сколько секунд появляется кнопка ×2
	BoostShow = 4, -- сколько секунд кнопка ждёт нажатия
	BoostTime = 8, -- сколько секунд действует ×2
	-- Редкий мешок с деньгами вместо обычного предмета: доход за MoneyBagSeconds секунд, не меньше MoneyBagMin.
	-- Рывков до предмета на каждом этапе (ведро, пруд, разлом): рывок — сам раз в PullInterval или тапом.
	-- Шкала полная — предмет вылетает и уровень +1.
	TugsPerItem = { 5, 7, 9 },
	MoneyBagChance = 1 / 40,
	MoneyBagSeconds = 30,
	MoneyBagMin = 25,
	Stages = {
		{
			id = "bucket",
			name = "Bucket",
			items = { "Old Boot", "Banana Peel", "Tin Can" }, -- запас, если у грейда нет своих
			grades = {
				{
					name = "Wooden Bucket",
					items = { "Old Boot", "Banana Peel", "Tin Can", "Fish Bone", "Rubber Duck" },
					level = 0,
					gain = 1,
					color = Color3.fromRGB(160, 110, 65),
				},
				{
					name = "Tin Bucket",
					items = {
						"Worn Sneaker",
						"Soda Bottle",
						"Flip-Flop",
						"Broken Sunglasses",
						"Seaweed Clump",
					},
					level = 15,
					gain = 2,
					color = Color3.fromRGB(150, 160, 170),
				},
				{
					name = "Copper Bucket",
					items = {
						"Torn Suitcase",
						"Car Tire",
						"Rusty Teapot",
						"Traffic Cone",
						"Old Phone",
					},
					level = 30,
					gain = 3,
					color = Color3.fromRGB(205, 120, 70),
				},
				{
					name = "Golden Bucket",
					items = {
						"Message in a Bottle",
						"Old Compass",
						"Captain Hat",
						"Toy Sailboat",
						"Rusty Anchor",
					},
					level = 50,
					gain = 4,
					color = Color3.fromRGB(255, 200, 50),
				},
				{
					name = "Diamond Bucket",
					items = { "Pearl Clam", "Ship Wheel", "Diving Helmet", "Treasure Chest" },
					level = 75,
					gain = 6,
					color = Color3.fromRGB(120, 230, 255),
				},
			},
		},
		{
			id = "pond",
			name = "Pond",
			items = { "Tire", "Barrel", "Old Bike", "Treasure Box" },
			grades = {
				{
					name = "Muddy Pond",
					level = 100,
					gain = 15,
					color = Color3.fromRGB(110, 140, 80),
				},
				{
					name = "Clear Pond",
					level = 600,
					gain = 25,
					color = Color3.fromRGB(60, 170, 230),
				},
				{
					name = "Glowing Pond",
					level = 1000,
					gain = 40,
					color = Color3.fromRGB(90, 255, 190),
				},
				{
					name = "Crystal Pond",
					level = 1600,
					gain = 60,
					color = Color3.fromRGB(200, 150, 255),
				},
			},
		},
		{
			id = "rift",
			name = "Rift",
			items = { "Boat Anchor", "Ship Wheel", "Sunken Statue", "Ship Cannon" },
			grades = {
				{ name = "Crack", level = 2500, gain = 200, color = Color3.fromRGB(255, 140, 60) },
				{
					name = "Deep Rift",
					level = 4000,
					gain = 400,
					color = Color3.fromRGB(255, 70, 70),
				},
				{
					name = "Abyss Rift",
					level = 6000,
					gain = 700,
					color = Color3.fromRGB(190, 60, 255),
				},
				{
					name = "Void Rift",
					level = 9000,
					gain = 1000,
					color = Color3.fromRGB(60, 255, 255),
				},
			},
		},
	},
}

local Economy = {
	StartStrength = 10,
	StartMoney = 0,
	BaseIncome = 1, -- $/сек у Common Причала
	SellSeconds = 30, -- продажа рыбы = её доход за 30 секунд
	Slots = 12,
	OfflineMaxSeconds = 8 * 3600,
	OfflineShare = 0.5,
}

local RarityById: { [string]: Types.Rarity } = {}
for _, rarity in Rarities do
	RarityById[rarity.id] = rarity
end
local ZoneById: { [string]: Types.Zone } = {}
for _, zone in Zones do
	ZoneById[zone.id] = zone
end
local FishById: { [string]: Types.Fish } = {}
for _, fish in Fish do
	FishById[fish.id] = fish
end

return table.freeze({
	AUTOSAVE_INTERVAL = 60,
	Rarities = Rarities,
	RarityById = RarityById,
	Zones = Zones,
	ZoneById = ZoneById,
	Fish = Fish,
	FishById = FishById,
	Sizes = Sizes,
	Mutations = Mutations,
	Harbor = Harbor,
	Cast = Cast,
	Sink = Sink,
	Layers = Layers,
	Reel = Reel,
	Rods = Rods,
	Parts = Parts,
	Training = Training,
	Economy = Economy,
})
