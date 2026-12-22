--!strict
-- Заброс на клиенте: кнопка CAST (или пробел, или удержание мыши на пирсе), полоса
-- силы с зонами Good / PERFECT / FRAME PERFECT, полёт поплавка с камерой и счётчиком
-- метров, баннер зоны, погружение со светящейся тенью, вытягивание тапами и
-- карточка пойманной рыбы. Клиент только показывает и шлёт «нажал/отпустил/тап»;
-- результат считает сервер (Systems/Fishing).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local SeaFx = require(script.Parent.Parent.SeaFx)
local Ui = require(script.Parent.Parent.Ui)

local Cast = {}

local TIMING_TEXT: { [string]: string } = {
	normal = "",
	good = "GOOD",
	perfect = "PERFECT!",
	frame = "FRAME PERFECT!!",
}

-- Видимая точка падения поплавка: та же логарифмическая шкала, что у буйков.
local function landingZ(distance: number): number
	local B = Config.Harbor.Buoys
	local z = B.StartZ + B.StudsPerDecade * math.log10(math.max(distance, 10) / 100)
	return math.clamp(z, Config.Harbor.Pier.StemLength + Config.Harbor.Pier.BarWidth + 6, 900)
end

local function onPier(): boolean
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return false
	end
	local P = Config.Harbor.Pier
	local p = root.Position
	return math.abs(p.X) <= P.BarLength / 2 + 1
		and p.Z >= P.StemLength - 1
		and p.Z <= P.StemLength + P.BarWidth + 2
end

