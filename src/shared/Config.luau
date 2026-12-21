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
	PlayArea = { minX = -210, maxX = 210, minZ = -210, maxZ = 90 },
	-- Пирс буквой Т: короткая ножка от берега и длинная перекладина вдоль воды.
	Pier = {
		StemWidth = 12,
		StemLength = 14,
		BarLength = 150,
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
})
