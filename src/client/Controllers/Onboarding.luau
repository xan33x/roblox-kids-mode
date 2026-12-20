--!strict
-- Обучение без чтения: новичок видит светящуюся дорожку, подсветку и крупные значки.
--   1. Дорожка к ближайшему дикому плюшу, которого ему можно подобрать (хватает скорости зоны).
--   2. Плюш в руках — дорожка к своей базе.
--   3. Плюш на полке — на несколько секунд значок «✋🧸»: плюшей можно забирать у других.
-- Всё создаётся только на этом клиенте и другим игрокам не видно. Шаги клиент определяет по
-- тому, что и так видит: атрибут Mode у плюшей, SpeedLevel игрока, сварка плюша с головой.
-- Флаг «обучение пройдено» пока хранится в атрибуте игрока; после проверки сохранения
-- (задача 10) его перенесут в профиль.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local DONE_ATTRIBUTE = "OnboardingDone"
local GLOW = Color3.fromRGB(255, 230, 90)
local REFRESH_SECONDS = 0.25
-- Доставка: число плюшей на полках выросло вскоре после того, как плюш был в руках.
-- Пропажа плюша из рук сама по себе не доставка: так бывает и при гибели, и при проигранной дуэли.
local DELIVERY_WINDOW = 3
local STEAL_HINT_SECONDS = 6

local Onboarding = {}

local player = Players.LocalPlayer

-- Окружение ------------------------------------------------------------------------

local function world(): Instance?
	return Workspace:FindFirstChild("PlushWorld")
end

local function rootPart(): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- Что сейчас приварено к голове: плюш или коробка-подарок.
local function carriedPart(): BasePart?
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if not head or not head:IsA("BasePart") then
		return nil
	end
	for _, joint in head:GetJoints() do
		if joint:IsA("WeldConstraint") then
			local other = if joint.Part0 == head then joint.Part1 else joint.Part0
			if other and other ~= head then
				return other
			end
		end
	end
	return nil
end

-- Своя площадка. Надёжно — по своему плюшу на полке: у его подсказки «Украсть» есть
-- OwnerUserId, а имя игрока на вывеске может совпасть с чужим.
local function ownPad(): BasePart?
	local folder = world()
	if not folder then
		return nil
	end
	for _, part in folder:GetChildren() do
		local prompt = if part:IsA("BasePart")
			then part:FindFirstChildOfClass("ProximityPrompt")
			else nil
		if prompt and prompt:GetAttribute("OwnerUserId") == player.UserId then
			local best: BasePart? = nil
			local bestDistance = math.huge
			for _, base in folder:GetChildren() do
				local pad = base:FindFirstChild("Pad")
				if pad and pad:IsA("BasePart") then
					local distance = ((pad.Position - (part :: BasePart).Position) * Vector3.new(
						1,
						0,
						1
					)).Magnitude
					if distance < bestDistance then
						best, bestDistance = pad, distance
					end
				end
			end
			if best then
				return best
			end
		end
	end
	-- Своих плюшей на полках нет (все украдены): ищем по вывеске «База <имя>».
	local title = "База " .. player.DisplayName
	for _, base in folder:GetChildren() do
		local pad = base:FindFirstChild("Pad")
		if pad and pad:IsA("BasePart") then
			for _, label in pad:GetDescendants() do
				if label:IsA("TextLabel") and label.Text == title then
					return pad
				end
			end
		end
	end
	return nil
end

-- Минимальная скорость зоны, где лежит плюш (по координате Z, как строит World).
local function minSpeedAt(position: Vector3): number
	for _, zone in Config.Zones do
		if math.abs(position.Z - zone.z) <= zone.depth / 2 then
			return zone.minSpeedLevel
		end
	end
	return 0
end

-- Ближайший дикий плюш, которого игрок может подобрать прямо сейчас.
local function nearestWild(from: Vector3): BasePart?
	local folder = world()
	if not folder then
		return nil
	end
	local speedLevel = player:GetAttribute("SpeedLevel")
	local level = if typeof(speedLevel) == "number" then speedLevel else 0
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, part in folder:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("Mode") == "wild" then
			local prompt = part:FindFirstChildOfClass("ProximityPrompt")
			if prompt and prompt.Enabled and minSpeedAt(part.Position) <= level then
				local distance = (part.Position - from).Magnitude
				if distance < bestDistance then
					best, bestDistance = part, distance
				end
			end
		end
	end
	return best
