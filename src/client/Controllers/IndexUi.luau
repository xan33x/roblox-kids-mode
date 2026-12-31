--!strict
-- Индекс коллекции: все виды по биомам, у каждого — облики (обычный и мутации).
-- Не пойман — чёрный силуэт. Каждые Config.Index.Step новых клеток дают удачу навсегда
-- (считает сервер, Systems/Fishing). Тап по карточке — рыба крупно, облики переключаются.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishArt = require(script.Parent.Parent.FishArt)
local FishFx = require(script.Parent.Parent.FishFx)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Parent.Ui)

local IndexUi = {}

local LOOKS = #Config.Mutations + 1
-- Страницы: биомы и последней — монстры, которых дают только за победу над Кракеном.
local PAGES = table.clone(Config.Zones)
table.insert(PAGES, Config.KrakenZone)
local NORMAL = Color3.fromRGB(110, 190, 255) -- цвет клетки обычного облика

local function lookColor(look: number): Color3
	return if look == 0 then NORMAL else Config.Mutations[look].color
end

function IndexUi.start()
	local player = Players.LocalPlayer
	local ChooseZone =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("ChooseZone") :: RemoteEvent
	local gui = Ui.screen("Index", 5)
	-- Первый раз — вскоре после входа, когда мир уже загрузился.
	task.delay(12, FishArt.preload)
	local open = Ui.dockTile("right", 2, "book", "INDEX", "purple")
	local window = Ui.window(gui, "INDEX", "book", 716, 530, "blue", 178)
	local board = window.board

	-- Общий счёт: сколько клеток собрано и сколько это даёт удачи.
	local total = Ui.bar({
		Position = UDim2.fromOffset(6, 4),
		Size = UDim2.fromOffset(300, 38),
		Parent = board,
	}, Color3.fromRGB(255, 176, 30))
	local totalText = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.new(1, -30, 0.66, 0),
		ZIndex = 4,
		Parent = total.frame,
	})
	local _, luckText = Ui.pill("clover", {
		Position = UDim2.fromOffset(324, 4),
		Size = UDim2.fromOffset(170, 38),
		Parent = board,
	})
	luckText.TextColor3 = Color3.fromRGB(150, 255, 140)

	-- Ловить в открытом биоме, чтобы добрать его страницу: иначе сильный игрок сюда не вернётся.
	local fishHere = Ui.button({
		Position = UDim2.fromOffset(510, 0),
		Size = UDim2.fromOffset(178, 46),
		Theme = "green",
		Parent = board,
	})

	-- Рыбы в окне, биомы — кубиками справа от него.
	local tabs: { TextButton } = {}
	local list = Ui.list({
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.fromOffset(692, 368),
		Parent = board,
	}, 14, Vector2.new(152, 176))

	-- Рыба крупно вместо списка.
	local detail = Ui.inset({
		Position = UDim2.fromOffset(4, 56),
		Size = UDim2.fromOffset(682, 364),
		Visible = false,
		ZIndex = 5,
		Parent = board,
	})
	-- Сцена с рыбой собирается заново под каждый вид и облик.
	local stage = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.new(1, -24, 0, 204),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = detail,
	})
	local scene = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = stage,
	})
	local back = Ui.button({
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(96, 46),
		Theme = "red",
		Text = "BACK",
		ZIndex = 4,
		Parent = stage,
	})
	local name = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.new(1, -40, 0, 36),
		Outline = 4,
		ZIndex = 4,
		Parent = stage,
	})
	local hint = Ui.label({
		Position = UDim2.fromOffset(14, 220),
		Size = UDim2.new(1, -28, 0, 27),
		TextColor3 = Ui.SOFT,
		Outline = 2,
		ZIndex = 2,
		Parent = detail,
	})
	local looks = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 252),
		Size = UDim2.new(1, -24, 0, 104),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = detail,
	})
	Ui.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(100, 46),
		CellPadding = UDim2.fromOffset(9, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = looks,
	})

	local dex: { [string]: number } = {}
	local function owned(id: string, look: number): boolean
		return bit32.extract(dex[id] or 0, look) == 1
	end
	local function read()
		local raw = player:GetAttribute("Dex")
		local ok, value = pcall(function()
			return HttpService:JSONDecode(if typeof(raw) == "string" then raw else "{}")
		end)
		dex = if ok and typeof(value) == "table" then value else {}
	end

	-- Виды, которые уже есть в игре: остальные ждут своих моделей и в счёт не идут.
	local species: { Types.Fish } = {}
	for _, fish in Config.Fish do
		if FishModel.has(fish.id) then
			table.insert(species, fish)
		end
	end

	-- Искры вокруг мутанта: вспыхивают по очереди.
	local function twinkle(parent: Instance, color: Color3)
		for i, at in { { 0.3, 0.28 }, { 0.7, 0.2 }, { 0.75, 0.62 }, { 0.26, 0.66 } } do
			local spark = Ui.fx("spark", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(at[1], at[2]),
				Size = UDim2.fromOffset(0, 0),
				ImageColor3 = color:Lerp(Ui.WHITE, 0.65),
				ZIndex = 3,
				Parent = parent,
			})
			local info = TweenInfo.new(
				0.6,
				Enum.EasingStyle.Sine,
				Enum.EasingDirection.InOut,
				-1,
				true,
				0.25 * i
			)
			Ui.loop(spark, info, { Size = UDim2.fromOffset(44, 44), Rotation = 45 })
		end
	end

	local zoneShown = 1
	local fishShown: Types.Fish? = nil
	local lookShown = 0
	local stale = true -- карточки устарели, пока их не было видно

	local function number(key: string, default: number): number
		local value = player:GetAttribute(key)
		return if typeof(value) == "number" then value else default
	end
	local function refreshHere()
		local reach = Fishing.zoneFor(Fishing.depth(number("Strength", Config.Power.PerLevel)))
		local best, picked = math.min(number("BestZone", 1), reach), number("FishZone", 0)
		local here = if picked > 0 then math.min(picked, best) else best
		if zoneShown > #Config.Zones then
			fishHere.Text = "BEAT THE KRAKEN"
			Ui.paint(fishHere, "gray")
		elseif zoneShown > best then
			fishHere.Text = "NOT REACHED"
			Ui.paint(fishHere, "gray")
		elseif zoneShown == here then
			fishHere.Text = "FISHING HERE"
			Ui.paint(fishHere, "yellow")
		else
			fishHere.Text = "FISH HERE!"
			Ui.paint(fishHere, "green")
		end
	end
	fishHere.Activated:Connect(function()
		if zoneShown <= number("BestZone", 1) then
			ChooseZone:FireServer(zoneShown)
		end
	end)
	for _, key in { "BestZone", "FishZone", "Strength" } do
		player:GetAttributeChangedSignal(key):Connect(refreshHere)
	end

	-- Какие облики у вида бывают.
	local function looksOf(id: string): { number }
		local out = {}
		for look = 0, LOOKS - 1 do
			if Fishing.canLook(id, look) then
				table.insert(out, look)
			end
		end
		return out
	end

	-- «1 in 50 BILLION»: настоящий шанс при удаче ×1 (Fishing.odds). У Common его нет.
	local function oddsOf(fish: Types.Fish, mutation: Types.Mutation?): string
		if fish.zone == Config.KrakenZone.id then
			return "Kraken monster"
		end
		local n = Fishing.odds(fish.id, "normal", if mutation then mutation.id else nil)
		return if n < 2 then "the most common" else "1 in " .. Format.words(n) .. " at LUCK ×1"
	end

	local function openFish(fish: Types.Fish, look: number)
		fishShown, lookShown = fish, look
		detail.Visible = true
		list.Visible = false
		local have = owned(fish.id, look)
		local mutation = if look > 0 then Config.Mutations[look] else nil
		scene:ClearAllChildren()
		local back3d = FishArt.backdrop(fish.id, 4, 0.5, {
			Size = UDim2.fromScale(1, 1),
			Parent = scene,
		})
		Ui.border(back3d, Color3.fromRGB(4, 3, 2), 3)
		local portrait = FishArt.portrait(fish.id, if mutation then mutation.id else nil, have, {
			Position = UDim2.new(0.5, 0, 0.46, 4),
			Size = FishArt.LARGE,
			ZIndex = 2,
			Parent = scene,
		})
		FishArt.sway(portrait, 8)
		if have and mutation then
			twinkle(scene, mutation.color)
		end
		name.Text = if (dex[fish.id] or 0) == 0
			then "???"
			else (if mutation then mutation.name .. " " else "") .. fish.name
		hint.Text = if have
			then "Caught!  " .. oddsOf(fish, mutation) .. "  ·  Income ×" .. Format.big(
				if mutation then mutation.income else 1
			)
			elseif mutation and fish.zone ~= Config.KrakenZone.id then "Not caught yet:  "
				.. oddsOf(fish, mutation)
			elseif mutation then "Not caught yet:  1 in " .. Format.big(mutation.oneIn)
			elseif fish.zone == Config.KrakenZone.id then "Not caught yet:  beat the Kraken!"
			else "Not caught yet:  " .. oddsOf(fish, nil)
		for _, child in looks:GetChildren() do
			if child:IsA("TextButton") then
				child:Destroy()
			end
		end
		for i = 1, LOOKS do
			local which = i - 1
			if not Fishing.canLook(fish.id, which) then
				continue
			end
			local got = owned(fish.id, which)
			local cell = Ui.button({
				Size = UDim2.fromOffset(100, 46),
				Theme = if got then Ui.theme(lookColor(which)) else "gray",
				Text = if which == 0 then "Normal" else Config.Mutations[which].name,
				LayoutOrder = i,
				Parent = looks,
			})
			if which == look then
				Ui.border(cell, Color3.fromRGB(180, 255, 25), 4)
			end
			cell.Activated:Connect(function()
				openFish(fish, which)
			end)
		end
	end

	-- Назад к списку: карточки на месте, если за это время ничего не поймали.
	local function closeFish()
		detail.Visible = false
		list.Visible = true
		fishShown = nil
		scene:ClearAllChildren()
	end

	local function fill()
		stale = false
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		closeFish()
		local zoneId = PAGES[zoneShown].id
		for order, fish in species do
			if fish.zone ~= zoneId then
				continue
			end
			local bits = dex[fish.id] or 0
			local known = bits > 0
			local tint = FishFx.color(fish.rarity)
			local rank = 0
			for i, rarity in Config.Rarities do
				if rarity.id == fish.rarity then
					rank = i
				end
			end
			-- Тёмная ячейка; в окошке — вода своего биома и портрет, под ним цвет редкости.
			local card = Ui.slot({ LayoutOrder = rank * 1000 + order, Parent = list })
			local plate = FishArt.backdrop(fish.id, 0, order * 0.37 % 1, {
				Position = UDim2.fromOffset(5, 5),
				Size = UDim2.new(1, -10, 0, 94),
				Parent = card,
			})
			FishArt.portrait(fish.id, nil, known, {
				Position = UDim2.fromScale(0.5, 0.5),
				Size = FishArt.SMALL,
				ZIndex = 2,
				Parent = plate,
			})
			if not known then
				Ui.label({
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.fromScale(0.5, 0.5),
					Text = "?",
					Outline = 3,
					ZIndex = 3,
					Parent = plate,
				})
			end
			Ui.new("Frame", {
				Position = UDim2.fromOffset(5, 99),
				Size = UDim2.new(1, -10, 0, 4),
				BackgroundColor3 = tint,
				BorderSizePixel = 0,
				ZIndex = 3,
				Parent = card,
			})
			Ui.label({
				Position = UDim2.fromOffset(9, 105),
				Size = UDim2.new(1, -18, 0, 42),
				TextWrapped = true,
				Text = if known then fish.name else "???",
				Outline = 2.4,
				ZIndex = 4,
				Parent = card,
			})
			-- Точки обликов: горят те, что пойманы. Первые шесть в ряд, остальные под ними.
			local dots = looksOf(fish.id)
			for i, look in dots do
				local row = (i - 1) // 6
				local inRow = if row == 0 then math.min(6, #dots) else #dots - 6
				local column = (i - 1) % 6 - (inRow - 1) / 2
				local dot = Ui.new("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, column * 17, 0, 154 + row * 13),
					Size = UDim2.fromOffset(10, 10),
					BackgroundColor3 = if owned(fish.id, look)
						then lookColor(look)
						else Color3.fromRGB(62, 72, 84),
					ZIndex = 4,
					Parent = card,
				})
				Ui.border(dot, Color3.fromRGB(4, 3, 2), 1.5)
			end
			card.Activated:Connect(function()
				openFish(fish, 0)
			end)
		end
	end

	local function refresh()
		read()
		local count = Fishing.dexCount(dex)
		local all = 0
		for _, fish in species do
			all += #looksOf(fish.id)
		end
		total.set(count / math.max(1, all))
		totalText.Text = string.format("%d / %d FOUND", count, all)
		luckText.Text = string.format("LUCK +%d%%", (Fishing.dexLuck(count) - 1) * 100 + 0.5)
		for i, tab in tabs do
			local got, most = 0, 0
			for _, fish in species do
				if fish.zone == PAGES[i].id then
					most += #looksOf(fish.id)
					got += Fishing.dexCount({ [fish.id] = dex[fish.id] or 0 })
				end
			end
			tab.Text = string.format("%s\n%d/%d", PAGES[i].name, got, most)
			Ui.border(
				tab,
				if i == zoneShown then Color3.fromRGB(180, 255, 25) else Ui.INK,
				if i == zoneShown then 4 else 2
			)
		end
		refreshHere()
	end

	-- Вкладки стоят во всю высоту окна: новый биом делает их ниже, а не уводит за край экрана.
	local step = math.min(64, 528 // #PAGES)
	for i, page in PAGES do
		local tab = Ui.button({
			Position = UDim2.fromOffset(728, 2 + (i - 1) * step),
			Size = UDim2.fromOffset(166, step - 8),
			TextHeight = 0.74,
			Theme = Ui.theme(page.water),
			Parent = window.frame,
		})
		tab.Activated:Connect(function()
			zoneShown = i
			refresh()
			fill()
			list.CanvasPosition = Vector2.zero
		end)
		tabs[i] = tab
	end
	back.Activated:Connect(function()
		if stale then
			fill()
		else
			closeFish()
		end
	end)
	table.insert(window.closed, closeFish)
	open.Activated:Connect(function()
		local visible = not window.frame.Visible
		window.show(visible)
		if visible then
			FishArt.preload()
			refresh()
			fill()
		end
	end)
	-- Поймал новое: открытую рыбу обновляем сразу, список — когда его снова увидят.
	player:GetAttributeChangedSignal("Dex"):Connect(function()
		stale = true
		if window.frame.Visible then
			refresh()
			if fishShown then
				openFish(fishShown, lookShown)
			else
				fill()
			end
		end
	end)
end

return IndexUi
