--!strict
-- Стойка с удочками у своего аквариума (World: деталь RodRack). Нажал — окно со всеми
-- удочками: купленные можно взять (EQUIP), в руках — отмечена, остальные под замком
-- с ценой (купить в киоске TACKLE SHOP). Выбор проверяет сервер (Systems/Shop, EquipRod).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local RodRackUi = {}

local function num(value: any): number
	return if typeof(value) == "number" then value else 0
end

function RodRackUi.start()
	local player = Players.LocalPlayer
	local EquipRod =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EquipRod") :: RemoteEvent
	local gui = Ui.screen("RodRack", 4)
	local window = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(440, 500),
		BackgroundColor3 = Color3.fromRGB(70, 45, 30),
		Visible = false,
		Parent = gui,
	})
	Ui.corner(window, 20)
	Ui.border(window, Color3.fromRGB(150, 100, 60), 5)
	Ui.scaled(window)
	Ui.label({
		Position = UDim2.fromOffset(20, 14),
		Size = UDim2.fromOffset(300, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "🎣 MY RODS",
		Parent = window,
	})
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
	local list = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(16, 66),
		Size = UDim2.new(1, -32, 1, -82),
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
		local owned = math.max(1, num(player:GetAttribute("Rod")))
		local equipped = math.max(1, num(player:GetAttribute("RodEquipped")))
		for _, rod in Config.Rods do
			local have = rod.tier <= owned
			local row = Ui.new("Frame", {
				Size = UDim2.new(1, -10, 0, 66),
				BackgroundColor3 = if have
					then Color3.fromRGB(110, 75, 50)
					else Color3.fromRGB(55, 40, 30),
				LayoutOrder = rod.tier,
				Parent = list,
			})
			Ui.corner(row, 12)
			if rod.tier == equipped then
				Ui.stroke(row, Ui.ACCENT, 3)
			end
			Ui.label({
				Position = UDim2.fromOffset(10, 4),
				Size = UDim2.new(1, -140, 0, 30),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = if have then Ui.WHITE else Color3.fromRGB(150, 140, 130),
				Text = (if have then "" else "🔒 ") .. rod.name,
				Parent = row,
			})
			Ui.label({
				Position = UDim2.fromOffset(10, 36),
				Size = UDim2.new(1, -140, 0, 22),
				TextXAlignment = Enum.TextXAlignment.Left,
				Font = Enum.Font.GothamBold,
				TextColor3 = Color3.fromRGB(230, 210, 170),
				Text = string.format(
					"Depth ×%s · Luck ×%.2f · Pull ×%.2f",
					Format.big(rod.depth),
					rod.luck,
					rod.pull
				),
				Parent = row,
			})
			local button = Ui.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -8, 0.5, 0),
				Size = UDim2.fromOffset(118, 50),
				BackgroundColor3 = if rod.tier == equipped
					then Color3.fromRGB(90, 90, 90)
					elseif have then Color3.fromRGB(60, 170, 90)
					else Color3.fromRGB(120, 90, 60),
				Text = if rod.tier == equipped
					then "IN HAND"
					elseif have then "EQUIP"
					else "$" .. Format.big(rod.price),
				Parent = row,
			})
			local tier = rod.tier
			button.Activated:Connect(function()
				if tier <= owned and tier ~= equipped then
					EquipRod:FireServer(tier)
				end
			end)
		end
	end

	local function openFrom(rack: Instance?)
		if rack and rack:GetAttribute("Aquarium") == player:GetAttribute("Aquarium") then
			refresh()
			window.Visible = true
		end
	end
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == "RodRackPrompt" then
			openFrom(prompt.Parent)
		end
	end)
	local function hook(d: Instance)
		if d:IsA("ClickDetector") and d.Name == "RackClick" then
			d.MouseClick:Connect(function(who: Player)
				if who == player then
					openFrom(d.Parent)
				end
			end)
		end
	end
	for _, d in workspace:GetDescendants() do
		hook(d)
	end
	workspace.DescendantAdded:Connect(hook)
	for _, name in { "Rod", "RodEquipped" } do
		player:GetAttributeChangedSignal(name):Connect(function()
			if window.Visible then
				refresh()
			end
		end)
	end
end

return RodRackUi