end

-- Ближайший чужой плюш на полке: на него покажем значок «можно забрать».
local function nearestForeignShelf(from: Vector3): BasePart?
	local folder = world()
	if not folder then
		return nil
	end
	local best: BasePart? = nil
	local bestDistance = math.huge
	for _, part in folder:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("Mode") == "shelf" then
			local prompt = part:FindFirstChildOfClass("ProximityPrompt")
			if prompt and prompt:GetAttribute("OwnerUserId") ~= player.UserId then
				local distance = (part.Position - from).Magnitude
				if distance < bestDistance then
					best, bestDistance = part, distance
				end
			end
		end
	end
	return best
end

-- Подсказки на экране и в мире ---------------------------------------------------------

type Guide = {
	anchor: Part,
	startAttachment: Attachment,
	startRoot: BasePart?,
	beam: Beam,
	highlight: Highlight,
	marker: BillboardGui,
	markerLabel: TextLabel,
	bounce: Tween,
}

local function makeGuide(): Guide
	-- Невидимая точка цели: к ней тянется дорожка, на ней висит значок.
	local anchor = Instance.new("Part")
	anchor.Name = "OnboardingTarget"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	local endAttachment = Instance.new("Attachment")
	endAttachment.Parent = anchor

	local startAttachment = Instance.new("Attachment")
	startAttachment.Name = "OnboardingStart"
	startAttachment.Position = Vector3.new(0, -2.5, 0) -- у ног: дорожка идёт по земле

	local beam = Instance.new("Beam")
	beam.Attachment0 = startAttachment
	beam.Attachment1 = endAttachment
	beam.Color = ColorSequence.new(GLOW)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = 1.4
	beam.Width1 = 1.4
	beam.FaceCamera = true
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(0.5, 0.25),
		NumberSequenceKeypoint.new(1, 0.05),
	})
	beam.Parent = anchor

	local highlight = Instance.new("Highlight")
	highlight.FillColor = GLOW
	highlight.FillTransparency = 0.6
	highlight.OutlineColor = GLOW
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop

	local marker = Instance.new("BillboardGui")
	marker.Name = "OnboardingMarker"
	marker.Size = UDim2.fromOffset(90, 90)
	marker.StudsOffset = Vector3.new(0, 4.5, 0)
	marker.AlwaysOnTop = true
	marker.Adornee = anchor
	local markerLabel = Instance.new("TextLabel")
	markerLabel.Size = UDim2.fromScale(1, 1)
	markerLabel.BackgroundTransparency = 1
	markerLabel.TextScaled = true
	markerLabel.Font = Enum.Font.GothamBlack
	markerLabel.TextColor3 = GLOW
	markerLabel.TextStrokeTransparency = 0.3
	markerLabel.Parent = marker
	-- Локальный BillboardGui рисуется из PlayerGui; в мире он указывает на точку цели.
	marker.Enabled = false
	marker.Parent = player:WaitForChild("PlayerGui")

	-- Значок подпрыгивает, чтобы его заметили издалека.
	local bounce = TweenService:Create(
		marker,
		TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ StudsOffset = Vector3.new(0, 6, 0) }
	)
	bounce:Play()

	return {
		anchor = anchor,
		startAttachment = startAttachment,
		startRoot = nil,
		beam = beam,
		highlight = highlight,
		marker = marker,
		markerLabel = markerLabel,
		bounce = bounce,
	}
end

local function destroyGuide(guide: Guide)
	guide.bounce:Cancel()
	guide.highlight:Destroy()
	pcall(function()
		guide.startAttachment:Destroy()
	end)
	guide.marker:Destroy()
	guide.anchor:Destroy()
end

