--!strict
-- Эмоции без чата: игрок выбирает одну из поз, и над его головой на 3 секунды
-- появляется её значок. Его видят все рядом. У детей до 9 лет текстовый чат выключен,
-- поэтому так они могут «сказать» что-то друг другу.
-- Клиент присылает только id позы; сервер проверяет его и ограничивает частоту.

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
-- Подключаем Remotes ради побочного эффекта: модуль создаёт папку ReplicatedStorage.Remotes.
require(script.Parent.Parent.Game.Remotes)

local Emotes = {}

local SHOW_SECONDS = 3
local COOLDOWN_SECONDS = 1.5

local lastUse: { [Player]: number } = {}

local function show(player: Player, poseId: string)
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if not head or not head:IsA("BasePart") then
		return
	end
	local old = head:FindFirstChild("EmoteBubble")
	if old then
		old:Destroy()
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "EmoteBubble"
	gui.Size = UDim2.fromOffset(72, 72)
	gui.StudsOffset = Vector3.new(0, 3, 0)
	gui.MaxDistance = 80
	gui.AlwaysOnTop = true
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Text = Config.PoseById[poseId].symbol
	label.Parent = gui
	gui.Parent = head
	Debris:AddItem(gui, SHOW_SECONDS)
end

function Emotes.init()
	local remote = Instance.new("RemoteEvent")
	remote.Name = "Emote"
	remote.OnServerEvent:Connect(function(player: Player, poseId: any)
		if typeof(poseId) ~= "string" or not Config.PoseById[poseId] then
			return
		end
		local now = os.clock()
		local last = lastUse[player]
		if last and now - last < COOLDOWN_SECONDS then
			return
		end
		lastUse[player] = now
		show(player, poseId)
	end)
	remote.Parent = ReplicatedStorage:FindFirstChild("Remotes")
end

function Emotes.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		lastUse[player] = nil
	end)
end

return Emotes
