--!strict
-- Тренировка «Вытащи со дна» на экране хозяина места (раздел 3.6).
--   * табло прямо над ведром: что это за место, сколько опыта даёт рывок, шкала до предмета и цена
--     следующего места; чужие места показывают только имя (Systems/Training);
--   * хватает денег — следующее место само стоит рядом, кнопка покупки переезжает к нему;
--   * кружок выпрыгивает из ведра: ×2, поймал следующий — ×3, потом ×4, пропустил — снова ×2.
--     Кольцо вокруг него — сколько осталось поймать, а потом сколько действует;
--   * круги TRAIN золотые, пока у всего сервера «2X TRAIN»;
--   * STOP и уход с места.
-- Тянет игрок сам, нажимать для этого ничего не нужно. Удочку рисует Controllers/TrainRod.
-- Решает всё сервер; отсюда уходят только «стоп», «улучшить» и нажатие ×2.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local TrainingStages = require(ReplicatedStorage.Shared.TrainingStages)
local TrainNumbers = require(script.Parent.TrainNumbers)
local Ui = require(script.Parent.Parent.Ui)

local TrainingUi = {}

local T = Config.Training
local BOARD = Vector2.new(330, 110)
local SHORT = 70 -- высота табло, когда следующее место уже стоит рядом и цена на нём
local SIGN = Vector2.new(206, 138) -- табличка над ним
-- Куда выпрыгивает кружок, доли экрана. Только слева от игрока: справа ведро, табло и кнопка покупки,
-- рядом с ней легко купить, не желая того.
local SPOTS = {
	Vector2.new(0.36, 0.42),
	Vector2.new(0.3, 0.58),
	Vector2.new(0.33, 0.68),
	Vector2.new(0.27, 0.4),
}
local CALM = 1.2 -- секунд после покупки, пока новую табличку не видно
local JUMP = 0.45 -- секунд летит из ведра до места
local GOLD = Color3.fromRGB(255, 204, 40)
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
		Size = UDim2.fromOffset(192, 25),
		TextXAlignment = Enum.TextXAlignment.Left,
		Outline = 3,
		ZIndex = 3,
		Parent = panel,
	})
	Ui.extrude(title, Ui.INK, 3)
	local _, power = Ui.pill("power", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -10, 0, 7),
		Size = UDim2.fromOffset(106, 27),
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
	-- Копит на следующее место: что это и сколько стоит. Кнопка покупки — у самого места (showSign).
	local nextText = Ui.label({
		Position = UDim2.fromOffset(12, 66),
		Size = UDim2.fromOffset(BOARD.X - 24, 21),
		TextColor3 = Color3.fromRGB(196, 206, 216),
		Outline = 3,
		ZIndex = 3,
		Parent = panel,
	})

	-- Табличка над следующим местом: имя, во сколько раз больше опыта, кнопка с ценой. Лежит на
	-- экране и ходит за местом: у пруда и разлома оно у самого края, а кнопка должна быть видна вся.
	local signBox = Ui.inset({
		AnchorPoint = Vector2.new(0.5, 1),
		Size = UDim2.fromOffset(SIGN.X, SIGN.Y),
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(signBox)
	local signName = Ui.label({
		Position = UDim2.fromOffset(8, 7),
		Size = UDim2.fromOffset(SIGN.X - 16, 24),
		Outline = 3,
		ZIndex = 3,
		Parent = signBox,
	})
	Ui.extrude(signName, Ui.INK, 3)
	local signTimes = Ui.label({
		Position = UDim2.fromOffset(8, 31),
		Size = UDim2.fromOffset(SIGN.X - 16, 38),
		TextColor3 = Ui.ACCENT,
		Outline = 4,
		ZIndex = 3,
		Parent = signBox,
	})
	Ui.extrude(signTimes, Ui.INK, 3)
	local buyButton = Ui.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -8),
		Size = UDim2.fromOffset(178, 50),
		Theme = "cash",
		Glossy = true,
		Icon = "upgrade",
		Text = "",
		TextHeight = 0.62,
		ZIndex = 3,
		Parent = signBox,
	})
	-- После покупки на том же месте сразу появляется следующее: второй тап купил бы и его. Поэтому
	-- табличка на миг прячется.
	local signTier, signAt = 0, 0
	buyButton.Activated:Connect(function()
		signAt = os.clock() + CALM
		TrainUpgrade:FireServer()
	end)

	-- Кружок-ускорение: круглая кнопка с кольцом-таймером.
	local boost = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(SPOTS[1].X, SPOTS[1].Y),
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
	-- Под кружком невидимая подушка больше него, и пропадает она чуть позже. На телефоне здесь зона
	-- джойстика: промах на пару миллиметров или на миг позже сдвинул бы игрока и кончил тренировку.
	local cushion: TextButton = Ui.new("TextButton", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(210, 210),
		BackgroundTransparency = 1,
		AutoButtonColor = false,
		Text = "",
		Visible = false,
		ZIndex = 0,
		Parent = gui,
	})
	Ui.scaled(cushion)
	local cushionAt = 0
	local function catch()
		if num(player:GetAttribute("TrainOffer")) > workspace:GetServerTimeNow() then
			TrainBoost:FireServer()
		end
	end
	boostButton.Activated:Connect(catch)
	cushion.Activated:Connect(catch)
	-- Свой цвет у каждой ступени серии: фиолетовый, оранжевый, красный.
	local FACES: { any } = {}
	for i, count in T.Streak do
		FACES[i] = Ui.theme(TrainNumbers.tint(count):Lerp(Ui.INK, 0.12)).face
	end
	-- Пропустил: серая надпись там, где был кружок.
	local missed = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(260, 40),
		TextColor3 = Color3.fromRGB(196, 204, 214),
		Outline = 4,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(missed)
	local missedAt = 0

	-- Сервер закрепил игрока в круге. Сдвинул джойстик заново или прыгнул — уходит. Тот, с которым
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

	local pop = Ui.new("UIScale", { Parent = power.Parent })
	player:GetAttributeChangedSignal("Xp"):Connect(function()
		if board.Enabled then
			pop.Scale = 1.3
			TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
		end
	end)

	local painted, bright = 0, false -- какая ступень и зовёт ли нажать
	local function paintBoost(rung: number, offer: boolean)
		if painted == rung and bright == offer then
			return
		end
		painted, bright = rung, offer
		paint.Color = FACES[rung]
		rays.Visible = offer
		times.Text = "×" .. T.Streak[rung]
	end

	-- Кружок выпрыгивает из ведра на своё место; какое — каждый раз другое.
	local place, jumpAt, jumpFrom = 1, 0, SPOTS[1]
	local lastOffer, lastStreak = 0, 0
	player:GetAttributeChangedSignal("TrainOffer"):Connect(function()
		local offer = num(player:GetAttribute("TrainOffer"))
		local streak = num(player:GetAttribute("TrainStreak"))
		if offer > 0 then
			place = place % #SPOTS + 1
			jumpAt, jumpFrom = os.clock(), SPOTS[place]
			local _, anchor = stageOf(player:GetAttribute("Aquarium"))
			local camera = workspace.CurrentCamera
			local area = gui.AbsoluteSize
			if anchor and camera and area.X > 0 then
				local at = camera:WorldToScreenPoint(anchor.Position + Vector3.new(0, 2.4, 0))
				if at.Z > 0 then
					jumpFrom = Vector2.new(at.X / area.X, at.Y / area.Y)
				end
			end
		elseif
			lastOffer > 0
			and streak == 0
			and player:GetAttribute("Training") == true
			and num(player:GetAttribute("TrainBoost")) < workspace:GetServerTimeNow()
		then
			missed.Text = if lastStreak > 0 then "STREAK LOST!" else "MISSED!"
			missed.Position = UDim2.fromScale(SPOTS[place].X, SPOTS[place].Y)
			missed.Visible = true
			missedAt = os.clock()
		end
		lastOffer = offer
	end)
	player:GetAttributeChangedSignal("TrainStreak"):Connect(function()
		local streak = num(player:GetAttribute("TrainStreak"))
		if streak > 0 then
			lastStreak = streak
		else
			-- Надпись «STREAK LOST» ещё спросит, была ли серия.
			task.defer(function()
				lastStreak = 0
			end)
		end
	end)

	-- Поймал. По TrainStreak этого не услышать: на ×4 она больше не меняется.
	player:GetAttributeChangedSignal("TrainBoost"):Connect(function()
		if num(player:GetAttribute("TrainBoost")) > workspace:GetServerTimeNow() then
			Ui.sound("buy")
		end
	end)

	-- Круг TRAIN виден только у своего аквариума. Общий «2X TRAIN» красит его в золото.
	local golden, gildAt = false, 0
	local function gild(on: boolean)
		golden = on
		local harbor = workspace:FindFirstChild("Harbor")
		local tanks = if harbor then harbor:FindFirstChild("Aquariums") else nil
		if not tanks then
			return
		end
		local color = if on then GOLD else Ui.WHITE
		local mine = "Aquarium" .. tostring(player:GetAttribute("Aquarium"))
		for _, tank in tanks:GetChildren() do
			local plate = tank:FindFirstChild("TrainRing")
			local own = tank.Name == mine
			for _, inst in if plate then plate:GetDescendants() else {} do
				if inst:IsA("SurfaceGui") then
					inst.Enabled = own
				elseif not own then
					continue
				elseif inst:IsA("UIStroke") and inst.Parent and inst.Parent:IsA("Frame") then
					inst.Color = color
				elseif inst:IsA("Frame") then
					inst.BackgroundColor3 = color
				end
			end
		end
	end
	player:GetAttributeChangedSignal("Aquarium"):Connect(function()
		gildAt = 0
	end)

	-- Во сколько раз быстрее качает место after.
	local function timesOf(tier: TrainingStages.Tier, after: TrainingStages.Tier): string
		return string.format("×%.2g XP", TrainingStages.rate(after) / TrainingStages.rate(tier))
	end

	local function showSign(near: boolean, stage: Model?, root: Instance?)
		local model = if stage and stage.Parent
			then stage.Parent:FindFirstChild("TrainNext")
			else nil
		local anchor = if model then model:FindFirstChild("Anchor") else nil
		-- Купить можно, только пока игрок рядом с кругом: дальше сервер не продаст.
		local circle = if stage
			then stage:GetPivot() * Vector3.new(0, 0, -T.Ahead)
			else Vector3.zero
		local on = near
			and model ~= nil
			and anchor ~= nil
			and anchor:IsA("BasePart")
			and root ~= nil
			and root:IsA("BasePart")
			and ((root.Position - circle) * Vector3.new(1, 0, 1)).Magnitude < T.Reach - 1
		local camera = workspace.CurrentCamera
		if not (on and model and anchor and anchor:IsA("BasePart") and camera) then
			signBox.Visible = false
			return
		end
		local bucket = model:FindFirstChild("Bucket")
		local height = if bucket then num(bucket:GetAttribute("Height")) else 2.4
		local scale = T.NextScale[TrainingStages.tier(num(model:GetAttribute("Tier"))).stage]
		local at =
			camera:WorldToScreenPoint(anchor.Position + Vector3.new(0, height * scale + 0.6, 0))
		local offered = num(model:GetAttribute("Tier"))
		if offered ~= signTier then
			if signTier > 0 then
				signAt = math.max(signAt, os.clock() + CALM)
			end
			signTier = offered
		end
		signBox.Visible = at.Z > 0 and os.clock() > signAt
		if not signBox.Visible then
			return
		end
		local k, area = Ui.scale(), gui.AbsoluteSize
		local half = SIGN.X * k / 2
		local x = math.clamp(at.X, half + 8, math.max(half + 8, area.X - half - 12))
		local y = at.Y
		-- Не накрывает табло над ведром…
		local hub = board.Adornee
		if board.Enabled and hub and hub:IsA("BasePart") then
			local low = camera:WorldToScreenPoint(hub.Position + board.StudsOffsetWorldSpace)
			if low.Z > 0 and x - half < low.X + BOARD.X * k / 2 + 6 then
				y = math.max(y, low.Y + (SIGN.Y + 14) * k)
			end
		end
		-- …и кнопку STOP.
		y = math.clamp(y, SIGN.Y * k + 8, math.max(SIGN.Y * k + 8, area.Y - 100 - 46 * k))
		signBox.Position = UDim2.fromOffset(x, y)
		local after = TrainingStages.tier(num(model:GetAttribute("Tier")))
		local tier = TrainingStages.tier(num(player:GetAttribute("TrainTier")))
		signName.Text = string.upper(after.name)
		signName.TextColor3 = after.color:Lerp(Ui.WHITE, 0.45)
		signTimes.Text = timesOf(tier, after)
		local price = "$" .. Format.big(after.price)
		if buyButton.Text ~= price then
			buyButton.Text = price
		end
	end

	-- Шкала предмета тоже едет плавно: дошла до конца — начинает сначала, а не отползает назад.
	local glide = Ui.glide(0.4)
	local items, lastProgress, lastTier = 0, 0, 0
	RunService.Heartbeat:Connect(function(dt)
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
			local boosted = Fishing.rod(num(player:GetAttribute("RodEquipped"))).xp
				* (if golden then 2 else 1)
			-- Столько же, сколько вылетает над водой на каждый рывок (Systems/Training).
			power.Text = "+"
				.. Format.big(
					math.max(1, math.floor(TrainingStages.rate(tier) * T.TugShare * boosted + 0.5))
				)
				.. " XP"
			power.TextColor3 = if golden then GOLD else Ui.ACCENT
			-- Шкала — рывки до следующего предмета (сервер шлёт долю в TrainProgress).
			local progress = math.clamp(num(player:GetAttribute("TrainProgress")), 0, 1)
			local fresh = lastTier ~= tier.index
			if fresh then
				items = 0
			elseif progress < lastProgress then
				items += 1
			end
			lastProgress, lastTier = progress, tier.index
			bar.set(glide(items + progress, dt, fresh) % 1)
			-- Не хватает денег — на табло серая цена. Хватает — она на кнопке у самого следующего места.
			local text = "MAX LEVEL"
			local ready = stage.Parent and stage.Parent:FindFirstChild("TrainNext") ~= nil
			if tier.index < TrainingStages.count then
				local after = TrainingStages.tier(tier.index + 1)
				text = "NEXT $" .. Format.big(after.price) .. "   " .. timesOf(tier, after)
			end
			if nextText.Text ~= text then
				nextText.Text = text
			end
			if nextText.Visible == ready then
				nextText.Visible = not ready
				panel.Size = UDim2.fromOffset(BOARD.X, if ready then SHORT else BOARD.Y - 14)
				panel.Position = UDim2.fromOffset(0, if ready then BOARD.Y - 14 - SHORT else 0)
			end
		end
		showSign(near, stage, root)

		local t = workspace:GetServerTimeNow()
		local offer = num(player:GetAttribute("TrainOffer")) - t
		local active = num(player:GetAttribute("TrainBoost")) - t
		boost.Visible = training and (offer > 0 or active > 0)
		if boost.Visible then
			local streak = num(player:GetAttribute("TrainStreak"))
			local spot = SPOTS[place]
			if active > 0 then
				paintBoost(math.clamp(streak, 1, #T.Streak), false)
				setRing(active / T.BoostTime, TrainNumbers.tint(T.Streak[painted]))
				boostScale.Scale = Ui.scale() * 0.8
				boost.Position = UDim2.fromScale(spot.X, spot.Y)
			else
				paintBoost(math.clamp(streak + 1, 1, #T.Streak), true)
				setRing(offer / T.BoostShow, Ui.ACCENT)
				local u = math.clamp((os.clock() - jumpAt) / JUMP, 0, 1)
				local at = jumpFrom:Lerp(spot, 1 - (1 - u) ^ 2)
				boost.Position = UDim2.fromScale(at.X, at.Y - 0.16 * math.sin(u * math.pi))
				boostScale.Scale = Ui.scale() * (0.3 + 0.7 * u) * (1 + 0.07 * math.sin(t * 8) * u)
			end
		end
		if boost.Visible then
			cushionAt = os.clock() + 0.7
			cushion.Position = boost.Position
		end
		cushion.Visible = training and os.clock() < cushionAt
		if missed.Visible then
			local u = (os.clock() - missedAt) / 0.9
			missed.Position =
				UDim2.fromScale(SPOTS[place].X, SPOTS[place].Y - 0.05 * math.min(u, 1))
			missed.Visible = u < 1 and training
		end
		local rushing = t < num(workspace:GetAttribute("TrainRush"))
		-- Проверяем снова и снова: круг мог появиться у игрока позже.
		if rushing ~= golden or os.clock() > gildAt then
			gildAt = os.clock() + 1
			gild(rushing)
		end
	end)
end

return TrainingUi