-- Показать дорожку к target (или спрятать, если target = nil).
local function pointAt(guide: Guide, target: BasePart?, icon: string, highlightTarget: Instance?)
	local root = rootPart()
	if not target or not root then
		guide.anchor.Parent = nil
		guide.highlight.Parent = nil
		guide.marker.Enabled = false
		return
	end
	-- Новый персонаж (возрождение, падение за карту): старая точка удалена вместе со старым.
	if guide.startRoot ~= root then
		pcall(function()
			guide.startAttachment:Destroy()
		end)
		local start = Instance.new("Attachment")
		start.Name = "OnboardingStart"
		start.Position = Vector3.new(0, -2.5, 0)
		start.Parent = root
		guide.startAttachment = start
		guide.startRoot = root
		guide.beam.Attachment0 = start
	end
	guide.anchor.Position = target.Position
	guide.anchor.Parent = Workspace
	guide.markerLabel.Text = icon
	guide.marker.Enabled = true
	local adornee = highlightTarget or target
	if guide.highlight.Adornee ~= adornee then
		guide.highlight.Adornee = adornee
	end
	guide.highlight.Parent = guide.anchor
end

-- Крупный значок «✋🧸» на несколько секунд: плюшей можно забирать у других.
local function showStealHint(guide: Guide)
	local root = rootPart()
	local target = if root then nearestForeignShelf(root.Position) else nil

	local gui = Instance.new("ScreenGui")
	gui.Name = "OnboardingStealHint"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	local card = Instance.new("TextLabel")
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.32)
	card.Size = UDim2.fromScale(0.34, 0.22)
	card.BackgroundColor3 = Color3.fromRGB(45, 30, 80)
	card.BackgroundTransparency = 0.15
	card.Text = "✋🧸"
	card.TextScaled = true
	card.Font = Enum.Font.GothamBlack
	card.TextColor3 = GLOW
	card.Parent = gui
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 2
	ratio.Parent = card
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 18)
	corner.Parent = card
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = card
	gui.Parent = player:WaitForChild("PlayerGui")
	TweenService:Create(
		scale,
		TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()

	-- Дорожка домой больше не нужна. Если рядом есть чужие плюши, она ведёт к ближайшему.
	pcall(pointAt, guide, target, "✋", target)
	task.wait(STEAL_HINT_SECONDS)
	gui:Destroy()
end

-- Запуск --------------------------------------------------------------------------------

local function isDone(): boolean
	return player:GetAttribute(DONE_ATTRIBUTE) == true
end

function Onboarding.start()
	if isDone() then
		return
	end
	-- Вернувшийся игрок с сохранёнными плюшами обучение уже проходил.
	local leaderstats = player:WaitForChild("leaderstats", 30)
	local plushValue = if leaderstats then leaderstats:FindFirstChild("Плюши") else nil
	if plushValue and plushValue:IsA("IntValue") and plushValue.Value > 1 then
		player:SetAttribute(DONE_ATTRIBUTE, true)
		return
	end

	local guide = makeGuide()
	local lastCarried = -math.huge
	local elapsed = 0
	local connection: RBXScriptConnection? = nil
	local countConnection: RBXScriptConnection? = nil
	local finished = false

	local function finish()
		if finished then
			return
		end
		finished = true
		if connection then
			connection:Disconnect()
		end
		if countConnection then
			countConnection:Disconnect()
		end
		player:SetAttribute(DONE_ATTRIBUTE, true)
		task.spawn(function()
			local ok, err = pcall(showStealHint, guide)
			if not ok then
				warn(
					"Обучение: подсказка про кражу не показалась: "
						.. tostring(err)
				)
			end
			destroyGuide(guide)
		end)
	end

	-- Первая доставка: плюшей на полках стало больше, и только что плюш был в руках.
	-- Тень (украденный у нас плюш) в это число не входит, возврат после дуэли идёт хозяину,
	-- который сам ничего не нёс, поэтому ложных срабатываний нет.
	if plushValue and plushValue:IsA("IntValue") then
		local previous = plushValue.Value
		countConnection = plushValue.Changed:Connect(function(value: number)
			if value > previous and os.clock() - lastCarried <= DELIVERY_WINDOW then
				finish()
			end
			previous = value
		end)
	end

	connection = RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < REFRESH_SECONDS then
			return
		end
		elapsed = 0
		local root = rootPart()
		if not root then
			pointAt(guide, nil, "", nil)
			return
		end
		local carried = carriedPart()
		local pad = ownPad()
		if carried then
			lastCarried = os.clock()
			-- Шаг 2: плюш в руках — домой.
			pointAt(guide, pad, "🏠", pad)
		else
			-- Шаг 1: к ближайшему плюшу, которого можно подобрать.
			pointAt(guide, nearestWild(root.Position), "👇", nil)
		end
	end)
end

return Onboarding
