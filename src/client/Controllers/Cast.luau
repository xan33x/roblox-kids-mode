--!strict
-- Катсцена заброса. Игрок зашёл за белую линию на пирсе в любом месте — и дальше всё само:
--   полоса со скилл-тестом, удочка ждёт тапа сколько угодно, в углу CANCEL → кубики удачи
--   перемножаются (DiceScene) → замах и бросок,
--   камера летит за крючком → нырок → погружение сквозь биомы со счётчиком глубины: сначала
--   рывком, ко дну всё медленнее → яйцо из кубиков на крючке → подъём обратно сквозь те же биомы,
--   иксы считаются сами (ClimbScene) → яйцо вылетает из воды в руки и лопается, рыба и деньги
--   (HaulScene) → к своему аквариуму. По пути вниз и вверх тапом ловят подарки ×2 (GiftCatch):
--   вниз они удваивают удачу, вверх — деньги.
-- Настоящий персонаж стоит закреплённым там, где зашёл; в кадре его двойник, а других игроков
-- не видно, поэтому катсцены не мешают друг другу. Глубину, удачу и улов считает сервер
-- (Systems/Fishing), клиент шлёт «зашёл», «тап», «поймал подарок», «отмена», «досмотрел».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local AquariumSwim = require(script.Parent.AquariumSwim)
local BodyRig = require(script.Parent.Parent.BodyRig)
local BackGear = require(script.Parent.Parent.BackGear)
local CastFx = require(script.Parent.Parent.CastFx)
local CastPose = require(script.Parent.Parent.CastPose)
local ClimbScene = require(script.Parent.Parent.ClimbScene)
local Config = require(ReplicatedStorage.Shared.Config)
local Cutscene = require(script.Parent.Parent.Cutscene)
local DiceScene = require(script.Parent.Parent.DiceScene)
local DiveScene = require(script.Parent.Parent.DiveScene)
local Egg = require(script.Parent.Parent.Egg)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local GiftCatch = require(script.Parent.Parent.GiftCatch)
local HaulScene = require(script.Parent.Parent.HaulScene)
local LuckCount = require(script.Parent.Parent.LuckCount)
local Lure = require(script.Parent.Parent.Lure)
local Poses = require(script.Parent.Poses)
local Flourish = require(script.Parent.Parent.Flourish)
local RodBend = require(script.Parent.Parent.RodBend)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local ScreenFx = require(script.Parent.Parent.ScreenFx)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Parent.Ui)

local Cast = {}

local C = Config.Cast
local P = Config.Harbor.Pier
local FRONT = P.StemLength + P.BarWidth
local LINE_Z = FRONT - P.LineInset
-- Общая точка броска: круг в середине перекладины (World.buildCastLine).
local STAND = Vector3.new(Config.Harbor.Cast.X, P.DeckHeight, FRONT - 1.4)
local LAND = Vector3.new(Config.Harbor.Cast.X, 0, Config.Harbor.Cast.LandZ)
local HOVER = LAND + Vector3.new(0, 7, 0) -- тут крючок «застывает» над водой
local CAMERA_STEP = "CastCamera"

local HIDEABLE = {
	"cancel",
	"strength",
	"streak",
	"charm",
	"meter",
	"tapText",
	"title",
	"big",
	"catcher",
}

