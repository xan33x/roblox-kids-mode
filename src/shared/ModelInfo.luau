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
	airship_cabin = {
		category = "sea",
		size = Vector3.new(15.948, 6.455, 21.9),
		center = Vector3.new(0, -10.342, -4.65),
	},
	airship_hull = {
		category = "sea",
		size = Vector3.new(22.723, 22.74, 71.228),
		center = Vector3.new(0, 0, -0.514),
	},
	airship_prop = {
		category = "sea",
		size = Vector3.new(3.84, 3.84, 0.95),
		center = Vector3.new(0, 0, 0.275),
	},
	anemone = {
		category = "aquarium",
		size = Vector3.new(4.48, 2.845, 3.957),
		center = Vector3.new(0.044, 1.423, 0.067),
	},
	aquarium_base = {
		category = "aquarium",
		size = Vector3.new(55.91, 1.5, 41.91),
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
	aquarium_ramp = {
		category = "aquarium",
		size = Vector3.new(11.12, 2.511, 10.095),
		center = Vector3.new(0, 1.029, -5.013),
	},
	aquarium_rim = {
		category = "aquarium",
		size = Vector3.new(36.6, 1.18, 1.36),
		center = Vector3.new(0, 0, 0),
	},
	aquarium_rim_long = {
		category = "aquarium",
		size = Vector3.new(50.6, 1.18, 1.36),
		center = Vector3.new(0, 0, 0),
	},
	aquarium_sand = {
		category = "aquarium",
		size = Vector3.new(51.4, 1.363, 37.4),
		center = Vector3.new(0, 0.817, 0),
	},
	aquarium_sill = {
		category = "aquarium",
		size = Vector3.new(19.8, 1.18, 1.36),
		center = Vector3.new(0, 0, 0),
	},
	aquarium_water = {
		category = "aquarium",
		size = Vector3.new(51.3, 0.02, 37.3),
		center = Vector3.new(0, 0, 0),
	},
	arm_ice = {
		category = "orbit",
		size = Vector3.new(3.927, 4.964, 3.141),
		center = Vector3.new(-0.426, 0.008, -0.092),
	},
	beach_ball = {
		category = "beach",
		size = Vector3.new(1.835, 1.836, 1.802),
		center = Vector3.new(0.001, 0.55, 0),
	},
	beach_crab = {
		category = "beach",
		size = Vector3.new(3.054, 1.747, 2.085),
		center = Vector3.new(0, 0.881, -0.076),
	},
	bird_gull = {
		category = "harbor",
		size = Vector3.new(5.194, 4.96, 2.438),
		center = Vector3.new(0, 1.8, -0.006),
	},
	bird_nest = {
		category = "nature",
		size = Vector3.new(6.594, 2.185, 6.44),
		center = Vector3.new(0.149, 0.788, -0.01),
	},
	bird_pelican = {
		category = "harbor",
		size = Vector3.new(7.355, 5.28, 4.334),
		center = Vector3.new(0, 1.769, -0.633),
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
	burrow_hole = {
		category = "nature",
		size = Vector3.new(5.273, 1.206, 5.273),
		center = Vector3.new(-0.182, 0.308, 0),
	},
	burrow_ridge = {
		category = "nature",
		size = Vector3.new(3.8, 0.962, 5.818),
		center = Vector3.new(0, 0.191, -0.091),
	},
	container_ship = {
		category = "sea",
		size = Vector3.new(23.2, 35.406, 124.172),
		center = Vector3.new(0, 13.703, -0.064),
	},
	coral_brain = {
		category = "aquarium",
		size = Vector3.new(4.143, 2.442, 3.748),
		center = Vector3.new(-0.053, 1.064, -0.054),
	},
	coral_branch = {
		category = "aquarium",
		size = Vector3.new(4.359, 4.038, 4.41),
		center = Vector3.new(-0.11, 2.019, 0.031),
	},
	coral_tube = {
		category = "aquarium",
		size = Vector3.new(3.472, 4.774, 3.553),
		center = Vector3.new(-0.015, 2.387, 0.036),
	},
	crab_body = {
		category = "beach",
		size = Vector3.new(2.189, 1.444, 1.697),
		center = Vector3.new(0, 0.965, -0.175),
	},
	crab_claw = {
		category = "beach",
		size = Vector3.new(0.453, 0.6, 1.158),
		center = Vector3.new(-0, 0.015, -0.545),
	},
	crab_leg = {
		category = "beach",
		size = Vector3.new(1.076, 0.813, 0.224),
		center = Vector3.new(0.44, -0.118, 0),
	},
	crab_pincer = {
		category = "beach",
		size = Vector3.new(0.252, 0.301, 0.763),
		center = Vector3.new(0, 0.026, -0.255),
	},
	crown = {
		category = "social",
		size = Vector3.new(4.687, 2.682, 4.58),
		center = Vector3.new(0, 1.349, 0.16),
	},
	den_collar = {
		category = "nature",
		size = Vector3.new(8.7, 1.213, 8.7),
		center = Vector3.new(4.35, -0.193, 4.35),
	},
	den_lock = {
		category = "nature",
		size = Vector3.new(6.16, 0.94, 6.16),
		center = Vector3.new(0, -0.03, 0),
	},
	den_petal = {
		category = "nature",
		size = Vector3.new(12.871, 0.566, 11.266),
		center = Vector3.new(8.283, -0.137, 0),
	},
	den_rim = {
		category = "nature",
		size = Vector3.new(25.4, 1.888, 25.4),
		center = Vector3.new(12.7, -0.756, 12.7),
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
	die_royal = {
		category = "dice",
		size = Vector3.new(2, 2, 2),
		center = Vector3.new(0, 0, 0),
	},
	dive_cliff_atlantis_a = {
		category = "dive",
		size = Vector3.new(48.3, 34.982, 15.993),
		center = Vector3.new(1.159, -0.491, -2.704),
	},
	dive_cliff_atlantis_b = {
		category = "dive",
		size = Vector3.new(46.844, 34.992, 18.706),
		center = Vector3.new(-0.454, -0.496, -1.347),
	},
	dive_cliff_frozen_a = {
		category = "dive",
		size = Vector3.new(48.086, 48.998, 24.918),
		center = Vector3.new(0.545, 0.351, -0.648),
	},
	dive_cliff_frozen_b = {
		category = "dive",
		size = Vector3.new(45.97, 48.608, 24.971),
		center = Vector3.new(1.187, -0.027, -1.23),
	},
	dive_cliff_mangrove_a = {
		category = "dive",
		size = Vector3.new(46.785, 59.947, 21.596),
		center = Vector3.new(0.492, 4.4, -1.907),
	},
	dive_cliff_mangrove_b = {
		category = "dive",
		size = Vector3.new(45.469, 50.409, 21.223),
		center = Vector3.new(-0.203, 4.923, -2.71),
	},
	dive_cliff_ocean_a = {
		category = "dive",
		size = Vector3.new(45.422, 43.599, 14.65),
		center = Vector3.new(-0.589, 1.113, -3.337),
	},
	dive_cliff_ocean_b = {
		category = "dive",
		size = Vector3.new(45.432, 46.574, 15.502),
		center = Vector3.new(-0.577, 2.463, -2.898),
	},
	dive_cliff_pier_a = {
		category = "dive",
		size = Vector3.new(46.895, 49.811, 23.504),
		center = Vector3.new(0.071, 3.924, -1.887),
	},
	dive_cliff_pier_b = {
		category = "dive",
		size = Vector3.new(47.385, 50.873, 23.015),
		center = Vector3.new(0.402, 4.777, -2.424),
	},
	dive_cliff_reef_a = {
		category = "dive",
		size = Vector3.new(53.104, 51.108, 23.983),
		center = Vector3.new(3.198, 3.833, -1.073),
	},
	dive_cliff_reef_b = {
		category = "dive",
		size = Vector3.new(46.192, 47.347, 24.141),
		center = Vector3.new(-0.012, 2.652, -1.797),
	},
	dive_cliff_volcanic_a = {
		category = "dive",
		size = Vector3.new(46, 39, 19.549),
		center = Vector3.new(0, 0, 1.003),
	},
	dive_cliff_volcanic_b = {
		category = "dive",
		size = Vector3.new(46, 39, 18.504),
		center = Vector3.new(0, 0, 0.524),
	},
	dive_land_atlantis = {
		category = "dive",
		size = Vector3.new(41.881, 48.495, 21.536),
		center = Vector3.new(0.173, 8.991, 4.56),
	},
	dive_land_atlantis_1 = {
		category = "dive",
		size = Vector3.new(49.56, 42.554, 20.015),
		center = Vector3.new(0.069, 5.973, 5.256),
	},
	dive_land_atlantis_3 = {
		category = "dive",
		size = Vector3.new(39.528, 50.207, 19.464),
		center = Vector3.new(0.583, 9.985, 4.668),
	},
	dive_land_frozen = {
		category = "dive",
		size = Vector3.new(36.335, 46.299, 18.205),
		center = Vector3.new(-0.408, 7.851, 4.809),
	},
	dive_land_frozen_1 = {
		category = "dive",
		size = Vector3.new(38.458, 37.588, 20.549),
		center = Vector3.new(-0.278, 3.52, 5.725),
	},
	dive_land_frozen_3 = {
		category = "dive",
		size = Vector3.new(39.507, 45.279, 22.442),
		center = Vector3.new(-0.279, 7.358, 4.361),
	},
	dive_land_mangrove = {
		category = "dive",
		size = Vector3.new(34.951, 36.788, 18.259),
		center = Vector3.new(0.107, 3.237, 5.387),
	},
	dive_land_mangrove_1 = {
		category = "dive",
		size = Vector3.new(39.404, 42.948, 21.993),
		center = Vector3.new(-0.9, 6.249, 4.606),
	},
	dive_land_mangrove_3 = {
		category = "dive",
		size = Vector3.new(38.075, 43.365, 24.779),
		center = Vector3.new(-0.251, 6.786, 4.376),
	},
	dive_land_ocean = {
		category = "dive",
		size = Vector3.new(44.705, 30.041, 19.952),
		center = Vector3.new(-2.959, -0.401, 5.2),
	},
	dive_land_ocean_1 = {
		category = "dive",
		size = Vector3.new(39.571, 33.094, 18.765),
		center = Vector3.new(-0.155, 1.497, 5.96),
	},
	dive_land_ocean_3 = {
		category = "dive",
		size = Vector3.new(41.221, 44.196, 19.604),
		center = Vector3.new(-0.02, 6.714, 3.532),
	},
	dive_land_pier = {
		category = "dive",
		size = Vector3.new(35.267, 23.465, 20.722),
		center = Vector3.new(-0.141, -3.592, 5.773),
	},
	dive_land_pier_1 = {
		category = "dive",
		size = Vector3.new(34.071, 42.818, 17.06),
		center = Vector3.new(0.575, 6.245, 5.331),
	},
	dive_land_pier_3 = {
		category = "dive",
		size = Vector3.new(38.689, 40.165, 22.048),
		center = Vector3.new(-0.099, 4.778, 5.651),
	},
	dive_land_reef = {
		category = "dive",
		size = Vector3.new(37.432, 42.129, 16.232),
		center = Vector3.new(-0.699, -4.345, 2.901),
	},
	dive_land_reef_1 = {
		category = "dive",
		size = Vector3.new(36.327, 42.161, 18.099),
		center = Vector3.new(-0.218, 5.744, 4.772),
	},
	dive_land_reef_3 = {
		category = "dive",
		size = Vector3.new(39.74, 47.458, 17.882),
		center = Vector3.new(0.175, 8.593, 5.227),
	},
	dive_land_volcanic = {
		category = "dive",
		size = Vector3.new(38.556, 38.913, 22.415),
		center = Vector3.new(0.035, 4.215, 7.077),
	},
	dive_land_volcanic_1 = {
		category = "dive",
		size = Vector3.new(40.816, 46.192, 20.8),
		center = Vector3.new(0.167, 7.734, 4.997),
	},
	dive_land_volcanic_3 = {
		category = "dive",
		size = Vector3.new(38.646, 37.822, 20.042),
		center = Vector3.new(0.025, 3.668, 5.312),
	},
	dive_nest_atlantis = {
		category = "dive",
		size = Vector3.new(30.584, 31.538, 24.402),
		center = Vector3.new(-0.161, -3.169, -0.18),
	},
	dive_nest_atlantis_1 = {
		category = "dive",
		size = Vector3.new(32.637, 32.781, 23.744),
		center = Vector3.new(-0.012, -2.489, 0.458),
	},
	dive_nest_atlantis_3 = {
		category = "dive",
		size = Vector3.new(31.657, 33.785, 24.988),
		center = Vector3.new(-0.461, -1.995, -0.432),
	},
	dive_nest_frozen = {
		category = "dive",
		size = Vector3.new(31.567, 28.713, 25.029),
		center = Vector3.new(-0.172, -4.136, 0.112),
	},
	dive_nest_frozen_1 = {
		category = "dive",
		size = Vector3.new(31.813, 28.566, 24.283),
		center = Vector3.new(0.277, -4.023, 0.154),
	},
	dive_nest_frozen_3 = {
		category = "dive",
		size = Vector3.new(31.758, 33.626, 23.988),
		center = Vector3.new(-0.359, -1.717, 0.068),
	},
	dive_nest_mangrove = {
		category = "dive",
		size = Vector3.new(32.302, 32.922, 25.031),
		center = Vector3.new(-0.692, -2.388, 0.009),
	},
	dive_nest_mangrove_1 = {
		category = "dive",
		size = Vector3.new(31.376, 36.136, 24.941),
		center = Vector3.new(0.02, -0.736, 0.076),
	},
	dive_nest_mangrove_3 = {
		category = "dive",
		size = Vector3.new(32.822, 33.492, 24.836),
		center = Vector3.new(-0.304, -1.285, 0.159),
	},
	dive_nest_ocean = {
		category = "dive",
		size = Vector3.new(32.863, 29.029, 27.011),
		center = Vector3.new(-0.296, -3.787, -0.543),
	},
	dive_nest_ocean_1 = {
		category = "dive",
		size = Vector3.new(31.853, 31.42, 25.69),
		center = Vector3.new(-0.098, -2.467, -0.198),
	},
	dive_nest_ocean_3 = {
		category = "dive",
		size = Vector3.new(31.79, 29.252, 25.154),
		center = Vector3.new(-0.214, -4.132, 0.458),
	},
	dive_nest_pier = {
		category = "dive",
		size = Vector3.new(31.261, 25.333, 24.261),
		center = Vector3.new(-0.106, -6.389, 0.115),
	},
	dive_nest_pier_1 = {
		category = "dive",
		size = Vector3.new(31.222, 34.906, 25.055),
		center = Vector3.new(0.18, -1.231, 0.047),
	},
	dive_nest_pier_3 = {
		category = "dive",
		size = Vector3.new(31.174, 31.452, 24.829),
		center = Vector3.new(0.709, -3.457, -0.849),
	},
	dive_nest_reef = {
		category = "dive",
		size = Vector3.new(32.971, 25.666, 23.819),
		center = Vector3.new(0.376, -5.901, 0.192),
	},
	dive_nest_reef_1 = {
		category = "dive",
		size = Vector3.new(30.964, 25.795, 24.687),
		center = Vector3.new(-0.245, -5.831, -0.224),
	},
	dive_nest_reef_3 = {
		category = "dive",
		size = Vector3.new(32.003, 27.046, 25.795),
		center = Vector3.new(-0.179, -5.255, -1.041),
	},
	dive_nest_volcanic = {
		category = "dive",
		size = Vector3.new(32.391, 29.566, 25.486),
		center = Vector3.new(0.151, -3.583, -0.087),
	},
	dive_nest_volcanic_1 = {
		category = "dive",
		size = Vector3.new(32.421, 31.05, 24.036),
		center = Vector3.new(-0.17, -3.001, -0.115),
	},
	dive_nest_volcanic_3 = {
		category = "dive",
		size = Vector3.new(31.676, 28.695, 24.551),
		center = Vector3.new(-0.123, -3.948, 0.086),
	},
	dive_perch_pier = {
		category = "dive",
		size = Vector3.new(13.07, 10.722, 8.511),
		center = Vector3.new(-0.775, -1.621, 2.045),
	},
	dive_perch_reef = {
		category = "dive",
		size = Vector3.new(13.183, 8.749, 8.448),
		center = Vector3.new(0.12, -2.568, 2.337),
	},
	dive_shelf_atlantis_a = {
		category = "dive",
		size = Vector3.new(20.393, 25.019, 14.656),
		center = Vector3.new(0.154, 1.383, 4.488),
	},
	dive_shelf_atlantis_b = {
		category = "dive",
		size = Vector3.new(22.516, 26.418, 15.014),
		center = Vector3.new(-0.37, 2.076, 4.5),
	},
	dive_shelf_frozen_a = {
		category = "dive",
		size = Vector3.new(21.633, 24.457, 13.092),
		center = Vector3.new(0.498, 1.064, 3.685),
	},
	dive_shelf_frozen_b = {
		category = "dive",
		size = Vector3.new(21.667, 19.306, 13.54),
		center = Vector3.new(0.03, -1.333, 3.747),
	},
	dive_shelf_mangrove_a = {
		category = "dive",
		size = Vector3.new(20.494, 13.704, 13.571),
		center = Vector3.new(0.11, -4.401, 3.946),
	},
	dive_shelf_mangrove_b = {
		category = "dive",
		size = Vector3.new(21.879, 22.6, 16.649),
		center = Vector3.new(0.286, 0.27, 3.537),
	},
	dive_shelf_ocean_a = {
		category = "dive",
		size = Vector3.new(20.839, 26.144, 12.582),
		center = Vector3.new(-0.012, 1.903, 3.605),
	},
	dive_shelf_ocean_b = {
		category = "dive",
		size = Vector3.new(22.26, 23.644, 13.678),
		center = Vector3.new(-0.116, 0.602, 3.475),
	},
	dive_shelf_pier_a = {
		category = "dive",
		size = Vector3.new(19.988, 15.279, 13.78),
		center = Vector3.new(-0.322, -3.805, 4.078),
	},
	dive_shelf_pier_b = {
		category = "dive",
		size = Vector3.new(23.688, 20.14, 15.076),
		center = Vector3.new(0.249, -0.78, 4.445),
	},
	dive_shelf_pier_c = {
		category = "dive",
		size = Vector3.new(20.22, 15.091, 13.473),
		center = Vector3.new(0.215, -2.955, 3.71),
	},
	dive_shelf_pier_d = {
		category = "dive",
		size = Vector3.new(19.66, 15.773, 13.393),
		center = Vector3.new(0.119, -2.523, 3.119),
	},
	dive_shelf_reef_a = {
		category = "dive",
		size = Vector3.new(19.866, 18.768, 14.186),
		center = Vector3.new(-0.253, -2.205, 3.925),
	},
	dive_shelf_reef_b = {
		category = "dive",
		size = Vector3.new(23.139, 17.652, 15.243),
		center = Vector3.new(0.502, -2.358, 4.317),
	},
	dive_shelf_reef_c = {
		category = "dive",
		size = Vector3.new(19.409, 15.484, 13.651),
		center = Vector3.new(0.261, -2.72, 3.429),
	},
	dive_shelf_reef_d = {
		category = "dive",
		size = Vector3.new(19.263, 16.465, 13.191),
		center = Vector3.new(0.248, -2.188, 3.785),
	},
	dive_shelf_volcanic_a = {
		category = "dive",
		size = Vector3.new(21.212, 23.251, 13.471),
		center = Vector3.new(-0.111, 0.575, 4.034),
	},
	dive_shelf_volcanic_b = {
		category = "dive",
		size = Vector3.new(22.596, 20.19, 14.488),
		center = Vector3.new(-0.242, -1.92, 4.124),
	},
	dive_spur_atlantis_1 = {
		category = "dive",
		size = Vector3.new(17.823, 21.068, 11.149),
		center = Vector3.new(0.285, 1.496, 3.096),
	},
	dive_spur_atlantis_2 = {
		category = "dive",
		size = Vector3.new(18.549, 18.443, 10.251),
		center = Vector3.new(-0.293, 0.102, 3.418),
	},
	dive_spur_atlantis_3 = {
		category = "dive",
		size = Vector3.new(18.62, 23.402, 10.899),
		center = Vector3.new(-0.179, 2.457, 3.12),
	},
	dive_spur_frozen_1 = {
		category = "dive",
		size = Vector3.new(18.014, 13.541, 11.323),
		center = Vector3.new(-0.403, -2.316, 3.334),
	},
	dive_spur_frozen_2 = {
		category = "dive",
		size = Vector3.new(17.789, 21.773, 12.174),
		center = Vector3.new(-0.24, 1.768, 2.636),
	},
	dive_spur_frozen_3 = {
		category = "dive",
		size = Vector3.new(17.964, 22.532, 11.203),
		center = Vector3.new(0.167, 2.118, 3.262),
	},
	dive_spur_mangrove_1 = {
		category = "dive",
		size = Vector3.new(18.022, 26.465, 10.66),
		center = Vector3.new(0.324, 4.062, 3.142),
	},
	dive_spur_mangrove_2 = {
		category = "dive",
		size = Vector3.new(18.086, 22.132, 11.306),
		center = Vector3.new(0.068, 1.924, 3.202),
	},
	dive_spur_mangrove_3 = {
		category = "dive",
		size = Vector3.new(17.491, 22.65, 11.37),
		center = Vector3.new(-0.045, 2.197, 3.153),
	},
	dive_spur_ocean_1 = {
		category = "dive",
		size = Vector3.new(18.026, 20.304, 11.831),
		center = Vector3.new(-0.073, 0.933, 2.876),
	},
	dive_spur_ocean_2 = {
		category = "dive",
		size = Vector3.new(17.529, 21.822, 11.061),
		center = Vector3.new(0.122, 1.745, 3.301),
	},
	dive_spur_ocean_3 = {
		category = "dive",
		size = Vector3.new(18.388, 20.851, 11.115),
		center = Vector3.new(0.326, 1.369, 3.082),
	},
	dive_spur_pier_1 = {
		category = "dive",
		size = Vector3.new(18.882, 13.677, 11.386),
		center = Vector3.new(-0.047, -1.998, 3.427),
	},
	dive_spur_pier_2 = {
		category = "dive",
		size = Vector3.new(18.067, 17.163, 10.55),
		center = Vector3.new(0.15, -0.25, 2.821),
	},
	dive_spur_pier_3 = {
		category = "dive",
		size = Vector3.new(19.701, 14.767, 11.706),
		center = Vector3.new(-0.215, -1.499, 2.859),
	},
	dive_spur_reef_1 = {
		category = "dive",
		size = Vector3.new(18.438, 12.128, 10.908),
		center = Vector3.new(-0.028, -2.59, 3.159),
	},
	dive_spur_reef_2 = {
		category = "dive",
		size = Vector3.new(18.434, 16.835, 11.838),
		center = Vector3.new(0.373, -0.316, 3.792),
	},
	dive_spur_reef_3 = {
		category = "dive",
		size = Vector3.new(18.727, 16.107, 11.152),
		center = Vector3.new(0.122, -0.981, 2.925),
	},
	dive_spur_volcanic_1 = {
		category = "dive",
		size = Vector3.new(17.379, 17.45, 10.938),
		center = Vector3.new(0.128, -0.425, 3.134),
	},
	dive_spur_volcanic_2 = {
		category = "dive",
		size = Vector3.new(18.841, 16.922, 13.175),
		center = Vector3.new(0.212, -0.612, 3.013),
	},
	dive_spur_volcanic_3 = {
		category = "dive",
		size = Vector3.new(18.465, 19.155, 11.883),
		center = Vector3.new(-0.086, 0.447, 3.555),
	},
	dog_kayak = {
		category = "beach",
		size = Vector3.new(5.758, 3.38, 7.2),
		center = Vector3.new(0, 1.49, 0),
	},
	donut_ring = {
		category = "beach",
		size = Vector3.new(4.73, 1.527, 4.73),
		center = Vector3.new(0, 0.379, 0),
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
	find_anchor = {
		category = "dive",
		size = Vector3.new(6.915, 6.696, 3.683),
		center = Vector3.new(-0.323, 2.898, 0.154),
	},
	find_backpack = {
		category = "dive",
		size = Vector3.new(6.166, 7.258, 4.071),
		center = Vector3.new(-0.069, 3.179, 0.114),
	},
	find_board = {
		category = "dive",
		size = Vector3.new(5.799, 6.38, 3.932),
		center = Vector3.new(-0.267, 2.74, 0.335),
	},
	find_bottle = {
		category = "dive",
		size = Vector3.new(6.185, 3.914, 3.497),
		center = Vector3.new(0.025, 1.371, 0.209),
	},
	find_camera = {
		category = "dive",
		size = Vector3.new(6.273, 4.561, 3.865),
		center = Vector3.new(-0.075, 1.831, 0.179),
	},
	find_clock = {
		category = "dive",
		size = Vector3.new(5.11, 6.512, 3.534),
		center = Vector3.new(-0.001, 2.806, 0.093),
	},
	find_crab = {
		category = "dive",
		size = Vector3.new(1.58, 1.053, 0.809),
		center = Vector3.new(0, 0.068, 0.085),
	},
	find_helmet = {
		category = "dive",
		size = Vector3.new(6.282, 7.07, 4.565),
		center = Vector3.new(0.045, 3.085, 0.075),
	},
	find_phone = {
		category = "dive",
		size = Vector3.new(5.397, 7.529, 3.043),
		center = Vector3.new(-0.184, 3.315, 0.07),
	},
	find_robot = {
		category = "dive",
		size = Vector3.new(5.182, 6.465, 3.654),
		center = Vector3.new(-0.056, 2.783, 0.208),
	},
	find_sneaker = {
		category = "dive",
		size = Vector3.new(6.147, 4.922, 3.189),
		center = Vector3.new(-0.085, 2.011, 0.091),
	},
	find_submarine = {
		category = "dive",
		size = Vector3.new(7.197, 5.441, 3.61),
		center = Vector3.new(0.011, 2.271, 0.065),
	},
	find_teapot = {
		category = "dive",
		size = Vector3.new(6.922, 4.743, 4.254),
		center = Vector3.new(-0.127, 1.922, 0.28),
	},
	find_ukulele = {
		category = "dive",
		size = Vector3.new(5.83, 7.242, 3.722),
		center = Vector3.new(-0.269, 3.171, 0.254),
	},
	flamingo = {
		category = "beach",
		size = Vector3.new(6.533, 6.874, 7.593),
		center = Vector3.new(0, 2.973, -0.453),
	},
	fountain_1 = {
		category = "training",
		size = Vector3.new(10.821, 4.981, 10.71),
		center = Vector3.new(0.051, 2.318, 0.037),
	},
	fountain_2 = {
		category = "training",
		size = Vector3.new(10.5, 6.049, 10.5),
		center = Vector3.new(0, 2.925, -0),
	},
	fountain_3 = {
		category = "training",
		size = Vector3.new(10.56, 6.621, 10.789),
		center = Vector3.new(0, 3.211, 0.114),
	},
	fountain_4 = {
		category = "training",
		size = Vector3.new(11.178, 7.2, 10.65),
		center = Vector3.new(0, 3.5, -0),
	},
	gift_cash = {
		category = "gift",
		size = Vector3.new(1, 1.3, 1),
		center = Vector3.new(0, -0.025, 0),
	},
	gift_cash_3 = {
		category = "gift",
		size = Vector3.new(1, 1.3, 1),
		center = Vector3.new(0, -0.025, 0),
	},
	gift_luck = {
		category = "gift",
		size = Vector3.new(1, 1.3, 1),
		center = Vector3.new(0, -0.025, 0),
	},
	gift_luck_3 = {
		category = "gift",
		size = Vector3.new(1, 1.3, 1),
		center = Vector3.new(0, -0.025, 0),
	},
	gull_body = {
		category = "harbor",
		size = Vector3.new(0.769, 0.743, 2.977),
		center = Vector3.new(0, 0.025, -0.05),
	},
	gull_sit = {
		category = "harbor",
		size = Vector3.new(0.91, 1.759, 2.85),
		center = Vector3.new(0, 0.885, 0.267),
	},
	gull_wing = {
		category = "harbor",
		size = Vector3.new(1.517, 0.162, 1.188),
		center = Vector3.new(0.615, 0, 0.195),
	},
	gull_wing_tip = {
		category = "harbor",
		size = Vector3.new(2.375, 0.121, 1.152),
		center = Vector3.new(1.118, 0, 0.172),
	},
	gun_ice = {
		category = "gun",
		size = Vector3.new(11.22, 14.327, 36.354),
		center = Vector3.new(0.518, 0.916, -4.938),
	},
	harpoon_bolt = {
		category = "gun",
		size = Vector3.new(3.6, 1.337, 1.92),
		center = Vector3.new(-0.04, 0, 0),
	},
	harpoon_gun = {
		category = "gun",
		size = Vector3.new(10.96, 14, 37.12),
		center = Vector3.new(0.52, 0.92, -4.96),
	},
	harpoon_spear = {
		category = "gun",
		size = Vector3.new(4.32, 3.905, 28.56),
		center = Vector3.new(0, 0, -9.32),
	},
	heli_blade = {
		category = "sea",
		size = Vector3.new(12.82, 0.247, 1.061),
		center = Vector3.new(6.29, 0, 0.18),
	},
	heli_body = {
		category = "sea",
		size = Vector3.new(6.996, 11.09, 28.05),
		center = Vector3.new(0.048, 1.845, 3.325),
	},
	heli_disc = {
		category = "sea",
		size = Vector3.new(2.04, 0.004, 2.04),
		center = Vector3.new(0, 0, 0),
	},
	heli_hub = {
		category = "sea",
		size = Vector3.new(2.621, 1.29, 2.689),
		center = Vector3.new(0.024, -0.305, 0.019),
	},
	heli_tail = {
		category = "sea",
		size = Vector3.new(0.54, 4.6, 4.6),
		center = Vector3.new(0.07, 0, 0),
	},
	helicopter = {
		category = "sea",
		size = Vector3.new(5.953, 9.03, 20.632),
		center = Vector3.new(0, 0.885, 5.205),
	},
	helicopter_rotor = {
		category = "sea",
		size = Vector3.new(22.8, 1.03, 22.8),
		center = Vector3.new(0, -0.105, 0),
	},
	helicopter_tail_rotor = {
		category = "sea",
		size = Vector3.new(0.38, 3.8, 3.8),
		center = Vector3.new(0.07, 0, 0),
	},
	helistation = {
		category = "harbor",
		size = Vector3.new(72.478, 70.099, 36.456),
		center = Vector3.new(18.011, 4.95, 0),
	},
	item_ancient_gear = {
		category = "items",
		size = Vector3.new(2.21, 2.21, 0.596),
		center = Vector3.new(0.05, 0.05, -0.058),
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
	item_bronze_shield = {
		category = "items",
		size = Vector3.new(2.08, 2.08, 0.692),
		center = Vector3.new(0, 0, -0.058),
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
	item_golden_amphora = {
		category = "items",
		size = Vector3.new(1.765, 2.06, 1.342),
		center = Vector3.new(0, 0.03, -0.031),
	},
	item_king_crown = {
		category = "items",
		size = Vector3.new(2.16, 1.67, 2.16),
		center = Vector3.new(0, 0.195, 0),
	},
	item_marble_bust = {
		category = "items",
		size = Vector3.new(1.859, 2.19, 1.144),
		center = Vector3.new(0, 0.035, -0.042),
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
		size = Vector3.new(2.812, 4.242, 7.198),
		center = Vector3.new(0, 1.579, -0.069),
	},
	kelp = {
		category = "aquarium",
		size = Vector3.new(3.171, 8.153, 3.614),
		center = Vector3.new(0.02, 3.996, -0.03),
	},
	kiosk = {
		category = "harbor",
		size = Vector3.new(22.986, 15.6, 12.148),
		center = Vector3.new(0.272, 7.77, -0.671),
	},
	kraken_egg = {
		category = "egg",
		size = Vector3.new(6.035, 7.358, 5.562),
		center = Vector3.new(0.033, -0.057, 0.163),
	},
	kraken_eye = {
		category = "sea",
		size = Vector3.new(6.153, 6.1, 3.248),
		center = Vector3.new(-0.027, 0.059, -0.376),
	},
	kraken_head = {
		category = "sea",
		size = Vector3.new(23.678, 15.184, 21.185),
		center = Vector3.new(-0.006, 1.35, 0.002),
	},
	kraken_ice = {
		category = "orbit",
		size = Vector3.new(16.068, 29.653, 21.697),
		center = Vector3.new(0.009, 8.056, 1.739),
	},
	kraken_lid = {
		category = "sea",
		size = Vector3.new(4.403, 2.397, 2.531),
		center = Vector3.new(0, 0.966, -1.02),
	},
	kraken_tentacle = {
		category = "sea",
		size = Vector3.new(5.312, 45.443, 6.467),
		center = Vector3.new(0, 21.422, 0.567),
	},
	kraken_titan = {
		category = "sea",
		size = Vector3.new(26.451, 34.652, 23.716),
		center = Vector3.new(0, 6.885, 0.812),
	},
	lagoon_arch_a = {
		category = "lagoon",
		size = Vector3.new(38.897, 71.493, 37.928),
		center = Vector3.new(-25.559, 27.613, -0.472),
	},
	lagoon_arch_b = {
		category = "lagoon",
		size = Vector3.new(47.628, 65.331, 32.414),
		center = Vector3.new(15.865, 24.531, -0.339),
	},
	lagoon_cliff_a = {
		category = "lagoon",
		size = Vector3.new(52.249, 58.881, 24.56),
		center = Vector3.new(0.597, 17.7, -3.578),
	},
	lagoon_cliff_b = {
		category = "lagoon",
		size = Vector3.new(48.346, 41.677, 25.387),
		center = Vector3.new(0.034, 8.373, -3.581),
	},
	lagoon_falls = {
		category = "lagoon",
		size = Vector3.new(60.952, 66.976, 32.879),
		center = Vector3.new(2.046, -24.688, -7.451),
	},
	lagoon_rocks = {
		category = "lagoon",
		size = Vector3.new(29.372, 12.729, 20.36),
		center = Vector3.new(-0.494, 1.734, -0.865),
	},
	lagoon_stack = {
		category = "lagoon",
		size = Vector3.new(31.315, 70.308, 23.935),
		center = Vector3.new(1.414, 26.514, -0.998),
	},
	leaderboard = {
		category = "social",
		size = Vector3.new(17.907, 18.691, 4),
		center = Vector3.new(0.177, 8.543, -0),
	},
	life_raft = {
		category = "sea",
		size = Vector3.new(7.86, 6.469, 7.86),
		center = Vector3.new(0, 2.676, 0),
	},
	like_stand = {
		category = "social",
		size = Vector3.new(3.1, 6.015, 3.1),
		center = Vector3.new(0, 3.007, -0),
	},
	lobster_pots = {
		category = "sea",
		size = Vector3.new(5.81, 4.27, 4.6),
		center = Vector3.new(0.025, 1.605, 0),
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
	mine_sign = {
		category = "sea",
		size = Vector3.new(7.98, 16.305, 2.41),
		center = Vector3.new(0, 6.721, 0.438),
	},
	mooring_posts = {
		category = "sea",
		size = Vector3.new(8.365, 11.605, 4.503),
		center = Vector3.new(0.095, -1.203, 0.978),
	},
	nature_bigleaf = {
		category = "nature",
		size = Vector3.new(10.32, 4.015, 9.963),
		center = Vector3.new(0.086, 0.854, 0.018),
	},
	nature_boulder_a = {
		category = "nature",
		size = Vector3.new(8.851, 6.577, 7.422),
		center = Vector3.new(0.242, 1.845, -0.602),
	},
	nature_boulder_b = {
		category = "nature",
		size = Vector3.new(9.459, 4.822, 5.541),
		center = Vector3.new(0.495, 1.49, -0.35),
	},
	nature_boulder_c = {
		category = "nature",
		size = Vector3.new(6.282, 8.226, 4.763),
		center = Vector3.new(0.398, 3.126, -0.452),
	},
	nature_bush = {
		category = "nature",
		size = Vector3.new(7.065, 3.12, 6.531),
		center = Vector3.new(0.132, 1.238, 0.092),
	},
	nature_bush_far = {
		category = "nature",
		size = Vector3.new(7.281, 3.566, 6.601),
		center = Vector3.new(0.007, 1.346, 0.065),
	},
	nature_bush_flower = {
		category = "nature",
		size = Vector3.new(6.61, 3.172, 6.558),
		center = Vector3.new(-0.078, 1.354, -0.098),
	},
	nature_cloud_a = {
		category = "nature",
		size = Vector3.new(15.273, 5.258, 7.298),
		center = Vector3.new(0.23, 2.352, -0.059),
	},
	nature_cloud_b = {
		category = "nature",
		size = Vector3.new(15.465, 5.183, 6.82),
		center = Vector3.new(0.03, 2.339, -0.337),
	},
	nature_cloud_c = {
		category = "nature",
		size = Vector3.new(9.743, 3.629, 4.941),
		center = Vector3.new(-0.006, 1.6, -0.022),
	},
	nature_collar = {
		category = "nature",
		size = Vector3.new(16.8, 1.156, 16.8),
		center = Vector3.new(0, -0.222, 0),
	},
	nature_driftwood = {
		category = "nature",
		size = Vector3.new(9.108, 2.985, 3.301),
		center = Vector3.new(-0.383, 1.143, -0.061),
	},
	nature_fern = {
		category = "nature",
		size = Vector3.new(5.903, 1.784, 5.671),
		center = Vector3.new(-0.033, 0.866, 0.155),
	},
	nature_flowers = {
		category = "nature",
		size = Vector3.new(3.197, 2.055, 3.014),
		center = Vector3.new(-0.109, 0.812, -0.111),
	},
	nature_palm_fan = {
		category = "nature",
		size = Vector3.new(11.442, 12.002, 11.972),
		center = Vector3.new(0.685, 5.419, -0.075),
	},
	nature_palm_far = {
		category = "nature",
		size = Vector3.new(15.56, 17.133, 14.676),
		center = Vector3.new(2.736, 8.111, 0.307),
	},
	nature_palm_lean = {
		category = "nature",
		size = Vector3.new(16.928, 13.916, 13.057),
		center = Vector3.new(7.079, 6.517, -0.236),
	},
	nature_path = {
		category = "nature",
		size = Vector3.new(6.195, 0.674, 5.82),
		center = Vector3.new(-0.148, -0.163, 0),
	},
	nature_path_b = {
		category = "nature",
		size = Vector3.new(6.018, 0.679, 5.82),
		center = Vector3.new(0.047, -0.16, 0),
	},
	nature_pebbles = {
		category = "nature",
		size = Vector3.new(3.843, 0.583, 3.41),
		center = Vector3.new(-0.165, 0.083, 0.075),
	},
	nature_pine = {
		category = "nature",
		size = Vector3.new(11.919, 20.616, 12.561),
		center = Vector3.new(0.147, 9.708, 0.007),
	},
	nature_pine_far = {
		category = "nature",
		size = Vector3.new(10.892, 21.236, 11.906),
		center = Vector3.new(0.473, 10.018, 0.046),
	},
	nature_ramp_side = {
		category = "nature",
		size = Vector3.new(2.323, 4.215, 10.92),
		center = Vector3.new(0.069, 0.212, 0.073),
	},
	nature_reed = {
		category = "nature",
		size = Vector3.new(3.511, 4.783, 3.41),
		center = Vector3.new(0.052, 2.209, 0.02),
	},
	nature_rim = {
		category = "nature",
		size = Vector3.new(49.2, 1.548, 49.2),
		center = Vector3.new(0, -0.426, 0),
	},
	nature_tree = {
		category = "nature",
		size = Vector3.new(14.271, 15.206, 14.294),
		center = Vector3.new(0.068, 7.036, 0.133),
	},
	nature_tree_far = {
		category = "nature",
		size = Vector3.new(15.411, 14.754, 15.128),
		center = Vector3.new(0.659, 6.727, 0.25),
	},
	nature_tuft = {
		category = "nature",
		size = Vector3.new(2.744, 1.921, 2.609),
		center = Vector3.new(-0.034, 0.757, -0.063),
	},
	nature_vines = {
		category = "nature",
		size = Vector3.new(9.887, 14.703, 4.559),
		center = Vector3.new(0.148, -5.937, 0.294),
	},
	nature_waterfall = {
		category = "nature",
		size = Vector3.new(16.524, 54.747, 16.728),
		center = Vector3.new(0.112, -25.749, 0.637),
	},
	night_lotus = {
		category = "night",
		size = Vector3.new(4.494, 1.66, 4.522),
		center = Vector3.new(-0.015, 0.85, -0),
	},
	night_sky = {
		category = "night",
		size = Vector3.new(3.039, 4.16, 3.039),
		center = Vector3.new(0, -0.02, -0),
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
		size = Vector3.new(14.512, 17.848, 14.203),
		center = Vector3.new(3.157, 8.531, -0.051),
	},
	parasol = {
		category = "beach",
		size = Vector3.new(6.965, 8.29, 6.98),
		center = Vector3.new(0, 3.645, 0),
	},
	pelican_body = {
		category = "harbor",
		size = Vector3.new(1.268, 1.453, 5.437),
		center = Vector3.new(-0.001, 0.131, -0.57),
	},
	pelican_sit = {
		category = "harbor",
		size = Vector3.new(1.558, 3.214, 4.665),
		center = Vector3.new(0, 1.596, 0.244),
	},
	pelican_wing = {
		category = "harbor",
		size = Vector3.new(2.612, 0.262, 1.812),
		center = Vector3.new(1.054, 0, 0.297),
	},
	pelican_wing_tip = {
		category = "harbor",
		size = Vector3.new(3.659, 0.184, 1.767),
		center = Vector3.new(1.722, 0, 0.267),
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
		size = Vector3.new(17.3, 37.555, 49.867),
		center = Vector3.new(0, 16.178, -3.652),
	},
	plane_banner = {
		category = "sea",
		size = Vector3.new(1.436, 17.664, 100.004),
		center = Vector3.new(0.017, 0.427, 49.998),
	},
	plane_body = {
		category = "sea",
		size = Vector3.new(23.247, 9.52, 18.589),
		center = Vector3.new(0, 0.38, 1.174),
	},
	plane_prop = {
		category = "sea",
		size = Vector3.new(3.984, 3.54, 1.13),
		center = Vector3.new(0.025, -0.481, -0.365),
	},
	planet = {
		category = "orbit",
		size = Vector3.new(70.636, 22.76, 70.636),
		center = Vector3.new(0, 28.62, 0),
	},
	planet_air = {
		category = "orbit",
		size = Vector3.new(89, 0, 89),
		center = Vector3.new(0, 0, 0),
	},
	pond_1 = {
		category = "training",
		size = Vector3.new(11.173, 4.131, 10.827),
		center = Vector3.new(0.14, 1.566, 0.202),
	},
	pond_2 = {
		category = "training",
		size = Vector3.new(11.023, 4.05, 10.468),
		center = Vector3.new(0.215, 1.525, 0.039),
	},
	pond_3 = {
		category = "training",
		size = Vector3.new(11.011, 3.247, 11.08),
		center = Vector3.new(0.221, 1.203, 0.183),
	},
	pond_4 = {
		category = "training",
		size = Vector3.new(11.796, 3.49, 10.82),
		center = Vector3.new(-0.055, 1.287, 0.123),
	},
	rift_1 = {
		category = "training",
		size = Vector3.new(10.007, 1.862, 10.375),
		center = Vector3.new(0.048, 0.253, 0.006),
	},
	rift_2 = {
		category = "training",
		size = Vector3.new(10.331, 3.146, 10.48),
		center = Vector3.new(-0.012, 0.805, -0.039),
	},
	rift_3 = {
		category = "training",
		size = Vector3.new(10.255, 3.981, 10.374),
		center = Vector3.new(-0.054, 1.305, 0.139),
	},
	rift_4 = {
		category = "training",
		size = Vector3.new(10.447, 5.789, 10.235),
		center = Vector3.new(0.067, 2.161, 0.075),
	},
	rock = {
		category = "aquarium",
		size = Vector3.new(6.285, 3.043, 4.289),
		center = Vector3.new(0.106, 1.522, -0.175),
	},
	rod_abyss = {
		category = "rods",
		size = Vector3.new(0.89, 1.26, 2.66),
		center = Vector3.new(0.085, -0.22, 0.11),
	},
	rod_atlantis = {
		category = "rods",
		size = Vector3.new(0.883, 1.135, 2.65),
		center = Vector3.new(0.089, -0.32, 0.125),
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
	rod_relic = {
		category = "rods",
		size = Vector3.new(0.924, 1.219, 2.672),
		center = Vector3.new(0.068, -0.27, 0.116),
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
	rowing_boat = {
		category = "sea",
		size = Vector3.new(4.587, 3.164, 8.794),
		center = Vector3.new(0, 0.898, -0.127),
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
	scorch = {
		category = "orbit",
		size = Vector3.new(6.326, 1.303, 6.598),
		center = Vector3.new(-0.141, -0.144, 0.217),
	},
	sea_angel = {
		category = "dive",
		size = Vector3.new(1.167, 2.88, 2.926),
		center = Vector3.new(0, 0.044, 0.087),
	},
	sea_anthias = {
		category = "dive",
		size = Vector3.new(1.157, 1.378, 3.356),
		center = Vector3.new(0, 0.029, 0.362),
	},
	sea_clown = {
		category = "dive",
		size = Vector3.new(1.343, 1.679, 2.966),
		center = Vector3.new(0, 0.072, 0.227),
	},
	sea_crates = {
		category = "sea",
		size = Vector3.new(5.698, 4.072, 5.748),
		center = Vector3.new(-0.039, 1.024, 0.546),
	},
	sea_damsel = {
		category = "dive",
		size = Vector3.new(1.243, 1.641, 2.886),
		center = Vector3.new(0, 0.04, 0.277),
	},
	sea_fan = {
		category = "aquarium",
		size = Vector3.new(7.654, 4.483, 1.901),
		center = Vector3.new(0.349, 2.242, 0.016),
	},
	sea_manta = {
		category = "dive",
		size = Vector3.new(9.2, 0.995, 8.111),
		center = Vector3.new(0, 0.103, 1.245),
	},
	sea_mine = {
		category = "sea",
		size = Vector3.new(5.581, 5.306, 5.692),
		center = Vector3.new(0, -0.207, 0),
	},
	sea_octopus = {
		category = "dive",
		size = Vector3.new(12.073, 9.359, 12.073),
		center = Vector3.new(0, -0.51, 0),
	},
	sea_pup = {
		category = "dive",
		size = Vector3.new(2.714, 1.798, 4.44),
		center = Vector3.new(0, 0.349, 0.37),
	},
	sea_sardine = {
		category = "dive",
		size = Vector3.new(1.072, 0.994, 3.21),
		center = Vector3.new(0, 0.017, 0.155),
	},
	shell_fire = {
		category = "gun",
		size = Vector3.new(2.48, 7.62, 2.48),
		center = Vector3.new(0, 0.15, 0),
	},
	shell_ice = {
		category = "gun",
		size = Vector3.new(2.683, 7.38, 2.675),
		center = Vector3.new(0.022, 0.03, -0.031),
	},
	shell_plasma = {
		category = "gun",
		size = Vector3.new(2.4, 7.52, 2.4),
		center = Vector3.new(0, 0.1, 0),
	},
	shell_tracker = {
		category = "gun",
		size = Vector3.new(2.4, 7.33, 2.4),
		center = Vector3.new(0, 0.005, 0),
	},
	shell_volt = {
		category = "gun",
		size = Vector3.new(2.432, 7.35, 2.42),
		center = Vector3.new(0, 0.015, 0),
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
	station_aft = {
		category = "orbit",
		size = Vector3.new(10.2, 10.003, 24.09),
		center = Vector3.new(0, 0.075, 21.955),
	},
	station_core = {
		category = "orbit",
		size = Vector3.new(13.273, 15.829, 20),
		center = Vector3.new(-0.237, 1.741, 0),
	},
	station_drum = {
		category = "orbit",
		size = Vector3.new(19.307, 18.5, 17.6),
		center = Vector3.new(0.336, -0.287, -17.2),
	},
	station_gun = {
		category = "orbit",
		size = Vector3.new(8.1, 8.1, 16.1),
		center = Vector3.new(0, 0, -6.55),
	},
	station_nose = {
		category = "orbit",
		size = Vector3.new(16.34, 16.34, 5.6),
		center = Vector3.new(0, 0, -28.4),
	},
	station_ring = {
		category = "orbit",
		size = Vector3.new(25.042, 24.51, 4.399),
		center = Vector3.new(0, 0, 0),
	},
	station_sheets = {
		category = "orbit",
		size = Vector3.new(3.04, 1, 0.001),
		center = Vector3.new(0, 0, 0),
	},
	station_wing = {
		category = "orbit",
		size = Vector3.new(27.528, 3.162, 9.92),
		center = Vector3.new(13.764, 0, 0),
	},
	sunken_plane = {
		category = "sea",
		size = Vector3.new(16.294, 14.615, 15.111),
		center = Vector3.new(1.101, 1.287, 1.271),
	},
	swim_ring = {
		category = "beach",
		size = Vector3.new(4.762, 1.47, 4.759),
		center = Vector3.new(0.002, 0.398, -0.002),
	},
	tank_amphora = {
		category = "aquarium",
		size = Vector3.new(5.744, 3.94, 3.998),
		center = Vector3.new(0.045, 1.85, 0.081),
	},
	tank_bell = {
		category = "aquarium",
		size = Vector3.new(6.882, 7.283, 6.041),
		center = Vector3.new(-0.186, 2.906, -0.125),
	},
	tank_castle = {
		category = "aquarium",
		size = Vector3.new(13.649, 11.42, 5.867),
		center = Vector3.new(0.008, 5.59, -0.074),
	},
	tank_chest = {
		category = "aquarium",
		size = Vector3.new(6.043, 4.329, 4.837),
		center = Vector3.new(0.134, 1.994, 0.048),
	},
	tank_clam = {
		category = "aquarium",
		size = Vector3.new(5.709, 3.699, 4.67),
		center = Vector3.new(-0.018, 1.585, 0.009),
	},
	tank_driftwood = {
		category = "aquarium",
		size = Vector3.new(8.141, 4.092, 2.876),
		center = Vector3.new(-0.335, 1.901, -0.206),
	},
	tank_pebbles = {
		category = "aquarium",
		size = Vector3.new(6.035, 0.721, 3.903),
		center = Vector3.new(-0.051, 0.132, 0.129),
	},
	tank_shells = {
		category = "aquarium",
		size = Vector3.new(4.027, 1.1, 2.778),
		center = Vector3.new(0.084, 0.38, 0.039),
	},
	tank_wreck = {
		category = "aquarium",
		size = Vector3.new(15.243, 9.101, 7.36),
		center = Vector3.new(-0.505, 3.904, -0.192),
	},
	tracker_claw = {
		category = "gun",
		size = Vector3.new(0.89, 2.325, 0.36),
		center = Vector3.new(-0.155, 0.987, 0),
	},
	weed_mat = {
		category = "sea",
		size = Vector3.new(8.344, 0.874, 8.505),
		center = Vector3.new(0.08, 0.453, -0.53),
	},
	yacht = {
		category = "sea",
		size = Vector3.new(9.664, 14.378, 34.627),
		center = Vector3.new(0, 5.589, 0.744),
	},
}

return ModelInfo
