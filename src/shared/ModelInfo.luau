--!strict
-- Создано скриптом art/harbor/sync.py, руками не править.
-- Размер и центр каждой модели гавани в студах относительно её нулевой точки.

export type Info = { category: string, size: Vector3, center: Vector3 }

local ModelInfo: { [string]: Info } = {
	aquarium_base = {
		category = "aquarium",
		size = Vector3.new(33.91, 1.5, 33.91),
		center = Vector3.new(0, 0.75, 0),
	},
	aquarium_column = {
		category = "aquarium",
		size = Vector3.new(2.068, 45, 2.068),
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
	coral_brain = {
		category = "aquarium",
		size = Vector3.new(4.44, 2.779, 3.977),
		center = Vector3.new(-0.033, 1.111, 0.011),
	},
	coral_branch = {
		category = "aquarium",
		size = Vector3.new(5.237, 3.968, 4.822),
		center = Vector3.new(-0.042, 1.984, 0.096),
	},
	coral_tube = {
		category = "aquarium",
		size = Vector3.new(3.663, 3.782, 3.397),
		center = Vector3.new(0.11, 1.891, -0.027),
	},
	fence = {
		category = "harbor",
		size = Vector3.new(8.706, 4, 1.006),
		center = Vector3.new(0, 1.9, 0),
	},
	kelp = {
		category = "aquarium",
		size = Vector3.new(2.901, 8.937, 2.403),
		center = Vector3.new(0.136, 4.469, -0.009),
	},
	palm = {
		category = "harbor",
		size = Vector3.new(14.242, 15.431, 13.532),
		center = Vector3.new(3.106, 7.429, 0.292),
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
		size = Vector3.new(1.76, 20.02, 1.638),
		center = Vector3.new(0.04, -6.597, -0),
	},
	pier_rail = {
		category = "harbor",
		size = Vector3.new(0.866, 3.24, 10.266),
		center = Vector3.new(0, 1.62, 0),
	},
	rock = {
		category = "aquarium",
		size = Vector3.new(6.456, 2.779, 4.574),
		center = Vector3.new(0.128, 1.39, -0.137),
	},
}

return ModelInfo
