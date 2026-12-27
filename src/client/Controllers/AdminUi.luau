--!strict
-- Кнопка ADMIN под FISHES и INDEX и её панель (решение владельца от 27.12.2026): только для проверок.
-- Есть у тех, кого сервер пометил атрибутом Admin; что делает каждая кнопка — Systems/Admin.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Ui = require(script.Parent.Parent.Ui)

local AdminUi = {}

type Item = { id: string, text: string, sure: boolean? } -- sure — спросить ещё раз
local ROWS: { { title: string, theme: string, items: { Item } } } = {
	{
		title = "KRAKEN",
		theme = "purple",
		items = {
			{ id = "kraken", text = "SPAWN NOW" },
			{ id = "krakenWin", text = "WIN FIGHT" },
			{ id = "krakenGo", text = "SEND AWAY" },
		},
	},
	{
		title = "TIME",
		theme = "blue",
		items = {
			{ id = "day", text = "DAY" },
			{ id = "sunset", text = "SUNSET" },
			{ id = "night", text = "NIGHT" },
			{ id = "clock", text = "AUTO" },
		},
	},
	{
		title = "ME",
		theme = "green",
		items = {
			{ id = "money", text = "MONEY ×10" },
			{ id = "level", text = "+10 LEVELS" },
			{ id = "rods", text = "ALL RODS" },
			{ id = "speed", text = "SPEED" },
		},
	},
	{
		title = "FISH",
		theme = "yellow",
		items = {
			{ id = "fish", text = "FILL TANK" },
			{ id = "empty", text = "EMPTY TANK", sure = true },
			{ id = "reset", text = "RESET ALL", sure = true },
		},
	},
	{
		title = "GO TO",
		theme = "red",
		items = {
			{ id = "hatch", text = "HATCH" },
			{ id = "pier", text = "PIER" },
			{ id = "tank", text = "MY TANK" },
		},
	},
}
local WIDTH, ROW = 760, 74
local CALM = 0.8 -- секунд после SURE?: двойной тап не должен стереть прогресс

local function build(remote: RemoteEvent)
	local gui = Ui.screen("Admin", 5)
	local window = Ui.window(gui, "ADMIN", "bolt", WIDTH, 78 + 20 + #ROWS * ROW, "blue")
	Ui.dockNote("right", "ADMIN").Activated:Connect(function()
		window.show(not window.frame.Visible)
	end)
	for i, row in ROWS do
		local y = (i - 1) * ROW
		Ui.label({
			Position = UDim2.fromOffset(4, y + 16),
			Size = UDim2.fromOffset(118, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = row.title,
			Outline = 3,
			Parent = window.board,
		})
		local wide = (WIDTH - 24 - 130) / #row.items
		for n, item in row.items do
			local button = Ui.button({
				Position = UDim2.fromOffset(130 + (n - 1) * wide, y + 3),
				Size = UDim2.fromOffset(wide - 8, ROW - 14),
				Theme = row.theme,
				Text = item.text,
				TextHeight = 0.46,
				Parent = window.board,
			})
			local asked = -math.huge
			button.Activated:Connect(function()
				local since = os.clock() - asked
				if item.sure and since < CALM then
					return
				end
				if item.sure and since > 3 then
					asked = os.clock()
					button.Text = "SURE?"
					task.delay(3, function()
						button.Text = item.text
					end)
					return
				end
				asked = -math.huge
				button.Text = item.text
				remote:FireServer(item.id)
				-- Кракен, время и место видны только без окна.
				if row.title ~= "ME" and row.title ~= "FISH" then
					window.show(false)
				end
			end)
		end
	end
end

function AdminUi.start()
	local player = Players.LocalPlayer
	local remote = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Admin") :: RemoteEvent
	while player:GetAttribute("Admin") ~= true do
		player:GetAttributeChangedSignal("Admin"):Wait()
	end
	build(remote)
end

return AdminUi
