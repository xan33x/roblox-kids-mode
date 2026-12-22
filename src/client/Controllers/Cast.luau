--!strict
-- Катсцена заброса. Игрок зашёл за белую линию на пирсе в любом месте — и дальше всё само:
--   замах из общей точки в середине пирса → камера летит за крючком → у воды время замедляется,
--   скилл-тест на вертикальной полосе (TAP!) → нырок → погружение сквозь биомы со счётчиком
--   глубины → икринка → чёрный силуэт, барабан редкостей, вылупление → рывки, рыба вылетает
--   из воды в руки, иксы и деньги (HaulScene) → обратно на пирс.
-- Настоящий персонаж стоит закреплённым там, где зашёл; в кадре его двойник, а других игроков
-- не видно, поэтому катсцены не мешают друг другу. Глубину, удачу и улов считает сервер
-- (Systems/Fishing), клиент шлёт «зашёл», «тап», «отмена», «досмотрел».

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local AquariumSwim = require(script.Parent.AquariumSwim)
local Config = require(ReplicatedStorage.Shared.Config)
local DiveScene = require(script.Parent.Parent.DiveScene)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Hatch = require(script.Parent.Parent.Hatch)
local HaulScene = require(script.Parent.Parent.HaulScene)
local Poses = require(script.Parent.Poses)
local RodBend = require(script.Parent.Parent.RodBend)
local ScreenFx = require(script.Parent.Parent.ScreenFx)
local SeaFx = require(script.Parent.Parent.SeaFx)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Parent.Ui)

local Cast = {}

local C = Config.Cast
local P = Config.Harbor.Pier
local FRONT = P.StemLength + P.BarWidth
local LINE_Z = FRONT - P.LineInset
-- Общая точка броска: круг в середине перекладины (World.buildCastLine).
local STAND = Vector3.new(Config.Harbor.Cast.X, P.DeckHeight, LINE_Z + 2.3)
local LAND = Vector3.new(Config.Harbor.Cast.X, 0, Config.Harbor.Cast.LandZ)
local HOVER = LAND + Vector3.new(0, 7, 0) -- тут крючок «застывает» над водой
local CAMERA_STEP = "CastCamera"

local HIDEABLE = { "cancel", "strength", "streak", "meter", "tapText", "title", "big", "catcher" }

