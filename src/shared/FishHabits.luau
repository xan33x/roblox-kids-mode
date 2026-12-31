--!strict
-- Как вид живёт в аквариуме: плавает, сидит на дне или ходит по нему. Кто в природе не плавает,
-- тот и здесь не плавает. Сервер (Systems/AquariumDisplay) выбирает место, клиент
-- (Controllers/AquariumSwim) двигает.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local FishHabits = {}

export type Move = "swim" | "sit" | "walk"
-- Манера внутри вида движения:
--   swim: cruise — обычная рыба, hover — висит стоймя, low — стелется над дном,
--         prone — модель стоит на ногах, в воде ложится на живот;
--   sit:  still — не двигается, turn — изредка поворачивается, hop — подпрыгивает,
--         flat — модель стоит торчком, на дне лежит лицом вверх;
--   walk: step — вперёд, side — боком, как краб, crawl — ползёт на щупальцах,
--         skip — короткими прыжками.
export type Habit = { move: Move, style: string }

-- Все виды. Новый вид без записи плавает.
local LISTS: { { any } } = {
	{
		"swim",
		"cruise",
		"sardine pufferfish baby_shark clownfish sea_turtle lionfish manta_ray reef_dragon rainbow_eel "
			.. "piranha electric_eel gator_gar swamp_serpent tuna flying_fish swordfish hammerhead orca "
			.. "sea_serpent storm_whale leviathan ice_cod walrus narwhal frost_shark aurora_whale lava_eel "
			.. "fire_angler phoenix_fish molten_megalodon anchovy parrotfish golden_koi damselfish "
			.. "angelfish triggerfish cuttlefish tadpole perch archerfish herring mackerel barracuda "
			.. "sunfish dolphin mako_shark blue_whale thunder_manta krill arctic_char seal_pup beluga "
			.. "ice_angler ember_guppy blaze_barracuda gulper rattlebones demon_fish twin_shark "
			.. "shipwreck_turtle marble_minnow mosaic_guppy coin_fish harp_fish laurel_koi amphora_eel "
			.. "hippocampus siren_fish golden_dolphin mosaic_whale minotaur_shark",
	},
	{
		"swim",
		"hover",
		"seahorse jellyfish nautilus squid crystal_seahorse vampire_squid ghost_captain abyss_angel "
			.. "statue_seahorse medusa_jelly pegasus_seahorse",
	},
	{ "swim", "low", "catfish flounder stingray obsidian_ray blobfish scroll_ray sphinx_ray" },
	{ "swim", "prone", "penguin sea_otter" },
	{ "sit", "still", "treasure_clam coal_urchin" },
	{ "sit", "flat", "starfish" },
	{
		"sit",
		"turn",
		"coral_golem mangrove_titan rift_titan sea_snail cinder_snail sea_slug moray_eel poseidon_colossus",
	},
	{ "sit", "hop", "giant_frog inferno_dragon mimic_chest" },
	{
		"walk",
		"step",
		"ghost_shrimp cleaner_shrimp ash_shrimp hermit_crab crayfish newt axolotl salamander "
			.. "snapping_turtle lava_turtle moss_crocodile bog_hydra glacier_leviathan kissy_batfish "
			.. "knight_isopod temple_shrimp bronze_turtle triton_guard royal_hydra",
	},
	{
		"walk",
		"side",
		"crab magma_crab snow_crab yeti_crab column_crab gladiator_crab clockwork_crab",
	},
	{
		"walk",
		"crawl",
		"octopus crystal_octopus obsidian_octopus oracle_octopus dock_kraken ice_kraken volcano_kraken baby_kraken "
			.. "cyclops_urchin kraken_queen",
	},
	{ "walk", "skip", "mudskipper" },
}

local HABITS: { [string]: Habit } = {}
for _, list in LISTS do
	for id in string.gmatch(list[3], "%S+") do
		HABITS[id] = { move = list[1], style = list[2] }
	end
end

function FishHabits.of(id: string): Habit
	return HABITS[id] or { move = "swim", style = "cruise" }
end

-- Раскладка воды. Высоты — в координатах аквариума: 0 — земля, вход смотрит в −Z -------------

local A = Config.Harbor.Aquarium
local HX, HZ = A.Size.X / 2, A.Size.Z / 2

FishHabits.FLOOR = 1.9 -- верх невидимой плиты Sand, по ней ходит игрок
FishHabits.SURFACE = 1.5 + A.Size.Y * A.WaterFill -- гладь воды
FishHabits.SINK = 0.1 -- на столько сетка барханов утоплена в плиту

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Высота песка в точке. Форма — dune() из art/harbor/aquarium_decor.py: меняешь там, меняй и тут.
-- Пока сетки барханов нет (dunes = false), дно плоское.
function FishHabits.floor(x: number, z: number, dunes: boolean): number
	if not dunes then
		return FishHabits.FLOOR
	end
	local ax = math.abs(x)
	local side = smooth(HX - 7, HX - 0.5, ax) * 0.9
	local back = smooth(HZ - 8, HZ - 0.5, z) * 1.15
	local front = smooth(HZ - 5, HZ - 0.5, -z) * 0.55 * smooth(7, 12, ax)
	local ripple = 0.1
		+ 0.1 * math.sin(x * 0.42 + math.sin(z * 0.31) * 1.4) * math.cos(z * 0.36 - x * 0.11)
	-- У входа ровно.
	local path = 1 - (1 - smooth(5, 9, ax)) * (1 - smooth(-HZ + 5, -HZ + 11, z))
	return FishHabits.FLOOR - FishHabits.SINK + math.max(side, back, front) + ripple * path
end

return FishHabits
