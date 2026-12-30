--!strict
-- Кто из рыб каким шоу окружён: цвета и набор действий. Рисует их client/VoxFx.
-- Чем реже рыба, тем больше действий и кубиков: число кубиков растёт с редкостью само.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local VoxShows = {}

-- Все меры — в долях длины рыбы, скорость — в оборотах в секунду.
export type Act = {
	kind: string,
	count: number,
	colors: { Color3 },
	radius: number?,
	height: number?, -- от середины рыбы
	speed: number?,
	tilt: number?,
	size: number?,
	power: number?, -- доля кубиков: 1 — кадр улова, меньше — рыба над головой
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Neon на солнце выбеливает светлые цвета, поэтому они взяты сочнее, чем должны выглядеть.
local COLORS: { [string]: { Color3 } } = {
	bubble = { rgb(130, 222, 255), rgb(70, 180, 255) },
	water = { rgb(40, 140, 255), rgb(90, 216, 255), rgb(150, 236, 255) },
	deep = { rgb(30, 80, 255), rgb(60, 180, 255), rgb(110, 70, 255) },
	sand = { rgb(255, 204, 104), rgb(232, 160, 70), rgb(255, 226, 150) },
	pink = { rgb(255, 84, 180), rgb(255, 150, 214), rgb(70, 206, 255) },
	coral = { rgb(255, 100, 80), rgb(255, 160, 60), rgb(255, 80, 150) },
	gold = { rgb(255, 184, 20), rgb(255, 220, 80), rgb(255, 126, 10) },
	volt = { rgb(40, 214, 255), rgb(255, 222, 40), rgb(200, 120, 255) },
	ghost = { rgb(50, 240, 214), rgb(130, 250, 240), rgb(50, 160, 255) },
	ink = { rgb(150, 50, 255), rgb(70, 230, 255), rgb(255, 70, 200) },
	city = { rgb(30, 230, 190), rgb(255, 184, 20), rgb(120, 255, 220) },
	leaf = { rgb(90, 220, 60), rgb(180, 240, 60), rgb(40, 170, 80) },
	swamp = { rgb(150, 230, 40), rgb(70, 170, 60), rgb(220, 200, 60) },
	toxic = { rgb(120, 255, 40), rgb(200, 255, 60), rgb(60, 220, 120) },
	snow = { rgb(170, 226, 255), rgb(110, 196, 255), rgb(210, 240, 255) },
	ice = { rgb(60, 200, 255), rgb(130, 230, 255), rgb(90, 130, 255) },
	aurora = { rgb(60, 255, 160), rgb(70, 190, 255), rgb(200, 90, 255) },
	lava = { rgb(255, 70, 10), rgb(255, 150, 20), rgb(255, 210, 60) },
	blood = { rgb(255, 30, 50), rgb(200, 20, 90), rgb(255, 110, 60) },
	rock = { rgb(90, 84, 104), rgb(255, 120, 30), rgb(60, 54, 70) },
	reef = { rgb(70, 214, 200), rgb(255, 110, 170), rgb(255, 190, 60) },
	party = {
		rgb(255, 90, 110),
		rgb(255, 210, 60),
		rgb(90, 236, 140),
		rgb(80, 170, 255),
		rgb(200, 110, 255),
	},
}

type Preset = {
	kind: string,
	count: number,
	radius: number?,
	height: number?,
	speed: number?,
	tilt: number?,
	size: number?,
}
local PRESETS: { [string]: Preset } = {
	rise = { kind = "drift", count = 12, size = 0.045, speed = 0.3 },
	fall = { kind = "drift", count = 14, size = 0.045, speed = -0.22 },
	low = { kind = "ring", count = 24, radius = 0.78, height = -0.32, speed = 0.2 },
	halo = { kind = "ring", count = 16, radius = 0.34, height = 0.5, speed = -0.35 },
	belt = { kind = "ring", count = 24, radius = 0.8, speed = 0.24, tilt = 0.32 },
	counter = { kind = "ring", count = 24, radius = 0.84, speed = -0.26, tilt = -0.36 },
	rays = { kind = "rays", count = 14, radius = 0.72, speed = 0.05 },
	coins = { kind = "coins", count = 10, radius = 0.86, speed = 0.12, size = 0.13 },
	bolts = { kind = "bolts", count = 4, radius = 0.98 },
	helix = { kind = "helix", count = 56, radius = 0.46, height = 1, speed = 0.45 },
	sonar = { kind = "sonar", count = 3, radius = 1.1, speed = 0.4 },
	rocks = { kind = "rocks", count = 9, radius = 0.92, speed = 0.07, size = 0.1 },
	storm = { kind = "storm", count = 26, radius = 0.42, height = 0.62 },
}

-- «цвета: действия: рыбы». Первые цвета идут и частицам в аквариуме.
local LINES = {
	-- Причал
	"bubble: rise: sardine anchovy",
	"sand: rise: hermit_crab",
	"sand: rise low: crab flounder",
	"pink: rise low: sea_snail",
	"gold: rise belt: pufferfish",
	"water: rise low halo: octopus",
	"volt: rise belt counter: stingray",
	"pink: rise helix: seahorse",
	"party: rise belt counter: parrotfish",
	"ink: rise halo bolts: jellyfish",
	"gold: rise rays coins: golden_koi",
	"water: rise low helix: baby_shark",
	"gold: rise rays coins halo: treasure_clam",
	"ghost: rise rays belt counter: ghost_shrimp",
	"ink: rise rays low bolts: dock_kraken",
	-- Риф
	"coral: rise: clownfish cleaner_shrimp",
	"bubble: rise: damselfish",
	"coral: rise low: starfish",
	"gold: rise belt: angelfish",
	"pink: rise low: sea_slug",
	"reef: rise low halo: sea_turtle",
	"leaf: rise belt: moray_eel",
	"party: rise belt: triggerfish",
	"blood: rise belt counter: lionfish",
	"aurora: rise belt halo: cuttlefish",
	"volt: rise sonar rays: manta_ray",
	"gold: rise rays belt: nautilus",
	"party: rise helix belt: reef_dragon",
	"ink: rise rays halo low: crystal_octopus",
	"party: rise helix rays counter: rainbow_eel",
	"reef: rise rocks low rays: coral_golem",
	-- Мангры
	"swamp: rise: mudskipper tadpole perch",
	"swamp: rise low: catfish crayfish",
	"coral: rise low: newt",
	"blood: rise belt: piranha",
	"pink: rise halo low: axolotl",
	"leaf: fall low: snapping_turtle",
	"volt: rise bolts belt: electric_eel",
	"water: rise belt sonar: archerfish",
	"leaf: fall belt rocks: gator_gar",
	"gold: rise coins low: giant_frog",
	"toxic: rise helix belt: swamp_serpent",
	"leaf: fall rocks low rays: moss_crocodile",
	"toxic: rise belt counter rays: bog_hydra",
	"leaf: fall rocks rays low halo: mangrove_titan",
	-- Синева
	"bubble: rise: tuna herring mackerel",
	"water: rise belt: flying_fish",
	"ink: rise low: squid",
	"water: rise belt: barracuda",
	"volt: rise belt counter: swordfish",
	"gold: rise halo rays: sunfish",
	"water: rise sonar halo: dolphin",
	"deep: rise sonar belt: hammerhead",
	"blood: rise belt counter: mako_shark",
	"water: rise sonar low rays: orca",
	"deep: rise sonar rays: blue_whale",
	"deep: rise helix belt rays: sea_serpent",
	"volt: rise bolts rays belt: thunder_manta",
	"volt: storm rays sonar: storm_whale",
	"deep: rise rays bolts belt counter: leviathan",
	-- Лёд
	"snow: fall: ice_cod krill arctic_char",
	"snow: fall low: penguin snow_crab",
	"snow: fall belt: walrus",
	"snow: fall halo: seal_pup",
	"ice: fall sonar: beluga",
	"party: fall helix: narwhal",
	"pink: fall halo low: sea_otter",
	"ice: fall belt counter: frost_shark",
	"volt: fall bolts low: ice_angler",
	"ice: fall rays halo: crystal_seahorse",
	"ice: fall rays low rocks: ice_kraken yeti_crab",
	"aurora: fall helix rays sonar: aurora_whale",
	"ice: fall rocks rays belt counter: glacier_leviathan",
	-- Вулкан
	"lava: rise: lava_eel ember_guppy ash_shrimp",
	"lava: rise low: magma_crab coal_urchin cinder_snail",
	"lava: rise belt: obsidian_ray salamander",
	"rock: rise low rocks: lava_turtle",
	"lava: rise halo rays: fire_angler",
	"lava: rise belt counter: blaze_barracuda",
	"lava: rise helix rays: phoenix_fish",
	"ink: rise low rays: obsidian_octopus",
	"lava: rise rocks rays belt: molten_megalodon",
	"lava: rise helix rays low: inferno_dragon",
	"lava: rise rays low bolts: volcano_kraken",
	"lava: rise rocks rays low bolts: rift_titan",
	-- Затонувший город
	"city: rise: marble_minnow mosaic_guppy",
	"gold: rise coins: coin_fish",
	"city: rise low: column_crab temple_shrimp",
	"sand: rise belt: amphora_eel scroll_ray",
	"city: rise helix: statue_seahorse",
	"gold: rise halo: harp_fish laurel_koi",
	"gold: rise low belt: gladiator_crab bronze_turtle",
	"ghost: rise halo helix: medusa_jelly",
	"water: rise belt halo: hippocampus",
	"gold: rise low halo: clockwork_crab",
	"pink: rise helix halo: siren_fish",
	"gold: rise coins sonar: golden_dolphin",
	"city: rise rays low: triton_guard",
	"gold: rise rays belt: sphinx_ray",
	"city: rise sonar rays rocks: mosaic_whale",
	"blood: rise rays belt counter: minotaur_shark",
	"party: rise coins rays low: royal_hydra",
	"aurora: rise helix rays halo: pegasus_seahorse",
	"ink: rise rays halo low bolts: oracle_octopus",
	"city: storm rays coins belt bolts: poseidon_colossus",
	-- Логово Кракена
	"pink: rise low: blobfish",
	"pink: rise halo: kissy_batfish",
	"gold: rise belt: knight_isopod",
	"ink: rise belt counter: gulper",
	"ghost: rise belt halo: rattlebones",
	"gold: rise coins low: mimic_chest",
	"blood: rise helix: vampire_squid",
	"blood: rise rays belt: demon_fish",
	"ghost: rise rays counter: ghost_captain",
	"volt: rise belt counter bolts: twin_shark",
	"ink: rise halo bolts: cyclops_urchin",
	"ink: rise rays low halo: baby_kraken",
	"gold: rise rays coins rocks: shipwreck_turtle",
	"ghost: rise rays halo belt counter: abyss_angel",
	"ink: rise rays coins low bolts: kraken_queen",
}

local SHOWS: { [string]: { Act } } = {}
for _, line in LINES do
	local paint, acts, ids = string.match(line, "^(%w+): ([%w ]+): ([%w_ ]+)$")
	for id in string.gmatch(ids :: string, "%S+") do
		local fish = Config.FishById[id]
		local rank = 1
		for i, rarity in Config.Rarities do
			if fish and rarity.id == fish.rarity then
				rank = i
			end
		end
		local show: { Act } = {}
		for name in string.gmatch(acts :: string, "%S+") do
			local preset = PRESETS[name]
			-- Монет, молний и волн больше не становится: их заметно и так.
			local grows = preset.kind == "drift" or preset.kind == "ring" or preset.kind == "rays"
			table.insert(show, {
				kind = preset.kind,
				count = if grows
					then math.floor(preset.count * (0.7 + 0.1 * rank) + 0.5)
					else preset.count,
				colors = COLORS[paint :: string],
				radius = preset.radius,
				height = preset.height,
				speed = preset.speed,
				tilt = preset.tilt,
				size = preset.size,
			})
		end
		SHOWS[id] = show
	end
end

function VoxShows.of(id: string): { Act }?
	return SHOWS[id]
end

return VoxShows
