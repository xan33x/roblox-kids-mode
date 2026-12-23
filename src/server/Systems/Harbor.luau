--!strict
-- Гавань: строит мир при старте сервера и закрепляет за каждым игроком свой аквариум.
-- Другие системы получают аквариум игрока через Harbor.aquariumOf.

local Players = game:GetService("Players")

local World = require(script.Parent.Parent.Game.World)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local Harbor = {}

local aquariums: { Types.AquariumInfo } = {}
local owners: { [number]: Player } = {}
local byPlayer: { [Player]: Types.AquariumInfo } = {}

function Harbor.aquariumOf(player: Player): Types.AquariumInfo?
	return byPlayer[player]
end

-- Чей аквариум под номером index; nil — свободен.
function Harbor.ownerOf(index: number): Player?
	return owners[index]
end

function Harbor.all(): { Types.AquariumInfo }
	return aquariums
end

local function assign(player: Player)
	for i, info in aquariums do
		if not owners[i] then
			owners[i] = player
			byPlayer[player] = info
			player:SetAttribute("Aquarium", i)
			return
		end
	end
	player:Kick("Server is full, try another one")
end

local function release(player: Player)
	local info = byPlayer[player]
	if info then
		owners[info.index] = nil
		byPlayer[player] = nil
		info.sign.Text = "FREE"
	end
end

function Harbor.init()
	aquariums = World.build()
	for _, info in aquariums do
		info.sign.Text = "FREE"
	end
end

function Harbor.start()
	Players.PlayerAdded:Connect(assign)
	Players.PlayerRemoving:Connect(release)
	for _, player in Players:GetPlayers() do
		if not byPlayer[player] then
			assign(player)
		end
	end
end

return Harbor
