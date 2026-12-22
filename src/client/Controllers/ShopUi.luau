--!strict
-- Магазин удочек: слева своя удочка, справа следующая, под ней — насколько вырастут глубина,
-- удача и рывок на тренировке. Деталей нет: новая удочка и есть улучшение (раздел 11 GDD).
-- Открывается кнопкой 🛒 под панелью денег и у киоска снастей.
-- Цены и проверки — на сервере (Systems/Shop); здесь только показ и намерение.

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Ui = require(script.Parent.Parent.Ui)

local ShopUi = {}

local GREY = Color3.fromRGB(90, 90, 110)
local STATS: { { key: string, text: string } } = {
	{ key = "depth", text = "🌊 DEPTH" },
	{ key = "luck", text = "🍀 LUCK" },
	{ key = "pull", text = "💪 PULL SPEED" },
}

local function attr(player: Player, name: string, default: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function times(value: number): string
	return "×" .. (if value >= 100 then Format.big(value) else string.format("%.4g", value))
end

-- Карточка удочки с 3D-моделью.
local function card(parent: Instance, x: number, caption: string)
	local frame = Ui.new("Frame", {
		Position = UDim2.fromOffset(x, 66),
		Size = UDim2.fromOffset(250, 190),
		BackgroundColor3 = Color3.fromRGB(34, 62, 104),
		Parent = parent,
	})
	Ui.corner(frame, 16)
	Ui.label({
		Position = UDim2.fromOffset(10, 6),
		Size = UDim2.new(1, -20, 0, 20),
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.fromRGB(170, 205, 245),
		Text = caption,
		Parent = frame,
	})
	local view = Ui.new("ViewportFrame", {
		Position = UDim2.fromOffset(8, 28),
		Size = UDim2.new(1, -16, 0, 118),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(205, 215, 230),
		LightDirection = Vector3.new(-0.5, -1, 0.6),
		Parent = frame,
	})
	local camera = Ui.new("Camera", { FieldOfView = 24, Parent = view })
	view.CurrentCamera = camera
	local name = Ui.label({
		Position = UDim2.new(0, 10, 1, -42),
		Size = UDim2.new(1, -20, 0, 34),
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
	local gui = Ui.screen("Shop", 3)

	-- Справа от панели денег (Hud): под панелью на телефоне лежит джойстик.
	local corner = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 56),
		Size = UDim2.fromOffset(250, 128),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.scaled(corner)
	local open = Ui.button({
		Position = UDim2.new(1, 12, 0, 0),
		Size = UDim2.fromOffset(120, 64),
		BackgroundColor3 = Color3.fromRGB(255, 160, 40),
		Text = "🎣 RODS",
		Parent = corner,
	})

	local window = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(590, 470),
		BackgroundColor3 = Ui.PANEL,
		Visible = false,
		Parent = gui,
	})
	Ui.corner(window, 20)
	Ui.stroke(window, Ui.BLUE, 3)
	Ui.scaled(window)
	Ui.label({
		Position = UDim2.fromOffset(24, 14),
		Size = UDim2.fromOffset(400, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "🎣 ROD SHOP",
		Parent = window,
	})
	local close = Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 10),
		Size = UDim2.fromOffset(48, 48),
		BackgroundColor3 = Color3.fromRGB(220, 70, 70),
		Text = "X",
		Parent = window,
	})
	local showMine = card(window, 20, "BEST ROD YOU OWN")
	local showNext = card(window, 320, "NEXT ROD")
	Ui.label({
		Position = UDim2.fromOffset(272, 132),
		Size = UDim2.fromOffset(46, 46),
		TextColor3 = Ui.ACCENT,
		Text = ">",
		Parent = window,
	})

	local rows: { [string]: { now: TextLabel, after: TextLabel } } = {}
	for i, stat in STATS do
		local y = 266 + (i - 1) * 36
		local function cell(
			x: number,
			width: number,
			align: Enum.TextXAlignment,
			color: Color3
		): TextLabel
			return Ui.label({
				Position = UDim2.fromOffset(x, y),
				Size = UDim2.fromOffset(width, 28),
				TextXAlignment = align,
				TextColor3 = color,
				Parent = window,
			})
		end
		cell(24, 210, Enum.TextXAlignment.Left, Ui.WHITE).Text = stat.text
		rows[stat.key] = {
			now = cell(240, 110, Enum.TextXAlignment.Right, Color3.fromRGB(200, 210, 225)),
			after = cell(380, 190, Enum.TextXAlignment.Left, Ui.GOOD),
		}
	end
	local buy = Ui.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(340, 66),
		BackgroundColor3 = Ui.GOOD,
		Parent = window,
	})
	buy.Activated:Connect(function()
		Buy:FireServer("rod")
	end)

	local shownTier = 0
	local function refresh()
		if not window.Visible then
			return
		end
		local tier = attr(player, "Rod", 1)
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
			row.after.Text = if after then "> " .. times((after :: any)[stat.key]) else ""
		end
		if after then
			buy.Text = "BUY $" .. Format.big(after.price)
			buy.BackgroundColor3 = if attr(player, "Money", 0) >= after.price
				then Color3.fromRGB(60, 170, 90)
				else GREY
		else
			buy.Text = "BEST ROD!"
			buy.BackgroundColor3 = GREY
		end
	end
	local function show(visible: boolean)
		window.Visible = visible
		refresh()
	end
	open.Activated:Connect(function()
		show(not window.Visible)
	end)
	close.Activated:Connect(function()
		show(false)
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
