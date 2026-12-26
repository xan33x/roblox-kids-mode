--!strict
-- Подводный мир у пирса: рифы на отмели, лес водорослей, валуны и кораллы вокруг «Голубой дыры»
-- и немного за границей плавания, среди мин (client/Controllers/SeaEdge), чтобы даль не пустовала
-- (Bay.hole), обломки корабля, статуя и клады, которые можно найти, если нырнуть. Водоросли
-- качает клиент (тег SeaSway, Controllers/AquariumFx), рыб водит тоже он (Controllers/ReefFish).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)
local Skins = require(ReplicatedStorage.Shared.Skins)

local Kit = require(script.Parent.Kit)

local Reef = {}

local H = Config.Harbor
local KINDS = {
	{ "coral_branch", 1.5, 2.6 },
	{ "coral_tube", 1.4, 2.4 },
	{ "coral_brain", 1.3, 2.3 },
	{ "coral_branch", 1.8, 3 },
	{ "rock", 1.1, 2.2 },
	{ "kelp", 0.8, 1.3 },
} :: { { any } }

-- Островки: середина и радиус. Между ними чистый песок, дорожка крючка (x = 0) свободна.
local PATCHES = {
	Vector3.new(-31, 9, 17),
	Vector3.new(32, 9, 20),
	Vector3.new(-19, 8, 36),
	Vector3.new(20, 8, 40),
	Vector3.new(-54, 10, 28),
	Vector3.new(56, 10, 32),
	Vector3.new(-38, 9, 48),
	Vector3.new(40, 9, 54),
	Vector3.new(-78, 11, 30),
	Vector3.new(80, 11, 28),
	-- Глубже, по бокам дыры и за ней.
	Vector3.new(-42, 10, 74),
	Vector3.new(42, 10, 80),
	Vector3.new(-66, 11, 58),
	Vector3.new(68, 11, 62),
	Vector3.new(-26, 9, 104),
	Vector3.new(28, 9, 105),
	Vector3.new(-62, 10, 92),
	Vector3.new(64, 10, 94),
	Vector3.new(-88, 9, 100),
	Vector3.new(86, 9, 104),
}
-- За границей (z = 112): крупное и редкое, дальше его всё равно прячет густая вода.
local BEYOND = {
	Vector3.new(-74, 11, 126),
	Vector3.new(-44, 12, 122),
	Vector3.new(-12, 12, 127),
	Vector3.new(20, 12, 122),
	Vector3.new(50, 12, 127),
	Vector3.new(78, 11, 121),
}
-- Мелочь по всему дну: звёзды, ракушки, веера, анемоны — чтобы песок между рифами жил.
local LITTER = {
	{ "starfish", 0.9, 1.6 },
	{ "tank_shells", 0.9, 1.3 },
	{ "sea_fan", 0.8, 1.4 },
	{ "anemone", 0.6, 1 },
	{ "tank_pebbles", 0.8, 1.3 },
	{ "coral_tube", 0.7, 1.1 },
} :: { { any } }

-- Лес водорослей: середина и радиус. Высокие, почти до поверхности.
local FORESTS = {
	Vector3.new(-52, 11, 66),
	Vector3.new(54, 11, 72),
	Vector3.new(-12, 9, 108),
	Vector3.new(-84, 12, 66),
	Vector3.new(88, 12, 74),
	Vector3.new(14, 6, 32),
	Vector3.new(-60, 10, 116),
	Vector3.new(34, 11, 118),
	Vector3.new(-30, 9, 134),
	Vector3.new(66, 10, 134),
}
-- Сквозь крупное не проплыть: какую долю своих габаритов занимает модель.
local FIRM: { [string]: Vector3 } = {
	rock = Vector3.new(0.75, 0.85, 0.75),
	nature_boulder_a = Vector3.new(0.75, 0.85, 0.7),
	nature_boulder_b = Vector3.new(0.75, 0.85, 0.7),
	coral_brain = Vector3.new(0.75, 0.85, 0.75),
	tank_wreck = Vector3.new(0.8, 0.65, 0.7),
	tank_castle = Vector3.new(0.85, 0.75, 0.75),
	item_sunken_statue = Vector3.new(0.7, 0.95, 0.7),
	tank_chest = Vector3.new(0.85, 0.75, 0.8),
	tank_clam = Vector3.new(0.75, 0.7, 0.75),
	tank_bell = Vector3.new(0.7, 0.9, 0.7),
	tank_amphora = Vector3.new(0.6, 0.85, 0.6),
	item_ship_cannon = Vector3.new(0.7, 0.8, 0.85),
	tank_driftwood = Vector3.new(0.8, 0.6, 0.6),
}

-- Находки: { модель, x, z, поворот, масштаб, наклон }.
local FINDS = {
	{ "tank_wreck", -44, 66, 0.7, 2, 0.1 },
	{ "tank_castle", 46, 62, -0.5, 1.5, 0 },
	{ "item_sunken_statue", 34, 92, -2.4, 2.4, 0.12 },
	{ "tank_chest", -31, 53, 0.9, 1.3, 0 },
	{ "tank_clam", 30, 56, -0.7, 1.4, 0 },
	{ "tank_amphora", -30, 90, 1.9, 1.5, 0 },
	{ "tank_amphora", 60, 84, 0.4, 1.7, 0 },
	{ "tank_bell", -70, 80, 0.5, 2, 0.1 },
	{ "item_rusty_anchor", 24, 48, 0.6, 2.2, 0.3 },
	{ "item_ship_cannon", -46, 50, 2.2, 2, 0 },
	{ "tank_driftwood", 13, 44, 0.3, 1.2, 0 },
	{ "tank_shells", -10, 34, 1, 1.4, 0 },
	{ "tank_shells", 22, 30, 2, 1.3, 0 },
} :: { { any } }

