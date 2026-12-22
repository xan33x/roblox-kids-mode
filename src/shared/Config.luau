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

-- Биомы глубины (раздел 4.1). Заброс всегда в одну точку, а биом выбирает глубина погружения.
-- Пока всё это океан; ниже него появятся другие измерения (Config.BelowOcean — дразнилка).
local Zones: { Types.Zone } = {
	{ id = "pier", name = "Sunny Shallows", depth = 0, income = 1, water = rgb(60, 170, 220) },
	{ id = "reef", name = "Coral Reef", depth = 1e3, income = 20, water = rgb(40, 210, 200) },
	{
		id = "mangrove",
		name = "Kelp Jungle",
		depth = 2.5e4,
		income = 400,
		water = rgb(90, 160, 90),
	},
	{ id = "ocean", name = "Deep Blue", depth = 5e5, income = 8e3, water = rgb(30, 80, 170) },
	{
		id = "frozen",
		name = "Frozen Trench",
		depth = 1e7,
		income = 1.6e5,
		water = rgb(150, 210, 245),
	},
	{
		id = "volcanic",
		name = "Volcanic Rift",
		depth = 2.5e8,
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
	-- Только в тёмной глубине: с биома Deep Blue.
	{ id = "abyssal", name = "Abyssal", oneIn = 5000, income = 50, minZone = 4 },
}

-- Раскладка гавани (раздел 3.8). Берег вдоль z = 0, океан в сторону +z, уровень воды y = 0.
local Harbor = {
	WaterLevel = 0,
	LandHeight = 1.5, -- высота берега над водой
	ShoreZ = -2, -- кромка воды на пляже (замерено в Studio): здесь накатывает прибой
	PlayArea = { minX = -196, maxX = 196, minZ = -186, maxZ = 90 },
	-- Пирс: короткая прямая ножка в середине и перекладина вдоль воды; к её концам от берега
	-- закручиваются два боковых входа дугой (Game/World).
	Pier = {
		StemWidth = 12,
		StemLength = 14,
		StemStart = -6,
		BarLength = 130,
		BarWidth = 12,
		SideWidth = 10,
		DeckHeight = 2.5,
		-- Белая линия: зашёл за неё — началась катсцена заброса (Controllers/Cast).
		LineInset = 3.6, -- от кромки перекладины до линии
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
	-- Место заброса одно на всех: середина перекладины у воды. LandZ — куда падает крючок.
	Cast = { X = 0, LandZ = 72 },
	-- Залив: белые скалы по бокам уходят в море и заворачивают вправо, за поворотом вода кончается.
	Bay = { minX = -280, maxX = 520, maxZ = 470 },
	-- Стеклянные ворота Кракена в полу между пирсом и аквариумами.
	Kraken = { X = 0, Z = -84, Radius = 20 },
}

-- Заброс (раздел 3.1): зашёл за линию → замах → полёт → замедление у воды → скилл-тест.
-- Маркер ходит по полосе вверх-вниз; высота 0..1 в момент тапа — оценка.
local Cast = {
	WindUp = 1.1, -- замах
	Flight = 1.5, -- полёт крючка до замедления
	BarPeriod = 1.5, -- секунд на полный ход маркера вверх и вниз
	Good = 0.62, -- от этой высоты — Good
	Perfect = 0.84, -- PERFECT
	FramePerfect = 0.955, -- FRAME PERFECT, радужный верх полосы
	Bonus = { normal = 1, good = 1.1, perfect = 1.25, frame = 1.5 } :: { [string]: number }, -- к глубине
	Luck = { normal = 1, good = 1.25, perfect = 1.75, frame = 3 } :: { [string]: number },
	TapLimit = 9, -- не тапнул за столько секунд — засчитан обычный бросок
	TapTolerance = 0.35, -- насколько время тапа у клиента может отличаться от сервера
	MaxPing = 0.6, -- сверх этого прощаем задержку сети, но не больше стольких секунд
	Cooldown = 0.6,
	-- После улова игрок появляется на пирсе ближе к своему аквариуму: сдвиг вдоль перекладины.
	ReturnShift = 18,
}

-- Погружение: счётчик глубины крутится DiveMin секунд и ещё DivePerZone за каждый биом.
local Dive = {
	DiveMin = 2.2,
	DivePerZone = 1.1,
	HatchTime = 5.2, -- икринка: поймали, силуэт крутится, редкость выбирается (Controllers/Hatch)
}

-- Икринки: какую вытянул, решает скилл-тест. Удача — та же, что Cast.Luck.
local Roe: { [string]: Types.Roe } = {
	normal = { name = "Pearl Roe", color = rgb(255, 170, 120) },
	good = { name = "Glowing Roe", color = rgb(90, 230, 190) },
	perfect = { name = "Golden Roe", color = rgb(255, 200, 60) },
	frame = { name = "Rainbow Roe", color = rgb(255, 90, 200) },
}

-- Удочки (раздел 4.5): 12 тиров, цена первой 0, дальше ×11 за тир. Деталей и прокачки нет:
-- все статы даёт новая удочка. depth — множитель глубины, luck — удачи, pull — во сколько раз
-- быстрее тянешь предметы на тренировке.
local ROD_NAMES = {
	"Bamboo Rod",
	"Driftwood Rod",
	"Copper Rod",
	"Coral Rod",
	"Tide Rod",
	"Storm Rod",
	"Frost Rod",
	"Magma Rod",
	"Phantom Rod",
	"Abyss Rod",
	"Kraken Rod",
	"Poseidon Rod",
}
local Rods = {}
for tier, name in ROD_NAMES do
	table.insert(Rods, {
		tier = tier,
		name = name,
		price = if tier == 1 then 0 else 150 * 11 ^ (tier - 2),
		depth = 1.9 ^ (tier - 1),
		luck = 1 + 0.35 * (tier - 1),
		pull = 1 + 0.15 * (tier - 1),
	})
end

-- Тренировка «Вытащи со дна» (раздел 3.6). Место у аквариума растёт по уровню тренировки:
-- 1 вытянутый предмет = +1 уровень. Этапы идут по порядку, внутри этапа — грейды.
-- grade.level — с какого уровня тренировки открывается грейд, gain — сила за предмет.
-- Новый этап добавляется сюда же: вид места рисует Systems/Training (STAGE_BUILDERS по id).
local Training = {
	PullInterval = 1.1, -- секунд между рывками в AFK; сам рывок сильнее с удочкой (Rods.pull)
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
	BelowOcean = "THE UNDERWORLD", -- следующее измерение, пока закрыто
	Fish = Fish,
	FishById = FishById,
	Sizes = Sizes,
	Mutations = Mutations,
	Harbor = Harbor,
	Cast = Cast,
	Dive = Dive,
	Roe = Roe,
	Rods = Rods,
	Training = Training,
	Economy = Economy,
})
