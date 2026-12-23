--!strict
-- Создано скриптом art/harbor/sync.py, руками не править.
-- Размер и центр каждой модели гавани в студах относительно её нулевой точки.

export type Info = { category: string, size: Vector3, center: Vector3 }

local ModelInfo: { [string]: Info } = {
	aircraft_carrier = {
		category = "sea",
		size = Vector3.new(45, 43.023, 170),
		center = Vector3.new(-1.5, 16.511, -1),
	},
	airplane = {
		category = "sea",
		size = Vector3.new(36.25, 11.107, 32.859),
		center = Vector3.new(0, 2.855, 0.405),
	},
	aquarium_base = {
		category = "aquarium",
		size = Vector3.new(55.91, 1.5, 33.91),
		center = Vector3.new(0, 0.75, 0),
	},
	aquarium_column = {
		category = "aquarium",
		size = Vector3.new(2.088, 21, 2.088),
		center = Vector3.new(0, 10.5, 0),
	},
	aquarium_door = {
		category = "aquarium",
		size = Vector3.new(11.6, 13.22, 1.9),
		center = Vector3.new(0, 6.61, 0),
	},
	aquarium_rim = {
		category = "aquarium",
		size = Vector3.new(28.6, 1.18, 1.36),
		center = Vector3.new(0, 0, 0),
	},
	aquarium_rim_long = {
		category = "aquarium",
		size = Vector3.new(50.6, 1.18, 1.36),
		center = Vector3.new(0, 0, 0),
	},
	beach_ball = {
		category = "beach",
		size = Vector3.new(1.8, 1.785, 1.784),
		center = Vector3.new(0, 0.55, 0),
	},
	beach_crab = {
		category = "beach",
		size = Vector3.new(3.054, 1.747, 2.085),
		center = Vector3.new(0, 0.881, -0.076),
	},
	bollard = {
		category = "harbor",
		size = Vector3.new(3.72, 1.96, 2.707),
		center = Vector3.new(0.91, 0.98, 0.403),
	},
	bucket_copper = {
		category = "training",
		size = Vector3.new(5.12, 3.27, 4.659),
		center = Vector3.new(0, 1.635, 0.062),
	},
	bucket_diamond = {
		category = "training",
		size = Vector3.new(5.48, 3.2, 4.748),
		center = Vector3.new(0, 1.6, 0.017),
	},
	bucket_golden = {
		category = "training",
		size = Vector3.new(5, 5.608, 4.654),
		center = Vector3.new(0, 2.804, 0),
	},
	bucket_tin = {
		category = "training",
		size = Vector3.new(4.96, 5.436, 4.515),
		center = Vector3.new(0, 2.718, 0),
	},
	bucket_wooden = {
		category = "training",
		size = Vector3.new(5.507, 5.684, 4.247),
		center = Vector3.new(0.001, 2.842, 0),
	},
	buoy = {
		category = "harbor",
		size = Vector3.new(4.04, 7.74, 4.04),
		center = Vector3.new(0, 2.27, 0),
	},
	container_ship = {
		category = "sea",
		size = Vector3.new(22, 33, 124),
		center = Vector3.new(0, 12.5, 0),
	},
	coral_brain = {
		category = "aquarium",
		size = Vector3.new(4.44, 2.779, 3.977),
		center = Vector3.new(-0.033, 1.111, 0.011),
	},
	coral_branch = {
		category = "aquarium",
		size = Vector3.new(4.406, 4.13, 3.935),
		center = Vector3.new(-0.084, 2.065, 0.144),
	},
	coral_tube = {
		category = "aquarium",
		size = Vector3.new(3.663, 3.782, 3.397),
		center = Vector3.new(0.11, 1.891, -0.027),
	},
	crown = {
		category = "social",
		size = Vector3.new(4.687, 2.682, 4.58),
		center = Vector3.new(0, 1.349, 0.16),
	},
	die_gold = {
		category = "dice",
		size = Vector3.new(2, 2, 2),
		center = Vector3.new(0, 0, 0),
	},
	die_gray = {
		category = "dice",
		size = Vector3.new(2, 2, 2),
		center = Vector3.new(0, 0, 0),
	},
	die_rainbow = {
		category = "dice",
		size = Vector3.new(2, 2, 2),
		center = Vector3.new(0, 0, 0),
	},
	dog_kayak = {
		category = "beach",
		size = Vector3.new(5.758, 3.38, 7.2),
		center = Vector3.new(0, 1.49, 0),
	},
	donut_ring = {
		category = "beach",
		size = Vector3.new(4.705, 1.475, 4.706),
		center = Vector3.new(0.001, 0.375, -0.023),
	},
	egg = {
		category = "egg",
		size = Vector3.new(4.636, 6, 4.636),
		center = Vector3.new(0, 0, 0),
	},
	fence = {
		category = "harbor",
		size = Vector3.new(8.689, 4, 1.014),
		center = Vector3.new(0.026, 1.9, 0),
	},
	flamingo = {
		category = "beach",
		size = Vector3.new(6.509, 6.819, 7.551),
		center = Vector3.new(0, 2.981, -0.464),
	},
	gull_body = {
		category = "harbor",
		size = Vector3.new(0.613, 0.607, 2.679),
		center = Vector3.new(-0, 0.006, 0.013),
	},
	gull_wing = {
		category = "harbor",
		size = Vector3.new(2.5, 0.174, 1.06),
		center = Vector3.new(1.25, 0, -0.046),
	},
	helicopter = {
		category = "sea",
		size = Vector3.new(5.3, 9.273, 19.781),
		center = Vector3.new(0, 1.089, 5.436),
	},
	helicopter_rotor = {
		category = "sea",
		size = Vector3.new(21.9, 0.55, 21.9),
		center = Vector3.new(0, 0.075, 0),
	},
	item_banana_peel = {
		category = "items",
		size = Vector3.new(2.482, 1.373, 2.482),
		center = Vector3.new(0, 0.222, 0),
	},
	item_barrel = {
		category = "items",
		size = Vector3.new(1.371, 1.858, 1.456),
		center = Vector3.new(0, 0, -0.042),
	},
	item_broken_sunglasses = {
		category = "items",
		size = Vector3.new(2.432, 0.766, 1.32),
		center = Vector3.new(0.196, -0.057, 0.58),
	},
	item_captain_hat = {
		category = "items",
		size = Vector3.new(1.874, 0.978, 1.957),
		center = Vector3.new(0, 0.148, -0.044),
	},
	item_car_tire = {
		category = "items",
		size = Vector3.new(2.22, 2.233, 0.805),
		center = Vector3.new(0, 0, -0.042),
	},
	item_diving_helmet = {
		category = "items",
		size = Vector3.new(1.92, 2.045, 1.92),
		center = Vector3.new(0, 0.122, 0),
	},
	item_fish_bone = {
		category = "items",
		size = Vector3.new(2.524, 0.908, 0.46),
		center = Vector3.new(0.023, 0, 0),
	},
	item_flip_flop = {
		category = "items",
		size = Vector3.new(1.79, 0.547, 0.827),
		center = Vector3.new(-0.025, 0.033, 0),
	},
	item_message_in_a_bottle = {
		category = "items",
		size = Vector3.new(2.04, 0.843, 0.801),
		center = Vector3.new(0.16, 0.031, -0.021),
	},
	item_money_bag = {
		category = "items",
		size = Vector3.new(1.62, 1.842, 1.602),
		center = Vector3.new(-0.021, 0.023, -0.111),
	},
	item_old_bike = {
		category = "items",
		size = Vector3.new(2.78, 1.66, 1.049),
		center = Vector3.new(0, -0.094, -0.001),
	},
	item_old_boot = {
		category = "items",
		size = Vector3.new(2.069, 1.877, 1.031),
		center = Vector3.new(0.085, 0.158, -0.016),
	},
	item_old_compass = {
		category = "items",
		size = Vector3.new(1.6, 2.064, 0.38),
		center = Vector3.new(0, 0.238, -0.03),
	},
	item_old_phone = {
		category = "items",
		size = Vector3.new(1.124, 1.698, 0.23),
		center = Vector3.new(0.152, 0.099, -0.005),
	},
	item_pearl_clam = {
		category = "items",
		size = Vector3.new(1.962, 1.209, 1.311),
		center = Vector3.new(0, -0.073, 0.129),
	},
	item_rubber_duck = {
		category = "items",
		size = Vector3.new(2.017, 1.545, 1.174),
		center = Vector3.new(0.081, 0.137, -0.001),
	},
	item_rusty_anchor = {
		category = "items",
		size = Vector3.new(2.2, 2.287, 0.432),
		center = Vector3.new(0, 0.175, -0.003),
	},
	item_rusty_teapot = {
		category = "items",
		size = Vector3.new(2.371, 1.45, 1.43),
		center = Vector3.new(0.072, 0.105, -0.015),
	},
	item_seaweed_clump = {
		category = "items",
		size = Vector3.new(1.465, 1.655, 1.427),
		center = Vector3.new(0.006, -0.082, 0.025),
	},
	item_ship_cannon = {
		category = "items",
		size = Vector3.new(2.127, 1.694, 1.4),
		center = Vector3.new(0.069, -0.148, 0),
	},
	item_ship_wheel = {
		category = "items",
		size = Vector3.new(2.4, 2.4, 0.46),
		center = Vector3.new(0, 0, -0.07),
	},
	item_soda_bottle = {
		category = "items",
		size = Vector3.new(0.71, 1.76, 0.699),
		center = Vector3.new(0, 0.04, 0),
	},
	item_sunken_statue = {
		category = "items",
		size = Vector3.new(1.347, 2.31, 0.98),
		center = Vector3.new(0.048, 0.105, -0.02),
	},
	item_tin_can = {
		category = "items",
		size = Vector3.new(1.08, 1.263, 1.092),
		center = Vector3.new(0, 0.011, -0.014),
	},
	item_torn_suitcase = {
		category = "items",
		size = Vector3.new(1.98, 1.688, 0.785),
		center = Vector3.new(0, 0.089, -0.053),
	},
	item_toy_sailboat = {
		category = "items",
		size = Vector3.new(1.874, 2.16, 0.849),
		center = Vector3.new(0.065, 0.2, 0),
	},
	item_traffic_cone = {
		category = "items",
		size = Vector3.new(1.35, 1.78, 1.35),
		center = Vector3.new(0, 0.01, 0),
	},
	item_treasure_chest = {
		category = "items",
		size = Vector3.new(1.72, 1.838, 1.457),
		center = Vector3.new(0, 0.159, 0.039),
	},
	item_worn_sneaker = {
		category = "items",
		size = Vector3.new(2.14, 1.148, 0.928),
		center = Vector3.new(0.04, 0.074, -0.004),
	},
	jet_ski = {
		category = "sea",
		size = Vector3.new(2.499, 4.29, 6.2),
		center = Vector3.new(0, 1.645, 0),
	},
	kelp = {
		category = "aquarium",
		size = Vector3.new(2.901, 8.938, 2.403),
		center = Vector3.new(0.136, 4.469, -0.009),
	},
	kiosk = {
		category = "harbor",
		size = Vector3.new(13.422, 11.87, 10.222),
		center = Vector3.new(-0.091, 5.935, -0.869),
	},
	life_raft = {
		category = "sea",
		size = Vector3.new(7.537, 5.885, 7.537),
		center = Vector3.new(0, 2.458, 0),
	},
	like_stand = {
		category = "social",
		size = Vector3.new(3.1, 6.015, 3.1),
		center = Vector3.new(0, 3.007, -0),
	},
	lounger = {
		category = "beach",
		size = Vector3.new(2.38, 3.196, 6.076),
		center = Vector3.new(0, 1.498, 0.018),
	},
	lures = {
		category = "social",
		size = Vector3.new(0.76, 2.16, 1.524),
		center = Vector3.new(0, 0, 0),
	},
	merchant = {
		category = "harbor",
		size = Vector3.new(3.667, 7.625, 2.122),
		center = Vector3.new(-0.127, 3.792, 0.121),
	},
	oil_rig = {
		category = "sea",
		size = Vector3.new(60.654, 67, 48.908),
		center = Vector3.new(0.005, 23.5, 1.916),
	},
	order_board = {
		category = "social",
		size = Vector3.new(8.657, 9.272, 2.9),
		center = Vector3.new(0, 4.636, 0.06),
	},
	palm = {
		category = "harbor",
		size = Vector3.new(13.83, 15.469, 14.841),
		center = Vector3.new(3.035, 7.448, -0.125),
	},
	parasol = {
		category = "beach",
		size = Vector3.new(6.834, 8.29, 6.834),
		center = Vector3.new(0, 3.645, 0),
	},
	pier_arch = {
		category = "harbor",
		size = Vector3.new(17.085, 18.045, 4.253),
		center = Vector3.new(0.732, 7.022, 0.348),
	},
	pier_deck = {
		category = "harbor",
		size = Vector3.new(12.24, 1.104, 10),
		center = Vector3.new(0, -0.518, 0),
	},
	pier_lamp = {
		category = "harbor",
		size = Vector3.new(2.16, 9.18, 2.106),
		center = Vector3.new(0, 4.59, 0),
	},
	pier_pile = {
		category = "harbor",
		size = Vector3.new(1.766, 20.02, 1.676),
		center = Vector3.new(0.036, -6.597, -0.009),
	},
	pier_rail = {
		category = "harbor",
		size = Vector3.new(0.866, 3.24, 10.266),
		center = Vector3.new(0, 1.62, 0),
	},
	pirate_ship = {
		category = "sea",
		size = Vector3.new(16.2, 35.6, 49.148),
		center = Vector3.new(0, 15.2, -3.522),
	},
	rock = {
		category = "aquarium",
		size = Vector3.new(6.456, 2.704, 4.574),
		center = Vector3.new(0.128, 1.352, -0.137),
	},
	rod_abyss = {
		category = "rods",
		size = Vector3.new(0.89, 1.26, 2.66),
		center = Vector3.new(0.085, -0.22, 0.11),
	},
	rod_bamboo = {
		category = "rods",
		size = Vector3.new(0.801, 1.22, 2.433),
		center = Vector3.new(0.13, -0.19, -0.116),
	},
	rod_barrel = {
		category = "harbor",
		size = Vector3.new(2.733, 9.153, 2.733),
		center = Vector3.new(0, 4.577, 0),
	},
	rod_copper = {
		category = "rods",
		size = Vector3.new(0.8, 1.044, 2.3),
		center = Vector3.new(0.13, -0.308, -0.07),
	},
	rod_coral = {
		category = "rods",
		size = Vector3.new(0.898, 1.275, 2.514),
		center = Vector3.new(0.081, -0.192, 0.034),
	},
	rod_driftwood = {
		category = "rods",
		size = Vector3.new(0.8, 1.253, 2.322),
		center = Vector3.new(0.13, -0.184, -0.052),
	},
	rod_frost = {
		category = "rods",
		size = Vector3.new(0.8, 1.095, 2.573),
		center = Vector3.new(0.13, -0.238, 0.067),
	},
	rod_kraken = {
		category = "rods",
		size = Vector3.new(0.822, 1.182, 2.737),
		center = Vector3.new(0.119, -0.259, 0.148),
	},
	rod_magma = {
		category = "rods",
		size = Vector3.new(0.849, 1.175, 2.538),
		center = Vector3.new(0.106, -0.253, 0.049),
	},
	rod_parts = {
		category = "social",
		size = Vector3.new(0.4343, 0.441, 0.5556),
		center = Vector3.new(0, 0, 0),
	},
	rod_phantom = {
		category = "rods",
		size = Vector3.new(0.811, 1.11, 2.62),
		center = Vector3.new(0.124, -0.285, 0.09),
	},
	rod_poseidon = {
		category = "rods",
		size = Vector3.new(1.006, 1.13, 2.96),
		center = Vector3.new(0.027, -0.305, 0.26),
	},
	rod_storm = {
		category = "rods",
		size = Vector3.new(0.8, 1.024, 2.54),
		center = Vector3.new(0.13, -0.282, 0.05),
	},
	rod_tide = {
		category = "rods",
		size = Vector3.new(0.834, 1.123, 2.552),
		center = Vector3.new(0.113, -0.279, 0.056),
	},
	sand_bucket = {
		category = "beach",
		size = Vector3.new(2.214, 2.688, 1.957),
		center = Vector3.new(-0.087, 1.344, 0.029),
	},
	sand_castle = {
		category = "beach",
		size = Vector3.new(7.24, 6.3, 6.825),
		center = Vector3.new(0.033, 2.95, 0.088),
	},
	spawn_plaza = {
		category = "beach",
		size = Vector3.new(10.6, 1.13, 10.6),
		center = Vector3.new(0, -0.035, 0),
	},
	starfish = {
		category = "beach",
		size = Vector3.new(1.634, 0.39, 1.566),
		center = Vector3.new(-0.004, 0.14, 0.077),
	},
	sunken_plane = {
		category = "sea",
		size = Vector3.new(17.073, 15.842, 9.79),
		center = Vector3.new(1.568, 3.174, 0.095),
	},
	swim_ring = {
		category = "beach",
		size = Vector3.new(4.581, 1.32, 4.581),
		center = Vector3.new(0, 0.34, 0),
	},
	yacht = {
		category = "sea",
		size = Vector3.new(7.997, 13.408, 32.048),
		center = Vector3.new(0, 5.104, -0.024),
	},
}

return ModelInfo
