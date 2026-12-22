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
		size = Vector3.new(33.91, 1.5, 33.91),
		center = Vector3.new(0, 0.75, 0),
	},
	aquarium_column = {
		category = "aquarium",
		size = Vector3.new(2.088, 45, 2.088),
		center = Vector3.new(0, 22.5, 0),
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
	lounger = {
		category = "beach",
		size = Vector3.new(2.38, 3.196, 6.076),
		center = Vector3.new(0, 1.498, 0.018),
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
	rod_barrel = {
		category = "harbor",
		size = Vector3.new(2.733, 9.153, 2.733),
		center = Vector3.new(0, 4.577, 0),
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
