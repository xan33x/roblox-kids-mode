--!strict
-- Стойка с удочками у своего аквариума (World: деталь RodRack). Нажал — окно со всеми
-- удочками: купленные можно взять (EQUIP), в руках — отмечена, остальные под замком
-- с ценой (купить в киоске TACKLE SHOP). Выбор проверяет сервер (Systems/Shop, EquipRod).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Ui = require(script.Parent.Parent.Ui)

local RodRackUi = {}

local function num(value: any): number
	return if typeof(value) == "number" then value else 0
end

function RodRackUi.start()
	local player = Players.LocalPlayer
	local EquipRod =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("EquipRod") :: RemoteEvent
	local gui = Ui.screen("RodRack", 6)
	local window = Ui.window(gui, "MY RODS", "rod", 540, 510)
	local list = Ui.list(window.board, 12)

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
			local held = rod.tier == equipped
			local row = Ui.card({
				Size = UDim2.new(1, -6, 0, 84),
				BackgroundColor3 = if held
					then Color3.fromRGB(255, 243, 200)
					elseif have then Ui.CARD
					else Color3.fromRGB(206, 218, 236),
				LayoutOrder = rod.tier,
				Parent = list,
			}, if held then Ui.ORANGE else Color3.fromRGB(120, 150, 200))
			local plate = Ui.new("Frame", {
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(96, 68),
				BackgroundColor3 = Color3.fromRGB(176, 220, 255),
				Parent = row,
			})
			Ui.corner(plate, 12)
			Ui.volume(plate, 0)
			local _, show = Ui.showcase({
				Size = UDim2.fromScale(1, 1),
				ImageColor3 = if have then Ui.WHITE else Color3.fromRGB(70, 84, 120),
				Parent = plate,
			}, 0)
			show(RodModel.build(rod.tier))
			Ui.label({
				Position = UDim2.fromOffset(114, 9),
				Size = UDim2.new(1, -250, 0, 30),
				TextXAlignment = Enum.TextXAlignment.Left,
				Ink = true,
				Text = rod.name,
				Parent = row,
			})
			Ui.label({
				Position = UDim2.fromOffset(114, 46),
				Size = UDim2.new(1, -250, 0, 24),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Color3.fromRGB(84, 104, 150),
				Outline = 0,
				Text = string.format("Depth ×%s  Luck ×%.2f", Format.big(rod.depth), rod.luck),
				Parent = row,
			})
			local button = Ui.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(122, 54),
				BackgroundColor3 = if held then Ui.ACCENT elseif have then Ui.GOOD else Ui.GREY,
				Icon = if have then nil else "lock",
				Text = if held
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
			window.show(true)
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
			if window.frame.Visible then
				refresh()
			end
		end)
	end
end

return RodRackUi
