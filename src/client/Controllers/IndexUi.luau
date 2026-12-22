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
	local open = Ui.iconButton("book", "INDEX", Ui.PURPLE, {
		Size = UDim2.fromOffset(100, 106),
		LayoutOrder = 2,
		Parent = Ui.dock(),
	})
	local window = Ui.window(gui, "FISH INDEX", "book", 796, 510)
	local board = window.board

	-- Общий счёт: сколько клеток собрано и сколько это даёт удачи.
	local total = Ui.bar({
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.new(1, -404, 0, 36),
		Parent = board,
	}, Ui.PURPLE)
	local totalText = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.new(1, -30, 0.74, 0),
		ZIndex = 3,
		Parent = total.frame,
	})
	local _, luckText = Ui.pill("clover", Color3.fromRGB(60, 190, 90), {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -14, 0, 12),
		Size = UDim2.fromOffset(170, 36),
		Parent = board,
	})

	-- Ловить в открытом биоме, чтобы добрать его страницу: иначе сильный игрок сюда не вернётся.
	local fishHere = Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -196, 0, 10),
		Size = UDim2.fromOffset(182, 40),
		BackgroundColor3 = Ui.GOOD,
		Radius = 18,
		Parent = board,
	})

	-- Биомы слева, рыбы справа.
	local tabs: { TextButton } = {}
	local list = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(172, 54),
		Size = UDim2.new(1, -182, 1, -62),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = Ui.PANEL,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = board,
	})
	Ui.new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 8),
		Parent = list,
	})
	Ui.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(130, 156),
		CellPadding = UDim2.fromOffset(12, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = list,
	})

	-- Рыба крупно поверх списка.
	local detail = Ui.card({
		Position = UDim2.fromOffset(172, 54),
		Size = UDim2.new(1, -186, 1, -66),
		Visible = false,
		ZIndex = 5,
		Parent = board,
	}, Ui.INK)
	-- Сцена с рыбой собирается заново под каждый вид и облик.
	local stage = Ui.new("Frame", {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.new(1, -20, 0, 212),
		BackgroundTransparency = 1,
		Parent = detail,
	})
	Ui.corner(stage, 14)
	local scene = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = stage,
	})
	local back = Ui.button({
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(84, 44),
		BackgroundColor3 = Ui.ORANGE,
		Text = "BACK",
		ZIndex = 4,
		Parent = stage,
	})
	local name = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.new(1, -40, 0, 38),
		Outline = 4,
		ZIndex = 4,
		Parent = stage,
	})
	local hint = Ui.label({
		Position = UDim2.fromOffset(14, 226),
		Size = UDim2.new(1, -28, 0, 22),
		Ink = true,
		Parent = detail,
	})
	local looks = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 254),
		Size = UDim2.new(1, -24, 0, 116),
		BackgroundTransparency = 1,
		Parent = detail,
	})
	Ui.new("UIGridLayout", {
		CellSize = UDim2.fromOffset(76, 50),
		CellPadding = UDim2.fromOffset(8, 12),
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
		local best, picked = number("BestZone", 1), number("FishZone", 0)
		local here = if picked > 0 then picked else best
		if zoneShown > best then
			fishHere.Text = "NOT REACHED"
			fishHere.BackgroundColor3 = Ui.GREY
		elseif zoneShown == here then
			fishHere.Text = "FISHING HERE"
			fishHere.BackgroundColor3 = Ui.ACCENT
		else
			fishHere.Text = "FISH HERE!"
			fishHere.BackgroundColor3 = Ui.GOOD
		end
	end
	fishHere.Activated:Connect(function()
		if zoneShown <= number("BestZone", 1) then
			ChooseZone:FireServer(zoneShown)
		end
	end)
	for _, key in { "BestZone", "FishZone" } do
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

	local function openFish(fish: Types.Fish, look: number)
		fishShown, lookShown = fish, look
		detail.Visible = true
		list.Visible = false
		local have = owned(fish.id, look)
		local mutation = if look > 0 then Config.Mutations[look] else nil
		scene:ClearAllChildren()
		local back3d = FishArt.backdrop(fish.id, 14, 0.5, {
			Size = UDim2.fromScale(1, 1),
			Parent = scene,
		})
		Ui.border(back3d, Ui.INK, 3)
		Ui.corner(back3d, 14)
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
			then "Caught!  Income ×" .. Format.big(if mutation then mutation.income else 1)
			elseif mutation then "Not caught yet:  1 in " .. Format.big(mutation.oneIn)
			else "Not caught yet"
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
				BackgroundColor3 = if got then lookColor(which) else Ui.GREY,
				Text = if which == 0 then "Normal" else Config.Mutations[which].name,
				Radius = 14,
				LayoutOrder = i,
				Parent = looks,
			})
			if which == look then
				Ui.border(cell, Ui.ORANGE, 5)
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
		local zoneId = Config.Zones[zoneShown].id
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
			-- Карточка цвета редкости; в окошке — вода своего биома и портрет рыбы.
			local card = Ui.new("TextButton", {
				Text = "",
				AutoButtonColor = false,
				LayoutOrder = rank * 1000 + order,
				Parent = list,
			})
			Ui.candy(card, Ui.deep(tint, 0.12), UDim.new(0, 18), if rank >= 5 then "coins" else nil)
			Ui.border(card, Ui.INK, 3)
			local plate = FishArt.backdrop(fish.id, 12, order * 0.37 % 1, {
				Position = UDim2.fromOffset(7, 7),
				Size = UDim2.new(1, -14, 0, 87),
				ZIndex = 2,
				Parent = card,
			})
			Ui.corner(plate, 12)
			Ui.border(plate, Ui.INK, 2.5)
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
			Ui.label({
				Position = UDim2.fromOffset(8, 97),
				Size = UDim2.new(1, -16, 0, 21),
				Text = if known then fish.name else "???",
				Outline = 2,
				ZIndex = 2,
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
					Position = UDim2.new(0.5, column * 18, 0, 127 + row * 17),
					Size = UDim2.fromOffset(13, 13),
					BackgroundColor3 = if owned(fish.id, look)
						then lookColor(look)
						else Ui.deep(tint, 0.6),
					ZIndex = 2,
					Parent = card,
				})
				Ui.corner(dot, 7)
				Ui.border(dot, Ui.INK, 1.5)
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
				if fish.zone == Config.Zones[i].id then
					most += #looksOf(fish.id)
					got += Fishing.dexCount({ [fish.id] = dex[fish.id] or 0 })
				end
			end
			tab.Text = string.format("%s\n%d/%d", Config.Zones[i].name, got, most)
			Ui.border(tab, if i == zoneShown then Ui.WHITE else Ui.INK, 4)
		end
		refreshHere()
	end

	for i in Config.Zones do
		local tab = Ui.button({
			Position = UDim2.fromOffset(12, 56 + (i - 1) * 62),
			Size = UDim2.fromOffset(146, 54),
			Radius = 16,
			BackgroundColor3 = Config.Zones[i].water,
			Parent = board,
		})
		-- Вкладка — кусочек своего биома.
		local shine = tab:FindFirstChild("Shine")
		if shine then
			shine:Destroy()
		end
		Ui.biome(i, 16, 0.5, {
			Size = UDim2.fromScale(1, 1),
			ImageColor3 = Color3.fromRGB(206, 212, 228),
			Parent = tab,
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
