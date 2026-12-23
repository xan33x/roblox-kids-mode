--!strict
-- FISHES: все рыбы игрока в одном окне — те, что плавают в аквариуме и приносят деньги, и те,
-- что лежат в запасе. Выбрал рыбу слева — справа она крупно и кнопки: в аквариум, вынуть,
-- продать. Идти к аквариуму не нужно. Проверяет всё сервер (Systems/Shop).
-- Пока игрок несёт улов, над его аквариумом висит стрелка «сюда».

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local FishArt = require(script.Parent.Parent.FishArt)
local FishFx = require(script.Parent.Parent.FishFx)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Parent.Ui)

local FishesUi = {}

type Cell = { slot: TextButton, choose: (boolean) -> (), fish: Types.CaughtFish, inside: boolean }

local function read(player: Player, key: string): { Types.CaughtFish }
	local raw = player:GetAttribute(key)
	local ok, value = pcall(function()
		return HttpService:JSONDecode(if typeof(raw) == "string" then raw else "[]")
	end)
	local out: { Types.CaughtFish } = {}
	if ok and typeof(value) == "table" then
		for _, fish in value do
			if Config.FishById[fish.id] then
				table.insert(out, fish)
			end
		end
	end
	table.sort(out, function(a: Types.CaughtFish, b: Types.CaughtFish)
		return a.income > b.income
	end)
	return out
end

-- Стрелка над своим аквариумом, пока несёшь рыбу: понятно и тем, кто не читает.
local function buildMarker(player: Player)
	local gui = Ui.screen("DropHere", 2)
	local marker = Ui.new("BillboardGui", {
		Name = "DropHere",
		Size = UDim2.fromOffset(170, 120),
		AlwaysOnTop = true,
		Enabled = false,
		Parent = gui,
	})
	Ui.label({
		Size = UDim2.fromScale(1, 0.4),
		FontFace = Ui.GOTHAM,
		Text = "HERE!",
		Outline = 4,
		Parent = marker,
	})
	Ui.label({
		Position = UDim2.fromScale(0, 0.4),
		Size = UDim2.fromScale(1, 0.6),
		Text = "▼",
		TextColor3 = Ui.ACCENT,
		Outline = 4,
		Parent = marker,
	})
	RunService.RenderStepped:Connect(function()
		if player:GetAttribute("Carrying") == nil then
			marker.Enabled = false
			return
		end
		local harbor = workspace:FindFirstChild("Harbor")
		local all = if harbor then harbor:FindFirstChild("Aquariums") else nil
		local mine = if all
			then all:FindFirstChild("Aquarium" .. tostring(player:GetAttribute("Aquarium")))
			else nil
		local door = if mine then mine:FindFirstChild("DoorField", true) else nil
		marker.Adornee = if door and door:IsA("BasePart") then door else nil
		marker.Enabled = marker.Adornee ~= nil
		marker.StudsOffset = Vector3.new(0, 2.5 + math.sin(os.clock() * 5) * 0.8, 0)
	end)
end

function FishesUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local Sell = remotes:WaitForChild("Sell") :: RemoteEvent
	local FishMove = remotes:WaitForChild("FishMove") :: RemoteEvent
	local FishBest = remotes:WaitForChild("FishBest") :: RemoteEvent
	buildMarker(player)

	local gui = Ui.screen("Fishes", 6)
	local open = Ui.tile("fish", "FISHES", "blue", {
		Position = UDim2.fromOffset(118, 0),
		Size = UDim2.fromOffset(106, 108),
		Parent = Ui.dock(),
	})
	local window = Ui.window(gui, "FISHES", "fish", 830, 530, "aqua")
	local board = window.board

	-- Верхняя строка: места, доход и кнопка «лучших в аквариум».
	local _, places = Ui.pill("fish", {
		Position = UDim2.fromOffset(12, 4),
		Size = UDim2.fromOffset(150, 38),
		Parent = board,
	})
	local _, income = Ui.pill("cash", {
		Position = UDim2.fromOffset(178, 4),
		Size = UDim2.fromOffset(178, 38),
		Parent = board,
	})
	Ui.tone(income, Ui.MONEY)
	local best = Ui.button({
		Position = UDim2.fromOffset(372, 0),
		Size = UDim2.fromOffset(128, 46),
		Theme = "yellow",
		Text = "PUT BEST",
		Parent = board,
	})
	best.Activated:Connect(function()
		FishBest:FireServer()
	end)

	local list = Ui.list({
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.fromOffset(502, 368),
		Parent = board,
	}, 12, Vector2.new(150, 142))
	local empty = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(250, 220),
		Size = UDim2.fromOffset(380, 70),
		Text = "No fish yet!\nCast from the pier",
		TextColor3 = Ui.SOFT,
		Parent = board,
	})

	-- Справа выбранная рыба крупно.
	local side = Ui.inset({
		Position = UDim2.fromOffset(514, 0),
		Size = UDim2.fromOffset(290, 422),
		Parent = board,
	})
	local scene = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(266, 178),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = side,
	})
	local function line(y: number, height: number, outline: number): TextLabel
		return Ui.label({
			Position = UDim2.fromOffset(12, y),
			Size = UDim2.fromOffset(266, height),
			Outline = outline,
			ZIndex = 3,
			Parent = side,
		})
	end
	local name, rarity = line(196, 32, 3), line(228, 27, 2.4)
	local traits, earns = line(256, 26, 2.2), line(283, 32, 3)
	earns.FontFace = Ui.GOTHAM
	Ui.tone(earns, Ui.MONEY)
	local move = Ui.button({
		Position = UDim2.fromOffset(16, 318),
		Size = UDim2.fromOffset(258, 48),
		Theme = "green",
		Text = "",
		ZIndex = 3,
		Parent = side,
	})
	local sell = Ui.button({
		Position = UDim2.fromOffset(16, 372),
		Size = UDim2.fromOffset(258, 42),
		Theme = "red",
		Text = "",
		ZIndex = 3,
		Parent = side,
	})

	-- Продажа необратима: ценную рыбу и ту, что в аквариуме, спрашиваем второй раз, а сразу после
	-- продажи кнопка молчит, иначе быстрый второй тап продаёт уже следующую.
	local sureUntil, lockedUntil = 0, 0
	local function sellText(fish: Types.CaughtFish): string
		return "SELL $" .. Format.big(fish.income * Config.Economy.SellSeconds)
	end

	local cells: { Cell } = {}
	local chosen: string? = nil

	local function find(uid: string?): Cell?
		for _, cell in cells do
			if cell.fish.uid == uid then
				return cell
			end
		end
		return nil
	end

	local function show(cell: Cell?)
		chosen = if cell then cell.fish.uid else nil
		for _, one in cells do
			one.choose(one == cell)
		end
		side.Visible = cell ~= nil
		scene:ClearAllChildren()
		if not cell then
			return
		end
		local fish = cell.fish
		local info = Config.FishById[fish.id]
		local tint = FishFx.color(info.rarity)
		local mutation = Fishing.mutationById(fish.mutation)
		local size = Fishing.sizeById(fish.size)
		local back = FishArt.backdrop(fish.id, 4, 0.5, {
			Size = UDim2.fromScale(1, 1),
			Parent = scene,
		})
		Ui.border(back, Color3.fromRGB(4, 3, 2), 3)
		FishArt.sway(
			FishArt.portrait(fish.id, fish.mutation, true, {
				Position = UDim2.new(0.5, 0, 0.5, 4),
				Size = FishArt.LARGE,
				ZIndex = 2,
				Parent = scene,
			}),
			7
		)
		name.Text = info.name
		rarity.Text = string.upper(Config.RarityById[info.rarity].name)
		Ui.tone(rarity, Ui.theme(tint).face)
		traits.Text = (if size.id == "normal" then "Normal size" else string.upper(size.name))
			.. (if mutation then "  +  " .. string.upper(mutation.name) else "")
		traits.TextColor3 = if mutation then mutation.color:Lerp(Ui.WHITE, 0.4) else Ui.SOFT
		earns.Text = "+$" .. Format.big(fish.income) .. "/s"
		move.Text = if cell.inside then "TAKE OUT" else "PUT IN"
		Ui.paint(move, if cell.inside then "blue" else "green")
		sureUntil = 0
		sell.Text = sellText(fish)
		Ui.paint(sell, "red")
	end

	local function add(fish: Types.CaughtFish, inside: boolean, order: number)
		local info = Config.FishById[fish.id]
		local tint = FishFx.color(info.rarity)
		local slot, choose = Ui.slot({ LayoutOrder = order, Parent = list })
		local plate = FishArt.backdrop(fish.id, 0, order * 0.37 % 1, {
			Position = UDim2.fromOffset(5, 5),
			Size = UDim2.new(1, -10, 1, -46),
			ZIndex = 1,
			Parent = slot,
		})
		FishArt.portrait(fish.id, fish.mutation, true, {
			Position = UDim2.fromScale(0.5, 0.5),
			Size = FishArt.SMALL,
			ZIndex = 2,
			Parent = plate,
		})
		-- Полоска цвета редкости под портретом.
		Ui.new("Frame", {
			Position = UDim2.new(0, 5, 1, -42),
			Size = UDim2.new(1, -10, 0, 4),
			BackgroundColor3 = tint,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = slot,
		})
		Ui.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -7),
			Size = UDim2.new(1, -16, 0, 26),
			FontFace = Ui.GOTHAM,
			Text = "+$" .. Format.big(fish.income) .. "/s",
			Tone = Ui.MONEY,
			Edge = Ui.MONEY_INK,
			Outline = 2.4,
			ZIndex = 4,
			Parent = slot,
		})
		if fish.size ~= "normal" then
			Ui.label({
				Position = UDim2.fromOffset(9, 8),
				Size = UDim2.new(0.66, 0, 0, 25),
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = string.upper(Fishing.sizeById(fish.size).name),
				TextColor3 = Color3.fromRGB(255, 170, 235),
				Outline = 2.2,
				ZIndex = 4,
				Parent = slot,
			})
		end
		if inside then
			Ui.icon("check", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -18, 0, 18),
				Size = UDim2.fromOffset(36, 36),
				ZIndex = 5,
				Parent = slot,
			})
		end
		local cell: Cell = { slot = slot, choose = choose, fish = fish, inside = inside }
		table.insert(cells, cell)
		slot.Activated:Connect(function()
			show(cell)
		end)
	end

	local function refresh()
		local inside, bag = read(player, "Fish"), read(player, "Bag")
		-- Выбранную продали — выделяется та, что встала на её место.
		local at = 1
		for i, cell in cells do
			if cell.fish.uid == chosen then
				at = i
			end
			cell.slot:Destroy()
		end
		table.clear(cells)
		for i, fish in inside do
			add(fish, true, i)
		end
		for i, fish in bag do
			add(fish, false, 100 + i)
		end
		empty.Visible = #cells == 0
		places.Text = string.format("%d / %d", #inside, Config.Economy.Slots)
		local earning = player:GetAttribute("Income")
		income.Text = "+$" .. Format.big(if typeof(earning) == "number" then earning else 0) .. "/s"
		-- «Лучших в аквариум» светится, только если есть кого поменять.
		local worst = inside[#inside]
		local better = bag[1] ~= nil
			and (#inside < Config.Economy.Slots or bag[1].income > worst.income)
		Ui.paint(best, if better then "yellow" else "gray")
		show(find(chosen) or cells[math.min(at, #cells)])
	end

	move.Activated:Connect(function()
		if chosen then
			FishMove:FireServer(chosen)
		end
	end)
	sell.Activated:Connect(function()
		local cell, t = find(chosen), os.clock()
		if not cell or t < lockedUntil then
			return
		end
		local rank = Config.RarityById[Config.FishById[cell.fish.id].rarity]
		local dear = cell.inside
			or cell.fish.mutation ~= nil
			or rank.income * Fishing.sizeById(cell.fish.size).income
				>= Config.RarityById.legendary.income
		if dear and t > sureUntil then
			sureUntil, lockedUntil = t + 3, t + 0.35
			sell.Text = "SURE?  " .. sellText(cell.fish)
			Ui.paint(sell, "yellow")
			task.delay(3, function()
				if os.clock() >= sureUntil and sureUntil > 0 and chosen == cell.fish.uid then
					sureUntil = 0
					sell.Text = sellText(cell.fish)
					Ui.paint(sell, "red")
				end
			end)
			return
		end
		lockedUntil = t + 0.6
		Ui.sound("buy")
		Sell:FireServer(cell.fish.uid)
	end)
	open.Activated:Connect(function()
		local visible = not window.frame.Visible
		if visible then
			FishArt.preload()
			refresh()
		end
		window.show(visible)
	end)
	-- Обе половины меняются вместе: перерисовываем один раз за кадр.
	local queued = false
	for _, key in { "Fish", "Bag" } do
		player:GetAttributeChangedSignal(key):Connect(function()
			if window.frame.Visible and not queued then
				queued = true
				task.defer(function()
					queued = false
					refresh()
				end)
			end
		end)
	end
end

return FishesUi
