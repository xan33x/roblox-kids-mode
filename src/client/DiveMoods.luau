--!strict
-- Настроение воды в погружении: семь биомов по три секции — начало, середина, конец
-- (Fishing.sectionFor). У секции одна палитра из пяти цветов: дымка (её больше всего), свет сверху,
-- глубина снизу и яркий акцент для частиц и ворот. Соседние секции — соседи и по цвету: от светлого к
-- насыщенному, поэтому переход читается, но не режет глаз.
-- Здесь же: что плавает в воде, что рассыпается на границе и кто проплывает вдали.

local DiveMoods = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

export type Mood = {
	name: string,
	fog: Color3,
	top: Color3, -- свет в верхней части кадра
	deep: Color3, -- глубина в нижней
	accent: Color3,
	near: number, -- где дымка начинается и где всё закрывает
	far: number,
	ambient: Color3,
	sun: number,
	rays: number,
	lamp: Color3, -- фонарь у крючка
	power: number,
	giant: string, -- житель вдали
	big: number,
	shoal: string, -- как ходит стайка: stream — мимо, swirl — хороводом вокруг крючка
}

export type Theme = {
	-- Взвесь: sprite, цвет (nil — акцент секции), размер, штук в секунду, всплывает (+) или падает.
	drift: {
		{
			sprite: string,
			color: Color3?,
			size: number,
			rate: number,
			rise: number,
			spin: number?,
		}
	},
	burst: string, -- что рассыпается на воротах
	bits: { Color3 },
	spin: boolean,
	flat: boolean, -- картинка с тенями: не разгорать
	glow: Color3, -- светящиеся детали моделей секций (сетка Glow)
}

type Zone = {
	near: number,
	far: number,
	ambient: Color3,
	sun: number,
	rays: number,
	lamp: Color3,
	power: number,
}
local ZONES: { Zone } = {
	{
		near = 34,
		far = 150,
		ambient = rgb(108, 136, 148),
		sun = 1.5,
		rays = 0.45,
		lamp = rgb(255, 244, 214),
		power = 0.2,
	},
	{
		near = 28,
		far = 124,
		ambient = rgb(108, 128, 142),
		sun = 1.6,
		rays = 0.55,
		lamp = rgb(255, 236, 214),
		power = 0.3,
	},
	{
		near = 24,
		far = 124,
		ambient = rgb(94, 118, 98),
		sun = 1.4,
		rays = 0.42,
		lamp = rgb(236, 255, 190),
		power = 0.45,
	},
	{
		near = 24,
		far = 132,
		ambient = rgb(80, 94, 150),
		sun = 0.75,
		rays = 0.14,
		lamp = rgb(170, 214, 255),
		power = 0.75,
	},
	{
		near = 28,
		far = 134,
		ambient = rgb(102, 130, 168),
		sun = 1.2,
		rays = 0.3,
		lamp = rgb(222, 244, 255),
		power = 0.3,
	},
	{
		near = 26,
		far = 140,
		ambient = rgb(130, 90, 84),
		sun = 0.9,
		rays = 0.1,
		lamp = rgb(255, 190, 140),
		power = 0.85,
	},
	{ -- город греется в золотом свету, будто над ним своё солнце
		near = 28,
		far = 146,
		ambient = rgb(128, 146, 128),
		sun = 1.6,
		rays = 0.5,
		lamp = rgb(255, 232, 176),
		power = 0.55,
	},
}

