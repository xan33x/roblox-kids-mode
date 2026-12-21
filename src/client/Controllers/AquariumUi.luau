--!strict
-- Экран у входа в свой аквариум (World: деталь Tablet). Нажал на экран — открылось меню рыб:
-- сколько рыб и общий доход, у каждой рыбы редкость, размер, мутация, доход и кнопка продажи,
-- чтобы освободить место. Продажу проверяет сервер (Systems/Shop, remote Sell).
-- Чужой экран не открывается.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local AquariumUi = {}

function AquariumUi.start()
	local player = Players.LocalPlayer
	local Sell = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Sell") :: RemoteEvent
	local gui = Ui.screen("AquariumMenu", 4)

	local window = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(460, 500),
		BackgroundColor3 = Color3.fromRGB(28, 30, 38),
		Visible = false,
		Parent = gui,
	})
	Ui.corner(window, 26)
	Ui.border(window, Color3.fromRGB(70, 75, 90), 6) -- рамка «планшета»
	Ui.scaled(window)
	local close = Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = Color3.fromRGB(220, 70, 70),
		Text = "X",
		Parent = window,
	})
	close.Activated:Connect(function()
		window.Visible = false
	end)
	Ui.label({
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.fromOffset(300, 34),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "🐟 MY AQUARIUM",
		Parent = window,
	})
	local summary = Ui.label({
		Position = UDim2.fromOffset(20, 50),
		Size = UDim2.fromOffset(330, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		TextColor3 = Ui.GOOD,
		Parent = window,
	})
	local empty = Ui.label({
		Position = UDim2.fromOffset(20, 200),
		Size = UDim2.new(1, -40, 0, 60),
		TextColor3 = Color3.fromRGB(170, 180, 200),
		Text = "No fish yet!\nCast from the pier 🎣",
		Visible = false,
		Parent = window,
	})
	local list = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(16, 86),
		Size = UDim2.new(1, -32, 1, -102),
		BackgroundTransparency = 1,
		ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = window,
	})
	Ui.new(
		"UIListLayout",
		{ Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = list }
	)

	local function refresh()
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local raw = player:GetAttribute("Fish")
		local ok, fishList = pcall(function()
			return HttpService:JSONDecode(if typeof(raw) == "string" then raw else "[]")
		end)
		if not ok or typeof(fishList) ~= "table" then
			fishList = {}
		end
		table.sort(fishList, function(a: any, b: any)
			return (a.income or 0) > (b.income or 0)
		end)
		local income = player:GetAttribute("Income")
		summary.Text = string.format(
			"Fish %d/%d · +$%s/s",
			#fishList,
			Config.Economy.Slots,
			Format.big(if typeof(income) == "number" then income else 0)
		)
		empty.Visible = #fishList == 0
		for i, fish in fishList do
			local info = Config.FishById[fish.id]
			if not info then
				continue
			end
			local rarity = Config.RarityById[info.rarity]
			local row = Ui.new("Frame", {
				Size = UDim2.new(1, -10, 0, 74),
				BackgroundColor3 = Color3.fromRGB(40, 50, 75),
				LayoutOrder = i,
				Parent = list,
			})
			Ui.corner(row, 12)
			Ui.stroke(row, rarity.color, 2)
			local mutation = Fishing.mutationById(fish.mutation)
			Ui.label({
				Position = UDim2.fromOffset(10, 4),
				Size = UDim2.new(1, -130, 0, 28),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = rarity.color,
				Text = (if mutation then mutation.name .. " " else "") .. info.name,
				Parent = row,
			})
			Ui.label({
				Position = UDim2.fromOffset(10, 32),
				Size = UDim2.new(1, -130, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamBold,
				TextColor3 = Color3.fromRGB(190, 200, 220),
				Text = rarity.name .. " · " .. Fishing.sizeById(fish.size).name,
				Parent = row,
			})
			Ui.label({
				Position = UDim2.fromOffset(10, 52),
				Size = UDim2.new(1, -130, 0, 18),
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamBold,
				TextColor3 = Ui.GOOD,
				Text = "+$" .. Format.big(fish.income) .. "/s",
				Parent = row,
			})
			local sell = Ui.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.fromOffset(104, 56),
				BackgroundColor3 = Color3.fromRGB(230, 120, 50),
				Text = "SELL\n$" .. Format.big(fish.income * Config.Economy.SellSeconds),
				Parent = row,
			})
			local uid = fish.uid
			sell.Activated:Connect(function()
				Sell:FireServer(uid)
			end)
		end
	end

	local function openFrom(tablet: Instance?)
		if tablet and tablet:GetAttribute("Aquarium") == player:GetAttribute("Aquarium") then
			refresh()
			window.Visible = true
		end
	end
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == "TabletPrompt" then
			openFrom(prompt.Parent)
		end
	end)
	-- Нажатие прямо на экран (мышь или палец).
	local function hook(detector: Instance)
		if detector:IsA("ClickDetector") and detector.Name == "TabletClick" then
			detector.MouseClick:Connect(function(who: Player)
				if who == player then
					openFrom(detector.Parent)
				end
			end)
		end
	end
	for _, d in workspace:GetDescendants() do
		hook(d)
	end
	workspace.DescendantAdded:Connect(hook)

	player:GetAttributeChangedSignal("Fish"):Connect(function()
		if window.Visible then
			refresh()
		end
	end)
end

return AquariumUi
