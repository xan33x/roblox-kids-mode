--!strict
-- Тренировка «Вытащи со дна» на экране игрока (раздел 3.6).
--   * на мостках своего аквариума — кнопка TRAIN; после неё тренировка идёт сама;
--   * во время тренировки: большая кнопка PULL (тап — лишний рывок), STOP, панель
--     с грейдом и полосой до следующего, кнопка ×2 в случайном месте экрана;
--   * из места любого игрока вылетают предметы (это видят все рядом).
-- Решает всё сервер; отсюда уходят только «вкл / выкл», тап и нажатие ×2.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local ItemModels = require(script.Parent.Parent.ItemModels)
local TrainingStages = require(ReplicatedStorage.Shared.TrainingStages)
local Ui = require(script.Parent.Parent.Ui)

local TrainingUi = {}

local T = Config.Training
local ITEM_DISTANCE = 150 -- дальше камеры предметы не рисуем

local function num(value: any): number
	return if typeof(value) == "number" then value else 0
end

local function aquariumModel(index: any): Model?
	local harbor = workspace:FindFirstChild("Harbor")
	local tanks = if harbor then harbor:FindFirstChild("Aquariums") else nil
	local model = if tanks and typeof(index) == "number"
		then tanks:FindFirstChild("Aquarium" .. index)
		else nil
	return if model and model:IsA("Model") then model else nil
end

