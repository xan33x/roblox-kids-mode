--!strict
-- Бой с Кракеном на экране. Кнопка ATTACK есть у тех, кто подошёл к вылезшему Кракену; нажал — встал
-- в бой там же, где стоял: камера за плечом, в руках гарпунное ружьё (client/Harpoon, стойка —
-- client/GunPose). Залп за залпом тапаешь круги в такт (client/KrakenRings): чем точнее, тем сильнее
-- заряжен гарпун. Потом Кракен атакует одним из восьми способов, а боец уходит (client/KrakenActs, след на
-- земле — client/Rubble, искры и волны — client/KrakenFx), прыгает и стреляет: гарпун летит на верёвке, втыкается, возвращается в ствол, и
-- ружьё перезаряжено; камера и эффекты удара — client/KrakenStrike. Чем бьёт, решает патрон
-- (client/KrakenShells): удары — client/KrakenAmmo, луч со спутника — client/KrakenOrbit; один-два раза
-- за бой перед выстрелом — сцена заряжания (client/KrakenLoad). Победили —
-- Кракен убегает в яму и выбрасывает яйцо (client/KrakenPrize); ушёл сам — остаётся только опыт.
-- Кнопка и стрелка к люку — client/KrakenCall.
-- Гарпуны и попадания видны всем рядом. Удары, опыт и монстра считает сервер (Systems/Kraken).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local BackGear = require(script.Parent.Parent.BackGear)
local CatchCard = require(script.Parent.Parent.CatchCard)
local Config = require(ReplicatedStorage.Shared.Config)
local Cutscene = require(script.Parent.Parent.Cutscene)
local FishArt = require(script.Parent.Parent.FishArt)
local Format = require(ReplicatedStorage.Shared.Format)
local GunPose = require(script.Parent.Parent.GunPose)
local Harpoon = require(script.Parent.Parent.Harpoon)
local Kraken = require(script.Parent.Kraken)
local KrakenActs = require(script.Parent.Parent.KrakenActs)
local KrakenAmmo = require(script.Parent.Parent.KrakenAmmo)
local KrakenCall = require(script.Parent.Parent.KrakenCall)
local KrakenFx = require(script.Parent.Parent.KrakenFx)
local KrakenLoad = require(script.Parent.Parent.KrakenLoad)
local KrakenOrbit = require(script.Parent.Parent.KrakenOrbit)
local KrakenGuest = require(script.Parent.Parent.KrakenGuest)
local KrakenPrize = require(script.Parent.Parent.KrakenPrize)
local KrakenRings = require(script.Parent.Parent.KrakenRings)
local KrakenShells = require(script.Parent.Parent.KrakenShells)
local KrakenSound = require(script.Parent.Parent.KrakenSound)
local KrakenStorm = require(script.Parent.Parent.KrakenStorm)
local KrakenVoice = require(script.Parent.Parent.KrakenVoice)
local KrakenStrike = require(script.Parent.Parent.KrakenStrike)
local LuckCount = require(script.Parent.Parent.LuckCount)
local Poses = require(script.Parent.Poses)
local Rubble = require(script.Parent.Parent.Rubble)
local Rules = require(ReplicatedStorage.Shared.KrakenFight)
local ScreenFx = require(script.Parent.Parent.ScreenFx)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Parent.Ui)

local KrakenFight = {}

local F = Config.Kraken
local K = Config.Harbor.Kraken
local TOP = Config.Harbor.LandHeight + 0.35
local CENTER = Vector3.new(K.X, TOP, K.Z)
local CAMERA_STEP = "KrakenCamera"
local STICK, BACK = 0.3, 0.42 -- сколько гарпун торчит в шкуре и сколько летит обратно
local WIDE = 1.3 -- столько камера смотрит на огненный взрыв издалека
local DEEP = 1.4 -- на сколько студов остриё уходит в шкуру
local AWAY = CFrame.new(0, -300, 0) -- сюда прячем гарпун, пока летит огненная пуля
local CALM = Color3.fromRGB(90, 230, 255) -- незаряженный гарпун
local INTRO = 3.6 -- столько сервер даёт на вступление (AIM в Systems/Kraken)
local DRAW_AT, DRAW = 2.4, 0.62 -- когда после ATTACK достаёт ружьё из-за спины и сколько это длится
local RELOAD = 0.95 -- секунд на перезарядку
local DRIFT = 0.36 -- столько до конца уворота кадр уже свободен: сразу едем в сцену заряжания
local ICE_AT, ICE_FOR = 0.75, 0.6 -- за сколько до выстрела ружьё леденеет и как быстро
-- Что слышно в сцене заряжания: секунда, звук, громкость, скорость.
local CUES: { { any } } = {
	{ 0.02, "spin", 1, 1 },
	{ KrakenLoad.Catch, "latch", 1, 0.8 },
	{ KrakenLoad.Pop, "latch", 1, 1.25 },
	{ KrakenLoad.Pop + 0.06, "spin", 0.6, 1.5 },
	{ 1.5, "bolt", 0.8, 1.1 },
	{ KrakenLoad.Seat - 0.02, "latch", 1.1, 1 },
	{ KrakenLoad.Lock - 0.06, "bolt", 1, 0.95 },
	{ KrakenLoad.Lock + 0.04, "charge", 0.6, 1.5 },
}

type Own = {
	id: number,
	seed: number,
	round: number,
	begins: number, -- начало этого залпа, время сервера
	volley: Rules.Volley,
	charge: number, -- 0…1: насколько хорошо идёт залп
	perfect: boolean, -- пока все круги PERFECT
	combo: number,
	over: boolean, -- бой кончился, идёт награда
}
type Fighter = {
	harpoon: Harpoon.Harpoon,
	blow: Types.KrakenBlow?,
	launched: boolean,
	landed: boolean,
	from: CFrame,
	stuck: CFrame, -- где торчит: в осях головы, а если мимо — в мире
	at: CFrame,
	aura: KrakenStrike.Aura,
	leap: KrakenStrike.Leap?, -- в прыжке
	dodge: KrakenActs.Act?, -- уходит от атаки
	home: CFrame?, -- где его место, пока он не там
	sparkAt: number, -- когда в последний раз искрил из-под ног
	dodged: number, -- выстрел, перед которым уже увернулся (его время)
	stance: GunPose.State,
	drawAt: number, -- когда тянется за ружьём
	reloadAt: number, -- когда начал перезаряжать
	clicked: boolean, -- затвор уже щёлкнул
	fed: string?, -- какой патрон в стволе
	fedAt: number, -- когда пошёл в ствол
	cue: number, -- сколько звуков сцены заряжания уже было
	iced: boolean, -- ружьё во льду
	flight: KrakenAmmo.Flight?, -- патрон летит на гарпуне
	orbit: KrakenOrbit.Orbit?, -- маяк зовёт луч со спутника
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- Где ружьё: стойку считает Controllers/Poses, а тело может уже быть в другом месте прыжка.
local function gunOf(player: Player, root: BasePart): CFrame
	return root.CFrame * (Poses.held[player] or GunPose.Simple)
end

local function sound(id: string, volume: number, speed: number): Sound
	return Ui.new("Sound", {
		SoundId = "rbxasset://sounds/" .. id,
		Volume = volume,
		PlaybackSpeed = speed,
		Parent = SoundService,
	})
end

-- Интерфейс ----------------------------------------------------------------------------------------

-- Здоровье Кракена сверху: видят и бойцы, и все рядом. Белый хвост показывает, сколько только что сняли.
local function buildBar(gui: ScreenGui)
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(500, 60),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(holder)
	local bar = Ui.bar({
		Position = UDim2.fromOffset(38, 12),
		Size = UDim2.fromOffset(456, 42),
		Parent = holder,
	}, rgb(255, 62, 86))
	local tail = Ui.new("Frame", {
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(0, 0, 1, -4),
		BackgroundColor3 = rgb(255, 236, 190),
		BorderSizePixel = 0,
		ZIndex = 0,
		Parent = bar.frame,
	})
	Ui.corner(tail, 4)
	local name = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 60, 0.5, -1),
		Size = UDim2.new(0.5, -40, 0.66, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "KRAKEN",
		ZIndex = 4,
		Parent = bar.frame,
	})
	Ui.extrude(name, Ui.INK, 3)
	local clock = Ui.label({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -46, 0.5, -1),
		Size = UDim2.fromScale(0.3, 0.6),
		TextXAlignment = Enum.TextXAlignment.Right,
		FontFace = Ui.GOTHAM,
		ZIndex = 4,
		Parent = bar.frame,
	})
	Ui.extrude(clock, Ui.INK, 3)
	Ui.icon("timer", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -8, 0.5, 0),
		Size = UDim2.fromOffset(62, 62),
		Rotation = 8,
		ZIndex = 5,
		Parent = bar.frame,
	})
	local face = FishArt.portrait("dock_kraken", nil, true, {
		Position = UDim2.fromOffset(42, 32),
		Size = FishArt.SMALL,
		ZIndex = 6,
		Parent = holder,
	})
	return { holder = holder, bar = bar, tail = tail, clock = clock, face = face }
end

