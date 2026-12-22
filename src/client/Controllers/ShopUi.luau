--!strict
-- Магазин удочек: слева своя удочка, справа следующая, под ней — насколько вырастут глубина,
-- удача и рывок на тренировке. Деталей нет: новая удочка и есть улучшение (раздел 11 GDD).
-- Открывается кнопкой RODS рядом с деньгами и у киоска снастей.
-- Цены и проверки — на сервере (Systems/Shop); здесь только показ и намерение.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Ui = require(script.Parent.Parent.Ui)

local ShopUi = {}

local STATS: { { key: string, text: string, icon: string } } = {
	{ key = "depth", text = "DEPTH", icon = "anchor" },
	{ key = "luck", text = "LUCK", icon = "clover" },
	{ key = "pull", text = "PULL", icon = "dumbbell" },
}

local function attr(player: Player, name: string, default: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function times(value: number): string
	return "×" .. (if value >= 100 then Format.big(value) else string.format("%.4g", value))
end

-- Карточка удочки с 3D-моделью.
local function card(parent: Instance, x: number, caption: string, edge: Color3)
	local frame = Ui.card({
		Position = UDim2.fromOffset(x, 18),
		Size = UDim2.fromOffset(238, 190),
		Parent = parent,
	}, edge)
	Ui.label({
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -20, 0, 20),
		TextColor3 = edge:Lerp(Ui.INK, 0.35),
		Outline = 0,
		Text = caption,
		Parent = frame,
	})
	local sea = Ui.biome(1, 12, 0.5, {
		Position = UDim2.fromOffset(8, 32),
		Size = UDim2.new(1, -16, 0, 110),
		Parent = frame,
	})
	Ui.border(sea, Ui.INK, 2.5)
	Ui.fx("glow", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1.1),
		ImageTransparency = 0.3,
		Parent = sea,
	})
	local view = Ui.new("ViewportFrame", {
		Position = UDim2.fromOffset(8, 32),
		Size = UDim2.new(1, -16, 0, 110),
		ZIndex = 2,
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(205, 215, 230),
		LightDirection = Vector3.new(-0.5, -1, 0.6),
		Parent = frame,
	})
	local camera = Ui.new("Camera", { FieldOfView = 24, Parent = view })
	view.CurrentCamera = camera
	local name = Ui.label({
		Position = UDim2.new(0, 10, 1, -44),
		Size = UDim2.new(1, -20, 0, 34),
		Ink = true,
		Parent = frame,
	})
	return function(tier: number?)
		local old = view:FindFirstChildOfClass("Model")
		if old then
			old:Destroy()
		end
		local rod = if tier then Config.Rods[tier] else nil
		name.Text = if rod then rod.name else "MAX!"
		if rod then
			local model = RodModel.build(rod.tier)
			model:PivotTo(CFrame.Angles(0.32, 0, 0) * model:GetPivot())
			model.Parent = view
			-- Камера сбоку, удочка целиком: по длине или по высоте, что не влезает.
			local size, center = model:GetExtentsSize(), model:GetBoundingBox().Position
			local aspect = math.max(1, view.AbsoluteSize.X / math.max(1, view.AbsoluteSize.Y))
			local half = math.max(size.Z / 2 / aspect, size.Y / 2) * 1.2
			local away = half / math.tan(math.rad(camera.FieldOfView / 2)) + size.X / 2
			camera.CFrame = CFrame.lookAt(center + Vector3.new(away, away * 0.06, 0), center)
		end
	end
end

function ShopUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local Buy = remotes:WaitForChild("Buy") :: RemoteEvent
	local gui = Ui.screen("Shop", 5)

	local open = Ui.iconButton("rod", "RODS", Ui.ORANGE, {
		Size = UDim2.fromOffset(100, 106),
		LayoutOrder = 1,
		Parent = Ui.dock(),
	})
	-- «!» на кнопке: хватает денег на следующую удочку.
	local alert = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(84, 16),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Ui.BAD,
		Visible = false,
		ZIndex = 5,
		Parent = open,
	})
	Ui.corner(alert, 15)
	Ui.border(alert, Ui.INK, 3)
	Ui.label({ Size = UDim2.fromScale(1, 1), Text = "!", ZIndex = 6, Parent = alert })

	local window = Ui.window(gui, "ROD SHOP", "rod", 590, 500)
	local board = window.board
	local showMine = card(board, 20, "YOUR BEST", Ui.BLUE)
	local showNext = card(board, 300, "NEXT ROD", Ui.ORANGE)
	Ui.icon("bolt", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(279, 112),
		Size = UDim2.fromOffset(74, 74),
		ZIndex = 4,
		Parent = board,
	})

	local rows: { [string]: { now: TextLabel, after: TextLabel } } = {}
	for i, stat in STATS do
		local row = Ui.card({
			Position = UDim2.fromOffset(20, 222 + (i - 1) * 42),
			Size = UDim2.fromOffset(518, 36),
			Parent = board,
		}, Color3.fromRGB(170, 200, 232))
		Ui.icon(stat.icon, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, 24, 0.5, 0),
			Size = UDim2.fromOffset(44, 44),
			Parent = row,
		})
		local function cell(x: number, width: number, align: Enum.TextXAlignment): TextLabel
			return Ui.label({
				Position = UDim2.fromOffset(x, 5),
				Size = UDim2.fromOffset(width, 26),
				TextXAlignment = align,
				Ink = true,
				Parent = row,
			})
		end
		cell(54, 150, Enum.TextXAlignment.Left).Text = stat.text
		local now = cell(210, 110, Enum.TextXAlignment.Right)
		now.TextColor3 = Ui.GREY
		local after = cell(340, 164, Enum.TextXAlignment.Left)
		after.TextColor3 = Color3.fromRGB(28, 160, 60)
		rows[stat.key] = { now = now, after = after }
	end
	local buy = Ui.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -12),
		Size = UDim2.fromOffset(330, 62),
		BackgroundColor3 = Ui.GOOD,
		Icon = "cash",
		Radius = 20,
		Parent = board,
	})
	buy.Activated:Connect(function()
		Buy:FireServer("rod")
	end)

	local shownTier = 0
	local function refresh()
		local tier = attr(player, "Rod", 1)
		local upcoming = Config.Rods[tier + 1]
		alert.Visible = upcoming ~= nil and attr(player, "Money", 0) >= upcoming.price
		if not window.frame.Visible then
			return
		end
		local mine = Config.Rods[tier]
		local after = Config.Rods[tier + 1]
		if tier ~= shownTier then
			shownTier = tier
			showMine(tier)
			showNext(if after then tier + 1 else nil)
		end
		for _, stat in STATS do
			local row = rows[stat.key]
			row.now.Text = times((mine :: any)[stat.key])
			row.after.Text = if after then "▶ " .. times((after :: any)[stat.key]) else ""
		end
		if after then
			buy.Text = "BUY $" .. Format.big(after.price)
			buy.BackgroundColor3 = if attr(player, "Money", 0) >= after.price
				then Ui.GOOD
				else Ui.GREY
		else
			buy.Text = "BEST ROD!"
			buy.BackgroundColor3 = Ui.GREY
		end
	end
	local function show(visible: boolean)
		window.show(visible)
		refresh()
	end
	open.Activated:Connect(function()
		show(not window.frame.Visible)
	end)
	-- Киоск снастей у входа на причал открывает этот же магазин.
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == "ShopPrompt" then
			show(true)
		end
	end)
	for _, name in { "Money", "Rod" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
end

return ShopUi
