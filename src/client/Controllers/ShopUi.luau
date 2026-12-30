--!strict
-- Магазин удочек: все удочки игры списком. Любую можно купить сразу, даже через несколько
-- ступеней, если хватает денег; более слабые становятся своими сами. Купленные можно брать.
-- Открывается кнопкой RODS и у киоска снастей. Цены и проверки — на сервере (Systems/Shop).

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Ui = require(script.Parent.Parent.Ui)

local ShopUi = {}

local HIGH = 218 -- высота карточки
local TILT = 0.72 -- наклон удочки на картинке, радиан
local STATS: { { key: string, icon: string } } = {
	{ key = "xp", icon = "dumbbell" },
	{ key = "cash", icon = "cash" },
}

local function attr(player: Player, name: string, default: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

local function times(value: number): string
	return "×" .. (if value >= 100 then Format.big(value) else string.format("%.4g", value))
end

-- Удочка наискосок целиком: от катушки до навершия, по нему удочки и различают.
local function picture(parent: Instance, tier: number)
	local view = Ui.new("ViewportFrame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -8, 1, -8),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(215, 222, 235),
		LightColor = Color3.fromRGB(255, 250, 238),
		LightDirection = Vector3.new(-0.6, -1, 0.4),
		ZIndex = 3,
		Parent = parent,
	})
	local camera = Ui.new("Camera", { FieldOfView = 20, Parent = view })
	view.CurrentCamera = camera
	local model = RodModel.build(tier)
	model:PivotTo(CFrame.Angles(TILT, 0, 0))
	model.Parent = view
	local aim = CFrame.Angles(TILT, 0, 0) * Vector3.new(0, -0.05, -2.9)
	camera.CFrame = CFrame.lookAt(aim + Vector3.new(16.2, 1.1, 0), aim)
end

function ShopUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local Buy = remotes:WaitForChild("Buy") :: RemoteEvent
	local EquipRod = remotes:WaitForChild("EquipRod") :: RemoteEvent
	local gui = Ui.screen("Shop", 5)

	local open = Ui.dockTile("left", 1, "rod", "RODS", "red")
	-- «!» на кнопке: хватает денег на удочку лучше своей.
	local alert = Ui.badge(open)
	local window = Ui.window(gui, "ROD SHOP", "rod", 900, 540, "pink")
	local list = Ui.list({
		Size = UDim2.fromScale(1, 1),
		Parent = window.board,
	}, 12)

	local buttons: { TextButton } = {}
	local status: { TextLabel } = {}
	-- Карточки строятся, когда магазин открыли впервые: двенадцать 3D-удочек.
	local function build()
		for tier, rod in Config.Rods do
			local tint = RodModel.color(tier)
			local card = Ui.card({
				Size = UDim2.new(1, -8, 0, HIGH),
				LayoutOrder = tier,
				Parent = list,
			})
			local plate = Ui.panel({
				Position = UDim2.fromOffset(10, 10),
				Size = UDim2.fromOffset(200, HIGH - 20),
				ZIndex = 2,
				Parent = card,
			}, Ui.theme(tint).face)
			picture(plate, tier)
			local title = Ui.label({
				Position = UDim2.fromOffset(228, 9),
				Size = UDim2.fromOffset(400, 36),
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = rod.name,
				Edge = Color3.fromRGB(17, 13, 32),
				Outline = 3,
				ZIndex = 3,
				Parent = card,
			})
			Ui.extrude(title, Color3.fromRGB(17, 13, 32))
			status[tier] = Ui.label({
				Position = UDim2.fromOffset(228, 47),
				Size = UDim2.fromOffset(400, 24),
				TextXAlignment = Enum.TextXAlignment.Left,
				Outline = 2.2,
				ZIndex = 3,
				Parent = card,
			})
			for i, stat in STATS do
				local _, value = Ui.pill(stat.icon, {
					Position = UDim2.fromOffset(232 + (i - 1) * 126, HIGH - 46),
					Size = UDim2.fromOffset(116, 32),
					ZIndex = 3,
					Parent = card,
				})
				value.Text = times((rod :: any)[stat.key])
			end
			-- Способность: чем эта удочка не похожа на другие.
			Ui.label({
				Position = UDim2.fromOffset(228, HIGH - 81),
				Size = UDim2.new(1, -244, 0, 26),
				TextXAlignment = Enum.TextXAlignment.Left,
				RichText = true,
				Text = `<font color="#FFD23C">{rod.skill.name}</font>  {rod.skill.text}`,
				Outline = 2.4,
				ZIndex = 3,
				Parent = card,
			})
			-- Кубики удачи, которые удочка бросает перед забросом.
			for i, kind in rod.dice do
				Ui.icon("die_" .. kind, {
					Position = UDim2.fromOffset(226 + (i - 1) * 62, 74),
					Size = UDim2.fromOffset(58, 58),
					ZIndex = 3,
					Parent = card,
				})
			end
			local button = Ui.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -14, 0, 80), -- под ней способность во всю ширину
				Size = UDim2.fromOffset(196, 70),
				Theme = "cash",
				Glossy = true,
				ZIndex = 4,
				Parent = card,
			})
			button.Activated:Connect(function()
				if tier <= attr(player, "Rod", 1) then
					EquipRod:FireServer(tier)
				elseif attr(player, "Money", 0) >= rod.price then
					Ui.sound("buy")
					Buy:FireServer("rod", tier)
				end
			end)
			buttons[tier] = button
		end
	end

	local function refresh()
		local mine = attr(player, "Rod", 1)
		local held, money = attr(player, "RodEquipped", 1), attr(player, "Money", 0)
		local upcoming = Config.Rods[mine + 1]
		alert.Visible = upcoming ~= nil and money >= upcoming.price
		if not window.frame.Visible then
			return
		end
		for tier, button in buttons do
			local rod = Config.Rods[tier]
			local note = status[tier]
			local text, theme
			if tier == held then
				text, theme = "IN HAND", "gray"
				note.Text, note.TextColor3 = "In your hand", Ui.GOOD
			elseif tier <= mine then
				text, theme = "TAKE", "blue"
				note.Text, note.TextColor3 = "Yours", Ui.BLUE:Lerp(Ui.WHITE, 0.3)
			else
				local enough = money >= rod.price
				text, theme = "$" .. Format.big(rod.price), if enough then "cash" else "gray"
				note.Text = if enough
					then "You can buy it!"
					else "Need $" .. Format.big(rod.price - money) .. " more"
				note.TextColor3 = if enough then Ui.ACCENT else Ui.SOFT
			end
			if button.Text ~= text then
				button.Text = text
			end
			if button:GetAttribute("Look") ~= theme then
				button:SetAttribute("Look", theme)
				Ui.paint(button, theme)
			end
		end
	end

	local function show(visible: boolean)
		if visible and #buttons == 0 then
			build()
		end
		window.show(visible)
		refresh()
		if visible then
			-- Сразу на своей лучшей удочке: следующие — под ней.
			local mine = attr(player, "Rod", 1)
			list.CanvasPosition = Vector2.new(0, (mine - 1) * (HIGH + 12) * window.scale())
		end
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
	for _, name in { "Money", "Rod", "RodEquipped" } do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()
end

return ShopUi