-- Предмет вылетает из места дугой к мосткам, крутится и исчезает.
-- Модель предмета — ItemModels (набросок из деталей). TODO: звук «чпок».
local ITEM_SCALE = { 1, 1.4, 1.8 }
local function flyItem(owner: Player, item: string, stage: number, bonus: number)
	local model = aquariumModel(owner:GetAttribute("Aquarium"))
	local spot = if model then model:FindFirstChild("TrainStage") else nil
	local anchor = if spot then spot:FindFirstChild("Anchor") else nil
	local dock = if model then model:FindFirstChild("TrainingSpot") else nil
	local camera = workspace.CurrentCamera
	if not (anchor and anchor:IsA("BasePart") and dock and dock:IsA("BasePart") and camera) then
		return
	end
	if (anchor.Position - camera.CFrame.Position).Magnitude > ITEM_DISTANCE then
		return
	end
	local p = ItemModels.build(item)
	p:ScaleTo(ITEM_SCALE[math.clamp(stage, 1, #ITEM_SCALE)])
	local start = anchor.Position + Vector3.new(0, 2, 0)
	local finish = dock.Position + Vector3.new(0, 2, 0)
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(160, 26)
	tag.StudsOffset = Vector3.new(0, 2, 0)
	tag.AlwaysOnTop = true
	tag.Parent = p.PrimaryPart
	Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = if bonus > 0 then item .. " +$" .. Format.big(bonus) else item,
		TextColor3 = if bonus > 0 then Ui.ACCENT else Ui.WHITE,
		TextStrokeTransparency = 0,
		Parent = tag,
	})
	p:PivotTo(CFrame.new(start))
	p.Parent = workspace

	local t0 = os.clock()
	local duration = if bonus > 0 then 1.1 else 0.6
	local height = if bonus > 0 then 11 else 7
	local spin = Vector3.new(math.random() * 8 - 4, math.random() * 8 - 4, 4)
	local conn: RBXScriptConnection
	conn = RunService.RenderStepped:Connect(function()
		local a = math.min((os.clock() - t0) / duration, 1)
		local pos = start:Lerp(finish, a) + Vector3.new(0, math.sin(a * math.pi) * height, 0)
		p:PivotTo(CFrame.new(pos) * CFrame.Angles(spin.X * a, spin.Y * a, spin.Z * a))
		if a >= 1 then
			conn:Disconnect()
			p:Destroy()
		end
	end)
end

function TrainingUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local TrainToggle = remotes:WaitForChild("TrainToggle") :: RemoteEvent
	local TrainPull = remotes:WaitForChild("TrainPull") :: RemoteEvent
	local TrainBoost = remotes:WaitForChild("TrainBoost") :: RemoteEvent
	local TrainItem = remotes:WaitForChild("TrainItem") :: RemoteEvent
	local gui = Ui.screen("Training", 2)

	local trainButton = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -150),
		Size = UDim2.fromOffset(150, 150),
		BackgroundColor3 = Color3.fromRGB(120, 200, 80),
		Text = "⚓\nTRAIN",
		Visible = false,
		Parent = gui,
	})
	Ui.round(trainButton, UDim.new(0.5, 0))
	Ui.border(trainButton, Ui.WHITE, 3)
	Ui.scaled(trainButton)

	local pullButton = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -150),
		Size = UDim2.fromOffset(150, 150),
		BackgroundColor3 = Color3.fromRGB(255, 150, 50),
		Text = "💪\nPULL!",
		Visible = false,
		Parent = gui,
	})
	Ui.round(pullButton, UDim.new(0.5, 0))
	Ui.border(pullButton, Ui.WHITE, 3)
	Ui.scaled(pullButton)

	local stopButton = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -184, 1, -150),
		Size = UDim2.fromOffset(80, 80),
		BackgroundColor3 = Color3.fromRGB(200, 70, 70),
		Text = "STOP",
		Visible = false,
		Parent = gui,
	})
	Ui.border(stopButton, Ui.WHITE, 3)
	Ui.new("UIPadding", {
		PaddingLeft = UDim.new(0, 10),
		PaddingRight = UDim.new(0, 10),
		Parent = stopButton,
	})
	Ui.scaled(stopButton)

	-- Панель: грейд, уровень и полоса до следующего грейда или этапа.
	local panel = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(360, 84),
		BackgroundColor3 = Ui.PANEL,
		BackgroundTransparency = 0.15,
		Visible = false,
		Parent = gui,
	})
	Ui.corner(panel, 14)
	Ui.scaled(panel)
	local title = Ui.label({
		Position = UDim2.fromOffset(12, 6),
		Size = UDim2.new(1, -24, 0, 30),
		Parent = panel,
	})
	local barBack = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 42),
		Size = UDim2.new(1, -24, 0, 16),
		BackgroundColor3 = Color3.fromRGB(10, 20, 35),
		Parent = panel,
	})
	Ui.corner(barBack, 8)
	local bar = Ui.new(
		"Frame",
		{ Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.GOOD, Parent = barBack }
	)
	Ui.corner(bar, 8)
	local nextText = Ui.label({
		Position = UDim2.fromOffset(12, 60),
		Size = UDim2.new(1, -24, 0, 18),
		TextColor3 = Color3.fromRGB(200, 220, 240),
		Parent = panel,
	})

	-- Кнопка ×2 и значок действующего ×2.
	local boostButton = Ui.button({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(110, 110),
		BackgroundColor3 = Color3.fromRGB(255, 70, 160),
		Text = "×2",
		Visible = false,
		Parent = gui,
	})
	Ui.round(boostButton, UDim.new(0.5, 0))
	Ui.border(boostButton, Ui.WHITE, 4)
	local boostScale = Ui.scaled(boostButton)
	local boostBadge = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -116),
		Size = UDim2.fromOffset(200, 34),
		TextColor3 = Color3.fromRGB(255, 120, 200),
		TextStrokeTransparency = 0,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(boostBadge)

	-- «+сила» над кнопкой при каждом предмете.
	local lastStrength = num(player:GetAttribute("Strength"))
	player:GetAttributeChangedSignal("Strength"):Connect(function()
		local strength = num(player:GetAttribute("Strength"))
		local gain = strength - lastStrength
		lastStrength = strength
		if gain <= 0 or not pullButton.Visible then
			return
		end
		local text = Ui.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, math.random(-30, 30), 0, 0),
			Size = UDim2.fromOffset(140, 36),
			TextColor3 = Ui.ACCENT,
			TextStrokeTransparency = 0,
			Text = "+" .. Format.big(gain) .. " 💪",
			Parent = pullButton,
		})
		TweenService:Create(text, TweenInfo.new(0.7), {
			Position = UDim2.new(0.5, 0, 0, -60),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		task.delay(0.75, function()
			text:Destroy()
		end)
	end)

	trainButton.Activated:Connect(function()
		TrainToggle:FireServer(true)
	end)
	stopButton.Activated:Connect(function()
		TrainToggle:FireServer(false)
	end)
	pullButton.Activated:Connect(function()
		TrainPull:FireServer()
		local s = pullButton:FindFirstChildOfClass("UIScale")
		if s then
			local base = s.Scale
			s.Scale = base * 0.9
			task.delay(0.06, function()
				s.Scale = base
			end)
		end
	end)
	boostButton.Activated:Connect(function()
		TrainBoost:FireServer()
		boostButton.Visible = false
	end)
	player:GetAttributeChangedSignal("TrainOffer"):Connect(function()
		if num(player:GetAttribute("TrainOffer")) > workspace:GetServerTimeNow() then
			-- Случайное место, но не под пальцем на PULL и не поверх HUD слева.
			boostButton.Position =
				UDim2.fromScale(0.3 + math.random() * 0.4, 0.3 + math.random() * 0.35)
		end
	end)
	TrainItem.OnClientEvent:Connect(
		function(owner: Player, item: string, stage: number, _tap: any, bonus: any)
			if typeof(owner) == "Instance" and owner:IsA("Player") and typeof(item) == "string" then
				flyItem(
					owner,
					item,
					if typeof(stage) == "number" then stage else 1,
					if typeof(bonus) == "number" then bonus else 0
				)
			end
		end
	)

	RunService.Heartbeat:Connect(function()
		local model = aquariumModel(player:GetAttribute("Aquarium"))
		local dock = if model then model:FindFirstChild("TrainingSpot") else nil
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local near = dock ~= nil
			and dock:IsA("BasePart")
			and root ~= nil
			and root:IsA("BasePart")
			and (root.Position - dock.Position).Magnitude <= T.Range
		local training = player:GetAttribute("Training") == true
		trainButton.Visible = near and not training
		pullButton.Visible = training
		stopButton.Visible = training
		panel.Visible = near or training

		local level = num(player:GetAttribute("TrainLevel"))
		local tier = TrainingStages.tier(level)
		title.Text = tier.name
			.. " · Lv "
			.. Format.big(level)
			.. " · +"
			.. Format.big(tier.gain)
			.. " 💪"
		title.TextColor3 = tier.color
		-- Шкала — рывки до следующего предмета (сервер шлёт долю в TrainProgress).
		local progress = math.clamp(num(player:GetAttribute("TrainProgress")), 0, 1)
		bar.Size = bar.Size:Lerp(UDim2.fromScale(progress, 1), 0.3)
		if tier.nextLevel then
			nextText.Text = (if tier.nextIsStage then "NEW PLACE: " else "Next: ")
				.. (tier.nextName or "")
				.. " at Lv "
				.. Format.big(tier.nextLevel)
		else
			nextText.Text = "Max level!"
		end

		local t = workspace:GetServerTimeNow()
		local offer = num(player:GetAttribute("TrainOffer"))
		boostButton.Visible = training and offer > t
		if boostButton.Visible then
			boostScale.Scale = (boostScale.Scale > 0 and 1 or 1) * (1 + 0.08 * math.sin(t * 10))
		end
		local boost = num(player:GetAttribute("TrainBoost")) - t
		boostBadge.Visible = training and boost > 0
		if boostBadge.Visible then
			boostBadge.Text = "×2 SPEED " .. math.ceil(boost) .. "s"
		end
	end)
end

return TrainingUi