-- название, дымка, свет, глубина, акцент, житель, его размер, стайка
type Row = { any }
local ROWS: { { Row } } = {
	{
		{
			"SUNNY SHOALS",
			rgb(70, 182, 212),
			rgb(200, 246, 240),
			rgb(26, 118, 178),
			rgb(255, 228, 150),
			"octopus",
			9,
			"stream",
		},
		{
			"SHELL GARDENS",
			rgb(44, 154, 200),
			rgb(140, 226, 236),
			rgb(20, 90, 158),
			rgb(255, 196, 168),
			"baby_shark",
			14,
			"swirl",
		},
		{
			"SUNKEN TREASURE",
			rgb(26, 112, 168),
			rgb(98, 192, 216),
			rgb(12, 56, 120),
			rgb(255, 206, 84),
			"dock_kraken",
			20,
			"stream",
		},
	},
	{
		{
			"CORAL NURSERY",
			rgb(34, 164, 184),
			rgb(158, 240, 226),
			rgb(14, 96, 140),
			rgb(255, 178, 196),
			"sea_turtle",
			12,
			"stream",
		},
		{
			"CORAL GARDENS",
			rgb(24, 122, 168),
			rgb(126, 206, 232),
			rgb(12, 60, 124),
			rgb(255, 132, 150),
			"manta_ray",
			18,
			"swirl",
		},
		{
			"NEON REEF",
			rgb(34, 62, 144),
			rgb(110, 156, 246),
			rgb(26, 20, 88),
			rgb(255, 104, 218),
			"reef_dragon",
			24,
			"swirl",
		},
	},
	{
		{
			"KELP FOREST",
			rgb(40, 124, 102),
			rgb(176, 234, 164),
			rgb(12, 64, 62),
			rgb(220, 242, 128),
			"snapping_turtle",
			12,
			"stream",
		},
		{
			"ROOT MAZE",
			rgb(24, 90, 74),
			rgb(138, 204, 126),
			rgb(8, 42, 44),
			rgb(244, 202, 118),
			"gator_gar",
			18,
			"swirl",
		},
		{
			"LANTERN GROVE",
			rgb(16, 60, 70),
			rgb(96, 186, 150),
			rgb(8, 24, 48),
			rgb(196, 255, 124),
			"bog_hydra",
			24,
			"stream",
		},
	},
	{
		{
			"TWILIGHT DROP",
			rgb(18, 62, 130),
			rgb(92, 158, 226),
			rgb(6, 20, 72),
			rgb(146, 218, 255),
			"dolphin",
			13,
			"swirl",
		},
		{
			"GLOW GARDENS",
			rgb(16, 34, 100),
			rgb(84, 106, 216),
			rgb(10, 10, 54),
			rgb(255, 118, 222),
			"blue_whale",
			28,
			"stream",
		},
		{
			"THE ABYSS",
			rgb(8, 16, 54),
			rgb(44, 68, 150),
			rgb(3, 4, 26),
			rgb(88, 228, 255),
			"leviathan",
			30,
			"swirl",
		},
	},
	{
		{
			"DRIFT ICE",
			rgb(92, 166, 212),
			rgb(228, 247, 255),
			rgb(38, 96, 168),
			rgb(240, 250, 255),
			"beluga",
			14,
			"stream",
		},
		{
			"CRYSTAL HALLS",
			rgb(58, 124, 196),
			rgb(186, 228, 255),
			rgb(30, 58, 140),
			rgb(156, 224, 255),
			"narwhal",
			17,
			"swirl",
		},
		{
			"AURORA VAULT",
			rgb(38, 72, 144),
			rgb(128, 240, 206),
			rgb(36, 28, 102),
			rgb(136, 255, 214),
			"glacier_leviathan",
			28,
			"swirl",
		},
	},
	{
		{
			"ASH SLOPES",
			rgb(84, 46, 48),
			rgb(198, 130, 104),
			rgb(32, 14, 24),
			rgb(255, 184, 104),
			"lava_turtle",
			12,
			"stream",
		},
		{
			"LAVA FALLS",
			rgb(76, 24, 18),
			rgb(244, 128, 58),
			rgb(34, 6, 12),
			rgb(255, 146, 46),
			"phoenix_fish",
			16,
			"swirl",
		},
		{
			"MAGMA CORE",
			rgb(66, 12, 30),
			rgb(255, 106, 66),
			rgb(30, 2, 20),
			rgb(255, 212, 92),
			"inferno_dragon",
			26,
			"swirl",
		},
	},
	{
		{
			"CITY GATES",
			rgb(54, 164, 158),
			rgb(222, 250, 220),
			rgb(18, 96, 112),
			rgb(255, 226, 140),
			"bronze_turtle",
			13,
			"stream",
		},
		{
			"GOLDEN MARKET",
			rgb(34, 128, 134),
			rgb(255, 232, 166),
			rgb(12, 68, 92),
			rgb(255, 198, 88),
			"golden_dolphin",
			16,
			"swirl",
		},
		{
			"POSEIDON'S THRONE",
			rgb(18, 88, 112),
			rgb(112, 244, 212),
			rgb(12, 36, 74),
			rgb(88, 255, 216),
			"mosaic_whale",
			28,
			"stream",
		},
	},
}