-- Общая удача: под кубиками, а на спуске ниже — середину занимает крючок с кольцами подарков.
local LUCK_DICE, LUCK_DIVE = UDim2.fromScale(0.5, 0.62), UDim2.fromScale(0.5, 0.8)
local BLACK = Color3.fromRGB(10, 12, 16)
-- Полоса снизу вверх: до какой высоты зона, её рисунок (art/ui/meter.py) и ширина плитки на
-- экране. Границы зон — из Config.Cast.
local BANDS: { { to: number, image: string, tile: number } } = {
	{ to = C.Great, image = "rbxassetid://77047642893974", tile = 84 },
	{ to = C.Perfect, image = "rbxassetid://111878413874608", tile = 92 },
	{ to = 1, image = "rbxassetid://119313225132058", tile = 78 },
}
local TIMING: { [string]: { text: string, color: Color3 } } = {
	good = { text = "GOOD!", color = Color3.fromRGB(130, 240, 110) },
	great = { text = "GREAT! +1 DIE", color = Color3.fromRGB(90, 210, 255) },
	perfect = { text = "PERFECT! GOLD DIE", color = Color3.fromRGB(255, 120, 220) },
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- Интерфейс катсцены ----------------------------------------------------------------------

local function sound(id: string, volume: number, speed: number): Sound
	return Ui.new("Sound", {
		SoundId = "rbxasset://sounds/" .. id,
		Volume = volume,
		PlaybackSpeed = speed,
		Parent = SoundService,
	})
end

-- Чёрная полоса катсцены: доля экрана плюс запас за его краем.
local function barSize(share: number): UDim2
	return UDim2.new(1, Ui.BLEED * 2, share, if share > 0 then Ui.BLEED else 0)
end

local function buildUi(gui: ScreenGui)
	local function bar(top: boolean): Frame
		return Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, if top then 0 else 1),
			Position = if top
				then UDim2.new(0.5, 0, 0, -Ui.BLEED)
				else UDim2.new(0.5, 0, 1, Ui.BLEED),
			Size = barSize(0),
			BackgroundColor3 = Color3.new(),
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = gui,
		})
	end
	local top, bottom = bar(true), bar(false)

	-- Тап по всему экрану: ребёнку не надо целиться в кнопку.
	local catcher = Ui.new("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		Visible = false,
		ZIndex = 1,
		Parent = gui,
	})
	local cancel = Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -22, 0.09, 16),
		Size = UDim2.fromOffset(176, 60),
		Theme = "red",
		Text = "CANCEL",
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Ui.scaled(cancel)
	-- Сила и серия PERFECT: пилюли в левом нижнем углу, в одной обёртке, она и сжимается.
	local corner = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 22, 0.91, -12),
		Size = UDim2.fromOffset(400, 240),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = gui,
	})
	Ui.scaled(corner)
	local strength, strengthText = Ui.pill("dumbbell", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, 0),
		Size = UDim2.fromOffset(150, 42),
		Visible = false,
		Parent = corner,
	})
	local streak, streakText = Ui.pill("flame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, -132), -- выше руки «TAP TO CAST»
		Size = UDim2.fromOffset(300, 42),
		Visible = false,
		Parent = corner,
	})

	-- Кубик, который дал торговец: сработает в этом забросе.
	local charm, charmText = Ui.pill("die_gold", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, -186),
		Size = UDim2.fromOffset(190, 46),
		Visible = false,
		Parent = corner,
	})
	-- Способность удочки в руке: слева вверху, напротив CANCEL.
	local skill = Ui.new("Frame", {
		Position = UDim2.new(0, 22, 0.09, 16),
		Size = UDim2.fromOffset(420, 62),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Ui.scaled(skill)
	local function words(y: number, height: number, color: Color3, outline: number): TextLabel
		return Ui.label({
			Position = UDim2.fromOffset(0, y),
			Size = UDim2.new(1, 0, 0, height),
			TextXAlignment = Enum.TextXAlignment.Left,
			TextColor3 = color,
			Outline = outline,
			ZIndex = 6,
			Parent = skill,
		})
	end
	local skillName, skillText = words(0, 34, Ui.ACCENT, 3.5), words(35, 25, Ui.WHITE, 2.6)
	charmText.Text = "EXTRA DIE!"
	charmText.TextColor3 = Ui.ACCENT

	-- Полоса скилл-теста.
	local meter = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(700, 380),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 4,
		Parent = gui,
	})
	Ui.scaled(meter)
	local track = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -232, 0.5, 0),
		Size = UDim2.fromOffset(74, 366),
		BackgroundColor3 = BLACK, -- чёрная обводка вокруг зон
		ZIndex = 4,
		Parent = meter,
	})
	Ui.corner(track, 30)
	-- Цветные зоны внутри скруглённого «градусника».
	local tube = Ui.new("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -12, 1, -12),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = track,
	})
	Ui.corner(tube, 24)
	local from = 0
	local flows: { { image: ImageLabel, tile: number } } = {}
	for i, band in BANDS do
		local strip = Ui.new("Frame", {
			Position = UDim2.fromScale(0, 1 - band.to),
			Size = UDim2.fromScale(1, band.to - from),
			BackgroundTransparency = 1,
			ClipsDescendants = true,
			ZIndex = 1,
			Parent = tube,
		})
		-- Рисунок выше зоны на одну плитку: он ползёт вверх и повторяется без шва.
		local image = Ui.new("ImageLabel", {
			Size = UDim2.new(1, 0, 1, band.tile),
			BackgroundTransparency = 1,
			Image = band.image,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(band.tile, band.tile),
			ZIndex = 1,
			Parent = strip,
		})
		table.insert(flows, { image = image, tile = band.tile })
		if i < #BANDS then
			Ui.new("Frame", { -- черта между зонами
				Size = UDim2.new(1, 0, 0, 4),
				BackgroundColor3 = BLACK,
				BorderSizePixel = 0,
				ZIndex = 2,
				Parent = strip,
			})
		end
		from = band.to
	end
	-- Объём трубки: края темнее, слева блик.
	local shade = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(),
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = tube,
	})
	Ui.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.28, 1),
			NumberSequenceKeypoint.new(0.62, 1),
			NumberSequenceKeypoint.new(1, 0.5),
		}),
		Parent = shade,
	})
	local glass = Ui.new("Frame", {
		Position = UDim2.new(0.13, 0, 0, 12),
		Size = UDim2.new(0.13, 0, 1, -24),
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 4,
		Parent = tube,
	})
	Ui.round(glass, UDim.new(0.5, 0))
	Ui.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0.3, 0.82),
		Parent = glass,
	})
	-- За точный тап — лишний кубик удачи на этот бросок.
	for timing, kind in C.BonusDie do
		local low = if timing == "perfect" then C.Perfect else C.Great
		local high = if timing == "perfect" then 1 else C.Perfect
		local _, text = Ui.pill("die_" .. kind, {
			Name = timing,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, 46, 1 - (low + high) / 2, 0),
			Size = UDim2.fromOffset(98, 40),
			ZIndex = 5,
			Parent = track,
		})
		text.Text = "+1"
		text.TextColor3 = TIMING[timing].color
	end
	local marker = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 1),
		-- Тонкая: сразу видно, в какой она зоне.
		Size = UDim2.new(1, 34, 0, 6),
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 6,
		Parent = track,
	})
	Ui.corner(marker, 3)
	Ui.border(marker, BLACK, 2.5)
	Ui.icon("fish", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, -18, 0.5, 0),
		Size = UDim2.fromOffset(56, 56),
		Flip = true,
		ZIndex = 7,
		Parent = marker,
	})

	-- Обёртка сжимает надпись на маленьком экране, а UIScale внутри — пульсация и «прыжок».
	local function holder(size: Vector2, anchor: Vector2, position: UDim2, z: number): Frame
		local frame = Ui.new("Frame", {
			AnchorPoint = anchor,
			Position = position,
			Size = UDim2.fromOffset(size.X, size.Y),
			BackgroundTransparency = 1,
			ZIndex = z,
			Parent = gui,
		})
		Ui.scaled(frame)
		return frame
	end
	-- Левее середины: справа полоса, надпись не должна закрывать её низ.
	local tapText = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, -110, 0.5, 0),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = holder(Vector2.new(470, 100), Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0.88, -8), 5),
	})
	local tapHand = Ui.icon("hand", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.12, 0.5),
		Size = UDim2.fromOffset(100, 100),
		Parent = tapText,
	})
	Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.25, 0.5),
		Size = UDim2.fromScale(0.74, 0.7),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "TAP TO CAST!",
		Outline = 5,
		Parent = tapText,
	})
	local tapScale = Ui.new("UIScale", { Parent = tapText })

	-- Биом и под ним счётчик глубины: сверху посередине.
	local title = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.09, 8),
		Size = UDim2.fromOffset(720, 180),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 4,
		Parent = gui,
	})
	Ui.scaled(title)
	local function line(y: number, height: number): TextLabel
		local l = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.fromOffset(720, height),
			Outline = if height > 40 then 4.5 else 3,
			ZIndex = 4,
			Parent = title,
		})
		return l
	end
	local zone, depth, extra = line(0, 60), line(64, 46), line(118, 26)
	local zonePop = Ui.new("UIScale", { Parent = zone })

	-- Крупная надпись посередине: оценка тапа.
	local big = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Outline = 6,
		Visible = false,
		Parent = holder(Vector2.new(720, 90), Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.43), 7),
	})
	local bigPop = Ui.new("UIScale", { Parent = big })
	-- Под кубиками: общий икс. Число каждого кубика прилетает и вливается в него (LuckCount).
	local luckHolder = holder(Vector2.new(760, 150), Vector2.new(0.5, 0.5), LUCK_DICE, 7)
	local luck = LuckCount.new(gui, luckHolder)
	-- Всегда поверх: белая вспышка воды и чёрное затемнение.
	local cover = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 20,
		Parent = gui,
	})
	Ui.fullBleed(gui, cover)
	return {
		top = top,
		bottom = bottom,
		catcher = catcher,
		cancel = cancel,
		strength = strength,
		strengthText = strengthText,
		streak = streak,
		streakText = streakText,
		charm = charm,
		skill = skill,
		skillName = skillName,
		skillText = skillText,
		tapHand = tapHand,
		meter = meter,
		marker = marker,
		tapText = tapText,
		tapScale = tapScale,
		title = title,
		zone = zone,
		zonePop = zonePop,
		depth = depth,
		extra = extra,
		big = big,
		bigHolder = big.Parent :: Frame,
		bigPop = bigPop,
		luck = luck,
		luckHolder = luckHolder,
		flows = flows,
		cover = cover,
	}
end

-- Двойник: копия своего персонажа с удочкой, стоит в общей точке. Без скриптов, закреплён.
local function makeDouble(character: Model, rodTier: number): Model?
	local was = character.Archivable
	character.Archivable = true
	local copy = character:Clone()
	character.Archivable = was
	local root = copy:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		copy:Destroy()
		return nil
	end
	for _, inst in copy:GetDescendants() do
		if
			inst:IsA("BaseScript")
			or inst:IsA("Sound")
			or inst:IsA("BillboardGui")
			or inst.Name == "CarriedFish"
		then
			inst:Destroy()
		elseif inst:IsA("BasePart") then
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
			inst.LocalTransparencyModifier = 0
		end
	end
	local humanoid = copy:FindFirstChildOfClass("Humanoid")
	local hip = 3
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.EvaluateStateMachine = false
		hip = humanoid.HipHeight + root.Size.Y / 2
		if humanoid.RigType == Enum.HumanoidRigType.R6 then
			hip = 3
		end
	end
	copy.Name = "CastDouble"
	-- Удочка из-за спины уже в руке: её достаёт client/Flourish.
	local spare = copy:FindFirstChild("BackRod")
	if spare then
		spare:Destroy()
	end
	RodModel.hold(copy, rodTier, true) -- гибкая удочка из звеньев нужна только здесь
	root.Anchored = true
	local at = STAND + Vector3.new(0, hip, 0)
	copy:PivotTo(CFrame.lookAt(at, at + Vector3.zAxis) * root.CFrame:ToObjectSpace(copy:GetPivot()))
	copy.Parent = workspace
	return copy
