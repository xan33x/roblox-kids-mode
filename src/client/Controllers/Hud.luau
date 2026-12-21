--!strict
-- Главный интерфейс: деньги и доход в секунду, сила, рекорд дальности, полоса
-- «до следующей зоны» (решение 5), крупные надписи от сервера (Toast).
-- Всё показанное — только отражение атрибутов игрока; считает сервер.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local Hud = {}

local function attr(player: Player, name: string, default: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

function Hud.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local gui = Ui.screen("Hud", 1)

	-- Деньги и доход: крупно, слева сверху.
	local stats = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 56),
		Size = UDim2.fromOffset(250, 128),
		BackgroundColor3 = Ui.PANEL,
		BackgroundTransparency = 0.2,
		Parent = gui,
	})
	Ui.corner(stats, 14)
	Ui.scaled(stats)
	local money = Ui.label({
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Ui.ACCENT,
		Parent = stats,
	})
	local income = Ui.label({
		Position = UDim2.fromOffset(12, 46),
		Size = UDim2.new(1, -24, 0, 24),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Ui.GOOD,
		Parent = stats,
	})
	local strength = Ui.label({
		Position = UDim2.fromOffset(12, 72),
		Size = UDim2.new(1, -24, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		Parent = stats,
	})
	local best = Ui.label({
		Position = UDim2.fromOffset(12, 98),
		Size = UDim2.new(1, -24, 0, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		Font = Enum.Font.GothamBold,
		Parent = stats,
	})

	-- Полоса «до следующей зоны» сверху по центру.
	local goal = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(420, 40),
		BackgroundColor3 = Ui.PANEL,
		BackgroundTransparency = 0.25,
		Parent = gui,
	})
	Ui.corner(goal, 12)
	Ui.scaled(goal)
	local goalFill = Ui.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Ui.BLUE,
		BackgroundTransparency = 0.2,
		Parent = goal,
	})
	Ui.corner(goalFill, 12)
	local goalText = Ui.label({
		Size = UDim2.new(1, -16, 1, -8),
		Position = UDim2.fromOffset(8, 4),
		ZIndex = 2,
		Parent = goal,
	})

	local function refresh()
		money.Text = "$" .. Format.big(attr(player, "Money", 0))
		income.Text = "+$" .. Format.big(attr(player, "Income", 0)) .. "/s"
		strength.Text = "💪 Strength " .. Format.big(attr(player, "Strength", 0))
		best.Text = "🎣 Best " .. Format.meters(attr(player, "BestDistance", 0))

		-- Сколько можно забросить с PERFECT сейчас и сколько нужно до следующей зоны.
		local reach = Fishing.distance(
			attr(player, "Strength", Config.Economy.StartStrength),
			attr(player, "Rod", 1),
			attr(player, "Part_handle", 0),
			"perfect"
		)
		local bestZone = attr(player, "BestZone", 1)
		local nextZone = Config.Zones[bestZone + 1]
		if nextZone then
			local share = math.clamp(reach / nextZone.distance, 0, 1)
			goalFill.Size = UDim2.fromScale(share, 1)
			goalText.Text = string.format(
				"Next: %s · %d%%",
				string.upper(nextZone.name),
				math.floor(share * 100)
			)
		else
			goalFill.Size = UDim2.fromScale(1, 1)
			goalText.Text = "All zones reached!"
		end
	end
	for _, name in
		{ "Money", "Income", "Strength", "BestDistance", "BestZone", "Rod", "Part_handle" }
	do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	-- Крупные надписи от сервера.
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.3),
		Size = UDim2.fromOffset(760, 96),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.scaled(holder)
	local toast = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 48),
		TextStrokeTransparency = 0,
		Visible = false,
		Parent = holder,
	})
	local pop = Ui.new("UIScale", { Parent = toast })
	local STYLE = {
		big = { color = Ui.ACCENT, height = 84, seconds = 2.5 },
		good = { color = Ui.GOOD, height = 44, seconds = 2.5 },
		bad = { color = Color3.fromRGB(255, 150, 150), height = 42, seconds = 3.5 },
		info = { color = Ui.WHITE, height = 38, seconds = 2.5 },
	}
	local token = 0
	local remote = remotes:WaitForChild("Toast") :: RemoteEvent
	remote.OnClientEvent:Connect(function(text: any, kind: any)
		local style = STYLE[kind] or STYLE.info
		token += 1
		local mine = token
		toast.Text = tostring(text)
		toast.TextColor3 = style.color
		toast.Size = UDim2.fromOffset(760, style.height)
		toast.Visible = true
		pop.Scale = if kind == "big" then 0.4 else 1
		if kind == "big" then
			TweenService:Create(pop, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
		end
		task.delay(style.seconds, function()
			if mine == token then
				toast.Visible = false
			end
		end)
	end)
end

return Hud
