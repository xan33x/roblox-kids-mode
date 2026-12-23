--!strict
-- Тренировка «Вытащи со дна» на экране хозяина места (раздел 3.6).
--   * табло прямо над ведром: что это за место, сколько силы даёт предмет, шкала до предмета
--     и кнопка улучшения за деньги; чужие места показывают только имя (Systems/Training);
--   * круглая кнопка ×2: кольцо вокруг неё — сколько осталось нажать, а потом сколько действует;
--   * STOP и уход с места.
-- Тянет игрок сам, нажимать для этого ничего не нужно. Удочку рисует Controllers/TrainRod.
-- Решает всё сервер; отсюда уходят только «стоп», «улучшить» и нажатие ×2.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local TrainingStages = require(ReplicatedStorage.Shared.TrainingStages)
local Ui = require(script.Parent.Parent.Ui)

local TrainingUi = {}

local T = Config.Training
local BOARD = Vector2.new(300, 152)
local SHOW = 34 -- ближе этого к ведру табло видно
local TICKS = 32 -- чёрточек в кольце вокруг ×2

local function num(value: any): number
	return if typeof(value) == "number" then value else 0
end

local function stageOf(index: any): (Model?, BasePart?)
	local harbor = workspace:FindFirstChild("Harbor")
	local tanks = if harbor then harbor:FindFirstChild("Aquariums") else nil
	local tank = if tanks and typeof(index) == "number"
		then tanks:FindFirstChild("Aquarium" .. index)
		else nil
	local stage = if tank then tank:FindFirstChild("TrainStage") else nil
	local anchor = if stage then stage:FindFirstChild("Anchor") else nil
	return if stage and stage:IsA("Model") then stage else nil,
		if anchor and anchor:IsA("BasePart") then anchor else nil
end

-- Кольцо-таймер из чёрточек: set(доля) гасит их по часовой стрелке.
local function ring(parent: Instance, radius: number): (share: number, color: Color3) -> ()
	local ticks: { Frame } = {}
	for i = 1, TICKS do
		local a = (i - 0.5) / TICKS * math.pi * 2
		local tick = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0.5, math.sin(a) * radius, 0.5, -math.cos(a) * radius),
			Size = UDim2.fromOffset(10, 15),
			Rotation = math.deg(a),
			BackgroundColor3 = Ui.WHITE,
			ZIndex = 3,
			Parent = parent,
		})
		Ui.corner(tick, 4)
		Ui.border(tick, Ui.INK, 2)
		ticks[i] = tick
	end
	local shown, tint = -1, Ui.WHITE
	return function(share: number, color: Color3)
		local count = math.ceil(math.clamp(share, 0, 1) * TICKS)
		if count == shown and color == tint then
			return
		end
		shown, tint = count, color
		for i, tick in ticks do
			-- Пропадают с начала круга: остаток всегда заканчивается наверху.
			local on = i > TICKS - count
			tick.BackgroundColor3 = if on
				then color:Lerp(Ui.WHITE, 0.35 * (i % 2))
				else Color3.fromRGB(38, 44, 58)
			tick.BackgroundTransparency = if on then 0 else 0.35
		end
	end
end

-- Встал в круг — камера один раз плавно заходит за спину: видно удочку, ведро и табло. Дальше
-- игрок крутит её как хочет.
local function lookAhead(player: Player)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local _, anchor = stageOf(player:GetAttribute("Aquarium"))
	local camera = workspace.CurrentCamera
	if not (root and root:IsA("BasePart") and anchor) then
		return
	end
	local flat = (anchor.Position - root.Position) * Vector3.new(1, 0, 1)
	if flat.Magnitude < 0.1 then
		return
	end
	local head = root.Position + Vector3.new(0, 1.5, 0)
	local away = math.clamp((camera.CFrame.Position - head).Magnitude, 12, 18)
	local side = flat.Unit:Cross(Vector3.yAxis)
	local back = (-flat.Unit * 0.93 + side * 0.34 + Vector3.new(0, 0.46, 0)).Unit
	local from, t0 = camera.CFrame, os.clock()
	local goal = CFrame.lookAt(head + back * away, head)
	local link: RBXScriptConnection
	link = RunService.RenderStepped:Connect(function()
		local u = math.min(1, (os.clock() - t0) / 0.5)
		if camera.CameraType == Enum.CameraType.Custom then
			camera.CFrame = from:Lerp(goal, 1 - (1 - u) ^ 3)
		end
		if u >= 1 then
			link:Disconnect()
		end
	end)
end

