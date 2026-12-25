--!strict
-- Подводный мир у пирса: рифы на отмели, лес водорослей, валуны и кораллы вокруг «Голубой дыры»
-- (Bay.hole), обломки корабля, статуя и клады, которые можно найти, если нырнуть. Водоросли
-- качает клиент (тег SeaSway, Controllers/AquariumFx), рыб водит тоже он (Controllers/ReefFish).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)
local Skins = require(ReplicatedStorage.Shared.Skins)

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
}

-- Лес водорослей: середина и радиус. Высокие, почти до поверхности.
local FORESTS = {
	Vector3.new(-52, 11, 66),
	Vector3.new(54, 11, 72),
	Vector3.new(-12, 9, 108),
	Vector3.new(-84, 12, 66),
	Vector3.new(88, 12, 74),
	Vector3.new(14, 6, 32),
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
	local function plant(name: string, x: number, z: number, scale: number, lean: number?)
		local frame = CFrame.new(x, floorAt(x, z) - 0.25, z)
			* CFrame.Angles(lean or 0, rng:NextNumber(0, math.pi * 2), 0)
		local model = Skins.place(name, frame, reef, scale)
		if model and name == "kelp" then
			model:SetAttribute("Sway", 0.05)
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
		Skins.place(
			find[1],
			CFrame.new(x, floorAt(x, z) - 0.4, z) * CFrame.Angles(0, find[4], find[6]),
			reef,
			math.min(find[5], most)
		)
	end
end

return Reef