local function buildUi(gui: ScreenGui)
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
	local leave = Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 10),
		Size = UDim2.fromOffset(150, 56),
		Theme = "red",
		Text = "LEAVE",
		ZIndex = 26,
		Parent = gui,
	})
	Ui.scaled(leave)
	-- Только у админа (Systems/Admin): обычная панель в бою спрятана, а посмотреть награду надо.
	local win = Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -16, 0, 74),
		Size = UDim2.fromOffset(150, 48),
		Theme = "purple",
		Text = "WIN",
		Visible = false,
		ZIndex = 26,
		Parent = gui,
	})
	Ui.scaled(win)
	-- Круги подряд без промаха.
	local combo, comboText = Ui.pill("flame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 6, 1, 0),
		Size = UDim2.fromOffset(210, 46),
		Visible = false,
		Parent = holder(Vector2.new(300, 60), Vector2.new(0, 1), UDim2.new(0, 22, 1, -14), 5),
	})
	local comboPop = Ui.new("UIScale", { Parent = combo })
	local hint = holder(Vector2.new(720, 76), Vector2.new(0.5, 1), UDim2.new(0.5, 0, 1, -12), 5)
	hint.Visible = false
	Ui.icon("hand", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(44, 38),
		Size = UDim2.fromOffset(84, 84),
		Parent = hint,
	})
	Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(96, 38),
		Size = UDim2.fromOffset(610, 46),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "TAP WHEN THE RING CLOSES!",
		Outline = 4.5,
		Parent = hint,
	})
	local big = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Outline = 6,
		Visible = false,
		Parent = holder(Vector2.new(900, 92), Vector2.new(0.5, 0.5), UDim2.fromScale(0.5, 0.3), 25),
	})
	local small = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		TextColor3 = Ui.GOOD,
		FontFace = Ui.GOTHAM,
		Outline = 4.5,
		Visible = false,
		Parent = holder(
			Vector2.new(700, 58),
			Vector2.new(0.5, 0.5),
			UDim2.fromScale(0.5, 0.46),
			25
		),
	})
	-- Чёрные полосы сверху и снизу: вступление и финал смотрятся как кино.
	local bars: { Frame } = {}
	for i = 0, 1 do
		bars[i + 1] = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, i),
			Position = UDim2.new(0.5, 0, i, (i * 2 - 1) * Ui.BLEED), -- вместе с вырезом телефона
			Size = UDim2.new(1, Ui.BLEED * 2, 0, 0),
			BackgroundColor3 = Color3.new(),
			BorderSizePixel = 0,
			ZIndex = 2,
			Parent = gui,
		})
	end
	local cover = Ui.new("Frame", {
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 40,
		Parent = gui,
	})
	Ui.fullBleed(gui, cover)
	-- Счёт иксов яйца — там же, где у обычного улова.
	local score = holder(Vector2.new(760, 150), Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0.91, -6), 6)
	return {
		leave = leave,
		win = win,
		combo = combo,
		comboText = comboText,
		comboPop = comboPop,
		hint = hint,
		big = big,
		bigPop = Ui.new("UIScale", { Parent = big }),
		small = small,
		smallPop = Ui.new("UIScale", { Parent = small }),
		cover = cover,
		bars = bars,
		card = CatchCard.new(gui),
		count = LuckCount.new(gui, score),
		lines = KrakenStrike.lines(gui),
	}
end

