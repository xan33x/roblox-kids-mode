--!strict
-- ORDERS: три заказа торговца — какую рыбу принести и что он даст. Окно открывается кнопкой и у
-- доски рядом с киоском; на самой доске висят те же три листка. Когда заказ можно сдать, на
-- кнопке и над торговцем горит «!». Правила — Shared/Orders, проверяет сервер (Systems/Orders).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishArt = require(script.Parent.Parent.FishArt)
local FishFx = require(script.Parent.Parent.FishFx)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Rules = require(ReplicatedStorage.Shared.Orders)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Parent.Ui)

local OrdersUi = {}

local O = Config.Orders
local CARD = Vector2.new(566, 130)
local PAPER_INK = Color3.fromRGB(74, 44, 24)

local function read(player: Player, key: string): { any }
	local raw = player:GetAttribute(key)
	local ok, value = pcall(function()
		return HttpService:JSONDecode(if typeof(raw) == "string" then raw else "[]")
	end)
	return if ok and typeof(value) == "table" then value else {}
end

local function wish(order: Types.Order): string?
	return if order.mutant
		then "MUTANT"
		elseif order.size then string.upper(order.size) .. "+"
		else nil
end

-- Награда: деньги или кубик.
local function prize(order: Types.Order): (string, string)
	if order.die then
		return "die_" .. order.die, "+1"
	end
	return "cash", "$" .. Format.big(order.cash or 0)
end

type Card = {
	frame: Frame,
	scene: Frame,
	name: TextLabel,
	where: TextLabel,
	want: TextLabel,
	give: TextButton,
	skip: TextButton,
	reward: Frame,
	wait: TextLabel,
	sureUntil: number,
}

local function buildCard(parent: Instance, i: number): Card
	local frame = Ui.card({
		Position = UDim2.fromOffset(238, 2 + (i - 1) * (CARD.Y + 10)),
		Size = UDim2.fromOffset(CARD.X, CARD.Y),
		Parent = parent,
	})
	local scene = Ui.new("Frame", {
		Position = UDim2.fromOffset(10, 10),
		Size = UDim2.fromOffset(142, CARD.Y - 20),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = frame,
	})
	local function line(y: number, height: number, outline: number): TextLabel
		return Ui.label({
			Position = UDim2.fromOffset(166, y),
			Size = UDim2.fromOffset(226, height),
			TextXAlignment = Enum.TextXAlignment.Left,
			Outline = outline,
			ZIndex = 3,
			Parent = frame,
		})
	end
	local give = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -12, 1, -14),
		Size = UDim2.fromOffset(150, 52),
		Theme = "green",
		Glossy = true,
		ZIndex = 4,
		Parent = frame,
	})
	local skip = Ui.button({
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 304, 1, -14),
		Size = UDim2.fromOffset(84, 40),
		Theme = "gray",
		Text = "SKIP",
		ZIndex = 4,
		Parent = frame,
	})
	return {
		frame = frame,
		scene = scene,
		name = line(12, 32, 3),
		where = line(46, 27, 2.4),
		want = line(80, 26, 2.4),
		give = give,
		skip = skip,
		reward = Ui.new("Frame", {
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -12, 0, 10),
			Size = UDim2.fromOffset(150, 48),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Parent = frame,
		}),
		wait = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -60, 0, 34),
			TextColor3 = Ui.SOFT,
			ZIndex = 3,
			Parent = frame,
		}),
		sureUntil = 0,
	}
end

