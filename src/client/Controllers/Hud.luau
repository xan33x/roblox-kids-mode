--!strict
-- Главный интерфейс: деньги и доход в секунду, сила, рекорд глубины, полоса силы до следующего
-- биома (решение 5), крупные надписи от сервера (Toast).
-- Всё показанное — только отражение атрибутов игрока; считает сервер.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local Hud = {}

local GOAL = Color3.fromRGB(38, 184, 246) -- полоса «до следующего биома»

local function attr(player: Player, name: string, default: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

function Hud.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local gui = Ui.screen("Hud", 1)

	-- Правый верхний угол — под кнопки меню. Список игроков Roblox рисуется поверх всего и закрыл бы
	-- их, а в нём только ники: таблицы рекордов в игре нет. В меню Roblox (Esc) он остаётся.
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	-- Полосу Roblox сверху слева целиком убирать нельзя: в ней выход и жалобы. Убираем лишнее в ней:
	-- эмоции, съёмку, магазин. В катсценах и в бою уходит и чат (client/Cutscene).
	for _, name in { "EmotesMenu", "Captures", "SelfView", "AvatarSwitcher", "ExperienceShop" } do
		pcall(function()
			StarterGui:SetCoreGuiEnabled((Enum.CoreGuiType :: any)[name], false)
		end)
	end

	-- Деньги с доходом, под ними сила и рекорд глубины. Ниже — кнопки меню (Ui.dockTile).
	local stats = Ui.new("Frame", {
		Position = UDim2.fromOffset(Ui.edge(gui), Ui.top()),
		Size = UDim2.fromOffset(290, Ui.STATS_HIGH),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.scaled(stats)
	table.insert(Ui.corners, stats)
	gui.ClipToDeviceSafeArea = false
	local function placeStats()
		stats.Position = UDim2.fromOffset(Ui.edge(gui), Ui.top())
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeStats)
	Ui.placed(placeStats)
	local purse = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.fromOffset(290, 64),
		BackgroundTransparency = 1,
		Parent = stats,
	})
	local moneyScale = Ui.new("UIScale", { Parent = purse })
	Ui.icon("cash", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(28, 31),
		Size = UDim2.fromOffset(64, 64),
		Rotation = -8,
		Parent = purse,
	})
	local money = Ui.label({
		Position = UDim2.fromOffset(64, 0),
		Size = UDim2.fromOffset(224, 40),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Ui.GOTHAM,
		Tone = Ui.MONEY,
		Edge = Ui.MONEY_INK,
		Outline = 3.4,
		Parent = purse,
	})
	Ui.extrude(money, Ui.MONEY_INK, 3)
	local income = Ui.label({
		Position = UDim2.fromOffset(66, 40),
		Size = UDim2.fromOffset(200, 23),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Ui.GOTHAM,
		Outline = 2.6,
		Parent = purse,
	})
	Ui.extrude(income, Ui.INK)
	local strengthPill, strength = Ui.pill("dumbbell", {
		Position = UDim2.fromOffset(2, 63),
		Size = UDim2.fromOffset(92, 29),
		Parent = stats,
	})
	local _, best = Ui.pill("anchor", {
		Position = UDim2.fromOffset(100, 63),
		Size = UDim2.fromOffset(92, 29),
		Parent = stats,
	})

	Ui.new("UIScale", { Name = "Pop", Parent = strengthPill })
	Ui.anchors.power = strengthPill -- сюда влетает мускул за новый уровень (Controllers/LevelBar)

	-- Полоса сверху по центру: сколько силы накачано и сколько нужно до биома, которого крючок
	-- ещё не достаёт. На тренировке тоже она (27.12.2026): видно, ради чего качаешься. Уровень и опыт
	-- — в своей шкале внизу (Controllers/LevelBar).
	local goal = Ui.bar({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(430, 44),
		Parent = gui,
	}, GOAL)
	Ui.scaled(goal.frame)
	table.insert(Ui.underWindow, goal.frame)
	local goalText = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, -1),
		Size = UDim2.new(1, -96, 0.62, 0),
		ZIndex = 4,
		Parent = goal.frame,
	})
	Ui.extrude(goalText, Ui.INK, 3)
	-- Слева — следующий биом, справа — сила и сколько её нужно.
	local rightText = Ui.label({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -46, 0.5, -1),
		Size = UDim2.new(0.5, -10, 0.52, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		Visible = false,
		ZIndex = 4,
		Parent = goal.frame,
	})
	Ui.extrude(rightText, Ui.INK, 3)
	local leftText = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 16, 0.5, -1),
		Size = UDim2.new(0.5, -30, 0.62, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Visible = false,
		ZIndex = 4,
		Parent = goal.frame,
	})
	Ui.extrude(leftText, Ui.INK, 3)
	local function badge(icon: string): any
		return Ui.icon(icon, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -6, 0.5, 0),
			Size = UDim2.fromOffset(66, 66),
			Rotation = 8,
			ZIndex = 5,
			Parent = goal.frame,
		})
	end
	local anchorBadge, powerBadge = badge("anchor"), badge("power")
	-- Одна надпись по центру или пара по краям; left — какая доля полосы у левой.
	local function split(left: number?)
		rightText.Visible, leftText.Visible = left ~= nil, left ~= nil
		goalText.Visible = left == nil
		if left then
			leftText.Size = UDim2.new(left, -16, 0.62, 0)
			rightText.Size = UDim2.new(1 - left, -54, 0.52, 0)
		end
	end
	-- Под ней — отсчёт общего «2X TRAIN» (Systems/Training).
	local rush, rushText = Ui.pill("bolt", {
		Size = UDim2.fromOffset(190, 30),
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(rush)
	table.insert(Ui.underWindow, rush)
	-- У самого верхнего края, вровень с кнопками Roblox; не помещается по центру — правее них.
	local function placeGoal()
		local k, width = Ui.scale(), gui.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local frame = goal.frame
		-- Координаты экрана начинаются под полосой Roblox, поэтому поднимаемся на её высоту.
		local bar = GuiService:GetGuiInset().Y
		local y = math.max((bar - 44 * k) / 2, 10 * k) - bar
		local from = GuiService.TopbarInset.Min.X + 12
		if width / 2 - 215 * k > from then
			frame.AnchorPoint = Vector2.new(0.5, 0)
			frame.Position = UDim2.new(0.5, 0, 0, y)
			frame.Size = UDim2.fromOffset(430, 44)
		else
			frame.AnchorPoint = Vector2.zero
			frame.Position = UDim2.fromOffset(from, y)
			frame.Size = UDim2.fromOffset(math.clamp((width - from - 30) / k, 180, 430), 44)
		end
		rush.AnchorPoint = frame.AnchorPoint
		rush.Position = frame.Position + UDim2.fromOffset(0, 44 * k + 10)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeGoal)
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(placeGoal)
	Ui.placed(placeGoal)

	-- Заливка едет плавно (Ui.glide).
	local glide = Ui.glide(0.7)
	local mode, share, tint = "", 0, GOAL
	local shownMode = ""

	local lastMoney = attr(player, "Money", 0)
	local function refresh()
		local now = attr(player, "Money", 0)
		money.Text = "$" .. Format.big(now)
		-- Крупная прибавка: деньги подпрыгивают. На каждый тик дохода — нет, это мельтешит.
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

		-- Биом, до которого крючок сейчас не достаёт, и сколько силы для него нужно.
		local power = attr(player, "Strength", Config.Power.PerLevel)
		local open = Fishing.zoneFor(Fishing.depth(power))
		local nextZone = Config.Zones[open + 1]
		-- Выбрал биом помельче в индексе: полоса напоминает, где он сейчас ловит.
		local here = Config.Zones[attr(player, "FishZone", 0)]
		if here then
			mode, share, tint = "here", 1, here.water
			goalText.Text = "FISHING: " .. string.upper(here.name)
		elseif nextZone then
			local goalPower = nextZone.power
			mode, share, tint = nextZone.name, math.min(power / goalPower, 1), GOAL
			leftText.Text = "NEXT: " .. string.upper(nextZone.name)
			rightText.Text = Format.big(power) .. " / " .. Format.big(goalPower)
		else
			mode, share, tint = "all", 1, GOAL
			goalText.Text = "ALL BIOMES REACHED!"
		end
		-- Крючок уже достаёт до нового биома, но там ещё не был: зовём забросить.
		local fresh = here == nil and open > attr(player, "BestZone", 1)
		if fresh then
			goalText.Text = string.upper(Config.Zones[open].name) .. " OPEN! CAST!"
		end
		goalText.TextColor3 = if fresh then Ui.GOOD else Ui.WHITE
		-- Рука на конце — там, где числа силы; якорь — где только надпись.
		local numbers = here == nil and nextZone ~= nil and not fresh
		anchorBadge.Visible, powerBadge.Visible = not numbers, numbers
		split(if numbers then 0.64 else nil)
	end
	for _, name in
		{
			"Money",
			"Income",
			"Strength",
			"BestDepth",
			"BestZone",
			"FishZone",
		}
	do
		player:GetAttributeChangedSignal(name):Connect(refresh)
	end
	refresh()

	RunService.RenderStepped:Connect(function(dt)
		local snap = mode ~= shownMode
		shownMode = mode
		goal.set(glide(share, dt, snap), tint)
		-- «2X TRAIN»: последняя минута до него и пока он идёт.
		local t = workspace:GetServerTimeNow()
		local ends = tonumber(workspace:GetAttribute("TrainRush")) or 0
		local starts = tonumber(workspace:GetAttribute("TrainRushNext")) or 0
		local on = t < ends
		rush.Visible = goal.frame.Visible
			and (on or (starts > t and starts - t < Config.Training.Rush.Soon))
		if rush.Visible then
			local left = math.ceil((if on then ends else starts) - t)
			rushText.Text = string.format(
				if on then "2X TRAIN  %d:%02d" else "2X TRAIN IN  %d:%02d",
				left // 60,
				left % 60
			)
			rushText.TextColor3 = if on then Ui.ACCENT else Ui.WHITE
		end
	end)

	-- Крупные надписи от сервера: поверх окон, а если окно открыто — у нижнего края.
	local toasts = Ui.screen("Toasts", 8)
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.38),
		Size = UDim2.fromOffset(760, 96),
		BackgroundTransparency = 1,
		Parent = toasts,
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
		bad = { color = Ui.BAD, height = 42, seconds = 3.5 },
		info = { color = Ui.WHITE, height = 38, seconds = 2.5 },
	}
	local token = 0
	local remote = remotes:WaitForChild("Toast") :: RemoteEvent
	remote.OnClientEvent:Connect(function(text: any, kind: any)
		local style = STYLE[kind] or STYLE.info
		token += 1
		local mine = token
		toast.Text = tostring(text)
		holder.Position = UDim2.fromScale(0.5, if Ui.hasWindow() then 0.92 else 0.38)
		toast.TextColor3 = style.color
		-- Не шире места между кнопками слева и таким же полем справа: на телефоне надпись
		-- ложилась бы на меню.
		local free = (toasts.AbsoluteSize.X - 2 * (Ui.dockEnd() + 10)) / Ui.scale()
		toast.Size = UDim2.fromOffset(math.clamp(free, 400, 760), style.height)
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