function TrainingUi.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local TrainStop = remotes:WaitForChild("TrainStop") :: RemoteEvent
	local TrainUpgrade = remotes:WaitForChild("TrainUpgrade") :: RemoteEvent
	local TrainBoost = remotes:WaitForChild("TrainBoost") :: RemoteEvent
	local gui = Ui.screen("Training", 2)

	local stopButton = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -92),
		Size = UDim2.fromOffset(130, 46),
		Theme = "red",
		Text = "STOP",
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(stopButton)
	stopButton.Activated:Connect(function()
		TrainStop:FireServer()
	end)

	-- Табло над ведром. Висит в мире, но размер на экране постоянный: читается и с телефона.
	local board: BillboardGui = Ui.new("BillboardGui", {
		Name = "TrainBoard",
		SizeOffset = Vector2.new(0, 0.5), -- низ табло у точки над ведром
		AlwaysOnTop = true,
		Active = true,
		ClipsDescendants = false,
		ResetOnSpawn = false,
		Enabled = false,
		MaxDistance = 120,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local panel = Ui.inset({
		Size = UDim2.fromOffset(BOARD.X, BOARD.Y - 14),
		Parent = board,
	})
	Ui.scaled(panel)
	Ui.placed(function()
		board.Size = UDim2.fromOffset(BOARD.X * Ui.scale(), BOARD.Y * Ui.scale())
	end)
	-- Хвостик вниз, к ведру.
	local tail = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 1, 1),
		Size = UDim2.fromOffset(18, 18),
		Rotation = 45,
		BackgroundColor3 = Color3.fromRGB(20, 30, 36),
		BackgroundTransparency = 0.12,
		BorderSizePixel = 0,
		ZIndex = 0,
		Parent = panel,
	})
	Ui.corner(tail, 3)
	local title = Ui.label({
		Position = UDim2.fromOffset(13, 8),
		Size = UDim2.fromOffset(172, 25),
		TextXAlignment = Enum.TextXAlignment.Left,
		Outline = 3,
		ZIndex = 3,
		Parent = panel,
	})
	Ui.extrude(title, Ui.INK, 3)
	local _, power = Ui.pill("power", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 7),
		Size = UDim2.fromOffset(94, 27),
		ZIndex = 3,
		Parent = panel,
	})
	power.TextColor3 = Ui.ACCENT
	local bar = Ui.bar({
		Position = UDim2.fromOffset(11, 40),
		Size = UDim2.fromOffset(BOARD.X - 22, 20),
		ZIndex = 2,
		Parent = panel,
	}, Color3.fromRGB(255, 176, 30))
	local upgradeButton = Ui.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -10),
		Size = UDim2.fromOffset(BOARD.X - 22, 60),
		Theme = "cash",
		Glossy = true,
		Icon = "upgrade",
		Text = "",
		TextHeight = 0.8,
		ZIndex = 3,
		Parent = panel,
	})
	upgradeButton.Activated:Connect(function()
		TrainUpgrade:FireServer()
	end)

	-- ×2: круглая кнопка с кольцом-таймером.
	local boost = Ui.new("Frame", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -26, 0.46, 0),
		Size = UDim2.fromOffset(168, 168),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	local boostScale = Ui.scaled(boost)
	local rays = Ui.sun(boost, Color3.fromRGB(226, 140, 255), 0.45, {
		Size = UDim2.fromScale(1.7, 1.7),
		ZIndex = 0,
	})
	local setRing = ring(boost, 72)
	local boostButton: TextButton = Ui.new("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(122, 122),
		BackgroundColor3 = Ui.WHITE,
		AutoButtonColor = false,
		Text = "",
		ZIndex = 2,
		Parent = boost,
	})
	Ui.round(boostButton, UDim.new(0.5, 0))
	Ui.border(boostButton, Color3.fromRGB(38, 4, 66), 5)
	local paint = Ui.new("UIGradient", { Rotation = 90, Parent = boostButton })
	local rim = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -12, 1, -12),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = boostButton,
	})
	Ui.round(rim, UDim.new(0.5, 0))
	Ui.new("UIStroke", { Color = Ui.WHITE, Thickness = 2.4, Transparency = 0.35, Parent = rim })
	-- Блик сверху, как на стеклянной кнопке.
	local shine = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.07),
		Size = UDim2.fromScale(0.7, 0.34),
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 3,
		Parent = boostButton,
	})
	Ui.round(shine, UDim.new(0.5, 0))
	Ui.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0.45, 1),
		Parent = shine,
	})
	Ui.icon("bolt", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(92, 92),
		Rotation = 8,
		ZIndex = 4,
		Parent = boostButton,
	})
	local times = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.7),
		Size = UDim2.fromOffset(110, 52),
		FontFace = Ui.GOTHAM,
		Text = "×2",
		Edge = Color3.fromRGB(38, 4, 66),
		Outline = 5,
		ZIndex = 5,
		Parent = boostButton,
	})
	Ui.extrude(times, Color3.fromRGB(38, 4, 66), 4)
	Ui.springy(boostButton)
	boostButton.Activated:Connect(function()
		if num(player:GetAttribute("TrainOffer")) > workspace:GetServerTimeNow() then
			TrainBoost:FireServer()
		end
	end)
	local OFFER = Ui.theme(Color3.fromRGB(176, 70, 255)).face
	local ACTIVE = Ui.theme(Color3.fromRGB(70, 214, 60)).face

	-- Сервер закрепил игрока в круге. Сдвинул джойстик заново или прыгнул — уходит. Тот, с которым
	-- он вбежал в круг, не считается, пока его не отпустят; держит две секунды — тоже уходит.
	local since, released = 0, false
	player:GetAttributeChangedSignal("Training"):Connect(function()
		since, released = os.clock(), false
		if player:GetAttribute("Training") == true then
			lookAhead(player)
		end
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

	local pop = Ui.new("UIScale", { Parent = power.Parent })
	player:GetAttributeChangedSignal("Strength"):Connect(function()
		if board.Enabled then
			pop.Scale = 1.3
			TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
		end
	end)

	local offering = false -- какой вид у ×2 сейчас
	local function paintBoost(offer: boolean)
		offering = offer
		paint.Color = if offer then OFFER else ACTIVE
		rays.Visible = offer
	end
	paintBoost(true)

	RunService.Heartbeat:Connect(function()
		watchLeave()
		local stage, anchor = stageOf(player:GetAttribute("Aquarium"))
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local training = player:GetAttribute("Training") == true
		-- С рыбой в руках тренировки нет; в катсцене заброса табло тоже не нужно.
		local near = anchor ~= nil
			and root ~= nil
			and root:IsA("BasePart")
			and (root.Position - anchor.Position).Magnitude < SHOW
			and not player:GetAttribute("Casting")
			and player:GetAttribute("Carrying") == nil
			and not Ui.hasWindow()
		stopButton.Visible = training and not Ui.hasWindow()
		if board.Enabled ~= near then
			board.Enabled = near
		end
		if stage and anchor then
			-- Своё место подписывает табло, общая подпись над ним лишняя.
			local label = anchor:FindFirstChildOfClass("BillboardGui")
			if label and label.Enabled then
				label.Enabled = false
			end
		end
		if near and stage and anchor then
			if board.Adornee ~= anchor then
				board.Adornee = anchor
			end
			local bucket = stage:FindFirstChild("Bucket")
			local height = if bucket then num(bucket:GetAttribute("Height")) else 0
			board.StudsOffsetWorldSpace = Vector3.new(0, math.max(height, 1.6) + 1.2, 0)
			local tier = TrainingStages.tier(num(player:GetAttribute("TrainTier")))
			title.Text = string.upper(tier.name)
			title.TextColor3 = tier.color:Lerp(Ui.WHITE, 0.45)
			power.Text = "+" .. Format.big(tier.gain)
			-- Шкала — рывки до следующего предмета (сервер шлёт долю в TrainProgress).
			local progress = math.clamp(num(player:GetAttribute("TrainProgress")), 0, 1)
			bar.set(bar.fill.Size.X.Scale + (progress - bar.fill.Size.X.Scale) * 0.3)
			local text, look = "MAX!", "gray"
			if tier.index < TrainingStages.count then
				local after = TrainingStages.tier(tier.index + 1)
				text = "UPGRADE $"
					.. Format.big(after.price)
					.. "\n"
					.. after.name
					.. " +"
					.. Format.big(after.gain)
				look = if num(player:GetAttribute("Money")) >= after.price then "cash" else "gray"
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
		local offer = num(player:GetAttribute("TrainOffer")) - t
		local active = num(player:GetAttribute("TrainBoost")) - t
		boost.Visible = training and (offer > 0 or active > 0)
		if boost.Visible then
			if offering ~= (active <= 0) then
				paintBoost(active <= 0)
			end
			if active > 0 then
				setRing(active / T.BoostTime, Color3.fromRGB(120, 255, 70))
				times.Text = math.ceil(active) .. "s"
				boostScale.Scale = Ui.scale() * 0.86
			else
				setRing(offer / T.BoostShow, Ui.ACCENT)
				times.Text = "×2"
				boostScale.Scale = Ui.scale() * (1 + 0.07 * math.sin(t * 8))
			end
		end
	end)
end

return TrainingUi