-- floorAt — высота дна, edgeAt — сколько студов до кромки «Голубой дыры» (меньше 0 — внутри).
function Reef.build(
	folder: Instance,
	floorAt: (number, number) -> number,
	edgeAt: (number, number) -> number
)
	local rng = Random.new(77) -- всегда одна и та же раскладка
	local reef = Instance.new("Folder")
	reef.Name = "Reef"
	reef.Parent = folder
	-- Ставит модель на дно; водоросли потом качаются.
	-- Перед щитами с минами чисто: их должно быть видно от рифа.
	local function blocks(x: number, z: number): boolean
		local away = H.MineSigns.z - z
		if away < -4 or away > 16 then
			return false
		end
		for _, sign in H.MineSigns.x do
			if math.abs(x - sign) < 8 then
				return true
			end
		end
		return false
	end
	local function plant(name: string, x: number, z: number, scale: number, lean: number?)
		if blocks(x, z) then
			scale = math.min(scale, 0.8)
			if name == "kelp" or name == "rock" then
				name = "anemone"
			end
		end
		local frame = CFrame.new(x, floorAt(x, z) - 0.25, z)
			* CFrame.Angles(lean or 0, rng:NextNumber(0, math.pi * 2), 0)
		local model = Skins.place(name, frame, reef, scale)
		if model and FIRM[name] then
			Kit.bodyOf(name, frame, reef, scale, FIRM[name])
		end
		if model and name == "kelp" then
			model:SetAttribute("Sway", 0.7) -- доля от размаха водорослей в аквариуме
			CollectionService:AddTag(model, "SeaSway")
		end
	end
	for _, patch in PATCHES do
		for k = 1, 9 do
			-- Крупное в середине островка, мелочь по краю.
			local far = math.sqrt((k - 1) / 9) * patch.Y
			local turn = k * 2.4 + rng:NextNumber(-0.4, 0.4)
			local x, z = patch.X + math.cos(turn) * far, patch.Z + math.sin(turn) * far
			local floor = floorAt(x, z)
			local kind = KINDS[rng:NextInteger(1, #KINDS)]
			-- Не торчит из воды: по настоящей высоте модели.
			local most = (H.WaterLevel - floor - 0.5) / ModelInfo[kind[1]].size.Y
			local scale = rng:NextNumber(kind[2], kind[3]) * (1.15 - 0.5 * far / patch.Y)
			scale = math.min(scale, most)
			if scale > 0.35 and edgeAt(x, z) > 2 then
				plant(kind[1], x, z, scale)
			end
		end
	end
	for _, patch in BEYOND do
		for k = 1, 7 do
			local far, turn = math.sqrt((k - 1) / 7) * patch.Y, k * 2.4
			local x, z = patch.X + math.cos(turn) * far, patch.Z + math.sin(turn) * far
			local kind = KINDS[rng:NextInteger(1, #KINDS)]
			plant(kind[1], x, z, rng:NextNumber(1.7, 3.2))
		end
	end
	-- Золотое сечение раскладывает мелочь ровно и без заметного рисунка.
	for k = 1, 64 do
		local x, z = -92 + 184 * ((k * 0.618) % 1), 22 + 94 * (k / 64)
		local kind = LITTER[k % #LITTER + 1]
		if edgeAt(x, z) > 3 and math.abs(x) > 3 then
			plant(kind[1], x, z, rng:NextNumber(kind[2], kind[3]))
		end
	end
	for _, forest in FORESTS do
		for k = 1, 11 do
			local far, turn = math.sqrt(k / 11) * forest.Y, k * 2.4
			local x, z = forest.X + math.cos(turn) * far, forest.Z + math.sin(turn) * far
			local tall = (H.WaterLevel - floorAt(x, z) - 1.5) / ModelInfo.kelp.size.Y
			if edgeAt(x, z) > 1 then
				plant("kelp", x, z, math.min(tall, rng:NextNumber(1.2, 2.1)))
			end
		end
	end
	-- Кромка дыры: валуны вперемежку с кораллами, чтобы край читался издалека.
	local B = H.BlueHole
	local RIM =
		{ "nature_boulder_a", "coral_branch", "rock", "sea_fan", "nature_boulder_b", "kelp" }
	for k = 1, 26 do
		local a = k / 26 * math.pi * 2
		local out = B.Radius + 3
		local x, z = B.X + math.cos(a) * out, B.Z + math.sin(a) * out
		while edgeAt(x, z) < 1.5 do
			out += 1
			x, z = B.X + math.cos(a) * out, B.Z + math.sin(a) * out
		end
		plant(RIM[k % #RIM + 1], x, z, rng:NextNumber(0.9, 1.5), rng:NextNumber(-0.12, 0.12))
	end
	for _, find in FINDS do
		local x, z = find[2], find[3]
		-- Под водой целиком: у берега мелко, крупное там уменьшаем.
		local most = (H.WaterLevel - floorAt(x, z) - 1.5) / ModelInfo[find[1]].size.Y
		local frame = CFrame.new(x, floorAt(x, z) - 0.4, z) * CFrame.Angles(0, find[4], find[6])
		local scale = math.min(find[5], most)
		if Skins.place(find[1], frame, reef, scale) and FIRM[find[1]] then
			Kit.bodyOf(find[1], frame, reef, scale, FIRM[find[1]])
		end
	end
	-- Тени под густой водой не видно, а рисовать их телефону столько же, сколько сам риф.
	for _, part in reef:GetDescendants() do
		if part:IsA("BasePart") then
			part.CastShadow = false
		end
	end
end

return Reef
