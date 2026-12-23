--!strict
-- Риф на отмели по бокам пирса: кораллы, камни и водоросли на светлом песке. Вода здесь
-- прозрачная, и дно видно прямо с настила. Рыб водит клиент (Controllers/ReefFish).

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
}

function Reef.build(folder: Instance, floorAt: (number, number) -> number)
	local rng = Random.new(77) -- всегда одна и та же раскладка
	local reef = Instance.new("Folder")
	reef.Name = "Reef"
	reef.Parent = folder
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
			if scale > 0.35 then
				Skins.place(
					kind[1],
					CFrame.new(x, floor - 0.25, z)
						* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
					reef,
					scale
				)
			end
		end
	end
end

return Reef
