--!strict
-- Главный интерфейс: деньги и доход в секунду, сила, рекорд глубины, полоса
-- «до следующего биома» (решение 5), крупные надписи от сервера (Toast).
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

	-- Деньги с доходом, под ними сила и рекорд: один блок той же высоты, что кнопки рядом.
	local stats = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 14),
		Size = UDim2.fromOffset(250, 106),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.scaled(stats)
	local moneyPill, money = Ui.pill("coin", Color3.fromRGB(40, 200, 96), {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(125, 31),
		Size = UDim2.fromOffset(250, 62),
		Pattern = "coins",
		Sheen = true,
		Parent = stats,
	})
	money.AnchorPoint = Vector2.new(1, 0)
	money.Position = UDim2.new(1, -14, 0, 6)
	money.Size = UDim2.new(1, -79, 0.5, 0)
	local moneyScale = Ui.new("UIScale", { Parent = moneyPill })
	local income = Ui.label({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -14, 1, -6),
		Size = UDim2.new(1, -79, 0.31, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(214, 255, 190),
		Outline = 2,
		ZIndex = 3,
		Parent = moneyPill,
	})
	local _, strength = Ui.pill("dumbbell", Color3.fromRGB(255, 148, 52), {
		Position = UDim2.fromOffset(0, 70),
		Size = UDim2.fromOffset(121, 36),
		Parent = stats,
	})
	local _, best = Ui.pill("anchor", Color3.fromRGB(58, 142, 255), {
		Position = UDim2.fromOffset(129, 70),
		Size = UDim2.fromOffset(121, 36),
		Pattern = "waves",
		Parent = stats,
	})

	-- Полоса «до следующего биома» сверху по центру.
	local goal = Ui.bar({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(430, 44),
		Parent = gui,
	}, Color3.fromRGB(38, 184, 246))
	Ui.scaled(goal.frame)
	local goalText = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, -16, 0.5, 0),
		Size = UDim2.new(1, -84, 0.6, 0),
		ZIndex = 3,
		Parent = goal.frame,
	})
	Ui.socket("lock", Color3.fromRGB(58, 142, 255), {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -5, 0.5, 0),
		Size = UDim2.new(1, -10, 1, -10),
		ZIndex = 3,
		Parent = goal.frame,
	})

	local lastMoney = attr(player, "Money", 0)
	local function refresh()
		local now = attr(player, "Money", 0)
		money.Text = "$" .. Format.big(now)
		-- Крупная прибавка: пилюля подпрыгивает. На каждый тик дохода — нет, это мельтешит.
		if now - lastMoney > attr(player, "Income", 0) * 2 then
			moneyScale.Scale = 1.22
			TweenService:Create(
				moneyScale,
				TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
		lastMoney = now
		income.Text = "+$" .. Format.big(attr(player, "Income", 0)) .. "/s"
		strength.Text = Format.big(attr(player, "Strength", 0))
		best.Text = Format.meters(attr(player, "BestDepth", 0))

		-- До какой глубины крючок дойдёт с PERFECT сейчас и сколько нужно до следующего биома.
		local reach = Fishing.depth(
			attr(player, "Strength", Config.Economy.StartStrength),
			attr(player, "RodEquipped", 1),
			"perfect"
		)
		local bestZone = attr(player, "BestZone", 1)
		local nextZone = Config.Zones[bestZone + 1]
		if nextZone then
			local share = math.clamp(reach / nextZone.depth, 0, 1)
			goal.set(share)
			goalText.Text = string.format(
				"NEXT: %s  %d%%",
				string.upper(nextZone.name),
				math.floor(share * 100)
			)
		else
			goal.set(1)
			goalText.Text = "ALL BIOMES REACHED!"
		end
	end
	for _, name in { "Money", "Income", "Strength", "BestDepth", "BestZone", "RodEquipped" } do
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
		Outline = 4,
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
