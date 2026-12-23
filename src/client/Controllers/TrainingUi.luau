--!strict
-- Тренировка «Вытащи со дна» на экране игрока (раздел 3.6).
--   * зашёл в белый круг у ведра — тренировка идёт сама (решает сервер);
--   * панель: ведро, шкала до следующего предмета и кнопка улучшения за деньги;
--   * большая кнопка PULL (тап — лишний рывок), STOP, кнопка ×2 в случайном месте экрана;
--   * из ведра любого игрока вылетают предметы (это видят все рядом).
-- Решает всё сервер; отсюда уходят только «стоп», «улучшить», тап и нажатие ×2.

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

-- Предмет вылетает из ведра дугой к игроку, крутится и исчезает.
-- Модель предмета — ItemModels (набросок из деталей). TODO: звук «чпок».
local ITEM_SCALE = { 1, 1.4, 1.8 }
local function flyItem(owner: Player, item: string, stage: number, bonus: number)
	local model = aquariumModel(owner:GetAttribute("Aquarium"))
	local spot = if model then model:FindFirstChild("TrainStage") else nil
	local anchor = if spot then spot:FindFirstChild("Anchor") else nil
	local character = owner.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local camera = workspace.CurrentCamera
	if not (anchor and anchor:IsA("BasePart") and root and root:IsA("BasePart") and camera) then
		return
	end
	if (anchor.Position - camera.CFrame.Position).Magnitude > ITEM_DISTANCE then
		return
	end
	local p = ItemModels.build(item)
	p:ScaleTo(ITEM_SCALE[math.clamp(stage, 1, #ITEM_SCALE)])
	local start = anchor.Position + Vector3.new(0, 2, 0)
	local finish = root.Position + Vector3.new(0, 1, 0)
	local tag = Instance.new("BillboardGui")
	tag.Size = UDim2.fromOffset(160, 26)
	tag.StudsOffset = Vector3.new(0, 2, 0)
	tag.AlwaysOnTop = true
	tag.Parent = p.PrimaryPart
	Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = if bonus > 0 then item .. " +$" .. Format.big(bonus) else item,
		TextColor3 = if bonus > 0 then Ui.ACCENT else Ui.WHITE,
		Outline = 3,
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
	local TrainStop = remotes:WaitForChild("TrainStop") :: RemoteEvent
	local TrainUpgrade = remotes:WaitForChild("TrainUpgrade") :: RemoteEvent
	local TrainPull = remotes:WaitForChild("TrainPull") :: RemoteEvent
	local TrainBoost = remotes:WaitForChild("TrainBoost") :: RemoteEvent
	local TrainItem = remotes:WaitForChild("TrainItem") :: RemoteEvent
	local gui = Ui.screen("Training", 2)

	local pullButton = Ui.tile("bolt", "PULL!", "yellow", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -150),
		Size = UDim2.fromOffset(146, 146),
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(pullButton)
	local stopButton = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -92),
		Size = UDim2.fromOffset(146, 48),
		Theme = "red",
		Text = "STOP",
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(stopButton)

	-- Панель: ведро, шкала до предмета и улучшение за деньги.
	local panel = Ui.inset({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(560, 112),
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(panel)
	local title = Ui.label({
		Position = UDim2.fromOffset(18, 9),
		Size = UDim2.fromOffset(340, 30),
		TextXAlignment = Enum.TextXAlignment.Left,
		Outline = 3,
		ZIndex = 2,
		Parent = panel,
	})
	local bar = Ui.bar({
		Position = UDim2.fromOffset(18, 46),
		Size = UDim2.fromOffset(340, 26),
		ZIndex = 2,
		Parent = panel,
	}, Color3.fromRGB(255, 176, 30))
	local nextText = Ui.label({
		Position = UDim2.fromOffset(18, 80),
		Size = UDim2.fromOffset(340, 22),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Ui.SOFT,
		Outline = 2,
		ZIndex = 2,
		Parent = panel,
	})
	local upgradeButton = Ui.button({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(170, 84),
		Theme = "cash",
		Glossy = true,
		Text = "",
		TextHeight = 0.74,
		ZIndex = 3,
		Parent = panel,
	})
	upgradeButton.Activated:Connect(function()
		TrainUpgrade:FireServer()
	end)

	-- Кнопка ×2 и значок действующего ×2.
	local boostButton = Ui.button({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(120, 104),
		Theme = "purple",
		Text = "×2",
		Visible = false,
		Parent = gui,
	})
	local boostScale = Ui.scaled(boostButton)
	local boostBadge = Ui.label({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -138),
		Size = UDim2.fromOffset(220, 34),
		TextColor3 = Color3.fromRGB(230, 170, 255),
		Outline = 4,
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
			Outline = 3,
			Text = "+" .. Format.big(gain) .. " POWER",
			Parent = pullButton,
		})
		TweenService:Create(text, TweenInfo.new(0.7), {
			Position = UDim2.new(0.5, 0, 0, -60),
			TextTransparency = 1,
		}):Play()
		local outline = text:FindFirstChild("Outline")
		if outline then
			TweenService:Create(outline, TweenInfo.new(0.7), { Transparency = 1 }):Play()
		end
		task.delay(0.75, function()
			text:Destroy()
		end)
	end)

	stopButton.Activated:Connect(function()
		TrainStop:FireServer()
	end)
	pullButton.Activated:Connect(function()
		TrainPull:FireServer()
	end)
	boostButton.Activated:Connect(function()
		TrainBoost:FireServer()
		boostButton.Visible = false
	end)
	player:GetAttributeChangedSignal("TrainOffer"):Connect(function()
		if num(player:GetAttribute("TrainOffer")) > workspace:GetServerTimeNow() then
			-- Случайное место, но не под пальцем на PULL и не поверх HUD слева.
			-- И не поверх STOP: на узком экране случайное место доставало до неё.
			local wide = math.max(1, gui.AbsoluteSize.X)
			local edge = stopButton.AbsolutePosition.X - gui.AbsolutePosition.X
			local most = (edge - boostButton.AbsoluteSize.X * 0.6 - 10) / wide
			boostButton.Position = UDim2.fromScale(
				math.min(0.3 + math.random() * 0.4, math.max(0.2, most)),
				0.3 + math.random() * 0.35
			)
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

	-- Сервер закрепил игрока у ведра. Сдвинул джойстик заново или прыгнул — уходит. Тот, с которым
	-- он вбежал в круг, не считается, пока его не отпустят; держит две секунды — тоже уходит.
	local since, released = 0, false
	player:GetAttributeChangedSignal("Training"):Connect(function()
		since, released = os.clock(), false
	end)
	local function watchLeave()
		if player:GetAttribute("Training") ~= true then
			return
		end
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if not humanoid then
			return
		end
		local moving = humanoid.MoveDirection.Magnitude > 0.1
		if not moving and not humanoid.Jump then
			released = true
		elseif released or os.clock() - since > 2 then
			since, released = os.clock(), false -- сервер ответит не сразу, второй раз не шлём
			TrainStop:FireServer()
		end
	end

	RunService.Heartbeat:Connect(function()
		watchLeave()
		local model = aquariumModel(player:GetAttribute("Aquarium"))
		local dock = if model then model:FindFirstChild("TrainingSpot") else nil
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local near = dock ~= nil
			and dock:IsA("BasePart")
			and root ~= nil
			and root:IsA("BasePart")
			and ((root.Position - dock.Position) * Vector3.new(1, 0, 1)).Magnitude <= T.Ring
			and math.abs(root.Position.Y - dock.Position.Y) < 9
		local training = player:GetAttribute("Training") == true
		pullButton.Visible = training
		stopButton.Visible = training
		-- С рыбой в руках тренировки нет, а на месте панели кнопка «в рюкзак» (FishesUi).
		panel.Visible = (near or training)
			and not player:GetAttribute("Casting")
			and player:GetAttribute("Carrying") == nil
		if panel.Visible then
			local tier = TrainingStages.tier(num(player:GetAttribute("TrainTier")))
			title.Text = tier.name .. "  +" .. Format.big(tier.gain) .. " POWER"
			title.TextColor3 = tier.color:Lerp(Ui.WHITE, 0.55)
			-- Шкала — рывки до следующего предмета (сервер шлёт долю в TrainProgress).
			local progress = math.clamp(num(player:GetAttribute("TrainProgress")), 0, 1)
			bar.set(bar.fill.Size.X.Scale + (progress - bar.fill.Size.X.Scale) * 0.3)
			local text, look = "MAX!", "gray"
			if tier.index < TrainingStages.count then
				local after = TrainingStages.tier(tier.index + 1)
				nextText.Text = "Next: " .. after.name .. "  +" .. Format.big(after.gain)
				text = "UPGRADE\n$" .. Format.big(after.price)
				look = if num(player:GetAttribute("Money")) >= after.price then "cash" else "gray"
			else
				nextText.Text = "The best place in the sea!"
			end
			if upgradeButton.Text ~= text then
				upgradeButton.Text = text
			end
			if upgradeButton:GetAttribute("Look") ~= look then
				upgradeButton:SetAttribute("Look", look)
				Ui.paint(upgradeButton, look)
			end
		end

		local t = workspace:GetServerTimeNow()
		local offer = num(player:GetAttribute("TrainOffer"))
		boostButton.Visible = training and offer > t
		if boostButton.Visible then
			boostScale.Scale = Ui.scale() * (1 + 0.08 * math.sin(t * 10))
		end
		local boost = num(player:GetAttribute("TrainBoost")) - t
		boostBadge.Visible = training and boost > 0
		if boostBadge.Visible then
			boostBadge.Text = "×2 SPEED " .. math.ceil(boost) .. "s"
		end
	end)
end

return TrainingUi