function Cast.start()
	local player = Players.LocalPlayer
	local camera = workspace.CurrentCamera
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local function remote(name: string): RemoteEvent
		return remotes:WaitForChild(name) :: RemoteEvent
	end
	local CastPress, CastRelease = remote("CastPress"), remote("CastRelease")
	local CastFlight, CastCancel = remote("CastFlight"), remote("CastCancel")
	local ShadowTap, ReelStart, ReelTap, Reveal =
		remote("ShadowTap"), remote("ReelStart"), remote("ReelTap"), remote("Reveal")

	local gui = Ui.screen("Cast", 2)

	-- Кнопка заброса: крупная, справа внизу, над прыжком.
	local castButton = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -150),
		Size = UDim2.fromOffset(150, 150),
		BackgroundColor3 = Color3.fromRGB(40, 150, 255),
		Text = "🎣\nCAST",
		Visible = false,
		Parent = gui,
	})
	Ui.corner(castButton, 75)
	Ui.stroke(castButton, Ui.WHITE, 3)
	Ui.scaled(castButton)

	-- Полоса силы слева от кнопки.
	local bar = Ui.new("Frame", {
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -190, 1, -150),
		Size = UDim2.fromOffset(46, 260),
		BackgroundColor3 = Ui.PANEL,
		Visible = false,
		Parent = gui,
	})
	Ui.corner(bar, 12)
	Ui.scaled(bar)
	local function band(from: number, to: number, color: Color3)
		Ui.new("Frame", {
			Position = UDim2.fromScale(0, 1 - to),
			Size = UDim2.fromScale(1, to - from),
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Parent = bar,
		})
	end
	local perfectBand: Frame? = nil
	local function drawBands()
		for _, child in bar:GetChildren() do
			if child:IsA("Frame") then
				child:Destroy()
			end
		end
		local aim = player:GetAttribute("Part_aim")
		local perfect = Config.Cast.Perfect
			- (if typeof(aim) == "number" then aim else 0) * Config.Parts.AimPerLevel
		band(Config.Cast.Good, perfect, Color3.fromRGB(110, 230, 130))
		band(perfect, Config.Cast.FramePerfect, Color3.fromRGB(255, 205, 70))
		band(Config.Cast.FramePerfect, 1, Color3.fromRGB(255, 90, 160))
		perfectBand = Ui.new("Frame", {
			Name = "Marker",
			Size = UDim2.new(1, 8, 0, 6),
			Position = UDim2.new(0, -4, 1, 0),
			BackgroundColor3 = Ui.WHITE,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = bar,
		})
	end
	drawBands()
	player:GetAttributeChangedSignal("Part_aim"):Connect(drawBands)

	-- Счётчик метров, баннер зоны и оценка тайминга.
	local meter = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 70),
		Size = UDim2.fromOffset(520, 64),
		TextStrokeTransparency = 0,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(meter)
	local banner = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(700, 70),
		TextStrokeTransparency = 0,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(banner)

	-- Кнопка тапа для тени и вытягивания (во весь нижний край, проще попасть пальцем).
	local tapButton = Ui.button({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -40),
		Size = UDim2.fromOffset(320, 110),
		BackgroundColor3 = Color3.fromRGB(255, 120, 60),
		Text = "TAP!",
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(tapButton)
	local reelBack = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -160),
		Size = UDim2.fromOffset(420, 22),
		BackgroundColor3 = Ui.PANEL,
		Visible = false,
		Parent = gui,
	})
	Ui.corner(reelBack, 11)
	Ui.scaled(reelBack)
	local reelFill = Ui.new(
		"Frame",
		{ Size = UDim2.fromScale(0, 1), BackgroundColor3 = Ui.GOOD, Parent = reelBack }
	)
	Ui.corner(reelFill, 11)

	-- Карточка пойманной рыбы: слева сама рыба, справа текст. Высоту не увеличивать:
	-- выше стоят полоса «Next» и объявление о редком улове.
	local card = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.45),
		Size = UDim2.fromOffset(660, 250),
		BackgroundColor3 = Ui.PANEL,
		Visible = false,
		Parent = gui,
	})
	Ui.corner(card, 20)
	local cardStroke = Ui.new("UIStroke", { Thickness = 5, Color = Ui.WHITE, Parent = card })
	local cardScale = Ui.scaled(card)
	local cardRarity = Ui.label({
		Position = UDim2.fromOffset(302, 14),
		Size = UDim2.new(1, -318, 0, 44),
		Parent = card,
	})
	local cardName = Ui.label({
		Position = UDim2.fromOffset(302, 62),
		Size = UDim2.new(1, -318, 0, 56),
		Parent = card,
	})
	local cardOdds = Ui.label({
		Position = UDim2.fromOffset(302, 122),
		Size = UDim2.new(1, -318, 0, 34),
		Font = Enum.Font.GothamBold,
		TextColor3 = Ui.ACCENT,
		Parent = card,
	})
	local cardInfo = Ui.label({
		Position = UDim2.fromOffset(302, 160),
		Size = UDim2.new(1, -318, 0, 30),
		Font = Enum.Font.GothamBold,
		Parent = card,
	})
	local cardIncome = Ui.label({
		Position = UDim2.fromOffset(302, 196),
		Size = UDim2.new(1, -318, 0, 38),
		TextColor3 = Ui.GOOD,
		Parent = card,
	})
	-- Сама рыба крутится на карточке. Фон цвета редкости — отдельной рамкой: градиент
	-- прямо на ViewportFrame перекрасил бы и рыбу.
	local cardBack = Ui.new("Frame", {
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(270, 218),
		BackgroundColor3 = Ui.WHITE,
		Parent = card,
	})
	Ui.corner(cardBack, 14)
	local cardGlow = Ui.new("UIGradient", { Rotation = 90, Parent = cardBack })
	local cardView = Ui.new("ViewportFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(240, 245, 255),
		LightColor = Color3.fromRGB(255, 245, 225),
		LightDirection = Vector3.new(-0.6, -1, 0.8),
		Parent = cardBack,
	})
	local cardWorld = Ui.new("WorldModel", { Parent = cardView })
	local cardCamera = Ui.new("Camera", { FieldOfView = 30, Parent = cardView })
	cardView.CurrentCamera = cardCamera
	local cardSpin: RBXScriptConnection? = nil

	local function hideCard()
		card.Visible = false
		if cardSpin then
			cardSpin:Disconnect()
			cardSpin = nil
		end
		cardWorld:ClearAllChildren()
	end

	local function showFish(id: string, mutation: string?, color: Color3)
		hideCard()
		cardGlow.Color = ColorSequence.new(color:Lerp(Ui.PANEL, 0.25), Ui.PANEL)
		local model = FishModel.create(id, 2, mutation)
		-- Кадр по высоте рыбы, но и длинная должна поместиться целиком (окно 270 × 218).
		local extents = model:GetExtentsSize()
		local long = math.max(extents.X, extents.Z)
		local away = math.max(extents.Y * 2.4, long * 1.6)
		model.Parent = cardWorld
		cardCamera.CFrame = CFrame.lookAt(Vector3.new(0, away * 0.1, -away), Vector3.zero)
		local rig = FishModel.rig(model)
		local from = os.clock()
		cardSpin = RunService.RenderStepped:Connect(function()
			local t = os.clock() - from
			-- Боком к игроку, слегка поворачиваясь: видно и рисунок, и мордочку.
			model:PivotTo(CFrame.Angles(0, math.rad(68) + math.sin(t * 1.3) * 0.4, 0))
			FishModel.animate(rig, t)
		end)
	end

	-- Поплавок и леска.
	local bobber = Ui.new("Part", {
		Name = "Bobber",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(1.4, 1.4, 1.4),
		Color = Color3.fromRGB(235, 60, 60),
		Material = Enum.Material.SmoothPlastic,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		Transparency = 1,
		Parent = workspace,
	})
	local bobberAttach = Ui.new("Attachment", { Parent = bobber })
	local line = Ui.new("Beam", {
		Attachment1 = bobberAttach,
		Width0 = 0.08,
		Width1 = 0.08,
		Color = ColorSequence.new(Color3.fromRGB(240, 240, 240)),
		FaceCamera = true,
		Segments = 12,
		CurveSize0 = 6,
		Enabled = false,
		Parent = bobber,
	})
	local shadow = Ui.new("Part", {
		Name = "GlowShadow",
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(4, 1.5, 7),
		Color = Color3.fromRGB(120, 240, 255),
		Material = Enum.Material.Neon,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		Transparency = 1,
		Parent = workspace,
	})

	-- Состояние.
	local holding = false
	local holdStart = 0
	local castId: number? = nil
	local stage = "idle" -- idle / charging / flight / sinking / reeling
	local shadowActive = false

	local function setStage(newStage: string)
		stage = newStage
		bar.Visible = newStage == "charging"
		tapButton.Visible = newStage == "reeling" or (newStage == "sinking" and shadowActive)
		reelBack.Visible = newStage == "reeling"
	end

	local function resetVisuals()
		bobber.Transparency = 1
		line.Enabled = false
		shadow.Transparency = 1
		meter.Visible = false
		shadowActive = false
		camera.CameraType = Enum.CameraType.Custom
		setStage("idle")
	end

	local function handAttachment(): Attachment?
		local character = player.Character
		local held = if character then character:FindFirstChild("HeldRod") else nil
		local rodTip = if held then held:FindFirstChild("RodTip") else nil
		if rodTip and rodTip:IsA("Attachment") then
			return rodTip
		end
		local hand = if character
			then character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
			else nil
		if not hand or not hand:IsA("BasePart") then
			return nil
		end
		local a = hand:FindFirstChild("RodTip") :: Attachment?
		if not a then
			a = Ui.new(
				"Attachment",
				{ Name = "RodTip", Position = Vector3.new(0, -1, 0), Parent = hand }
			)
		end
		return a
	end

	local function press()
		if stage ~= "idle" or not onPier() then
			return
		end
		holding = true
		holdStart = os.clock()
		-- Встать лицом к морю: заброс всегда от берега.
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") then
			root.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.zAxis)
		end
		setStage("charging")
		CastPress:FireServer()
	end

	local function release()
		if not holding then
			return
		end
		holding = false
		if stage == "charging" then
			setStage("flight")
			CastRelease:FireServer(os.clock() - holdStart)
		end
	end

	local function tap()
		if not castId then
			return
		end
		if stage == "sinking" and shadowActive then
			ShadowTap:FireServer(castId)
			shadowActive = false
			shadow.Transparency = 1
			setStage("sinking")
		elseif stage == "reeling" then
			ReelTap:FireServer(castId)
		end
	end

	castButton.MouseButton1Down:Connect(press)
	castButton.MouseButton1Up:Connect(release)
	castButton.MouseLeave:Connect(release)
	tapButton.Activated:Connect(tap)
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.E then
			if stage == "idle" then
				press()
			else
				tap()
			end
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.Space or input.KeyCode == Enum.KeyCode.E then
			release()
		end
	end)

	-- Камера заброса: при замахе — чуть правее и сзади игрока (он в левой половине кадра),
	-- в полёте и пока поплавок тонет — за поплавком, при вытягивании — вместе с ним обратно.
	-- TODO: доработать ракурсы и плавность.
	RunService:BindToRenderStep("CastCamera", Enum.RenderPriority.Camera.Value + 1, function()
		if stage == "idle" then
			return
		end
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not root or not root:IsA("BasePart") then
			return
		end
		camera.CameraType = Enum.CameraType.Scriptable
		local goal: CFrame
		if stage == "charging" or bobber.Transparency >= 1 then
			local frame = CFrame.lookAt(root.Position, root.Position + Vector3.zAxis)
			local eye = (frame * CFrame.new(4.5, 3.5, 9)).Position
			goal = CFrame.lookAt(eye, root.Position + Vector3.new(0, 2, 30))
		else
			local pos = bobber.Position
			goal = CFrame.lookAt(pos + Vector3.new(4, 9, -22), pos)
		end
		camera.CFrame = camera.CFrame:Lerp(goal, 0.15)
	end)

	-- Полоса силы и видимость кнопки.
	RunService.RenderStepped:Connect(function()
		castButton.Visible = onPier()
			and player:GetAttribute("Carrying") == nil
			and (stage == "idle" or stage == "charging")
		if stage == "charging" and perfectBand then
			local phase = Fishing.barPhase(os.clock() - holdStart)
			perfectBand.Position = UDim2.new(0, -4, 1 - phase, -3)
		end
	end)

	CastCancel.OnClientEvent:Connect(function(reason: any)
		holding = false
		resetVisuals()
		if reason == "carry" then
			banner.Text = "Bring your fish to the aquarium first!"
			banner.TextColor3 = Ui.ACCENT
			banner.Visible = true
			task.delay(1.8, function()
				banner.Visible = false
			end)
		elseif reason == "pier" then
			banner.Text = "Stand on the pier to cast!"
			banner.TextColor3 = Ui.WHITE
			banner.Visible = true
			task.delay(1.5, function()
				banner.Visible = false
			end)
		end
	end)

	CastFlight.OnClientEvent:Connect(function(id: any, info: any)
		if typeof(id) ~= "number" or typeof(info) ~= "table" then
			return
		end
		castId = id
		hideCard()
		setStage("flight")
		local tip = handAttachment()
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not tip or not root or not root:IsA("BasePart") then
			return
		end
		line.Attachment0 = tip
		line.Enabled = true
		local start = tip.WorldPosition
		local target = Vector3.new(root.Position.X * 0.7, 0.3, landingZ(info.distance))
		bobber.Transparency = 0
		bobber.Position = start

		-- Оценка тайминга.
		local timingText = TIMING_TEXT[info.timing] or ""
		if timingText ~= "" then
			banner.Text = timingText
			banner.TextColor3 = if info.timing == "frame"
				then Color3.fromRGB(255, 90, 160)
				else Ui.ACCENT
			banner.Visible = true
			task.delay(0.9, function()
				banner.Visible = false
			end)
		end

		-- Полёт по дуге, камера следует за поплавком, счётчик метров крутится.
		camera.CameraType = Enum.CameraType.Scriptable
		local flight = info.flightTime
		local t0 = os.clock()
		meter.Visible = true
		local zoneShown = false
		local conn: RBXScriptConnection
		conn = RunService.RenderStepped:Connect(function()
			local t = math.clamp((os.clock() - t0) / flight, 0, 1)
			local pos = start:Lerp(target, t)
				+ Vector3.new(0, math.sin(t * math.pi) * (12 + info.distance ^ 0.15), 0)
			bobber.Position = pos
			meter.Text = Format.meters(info.distance * t)
			if t >= 0.6 and not zoneShown and info.zone > 1 then
				zoneShown = true
				local zone = Config.Zones[info.zone]
				banner.Text = "ENTERED: " .. string.upper(zone.name)
				banner.TextColor3 = zone.water:Lerp(Color3.new(1, 1, 1), 0.4)
				banner.Visible = true
				task.delay(1.4, function()
					banner.Visible = false
				end)
			end
			if t >= 1 then
				conn:Disconnect()
			end
		end)
		task.wait(flight)
		if castId ~= id then
			return
		end

		-- Погружение: поплавок тонет; светящаяся тень проплывает у крючка.
		SeaFx.splash(target, 1)
		setStage("sinking")
		TweenService
			:Create(
				bobber,
				TweenInfo.new(info.sinkTime),
				{ Position = target - Vector3.new(0, 3, 0) }
			)
			:Play()
		local shadowAt = info.shadowAt
		if typeof(shadowAt) == "number" then
			task.delay(math.max(0, shadowAt - info.shadowWindow), function()
				if castId ~= id or stage ~= "sinking" then
					return
				end
				shadowActive = true
				shadow.Position = target - Vector3.new(4, 2, 0)
				shadow.Transparency = 0.3
				TweenService:Create(
					shadow,
					TweenInfo.new(info.shadowWindow * 2),
					{ Position = target + Vector3.new(4, -2, 0) }
				):Play()
				tapButton.Text = "TAP THE GLOW!"
				setStage("sinking")
				task.delay(info.shadowWindow * 2, function()
					shadowActive = false
					shadow.Transparency = 1
					if stage == "sinking" then
						setStage("sinking")
					end
				end)
			end)
		end
	end)

	ReelStart.OnClientEvent:Connect(function(id: any, seconds: any, taps: any)
		if id ~= castId or typeof(seconds) ~= "number" or typeof(taps) ~= "number" then
			return
		end
		shadowActive = false
		shadow.Transparency = 1
		tapButton.Text = "REEL! TAP!"
		reelFill.Size = UDim2.fromScale(0, 1)
		setStage("reeling")
		-- Рыба на крючке: поплавок едет к берегу, камера за ним.
		local tip = handAttachment()
		if tip then
			local home = tip.WorldPosition + Vector3.new(0, -2, 8)
			TweenService:Create(
				bobber,
				TweenInfo.new(seconds, Enum.EasingStyle.Sine, Enum.EasingDirection.In),
				{ Position = Vector3.new(home.X, 0.3, home.Z) }
			):Play()
		end
		local count = 0
		local conn = tapButton.Activated:Connect(function()
			count += 1
			reelFill.Size = UDim2.fromScale(math.clamp(count / taps, 0, 1), 1)
		end)
		task.delay(seconds + 0.3, function()
			conn:Disconnect()
		end)
	end)

	Reveal.OnClientEvent:Connect(function(id: any, result: any, extra: any)
		if id ~= castId or typeof(result) ~= "table" then
			return
		end
		castId = nil
		resetVisuals()
		local fish = Config.FishById[result.fish.id]
		local rarity = Config.RarityById[fish.rarity]
		local size = Fishing.sizeById(result.fish.size)
		local mutation = Fishing.mutationById(result.fish.mutation)
		cardRarity.Text = string.upper(rarity.name)
			.. (if typeof(extra) == "table" and extra.isNew then "  · NEW!" else "")
		cardRarity.TextColor3 = rarity.color
		cardStroke.Color = rarity.color
		cardName.Text = (if mutation then mutation.name .. " " else "") .. fish.name
		cardOdds.Text = "1 in " .. Format.big(result.oneIn)
		cardInfo.Text = string.format(
			"%s · %s · %s",
			size.name,
			Format.meters(result.distance),
			Config.Layers[result.layer].name
		)
		cardIncome.Text = "+$" .. Format.big(result.fish.income) .. "/s"
		showFish(fish.id, result.fish.mutation, rarity.color)
		card.Visible = true
		local base = cardScale.Scale
		cardScale.Scale = base * 0.3
		TweenService:Create(cardScale, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = base })
			:Play()
		local spin = cardSpin
		local rare = Config.Rarities[7]
		local hold = if rarity.weight <= rare.weight then 4 else 2.6
		task.delay(hold, function()
			-- За это время могла открыться карточка следующей рыбы: её не трогаем.
			if cardSpin == spin then
				hideCard()
			end
		end)
	end)

	player.CharacterAdded:Connect(function()
		castId = nil
		holding = false
		resetVisuals()
	end)
end

return Cast