local RAINBOW = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 90)),
	ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 190, 60)),
	ColorSequenceKeypoint.new(0.4, Color3.fromRGB(120, 240, 90)),
	ColorSequenceKeypoint.new(0.6, Color3.fromRGB(70, 220, 255)),
	ColorSequenceKeypoint.new(0.8, Color3.fromRGB(120, 110, 255)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 90, 220)),
})
-- Полоса снизу вверх: { до какой высоты, цвет }. Границы Good и PERFECT — из Config.Cast.
local BANDS: { { any } } = {
	{ 0.24, Color3.fromRGB(226, 48, 52) },
	{ 0.44, Color3.fromRGB(246, 128, 40) },
	{ C.Good, Color3.fromRGB(250, 208, 56) },
	{ C.Perfect, Color3.fromRGB(96, 208, 74) },
	{ C.FramePerfect, Color3.fromRGB(38, 208, 196) },
	{ 1, Color3.new(1, 1, 1) }, -- радужный верх
}
local TIMING: { [string]: { text: string, color: Color3 } } = {
	normal = { text = "OK", color = Color3.fromRGB(230, 235, 245) },
	good = { text = "GOOD!", color = Color3.fromRGB(130, 240, 110) },
	perfect = { text = "PERFECT!", color = Color3.fromRGB(70, 240, 225) },
	frame = { text = "FRAME PERFECT!!", color = Color3.fromRGB(255, 120, 220) },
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
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 28, 1, -18),
		Size = UDim2.fromOffset(170, 60),
		BackgroundColor3 = Ui.BAD,
		Text = "CANCEL",
		Radius = 22,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Ui.scaled(cancel)
	-- Сила и серия PERFECT: пилюли над кнопкой. Стоят в одной обёртке, она и сжимается.
	local corner = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 28, 1, -18),
		Size = UDim2.fromOffset(400, 240),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = gui,
	})
	Ui.scaled(corner)
	local strength, strengthText = Ui.pill("dumbbell", Color3.fromRGB(255, 122, 82), {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -78),
		Size = UDim2.fromOffset(150, 42),
		Visible = false,
		Parent = corner,
	})
	local streak, streakText = Ui.pill("flame", Color3.fromRGB(255, 160, 40), {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 12, 1, -134),
		Size = UDim2.fromOffset(300, 42),
		Visible = false,
		Parent = corner,
	})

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
		Position = UDim2.new(1, -196, 0.5, 0),
		Size = UDim2.fromOffset(74, 366),
		BackgroundColor3 = Ui.INK,
		ZIndex = 4,
		Parent = meter,
	})
	Ui.corner(track, 30)
	Ui.border(track, Ui.WHITE, 5)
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
	for i, band in BANDS do
		local to = band[1] :: number
		local strip = Ui.new("Frame", {
			Position = UDim2.fromScale(0, 1 - to),
			Size = UDim2.fromScale(1, to - from),
			BackgroundColor3 = band[2],
			BorderSizePixel = 0,
			ZIndex = 1,
			Parent = tube,
		})
		if i == #BANDS then
			Ui.new("UIGradient", { Color = RAINBOW, Parent = strip })
		else
			-- Тонкая тёмная черта между зонами.
			Ui.new("Frame", {
				Size = UDim2.new(1, 0, 0, 4),
				BackgroundColor3 = Ui.INK,
				BackgroundTransparency = 0.45,
				BorderSizePixel = 0,
				Parent = strip,
			})
		end
		from = to
	end
	-- Стекло: светлая полоса слева, тень справа.
	local glass = Ui.new("Frame", {
		Position = UDim2.fromScale(0.14, 0.03),
		Size = UDim2.fromScale(0.2, 0.94),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 0.62,
		ZIndex = 3,
		Parent = tube,
	})
	Ui.round(glass, UDim.new(0.5, 0))
	-- Что даёт каждая зона: множитель удачи.
	for _, row in
		{
			{ "good", (C.Good + C.Perfect) / 2 },
			{ "perfect", (C.Perfect + C.FramePerfect) / 2 - 0.01 },
			{ "frame", (C.FramePerfect + 1) / 2 + 0.06 },
		}
	do
		local timing, at = row[1] :: string, row[2] :: number
		local tag, text = Ui.pill("clover", TIMING[timing].color:Lerp(Ui.INK, 0.12), {
			Name = timing,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(1, 46, 1 - at, 0),
			Size = UDim2.fromOffset(112, 32),
			ZIndex = 5,
			Parent = track,
		})
		tag.Name = timing
		text.Text = "×" .. tostring(C.Luck[timing])
	end
	local marker = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.new(1, 34, 0, 22),
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 6,
		Parent = track,
	})
	Ui.corner(marker, 11)
	Ui.border(marker, Ui.INK, 5)
	Ui.icon("fish", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, -14, 0.5, 0),
		Size = UDim2.fromOffset(66, 66),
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
		Parent = holder(Vector2.new(320, 100), Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0.88, -8), 5),
	})
	local tapHand = Ui.icon("hand", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.16, 0.5),
		Size = UDim2.fromOffset(112, 112),
		Parent = tapText,
	})
	Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.34, 0.5),
		Size = UDim2.fromScale(0.62, 0.82),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "TAP!",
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

	-- Крупная надпись посередине: оценка тапа, название икринки.
	local big = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Outline = 6,
		Visible = false,
		Parent = holder(Vector2.new(720, 90), Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.43), 7),
	})
	local bigPop = Ui.new("UIScale", { Parent = big })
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
		bigPop = bigPop,
		cover = cover,
	}
end