-- Торговец в окне: та же модель, что стоит в киоске.
local function buildMerchant(parent: Instance)
	local panel = Ui.panel({
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.fromOffset(222, 288),
		Parent = parent,
	}, Ui.theme(Color3.fromRGB(255, 176, 60)).face)
	local _, show = Ui.showcase({
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.new(1, -8, 1, -8),
		ZIndex = 3,
		Parent = panel,
	}, 0)
	task.spawn(function()
		local harbor = workspace:WaitForChild("Harbor")
		local kiosk = harbor:WaitForChild("Waterfront"):WaitForChild("TackleShop")
		local figure = kiosk:WaitForChild("Merchant")
		local skin = figure:FindFirstChild("Skin_merchant") or figure
		local copy = skin:Clone()
		if copy:IsA("Model") then
			-- Витрина ставит модель по её точке отсчёта: разворачиваем точку, и он смотрит на нас.
			local stand = Instance.new("Model")
			copy.Parent = stand
			stand.WorldPivot = copy:GetPivot() * CFrame.Angles(0, math.pi, 0)
			show(stand)
		end
	end)
	Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.new(1, -20, 0, 30),
		Text = "GOT ANY FISH?",
		Outline = 3,
		ZIndex = 5,
		Parent = panel,
	})
end

function OrdersUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local OrderGive = remotes:WaitForChild("OrderGive") :: RemoteEvent
	local OrderSkip = remotes:WaitForChild("OrderSkip") :: RemoteEvent

	local gui = Ui.screen("Orders", 5)
	local open = Ui.tile("scroll", "ORDERS", "yellow", {
		Position = UDim2.fromOffset(118, 100),
		Size = UDim2.fromOffset(106, 88),
		Parent = Ui.dock(),
	})
	local alert = Ui.badge(open)
	local window = Ui.window(gui, "ORDERS", "scroll", 834, 520, "gold")
	local board = window.board
	buildMerchant(board)

	-- Кубики, которые торговец уже дал: каждый заброс тратит один.
	local shelf = Ui.inset({
		Position = UDim2.fromOffset(2, 300),
		Size = UDim2.fromOffset(222, 118),
		Parent = board,
	})
	local shelfText = Ui.label({
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.new(1, -20, 0, 26),
		Text = "NEXT CASTS",
		Outline = 2.4,
		ZIndex = 3,
		Parent = shelf,
	})
	local shelfRow = Ui.new("Frame", {
		Position = UDim2.fromOffset(8, 40),
		Size = UDim2.new(1, -16, 0, 70),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = shelf,
	})

	local cards: { Card } = {}
	for i = 1, O.Slots do
		cards[i] = buildCard(board, i)
	end
	local shownFor: { string } = {} -- какой заказ нарисован на карточке: портрет не пересобираем

	-- Листки на доске у киоска и «!» над торговцем.
	local papers: { SurfaceGui } = {}
	local bubble: BillboardGui? = nil
	local pinned: { string } = {}
	local function pin(i: number, order: Types.Order?, ready: boolean)
		local paper = papers[i]
		local key = if order then order.id .. tostring(ready) else ""
		if not paper or pinned[i] == key then
			return
		end
		pinned[i] = key
		paper:ClearAllChildren()
		if not order then
			return
		end
		FishArt.portrait(order.fish, nil, true, {
			Position = UDim2.fromOffset(77, 92),
			Size = FishArt.SMALL,
			ZIndex = 2,
			Parent = paper,
		})
		local icon, text = prize(order)
		Ui.icon(icon, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(if order.die then 56 else 34, 186),
			Size = UDim2.fromOffset(54, 54),
			ZIndex = 2,
			Parent = paper,
		})
		Ui.label({
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromOffset(if order.die then 84 else 62, 186),
			Size = UDim2.fromOffset(if order.die then 50 else 86, 32),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = text,
			TextColor3 = PAPER_INK,
			Outline = 0,
			ZIndex = 2,
			Parent = paper,
		})
		if ready then
			Ui.icon("check", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(128, 132),
				Size = UDim2.fromOffset(50, 50),
				ZIndex = 4,
				Parent = paper,
			})
		end
	end

	local slots: { Types.OrderSlot } = {}
	local bag: { Types.CaughtFish }, tank: { Types.CaughtFish } = {}, {}
	local held: Types.CaughtFish? = nil -- рыба в руках

	local function drawCard(i: number)
		local card = cards[i]
		local slot = slots[i]
		local order = if slot then slot.order else nil
		for _, inst in
			{ card.scene, card.name, card.where, card.want, card.give, card.skip, card.reward }
		do
			(inst :: GuiObject).Visible = order ~= nil
		end
		card.wait.Visible = order == nil
		if not order then
			shownFor[i] = ""
			local ready = if slot then slot.readyAt or 0 else 0
			-- Часы сервера: на телефоне время может быть сбито.
			local left = math.max(0, math.ceil(ready - workspace:GetServerTimeNow()))
			card.wait.Text = string.format("NEW ORDER IN %d:%02d", left // 60, left % 60)
			return
		end
		local fish = Config.FishById[order.fish]
		if shownFor[i] ~= order.id then
			shownFor[i] = order.id
			card.sureUntil = 0
			card.scene:ClearAllChildren()
			local back = FishArt.backdrop(order.fish, 4, i * 0.31 % 1, {
				Size = UDim2.fromScale(1, 1),
				Parent = card.scene,
			})
			Ui.border(back, Color3.fromRGB(4, 3, 2), 3)
			FishArt.portrait(order.fish, nil, true, {
				Position = UDim2.fromScale(0.5, 0.5),
				Size = FishArt.SMALL,
				ZIndex = 2,
				Parent = card.scene,
			})
			card.name.Text = fish.name
			card.where.Text = Config.ZoneById[fish.zone].name -- редкость видна по цвету
			card.where.TextColor3 = FishFx.color(fish.rarity):Lerp(Ui.WHITE, 0.35)
			local need = wish(order)
			card.want.Text = need or ""
			card.want.TextColor3 = Ui.PINK
			card.want.Size = UDim2.fromOffset(134, 26)
			card.reward:ClearAllChildren()
			local icon, text = prize(order)
			local wide = if order.die then 104 else 150
			local _, value = Ui.pill(icon, {
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.fromScale(1, 0),
				Size = UDim2.fromOffset(wide, 44),
				ZIndex = 3,
				Parent = card.reward,
			})
			value.Text = text
			if not order.die then
				Ui.tone(value, Ui.MONEY)
			end
		end
		local found = Rules.pick(order, bag, tank, held)
		local text, theme = "CATCH IT", "gray"
		card.want.Text = wish(order) or ""
		if found then
			text, theme = "GIVE", "green"
			if os.clock() < card.sureUntil then
				text, theme = "SURE?", "yellow"
				local size = Fishing.sizeById(found.size)
				local mutation = Fishing.mutationById(found.mutation)
				card.want.Text = (
					if size.id == "normal" then "" else string.upper(size.name) .. " "
				) .. (if mutation then string.upper(mutation.name) else "")
				if card.want.Text == "" then
					card.want.Text = "+$" .. Format.big(found.income) .. "/s"
				end
			end
		end
		if card.give.Text ~= text then
			card.give.Text = text
			Ui.paint(card.give, theme)
		end
	end

	local function refresh()
		slots = read(player, "Orders") :: any
		bag, tank = read(player, "Bag") :: any, read(player, "Fish") :: any
		held = read(player, "CarryFish") :: any
		if held and not held.id then
			held = nil
		end
		local any = false
		for i = 1, O.Slots do
			local slot = slots[i]
			local order = if slot then slot.order else nil
			local ready = order ~= nil and Rules.pick(order, bag, tank, held) ~= nil
			any = any or ready
			pin(i, order, ready)
		end
		alert.Visible = any
		if bubble then
			bubble.Enabled = any and not player:GetAttribute("Casting")
		end
		if not window.frame.Visible then
			return
		end
		for i = 1, O.Slots do
			drawCard(i)
		end
		shelfRow:ClearAllChildren()
		local charms = read(player, "Charms") :: { string }
		shelfText.Text = if #charms > 0 then "NEXT CASTS" else "NO EXTRA DICE"
		shelfText.TextColor3 = if #charms > 0 then Ui.WHITE else Ui.SOFT
		local gap = math.min(62, 206 / math.max(1, #charms))
		for i, kind in charms do
			Ui.icon("die_" .. kind, {
				Position = UDim2.fromOffset((i - 1) * gap, 4),
				Size = UDim2.fromOffset(62, 62),
				ZIndex = 3 + i,
				Parent = shelfRow,
			})
		end
	end

	for i, card in cards do
		local lockedUntil = 0
		card.give.Activated:Connect(function()
			local slot = slots[i]
			local order = if slot then slot.order else nil
			local t = os.clock()
			if not order or t < lockedUntil then
				return
			end
			local fish, inside = Rules.pick(order, bag, tank, held)
			if not fish then
				return
			end
			-- Рыбу из аквариума и ту, что лучше заказа, переспрашиваем и показываем, какая уйдёт.
			if (inside or Rules.tooGood(order, fish)) and t > card.sureUntil then
				card.sureUntil, lockedUntil = t + 3, t + 0.35
				drawCard(i)
				task.delay(3.05, drawCard, i)
				return
			end
			card.sureUntil, lockedUntil = 0, t + 0.6
			Ui.sound("buy")
			OrderGive:FireServer(order.id, fish.uid)
		end)
		card.skip.Activated:Connect(function()
			local slot = slots[i]
			local t = os.clock()
			if slot and slot.order and t >= lockedUntil then
				lockedUntil = t + 0.6
				OrderSkip:FireServer(slot.order.id)
			end
		end)
	end

	local function show(visible: boolean)
		if visible then
			FishArt.preload()
		end
		window.show(visible)
		refresh()
	end
	open.Activated:Connect(function()
		show(not window.frame.Visible)
	end)
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == "OrdersPrompt" then
			show(true)
		end
	end)
	-- Улов, продажа и заказ меняют несколько атрибутов сразу: рисуем один раз за кадр.
	local queued = false
	for _, key in { "Orders", "Fish", "Bag", "Charms", "Casting", "CarryFish" } do
		player:GetAttributeChangedSignal(key):Connect(function()
			if not queued then
				queued = true
				task.defer(function()
					queued = false
					refresh()
				end)
			end
		end)
	end

	task.spawn(function()
		local place = workspace:WaitForChild("Harbor"):WaitForChild("Waterfront")
		local stand = place:WaitForChild("OrderBoard")
		for i = 1, O.Slots do
			local paper = stand:FindFirstChild("Paper" .. (O.Slots + 1 - i), true) -- слева направо
			if paper and paper:IsA("BasePart") then
				papers[i] = Ui.new("SurfaceGui", {
					Name = "Order" .. i,
					Adornee = paper,
					-- Модель повёрнута при импорте на пол-оборота: лицо листка — его задняя грань.
					Face = Enum.NormalId.Back,
					SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
					PixelsPerStud = 80,
					ResetOnSpawn = false,
					LightInfluence = 0.6,
					MaxDistance = 110,
					Parent = player:WaitForChild("PlayerGui"),
				})
			end
		end
		local figure = place:WaitForChild("TackleShop"):WaitForChild("Merchant")
		local head = figure:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			local mark = Ui.new("BillboardGui", {
				Name = "OrderReady",
				Size = UDim2.fromScale(3, 3),
				StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0),
				AlwaysOnTop = true,
				MaxDistance = 160,
				Enabled = false,
				Parent = head,
			})
			Ui.icon("alert", { Size = UDim2.fromScale(1, 1), Parent = mark })
			bubble = mark
		end
		refresh()
	end)
	-- Часы «новый заказ через».
	while true do
		task.wait(1)
		if window.frame.Visible then
			for i = 1, O.Slots do
				if not (slots[i] and slots[i].order) then
					drawCard(i)
				end
			end
		end
	end
end

return OrdersUi
