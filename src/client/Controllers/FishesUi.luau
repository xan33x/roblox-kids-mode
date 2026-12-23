--!strict
-- FISHES: рыбы игрока на двух вкладках — аквариум (плавают и приносят деньги) и рюкзак. Выбрал
-- рыбу слева — справа она крупно и кнопки: в аквариум, в рюкзак, поменять, продать. Открывается
-- кнопкой меню и у входа в свой аквариум. Проверяет всё сервер (Systems/Shop).
-- Пока игрок несёт улов, над его аквариумом висит стрелка «сюда», а внизу экрана — кнопка
-- «в рюкзак»: рыбу можно убрать и ловить дальше (Systems/Carry).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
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

-- «В рюкзак»: видна, пока рыба в руках и ничто её не закрывает.
local function buildStow(player: Player, stow: RemoteEvent)
	local gui = Ui.screen("Stow", 4)
	local button = Ui.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -26),
		Size = UDim2.fromOffset(290, 68),
		Theme = "green",
		Glossy = true,
		Icon = "backpack",
		Text = "BACKPACK",
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(button)
	button.Activated:Connect(function()
		Ui.sound("buy")
		stow:FireServer()
	end)
	RunService.Heartbeat:Connect(function()
		button.Visible = player:GetAttribute("Carrying") ~= nil
			and player:GetAttribute("Casting") == nil
			and not Ui.hasWindow()
	end)
end

function FishesUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local Sell = remotes:WaitForChild("Sell") :: RemoteEvent
	local FishMove = remotes:WaitForChild("FishMove") :: RemoteEvent
	local FishBest = remotes:WaitForChild("FishBest") :: RemoteEvent
	local FishSwap = remotes:WaitForChild("FishSwap") :: RemoteEvent
	buildMarker(player)
	buildStow(player, remotes:WaitForChild("FishStow") :: RemoteEvent)

	local gui = Ui.screen("Fishes", 6)
	local open = Ui.tile("fish", "FISHES", "blue", {
		Position = UDim2.fromOffset(118, 0),
		Size = UDim2.fromOffset(106, 88),
		Parent = Ui.dock(),
	})
	local window = Ui.window(gui, "FISHES", "fish", 830, 530, "aqua")
	local board = window.board

	-- Верхняя строка: вкладки «аквариум» и «рюкзак» со счётом мест и кнопка «лучших в аквариум».
	local bagOpen = false -- какая вкладка открыта
	local swapping: string? = nil -- uid рыбы из рюкзака, которой ищем место в аквариуме
	local function tab(x: number, icon: string): TextButton
		return Ui.button({
			Position = UDim2.fromOffset(x, 0),
			Size = UDim2.fromOffset(178, 46),
			Theme = "gray",
			Icon = icon,
			Text = "",
			Parent = board,
		})
	end
	local tankTab, bagTab = tab(0, "fish"), tab(186, "backpack")
	local best = Ui.button({
		Position = UDim2.fromOffset(372, 0),
		Size = UDim2.fromOffset(128, 46),
		Theme = "yellow",
		Text = "PUT BEST",
		Parent = board,
	})
	best.Activated:Connect(function()
		swapping = nil
		FishBest:FireServer()
	end)

	local list = Ui.list({
		Position = UDim2.fromOffset(0, 54),
		Size = UDim2.fromOffset(502, 368),
		Parent = board,
	}, 12, Vector2.new(150, 142))
	-- Подсказка обмена: поверх нижнего края списка.
	local banner = Ui.panel({
		Position = UDim2.fromOffset(20, 372),
		Size = UDim2.fromOffset(456, 48),
		Visible = false,
		ZIndex = 8,
		Parent = board,
	}, Ui.theme(Color3.fromRGB(255, 190, 40)).face)
	Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -24, 0, 30),
		Text = "TAP A FISH TO SWAP",
		Outline = 3,
		ZIndex = 9,
		Parent = banner,
	})
	local empty = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(250, 220),
		Size = UDim2.fromOffset(380, 70),
		Text = "",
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
		-- Аквариум полон — рыбу из рюкзака можно только поменять на другую.
		local full = #read(player, "Fish") >= Config.Economy.Slots
		move.Text = if cell.inside then "TO BACKPACK" elseif full then "SWAP" else "TO AQUARIUM"
		Ui.paint(move, if cell.inside then "blue" elseif full then "yellow" else "green")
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
		local cell: Cell = { slot = slot, choose = choose, fish = fish, inside = inside }
		table.insert(cells, cell)
		slot.Activated:Connect(function()
			local coming = swapping
			if coming and inside then
				swapping = nil
				banner.Visible = false
				chosen = coming -- она и останется выбранной, уже в аквариуме
				Ui.sound("buy")
				FishSwap:FireServer(coming, fish.uid)
				return
			end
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
		for i, fish in if bagOpen then bag else inside do
			add(fish, not bagOpen, i)
		end
		empty.Visible = #cells == 0
		empty.Text = if bagOpen
			then "Your backpack is empty"
			else "No fish yet!\nCast from the pier"
		-- Рыбы, которую меняли, больше нет в рюкзаке, или место появилось само: обмен не нужен.
		if swapping then
			local still = false
			for _, fish in bag do
				still = still or fish.uid == swapping
			end
			if not still or #inside < Config.Economy.Slots then
				swapping = nil
			end
		end
		banner.Visible = swapping ~= nil
		tankTab.Text = string.format("%d/%d", #inside, Config.Economy.Slots)
		bagTab.Text = string.format("%d/%d", #bag, Config.Economy.Bag)
		Ui.paint(tankTab, if bagOpen then "gray" else "blue")
		Ui.paint(bagTab, if bagOpen then "blue" else "gray")
		-- «Лучших в аквариум» светится, только если есть кого поменять.
		local worst = inside[#inside]
		local better = bag[1] ~= nil
			and (#inside < Config.Economy.Slots or bag[1].income > worst.income)
		Ui.paint(best, if better then "yellow" else "gray")
		show(find(chosen) or cells[math.min(at, #cells)])
	end

	local function turn(toBag: boolean)
		bagOpen = toBag
		list.CanvasPosition = Vector2.zero
		refresh()
	end
	tankTab.Activated:Connect(function()
		swapping = nil
		turn(false)
	end)
	bagTab.Activated:Connect(function()
		swapping = nil
		turn(true)
	end)
	move.Activated:Connect(function()
		local cell = find(chosen)
		if not cell then
			return
		end
		if not cell.inside and #read(player, "Fish") >= Config.Economy.Slots then
			-- Мест нет: выбираем в аквариуме, кого заменить.
			swapping = cell.fish.uid
			turn(false)
			return
		end
		swapping = nil
		FishMove:FireServer(cell.fish.uid)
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
		swapping = nil
		Ui.sound("buy")
		Sell:FireServer(cell.fish.uid)
	end)
	local function openAt(toBag: boolean)
		swapping = nil
		FishArt.preload()
		turn(toBag)
		window.show(true)
	end
	open.Activated:Connect(function()
		if window.frame.Visible then
			window.show(false)
		else
			-- Есть кого положить в аквариум — сразу рюкзак.
			openAt(#read(player, "Bag") > 0 and #read(player, "Fish") < Config.Economy.Slots)
		end
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == "FishesPrompt" then
			openAt(#read(player, "Bag") > 0)
		end
	end)
	-- Подсказка «мои рыбы» горит только у своего аквариума.
	task.spawn(function()
		local tanks = workspace:WaitForChild("Harbor"):WaitForChild("Aquariums")
		while player:GetAttribute("Aquarium") == nil do
			player:GetAttributeChangedSignal("Aquarium"):Wait()
		end
		local mine = tanks:WaitForChild("Aquarium" .. tostring(player:GetAttribute("Aquarium")))
		local prompt = mine:WaitForChild("DoorField"):WaitForChild("FishesPrompt")
		if prompt:IsA("ProximityPrompt") then
			prompt.Enabled = true
		end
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