local THEMES: { Theme } = {
	{
		drift = {
			{ sprite = "mote", size = 0.4, rate = 16, rise = 0 },
			{ sprite = "bubble", color = rgb(226, 250, 255), size = 0.7, rate = 10, rise = 6 },
		},
		burst = "bubble",
		bits = { rgb(226, 250, 255), rgb(150, 230, 255), rgb(255, 228, 150) },
		spin = false,
		flat = false,
		glow = rgb(255, 206, 96),
	},
	{
		drift = {
			{ sprite = "petal", size = 0.55, rate = 9, rise = -2, spin = 80 },
			{ sprite = "mote", color = rgb(190, 244, 255), size = 0.36, rate = 16, rise = 0 },
		},
		burst = "petal",
		bits = { rgb(255, 132, 164), rgb(255, 196, 206), rgb(255, 214, 130) },
		spin = true,
		flat = true,
		glow = rgb(255, 96, 214),
	},
	{
		drift = {
			{
				sprite = "leaf",
				color = rgb(150, 216, 96),
				size = 0.8,
				rate = 8,
				rise = -2,
				spin = 60,
			},
			{ sprite = "mote", size = 0.5, rate = 18, rise = 1 },
		},
		burst = "leaf",
		bits = { rgb(150, 224, 96), rgb(214, 240, 120), rgb(70, 176, 108) },
		spin = true,
		flat = true,
		glow = rgb(170, 255, 120),
	},
	{
		drift = {
			{ sprite = "mote", size = 0.62, rate = 20, rise = 1 },
			{ sprite = "glint", color = rgb(150, 220, 255), size = 0.6, rate = 6, rise = 0 },
		},
		burst = "glint",
		bits = { rgb(88, 228, 255), rgb(186, 130, 255), rgb(255, 118, 222) },
		spin = true,
		flat = false,
		glow = rgb(84, 226, 255),
	},
	{
		drift = {
			{
				sprite = "flake",
				color = rgb(240, 250, 255),
				size = 0.75,
				rate = 20,
				rise = -4,
				spin = 70,
			},
			{ sprite = "mote", size = 0.32, rate = 12, rise = 0 },
		},
		burst = "shard",
		bits = { rgb(214, 242, 255), rgb(150, 218, 255), rgb(170, 255, 226) },
		spin = true,
		flat = true,
		glow = rgb(130, 255, 226),
	},
	{
		drift = {
			{ sprite = "ember", color = rgb(255, 162, 60), size = 0.6, rate = 20, rise = 8 },
			{ sprite = "mote", size = 0.4, rate = 14, rise = 3 },
		},
		burst = "ember",
		bits = { rgb(255, 214, 96), rgb(255, 146, 46), rgb(255, 88, 40) },
		spin = false,
		flat = false,
		glow = rgb(255, 132, 36),
	},
	{
		drift = {
			{ sprite = "glint", color = rgb(255, 222, 120), size = 0.6, rate = 9, rise = 0 },
			{ sprite = "bubble", color = rgb(214, 255, 244), size = 0.6, rate = 9, rise = 5 },
		},
		burst = "glint",
		bits = { rgb(255, 214, 92), rgb(88, 255, 216), rgb(255, 250, 226) },
		spin = true,
		flat = false,
		glow = rgb(52, 240, 186),
	},
}

local MOODS: { { Mood } } = {}
for zone, rows in ROWS do
	MOODS[zone] = {}
	local z = ZONES[zone]
	for section, row in rows do
		local late = (section - 1) / 2
		local accent: Color3 = row[5]
		MOODS[zone][section] = {
			name = row[1],
			fog = row[2],
			top = row[3],
			deep = row[4],
			accent = accent,
			near = z.near * (1.12 - 0.2 * late),
			far = z.far * (1.06 - 0.1 * late),
			ambient = z.ambient:Lerp(row[2], 0.18 + 0.14 * late),
			sun = z.sun * (1.12 - 0.3 * late),
			rays = z.rays * (1.2 - 0.55 * late),
			lamp = z.lamp:Lerp(accent, 0.45 * late),
			power = z.power + 0.35 * late,
			giant = row[6],
			big = row[7],
			shoal = row[8],
		}
	end
end

function DiveMoods.of(zone: number, section: number): Mood
	return MOODS[math.clamp(zone, 1, #MOODS)][math.clamp(section, 1, 3)]
end

function DiveMoods.theme(zone: number): Theme
	return THEMES[math.clamp(zone, 1, #THEMES)]
end

return DiveMoods
