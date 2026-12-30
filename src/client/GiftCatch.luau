--!strict
-- Подарки ×2 (с иными удочками ×3) на пути крючка (Controllers/Cast, client/ClimbScene): коробка из кубиков летит навстречу,
-- вокруг крючка сжимается кольцо. Кольца встретились — тап в любом месте экрана ловит подарок:
-- вниз он удваивает удачу, вверх — деньги. Рано тапнул — короткая пауза, поэтому частые тапы
-- наугад не помогают. Когда подарки прилетают, решает сервер (Shared/Fishing.giftTimes), он же
-- проверяет пойманное (Systems/Fishing). Модели — art/voxel/gift.py.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local ScreenFx = require(script.Parent.ScreenFx)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local GiftCatch = {}

local G = Config.Gifts
local CUBE = "rbxassetid://108752145675009" -- крутящийся кубик, 4×4 кадра (art/voxel/cube_sheet.py)
local RING = 150 -- точек: кольцо, с которым встречается сжимающееся
local FAR = 3.1 -- во сколько раз оно больше в начале
local OUT = 0.8 -- секунд упущенный подарок ещё летит мимо

type Way = {
	model: string,
	size: number, -- студов: камера на подъёме ближе
	side: number, -- откуда прилетает: на столько вбок…
	rise: number, -- …и вверх (минус — снизу)
	word: string,
	color: Color3,
	bits: { Color3 },
}
local GOLD = Color3.fromRGB(255, 208, 60)
local WAYS: { [string]: Way } = {
	dive = {
		model = "gift_luck",
		size = 6.4,
		side = 26,
		rise = -22,
		word = "LUCK!",
		color = Color3.fromRGB(226, 150, 255),
		bits = { Color3.fromRGB(190, 90, 255), GOLD, Ui.WHITE },
	},
	rise = {
		model = "gift_cash",
		size = 4.6,
		side = 18,
		rise = 13,
		word = "CASH!",
		color = Color3.fromRGB(140, 255, 110),
		bits = { Color3.fromRGB(70, 220, 90), GOLD, Ui.WHITE },
	},
}

export type Catch = {
	-- clock — секунд от начала пути, at — где крючок или яйцо. Звать после того, как камера встала.
	step: (clock: number, at: Vector3) -> (),
	tap: () -> (),
	destroy: () -> (),
}

type Gift = {
	at: number,
	times: number,
	side: number, -- слева или справа
	model: Model?,
	state: string, -- wait / fly / caught / missed
	since: number, -- когда поймали
}

local caughtEver = 0 -- подсказка «когда тапать» нужна, пока не поймал пару подарков
local sounds: { [string]: Sound } = {}

local function play(name: string, speed: number)
	local sound = sounds[name]
	if sound then
		sound.PlaybackSpeed = speed
		sound:Play()
	end
end

-- Скачать модели заранее: подарок летит секунду с небольшим, ждать картинку некогда.
function GiftCatch.warm()
	if not next(sounds) then
		local function add(name: string, file: string, volume: number)
			sounds[name] = Ui.new("Sound", {
				SoundId = "rbxasset://sounds/" .. file,
				Volume = volume,
				Parent = SoundService,
			})
		end
		add("come", "swoosh.wav", 0.35)
		add("catch", "electronicpingshort.wav", 0.8)
		add("pop", "bass.wav", 0.6)
		add("miss", "clickfast.wav", 0.4)
	end
	local folder = Instance.new("Folder")
	for _, way in WAYS do
		Skins.place(way.model, CFrame.identity, folder, 1)
		Skins.place(way.model .. "_3", CFrame.identity, folder, 1)
	end
	ContentProvider:PreloadAsync({ folder })
	folder:Destroy()
end

local function ring(parent: Instance, thickness: number, z: number): (Frame, UIStroke)
	local frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = parent,
	})
	Ui.round(frame, UDim.new(0.5, 0))
	local stroke = Ui.new("UIStroke", {
		Thickness = thickness,
		Color = Ui.WHITE,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = frame,
	})
	return frame, stroke