-- Двойник: копия своего персонажа с удочкой, стоит в общей точке. Без скриптов, закреплён.
local function makeDouble(character: Model): Model?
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
		if inst:IsA("BaseScript") or inst:IsA("Sound") or inst:IsA("BillboardGui") then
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
	ScreenFx.bind()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local function remote(name: string): RemoteEvent
		return remotes:WaitForChild(name) :: RemoteEvent
	end
	local CastStart, CastBegin = remote("CastStart"), remote("CastBegin")
	local CastTap, CastResult = remote("CastTap"), remote("CastResult")
	local CastFinish, CastCancel = remote("CastFinish"), remote("CastCancel")
	local CastPull, CastHaul = remote("CastPull"), remote("CastHaul")

	local gui = Ui.screen("Cast", 10)
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	local ui = buildUi(gui)
	local hatch = Hatch.screen(gui)

	-- Подсказка «сначала отнеси улов» — вне катсцены, на своём экране.
	local hintGui = Ui.screen("CastHint", 3)
	local hint = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(700, 56),
		TextColor3 = Ui.ACCENT,
		Outline = 4,
		Visible = false,
		Parent = hintGui,
	})
	Ui.scaled(hint)
	local hintToken = 0
	local function showHint(text: string)
		hintToken += 1
		local mine = hintToken
		hint.Text = text
		hint.Visible = true
		task.delay(2.6, function()
			if mine == hintToken then
				hint.Visible = false
			end
		end)
	end

	local whoosh = sound("swoosh.wav", 0.7, 0.8)
	local plunge = sound("impact_water.mp3", 0.9, 0.85)
	local ping = sound("electronicpingshort.wav", 0.6, 1)
	local boom = sound("bass.wav", 0.8, 0.9)
	local pulse = sound("clickfast.wav", 0.35, 0.7)

	-- Состояние ----------------------------------------------------------------------------

	local token = 0 -- номер катсцены: новый номер останавливает старую
	local running = false
	local armed = true
	local askedAt = -10
	local tapped: (() -> ())? = nil -- что делает тап прямо сейчас
	local result: Types.CatchResult? = nil
	local extra: any = nil
	local haul: Types.HaulResult? = nil
	local castId = -1

	local double: Model? = nil
	local lure: Model? = nil
	local line: Beam? = nil
	local sky: Attachment? = nil
	local hidden: { LayerCollector } = {}
	local savedFov = 70
	local view: ((dt: number) -> ())? = nil -- кадр текущей сцены: крючок и камера

	local function fade(target: GuiObject, value: number, seconds: number)
		TweenService:Create(target, TweenInfo.new(seconds), { BackgroundTransparency = value })
			:Play()
	end

	local function shout(text: string, color: Color3, seconds: number)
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

	-- Другие игроки и свой настоящий персонаж не видны, пока идёт катсцена.
	local function veil(amount: number)
		for _, other in Players:GetPlayers() do
			local character = other.Character
			if character then
				for _, inst in character:GetDescendants() do
					if inst:IsA("BasePart") or inst:IsA("Decal") then
						inst.LocalTransparencyModifier = amount
					elseif inst:IsA("BillboardGui") then
						inst.Enabled = amount == 0
					end
				end
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid then
					humanoid.DisplayDistanceType = if amount == 0
						then Enum.HumanoidDisplayDistanceType.Viewer
						else Enum.HumanoidDisplayDistanceType.None
				end
			end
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
	local function dim()
		AquariumSwim.veiled = true
		for _, other in Players:GetPlayers() do
			local held = if other.Character then other.Character:FindFirstChild("HeldRod") else nil
			if held then
				for _, inst in held:GetDescendants() do
					if inst:IsA("PointLight") or inst:IsA("ParticleEmitter") then
						if inst.Enabled then
							inst.Enabled = false
							table.insert(dimmed, inst)
						end
					end
				end
			end
		end
	end

	local function open()
		running = true
		Ui.closeWindow()
		savedFov = workspace.CurrentCamera.FieldOfView
		table.clear(hidden)
		local playerGui = player:WaitForChild("PlayerGui")
		for _, other in playerGui:GetChildren() do
			if
				other:IsA("ScreenGui")
				and other ~= gui
				and other.Name ~= "TouchGui"
				and other.Name ~= "ScreenFx" -- вспышки и затемнение — часть катсцены
				and other.Enabled
			then
				other.Enabled = false
				table.insert(hidden, other)
			end
		end
		-- Таблички мира (стрелки CAST, часы Кракена) в кадре мешают.
		for _, inst in workspace:WaitForChild("Harbor"):GetDescendants() do
			if inst:IsA("BillboardGui") and inst.Enabled then
				inst.Enabled = false
				table.insert(hidden, inst)
			end
		end
		GuiService.TouchControlsEnabled = false
		for _, name in HIDEABLE do
			(ui :: any)[name].Visible = false
		end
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
		RunService:UnbindFromRenderStep(CAMERA_STEP)
		hatch.hide()
		HaulScene.clear()
		ScreenFx.clear()
		DiveScene.hide()
		if double then
			double:Destroy() -- из Poses.actors его уберёт сам Poses вместе с памятью о позе
			double = nil
		end
		if lure then
			lure:Destroy()
			lure = nil
		end
		if line then
			line:Destroy()
			line = nil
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
		for _, other in hidden do
			other.Enabled = true
		end
		table.clear(hidden)
		GuiService.TouchControlsEnabled = true
		local camera = workspace.CurrentCamera
		camera.FieldOfView = savedFov
		-- Камера за спиной: персонаж смотрит на берег, «вперёд» ведёт к аквариумам.
		local root = rootOf(player)
		if root then
			local back = root.Position + root.CFrame.LookVector * -13 + Vector3.new(0, 6, 0)
			camera.CFrame = CFrame.lookAt(back, root.Position + Vector3.new(0, 1.5, 0))
		end
		camera.CameraType = Enum.CameraType.Custom
		gui.Enabled = false
		armed = false
	end

	-- Затемнение → сервер ставит персонажа на пирс → показать мир.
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
		local copy = if character then makeDouble(character) else nil
		if not copy then
			CastCancel:FireServer(id)
			close()
			return
		end
		double = copy
		dim()
		Poses.actors[copy] = "charge"
		local hook = DiveScene.lure()
		lure = hook
		local core = hook.PrimaryPart :: BasePart
		local tip = tipOf(copy)
		local rod = RodBend.new(copy:FindFirstChild("HeldRod"))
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
		hook.Parent = workspace

		local function rodTip(): Vector3
			return if tip then tip.WorldPosition else STAND + Vector3.new(0, 9, 1)
		end

		-- 1. Замах: камера спереди, со стороны моря, персонаж ровно посередине.
		local from = os.clock()
		local barAt = from + C.WindUp + C.Flight
		camera.CameraType = Enum.CameraType.Scriptable
		camera.FieldOfView = 55
		local chest = STAND + Vector3.new(0, 3.4, 0)
		camera.CFrame = CFrame.lookAt(chest + Vector3.new(0, 1.2, 12.5), chest)
		ui.strengthText.Text = Format.big(tonumber(player:GetAttribute("Strength")) or 0)
		ui.strength.Visible = true
		ui.cancel.Visible = true
		-- Серия на кону: сколько PERFECT подряд уже есть и какой икс даст следующий.
		local streak = tonumber(player:GetAttribute("Streak")) or 0
		if streak > 0 then
			ui.streakText.Text = string.format(
				"STREAK %d   NEXT ×%.4g",
				streak,
				Fishing.streakMultiplier(streak + 1)
			)
			ui.streak.Visible = true
		end
		view = function(dt: number)
			local t = (os.clock() - from) / C.WindUp
			hook:PivotTo(CFrame.new(rodTip() - Vector3.new(0, 1.7, 0)))
			camTo(
				CFrame.lookAt(chest + Vector3.new(0, 1.2 - t * 0.5, 12.5 - t * 3.5), chest),
				dt,
				9
			)
		end
		-- Тряска ложится поверх чистого кадра. Иначе следующий кадр плывёт от уже сдвинутого, и на
		-- быстрых экранах трясёт сильнее.
		local clean, shaken = camera.CFrame, camera.CFrame
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function(dt)
			if camera.CFrame:FuzzyEq(shaken, 1e-4) then
				camera.CFrame = clean
			end
			veil(1)
			if rod then
				rod.step(dt)
			end
			local frame = view
			if frame then
				frame(dt)
			end
			clean = camera.CFrame
			shaken = clean * ScreenFx.offset(dt)
			camera.CFrame = shaken
		end)
		task.wait(C.WindUp)
		if not alive() then
			return
		end

		-- 2. Бросок: камера обходит персонажа и летит за крючком.
		Poses.actors[copy] = "throw"
		if rod then
			rod.kick(-22) -- хлыст: удочка отгибается назад и распрямляется
		end
		whoosh:Play()
		local start = rodTip()
		view = function(dt: number)
			local t = math.clamp((os.clock() - from - C.WindUp) / C.Flight, 0, 1)
			local u = 1 - (1 - t) ^ 1.7 -- быстро вылетает и тормозит у воды
			local at = start:Lerp(HOVER, u) + Vector3.new(0, math.sin(u * math.pi) * 9, 0)
			hook:PivotTo(CFrame.new(at) * CFrame.Angles(-u * 14, 0, 0))
			local eye = at + Vector3.new(1.6 * (1 - u), 2.6 + u, -9 - 2 * u)
			camTo(CFrame.lookAt(eye, at + Vector3.new(0, -0.5, 6)), dt, 6 + 16 * t)
			camera.FieldOfView = 55 + 27 * math.sin(math.min(1, t * 1.4) * math.pi)
		end
		task.wait(math.max(0, barAt - os.clock()))
		if not alive() then
			return
		end

		-- 3. Слоу-мо у воды: камера облетает крючок и находит персонажа ровно по центру.
		Poses.actors[copy] = "hold"
		boom.PlaybackSpeed = 0.55
		boom:Play()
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
			ping.PlaybackSpeed = 0.8 + Fishing.barPhase(phase + t) * 0.8
			ping:Play()
			ui.tapText.Visible = false
			ui.cancel.Visible = false
		end
		local low = LAND.Y + 2.8
		local markAt = 0 -- высота маркера на полосе
		local markGoal: number? = nil
		local hung = HOVER
		view = function(dt: number)
			local t = os.clock() - barAt
			if markGoal then
				markAt += (markGoal - markAt) * (1 - math.exp(-14 * dt))
			else
				markAt = Fishing.barPhase(phase + (tapAt or t))
			end
			ui.marker.Position = UDim2.fromScale(0.5, 1 - markAt)
			ui.tapScale.Scale = 1 + 0.07 * math.sin(t * 11)
			ui.tapHand.Rotation = -10 + 12 * math.sin(t * 11)
			hung = Vector3.new(HOVER.X, low + (HOVER.Y - low) * math.exp(-t * 0.45), HOVER.Z)
			hook:PivotTo(CFrame.new(hung) * CFrame.Angles(math.sin(t * 1.3) * 0.25, t * 0.5, 0))
			local turn = smooth(t / 1.5) * math.pi
			local away = 11 + 8 * smooth(t / 1.5)
			local eye = hung + Vector3.new(math.sin(turn) * away, 3.4, -math.cos(turn) * away)
			-- В конце облёта взгляд на персонажа: он в центре, крючок под ним на переднем плане.
			local aim = hung:Lerp(chest, smooth(t - 0.5))
			camTo(CFrame.lookAt(eye, aim), dt, 14)
			camera.FieldOfView += (34 - camera.FieldOfView) * (1 - math.exp(-2.2 * dt))
		end
		while alive() and not result do
			task.wait()
		end
		if not alive() then
			return
		end
		tapped = nil
		local caught = result :: Types.CatchResult
		task.spawn(DiveScene.prepare, caught.zone)
		local more = extra
		ui.cancel.Visible = false
		ui.tapText.Visible = false
		ui.catcher.Visible = false
		local mark = TIMING[caught.timing] or TIMING.normal
		if caught.timing == "perfect" and Fishing.timing(markAt) ~= "perfect" then
			-- Первый заброс в жизни сервер всегда считает PERFECT: маркер доезжает туда же.
			markGoal = (C.Perfect + C.FramePerfect) / 2
			task.wait(0.35)
			if not alive() then
				return
			end
		end
		ui.meter.Visible = false
		shout(mark.text, mark.color, 0.9)
		if caught.timing == "perfect" or caught.timing == "frame" then
			boom.PlaybackSpeed = 1.1
			boom:Play()
			ScreenFx.flash(mark.color, if caught.timing == "frame" then 0.55 else 0.35, 0.45)
			ScreenFx.shake(if caught.timing == "frame" then 1.1 else 0.6)
		end
		task.wait(0.5)
		if not alive() then
			return
		end

		-- 4. Нырок.
		ui.strength.Visible = false
		ui.streak.Visible = false
		local dropAt = os.clock()
		local dropped = hung
		view = function(dt: number)
			local t = (os.clock() - dropAt) / 0.26
			local at = dropped:Lerp(LAND - Vector3.new(0, 2, 0), t * t)
			hook:PivotTo(CFrame.new(at))
			camTo(CFrame.lookAt(at + Vector3.new(0, 4, 13), at), dt, 10)
		end
		task.wait(0.22)
		if not alive() then
			return
		end
		SeaFx.splash(LAND, 2)
		plunge:Play()
		ui.cover.BackgroundColor3 = Color3.fromRGB(214, 244, 255)
		fade(ui.cover, 0, 0.16)
		task.wait(0.2)
		if not alive() then
			return
		end

		-- 5. Погружение.
		DiveScene.show()
		local anchor = Ui.new("Attachment", { Parent = workspace.Terrain })
		anchor.WorldPosition = DiveScene.Origin + Vector3.new(0, 90, 6)
		sky = anchor
		cord.Attachment0 = anchor
		local glow = core:FindFirstChild("Glow")
		if glow and glow:IsA("PointLight") then
			glow.Enabled = true
		end
		local diveAt = os.clock()
		local diveTime = tonumber(more.diveTime) or Fishing.diveTime(caught.zone)
		local shown = 0
		local settle = 0 -- 0 — летим, 1 — висим на месте
		local zoneNow = 1
		local function enter(zone: number)
			shown = zone
			local info = Config.Zones[zone]
			ui.zone.Text = string.upper(info.name)
			ui.zone.TextColor3 = info.water:Lerp(Ui.WHITE, 0.62)
			ui.zonePop.Scale = 1.5
			TweenService
				:Create(ui.zonePop, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
			local below = Config.Zones[zone + 1]
			ui.extra.Text = if below
				then "NEXT: " .. string.upper(below.name) .. " · " .. Format.meters(below.depth)
				else "BELOW: " .. Config.BelowOcean .. "  ???"
			pulse:Play()
			if zone > 1 then
				DiveScene.cross(zone)
				ui.cover.BackgroundTransparency = 0.3
				fade(ui.cover, 1, 0.4)
			end
		end
		enter(1)
		ui.title.Visible = true
		camera.CFrame = CFrame.lookAt(DiveScene.Origin + Vector3.new(0, 14, 36), DiveScene.Origin)
		view = function(dt: number)
			local t = os.clock() - diveAt
			local u = math.clamp(t / diveTime, 0, 1)
			local depth = if u >= 1 then caught.depth else Fishing.depthAt(caught.depth, u)
			ui.depth.Text = "▼ " .. Format.meters(depth)
			zoneNow = math.min(Fishing.zoneFor(depth), caught.zone)
			if zoneNow ~= shown then
				enter(zoneNow)
			end
			settle = smooth((u - 0.82) / 0.18)
			DiveScene.step(dt, 6 + 184 * smooth(t / 0.5) * (1 - settle), zoneNow, t)
			DiveScene.mood(zoneNow, 1 - math.exp(-5 * dt))
			local sway = Vector3.new(math.sin(t * 1.7) * 1.4, math.sin(t * 2.3) * 0.7, 0)
			local at = DiveScene.Origin + sway * (1 - settle * 0.6)
			hook:PivotTo(CFrame.new(at) * CFrame.Angles(0, t, math.sin(t * 3) * 0.2))
			local shake = (1 - settle) * 0.16
			local eye = DiveScene.Origin
				+ Vector3.new(math.sin(t * 0.6) * 5, 5 - 3 * settle, 34 - 10 * settle)
				+ Vector3.new(math.noise(t * 9, 1), math.noise(t * 9, 5), 0) * shake
			camTo(CFrame.lookAt(eye, DiveScene.Origin + Vector3.new(0, 1.5 * settle, 0)), dt, 6)
			camera.FieldOfView = 74 - 18 * settle
		end
		fade(ui.cover, 1, 0.35)
		task.wait(diveTime)
		if not alive() then
			return
		end
		if more.newZone and caught.zone > 1 then
			ping.PlaybackSpeed = 1.3
			ping:Play()
			ui.extra.Text = ""
			shout("NEW BIOME!", Ui.ACCENT, 1)
			ScreenFx.confetti(60)
			ScreenFx.flash(Ui.ACCENT, 0.4, 0.5)
		end

		-- 6. Икринка всплывает из темноты на крючок и дрожит всё сильнее.
		local roeInfo = Config.Roe[caught.timing]
		local roe = Hatch.roe(caught.timing)
		roe.model.Parent = hook
		local roeAt = os.clock()
		local swim = view
		view = function(dt: number)
			if swim then
				swim(dt)
			end
			local t = os.clock() - roeAt
			local rise = smooth(t / 0.7)
			local power = math.max(0, t - 0.9) ^ 2 * 0.5
			local jitter = Vector3.new(math.noise(t * 26, 2), math.noise(t * 26, 9), 0) * power
			local at = core.Position + Vector3.new(0, -5.6 - 26 * (1 - rise), 0) + jitter
			roe.model:PivotTo(CFrame.new(at) * CFrame.Angles(0, t * 1.2, jitter.X * 0.3))
			Hatch.spinRoe(roe, t)
		end
		task.wait(0.7)
		if not alive() then
			return
		end
		ui.extra.Text = "LUCK ×" .. string.format("%.4g", tonumber(more.luck) or 1)
		shout(string.upper(roeInfo.name) .. "!", roeInfo.color:Lerp(Ui.WHITE, 0.25), 1.1)
		pulse:Play()
		task.wait(1.15)
		if not alive() then
			return
		end

		-- 7. Вылупление. Тап ускоряет барабан, следующий тап — закрывает.
		roe.model:Destroy()
		for _, part in hook:GetDescendants() do
			if part:IsA("BasePart") then
				part.Transparency = 1 -- крючок теперь во рту у рыбы, остаётся только леска
			elseif part:IsA("Trail") or part:IsA("PointLight") then
				part.Enabled = false
			end
		end
		view = swim
		ui.title.Visible = false
		ui.big.Visible = false
		plunge.PlaybackSpeed = 1.3
		plunge:Play()
		ui.catcher.Visible = true
		tapped = hatch.skip
		hatch.play(caught, more, alive)
		if not alive() then
			return
		end
		local done = false
		tapped = nil
		local rare = Config.RarityById[Config.FishById[caught.fish.id].rarity].weight
			<= Config.Rarities[7].weight
		task.delay(0.6, function()
			if alive() then
				tapped = function()
					done = true
				end
			end
		end)
		local shownAt = os.clock()
		while alive() and not done and os.clock() - shownAt < (if rare then 3 else 1.5) do
			task.wait()
		end
		if not alive() then
			return
		end

		-- 8. Наверх: вытаскиваем её из воды.
		tapped = nil
		ScreenFx.darken(0, Color3.new(), 0.15)
		ui.cover.BackgroundColor3 = Color3.fromRGB(214, 244, 255)
		fade(ui.cover, 0, 0.15)
		task.wait(0.17)
		if not alive() then
			return
		end
		view = nil
		hatch.hide()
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
			pose = function(name)
				Poses.actors[copy] = name
			end,
			tug = function()
				Poses.tugs[copy] = os.clock()
			end,
			cut = function()
				cord.Enabled = false
			end,
			pull = function()
				CastPull:FireServer(id)
			end,
			ask = function()
				CastHaul:FireServer(id)
			end,
			haul = function()
				return haul
			end,
		}, caught, tonumber(more.streak) or 0)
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
	UserInputService.InputBegan:Connect(function(input: InputObject)
		local key = input.KeyCode
		if
			running
			and not UserInputService:GetFocusedTextBox() -- печатает в чат, это не тап
			and (key == Enum.KeyCode.Space or key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonA)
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
		end
	end)
	CastHaul.OnClientEvent:Connect(function(id: any, value: any)
		if id == castId and typeof(value) == "table" then
			haul = value
		end
	end)
	CastCancel.OnClientEvent:Connect(function(reason: any)
		if reason == "carry" then
			showHint("Bring your fish to the aquarium first!")
		end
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
			if os.clock() - askedAt > 1.2 and player:GetAttribute("Carrying") == nil then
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