end

local function tipOf(double: Model?): Attachment?
	local rod = if double then double:FindFirstChild("HeldRod") else nil
	local tip = if rod then rod:FindFirstChild("RodTip", true) else nil
	return if tip and tip:IsA("Attachment") then tip else nil
end

function Cast.start()
	-- Рисунок шкалы нужен с первого кадра: пока он грузится, она чёрная.
	task.spawn(function()
		local list = {}
		for _, band in BANDS do
			table.insert(list, Ui.new("ImageLabel", { Image = band.image }))
		end
		game:GetService("ContentProvider"):PreloadAsync(list)
		GiftCatch.warm()
	end)
	ScreenFx.bind()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local function remote(name: string): RemoteEvent
		return remotes:WaitForChild(name) :: RemoteEvent
	end
	local CastStart, CastBegin = remote("CastStart"), remote("CastBegin")
	local CastTap, CastResult = remote("CastTap"), remote("CastResult")
	local CastFinish, CastCancel = remote("CastFinish"), remote("CastCancel")
	local CastHaul, CastGift = remote("CastHaul"), remote("CastGift")

	local gui = Ui.screen("Cast", 10)
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	local ui = buildUi(gui)

	local whoosh = sound("swoosh.wav", 0.7, 0.8)
	local plunge = sound("impact_water.mp3", 0.9, 0.85)
	local ping = sound("electronicpingshort.wav", 0.6, 1)
	local boom = sound("bass.wav", 0.8, 0.9)
	-- Трюки с удочкой повторяются по кругу, поэтому тише.
	local flick, thud = sound("swoosh.wav", 0.4, 1.15), sound("bass.wav", 0.4, 1.7)
	local pulse = sound("clickfast.wav", 0.35, 0.7)

	-- Состояние ----------------------------------------------------------------------------

	local token = 0 -- номер катсцены: новый номер останавливает старую
	local running = false
	-- Подводный мир готовится заранее, пока игрок ещё идёт к пирсу; открылся новый биом — и он тоже.
	task.spawn(function()
		task.wait(6)
		local ready = 0
		while true do
			local best = tonumber(player:GetAttribute("BestZone")) or 1
			local reach = math.min(best + 1, #Config.Zones)
			if reach > ready and not running then
				ready = reach
				DiveScene.warm(reach)
			end
			task.wait(5)
		end
	end)
	local armed = true
	local askedAt = -10
	local tapped: (() -> ())? = nil -- что делает тап прямо сейчас
	local result: Types.CatchResult? = nil
	local extra: any = nil
	local haul: Types.HaulResult? = nil
	local castId = -1

	local double: Model? = nil
	local lure: Lure.Lure? = nil
	local nest: DiveScene.Nest? = nil
	local line: Beam? = nil
	local roll: DiceScene.Scene? = nil
	local sky: Attachment? = nil
	local view: ((dt: number) -> ())? = nil -- кадр текущей сцены: крючок и камера
	local effects: CastFx.Fx? = nil -- красота заброса
	local gifts: GiftCatch.Catch? = nil -- подарки, которые сейчас летят навстречу

	local function fade(target: GuiObject, value: number, seconds: number)
		TweenService:Create(target, TweenInfo.new(seconds), { BackgroundTransparency = value })
			:Play()
	end

	-- y — высота надписи на экране, если середину закрывать нельзя.
	local function shout(text: string, color: Color3, seconds: number, y: number?)
		ui.bigHolder.Position = UDim2.fromScale(0.5, y or 0.43)
		ui.big.Text = text
		ui.big.TextColor3 = color
		ui.big.Visible = true
		ui.bigPop.Scale = 0.4
		TweenService:Create(ui.bigPop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
		local mine = token
		task.delay(seconds, function()
			if mine == token and ui.big.Text == text then
				ui.big.Visible = false
			end
		end)
	end

	-- Другие игроки и свой настоящий персонаж не видны, пока идёт катсцена. Детали каждого
	-- запоминаем и собираем заново, только когда у персонажа что-то появилось.
	type Veiled = { parts: { any }, stale: boolean, links: { RBXScriptConnection } }
	local veiled: { [Model]: Veiled } = {}
	local refit: () -> () = function() end -- погасить свет новых удочек (dim ниже)
	local function veil(amount: number)
		for _, other in Players:GetPlayers() do
			local character = other.Character
			if not character then
				continue
			end
			local entry = veiled[character]
			if not entry then
				local fresh: Veiled = { parts = {}, stale = true, links = {} }
				entry = fresh
				veiled[character] = fresh
				for _, signal in { character.DescendantAdded, character.DescendantRemoving } do
					table.insert(
						fresh.links,
						signal:Connect(function()
							fresh.stale = true
						end)
					)
				end
			end
			if entry.stale or amount == 0 then -- в конце вернуть и таблички
				entry.stale = false
				table.clear(entry.parts)
				for _, inst in character:GetDescendants() do
					if inst:IsA("BasePart") or inst:IsA("Decal") then
						table.insert(entry.parts, inst)
					elseif inst:IsA("BillboardGui") then
						inst.Enabled = amount == 0
					end
				end
				if amount > 0 then
					refit()
				end
			end
			for _, inst in entry.parts do
				inst.LocalTransparencyModifier = amount
			end
			local humanoid = character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				humanoid.DisplayDistanceType = if amount == 0
					then Enum.HumanoidDisplayDistanceType.Viewer
					else Enum.HumanoidDisplayDistanceType.None
			end
		end
		if amount == 0 then
			for _, entry in veiled do
				for _, link in entry.links do
					link:Disconnect()
				end
			end
			table.clear(veiled)
		end
	end

	local function bars(size: number, seconds: number)
		for _, frame in { ui.top, ui.bottom } do
			TweenService:Create(frame, TweenInfo.new(seconds), { Size = barSize(size) }):Play()
		end
	end

	-- Свет и искры чужих удочек: veil прячет детали, а это — нет. Зовётся после makeDouble,
	-- чтобы двойник достался со светом.
	local dimmed: { any } = {}
	local dimAt = 0
	local function dim()
		AquariumSwim.veiled = true
		for _, other in Players:GetPlayers() do
			for _, name in { "HeldRod", "BackRod" } do -- в руке и за спиной (Controllers/Gear)
				local rod = if other.Character then other.Character:FindFirstChild(name) else nil
				if not rod then
					continue
				end
				for _, inst in rod:GetDescendants() do
					if
						inst:IsA("PointLight")
						or inst:IsA("ParticleEmitter")
						or inst:IsA("Trail")
					then
						if inst.Enabled then
							inst.Enabled = false
							table.insert(dimmed, inst)
						end
					end
				end
			end
		end
	end

	refit = dim

	local function open()
		running = true
		Cutscene.enter({ gui })
		for _, name in HIDEABLE do
			(ui :: any)[name].Visible = false
		end
		ui.luck.hide()
		ui.luckHolder.Position = LUCK_DICE
		ui.cover.BackgroundTransparency = 1
		gui.Enabled = true
		bars(0.09, 0.4)
	end

	-- Всё вернуть как было. Зовётся и в конце, и при отмене, и если персонаж пересоздан.
	local function close()
		if not running then
			return
		end
		running = false
		token += 1
		view, tapped = nil, nil
		ui.skill.Visible = false
		ui.luck.hide()
		RunService:UnbindFromRenderStep(CAMERA_STEP)
		HaulScene.clear()
		ScreenFx.clear()
		DiveScene.hide()
		if double then
			double:Destroy() -- из Poses.actors его уберёт сам Poses вместе с памятью о позе
			double = nil
		end
		if lure then
			lure.model:Destroy()
			lure = nil
		end
		if gifts then
			gifts.destroy()
			gifts = nil
		end
		if effects then
			effects.destroy()
			effects = nil
		end
		if line then
			line:Destroy()
			line = nil
		end
		if roll then
			roll.destroy()
			roll = nil
		end
		if nest then
			nest.destroy()
			nest = nil
		end
		if sky then
			sky:Destroy()
			sky = nil
		end
		veil(0)
		AquariumSwim.veiled = false
		for _, inst in dimmed do
			inst.Enabled = true
		end
		table.clear(dimmed)
		-- Камера за спиной: персонаж смотрит на вход своего аквариума.
		Cutscene.leave()
		gui.Enabled = false
		armed = false
	end

	-- Затемнение → сервер ставит персонажа у его аквариума → показать мир.
	local function leave(mine: number, notify: RemoteEvent)
		ui.cover.BackgroundColor3 = Color3.new()
		fade(ui.cover, 0, 0.22)
		task.wait(0.24)
		notify:FireServer(castId)
		local from = os.clock()
		while player:GetAttribute("Casting") and os.clock() - from < 4 do
			task.wait()
		end
		task.wait(0.08) -- новое место персонажа приходит чуть позже атрибута
		if mine ~= token then
			return
		end
		close()
		gui.Enabled = true
		for _, name in HIDEABLE do
			(ui :: any)[name].Visible = false
		end
		ui.top.Size, ui.bottom.Size = barSize(0), barSize(0)
		fade(ui.cover, 1, 0.3)
		task.delay(0.32, function()
			if not running then
				gui.Enabled = false
			end
		end)
	end

	-- Сцены --------------------------------------------------------------------------------

	local function camTo(goal: CFrame, dt: number, speed: number)
		local camera = workspace.CurrentCamera
		camera.CFrame = camera.CFrame:Lerp(goal, 1 - math.exp(-speed * dt))
	end

	local function play(mine: number, id: number, phase: number)
		local function alive(): boolean
			return mine == token
		end
		local camera = workspace.CurrentCamera
		local character = player.Character
		local hookTier = tonumber(player:GetAttribute("RodEquipped")) or 1
		local copy = if character then makeDouble(character, hookTier) else nil
		if not copy then
			CastCancel:FireServer(id)
			close()
			return
		end
		double = copy
		dim()
		-- Рыбак двигается всем телом (CastPose), у старого R6 — простые позы.
		local body = CastPose.new()
		local whole = BodyRig.of(copy) ~= nil
		local copyRoot = copy:FindFirstChild("HumanoidRootPart") :: BasePart
		Poses.bodies[copy] = body
		local steering = true -- удочку ведёт стойка; у пирса — HaulScene
		local function act(name: string)
			Poses.actors[copy] = name
			CastPose.set(body, name)
		end
		act("hold")
		-- Поплавок этой удочки: виден уже на прицеле, качается на леске.
		local hook = Lure.build(hookTier, workspace)
		lure = hook
		local core = hook.core
		local tip = tipOf(copy)
		local rod = RodBend.new(copy:FindFirstChild("HeldRod"))
		if rod then
			rod.follow = 45 -- кисти держат удочку сами, отставать ей нельзя
		end
		local function tug(power: number)
			Poses.tugs[copy] = os.clock()
			CastPose.tug(body, power)
		end
		local cord = Ui.new("Beam", {
			Attachment0 = tip,
			Attachment1 = core:FindFirstChild("LineEnd"),
			Width0 = 0.07,
			Width1 = 0.07,
			FaceCamera = true,
			Segments = 14,
			CurveSize0 = 0,
			CurveSize1 = 0,
			LightEmission = 0.4,
			Color = ColorSequence.new(Color3.fromRGB(245, 248, 255)),
			Transparency = NumberSequence.new(0.1),
			Parent = core,
		})
		line = cord

		-- Пока ждём тапа, рыбак подбрасывает и крутит удочку (только всем телом: R6 просто ждёт).
		local trick: Flourish.Trick? = nil
		if rod and whole then
			trick = Flourish.new(body, copy, rod, hookTier, {
				toss = function()
					flick:Play()
				end,
				catch = function()
					thud:Play()
					ScreenFx.shake(0.22)
				end,
			}, function(): CFrame
				local torso = BackGear.torso(copy) or copyRoot
				return torso.CFrame * BackGear.rodSlot(torso.Size)
			end)
		end

		local function rodTip(): Vector3
			return if tip then tip.WorldPosition else STAND + Vector3.new(0, 9, 1)
		end

		-- 1. Прицел: камера спереди, со стороны моря, персонаж посередине. Удочка ждёт тапа
		-- сколько угодно; зашёл случайно — CANCEL в углу.
		local from = os.clock()
		local barAt = from + C.Ready
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 55
		local chest = STAND + Vector3.new(0, 3.4, 0)
		camera.CFrame = CFrame.lookAt(chest + Vector3.new(0, 1.2, 14), chest)
		-- Рядом с камерой поплавок поменьше, чтобы не был с голову игрока.
		local NEAR = 0.46
		hook.claws(0, 1)
		ui.strengthText.Text = Format.big(tonumber(player:GetAttribute("Strength")) or 0)
		ui.strength.Visible = true
		ui.cancel.Visible = true
		-- Способность удочки: что она сделает в этом забросе.
		local skill = Fishing.rod(tonumber(player:GetAttribute("RodEquipped")) or 1).skill
		ui.skillName.Text, ui.skillText.Text = skill.name, skill.text
		ui.skill.Visible = true
		-- Серия на кону: сколько PERFECT подряд уже есть и какой икс даст следующий.
		local streak = tonumber(player:GetAttribute("Streak")) or 0
		if streak > 0 then
			ui.streakText.Text = string.format(
				"STREAK %d   NEXT ×%.4g",
				streak,
				Fishing.streakMultiplier(streak + (skill.streak or 1))
			)
			ui.streak.Visible = true
		end
		local charmKind = string.match(tostring(player:GetAttribute("Charms") or ""), '"(%a+)"')
		if charmKind and Config.Dice.Kinds[charmKind] then
			local icon = ui.charm:FindFirstChild("Icon")
			if icon and icon:IsA("ImageLabel") then
				local fresh = Ui.icon("die_" .. charmKind, {})
				icon.ImageRectOffset = fresh.ImageRectOffset
				fresh:Destroy()
			end
			ui.charm.Visible = true
		end
		-- Тряска ложится поверх чистого кадра. Иначе следующий кадр плывёт от уже сдвинутого, и на
		-- быстрых экранах трясёт сильнее.
		local clean, shaken = camera.CFrame, camera.CFrame
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function(dt)
			-- Если камеру кто-то вернул игроку, сцена забирает её обратно: вдвоём они дерутся.
			camera.CameraType = Enum.CameraType.Scriptable
			if camera.CFrame:FuzzyEq(shaken, 1e-4) then
				camera.CFrame = clean
			end
			veil(1)
			-- Кто-то мог зайти или сменить удочку, пока мы целимся.
			if os.clock() - dimAt > 1 then
				dimAt = os.clock()
				dim()
			end
			CastPose.step(body, dt)
			if trick then
				if not alive() then
					trick.stop() -- нажал CANCEL: за чёрным экраном трюков быть не должно
				end
				trick.step(dt)
			end
			if rod then
				if steering and whole then
					rod.aim = copyRoot.CFrame:VectorToWorldSpace(CastPose.rod(body))
				end
				rod.step(dt)
				local now = rod.direction
				body.aim = if now then copyRoot.CFrame:VectorToObjectSpace(now) else nil
			end
			local frame = view
			if frame then
				frame(dt)
			end
			clean = camera.CFrame
			shaken = clean * ScreenFx.offset(dt)
			camera.CFrame = shaken
		end)
		ui.meter.Visible = true
		ui.tapText.Visible = true
		ui.catcher.Visible = true
		local tapAt: number? = nil
		tapped = function()
			if tapAt or os.clock() < barAt then
				return
			end
			local t = os.clock() - barAt
			tapAt = t
			tapped = nil
			CastTap:FireServer(id, t)
			ping.PlaybackSpeed = 0.8 + Fishing.barPhase(phase + t, skill.meter) * 0.8
			ping:Play()
			ui.tapText.Visible = false
			ui.cancel.Visible = false
			if trick then
				trick.stop()
			end
		end
		local markAt = 0 -- высота маркера на полосе
		local markGoal: number? = nil
		view = function(dt: number)
			local t = math.max(0, os.clock() - barAt)
			if markGoal then
				markAt += (markGoal - markAt) * (1 - math.exp(-14 * dt))
			else
				markAt = Fishing.barPhase(phase + (tapAt or t), skill.meter)
			end
			ui.marker.Position = UDim2.fromScale(0.5, 1 - markAt)
			for _, flow in ui.flows do
				flow.image.Position = UDim2.fromOffset(0, -(t * 16 % flow.tile))
			end
			ui.tapScale.Scale = 1 + 0.06 * math.sin(t * 7)
			ui.tapHand.Rotation = -10 + 12 * math.sin(t * 7)
			hook.hang(rodTip(), if trick and trick.short then 0.7 else 3.5, NEAR, dt)
			-- Камера медленно ходит полукругом: ждать не скучно. Удочка взлетела — опускается и
			-- смотрит за ней вверх.
			local a = math.sin(t * 0.35) * 0.35
			local eye = chest
				+ Vector3.new(math.sin(a) * 12.5, 1 + math.sin(t * 0.5) * 0.5, math.cos(a) * 12.5)
			local target = chest + Vector3.new(0.6, 0.5, 0)
			if trick then
				local up = trick.watch
				eye += Vector3.new(0, -2.6, -1.2) * up
				target = target:Lerp(trick.focus, 0.62 * up)
			end
			camTo(CFrame.lookAt(eye, target), dt, 5 + 4 * (if trick then trick.watch else 0))
		end
		while alive() and not result do
			task.wait()
		end
		if not alive() then
			return
		end
		tapped = nil
		if trick then
			trick.stop()
		end
		local caught = result :: Types.CatchResult
		task.spawn(DiveScene.prepare, caught.zone)
		local more = extra
		ui.cancel.Visible = false
		ui.tapText.Visible = false
		ui.catcher.Visible = false
		local mark = TIMING[caught.timing] or TIMING.good
		if caught.timing == "perfect" and Fishing.timing(markAt) ~= "perfect" then
			-- Первый заброс в жизни сервер всегда считает PERFECT: маркер доезжает туда же.
			markGoal = (C.Perfect + 1) / 2
			task.wait(0.35)
			if not alive() then
				return
			end
		end
		shout(mark.text, mark.color, 0.75)
		if caught.timing ~= "good" then
			local best = caught.timing == "perfect"
			boom.PlaybackSpeed = 1.1
			boom:Play()
			ScreenFx.flash(mark.color, if best then 0.55 else 0.25, 0.45)
			ScreenFx.shake(if best then 1.1 else 0.4)
		end

		-- 2. Кубики удачи удочки вылетают, останавливаются и перемножаются; за точный тап к ним
		-- прилетает ещё один от шкалы.
		act("charge")
		if rod then
			rod.kick(12)
		end
		ui.meter.Visible = false
		ui.strength.Visible = false
		ui.streak.Visible = false
		ui.charm.Visible = false
		ui.skill.Visible = false
		whoosh:Play()
		local dice: { Types.Die } = more.dice
		local lucky = Ui.WHITE
		local rolled = DiceScene.new(
			workspace,
			dice,
			C.BonusDie[caught.timing] ~= nil,
			rodTip,
			chest + Vector3.new(0, 2.95, 4.5),
			{
				landed = function(i: number, product: number, at: Vector3)
					ui.big.Visible = false
					local kind = dice[i].kind
					local spot = camera:WorldToViewportPoint(at)
					ui.luck.add(
						dice[i].value,
						product,
						if kind == "gray" then Ui.WHITE else Config.Dice.Kinds[kind].color,
						spot
					)
					ping.PlaybackSpeed = DiceScene.Pitch[kind] + i * 0.07
					ping:Play()
				end,
				struck = function(i: number, product: number, at: Vector3)
					local die = dice[i]
					ui.luck.add(
						die.value,
						product,
						Config.Dice.Kinds[die.kind].color,
						(camera:WorldToViewportPoint(at))
					)
					shout("⚡ LIGHTNING! ⚡", Color3.fromRGB(150, 235, 255), 0.6)
					boom.PlaybackSpeed = 1.6
					boom:Play()
				end,
				matched = function(count: number, total: number)
					local info = Config.Dice.Combo[math.min(count, 6)]
					ui.luck.combo(info.name, info.times, total)
					boom.PlaybackSpeed = 1.25 - count * 0.05
					boom:Play()
				end,
				summed = function()
					boom.PlaybackSpeed = 1
					boom:Play()
					local rare = if more.sure
						then 1
						else Fishing.rareChance(
							tonumber(more.luck) or 1,
							tonumber(more.bonus) or 1
						)
					ui.luck.final(
						tonumber(more.luck) or 1,
						lucky,
						string.format("RARE OR BETTER  %d%%", math.floor(rare * 100 + 0.5))
					)
				end,
			}
		)
		roll = rolled
		lucky = rolled.color:Lerp(Ui.WHITE, 0.15)
		view = function(dt: number)
			hook.hang(rodTip(), 2.6, NEAR, dt)
			rolled.step(camera)
			camTo(
				CFrame.lookAt(chest + Vector3.new(0, 1.3, 11.5), chest + Vector3.new(0, 2, 0)),
				dt,
				9
			)
		end
		task.wait(Fishing.rollTime(dice))
		if not alive() then
			return
		end
		rolled.finish()
		rolled.destroy()
		roll = nil
		-- Удача уходит в крючок: он летит в воду с её искрами.
		local charm = Ui.new("ParticleEmitter", {
			Texture = "rbxasset://textures/particles/sparkles_main.dds",
			Color = ColorSequence.new(rolled.color:Lerp(Ui.WHITE, 0.3), rolled.color),
			LightEmission = 0.6,
			LightInfluence = 0,
			Rate = 45,
			Lifetime = NumberRange.new(0.3, 0.6),
			Speed = NumberRange.new(1, 3),
			SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(0.32, 0),
			Parent = core,
		})

		-- 3. Замах: шаг, вес назад, удочка далеко за спиной. Сила собирается на кончике, камера снизу,
		-- со стороны моря, наезжает на рыбака.
		act("wind")
		ui.luck.hide()
		if rod then
			rod.kick(9)
		end
		local glow = rolled.color
		local _, vivid = glow:ToHSV()
		if vivid < 0.25 then
			glow = RodModel.palette(hookTier).glow
		end
		local fancy = CastFx.new({
			color = glow,
			power = if caught.timing == "perfect"
				then 1
				elseif caught.timing == "great" then 0.8
				else 0.6,
			stand = STAND,
			tip = rodTip,
			grip = function()
				return copyRoot.Position + Vector3.new(0, 1, 0)
			end,
		})
		effects = fancy
		local SIDE = Vector3.new(11, 1.2, 4.5)
		local windAt = os.clock()
		ScreenFx.darken(0.55, glow, C.WindUp)
		view = function(dt: number)
			local t = math.min((os.clock() - windAt) / C.WindUp, 1)
			hook.hang(rodTip(), 2.2, NEAR, dt)
			fancy.charge(t)
			local eye = chest + SIDE:Lerp(Vector3.new(6.6, -1.7, 6.4), smooth(t * 1.15))
			camTo(
				CFrame.lookAt(eye, chest + Vector3.new(0, 1.2 + 0.7 * t, 0.4 - 1.6 * t))
					* CFrame.Angles(0, 0, -0.09 * t),
				dt,
				5 + 5 * t
			)
			-- Взгляд сужается: сейчас ударит.
			camera.FieldOfView += (62 - 12 * t - camera.FieldOfView) * (1 - math.exp(-7 * dt))
		end
		task.wait(C.WindUp)
		if not alive() then
			return
		end

		-- 4. Бросок: хлёсткий шаг вперёд, поплавок срывается с кончика кометой, камера догоняет его
		-- и летит за ним до самой воды.
		act("throw")
		if rod then
			rod.kick(-24) -- хлыст: удочка отгибается назад и распрямляется
		end
		fancy.release()
		ScreenFx.darken(0, glow, 0.25)
		if ScreenFx.spaced() then
			ScreenFx.flash(glow:Lerp(Ui.WHITE, 0.5), 0.4, 0.3)
		end
		whoosh:Play()
		ScreenFx.shake(0.8)
		local LET = 0.13 -- доля полёта, когда поплавок ещё на удочке
		local start: Vector3? = nil -- оттуда, где он сорвался
		local hung = HOVER
		local flyAt = os.clock()
		local glinted = false
		view = function(dt: number)
			local t = math.clamp((os.clock() - flyAt) / C.Flight, 0, 1)
			local b = smooth((t - 0.17) / 0.2)
			if t < LET then
				hook.hang(rodTip(), 1.6, NEAR, dt)
				hung = core.Position
				fancy.fly(hung, 0, dt)
			else
				if not start then
					start = core.Position
					hook.lit(true, true)
				end
				local w = (t - LET) / (1 - LET)
				local u = 1 - (1 - w) ^ 1.7 -- быстро вылетает и тормозит у воды
				hung = (start :: Vector3):Lerp(HOVER, u)
					+ Vector3.new(0, math.sin(u * math.pi) * 9, 0)
				hook.place(
					CFrame.new(hung) * CFrame.Angles(-u * math.pi * 4, u * math.pi * 2, 0),
					NEAR + (1 - NEAR) * u
				)
				fancy.fly(hung, u, dt)
				if t > 0.5 then
					act("watch")
				end
				if w > 0.9 and not glinted then
					glinted = true
					fancy.glint(HOVER)
				end
			end
			local side = CFrame.lookAt(chest + SIDE, chest + Vector3.new(0, 1.4, 2.4))
			local sway = math.sin(t * 5) * (1 - t)
			local chase = CFrame.lookAt(
				hung + Vector3.new(1.6 * (1 - t) + 3 * sway, 2.6 + t, -9 - 2 * t),
				hung + Vector3.new(0, -0.5, 6)
			) * CFrame.Angles(0, 0, 0.2 * sway)
			camTo(side:Lerp(chase, b), dt, 9 + 13 * t)
			-- Рывок: угол обзора распахивается и плавно возвращается.
			local wide = math.clamp((t - 0.06) / 0.94, 0, 1)
			camera.FieldOfView = 58 + 36 * math.sin(math.sqrt(wide) * math.pi)
		end
		task.wait(C.Flight)
		if not alive() then
			return
		end

		-- 5. Нырок: поплавок бьёт в воду, встаёт столб брызг и света.
		local dropAt = os.clock()
		local dropped = hung
		local hit = false
		view = function(dt: number)
			local t = (os.clock() - dropAt) / 0.26
			local at = dropped:Lerp(LAND - Vector3.new(0, 2, 0), math.min(t * t, 1))
			hook.place(CFrame.new(at), 1)
			if not hit then
				fancy.fly(at, 1, dt)
			end
			-- После удара камера чуть отлетает: столб виден целиком.
			local back = if hit then 6 else 0
			local level = math.max(at.Y, 0)
			camTo(
				CFrame.lookAt(
					Vector3.new(at.X, level + 4.5 + back * 0.3, at.Z - 10 - back),
					Vector3.new(at.X, level + back * 0.8, at.Z + 3)
				),
				dt,
				10
			)
			camera.FieldOfView += (66 - camera.FieldOfView) * (1 - math.exp(-9 * dt))
		end
		task.wait(0.22)
		if not alive() then
			return
		end
		hit = true
		fancy.land(LAND)
		plunge:Play()
		ScreenFx.shake(1.2)
		task.wait(0.34)
		if not alive() then
			return
		end
		ui.cover.BackgroundColor3 = Color3.fromRGB(214, 244, 255)
		fade(ui.cover, 0, 0.16)
		task.wait(0.2)
		if not alive() then
			return
		end
		fancy.destroy()
		effects = nil

		-- 6. Погружение.
		charm:Destroy()
		act("haul")
		DiveScene.show()
		local anchor = Ui.new("Attachment", { Parent = workspace.Terrain })
		anchor.WorldPosition = DiveScene.Origin + Vector3.new(0, 90, 6)
		sky = anchor
		cord.Attachment0 = anchor
		-- Яйцо уже лежит в гнезде на дне: к концу спуска оно выплывает снизу, и видно, за чем
		-- опускается крючок.
		local home = DiveScene.nest(caught.zone)
		nest = home
		local egg = Egg.build(hook.model, caught.zone)
		local EGG = 1.2
		local tall = egg.height * EGG
		local GROUND = -13.5
		local ground = -120
		local eggTurn = 0
		local function putNest()
			home.place(ground)
			egg.place(
				CFrame.new(DiveScene.Origin + Vector3.new(0, ground + tall / 2 - 0.5, 0))
					* CFrame.Angles(0, eggTurn, math.sin(os.clock() * 1.7) * 0.05),
				EGG
			)
		end
		local dived = 0 -- сколько секунд спускаемся
		local diveTime = tonumber(more.diveTime) or Fishing.diveTime(caught.zone)
		local shown = 0
		local settle = 0 -- 0 — летим, 1 — висим на месте
		local zoneNow = 1
		local function name(zone: number)
			shown = zone
			local info = Config.Zones[zone]
			ui.zone.Text = string.upper(info.name)
			ui.zone.TextColor3 = info.water:Lerp(Ui.WHITE, 0.62)
			ui.zonePop.Scale = 1.5
			TweenService
				:Create(ui.zonePop, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
		end
		local function flash()
			if not ScreenFx.spaced() then
				return
			end
			ui.cover.BackgroundTransparency = 0.3
			fade(ui.cover, 1, 0.4)
		end
		local function enter(zone: number)
			name(zone)
			local below = Config.Zones[zone + 1]
			ui.extra.Text = if below
				then "NEXT: " .. string.upper(below.name) .. " · " .. Format.meters(below.depth)
				else "BELOW: " .. Config.BelowOcean .. "  ???"
			pulse:Play()
			if zone > 1 then
				DiveScene.cross(zone)
				flash()
			end
		end
		enter(1)
		ui.title.Visible = true
		-- Удача с кубиков едет вместе с крючком: каждый пойманный подарок её умножает.
		local plan: Types.GiftPlan = more.gifts
		local fate = tonumber(more.luck) or 1
		local function chance(): string
			local rare = if more.sure
				then 1
				else Fishing.rareChance(fate, tonumber(more.bonus) or 1)
			return string.format("RARE OR BETTER  %d%%", math.floor(rare * 100 + 0.5))
		end
		ui.luckHolder.Position = LUCK_DIVE
		ui.luck.final(fate, lucky, chance())
		local falling = GiftCatch.new(gui, "dive", plan.dive, plan, function(index, times, spot)
			CastGift:FireServer(id, "dive", index)
			fate *= times
			ui.luck.gift(times, fate, Color3.fromRGB(236, 176, 255), spot, chance())
		end)
		gifts = falling
		tapped = falling.tap
		camera.CFrame = CFrame.lookAt(DiveScene.Origin + Vector3.new(0, 14, 36), DiveScene.Origin)
		view = function(dt: number)
			dived = math.min(dived + math.min(dt, 0.1), diveTime)
			local t = dived
			local u, rush = Fishing.rush(t / diveTime, caught.zone)
			local depth = if u >= 1 then caught.depth else Fishing.depthAt(caught.depth, u)
			ui.depth.Text = "▼ " .. Format.meters(depth)
			zoneNow = math.min(Fishing.zoneFor(depth), caught.zone)
			if zoneNow ~= shown then
				enter(zoneNow)
			end
			settle = smooth((t - diveTime + 1.2) / 1.2)
			if t > diveTime - 0.8 then
				ui.luck.hide() -- последний подарок влился, дальше на экране гнездо и яйцо
			end
			DiveScene.step(dt, (45 + 29 * rush) * smooth(t / 0.4) * (1 - settle), zoneNow, t)
			ground = -120 + (GROUND + 120) * smooth((t - diveTime + 1.7) / 1.7)
			eggTurn += dt * 0.5
			putNest()
			DiveScene.mood(zoneNow, 1 - math.exp(-5 * dt))
			local sway = Vector3.new(math.sin(t * 1.7) * 1.4, math.sin(t * 2.3) * 0.7, 0)
			local at = DiveScene.Origin + sway * (1 - settle * 0.6)
			hook.place(CFrame.new(at) * CFrame.Angles(
				0,
				math.pi + math.sin(t * 1.4) * 0.9 * (1 - settle), -- лицом к камере
				math.sin(t * 3) * 0.2
			), 1.9 - 0.9 * settle) -- издалека крупнее, у яйца — под его размер
			local shake = (1 - settle) * 0.16
			local eye = DiveScene.Origin
				+ Vector3.new(math.sin(t * 0.6) * 5, 5 - 4 * settle, 34 - 7 * settle)
				+ Vector3.new(math.noise(t * 9, 1), math.noise(t * 9, 5), 0) * shake
			camTo(CFrame.lookAt(eye, DiveScene.Origin + Vector3.new(0, -5.5 * settle, 0)), dt, 6)
			-- Рывок в начале: угол обзора шире, к дну сужается.
			camera.FieldOfView = 70 + math.min(rush, 9) * smooth(t / 0.4) - 15 * settle
			falling.step(t, at)
		end
		ui.catcher.Visible = true
		fade(ui.cover, 1, 0.35)
		while alive() and dived < diveTime do
			task.wait()
		end
		if not alive() then
			return
		end
		tapped = nil
		falling.destroy()
		gifts = nil
		ui.luck.hide()
		if more.newZone and caught.zone > 1 then
			ping.PlaybackSpeed = 1.3
			ping:Play()
			ui.extra.Text = ""
			shout("NEW BIOME!", Ui.ACCENT, 0.75, 0.83) -- внизу: над яйцом уже когти
			ScreenFx.confetti(60)
			ScreenFx.flash(Ui.ACCENT, 0.4, 0.5)
		end

		-- 7. Поклёвка: когти раскрываются, поплавок опускается на яйцо, хвать — и вырывает его
		-- из гнезда. Что внутри, пока не видно.
		-- Погружение закончилось: биом, свет и глубина — конечные, даже если последний кадр не успел.
		zoneNow = caught.zone
		if shown ~= zoneNow then
			enter(zoneNow)
		end
		ui.depth.Text = "▼ " .. Format.meters(caught.depth)
		ground = GROUND
		local fromAt = core.Position
		local eggAt = DiveScene.Origin + Vector3.new(0, GROUND + tall / 2 - 0.5, 0)
		local above = eggAt + Vector3.new(0, tall / 2 + Lure.Seat, 0)
		-- Крючок на месте: сервер считает деньги, ответ нужен к первому иксу.
		CastHaul:FireServer(id)
		local grabAt = os.clock()
		local side = Vector3.new(6, -1.5, 21)
		local OPENING, SNAP, HOLD = 0.62, 0.16, 0.5
		local eggNow = eggAt
		view = function(dt: number)
			local t = os.clock() - grabAt
			local eye = DiveScene.Origin + side
			DiveScene.mood(zoneNow, 1 - math.exp(-5 * dt))
			if t < OPENING + SNAP then
				DiveScene.step(dt, 0, zoneNow, diveTime + t)
				local k = smooth(t / OPENING)
				local down = math.clamp((t - OPENING) / SNAP, 0, 1)
				local at = fromAt:Lerp(above + Vector3.new(0, 2.2, 0), k)
					- Vector3.new(0, 2.2 * down * down, 0)
				-- Сначала раскрыты до предела, в самый низ — захлопываются.
				local spread = k * (1 - down)
					+ (Lure.Grip - Lure.Closed) / (Lure.Open - Lure.Closed) * down
				hook.claws(spread, 1 + (Lure.Reach - 1) * k)
				hook.place(CFrame.new(at) * CFrame.Angles(0, math.pi, 0), 1)
				putNest()
				camTo(CFrame.lookAt(eye, eggAt + Vector3.new(0, 4.6, 0)), dt, 5)
				camera.FieldOfView += (52 - camera.FieldOfView) * (1 - math.exp(-5 * dt))
				return
			end
			-- Держит и дрожит: сейчас рванёт.
			local held = t - OPENING - SNAP
			DiveScene.step(dt, 0, zoneNow, diveTime + t)
			local tremble = Vector3.new(math.noise(t * 26, 3), math.noise(t * 26, 8), 0) * 0.35
			local lift = 0.6 * smooth(held / HOLD)
			local squash = math.exp(-9 * held) * math.cos(held * 24) * 0.1
			eggNow = eggAt + Vector3.new(0, lift, 0) + tremble
			local tilt = math.sin(t * 17) * 0.05
			egg.place(CFrame.new(eggNow) * CFrame.Angles(0, eggTurn, tilt), EGG * (1 - squash))
			-- Яйцо круглое: поплавок держит его, оставаясь лицом к камере.
			hook.grip(
				CFrame.new(eggNow) * CFrame.Angles(0, math.pi, tilt),
				egg.height,
				EGG * (1 - squash)
			)
			home.place(ground)
			camTo(
				CFrame.lookAt(eye + Vector3.new(0, lift * 0.5, 0), eggNow + Vector3.new(0, 3.6, 0)),
				dt,
				8
			)
			camera.FieldOfView += (52 - camera.FieldOfView) * (1 - math.exp(-6 * dt))
		end
		pulse:Play()
		task.wait(OPENING + SNAP)
		if not alive() then
			return
		end
		home.puff()
		ScreenFx.shake(1)
		ScreenFx.flash(RodModel.palette(hookTier).glow, 0.3, 0.35)
		boom.PlaybackSpeed = 1.15
		boom:Play()
		ui.extra.Text = "LUCK ×" .. Format.big(fate)
		shout("GOTCHA!", Ui.ACCENT, HOLD, 0.83)
		tug(0.8)
		task.wait(HOLD)
		local waited = os.clock()
		while alive() and not haul and os.clock() - waited < 2 do
			task.wait()
		end
		if not alive() then
			return
		end
		local paid = haul
		if not paid then
			leave(mine, CastFinish) -- сервер промолчал: улов уже в профиле, просто возвращаемся
			return
		end
		-- С пойманными подарками удача больше: в яйце может быть рыба лучше, чем до спуска.
		caught = result :: Types.CatchResult

		-- 8. Наверх сквозь все биомы: первый икс вылетает в тот миг, как яйцо сорвали с места.
		whoosh:Play()
		home.puff()
		ui.big.Visible = false
		local score = HaulScene.begin(gui, caught, paid)
		score.step(eggNow + Vector3.new(0, tall / 2, 0), egg)
		if rod then
			rod.goal = 0.95
			rod.kick(8)
		end
		local rising = GiftCatch.new(gui, "rise", plan.rise, plan, function(index, times, spot)
			CastGift:FireServer(id, "rise", index)
			score.gift(times, spot)
		end)
		gifts = rising
		tapped = rising.tap
		ui.extra.Text = if caught.zone > 1
			then "NEXT: " .. string.upper(Config.Zones[caught.zone - 1].name)
			else "ALMOST THERE!"
		ClimbScene.play({
			egg = egg,
			size = EGG,
			turn = eggTurn,
			hook = hook,
			nest = home,
			ground = ground,
			from = eggNow,
			zone = caught.zone,
			depth = caught.depth,
			seconds = tonumber(more.riseTime) or Fishing.riseTime(caught.zone),
			score = score,
			alive = alive,
			view = function(frame)
				view = frame
			end,
			tug = function(power)
				tug(power)
				pulse.PlaybackSpeed = 0.6 + 0.3 * power
				pulse:Play()
				if rod then
					rod.goal = 0.95 + 0.4 * power
					rod.kick(5 + 6 * power)
				end
			end,
			enter = function(zone)
				name(zone)
				ui.extra.Text = if zone > 1
					then "NEXT: " .. string.upper(Config.Zones[zone - 1].name)
					else "ALMOST THERE!"
				flash()
			end,
			meters = function(depth)
				ui.depth.Text = "▲ " .. Format.meters(depth)
			end,
			gifts = rising.step,
		})
		if not alive() then
			return
		end
		tapped = nil
		rising.destroy()
		gifts = nil

		-- 9. Поверхность: последние рывки у пирса, прыжок и вылупление (HaulScene).
		ui.title.Visible = false
		ui.big.Visible = false
		plunge.PlaybackSpeed = 1.3
		plunge:Play()
		ui.catcher.Visible = true
		ui.cover.BackgroundColor3 = Color3.fromRGB(214, 244, 255)
		fade(ui.cover, 0, 0.15)
		task.wait(0.17)
		if not alive() then
			return
		end
		egg.folder:Destroy()
		home.destroy()
		nest = nil
		steering = false
		hook.lit(true, false)
		view = nil
		DiveScene.hide()
		cord.Attachment0 = tip
		anchor:Destroy()
		sky = nil
		fade(ui.cover, 1, 0.3)
		HaulScene.play({
			gui = gui,
			stand = STAND,
			land = LAND,
			hook = hook,
			rod = rod,
			alive = alive,
			view = function(frame)
				view = frame
			end,
			tap = function(action)
				tapped = action
			end,
			pose = function(pose)
				act(pose)
				if pose == "carry" then
					-- Ловит улов двумя руками: удочки в них больше нет.
					cord.Enabled = false
					local held = copy:FindFirstChild("HeldRod")
					for _, inst in if held then held:GetDescendants() else {} do
						if inst:IsA("BasePart") then
							inst.Transparency = 1
						elseif
							inst:IsA("PointLight")
							or inst:IsA("ParticleEmitter")
							or inst:IsA("Trail")
						then
							inst.Enabled = false
						end
					end
				end
			end,
			tug = tug,
			catch = function()
				CastPose.catch(body)
			end,
			cut = function()
				cord.Enabled = false
			end,
		}, caught, more, score)
		if alive() then
			tapped = nil
			leave(mine, CastFinish)
		end
	end

	-- Ввод и сервер ------------------------------------------------------------------------

	local function tap()
		local action = tapped
		if action then
			action()
		end
	end
	ui.catcher.MouseButton1Down:Connect(tap)
	local KEYS =
		{ [Enum.KeyCode.Space] = true, [Enum.KeyCode.E] = true, [Enum.KeyCode.ButtonA] = true }
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if
			running
			and not UserInputService:GetFocusedTextBox() -- печатает в чат, это не тап
			and KEYS[input.KeyCode]
		then
			tap()
		end
	end)
	ui.cancel.Activated:Connect(function()
		if running and not result and ui.cancel.Visible then
			ui.cancel.Visible = false
			tapped = nil
			token += 1 -- катсцена останавливается, дальше только возврат
			view = nil
			leave(token, CastCancel)
		end
	end)

	CastBegin.OnClientEvent:Connect(function(id: any, phase: any)
		if typeof(id) ~= "number" or typeof(phase) ~= "number" then
			return
		end
		if running then
			close()
		end
		token += 1
		castId, result, extra, haul = id, nil, nil, nil
		open()
		task.spawn(play, token, id, phase)
	end)
	CastResult.OnClientEvent:Connect(function(id: any, value: any, more: any)
		if id == castId and typeof(value) == "table" then
			extra = more
			result = value
			-- Рыба известна с тапа, а покажут её секунд через двадцать: качаем её форму сейчас, иначе
			-- из яйца выпрыгивает пустота.
			task.spawn(HaulScene.preload, value)
		end
	end)
	CastHaul.OnClientEvent:Connect(function(id: any, value: any, fish: any, about: any)
		local before = result
		if id ~= castId or typeof(value) ~= "table" or not before then
			return
		end
		-- Кто в яйце на самом деле: подарки по пути вниз могли поднять удачу.
		local final = table.clone(before)
		final.fish, final.oneIn = fish, about.oneIn
		extra.isNew, extra.luck = about.isNew, about.luck
		if fish.id ~= before.fish.id then
			task.spawn(HaulScene.preload, final)
		end
		result = final
		haul = value
	end)
	local full = false -- рюкзак полон, а в руках рыба: бросать рано
	for _, key in { "Bag", "Carrying" } do
		player:GetAttributeChangedSignal(key):Connect(function()
			full = false
		end)
	end
	CastCancel.OnClientEvent:Connect(function(reason: any)
		-- Про полный рюкзак сервер уже сказал сам. Продаст рыбу, не сходя с места, — пробуем снова.
		full = reason == "carry"
	end)
	player.CharacterAdded:Connect(function()
		close()
	end)

	-- Белая линия: зашёл за неё — просим сервер начать. Второй раз — только выйдя обратно.
	RunService.Heartbeat:Connect(function()
		local root = rootOf(player)
		if not root or running then
			return
		end
		local p = root.Position
		local over = p.Z > LINE_Z
			and p.Z < FRONT + 1
			and math.abs(p.X) <= P.BarLength / 2 + 1
			and p.Y > P.DeckHeight
			and p.Y < 14
		if not over then
			if p.Z < LINE_Z - 0.6 then
				armed = true
			end
			return
		end
		if not armed then
			-- Сервер мог промолчать (пауза между забросами): пробуем ещё раз.
			if os.clock() - askedAt > 1.2 and not full then
				armed = true
			end
			return
		end
		armed = false
		askedAt = os.clock()
		CastStart:FireServer()
	end)
end

return Cast