function KrakenFight.start()
	KrakenAmmo.fetch()
	local me = Players.LocalPlayer
	local gate = workspace:WaitForChild("Harbor"):WaitForChild("KrakenGate")
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local function remote(name: string): RemoteEvent
		return remotes:WaitForChild(name) :: RemoteEvent
	end
	local Join, Tap, Hit = remote("KrakenJoin"), remote("KrakenTap"), remote("KrakenHit")
	local End, Leave = remote("KrakenEnd"), remote("KrakenLeave")

	local gui = Ui.screen("KrakenFight", 10)
	gui.IgnoreGuiInset = true
	gui.Enabled = false
	local ui = buildUi(gui)
	local barGui = Ui.screen("KrakenBar", 11)
	barGui.IgnoreGuiInset = true
	local health = buildBar(barGui)
	-- Ниже кнопки BACKPACK (её слой 4): нарисованный гарпун не должен закрывать её надпись.
	local attack = KrakenCall.attack(Ui.screen("KrakenAttack", 3))
	local pointer = KrakenCall.pointer(Ui.screen("KrakenPointer", 3))

	local ping = sound("electronicpingshort.wav", 0.4, 1)
	local tick = sound("clickfast.wav", 0.3, 0.8)
	local whoosh = sound("swoosh.wav", 0.55, 1)
	local thump = sound("action_jump_land.mp3", 0.7, 0.6)
	local squish = sound("splat.wav", 0.3, 0.8)
	local boom = sound("bass.wav", 0.35, 1)
	local plunge = sound("impact_water.mp3", 0.35, 0.9)
	local win = sound("victory.wav", 0.5, 1)
	-- Взрывы приглушены: без верхов и вдвое тише, иначе режут уши.
	local shot = sound("impact_explosion_03.mp3", 0.2, 1.9)
	local crush = sound("impact_explosion_03.mp3", 0.2, 0.8)
	for _, one in { shot, crush } do
		Ui.new("EqualizerSoundEffect", { HighGain = -16, MidGain = -3, LowGain = 0, Parent = one })
	end
	local clack = sound("clickfast.wav", 0.5, 0.6)

	-- Что слышит и чувствует свой боец в атаке (client/KrakenActs).
	local punch = 0 -- рывок угла обзора
	local function feel(kind: string, power: number)
		local function play(one: Sound, speed: number)
			one.PlaybackSpeed = speed * (0.95 + math.random() * 0.1)
			one:Play()
		end
		if kind == "crush" then
			play(crush, 0.8)
			ScreenFx.shake(0.8 * power)
			punch = 6 * power
		elseif kind == "dig" then
			-- Щупальце пробило землю.
			play(thump, 0.55)
			play(crush, 1.5)
			ScreenFx.shake(0.3 * power)
		elseif kind == "swish" then
			play(whoosh, 0.62)
			ScreenFx.shake(0.2 * power)
		elseif kind == "spit" then
			play(squish, 0.55)
			ScreenFx.shake(0.25)
		elseif kind == "splat" then
			play(squish, 1)
			play(plunge, 1.2)
			ScreenFx.shake(0.45)
			punch = 4
		elseif kind == "inhale" then
			play(whoosh, 0.42)
			punch = 5
		elseif kind == "roar" then
			KrakenVoice.play("roar", power)
			ScreenFx.shake(1.4 * power)
			punch = -9 * power
			ScreenFx.rumble(0.55 * power)
			task.delay(0.85, ScreenFx.rumble, 0)
		elseif kind == "grab" then
			play(squish, 0.7)
			play(thump, 0.8)
			ScreenFx.shake(0.6)
			punch = -5
		elseif kind == "free" then
			play(shot, 1.4)
			play(squish, 0.8)
			ScreenFx.shake(0.9)
			punch = 8
		elseif kind == "snap" then
			play(clack, 0.4)
			play(boom, 1.2)
			ScreenFx.shake(0.5)
		elseif kind == "smack" then
			play(thump, 0.7)
			play(squish, 0.9)
			ScreenFx.shake(1.1)
			punch = -10
		elseif kind == "fall" then
			play(thump, 1)
			ScreenFx.shake(0.4)
		end
	end
	local function quiet() end

	local function attribute(key: string): number
		local value = gate:GetAttribute(key)
		return if typeof(value) == "number" then value else 0
	end

	local token = 0 -- номер боя: новый номер останавливает всё от старого
	local own: Own? = nil
	local view: ((dt: number) -> ())? = nil
	local skip: (() -> ())? = nil -- что делает тап во время награды
	local seen = 0 -- сколько залпов игрок уже видел: первые с подсказкой
	local windup = 0 -- до какого времени держать замах; 0 — не замахивается
	local base = CFrame.identity -- камера без тряски
	local crew: { [Player]: Fighter } = {}
	local props: { Instance } = {} -- что награда поставила в мир

	local function shout(text: string, color: Color3, seconds: number, below: string?)
		ui.big.Text, ui.big.TextColor3, ui.big.Visible = text, color, true
		ui.bigPop.Scale = 0.4
		local info = TweenInfo.new(0.3, Enum.EasingStyle.Back)
		TweenService:Create(ui.bigPop, info, { Scale = 1 }):Play()
		ui.small.Visible = below ~= nil
		if below then
			ui.small.Text = below
			ui.smallPop.Scale = 0
			TweenService:Create(
				ui.smallPop,
				TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out, 0, false, 0.35),
				{ Scale = 1 }
			):Play()
		end
		local mine = token
		task.delay(seconds, function()
			if mine == token and ui.big.Text == text then
				ui.big.Visible, ui.small.Visible = false, false
			end
		end)
	end

	-- Круги -------------------------------------------------------------------------------------------

	local rings = KrakenRings.new(gui, function(index, grade, t)
		local fight = own
		if not fight then
			return
		end
		if grade == "miss" then
			fight.combo, fight.perfect = 0, false
			ui.combo.Visible = false
			tick.PlaybackSpeed = 0.5
			tick:Play()
		else
			Tap:FireServer(fight.id, fight.round, index, t)
			fight.combo += 1
			fight.perfect = fight.perfect and grade == "perfect"
			fight.charge += Rules.points(grade) / #fight.volley.notes
			punch = math.min(punch, -1.2)
			if grade == "good" then
				tick.PlaybackSpeed = 1
				tick:Play()
			else
				-- Каждый следующий круг залпа — на ступень выше.
				ping.PlaybackSpeed = 0.84 + 0.13 * index + (if grade == "perfect" then 0.12 else 0)
				ping:Play()
			end
			if fight.combo >= 3 then
				-- Понял, как играть: подсказка уступает место счётчику.
				seen = 2
				ui.hint.Visible = false
				ui.combo.Visible = true
				ui.comboText.Text = "COMBO ×" .. fight.combo
				ui.comboPop.Scale = 1.25
				TweenService:Create(ui.comboPop, TweenInfo.new(0.2), { Scale = 1 }):Play()
			end
		end
		if index == #fight.volley.notes and fight.charge > 0 then
			windup = fight.begins + fight.volley.throws
		end
	end)

	-- Гарпуны в руках: свой и чужие --------------------------------------------------------------------

	-- Куда летит гарпун. У каждого игрока Кракен на экране смотрит на него самого, поэтому чужие
	-- гарпуны попадают в голову с той стороны, где стоит их боец.
	local function goal(player: Player, spot: number): Vector3
		if player == me then
			return Kraken.spot(spot)
		end
		local root = rootOf(player)
		local head = Kraken.face.Position
		local out = if root then flat(root.Position - head) else Vector3.zAxis
		return head
			+ (if out.Magnitude > 0.1 then out.Unit else Vector3.zAxis) * 8
			+ Vector3.new(0, 2 + spot * 1.4, 0)
	end

	local function strikeColor(blow: Types.KrakenBlow): Color3
		return KrakenShells.color(blow.ammo)
	end

	-- Следующий патрон идёт в ствол; nil — его покажет сцена заряжания.
	local function reloadWith(fighter: Fighter, ammo: string?, at: number)
		if fighter.fed ~= ammo then
			fighter.fed, fighter.fedAt = ammo, at
		end
	end
	-- Сколько идёт сцена заряжания; nil — её нет или она кончилась.
	local function loading(fighter: Fighter, t: number): number?
		local blow = fighter.blow
		if not blow or not blow.load or blow.damage <= 0 or fighter.launched then
			return nil
		end
		local k = t - blow.dodgedAt
		return if k >= -DRIFT then math.max(0, k) else nil
	end

	-- Где боец стоит: в прыжке его тело не там.
	local function homeOf(player: Player): CFrame?
		local fighter, root = crew[player], rootOf(player)
		return if fighter and fighter.home then fighter.home elseif root then root.CFrame else nil
	end
	local function feetOf(player: Player): Vector3
		local home, root = homeOf(player), rootOf(player)
		if not home then
			return CENTER
		end
		local at = if root then root.Position else home.Position
		return Vector3.new(at.X, home.Y - 2.8, at.Z)
	end
	-- Закреплённый персонаж сам приземления не замечает и так и висит с поджатыми ногами.
	local function land()
		local character = me.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if humanoid then
			humanoid:ChangeState(Enum.HumanoidStateType.Running)
		end
	end

	-- Перед выстрелом Кракен бьёт по бойцу. Свой уворот начинается вовремя сам, не дожидаясь ответа
	-- сервера; чужой — когда пришёл его выстрел.
	local function evade(player: Player, fighter: Fighter)
		local root, t = rootOf(player), now()
		if not root then
			fighter.dodge = nil
			return
		end
		local blow, fight = fighter.blow, own
		local mine = player == me
		local freeAt, kind: string, round, hit = 0, "slam", 1, false
		if blow then
			freeAt, kind, round, hit = blow.dodgedAt, blow.attack, blow.round, blow.damage > 0
		elseif mine and fight and not fight.over then
			freeAt, kind = fight.begins + fight.volley.dodges, fight.volley.attack
			round, hit = fight.round, fight.charge > 0
		end
		if not hit then
			kind = "smack" -- все круги мимо
		end
		local before = KrakenActs.before(kind)
		if
			not fighter.dodge
			and not fighter.leap
			and root.Anchored
			and freeAt > fighter.dodged + 1
			and t >= freeAt - before
			and t < freeAt - before * 0.6
		then
			local home = fighter.home or root.CFrame
			fighter.dodged, fighter.home = freeAt, home
			fighter.dodge =
				KrakenActs.start(kind, home, freeAt, round, mine, if mine then feel else quiet)
			if mine then
				rings.clear()
			end
		end
		local dodge = fighter.dodge
		if not dodge then
			return
		end
		if not root.Anchored then
			root.CFrame = dodge.home
			fighter.dodge, fighter.home, fighter.stance.fist = nil, nil, 0
			return
		end
		local pose, over = KrakenActs.step(dodge, t)
		root.CFrame = pose.at
		fighter.stance.crouch, fighter.stance.fist = pose.crouch, pose.fist or 0
		local low = pose.at.Y < dodge.home.Y + 1.5
		if pose.tuck > 0 and fighter.stance.tuck <= 0 then
			if low then
				KrakenStrike.dust(pose.at.Position - Vector3.new(0, 2.6, 0), 0.8)
			end
			if mine then
				whoosh.PlaybackSpeed = 1.25
				whoosh:Play()
			end
		elseif pose.tuck <= 0 and fighter.stance.tuck > 0 and low then
			KrakenStrike.dust(pose.at.Position - Vector3.new(0, 2.6, 0), 0.6)
			if mine then
				thump.PlaybackSpeed = 1.3
				thump:Play()
			end
		end
		fighter.stance.tuck = pose.tuck
		if over then
			fighter.dodge, fighter.stance.fist = nil, 0
		end
	end

	-- Прыжок виден у каждого на своём экране: на сервере боец закреплён и стоит на месте.
	local function jump(player: Player, fighter: Fighter, dt: number)
		local root, t = rootOf(player), now()
		local blow = fighter.blow
		if not root then
			fighter.leap, fighter.home = nil, nil
			return
		end
		if
			blow
			and not fighter.leap
			and not fighter.dodge
			and not fighter.landed
			and blow.damage > 0
			and root.Anchored
			and t > blow.throwsAt - 0.34
		then
			local home = fighter.home or root.CFrame
			fighter.home = home
			-- За маяком по верёвке не летят: туда бьёт луч. А у огненной пули верёвки нет.
			local roped = blow.ammo ~= "tracker" and blow.ammo ~= "fire"
			local style = KrakenStrike.style(blow.attack, blow.round, blow.crit and roped)
			fighter.leap = KrakenStrike.leap(
				home,
				root.CFrame,
				t,
				blow.throwsAt,
				blow.landsAt,
				blow.quality,
				style,
				if blow.round % 2 == 0 then 1 else -1
			)
			if style ~= "free" then
				KrakenStrike.dust(feetOf(player), 0.8)
			end
		end
		local leap = fighter.leap
		if not leap then
			-- Промазал, или бой оборвался посреди уворота: возвращается на своё место.
			local home = fighter.home
			if home and not fighter.dodge then
				local near = (root.Position - home.Position).Magnitude < 0.15
				if near or not root.Anchored then
					root.CFrame = home
					fighter.home = nil
				elseif
					not blow
					or t > blow.throwsAt
					or (blow.load and t > blow.dodgedAt - DRIFT)
				then
					root.CFrame = root.CFrame:Lerp(home, 1 - math.exp(-9 * dt))
				end
			end
			return
		end
		-- Сервер уже отпустил: дальше его ведёт сама игра.
		if not root.Anchored then
			root.CFrame = leap.home
			fighter.leap, fighter.home = nil, nil
			return
		end
		leap.mark = goal(player, if blow then blow.spot else 1)
		local at, tuck, crouch, over = KrakenStrike.pose(leap, t)
		root.CFrame = if over then leap.home else at
		fighter.stance.tuck = if over then 0 else tuck
		fighter.stance.crouch = crouch
		local mine = player == me
		-- Скользит: искры из-под колен и каблуков.
		local grinds = (leap.style == "slide" and t < leap.hits)
			or (leap.style == "cannon" and t > leap.throws and t < leap.throws + 0.4)
		if grinds and t - fighter.sparkAt > 0.06 then
			fighter.sparkAt = t
			local way = flat(CENTER - leap.home.Position).Unit
			KrakenFx.sparks(
				at.Position - Vector3.new(0, 2.7, 0),
				(if leap.style == "slide" then -way else way) + Vector3.new(0, 0.6, 0),
				8,
				KrakenFx.Hot,
				28
			)
		end
		-- Долетел по верёвке: удар ногами.
		if leap.style == "zip" and not leap.kicked and t >= leap.hits + KrakenStrike.Kick then
			leap.kicked = true
			local color = KrakenRings.Grades.perfect.color
			local holder = KrakenStrike.impact(leap.mark, color, 0.9, false, mine, Kraken.splash)
			holder.Name = "Kick"
			Kraken.strike(1, color:Lerp(Ui.WHITE, 0.4))
			KrakenFx.bubble(leap.mark, 14, 0.4)
			if mine then
				ScreenFx.shake(1.5)
				punch = -14
				boom.PlaybackSpeed = 0.7
				boom:Play()
				thump.PlaybackSpeed = 0.55
				thump:Play()
			end
		end
		if over then
			fighter.leap, fighter.home = nil, nil
			KrakenStrike.dust(feetOf(player), 0.7 + 0.5 * leap.power)
			if mine then
				land()
				ScreenFx.shake(0.25)
				thump.PlaybackSpeed = 1.1
				thump:Play()
			end
		end
	end

	local boomAt = -10 -- когда рвануло в последний раз: камера отъезжает и видит взрыв целиком
	-- Удар: сам взрыв, число урона и чем этот патрон ещё достаёт Кракена.
	local function wound(mine: boolean, blow: Types.KrakenBlow, at: Vector3)
		local color = strikeColor(blow)
		local arcs = blow.ammo == "plasma" or blow.ammo == "tracker"
		local blaze = blow.ammo == "fire" -- взрыв сам себе хозяин (client/KrakenBlast)
		local holder = KrakenStrike.impact(
			at,
			color,
			blow.quality,
			blow.crit,
			mine and not blaze,
			Kraken.splash,
			arcs
		)
		if mine and blaze then
			boomAt = now()
		end
		KrakenAmmo.hit(
			blow.ammo,
			at,
			(at - Kraken.face * Vector3.new(0, 7, 2)).Unit,
			blow.quality,
			mine
		)
		if not blaze then
			KrakenFx.bubble(at, 6 + 8 * blow.quality, 0.35)
		end
		KrakenFx.sparks(
			at,
			flat(at - CENTER) + Vector3.new(0, 4, 0),
			math.floor((if mine then 20 else 8) + 30 * blow.quality),
			color,
			38 + 26 * blow.quality
		)
		Kraken.strike(blow.quality, color:Lerp(Ui.WHITE, 0.3))
		KrakenStrike.tally(
			holder,
			(if blow.crit then "CRIT! " else "") .. "-" .. blow.damage,
			if blow.crit
				then KrakenRings.Grades.perfect.color
				elseif mine then Ui.ACCENT
				else Ui.WHITE,
			if mine then 2.6 + 1.6 * blow.quality else 2
		)
		if mine then
			ScreenFx.shake(0.5 + 1.1 * blow.quality)
			if blow.ammo == "fire" then
				-- Взрыв долго гудит в земле.
				ScreenFx.rumble(0.7)
				task.delay(0.9, ScreenFx.rumble, 0)
			end
			if ScreenFx.spaced() then
				ScreenFx.flash(color, 0.06 + 0.1 * blow.quality, 0.3)
			end
			punch = -8 - 9 * blow.quality
			thump.PlaybackSpeed = 0.7 - 0.2 * blow.quality
			thump:Play()
			squish:Play()
			if blow.quality > 0.45 then
				boom.PlaybackSpeed = if blow.crit then 0.8 else 1.05
				boom:Play()
			end
		end
	end

	-- Гарпун долетел. Маяк сам не ранит: он впивается, а бьёт потом луч.
	local function crash(player: Player, fighter: Fighter, blow: Types.KrakenBlow, at: Vector3)
		local mine = player == me
		if blow.damage <= 0 then
			Kraken.splash(at, 1.3)
			if mine then
				plunge.PlaybackSpeed = 1.3
				plunge:Play()
			end
			return
		end
		fighter.stuck = Kraken.face:ToObjectSpace(fighter.at)
		if blow.ammo ~= "tracker" then
			wound(mine, blow, at)
			return
		end
		local old = fighter.orbit
		if old then
			old.destroy()
		end
		fighter.orbit = KrakenOrbit.start(at, blow.landsAt, blow.hitsAt, mine, function(place)
			wound(mine, blow, place)
			if mine then
				ScreenFx.shake(2.2)
				ScreenFx.rumble(1.25)
				task.delay(0.85, ScreenFx.rumble, 0)
			end
		end)
		if mine then
			squish:Play()
			ScreenFx.shake(0.3)
		end
	end

	-- Стойка: куда целится, насколько присел, отдача и перезарядка.
	local function stanceStep(player: Player, fighter: Fighter, root: BasePart, dt: number)
		local stance, t = fighter.stance, now()
		local gun = gunOf(player, root)
		-- Целится туда, куда прилетит гарпун.
		local toward = goal(player, if fighter.blow then fighter.blow.spot else 1) - gun.Position
		stance.aim = root.CFrame:VectorToObjectSpace(toward.Unit)
		stance.kick *= math.exp(-8 * dt)
		stance.reload = math.clamp((t - fighter.reloadAt) / RELOAD, 0, 1)
		if stance.reload > 0.6 and stance.reload < 1 and not fighter.clicked then
			fighter.clicked = true
			if player == me then
				clack.PlaybackSpeed = 0.6
				clack:Play()
			end
		end
		if not fighter.dodge and not fighter.leap then
			-- К первому кругу залпа садится на колено; между залпами стоит и перезаряжает.
			local fight = own
			local low = if fighter.leap or fighter.blow
				then 0
				elseif player ~= me then 0.7
				elseif
					fight
					and not fight.over
					and t > fight.begins + fight.volley.notes[1] - 0.7
				then 1
				else 0.15
			stance.crouch += (low - stance.crouch) * (1 - math.exp(-9 * dt))
			stance.tuck = 0
		end
		-- В сцене заряжания стойку ведёт она.
		local scene = if fighter.dodge or fighter.leap then nil else loading(fighter, t)
		if scene then
			KrakenLoad.stance(stance, scene)
		else
			stance.toss, stance.show = 0, 0
		end
		Poses.guns[player] = stance
	end

	-- Патрон на пути в ствол, лёд на ружье и звуки сцены. Возвращает, как отведён затвор.
	local function feedStep(fighter: Fighter, mine: boolean, t: number): number
		local harpoon, blow = fighter.harpoon, fighter.blow
		local scene = loading(fighter, t)
		local bolt = GunPose.bolt(fighter.stance.reload)
		if scene and blow then
			local u, spin = KrakenLoad.feed(scene)
			harpoon.feed(blow.ammo, u, spin)
			bolt = math.max(bolt, KrakenLoad.bolt(scene))
			local cue = CUES[fighter.cue + 1]
			if cue and scene > cue[1] then
				fighter.cue += 1
				if mine then
					KrakenSound.play(cue[2], cue[3], cue[4])
				end
			end
		elseif fighter.fed then
			local u, spin = KrakenShells.quick(math.max(0, t - fighter.fedAt))
			harpoon.feed(fighter.fed, u, spin)
		else
			harpoon.feed(nil, 0, 0)
		end
		if blow and blow.ammo == "ice" and blow.damage > 0 and not fighter.launched then
			local grow = math.clamp((t - blow.throwsAt + ICE_AT) / ICE_FOR, 0, 1)
			if grow > 0 and not fighter.iced then
				fighter.iced = true
				if mine then
					KrakenSound.play("freeze", 0.5, 1.3)
				end
			end
			harpoon.frost(grow)
		elseif fighter.iced and (not blow or t > blow.throwsAt + 0.2) then
			-- Отдача стряхивает лёд с ружья.
			fighter.iced = false
			harpoon.thaw()
			if mine then
				KrakenSound.play("shards", 0.5, 1.3)
			end
		end
		return bolt
	end

	local function carry(player: Player, fighter: Fighter, root: BasePart, dt: number)
		local t = now()
		local blow = fighter.blow
		local mine = player == me
		local harpoon = fighter.harpoon
		stanceStep(player, fighter, root, dt)
		local gun = gunOf(player, root)
		local muzzle = gun * Harpoon.Muzzle
		local reload = fighter.stance.reload
		local size = BackGear.GunSize + (1 - BackGear.GunSize) * smooth(fighter.stance.draw)
		harpoon.scale(size)
		harpoon.hold(gun, feedStep(fighter, mine, t))
		-- В стволе; пока перезаряжает — выдвинут и въезжает вместе с затвором.
		local loaded = gun
			* CFrame.new(Harpoon.Load.Position * size)
			* CFrame.new(0, 0, -1.1 * (1 - smooth((reload - 0.28) / 0.24)))
		if not fighter.launched then
			local back, color = 0, CALM
			if blow then
				back = if blow.damage > 0
					then (0.3 + 0.7 * blow.quality) * smooth(1 - (blow.throwsAt - t) / 0.4)
					else 0
				color = strikeColor(blow)
				-- В сцене ружьё гаснет и наливается цветом патрона, только когда он лёг в ствол.
				local scene = loading(fighter, t)
				harpoon.charge(blow.quality * (if scene then KrakenLoad.glow(scene) else 1), color)
			elseif mine then
				back = if windup > 0 then smooth(1 - (windup - t) / 0.4) else 0
				color = if own and own.perfect then KrakenRings.Grades.perfect.color else Ui.ACCENT
			end
			local shiver = back * 0.04
			fighter.at = loaded
				* CFrame.new(math.noise(t * 30, 1) * shiver, math.noise(t * 30, 5) * shiver, 0)
			harpoon.place(fighter.at)
			fighter.aura.place((fighter.at * Harpoon.Core).Position, feetOf(player), back, color)
			-- Луч прицела зажигается перед самым выстрелом и держит ту точку, куда попадёт гарпун.
			local sure = blow ~= nil and blow.damage > 0 and not fighter.dodge and reload >= 1
			local spot = if sure and blow and blow.throwsAt - t < 0.55 then blow.spot else nil
			harpoon.laser(if spot then goal(player, spot) else nil, if mine then color else CALM)
		end
		if not blow or (t < blow.throwsAt and not fighter.launched) then
			return
		end
		if not fighter.launched then
			fighter.launched = true
			fighter.from = CFrame.lookAt(loaded.Position, goal(player, blow.spot))
			fighter.stance.kick = 1
			harpoon.flying(true)
			if blow.damage > 0 then
				fighter.flight = KrakenAmmo.fly(blow.ammo)
			end
			fighter.fed = nil -- в гнездо встаёт новый
			harpoon.laser(nil, CALM)
			fighter.aura.place(muzzle, feetOf(player), 0, CALM)
			fighter.aura.launch(
				CFrame.lookAt(muzzle, goal(player, blow.spot)),
				feetOf(player),
				strikeColor(blow),
				blow.quality
			)
			if mine then
				windup = 0
				punch = 8
				ScreenFx.shake(0.35)
				whoosh.PlaybackSpeed = 0.95 + 0.2 * blow.quality
				whoosh:Play()
				shot:Play()
			end
		end
		-- Опоздавшее событие: полёт короче, но попадание у всех в одно время.
		local flight = math.max(0.12, blow.landsAt - blow.throwsAt)
		local u = math.clamp((t - blow.throwsAt) / flight, 0, 1)
		local mark = goal(player, blow.spot)
		if blow.damage <= 0 then
			-- Все круги мимо: гарпун уходит в воду рядом с головой.
			local side = flat(fighter.from.Position - CENTER).Unit:Cross(Vector3.yAxis)
			mark = CENTER + side * (if blow.spot % 2 == 0 then 11.5 else -11.5)
		end
		local from = fighter.from.Position
		local way = (mark - from).Unit
		-- Маяк гарпун только подносит: сам в шкуру не входит.
		local beacon = blow.ammo == "tracker" and blow.damage > 0
		-- Огненный патрон летит сам, горящей пулей: гарпуна и верёвки при нём нет.
		local alone = blow.ammo == "fire" and blow.damage > 0
		local reach = mark - way * (Harpoon.Tip - (if beacon then 0 else DEEP))
		local arc = (mark - from).Magnitude * 0.07
		if not fighter.landed then
			local function path(v: number): Vector3
				return from:Lerp(reach, v) + Vector3.new(0, arc * 4 * v * (1 - v), 0)
			end
			local at = path(u)
			fighter.at = CFrame.lookAt(at, at + (path(u + 0.02) - path(u - 0.02)))
				* CFrame.Angles(0, 0, u * 24)
			harpoon.place(if alone then AWAY else fighter.at)
			harpoon.rope(if alone then nil else muzzle, 1.5)
			local rider = fighter.flight
			if rider then
				rider.step(fighter.at, t)
			end
			if u >= 1 then
				if rider then
					rider.stop()
					fighter.flight = nil
				end
				fighter.landed = true
				fighter.stuck = fighter.at
				crash(player, fighter, blow, mark)
				harpoon.flying(false)
			end
			return
		end
		local since = t - math.max(blow.landsAt, blow.throwsAt + flight)
		local held = if blow.damage > 0 then Kraken.face * fighter.stuck else fighter.stuck
		local leap = fighter.leap
		local stick = if beacon
			then 0.02
			elseif leap and leap.style == "zip" then KrakenStrike.Stick
			else STICK
		if since < stick then
			-- Торчит и звенит, верёвка натянулась.
			local ring = math.exp(-9 * since) * math.sin(since * 70) * 0.09
			fighter.at = held * CFrame.Angles(ring, ring * 0.7, 0)
			harpoon.place(if alone then AWAY else fighter.at)
			harpoon.rope(if alone then nil else muzzle, 0.2)
			return
		end
		local v = math.clamp((since - stick) / BACK, 0, 1) ^ 1.7
		if v < 1 then
			local at = held.Position:Lerp(loaded.Position, v)
				+ Vector3.new(0, 4 * 2.4 * v * (1 - v), 0)
			fighter.at = CFrame.new(at) * held.Rotation:Lerp(loaded.Rotation, v)
			harpoon.place(if alone then AWAY else fighter.at)
			harpoon.rope(if alone then nil else muzzle, 0.4)
			return
		end
		-- Снова в стволе: осталось передёрнуть затвор.
		harpoon.rope(nil, 0)
		harpoon.charge(0, CALM)
		fighter.at = loaded
		fighter.blow, fighter.launched, fighter.landed = nil, false, false
		fighter.reloadAt, fighter.clicked = t, false
		reloadWith(fighter, blow.next, t + 0.1)
	end

	local function drop(player: Player)
		local fighter = crew[player]
		if fighter then
			crew[player] = nil
			Poses.guns[player] = nil
			BackGear.armed[player] = nil
			fighter.harpoon.destroy()
			fighter.aura.destroy()
			if fighter.flight then
				fighter.flight.stop()
			end
			if fighter.orbit then
				fighter.orbit.destroy()
			end
		end
	end

	-- С какого времени боец в бою. Кто при нас ещё не дрался и начал — достаёт ружьё, а кто дрался
	-- до нашего прихода, стоит уже с ружьём.
	local calm: { [Player]: boolean } = {}
	local joined: { [Player]: number } = {}

	local function crewStep(dt: number)
		for _, player in Players:GetPlayers() do
			if player:GetAttribute("Fighting") ~= true then
				calm[player], joined[player] = true, nil
			elseif not joined[player] then
				joined[player] = if calm[player] then now() else now() - 60
			end
			local root = rootOf(player)
			local armed = player:GetAttribute("Fighting") == true
				and player:GetAttribute("CastPose") ~= "cheer"
			-- В своём бою меряем от люка: камера улетает на орбиту, а бойцы остаются.
			local eye = if own then CENTER else workspace.CurrentCamera.CFrame.Position
			local fighter = crew[player]
			-- Последний удар: сначала приземлится, потом опустит ружьё.
			if fighter and fighter.leap then
				armed = true
			end
			if not armed or not root or (root.Position - eye).Magnitude > 170 then
				if fighter and root and fighter.home then
					root.CFrame = fighter.home
				end
				drop(player)
				continue
			end
			if not fighter then
				local at = root.CFrame * GunPose.Simple
				local stance = GunPose.rest()
				stance.draw = 0
				local fight = own
				local drawAt = if player == me and fight
					then fight.begins - INTRO + DRAW_AT
					else (joined[player] or now()) + DRAW_AT
				local harpoon = Harpoon.build()
				harpoon.model.Parent = nil
				local fresh: Fighter = {
					harpoon = harpoon,
					blow = nil,
					launched = false,
					landed = false,
					from = at,
					stuck = at,
					at = at,
					aura = KrakenStrike.aura(),
					leap = nil,
					dodge = nil,
					home = nil,
					sparkAt = 0,
					dodged = 0,
					stance = stance,
					drawAt = drawAt,
					reloadAt = drawAt + DRAW + 0.1, -- достал ружьё — передёрнул затвор
					clicked = now() > drawAt + DRAW + RELOAD, -- давно перезарядил
					fed = if player == me
							and fight
							and not fight.volley.load
						then fight.volley.ammo
						else nil,
					fedAt = drawAt + DRAW + 0.2,
					cue = 0,
					iced = false,
					flight = nil,
					orbit = nil,
				}
				fresh.harpoon.charge(0, CALM)
				crew[player] = fresh
				fighter = fresh
			end
			-- Сначала ружьё за спиной: достаёт его в облёте камеры.
			local out = now() - fighter.drawAt
			if out < 0 then
				continue
			end
			if not BackGear.armed[player] then
				BackGear.armed[player] = true
				fighter.harpoon.model.Parent = workspace
				if player == me then
					task.delay(DRAW * 0.35, function()
						whoosh.PlaybackSpeed = 1.15
						whoosh:Play()
					end)
				end
			end
			fighter.stance.draw = math.clamp(out / DRAW, 0, 1)
			evade(player, fighter)
			jump(player, fighter, dt)
			carry(player, fighter, root, dt)
			local orbit = fighter.orbit
			if orbit and not orbit.step(now()) then
				fighter.orbit = nil
			end
			local fight = own
			if player == me and fight and not fighter.blow then
				local color = if fight.charge <= 0
					then CALM
					elseif fight.perfect then KrakenRings.Grades.perfect.color
					elseif fight.charge > 0.5 then Ui.ACCENT
					else CALM
				fighter.harpoon.charge(math.clamp(fight.charge, 0, 1), color)
			end
		end
		for player in crew do
			if not player.Parent then
				drop(player)
			end
		end
		for player in calm do
			if not player.Parent then
				calm[player], joined[player] = nil, nil
			end
		end
	end

	Hit.OnClientEvent:Connect(function(player: Instance?, value: any)
		if not (player and player:IsA("Player")) then
			return
		end
		local fight = own
		if typeof(value) == "number" then
			-- Ни один круг не нажат: выстрела нет, следующий залп начнётся в это время.
			if player == me and fight then
				fight.volley = Rules.blank(fight.volley)
				fight.volley.length = value - fight.begins
			end
			return
		elseif typeof(value) ~= "table" then
			return
		end
		local blow = value :: Types.KrakenBlow
		if player == me and fight and blow.round == fight.round then
			-- Сцены решает сервер: расписание залпа теперь его.
			local volley = table.clone(fight.volley)
			volley.load = blow.load
			volley.dodges = blow.dodgedAt - fight.begins
			volley.throws = blow.throwsAt - fight.begins
			volley.lands = blow.landsAt - fight.begins
			volley.hits = blow.hitsAt - fight.begins
			volley.length = blow.endsAt - fight.begins
			fight.volley = volley
			if windup > 0 then
				windup = blow.throwsAt
			end
		end
		local fighter = crew[player :: Player]
		if fighter then
			fighter.blow, fighter.launched, fighter.landed = blow, false, false
			fighter.cue = 0
			if not blow.load and blow.damage > 0 then
				reloadWith(fighter, blow.ammo, now())
			end
			if player ~= me then
				fighter.harpoon.charge(blow.quality, if blow.crit then Ui.PINK else Ui.ACCENT)
			end
		end
	end)

	-- Камера -------------------------------------------------------------------------------------------

	-- Пока тапаешь круги, ракурс от залпа к залпу другой. x — вбок, y — вверх, z — назад от бойца,
	-- look — куда смотрит: x вбок и y вверх от середины люка.
	local FRAMES = {
		{ x = 6.6, y = 2.9, z = 7.2, look = Vector2.new(1.6, 6.4), fov = 66 },
		{ x = -6.4, y = 0.2, z = 8.4, look = Vector2.new(-1.4, 8.6), fov = 70 },
		{ x = 4.4, y = 1.7, z = 4.6, look = Vector2.new(2.2, 6.6), fov = 60 },
		{ x = -5.4, y = 7.4, z = 11, look = Vector2.new(-1, 5.4), fov = 66 },
		{ x = 8.6, y = -0.9, z = 5.4, look = Vector2.new(1.2, 9), fov = 74 },
	}
	-- Если за бойцом стена — ближе к нему.
	local function overShoulder(home: CFrame, round: number, k: number): (CFrame, number)
		local frame = FRAMES[(round - 1) % #FRAMES + 1]
		local start = home.Position + Vector3.new(0, 2, 0)
		local toward = flat(CENTER - home.Position).Unit
		local side = toward:Cross(Vector3.yAxis)
		-- За залп камера чуть подъезжает и смещается: кадр дышит.
		local eye = home.Position
			- toward * (frame.z - 0.9 * k)
			+ side * frame.x * (1 - 0.12 * k)
			+ Vector3.new(0, frame.y, 0)
		local params = RaycastParams.new()
		local skipped: { Instance } = {}
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(skipped, player.Character)
			end
		end
		params.FilterDescendantsInstances = skipped
		local hit = workspace:Raycast(start, eye - start, params)
		if hit then
			eye = hit.Position + (start - hit.Position).Unit * 0.8
		end
		return CFrame.lookAt(eye, CENTER + Vector3.new(0, frame.look.Y, 0) + side * frame.look.X),
			frame.fov
	end

	-- key — какой это кадр: сменился — камера трогается с места плавно, а не рывком.
	local lastKey, ramp = "", 1
	local steady = 1 -- дрожь рук оператора: вплотную к патрону её почти нет
	local function look(at: CFrame, fov: number, dt: number, speed: number, key: string?)
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		if key and key ~= lastKey then
			lastKey, ramp = key, 0.15
		end
		ramp = math.min(1, ramp + dt / 0.3)
		local k = 1 - math.exp(-speed * ramp * dt)
		base = base:Lerp(at, k)
		punch *= math.exp(-7 * dt)
		camera.FieldOfView += (fov + punch - camera.FieldOfView) * (1 - math.exp(-12 * dt))
		-- С рук: живой человек камеру ровно не держит.
		local t = os.clock() * 0.6
		local hand = CFrame.new(
			math.noise(t, 2) * 0.3 * steady,
			math.noise(t, 12) * 0.24 * steady,
			0
		) * CFrame.Angles(
			math.noise(t, 22) * 0.012,
			math.noise(t, 32) * 0.012,
			math.noise(t, 42) * 0.02
		)
		camera.CFrame = base * hand * ScreenFx.offset(dt)
	end

	-- Издалека и снизу, из-за спины бойца: огонь выше гор, а он на его фоне. Кадр медленно пятится.
	local function blastView(home: CFrame, since: number): CFrame
		local back = flat(home.Position - CENTER).Unit
		local side = back:Cross(Vector3.yAxis)
		local params = RaycastParams.new()
		params.RespectCanCollide = true
		local start = home.Position + Vector3.new(0, 5, 0)
		local eye = CENTER + back * (41 + 4 * since) + side * (9 + 2 * since)
		eye = Vector3.new(eye.X, home.Y + 1.2 + since, eye.Z)
		local hit = workspace:Raycast(start, eye - start, params)
		if hit then
			eye = hit.Position + (start - hit.Position).Unit
		end
		return CFrame.lookAt(eye, CENTER + Vector3.new(0, 13.5, 0))
	end

	-- Камера проходит вплотную к своему бойцу: он тает, а не закрывает кадр рукой или ружьём.
	local function veil(from: Vector3?)
		-- nil — вернуть как было.
		local eye: Vector3 = from or Vector3.new(0, 1e5, 0)
		local character, root = me.Character, rootOf(me)
		if not character or not root then
			return
		end
		local fighter = crew[me]
		-- В сцене заряжания камера у самых рук: боец остаётся целым, тает только то, во что она вошла.
		local scene = if fighter then loading(fighter, now()) else nil
		local close = from ~= nil and scene ~= nil and fighter ~= nil and not fighter.leap
		local function clear(inst: Instance, reach: number)
			for _, part in inst:GetDescendants() do
				if part:IsA("BasePart") then
					local gap: number
					if close then
						-- До поверхности, а не до середины: деталь рядом с камерой ещё не закрывает кадр.
						local at, half = part.CFrame:PointToObjectSpace(eye), part.Size / 2
						gap = (at - at:Max(-half):Min(half)).Magnitude
					else
						gap = (part.Position - eye).Magnitude
					end
					local fade = 1 - (gap - reach) / (if close then 0.25 else 1.4)
					part.LocalTransparencyModifier = math.clamp(fade, 0, 1)
				end
			end
		end
		clear(character, if close then 0.15 else 2.4)
		if fighter then
			clear(fighter.harpoon.model, if close then -1 else 2.8)
		end
	end

	local pull = 0
	local rush = 0 -- линии скорости
	-- Вступление: глаз в упор → рёв в камеру → облёт бойца. k — секунды с начала.
	local function introView(k: number, home: CFrame, dt: number)
		local head = Kraken.face
		local toward = flat(CENTER - home.Position).Unit
		local side = toward:Cross(Vector3.yAxis)
		if k < 1.15 then
			local u = k / 1.15
			local eye = head * Vector3.new(9.5 - 5 * u, 8.6 - 2.4 * u, -15.5 - 1.5 * u)
			local at = Kraken.eye(1):Lerp(Kraken.mouth(), smooth((u - 0.45) / 0.55))
			look(CFrame.lookAt(eye, at), 40 + 8 * u, dt, 9, "eye")
		elseif k < 2.3 then
			local u = smooth((k - 1.15) / 1.15)
			local eye = CENTER
				- toward * (17 + 14 * u)
				- side * 3 * u
				+ Vector3.new(0, 1.6 + 1.5 * u, 0)
			look(
				CFrame.lookAt(eye, CENTER + Vector3.new(0, 4 + 5 * u, 0)),
				62 + 22 * u,
				dt,
				9,
				"roar"
			)
		else
			-- Из-за Кракена к бойцу и вокруг него за плечо.
			local u = smooth((k - 2.3) / 1.1)
			local a = math.pi * (0.78 - 0.62 * u)
			local eye = home.Position
				- toward * math.cos(a) * (10 - 2 * u)
				+ side * math.sin(a) * (10 - 2 * u)
				+ Vector3.new(0, 0.4 + 2.4 * u, 0)
			local at = (home.Position + Vector3.new(0, 1.4, 0)):Lerp(
				CENTER + Vector3.new(0, 7, 0),
				u * u
			)
			if lastKey ~= "orbit" then
				-- Склейка под вспышку: лететь отсюда пришлось бы сквозь самого бойца.
				base = CFrame.lookAt(eye, at)
				if ScreenFx.spaced() then
					ScreenFx.flash(Ui.WHITE, 0.22, 0.25)
				end
			end
			look(CFrame.lookAt(eye, at), 58 + 8 * u, dt, 9, "orbit")
		end
	end

	local function fightView(dt: number)
		local fighter = crew[me]
		local leap = if fighter then fighter.leap else nil
		local fight = own
		local root = rootOf(me)
		if not fight or not root then
			return
		end
		local t = now()
		local home = homeOf(me) or root.CFrame
		local started = INTRO - (fight.begins - t)
		if fight.round == 1 and started < INTRO - 0.15 then
			introView(started, home, dt)
			return
		end
		if fighter and fighter.dodge then
			local dodge = fighter.dodge
			local frame, fov, speed = dodge.shot(t - dodge.begins)
			look(frame, fov, dt, speed, dodge.id .. fight.round)
			return
		end
		local orbit = if fighter then fighter.orbit else nil
		if orbit then
			-- Маяк, спутник, луч.
			local frame, fov, speed, key = orbit.shot(t, home.Position)
			if frame then
				if key ~= lastKey and KrakenOrbit.cuts(key) then
					base, lastKey, ramp = frame, key, 1
					workspace.CurrentCamera.FieldOfView = fov
					KrakenOrbit.flash(key)
				end
				local fast = key == "sky" or key == "fall"
				rush += ((if fast then 1 else 0) - rush) * (1 - math.exp(-14 * dt))
				ui.lines(rush, KrakenShells.color("plasma"))
				steady = if key == "strike" or key == "sky" then 0.6 else 0.15
				look(frame, fov, dt, speed, key)
				steady = 1
				return
			end
		end
		local scene = if fighter then loading(fighter, t) else nil
		if fighter and fighter.blow and scene and not leap then
			local frame, fov, speed, key = KrakenLoad.shot(
				scene,
				gunOf(me, root),
				fighter.harpoon.shell(fighter.blow.ammo),
				home
			)
			steady = if key == "toss" then 0.6 else 0.12
			look(frame, fov, dt, speed, key)
			steady = 1
			return
		end
		if t - boomAt < WIDE then
			local since = t - boomAt
			local frame = blastView(home, since)
			look(frame, 70, dt, if since < 0.05 then 1e6 else 9, "blast")
			rush = 0
			ui.lines(0, CALM)
			return
		end
		-- Последний удар оборвал бой: доигрываем кадр до облёта.
		if fighter and leap then
			local frame, fov, speed =
				KrakenStrike.shot(leap, t, fighter.at, Kraken.face.Position + Vector3.new(0, 6, 0))
			local flying = (t >= leap.throws and t < leap.hits)
				or (leap.style == "zip" and t > leap.hits and t < leap.hits + KrakenStrike.Kick)
			rush += ((if flying then 1 else 0) - rush) * (1 - math.exp(-16 * dt))
			ui.lines(rush, if fighter.blow then strikeColor(fighter.blow) else CALM)
			if frame then
				look(frame, fov, dt, speed, if t < leap.throws then "wind" else "strike")
				return
			elseif speed == 0 then
				-- Миг удара: кадр замер, только дрожит.
				look(base, workspace.CurrentCamera.FieldOfView, dt, 0)
				return
			end
		elseif rush > 0 then
			rush = math.max(0, rush - dt * 6)
			ui.lines(rush, CALM)
		end
		pull += ((if windup > 0 and t > windup - 0.6 then 1 else 0) - pull) * (1 - math.exp(-7 * dt))
		-- Удар прилетел, следующий залп вот-вот: сразу едем в его ракурс.
		local round = fight.round + (if t > fight.begins + fight.volley.hits then 1 else 0)
		local k = if round == fight.round
			then math.clamp((t - fight.begins) / fight.volley.closes, 0, 1)
			else 0
		local frame, fov = overShoulder(home, round, k)
		look(frame * CFrame.new(0, 0, -2.4 * pull), fov - 6 * pull, dt, 5, "round" .. round)
	end

	local function letterbox(size: number, seconds: number)
		for _, one in ui.bars do
			TweenService:Create(
				one,
				TweenInfo.new(seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
				{ Size = UDim2.new(1, Ui.BLEED * 2, size, if size > 0 then Ui.BLEED else 0) }
			):Play()
		end
	end

	-- Начало и конец -----------------------------------------------------------------------------------

	local function close()
		token += 1
		if own then
			veil(nil)
			local fighter = crew[me]
			local orbit = if fighter then fighter.orbit else nil
			if fighter and orbit then
				-- Спутник забирает себе свет: вернуть его надо сразу.
				orbit.destroy()
				fighter.orbit = nil
			end
			KrakenAmmo.clear()
		end
		own, view, skip = nil, nil, nil
		windup = 0
		RunService:UnbindFromRenderStep(CAMERA_STEP)
		KrakenOrbit.keep(false)
		rings.clear()
		ScreenFx.clear()
		for _, inst in props do
			inst:Destroy()
		end
		table.clear(props)
		Poses.acts[me] = nil
		Rubble.clear()
		Rubble.mend()
		KrakenFx.clear()
		Kraken.calm()
		Kraken.foe, Kraken.watch = nil, nil
		letterbox(0, 0.2)
		for _, element in { ui.leave, ui.win, ui.combo, ui.hint, ui.big, ui.small } do
			element.Visible = false
		end
		ui.card.hide()
		ui.count.hide()
		ui.lines(0, CALM)
		-- Вышел посреди прыжка или уворота: сначала на место, иначе камера встанет по перевёрнутому
		-- персонажу. Далеко от места боя — это уже новый персонаж, его не трогаем.
		local fighter, root = crew[me], rootOf(me)
		if fighter and root then
			local home = fighter.home
			if home and (root.Position - home.Position).Magnitude < 20 then
				root.CFrame = home
			end
			fighter.leap, fighter.dodge, fighter.home = nil, nil, nil
		end
		if gui.Enabled then
			gui.Enabled = false
			Cutscene.leave()
		end
	end

	local function fade(value: number, seconds: number)
		TweenService:Create(ui.cover, TweenInfo.new(seconds), { BackgroundTransparency = value })
			:Play()
	end

	-- Затемнение, сервер отпускает персонажа, и снова обычная игра.
	local function finish(mine: number, id: number)
		skip = nil
		fade(0, 0.22)
		task.wait(0.24)
		Leave:FireServer(id)
		local from = os.clock()
		while me:GetAttribute("Casting") and os.clock() - from < 4 do
			task.wait()
		end
		task.wait(0.05)
		if mine ~= token then
			return
		end
		close()
		gui.Enabled = true
		fade(1, 0.3)
		task.delay(0.32, function()
			if not own then
				gui.Enabled = false
			end
		end)
	end

	-- Конец Кракена: крик в упор под молниями → кран вверх по дуге → сверху в водоворот.
	local function flyRound(place: Vector3)
		local from = os.clock()
		local out = flat(place - CENTER)
		local home, far = math.atan2(out.Z, out.X), out.Magnitude
		local sparkAt = 0
		ui.lines(0, CALM)
		letterbox(0.09, 0.4)
		feel("roar", 1)
		view = function(dt: number)
			local t = os.clock() - from
			if t < 1.7 and t > sparkAt then
				-- Молнии по голове, искры и пар изо рта.
				sparkAt = t + 0.2
				local head = Kraken.face
				local a = math.random() * 6.28
				local spot = head * Vector3.new(math.cos(a) * 8, 6 + math.sin(a) * 7, -6)
				local tone = if math.random() < 0.5 then KrakenFx.Hot else CALM
				for _ = 1, 3 do
					local wild =
						Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5)
					KrakenStrike.bolt(spot, spot + wild.Unit * 11, tone:Lerp(Ui.WHITE, 0.4), 0.4)
				end
				KrakenFx.sparks(spot, spot - head.Position, 18, tone, 48)
				ScreenFx.shake(0.3)
			end
			if t < 0.95 then
				local angle = home - 0.35 + 0.25 * t
				local eye = CENTER
					+ Vector3.new(
						math.cos(angle) * (21 - 2 * t),
						4.5,
						math.sin(angle) * (21 - 2 * t)
					)
				look(
					CFrame.lookAt(eye, Kraken.face.Position + Vector3.new(0, 5.5, 0)),
					56,
					dt,
					7,
					"cry"
				)
				return
			end
			local k = smooth((t - 0.95) / 2.1)
			local angle = home - 0.12 + k * 1.5 + t * 0.05
			local radius = far + 6 - 9 * k
			local eye = CENTER
				+ Vector3.new(math.cos(angle) * radius, 5 + 21 * k, math.sin(angle) * radius)
			look(CFrame.lookAt(eye, CENTER + Vector3.new(0, 8 - 8 * k, 0)), 70, dt, 4.5, "crane")
		end
	end

	local voices = {
		step = ping,
		whoosh = whoosh,
		water = plunge,
		slam = boom,
		win = win,
		squish = squish,
	}
	local function present(mine: number, root: BasePart, head: BasePart, prize: Types.KrakenPrize)
		Ui.tone(ui.card.bottom, Ui.MONEY)
		KrakenPrize.play({
			root = root,
			head = head,
			prize = prize,
			level = tonumber(me:GetAttribute("Level")) or 1,
			count = ui.count,
			card = ui.card,
			alive = function()
				return mine == token
			end,
			out = function()
				return Kraken.out
			end,
			look = function(at: CFrame, fov: number, dt: number, speed: number)
				look(at, fov, dt, speed)
			end,
			view = function(frame)
				view = frame
			end,
			skip = function(action)
				skip = action
			end,
			keep = function(inst)
				table.insert(props, inst)
			end,
			splash = function(at, scale)
				Kraken.splash(at, scale)
			end,
			pose = function(name)
				Poses.acts[me] = name
			end,
			play = function(name, speed)
				local one = voices[name]
				if one then
					one.PlaybackSpeed = speed
					one:Play()
				end
			end,
		})
	end

	local function finale(mine: number, id: number, prize: Types.KrakenPrize)
		local root = rootOf(me)
		local character = me.Character
		local head = if character then character:FindFirstChild("Head") else nil
		if not root or not (head and head:IsA("BasePart")) then
			finish(mine, id)
			return
		end
		rings.clear()
		windup = 0
		Kraken.watch = nil
		for _, element in { ui.leave, ui.win, ui.combo, ui.hint } do
			element.Visible = false
		end
		if not prize.won then
			shout(
				"THE KRAKEN GOT AWAY!",
				Ui.BAD,
				3.2,
				if prize.xp > 0 then "+" .. Format.big(prize.xp) .. " XP" else nil
			)
			task.wait(3.4)
			if mine == token then
				finish(mine, id)
			end
			return
		end
		-- Сначала последний удар целиком, потом облёт и надпись.
		task.wait(0.7)
		if mine ~= token then
			return
		end
		local home = homeOf(me)
		flyRound(if home then home.Position else root.Position)
		if mine ~= token then
			return
		end
		shout("KRAKEN DEFEATED!", Ui.ACCENT, 2.6)
		ScreenFx.confetti(60)
		win:Play()
		-- Яйцо вылетит, когда он почти скроется: KrakenPrize ждёт этого сам.
		task.wait(if prize.fish then 2.4 else 4.7)
		if mine ~= token then
			return
		end
		if prize.fish then
			present(mine, root, head, prize)
		else
			shout("HIT THE CIRCLES NEXT TIME!", Ui.WHITE, 2.4)
			task.wait(2.4)
		end
		if mine == token then
			finish(mine, id)
		end
	end

	local function begin(id: number, seed: number, startsAt: number)
		close()
		local root = rootOf(me)
		if not root then
			Leave:FireServer(id)
			return
		end
		local mine = token
		own = {
			id = id,
			seed = seed,
			round = 1,
			begins = startsAt,
			volley = Rules.volley(seed, 1),
			charge = 0,
			perfect = true,
			combo = 0,
			over = false,
		}
		Cutscene.enter({ gui, barGui })
		gui.Enabled = true
		ui.cover.BackgroundTransparency = 1
		ui.leave.Visible = true
		ui.win.Visible = me:GetAttribute("Admin") == true
		base = workspace.CurrentCamera.CFrame
		punch = 0
		-- Сервер уже поставил персонажа, но новое место приходит чуть позже события.
		task.delay(0.15, function()
			if mine == token then
				Kraken.foe = root.Position
			end
		end)
		Kraken.foe = root.Position
		KrakenAmmo.warm()
		view = fightView
		lastKey = ""
		rings.start((own :: Own).volley, seed, 1)
		-- Вступление: рёв в камеру.
		letterbox(0.09, 0.35)
		local roarAt = startsAt - INTRO + 1.15
		Kraken.act(roarAt - 0.75, roarAt + 1.45, function(k, face, move)
			local breath = smooth(k / 0.6) * (1 - smooth((k - 0.62) / 0.16))
			local roar = smooth((k - 0.62) / 0.14) * (1 - smooth((k - 1.75) / 0.4))
			face.breath, face.stretch, face.jaw = breath, 0.8 * breath, 1.2 * roar
			face.shiver, face.throat, face.tongue = roar, 0.3 + 0.8 * roar, roar
			face.brow, face.fins = 1, math.max(0.5 * breath, roar)
			move.pitch, move.lift = -0.4 * breath + 0.1 * roar, 3 * breath + 1.5 * roar
			move.forward, move.flare = -3 * breath + 3 * roar, roar
		end)
		KrakenFx.roar(Kraken.mouth, root.Position, roarAt, roarAt + 0.9)
		task.delay(math.max(0, roarAt - now()), function()
			if mine == token then
				feel("roar", 1)
			end
		end)
		task.delay(math.max(0, startsAt - 1.3 - now()), function()
			if mine == token then
				letterbox(0, 0.5)
				shout("GET READY!", Ui.WHITE, 1.1)
			end
		end)
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function(dt)
			local frame = view
			if frame then
				frame(dt)
				veil(workspace.CurrentCamera.CFrame.Position)
				local fight, fighter = own, crew[me]
				KrakenOrbit.keep(
					fight ~= nil
						and not fight.over
						and fight.volley.ammo == "tracker"
						and not (fighter and fighter.orbit)
				)
			end
		end)
	end

	Join.OnClientEvent:Connect(function(id: any, seed: any, startsAt: any)
		if typeof(id) == "number" and typeof(seed) == "number" and typeof(startsAt) == "number" then
			begin(id, seed, startsAt)
		end
	end)
	End.OnClientEvent:Connect(function(id: any, prize: any)
		local fight = own
		if fight and fight.id == id and not fight.over and typeof(prize) == "table" then
			fight.over = true
			task.spawn(finale, token, id, prize)
		end
	end)
	-- Чужая победа: его яйцо видно и тем, кто не дрался.
	local function witness(owner: Player, prize: Types.KrakenPrize)
		task.wait(KrakenGuest.Before)
		local character = owner.Character
		if character then
			KrakenGuest.show(character, owner, prize, function()
				return owner.Parent ~= nil and owner:GetAttribute("Fighting") == true
			end)
		end
	end
	remote("KrakenEgg").OnClientEvent:Connect(function(owner: any, prize: any)
		if typeof(prize) == "table" then
			witness(owner, prize)
		end
	end)
	-- Сервер отпустил раньше конца: ушёл сам, не тапал или персонаж пересоздан.
	me:GetAttributeChangedSignal("Fighting"):Connect(function()
		local fight = own
		if fight and not fight.over and me:GetAttribute("Fighting") == nil then
			close()
		end
	end)
	me.CharacterAdded:Connect(close)
	ui.win.Activated:Connect(function()
		remote("Admin"):FireServer("krakenWin")
	end)
	ui.leave.Activated:Connect(function()
		local fight = own
		if fight and not fight.over then
			Leave:FireServer(fight.id)
		end
	end)
	attack.button.Activated:Connect(function()
		Join:FireServer()
	end)

	-- Ввод --------------------------------------------------------------------------------------------

	local KEYS = {
		[Enum.KeyCode.Space] = true,
		[Enum.KeyCode.E] = true,
		[Enum.KeyCode.F] = true,
		[Enum.KeyCode.ButtonA] = true,
		[Enum.KeyCode.ButtonR2] = true,
	}
	local function tap(at: Vector2?)
		local fight = own
		if skip then
			skip()
		elseif fight and not fight.over then
			rings.tap(now() - fight.begins, at)
		end
	end
	UserInputService.InputBegan:Connect(function(input: InputObject)
		if not own or UserInputService:GetFocusedTextBox() then
			return
		end
		local kind = input.UserInputType
		if kind == Enum.UserInputType.Touch or kind == Enum.UserInputType.MouseButton1 then
			tap(Vector2.new(input.Position.X, input.Position.Y) - gui.AbsolutePosition)
		elseif KEYS[input.KeyCode] then
			tap(nil)
		end
	end)

	-- Каждый кадр ---------------------------------------------------------------------------------------

	-- Прорвался, а игрок стоит на стекле: взрывом его выбрасывает на берег. Кто всё же остался
	-- в люке, того переставит сервер.
	local function blast()
		local character, root = me.Character, rootOf(me)
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if not root or not humanoid or root.Anchored then
			return
		end
		local offset = root.Position - CENTER
		if flat(offset).Magnitude > K.Radius + 3 or math.abs(offset.Y) > 12 then
			return
		end
		local out = if flat(offset).Magnitude > 0.5 then flat(offset).Unit else Vector3.zAxis
		humanoid.Sit = false
		humanoid.PlatformStand = true
		-- Чем ближе к середине, тем дальше лететь: приземляется за ободом.
		local far = K.Radius + 11 - flat(offset).Magnitude
		root.AssemblyLinearVelocity = out * far * 1.25 + Vector3.new(0, 78, 0)
		root.AssemblyAngularVelocity = out:Cross(Vector3.yAxis) * -7
		ScreenFx.shake(1)
		task.delay(0.8, function()
			humanoid.PlatformStand = false
			humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
		end)
	end

	local sunAt = 0
	local wasOut = true -- вошёл в игру, когда он уже снаружи, — взрыва не было
	local fill, ghostFill = Ui.glide(0.18), Ui.glide(0.9)
	local shown, shownClock = false, ""
	RunService.RenderStepped:Connect(function(dt: number)
		local t = now()
		local openAt, closeAt = attribute("OpenAt"), attribute("CloseAt")
		local most = attribute("MaxHealth")
		local beaten = gate:GetAttribute("Beaten") == true
		local out = t >= openAt and t < closeAt
		if out and not wasOut then
			blast()
		end
		wasOut = out
		-- Гроза стихает, когда побеждённый уже почти под водой.
		if not (out and beaten) then
			sunAt = t + 3.4
		end
		KrakenStorm.step(out and t < sunAt, openAt - t, own ~= nil, dt)
		local fight = own
		if fight then
			KrakenFx.air(Kraken.rage, dt)
			local body = rootOf(me)
			if body and not fight.over then
				Kraken.watch = body.Position
			end
		end
		if fight and not fight.over then
			while t >= fight.begins + fight.volley.length do
				fight.begins += fight.volley.length
				fight.round += 1
				fight.volley = Rules.volley(fight.seed, fight.round)
				fight.charge, fight.perfect = 0, true
				seen += 1
				local fighter = crew[me]
				if fighter then
					reloadWith(fighter, if fight.volley.load then nil else fight.volley.ammo, t)
				end
				rings.start(fight.volley, fight.seed, fight.round)
			end
			rings.step(t - fight.begins)
			-- Подсказка — только пока круги на экране: в кат-сценах она лишняя.
			local since = t - fight.begins
			ui.hint.Visible = seen < 2
				and since > fight.volley.notes[1] - 1.3
				and since < fight.volley.closes
			-- Сервер так и не ответил на залп: рука опускается сама.
			if windup > 0 and t > windup + 0.5 then
				windup = 0
			end
		end
		crewStep(dt)

		-- Кнопка ATTACK.
		local root = rootOf(me)
		local free = not me:GetAttribute("Casting") and not Ui.hasWindow()
		local away = if root then flat(root.Position - CENTER).Magnitude else math.huge
		-- С рыбой в руках внизу ещё кнопка BACKPACK.
		local able = free
			and not beaten
			and t < closeAt - (if most > 0 then F.LastJoin else 0.5)
			and root ~= nil
		attack.set(
			able and t > openAt + F.Rise and away <= F.Reach,
			if me:GetAttribute("Carrying") ~= nil then 26 + 78 * Ui.scale() else 38,
			closeAt - t
		)
		if own or away < 250 and t > openAt - 60 and t < closeAt then
			KrakenAmmo.warm() -- пока собирается гроза: к бою всё уже готово
		end
		-- Далеко — стрелка с его мордой, рядом её сменяет кнопка.
		pointer(
			if able
					and t > openAt + 0.6
					and away > F.Reach
				then CENTER + Vector3.new(0, 9, 0)
				else nil,
			away - F.Reach,
			dt
		)

		-- Здоровье: пока идёт бой и пока Кракен убегает.
		local eye = workspace.CurrentCamera.CFrame.Position
		local visible = most > 0
			and t > openAt
			and t < closeAt + (if beaten then 2.5 else 0)
			and (eye - CENTER).Magnitude < 150
			and (fight == nil or not fight.over or not beaten)
		health.holder.Visible = visible
		if visible then
			local share = attribute("Health") / most
			health.bar.set(fill(share, dt, not shown))
			local late = ghostFill(share, dt, not shown)
			health.tail.Size = UDim2.new(math.clamp(late, 0, 1), -4, 1, -4)
			-- В бою — у самого верха, у остальных — под полосой цели.
			health.holder.Position = UDim2.new(0.5, 0, 0, (if fight then 8 else 70) * Ui.scale())
			local left = math.max(0, math.ceil(closeAt - t))
			local text = if beaten then "0:00" else string.format("%d:%02d", left // 60, left % 60)
			if text ~= shownClock then
				shownClock = text
				health.clock.Text = text
				health.clock.TextColor3 = if left <= 15 then Ui.BAD else Ui.WHITE
			end
		end
		shown = visible
	end)
end

return KrakenFight
