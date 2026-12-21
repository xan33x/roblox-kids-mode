--!strict
-- Клиентский контроллер «Плюш-Похитителей»: монеты и скорость, крупные надписи для клипов,
-- панель дуэли и «Замри-Повтори». Позы выбираются клавишами 1–4 или кнопками.
-- Клиент только показывает и присылает выбор: всё решает сервер.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local PlushHud = {}

type PoseAnswer = { onAnswer: (string) -> (), answered: boolean }

local function new(className: string, props: { [string]: any }): any
	local inst: any = Instance.new(className :: any)
	for key, value in props do
		if key ~= "Parent" then
			inst[key] = value
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

local function corner(parent: Instance, radius: number)
	new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

function PlushHud.start()
	local player = Players.LocalPlayer
	local remotesFolder = ReplicatedStorage:WaitForChild("Remotes")
	local function remote(name: string): RemoteEvent
		return remotesFolder:WaitForChild(name) :: RemoteEvent
	end
	local Remotes = {
		Toast = remote("Toast"),
		BuySpeed = remote("BuySpeed"),
		DuelStart = remote("DuelStart"),
		DuelPose = remote("DuelPose"),
		DuelInput = remote("DuelInput"),
		DuelEnd = remote("DuelEnd"),
		FreezeState = remote("FreezeState"),
		FreezeRound = remote("FreezeRound"),
		FreezeInput = remote("FreezeInput"),
	}

	local WHITE = Color3.new(1, 1, 1)
	local gui = new("ScreenGui", {
		Name = "PlushHUD",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})

	-- Масштаб под экран ---------------------------------------------------------
	-- Размеры ниже заданы для экрана высотой от 560 точек. На телефоне в альбомной
	-- ориентации (около 390 точек) всё уменьшается, но не меньше 0,6, чтобы кнопки
	-- поз оставались удобными для пальца.

	local camera = workspace.CurrentCamera
	local scales: { UIScale } = {}
	local uiScale = 1
	local function scaled(parent: GuiObject): UIScale
		local s = new("UIScale", { Parent = parent })
		table.insert(scales, s)
		return s
	end
	local function refreshScale()
		local height = camera.ViewportSize.Y
		uiScale = math.clamp(height / 560, 0.6, 1)
		for _, s in scales do
			s.Scale = uiScale
		end
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)

	-- Монеты и скорость ----------------------------------------------------------

	local hud = new("Frame", {
		Position = UDim2.fromOffset(12, 60),
		Size = UDim2.fromOffset(270, 118),
		BackgroundColor3 = Color3.fromRGB(35, 30, 55),
		BackgroundTransparency = 0.2,
		Parent = gui,
	})
	corner(hud, 14)
	scaled(hud)
	local coinsLabel = new("TextLabel", {
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -28, 0, 34),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 220, 90),
		Parent = hud,
	})
	local speedLabel = new("TextLabel", {
		Position = UDim2.fromOffset(14, 44),
		Size = UDim2.new(1, -28, 0, 22),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = WHITE,
		Parent = hud,
	})
	local speedButton = new("TextButton", {
		Position = UDim2.fromOffset(14, 72),
		Size = UDim2.new(1, -28, 0, 36),
		BackgroundColor3 = Color3.fromRGB(90, 200, 120),
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = WHITE,
		Parent = hud,
	})
	corner(speedButton, 10)
	speedButton.Activated:Connect(function()
		Remotes.BuySpeed:FireServer()
	end)

	local function refreshHud()
		coinsLabel.Text = "💰 " .. tostring(player:GetAttribute("Coins") or 0)
		speedLabel.Text = "👟 Кроссовки: "
			.. tostring(player:GetAttribute("SpeedLevel") or 0)
		local cost = player:GetAttribute("SpeedCost")
		if typeof(cost) ~= "number" or cost < 0 then
			speedButton.Text = "👟 Кроссовки на максимуме"
		else
			speedButton.Text = "👟 +1 · " .. cost .. " 💰"
		end
	end
	for _, name in { "Coins", "SpeedLevel", "SpeedCost" } do
		player:GetAttributeChangedSignal(name):Connect(refreshHud)
	end
	refreshHud()

	-- Эмоции без чата -------------------------------------------------------------
	-- Кнопка под панелью монет открывает ряд поз. Выбранная поза на 3 секунды
	-- появляется значком над головой игрока, её видят все рядом (сервер: Systems/Emotes).

	local emoteRemote = remotesFolder:WaitForChild("Emote") :: RemoteEvent
	local emoteBar = new("Frame", {
		Position = UDim2.fromOffset(12, 60 + 118 + 8),
		Size = UDim2.fromOffset(56 + (56 + 8) * #Config.Poses, 56),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	scaled(emoteBar)
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 8),
		Parent = emoteBar,
	})
	local function emoteButton(text: string, color: Color3): TextButton
		local button = new("TextButton", {
			Size = UDim2.fromOffset(56, 56),
			BackgroundColor3 = color,
			BackgroundTransparency = 0.15,
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			TextColor3 = WHITE,
			Text = text,
			Parent = emoteBar,
		})
		corner(button, 14)
		return button
	end
	local toggle = emoteButton("😊", Color3.fromRGB(35, 30, 55))
	local emoteChoices: { TextButton } = {}
	local function setEmotesOpen(open: boolean)
		for _, button in emoteChoices do
			button.Visible = open
		end
	end
	for _, pose in Config.Poses do
		local button = emoteButton(pose.symbol, Color3.fromRGB(90, 70, 150))
		button.Visible = false
		button.Activated:Connect(function()
			emoteRemote:FireServer(pose.id)
			setEmotesOpen(false)
		end)
		table.insert(emoteChoices, button)
	end
	toggle.Activated:Connect(function()
		setEmotesOpen(not emoteChoices[1].Visible)
	end)

	-- Задания дня ----------------------------------------------------------------
	-- Справа посередине: там их не закрывают джойстик и кнопка прыжка на телефоне.
	-- Сервер присылает готовый список в атрибуте Quests (JSON), клиент только рисует.

	local questPanel = new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -12, 0.45, 0),
		Size = UDim2.fromOffset(230, 36),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = Color3.fromRGB(35, 30, 55),
		BackgroundTransparency = 0.2,
		Visible = false,
		Parent = gui,
	})
	corner(questPanel, 14)
	scaled(questPanel)
	new("UIPadding", {
		PaddingTop = UDim.new(0, 8),
		PaddingBottom = UDim.new(0, 8),
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		Parent = questPanel,
	})
	new("UIListLayout", { Padding = UDim.new(0, 6), Parent = questPanel })
	new("TextLabel", {
		Size = UDim2.new(1, 0, 0, 22),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Color3.fromRGB(255, 220, 90),
		Text = "📋 Задания дня",
		LayoutOrder = 0,
		Parent = questPanel,
	})
	local questRows: { Frame } = {}

	local function questRow(order: number): Frame
		local row = new("Frame", {
			Size = UDim2.new(1, 0, 0, 34),
			BackgroundTransparency = 1,
			LayoutOrder = order,
			Parent = questPanel,
		})
		new("TextLabel", {
			Name = "Icon",
			Size = UDim2.fromOffset(34, 34),
			BackgroundTransparency = 1,
			TextScaled = true,
			Parent = row,
		})
		new("TextLabel", {
			Name = "Text",
			Position = UDim2.fromOffset(40, 0),
			Size = UDim2.new(1, -40 - 58, 1, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = WHITE,
			Parent = row,
		})
		new("TextLabel", {
			Name = "Count",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.fromScale(1, 0),
			Size = UDim2.new(0, 54, 1, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBlack,
			TextScaled = true,
			TextXAlignment = Enum.TextXAlignment.Right,
			TextColor3 = WHITE,
			Parent = row,
		})
		return row
	end

	local function refreshQuests()
		local raw = player:GetAttribute("Quests")
		if typeof(raw) ~= "string" then
			questPanel.Visible = false
			return
		end
		local ok, list = pcall(function()
			return HttpService:JSONDecode(raw)
		end)
		if not ok or typeof(list) ~= "table" then
			return
		end
		for i, quest in list do
			local row = questRows[i] or questRow(i)
			questRows[i] = row
			row.Visible = true
			local done = quest.done == true
			local icon = row:FindFirstChild("Icon") :: TextLabel
			local text = row:FindFirstChild("Text") :: TextLabel
			local count = row:FindFirstChild("Count") :: TextLabel
			icon.Text = tostring(quest.icon)
			text.Text = tostring(quest.text)
			text.TextTransparency = if done then 0.5 else 0
			count.Text = if done then "✅" else string.format("%d/%d", quest.progress, quest.goal)
			count.TextColor3 = if done then Color3.fromRGB(130, 255, 150) else WHITE
		end
		for i = #list + 1, #questRows do
			questRows[i].Visible = false
		end
		questPanel.Visible = true
	end
	player:GetAttributeChangedSignal("Quests"):Connect(refreshQuests)
	refreshQuests()

	-- Баннер шторма --------------------------------------------------------------

	local stormBanner = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 56),
		Size = UDim2.fromOffset(460, 44),
		BackgroundColor3 = Color3.fromRGB(255, 90, 160),
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = WHITE,
		Text = "🌪 ПЛЮШ-ШТОРМ: редкие плюши повсюду!",
		Visible = false,
		Parent = gui,
	})
	corner(stormBanner, 12)
	scaled(stormBanner)
	local STORM_LOOK = {
		plush = {
			text = "🌪 ПЛЮШ-ШТОРМ: редкие плюши повсюду!",
			color = Color3.fromRGB(255, 90, 160),
		},
		gift = {
			text = "🎁 ПОДАРКО-ШТОРМ: лови подарки!",
			color = Color3.fromRGB(70, 185, 110),
		},
	}
	local function refreshStorm()
		stormBanner.Visible = ReplicatedStorage:GetAttribute("StormActive") == true
		local look = STORM_LOOK[ReplicatedStorage:GetAttribute("StormKind")] or STORM_LOOK.plush
		stormBanner.Text = look.text
		stormBanner.BackgroundColor3 = look.color
	end
	ReplicatedStorage:GetAttributeChangedSignal("StormActive"):Connect(refreshStorm)
	ReplicatedStorage:GetAttributeChangedSignal("StormKind"):Connect(refreshStorm)
	refreshStorm()

	-- Крупные надписи ------------------------------------------------------------

	-- Рамка-держатель масштабируется под экран, а своя UIScale надписи даёт «выпрыгивание».
	local toastHolder = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.28),
		Size = UDim2.fromOffset(760, 96),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	scaled(toastHolder)
	local toastLabel = new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 48),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextStrokeTransparency = 0,
		Visible = false,
		Parent = toastHolder,
	})
	local toastScale = new("UIScale", { Parent = toastLabel })
	local TOAST_STYLE = {
		big = { color = Color3.fromRGB(255, 220, 60), height = 96, seconds = 2.2 },
		good = { color = Color3.fromRGB(130, 255, 150), height = 48, seconds = 2.5 },
		bad = { color = Color3.fromRGB(255, 150, 150), height = 44, seconds = 4 },
		info = { color = WHITE, height = 40, seconds = 2.5 },
	}
	local toastToken = 0
	Remotes.Toast.OnClientEvent:Connect(function(text, kind)
		local style = TOAST_STYLE[kind] or TOAST_STYLE.info
		toastToken += 1
		local token = toastToken
		toastLabel.Text = text
		toastLabel.TextColor3 = style.color
		toastLabel.Size = UDim2.fromOffset(760, style.height)
		toastLabel.Visible = true
		toastScale.Scale = if kind == "big" then 0.4 else 1
		if kind == "big" then
			TweenService:Create(
				toastScale,
				TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
		end
		task.delay(style.seconds, function()
			if token == toastToken then
				toastLabel.Visible = false
			end
		end)
	end)

	-- Панель поз (дуэль и «Замри-Повтори») ---------------------------------------

	local panel = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromOffset(540, 300),
		BackgroundColor3 = Color3.fromRGB(45, 30, 80),
		BackgroundTransparency = 0.08,
		Visible = false,
		Parent = gui,
	})
	corner(panel, 18)
	scaled(panel)
	-- На время дуэли и турнира панель монет прячем: на телефоне ей не хватает места.
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		hud.Visible = not panel.Visible
		emoteBar.Visible = not panel.Visible
		questPanel.Visible = not panel.Visible and player:GetAttribute("Quests") ~= nil
		setEmotesOpen(false)
	end)
	local panelTitle = new("TextLabel", {
		Position = UDim2.fromOffset(16, 10),
		Size = UDim2.new(1, -32, 0, 32),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = Color3.fromRGB(255, 220, 90),
		Parent = panel,
	})
	local poseSymbol = new("TextLabel", {
		Position = UDim2.fromOffset(16, 46),
		Size = UDim2.new(1, -32, 0, 96),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack,
		TextScaled = true,
		TextColor3 = WHITE,
		Parent = panel,
	})
	local poseText = new("TextLabel", {
		Position = UDim2.fromOffset(16, 144),
		Size = UDim2.new(1, -32, 0, 30),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextScaled = true,
		TextColor3 = WHITE,
		Parent = panel,
	})
	local timerBack = new("Frame", {
		Position = UDim2.fromOffset(16, 182),
		Size = UDim2.new(1, -32, 0, 10),
		BackgroundColor3 = Color3.fromRGB(20, 15, 40),
		Parent = panel,
	})
	corner(timerBack, 5)
	local timerFill = new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.fromRGB(255, 200, 60),
		Parent = timerBack,
	})
	corner(timerFill, 5)
	local buttonRow = new("Frame", {
		Position = UDim2.fromOffset(16, 204),
		Size = UDim2.new(1, -32, 0, 84),
		BackgroundTransparency = 1,
		Parent = panel,
	})
	new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 10),
		Parent = buttonRow,
	})

	local KEYS = {
		Enum.KeyCode.One,
		Enum.KeyCode.Two,
		Enum.KeyCode.Three,
		Enum.KeyCode.Four,
		Enum.KeyCode.Five,
		Enum.KeyCode.Six,
		Enum.KeyCode.Seven,
		Enum.KeyCode.Eight,
		Enum.KeyCode.Nine,
	}
	-- Кнопок столько, сколько поз в Config (до 9), и все они помещаются в ряд панели.
	local buttonCount = math.min(#Config.Poses, #KEYS)
	local ROW_WIDTH, GAP = 508, 10
	local buttonWidth =
		math.min(116, math.floor((ROW_WIDTH - GAP * (buttonCount - 1)) / buttonCount))
	local buttons: { TextButton } = {}
	local slotPose: { [number]: string } = {} -- [номер кнопки] = id позы; порядок перемешивается на каждой позе
	local current: PoseAnswer? = nil

	local function answer(poseId: string)
		if not current or current.answered then
			return
		end
		current.answered = true
		current.onAnswer(poseId)
		poseText.Text = "Принято: " .. Config.PoseById[poseId].name
	end

	-- В кнопке два текста: крупный значок позы и подпись. Подписи у всех кнопок
	-- одного размера (fitNameSize), чтобы «Фламинго» не выглядела мельче «Робот».
	local nameLabels: { TextLabel } = {}
	local symbolLabels: { TextLabel } = {}
	for i = 1, buttonCount do
		local button = new("TextButton", {
			Size = UDim2.fromOffset(buttonWidth, 84),
			BackgroundColor3 = Color3.fromRGB(90, 70, 150),
			Text = "",
			Parent = buttonRow,
		})
		corner(button, 12)
		symbolLabels[i] = new("TextLabel", {
			Position = UDim2.fromOffset(4, 4),
			Size = UDim2.new(1, -8, 0, 50),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextScaled = true,
			TextColor3 = WHITE,
			Parent = button,
		})
		nameLabels[i] = new("TextLabel", {
			Position = UDim2.new(0, 2, 1, -28),
			Size = UDim2.new(1, -4, 0, 24),
			BackgroundTransparency = 1,
			Font = Enum.Font.GothamBold,
			TextColor3 = WHITE,
			Parent = button,
		})
		button.Activated:Connect(function()
			if slotPose[i] then
				answer(slotPose[i])
			end
		end)
		buttons[i] = button
	end

	-- Самый крупный размер шрифта, при котором самая длинная подпись помещается в кнопку.
	local function fitNameSize(texts: { string }): number
		for size = 16, 8, -1 do
			local fits = true
			for _, text in texts do
				local width = TextService:GetTextSize(
					text,
					size,
					Enum.Font.GothamBold,
					Vector2.new(1000, 100)
				).X
				if width > buttonWidth - 8 then
					fits = false
					break
				end
			end
			if fits then
				return size
			end
		end
		return 8
	end

	local function shuffleButtons()
		local ids = {}
		for _, pose in Config.Poses do
			table.insert(ids, pose.id)
		end
		for i = #ids, 2, -1 do
			local j = math.random(i)
			ids[i], ids[j] = ids[j], ids[i]
		end
		-- Номер клавиши подсказываем, только когда игрок играет клавиатурой и мышью.
		local withKeys = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
		local names: { string } = {}
		for i in buttons do
			local pose = Config.PoseById[ids[i]]
			slotPose[i] = ids[i]
			symbolLabels[i].Text = pose.symbol
			names[i] = if withKeys then string.format("[%d] %s", i, pose.name) else pose.name
			nameLabels[i].Text = names[i]
		end
		local size = fitNameSize(names)
		for _, label in nameLabels do
			label.TextSize = size
		end
	end

	local function showPose(title: string, poseId: string, window: number, onAnswer: (string) -> ())
		local pose = Config.PoseById[poseId]
		shuffleButtons()
		panel.Visible = true
		panelTitle.Text = title
		poseSymbol.Text = pose.symbol
		poseText.Text = "Повтори позу!"
		timerFill.Size = UDim2.fromScale(1, 1)
		TweenService:Create(
			timerFill,
			TweenInfo.new(window, Enum.EasingStyle.Linear),
			{ Size = UDim2.fromScale(0, 1) }
		):Play()
		current = { onAnswer = onAnswer, answered = false }
	end

	local function showMessage(title: string, symbol: string, text: string)
		current = nil
		panel.Visible = true
		panelTitle.Text = title
		poseSymbol.Text = symbol
		poseText.Text = text
		timerFill.Size = UDim2.fromScale(0, 1)
	end

	refreshScale()

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		for i, key in KEYS do
			if input.KeyCode == key and slotPose[i] then
				answer(slotPose[i])
			end
		end
	end)

	local duelId: number? = nil
	local freezeShown = false

	local function hideLater(seconds: number)
		task.delay(seconds, function()
			if duelId == nil and not freezeShown then
				panel.Visible = false
			end
		end)
	end

	Remotes.DuelStart.OnClientEvent:Connect(function(id, opponentName, role)
		duelId = id
		local text = if role == "owner"
			then "Ты поймал вора! Повтори позы быстрее"
			else "Тебя поймали! Повтори позы быстрее хозяина"
		showMessage("ДУЭЛЬ с " .. opponentName, "⚔️", text)
	end)

	Remotes.DuelPose.OnClientEvent:Connect(function(id, index, total, poseId, window)
		if id ~= duelId then
			return
		end
		showPose(
			string.format("ДУЭЛЬ · поза %d из %d", index, total),
			poseId,
			window,
			function(choice)
				Remotes.DuelInput:FireServer(id, index, choice)
			end
		)
	end)

	Remotes.DuelEnd.OnClientEvent:Connect(function(id, won, myScore, theirScore)
		if id ~= duelId then
			return
		end
		duelId = nil
		showMessage(
			if won then "ПОБЕДА!" else "ПОРАЖЕНИЕ",
			if won then "🏆" else "💨",
			string.format("Счёт %d : %d", myScore, theirScore)
		)
		hideLater(1.6)
	end)

	Remotes.FreezeState.OnClientEvent:Connect(function(stateName, info)
		if duelId ~= nil then
			return
		end
		if stateName == "start" then
			freezeShown = true
			showMessage(
				"ЗАМРИ-ПОВТОРИ!",
				"🧸",
				string.format(
					"Турнир на %d раундов: повтори позу маскота",
					info
				)
			)
		elseif stateName == "out" then
			showMessage(
				"ЗАМРИ-ПОВТОРИ",
				"😅",
				"Ты выбыл. Досмотри до конца!"
			)
		elseif stateName == "end" then
			freezeShown = false
			local text = if info ~= ""
				then "Короли позы: " .. info
				else "Без победителя"
			showMessage("ТУРНИР ОКОНЧЕН", "👑", text)
			hideLater(3)
		end
	end)

	Remotes.FreezeRound.OnClientEvent:Connect(function(id, number, poseId, window)
		if duelId ~= nil then
			return
		end
		freezeShown = true
		showPose(
			string.format("ЗАМРИ-ПОВТОРИ · раунд %d", number),
			poseId,
			window,
			function(choice)
				Remotes.FreezeInput:FireServer(id, choice)
			end
		)
	end)

	-- Свои плюши украсть нельзя: прячем подсказку «Украсть» на своей базе.

	local world = workspace:WaitForChild("PlushWorld")
	local function hideOwnPrompt(inst: Instance)
		if inst:IsA("ProximityPrompt") and inst:GetAttribute("OwnerUserId") == player.UserId then
			inst.Enabled = false
		end
	end
	world.DescendantAdded:Connect(hideOwnPrompt)
	for _, inst in world:GetDescendants() do
		hideOwnPrompt(inst)
	end
end

return PlushHud
