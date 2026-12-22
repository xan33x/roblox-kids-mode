--!strict
-- Экран у входа в свой аквариум (World: деталь Tablet). Нажал на экран — открылось меню рыб:
-- сколько рыб и общий доход, у каждой рыбы редкость, размер, мутация, доход и кнопка продажи,
-- чтобы освободить место. Продажу проверяет сервер (Systems/Shop, remote Sell).
-- Чужой экран не открывается.
-- Режим замены: принёс рыбу (Systems/Carry), а мест нет — то же окно с кнопками SWAP
-- и «продать новую». Пока игрок несёт рыбу, над его аквариумом висит метка «сюда».

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local FishArt = require(script.Parent.Parent.FishArt)
local FishFx = require(script.Parent.Parent.FishFx)
local Ui = require(script.Parent.Parent.Ui)

local AquariumUi = {}

function AquariumUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local Sell = remotes:WaitForChild("Sell") :: RemoteEvent
	local Swap = remotes:WaitForChild("Swap") :: RemoteEvent
	local AquariumFull = remotes:WaitForChild("AquariumFull") :: RemoteEvent
	local swapFish: any = nil -- рыба в руках, когда открыт режим замены
	local gui = Ui.screen("AquariumMenu", 6)

	local window = Ui.window(gui, "MY AQUARIUM", "fish", 610, 510)
	local summary = Ui.label({
		Position = UDim2.fromOffset(18, 10),
		Size = UDim2.new(1, -36, 0, 26),
		TextXAlignment = Enum.TextXAlignment.Left,
		Ink = true,
		Parent = window.board,
	})
	local empty = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.55),
		Size = UDim2.new(1, -60, 0, 64),
		TextColor3 = Ui.GREY,
		Outline = 0,
		Text = "No fish yet!\nCast from the pier",
		Visible = false,
		Parent = window.board,
	})
	local list = Ui.list(window.board, 12)
	list.Position = UDim2.fromOffset(8, 42)
	list.Size = UDim2.new(1, -16, 1, -50)

	local function refresh()
		for _, child in list:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local raw = player:GetAttribute("Fish")
		local ok, fishList = pcall(function()
			return HttpService:JSONDecode(if typeof(raw) == "string" then raw else "[]")
		end)
		if not ok or typeof(fishList) ~= "table" then
			fishList = {}
		end
		table.sort(fishList, function(a: any, b: any)
			return (a.income or 0) > (b.income or 0)
		end)
		local income = player:GetAttribute("Income")
		summary.Text = string.format(
			"FISH %d/%d     +$%s/s",
			#fishList,
			Config.Economy.Slots,
			Format.big(if typeof(income) == "number" then income else 0)
		)
		empty.Visible = #fishList == 0 and not swapFish
		window.title.Text = if swapFish then "FULL! SWAP ONE" else "MY AQUARIUM"
		local rows = table.clone(fishList)
		if swapFish then
			table.insert(rows, 1, swapFish)
		end
		for i, fish in rows do
			local isNew = swapFish ~= nil and i == 1
			local info = Config.FishById[fish.id]
			if not info then
				continue
			end
			local rarity = Config.RarityById[info.rarity]
			local tint = FishFx.color(info.rarity)
			local row = Ui.card({
				Size = UDim2.new(1, -6, 0, 96),
				BackgroundColor3 = if isNew then Color3.fromRGB(255, 243, 200) else Ui.CARD,
				LayoutOrder = i,
				Parent = list,
			}, tint)
			-- Портрет рыбы в её мутации на воде своего биома.
			local plate = FishArt.backdrop(fish.id, 12, i * 0.37 % 1, {
				Position = UDim2.fromOffset(8, 8),
				Size = UDim2.fromOffset(110, 80),
				Parent = row,
			})
			Ui.corner(plate, 12)
			Ui.border(plate, Ui.INK, 2.5)
			FishArt.portrait(fish.id, fish.mutation, true, {
				Position = UDim2.fromScale(0.5, 0.5),
				Size = FishArt.SMALL,
				ZIndex = 2,
				Parent = plate,
			})
			local mutation = Fishing.mutationById(fish.mutation)
			local size = Fishing.sizeById(fish.size)
			Ui.label({
				Position = UDim2.fromOffset(128, 7),
				Size = UDim2.new(1, -262, 0, 28),
				TextXAlignment = Enum.TextXAlignment.Left,
				Ink = true,
				Text = (if isNew then "NEW! " else "") .. info.name,
				Parent = row,
			})
			-- Редкость, размер и мутация — цветными плашками: имя остаётся крупным и коротким.
			local tags = { { text = rarity.name, color = tint } }
			if size.id ~= "normal" then
				table.insert(tags, { text = size.name, color = Ui.PINK })
			end
			if mutation then
				table.insert(tags, { text = mutation.name, color = mutation.color })
			end
			for k, item in tags do
				local tag = Ui.new("Frame", {
					Position = UDim2.fromOffset(128 + (k - 1) * 98, 38),
					Size = UDim2.fromOffset(92, 23),
					BackgroundColor3 = item.color,
					Parent = row,
				})
				Ui.corner(tag, 11)
				Ui.border(tag, Ui.INK, 2)
				Ui.volume(tag, 0)
				Ui.label({
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromScale(0.5, 0.5),
					Size = UDim2.new(1, -12, 0.8, 0),
					Text = string.upper(item.text),
					Outline = 2,
					Parent = tag,
				})
			end
			Ui.label({
				Position = UDim2.fromOffset(128, 64),
				Size = UDim2.new(1, -262, 0, 24),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = Color3.fromRGB(28, 160, 60),
				Outline = 0,
				Text = "+$" .. Format.big(fish.income) .. "/s",
				Parent = row,
			})
			local sell = Ui.button({
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -10, 0.5, 0),
				Size = UDim2.fromOffset(116, 66),
				BackgroundColor3 = if swapFish and not isNew then Ui.BLUE else Ui.ORANGE,
				Text = (if swapFish and not isNew then "SWAP\n+$" else "SELL\n$")
					.. Format.big(fish.income * Config.Economy.SellSeconds),
				Parent = row,
			})
			local uid = fish.uid
			sell.Activated:Connect(function()
				if isNew then
					Swap:FireServer("new")
				elseif swapFish then
					Swap:FireServer(uid)
				else
					Sell:FireServer(uid)
				end
			end)
		end
	end

	local function openFrom(tablet: Instance?)
		FishArt.preload()
		if tablet and tablet:GetAttribute("Aquarium") == player:GetAttribute("Aquarium") then
			refresh()
			window.show(true)
		end
	end
	ProximityPromptService.PromptTriggered:Connect(function(prompt: ProximityPrompt)
		if prompt.Name == "TabletPrompt" then
			openFrom(prompt.Parent)
		end
	end)
	-- Нажатие прямо на экран (мышь или палец).
	local function hook(detector: Instance)
		if detector:IsA("ClickDetector") and detector.Name == "TabletClick" then
			detector.MouseClick:Connect(function(who: Player)
				if who == player then
					openFrom(detector.Parent)
				end
			end)
		end
	end
	for _, d in workspace:GetDescendants() do
		hook(d)
	end
	workspace.DescendantAdded:Connect(hook)

	AquariumFull.OnClientEvent:Connect(function(fish: any)
		if typeof(fish) == "table" and typeof(fish.id) == "string" and Config.FishById[fish.id] then
			swapFish = fish
			refresh()
			window.show(true)
		end
	end)
	table.insert(window.closed, function()
		swapFish = nil
	end)

	-- Метка над своим аквариумом, пока несёшь рыбу: без текста-чата, стрелкой.
	local marker = Ui.new("BillboardGui", {
		Name = "DropHere",
		Size = UDim2.fromOffset(140, 110),
		StudsOffset = Vector3.new(0, 4, 0),
		AlwaysOnTop = true,
		Enabled = false,
		Parent = gui,
	})
	local arrow = Ui.label({
		Size = UDim2.fromScale(1, 0.6),
		Text = "▼",
		TextColor3 = Ui.ACCENT,
		Outline = 4,
		Parent = marker,
	})
	Ui.label({
		Position = UDim2.fromScale(0, 0.6),
		Size = UDim2.fromScale(1, 0.4),
		Text = "HERE!",
		Outline = 4,
		Parent = marker,
	})
	game:GetService("RunService").RenderStepped:Connect(function()
		local carrying = player:GetAttribute("Carrying") ~= nil
		local index = player:GetAttribute("Aquarium")
		local aq = workspace:FindFirstChild("Harbor")
		aq = if aq then aq:FindFirstChild("Aquariums") else nil
		aq = if aq then aq:FindFirstChild("Aquarium" .. tostring(index)) else nil
		local door = if aq then aq:FindFirstChild("DoorField", true) else nil
		marker.Adornee = if door and door:IsA("BasePart") then door else nil
		marker.Enabled = carrying and marker.Adornee ~= nil
		if marker.Enabled then
			marker.StudsOffset = Vector3.new(0, 6 + math.sin(os.clock() * 5) * 0.8, 0)
		end
		arrow.Visible = true
		if not carrying and swapFish then
			swapFish = nil
			window.show(false)
		end
	end)

	player:GetAttributeChangedSignal("Fish"):Connect(function()
		if window.frame.Visible then
			refresh()
		end
	end)
end

return AquariumUi