end

-- window — поймать легче (способность удочки), auto — ловятся сами (будущий пасс Auto Catch).
export type Help = { window: number, auto: boolean }

-- caught зовётся в миг удачного тапа: который подарок, во сколько раз он умножает и где был на экране.
function GiftCatch.new(
	gui: ScreenGui,
	kind: string,
	plan: Types.GiftWay,
	help: Help,
	caught: (index: number, times: number, spot: Vector3) -> ()
): Catch
	local way = WAYS[kind]
	local early, late = G.Early * help.window, G.Late * help.window
	local place = Ui.new("Folder", { Name = "Gifts", Parent = workspace })
	local gifts: { Gift } = {}
	for i, at in plan.at do
		gifts[i] = {
			at = at,
			times = plan.times[i],
			side = if i % 2 == 1 then 1 else -1,
			model = nil,
			state = "wait",
			since = 0,
		}
	end

	-- Кольца стоят на крючке; обёртка сжимает их под экран.
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(RING, RING),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	Ui.scaled(holder)
	local goal, goalLine = ring(holder, 5, 5)
	local goalPop = Ui.new("UIScale", { Parent = goal })
	local closing, closingLine = ring(holder, 8, 6)
	local word = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, -4), -- под кольцом: сверху название биома
		Size = UDim2.fromOffset(420, 50),
		Outline = 5,
		Visible = false,
		ZIndex = 8,
		Parent = holder,
	})
	local wordPop = Ui.new("UIScale", { Parent = word })
	-- Первые подарки: что вообще делать.
	local tip = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 1, 12),
		Size = UDim2.fromOffset(560, 40),
		Text = "TAP WHEN THE RINGS MEET!",
		Outline = 3.5,
		Visible = false,
		ZIndex = 8,
		Parent = holder,
	})

	-- Коробка лопается кубиками.
	local spark = Ui.new("Part", {
		Name = "Pop",
		Size = Vector3.one * 0.2,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = place,
	})
	local pops: { ParticleEmitter } = {}
	for _, color in way.bits do
		table.insert(
			pops,
			Ui.new("ParticleEmitter", {
				Texture = CUBE,
				FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
				FlipbookMode = Enum.ParticleFlipbookMode.Loop,
				FlipbookFramerate = NumberRange.new(14, 26),
				FlipbookStartRandom = true,
				Color = ColorSequence.new(color),
				LightEmission = 0.35,
				LightInfluence = 0,
				Enabled = false,
				Lifetime = NumberRange.new(0.5, 0.95),
				Speed = NumberRange.new(way.size * 2.4, way.size * 6),
				Drag = 3,
				Acceleration = Vector3.new(0, -way.size * 3, 0),
				SpreadAngle = Vector2.new(180, 180),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, way.size * 0.17),
					NumberSequenceKeypoint.new(0.6, way.size * 0.12),
					NumberSequenceKeypoint.new(1, 0),
				}),
				Parent = spark,
			})
		)
	end

	local now = 0
	local lockedTo, wordTo = -1, -1
	local hook = Vector3.zero

	local function say(text: string, color: Color3, seconds: number)
		word.Text = text
		word.TextColor3 = color
		word.Visible = true
		wordTo = now + seconds
		wordPop.Scale = 0.5
		TweenService:Create(wordPop, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
	end

	-- Место подарка, когда прошла доля p пути: летит прямо в крючок, чуть ближе к камере.
	local function spotOf(gift: Gift, p: number): Vector3
		local view = workspace.CurrentCamera.CFrame
		local left = 1 - p
		return hook
			+ view.RightVector * gift.side * way.side * left
			+ view.UpVector * (way.rise * left + math.sin(p * math.pi) * way.size * 0.4)
			- view.LookVector * way.size
	end

	local function flying(): Gift?
		for _, gift in gifts do
			if gift.state == "fly" then
				return gift
			end
		end
		return nil
	end

	local function drop(gift: Gift)
		if gift.model then
			gift.model:Destroy()
			gift.model = nil
		end
	end

	-- Поймал: тапом или сам собой.
	local function take(gift: Gift)
		gift.state, gift.since = "caught", now
		local index = table.find(gifts, gift) :: number
		spark.Position = spotOf(gift, 1)
		for _, pop in pops do
			pop:Emit(if gift.times > 2 then 18 else 11)
		end
		drop(gift)
		say("×" .. gift.times .. " " .. way.word, way.color, 0.75)
		play("catch", 1 + index * 0.14)
		play("pop", 1.4)
		ScreenFx.shake(if gift.times > 2 then 0.8 else 0.5)
		if ScreenFx.spaced() then
			ScreenFx.flash(way.color, 0.16, 0.3)
		end
		caught(index, gift.times, (workspace.CurrentCamera:WorldToViewportPoint(hook)))
	end

	return {
		step = function(clock: number, at: Vector3)
			now, hook = clock, at
			local camera = workspace.CurrentCamera
			for _, gift in gifts do
				local p = (clock - (gift.at - G.Fly)) / G.Fly
				if gift.state == "wait" and p >= 0 then
					gift.state = "fly"
					-- На коробке написан её икс.
					gift.model = Skins.place(
						way.model .. (if gift.times > 2 then "_3" else ""),
						CFrame.new(spotOf(gift, 0)),
						place,
						way.size
					)
					play("come", 1.3)
				end
				if help.auto and gift.state == "fly" and clock >= gift.at then
					take(gift)
				end
				if gift.state == "fly" and clock > gift.at + late then
					gift.state = "missed"
					play("miss", 0.6)
					say("MISSED", Ui.GREY, 0.45)
				end
				local model = gift.model
				if not model then
					continue
				end
				if gift.state == "caught" or clock > gift.at + OUT then
					drop(gift)
					continue
				end
				local spot = spotOf(gift, p)
				model:PivotTo(
					CFrame.lookAt(spot, camera.CFrame.Position)
						* CFrame.Angles(0, math.sin(clock * 5) * 0.4, math.sin(clock * 6.3) * 0.14)
				)
			end

			local gift = flying()
			local screen = camera:WorldToViewportPoint(at)
			holder.Position = UDim2.fromOffset(screen.X, screen.Y)
			word.Visible = clock < wordTo
			goal.Visible, closing.Visible = gift ~= nil, gift ~= nil
			tip.Visible = gift ~= nil and caughtEver < 2 and not word.Visible
			holder.Visible = gift ~= nil or word.Visible
			if gift then
				local left = math.clamp((gift.at - clock) / G.Fly, -0.2, 1)
				local open = clock >= gift.at - early
				closing.Size = UDim2.fromScale(1 + (FAR - 1) * left, 1 + (FAR - 1) * left)
				local color = if clock < lockedTo then Ui.BAD elseif open then Ui.GOOD else Ui.WHITE
				closingLine.Color, goalLine.Color = color, color
				closingLine.Transparency = 0.55 * math.max(0, left)
				goalPop.Scale = if open then 1.08 else 1
			end
		end,
		tap = function()
			local gift = flying()
			if not gift or now < lockedTo then
				-- Тап во время паузы её продлевает: стучать наугад бесполезно.
				if gift then
					lockedTo = now + G.Lock
				end
				return
			end
			if now < gift.at - early then
				lockedTo = now + G.Lock
				say("TOO EARLY!", Ui.BAD, 0.4)
				play("miss", 0.9)
				return
			end
			caughtEver += 1
			take(gift)
		end,
		destroy = function()
			place:Destroy()
			holder:Destroy()
		end,
	}
end

return GiftCatch
