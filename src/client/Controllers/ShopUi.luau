--!strict
-- Магазин удочек: следующая удочка и 4 детали с уровнями и ценами. Открывается кнопкой 🛒
-- под панелью денег и у киоска снастей. Рыб продают на экране у аквариума (AquariumUi).
-- Цены и проверки — на сервере (Systems/Shop); здесь только показ и намерение.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local ShopUi = {}

local PART_ICON: { [string]: string } =
	{ aim = "🎯", line = "🧵", handle = "💪", reel = "🌀" }
local PART_HINT: { [string]: string } = {
	aim = "Wider PERFECT",
	line = "Deeper water",
	handle = "Longer cast",
	reel = "Faster reel",
}

local function attr(player: Player, name: string, default: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

function ShopUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local Buy = remotes:WaitForChild("Buy") :: RemoteEvent
	local gui = Ui.screen("Shop", 3)

	local open = Ui.button({
		Position = UDim2.fromOffset(12, 194),
		Size = UDim2.fromOffset(120, 56),
		BackgroundColor3 = Color3.fromRGB(255, 160, 40),
		Text = "🛒 SHOP",
		Parent = gui,
	})
	Ui.scaled(open)

	local window = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(360, 480),
		BackgroundColor3 = Ui.PANEL,
		Visible = false,
		Parent = gui,
	})
	Ui.corner(window, 20)
	Ui.stroke(window, Ui.BLUE, 3)
	Ui.scaled(window)
	local close = Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = Color3.fromRGB(220, 70, 70),
		Text = "X",
		Parent = window,
	})
	open.Activated:Connect(function()
		window.Visible = not window.Visible
	end)
	close.Activated:Connect(function()
		window.Visible = false
	end)
	-- Киоск снастей у входа на причал открывает этот же магазин.
	game:GetService("ProximityPromptService").PromptTriggered
		:Connect(function(prompt: ProximityPrompt)
			if prompt.Name == "ShopPrompt" then
				window.Visible = true
			end
		end)

	-- Левая колонка: удочка и детали.
	local rodTitle = Ui.label({
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.fromOffset(330, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = window,
	})
	local rodButton = Ui.button({
		Position = UDim2.fromOffset(20, 56),
		Size = UDim2.fromOffset(300, 52),
		BackgroundColor3 = Color3.fromRGB(60, 170, 90),
		Parent = window,
	})
	rodButton.Activated:Connect(function()
		Buy:FireServer("rod")
	end)
	local partRows: { [string]: { level: TextLabel, button: TextButton } } = {}
	for i, part in Config.Parts.List do
		local y = 120 + (i - 1) * 84
		Ui.label({
			Position = UDim2.fromOffset(20, y),
			Size = UDim2.fromOffset(190, 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = PART_ICON[part.id] .. " " .. part.name,
			Parent = window,
		})
		local level = Ui.label({
			Position = UDim2.fromOffset(20, y + 32),
			Size = UDim2.fromOffset(190, 24),
			TextXAlignment = Enum.TextXAlignment.Left,
			Font = Enum.Font.GothamBold,
			TextColor3 = Ui.ACCENT,
			Parent = window,
		})
		local button = Ui.button({
			Position = UDim2.fromOffset(214, y + 6),
			Size = UDim2.fromOffset(110, 48),
			BackgroundColor3 = Ui.BLUE,
			Parent = window,
		})
		button.Activated:Connect(function()
			Buy:FireServer("part", part.id)
		end)
		partRows[part.id] = { level = level, button = button }
	end

	local function refresh()
		local rodTier = attr(player, "Rod", 1)
		local rod = Fishing.rod(rodTier)
		local money = attr(player, "Money", 0)
		rodTitle.Text = "🎣 " .. rod.name
		local nextRod = Config.Rods[rodTier + 1]
		if nextRod then
			rodButton.Text = string.format("NEW ROD $%s", Format.big(nextRod.price))
			rodButton.BackgroundColor3 = if money >= nextRod.price
				then Color3.fromRGB(60, 170, 90)
				else Color3.fromRGB(90, 90, 110)
		else
			rodButton.Text = "BEST ROD!"
			rodButton.BackgroundColor3 = Color3.fromRGB(90, 90, 110)
		end
		for _, part in Config.Parts.List do
			local row = partRows[part.id]
			local lvl = attr(player, "Part_" .. part.id, 0)
			row.level.Text = string.rep("●", lvl)
				.. string.rep("○", Config.Parts.MaxLevel - lvl)
				.. "  "
				.. PART_HINT[part.id]
			if lvl >= Config.Parts.MaxLevel then
				row.button.Text = "MAX"
				row.button.BackgroundColor3 = Color3.fromRGB(90, 90, 110)
			else
				local cost = Fishing.partCost(rodTier, lvl)
				row.button.Text = "$" .. Format.big(cost)
				row.button.BackgroundColor3 = if money >= cost
					then Ui.BLUE
					else Color3.fromRGB(90, 90, 110)
			end
		end
	end

	for _, name in { "Money", "Rod", "Part_aim", "Part_line", "Part_handle", "Part_reel" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return ShopUi
