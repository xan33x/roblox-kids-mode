--!strict
-- Бой с Кракеном на экране. Кнопка ATTACK есть у тех, кто подошёл к вылезшему Кракену; нажал — встал
-- в бой там же, где стоял: камера за плечом, в руке гарпун. Залп за залпом тапаешь круги в такт
-- (client/KrakenRings): чем точнее, тем сильнее заряжен гарпун. Он летит на верёвке, втыкается, и
-- боец выдёргивает его обратно. Победили — Кракен убегает в яму, а из воронки прямо в руки вылетает
-- монстр; ушёл сам — остаётся только опыт.
-- Гарпуны и попадания видны всем рядом. Удары, опыт и монстра считает сервер (Systems/Kraken).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local CatchCard = require(script.Parent.Parent.CatchCard)
local Config = require(ReplicatedStorage.Shared.Config)
local Cutscene = require(script.Parent.Parent.Cutscene)
local FishArt = require(script.Parent.Parent.FishArt)
local FishFx = require(script.Parent.Parent.FishFx)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Harpoon = require(script.Parent.Parent.Harpoon)
local Kraken = require(script.Parent.Kraken)
local KrakenRings = require(script.Parent.Parent.KrakenRings)
local Poses = require(script.Parent.Poses)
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
local DEEP = 1.4 -- на сколько студов остриё уходит в шкуру
local CALM = Color3.fromRGB(90, 230, 255) -- незаряженный гарпун
local INK = Color3.fromRGB(58, 18, 66)
local TEXTURES = "rbxasset://textures/particles/"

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

local function handOf(player: Player): Vector3?
	local character = player.Character
	local hand = if character
		then character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
		else nil
	return if hand and hand:IsA("BasePart")
		then hand.CFrame * Vector3.new(0, -hand.Size.Y / 2, 0)
		else nil
end

local function sound(id: string, volume: number, speed: number): Sound
	return Ui.new("Sound", {
		SoundId = "rbxasset://sounds/" .. id,
		Volume = volume,
		PlaybackSpeed = speed,
		Parent = SoundService,
	})
end

local function keys(points: { { number } }): NumberSequence
	local out = {}
	for _, point in points do
		table.insert(out, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(out)
end

local function ghost(props: { [string]: any }): Part
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = workspace
	return Ui.new("Part", props)
end

-- Попадание: искры, кольцо удара, чернила и брызги. power 0…1.
local function impact(at: Vector3, color: Color3, power: number): Part
	local holder = ghost({ Size = Vector3.one * 0.4, Position = at, Transparency = 1 })
	local function burst(count: number, props: { [string]: any })
		props.Enabled = false
		props.Rotation = NumberRange.new(0, 360)
		props.Parent = holder
		local emitter = Ui.new("ParticleEmitter", props)
		emitter:Emit(count)
	end
	burst(math.floor(14 + 26 * power), {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.6), color),
		LightEmission = 1,
		LightInfluence = 0,
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(12, 24 + 22 * power),
		Drag = 4,
		Lifetime = NumberRange.new(0.3, 0.75),
		Size = keys({ { 0, 1.1 + power }, { 1, 0 } }),
		ZOffset = 2,
	})
	burst(1, {
		Texture = TEXTURES .. "explosion01_shockwave_main.dds",
		Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.4)),
		LightEmission = 1,
		LightInfluence = 0,
		Speed = NumberRange.new(0),
		Lifetime = NumberRange.new(0.38),
		Size = keys({ { 0, 1 }, { 1, 9 + 9 * power } }),
		Transparency = keys({ { 0, 0.1 }, { 1, 1 } }),
		ZOffset = 1,
	})
	burst(math.floor(8 + 12 * power), {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(INK),
		LightInfluence = 0.7,
		SpreadAngle = Vector2.new(75, 75),
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(9, 20),
		Acceleration = Vector3.new(0, -46, 0),
		Lifetime = NumberRange.new(0.5, 1),
		Size = keys({ { 0, 0.7 }, { 0.3, 1.5 }, { 1, 0.3 } }),
		Transparency = keys({ { 0, 0.1 }, { 1, 0.9 } }),
	})
	burst(math.floor(10 + 14 * power), {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(rgb(226, 248, 255)),
		LightInfluence = 0.6,
		SpreadAngle = Vector2.new(80, 80),
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(12, 26),
		Acceleration = Vector3.new(0, -60, 0),
		Lifetime = NumberRange.new(0.5, 0.95),
		Size = keys({ { 0, 0.55 }, { 1, 0.15 } }),
	})
	Debris:AddItem(holder, 2.4)
	return holder
end

-- Сколько снял: число выпрыгивает из раны и всплывает.
local function tally(holder: Part, text: string, color: Color3, tall: number)
	local board = Ui.new("BillboardGui", {
		Size = UDim2.fromScale(tall * 5, tall),
		AlwaysOnTop = true,
		LightInfluence = 0,
		MaxDistance = 170,
		StudsOffsetWorldSpace = Vector3.new(0, 1.5, 0),
		Parent = holder,
	})
	local label = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		FontFace = Ui.GOTHAM,
		Text = text,
		TextColor3 = color,
		Outline = 4,
		Parent = board,
	})
	local pop = Ui.new("UIScale", { Scale = 0.3, Parent = label })
	TweenService:Create(pop, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = 1 }):Play()
	TweenService:Create(
		board,
		TweenInfo.new(1.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ StudsOffsetWorldSpace = Vector3.new(0, 6.5, 0) }
	):Play()
	task.delay(0.85, function()
		TweenService:Create(pop, TweenInfo.new(0.3), { Scale = 0 }):Play()
	end)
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

-- Кнопка ATTACK внизу по центру: пульсирует, пока Кракена можно бить.
local function buildAttack(gui: ScreenGui): (Frame, TextButton)
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -112),
		Size = UDim2.fromOffset(330, 100),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(holder)
	local beat = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local pulse = Ui.new("UIScale", { Parent = beat })
	Ui.loop(
		pulse,
		TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.07 }
	)
	Ui.sun(beat, rgb(255, 120, 90), 0.55, { Size = UDim2.fromOffset(400, 400), ZIndex = 0 })
	local button = Ui.button({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		Theme = "red",
		Text = "ATTACK!",
		TextHeight = 0.52,
		ZIndex = 2,
		Parent = beat,
	})
	return holder, button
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
	local cover = Ui.new("Frame", {
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 40,
		Parent = gui,
	})
	Ui.fullBleed(gui, cover)
	return {
		leave = leave,
		combo = combo,
		comboText = comboText,
		comboPop = comboPop,
		hint = hint,
		big = big,
		bigPop = Ui.new("UIScale", { Parent = big }),
		small = small,
		smallPop = Ui.new("UIScale", { Parent = small }),
		cover = cover,
		card = CatchCard.new(gui),
	}
end

function KrakenFight.start()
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
	local attackHolder, attack = buildAttack(Ui.screen("KrakenAttack", 4))

	local ping = sound("electronicpingshort.wav", 0.4, 1)
	local tick = sound("clickfast.wav", 0.3, 0.8)
	local whoosh = sound("swoosh.wav", 0.55, 1)
	local thump = sound("action_jump_land.mp3", 0.7, 0.6)
	local squish = sound("splat.wav", 0.3, 0.8)
	local boom = sound("bass.wav", 0.55, 1)
	local plunge = sound("impact_water.mp3", 0.35, 0.9)
	local win = sound("victory.wav", 0.5, 1)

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
	local punch = 0 -- рывок угла обзора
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
		local color = if blow.crit
			then KrakenRings.Grades.perfect.color
			elseif blow.quality > 0.6 then Ui.ACCENT
			else CALM
		local holder = impact(at, color, blow.quality)
		Kraken.strike(blow.quality, color:Lerp(Ui.WHITE, 0.3))
		tally(
			holder,
			(if blow.crit then "CRIT! " else "") .. "-" .. blow.damage,
			if blow.crit then color elseif mine then Ui.ACCENT else Ui.WHITE,
			if mine then 2.6 + 1.6 * blow.quality else 2
		)
		if mine then
			ScreenFx.shake(0.35 + 0.65 * blow.quality)
			ScreenFx.flash(color, 0.06 + 0.1 * blow.quality, 0.3)
			punch = -5 - 6 * blow.quality
			thump.PlaybackSpeed = 0.7 - 0.2 * blow.quality
			thump:Play()
			squish:Play()
			if blow.crit then
				boom:Play()
			end
		end
		fighter.stuck = Kraken.face:ToObjectSpace(fighter.at)
	end

	local function carry(player: Player, fighter: Fighter, hand: Vector3, dt: number)
		local t = now()
		local blow = fighter.blow
		local mine = player == me
		local aim = CFrame.lookAt(hand, goal(player, 1))
		local harpoon = fighter.harpoon
		if not blow then
			-- В руке: чуть дышит, на замахе уходит назад и дрожит от заряда.
			local back = if mine and windup > 0 then smooth(1 - (windup - t) / 0.4) else 0
			local shiver = back * 0.05
			local sway = math.sin(os.clock() * 1.7 + player.UserId % 7) * 0.03
			local held = aim
				* CFrame.Angles(sway, sway * 0.6, 0)
				* CFrame.new(
					math.noise(t * 30, 1) * shiver,
					math.noise(t * 30, 5) * shiver,
					0.9 * back
				)
			fighter.at = CFrame.new(held.Position)
				* fighter.at.Rotation:Lerp(held.Rotation, 1 - math.exp(-14 * dt))
			harpoon.place(fighter.at)
			return
		end
		if t < blow.throwsAt and not fighter.launched then
			Poses.acts[player] = "windup"
			local back = smooth(1 - (blow.throwsAt - t) / 0.4)
			fighter.at = aim * CFrame.new(0, 0, 0.9 * back)
			harpoon.place(fighter.at)
			return
		end
		if not fighter.launched then
			fighter.launched = true
			fighter.from = aim
			Poses.acts[player] = "hurl"
			harpoon.flying(true)
			if mine then
				windup = 0
				punch = 5
				whoosh.PlaybackSpeed = 0.95 + 0.2 * blow.quality
				whoosh:Play()
			end
		end
		-- Опоздавшее событие: полёт короче, но попадание у всех в одно время.
		local flight = math.max(0.12, blow.hitsAt - blow.throwsAt)
		local u = math.clamp((t - blow.throwsAt) / flight, 0, 1)
		local mark = goal(player, blow.spot)
		if blow.damage <= 0 then
			-- Все круги мимо: гарпун уходит в воду рядом с головой.
			local side = flat(hand - CENTER).Unit:Cross(Vector3.yAxis)
			mark = CENTER + side * (if blow.spot % 2 == 0 then 11.5 else -11.5)
		end
		local from = fighter.from.Position
		local way = (mark - from).Unit
		local reach = mark - way * (Harpoon.Tip - DEEP)
		local arc = (mark - from).Magnitude * 0.07
		if not fighter.landed then
			local function path(v: number): Vector3
				return from:Lerp(reach, v) + Vector3.new(0, arc * 4 * v * (1 - v), 0)
			end
			local at = path(u)
			fighter.at = CFrame.lookAt(at, at + (path(u + 0.02) - path(u - 0.02)))
				* CFrame.Angles(0, 0, u * 9)
			harpoon.place(fighter.at)
			harpoon.rope(hand, 1.5)
			if u >= 1 then
				fighter.landed = true
				fighter.stuck = fighter.at
				crash(player, fighter, blow, mark)
				harpoon.flying(false)
			end
			return
		end
		local since = t - math.max(blow.hitsAt, blow.throwsAt + flight)
		local held = if blow.damage > 0 then Kraken.face * fighter.stuck else fighter.stuck
		if since < STICK then
			-- Торчит и звенит, верёвка натянулась.
			local ring = math.exp(-9 * since) * math.sin(since * 70) * 0.09
			fighter.at = held * CFrame.Angles(ring, ring * 0.7, 0)
			harpoon.place(fighter.at)
			harpoon.rope(hand, 0.2)
			if since > STICK - 0.1 then
				Poses.acts[player] = "yank"
			end
			return
		end
		local v = math.clamp((since - STICK) / BACK, 0, 1) ^ 1.7
		if v < 1 then
			local at = held.Position:Lerp(aim.Position, v)
				+ Vector3.new(0, 4 * 2.4 * v * (1 - v), 0)
			fighter.at = CFrame.new(at) * held.Rotation:Lerp(aim.Rotation, v)
			harpoon.place(fighter.at)
			harpoon.rope(hand, 0.4)
			return
		end
		-- Снова в руке.
		harpoon.rope(nil, 0)
		harpoon.charge(0, CALM)
		fighter.at = aim
		fighter.blow, fighter.launched, fighter.landed = nil, false, false
		Poses.acts[player] = nil
	end

	local function drop(player: Player)
		local fighter = crew[player]
		if fighter then
			crew[player] = nil
			Poses.acts[player] = nil
			fighter.harpoon.destroy()
		end
	end

	local function crewStep(dt: number)
		for _, player in Players:GetPlayers() do
			local hand = handOf(player)
			local armed = player:GetAttribute("Fighting") == true
				and player:GetAttribute("CastPose") ~= "cheer"
			local eye = workspace.CurrentCamera.CFrame.Position
			if not armed or not hand or (hand - eye).Magnitude > 170 then
				drop(player)
				continue
			end
			local fighter = crew[player]
			if not fighter then
				local at = CFrame.lookAt(hand, CENTER + Vector3.new(0, 7, 0))
				local fresh: Fighter = {
					harpoon = Harpoon.build(),
					blow = nil,
					launched = false,
					landed = false,
					from = at,
					stuck = at,
					at = at,
				}
				fresh.harpoon.charge(0, CALM)
				crew[player] = fresh
				fighter = fresh
			end
			carry(player, fighter, hand, dt)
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
	end

	Hit.OnClientEvent:Connect(function(player: Instance?, value: any)
		if not (player and player:IsA("Player")) or typeof(value) ~= "table" then
			return
		end
		local blow = value :: Types.KrakenBlow
		local fighter = crew[player :: Player]
		if fighter then
			fighter.blow, fighter.launched, fighter.landed = blow, false, false
			if player ~= me then
				fighter.harpoon.charge(blow.quality, if blow.crit then Ui.PINK else Ui.ACCENT)
			end
		end
	end)

	-- Камера -------------------------------------------------------------------------------------------

	local shoulder = CFrame.identity
	-- За правым плечом; если сзади стена — ближе к ней.
	local function overShoulder(root: BasePart)
		local start = root.Position + Vector3.new(0, 2, 0)
		local toward = flat(CENTER - root.Position).Unit
		local side = toward:Cross(Vector3.yAxis)
		local eye = root.Position - toward * 9.5 + side * 3.6 + Vector3.new(0, 4.6, 0)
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
		shoulder = CFrame.lookAt(eye, CENTER + Vector3.new(0, 7.2, 0) + side * 1.2)
	end

	local function look(at: CFrame, fov: number, dt: number, speed: number)
		local camera = workspace.CurrentCamera
		camera.CameraType = Enum.CameraType.Scriptable
		base = base:Lerp(at, 1 - math.exp(-speed * dt))
		punch *= math.exp(-7 * dt)
		camera.FieldOfView += (fov + punch - camera.FieldOfView) * (1 - math.exp(-14 * dt))
		camera.CFrame = base * ScreenFx.offset(dt)
	end

	local pull = 0
	local function fightView(dt: number)
		local t = os.clock()
		pull += ((if windup > 0 then 1 else 0) - pull) * (1 - math.exp(-7 * dt))
		local sway = Vector3.new(math.sin(t * 0.7) * 0.22, math.sin(t * 0.9) * 0.16, -2.4 * pull)
		look(shoulder * CFrame.new(sway), 64 - 6 * pull, dt, 6)
	end

	-- Начало и конец -----------------------------------------------------------------------------------

	local function close()
		token += 1
		own, view, skip = nil, nil, nil
		windup = 0
		RunService:UnbindFromRenderStep(CAMERA_STEP)
		rings.clear()
		ScreenFx.clear()
		for _, inst in props do
			inst:Destroy()
		end
		table.clear(props)
		Poses.acts[me] = nil
		Kraken.foe = nil
		for _, element in { ui.leave, ui.combo, ui.hint, ui.big, ui.small } do
			element.Visible = false
		end
		ui.card.hide()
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

	-- Облёт: Кракен мечется, прячет руки и тонет в воронке.
	local function flyRound(root: BasePart)
		local from = os.clock()
		local out = flat(root.Position - CENTER)
		local home, far = math.atan2(out.Z, out.X), out.Magnitude
		view = function(dt: number)
			local t = os.clock() - from
			local k = smooth((t - 0.7) / 2)
			local angle = home + k * 0.6 + t * 0.04
			local radius = far + 9.5 + 5 * k
			local eye = CENTER
				+ Vector3.new(math.cos(angle) * radius, 6 + 12 * k, math.sin(angle) * radius)
			look(CFrame.lookAt(eye, CENTER + Vector3.new(0, 7 - 5.5 * k, 0)), 62, dt, 3.5)
		end
	end

	-- Из воронки вылетает светящийся шар, по дуге падает в руки и лопается: внутри монстр.
	local function present(mine: number, root: BasePart, head: BasePart, prize: Types.KrakenPrize)
		local fish = prize.fish
		if not fish then
			return
		end
		local function alive(): boolean
			return mine == token
		end
		local species = Config.FishById[fish.id]
		local tint = FishFx.color(species.rarity)
		local hype = ScreenFx.hype(species.rarity)
		-- Та же величина, что потом над головой (Systems/Carry): подмены не видно.
		local model = FishModel.create(
			fish.id,
			math.max(Fishing.girth(fish.id, fish.size, 8.5), 2.4),
			fish.mutation
		)
		local extents = model:GetExtentsSize()
		local rig, full = FishModel.rig(model), model:GetScale()
		table.insert(props, model)
		local spot = head.Position + Vector3.new(0, head.Size.Y / 2 + extents.Y / 2 + 1.4, 0)
		local toward = flat(CENTER - root.Position).Unit
		local side = toward:Cross(Vector3.yAxis)

		local orb = ghost({
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 2.4,
			Color = tint:Lerp(Ui.WHITE, 0.35),
			Material = Enum.Material.Neon,
			Position = CENTER,
		})
		table.insert(props, orb)
		Ui.new("PointLight", {
			Color = tint,
			Range = 24,
			Brightness = 3,
			Shadows = false,
			Parent = orb,
		})
		local up = Ui.new("Attachment", { Position = Vector3.new(0, 1, 0), Parent = orb })
		local down = Ui.new("Attachment", { Position = Vector3.new(0, -1, 0), Parent = orb })
		Ui.new("Trail", {
			Attachment0 = up,
			Attachment1 = down,
			FaceCamera = true,
			Lifetime = 0.45,
			LightEmission = 0.9,
			LightInfluence = 0,
			Color = ColorSequence.new(tint:Lerp(Ui.WHITE, 0.5), tint),
			Transparency = NumberSequence.new(0.1, 1),
			WidthScale = NumberSequence.new(1, 0),
			Parent = orb,
		})
		Ui.new("ParticleEmitter", {
			Texture = TEXTURES .. "sparkles_main.dds",
			Color = ColorSequence.new(tint:Lerp(Ui.WHITE, 0.6), tint),
			LightEmission = 1,
			LightInfluence = 0,
			Rate = 60,
			Speed = NumberRange.new(2, 7),
			SpreadAngle = Vector2.new(180, 180),
			Lifetime = NumberRange.new(0.3, 0.8),
			Size = keys({ { 0, 0.9 }, { 1, 0 } }),
			Parent = orb,
		})
		Kraken.splash(CENTER, 3)
		plunge.PlaybackSpeed = 1.1
		plunge:Play()
		ScreenFx.shake(0.5)
		-- Кадр: человек и монстр над ним в верхних двух третях, карточка снизу.
		local tall = spot.Y + extents.Y * 0.6 - (root.Position.Y - 1.5)
		local long = math.max(extents.X, extents.Z)
		local away = math.max(tall / (2 * math.tan(math.rad(25)) * 0.58), long * 0.95, 10)
			+ long * 0.3
		local middle = root.Position.Y - 1.5 + tall / 2
		local hero = CFrame.lookAt(
			Vector3.new(0, middle + 1.2, 0)
				+ flat(root.Position + toward * away + side * away * 0.28),
			Vector3.new(0, middle - 0.13 * away, 0) + flat(root.Position)
		)
		local from, LEAP = os.clock(), 1.25
		view = function(dt: number)
			local u = math.clamp((os.clock() - from) / LEAP, 0, 1)
			local at = CENTER:Lerp(spot, u) + Vector3.new(0, 15 * 4 * u * (1 - u), 0)
			orb.CFrame = CFrame.new(at)
			local eye = root.Position + side * 13 + toward * 5 + Vector3.new(0, 5, 0)
			local watch = CFrame.lookAt(eye, at:Lerp(root.Position + Vector3.new(0, 3, 0), 0.25))
			look(watch:Lerp(hero, smooth((u - 0.55) / 0.45)), 60 - 10 * u, dt, 7)
		end
		task.wait(LEAP)
		if not alive() then
			return
		end

		-- Лопнул.
		orb:Destroy()
		Debris:AddItem(impact(spot, tint, 1), 2)
		ScreenFx.flash(tint:Lerp(Ui.WHITE, 0.3), 0.45 + 0.4 * hype, 0.5 + 0.4 * hype)
		ScreenFx.shake(0.5 + 1.3 * hype)
		ScreenFx.confetti(math.floor(30 + 80 * hype))
		if hype > 0.5 then
			ScreenFx.darken(0.3, tint, 0.5)
		end
		boom.PlaybackSpeed = 1.1
		boom:Play()
		win.PlaybackSpeed = 0.9 + 0.3 * hype
		win:Play()
		model.Parent = workspace
		FishFx.attach(model, true, 1.6)
		local shownAt = os.clock()
		local tilt = FishModel.tilt(model)
		view = function(dt: number)
			local t = os.clock() - shownAt
			if t < 0.5 then
				local u = t / 0.5
				model:ScaleTo(full * math.max(0.2, 1 - (1 - u) ^ 3 + math.sin(u * math.pi) * 0.28))
			end
			local turn = CFrame.lookAlong(Vector3.zero, toward + side * 0.45)
			model:PivotTo(
				CFrame.new(spot + Vector3.new(0, math.sin(t * 2.4) * 0.15, 0))
					* CFrame.Angles(0, math.sin(t * 1.1) * 0.5, 0)
					* turn
					* CFrame.Angles(-tilt * smooth(t / 0.4), 0, 0)
			)
			FishModel.animate(rig, t * 1.6)
			look(hero * CFrame.new(math.sin(t * 0.5) * 0.8, 0, -t * 0.12), 50, dt, 8)
		end
		ui.card.bottom.Text = "+0 XP"
		ui.card.show(fish, " KRAKEN MONSTER", prize.isNew)
		local done = false
		task.delay(0.7, function()
			if alive() then
				skip = function()
					done = true
				end
			end
		end)
		local lasts = 4.2 + 1.6 * hype
		local level = "   LEVEL " .. tostring(me:GetAttribute("Level")) .. "!"
		while alive() and not done and os.clock() - shownAt < lasts do
			local t = os.clock() - shownAt
			local got = math.floor(prize.xp * smooth((t - 0.15) / 0.9) + 0.5)
			-- Новый уровень — в той же строке: большая надпись закрывала бы монстра.
			local grew = prize.levels > 0 and t > 1.1
			ui.card.bottom.Text = "+" .. Format.big(got) .. " XP" .. (if grew then level else "")
			ui.card.bottom.TextColor3 = if grew then Ui.GOOD else Ui.WHITE
			task.wait()
		end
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
		for _, element in { ui.leave, ui.combo, ui.hint } do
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
		ScreenFx.flash(Ui.WHITE, 0.35, 0.5)
		flyRound(root)
		-- Сначала видно последний удар, потом надпись.
		task.wait(0.6)
		if mine ~= token then
			return
		end
		shout("KRAKEN DEFEATED!", Ui.ACCENT, 2.6)
		ScreenFx.confetti(60)
		win:Play()
		task.wait(4.7)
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
		ui.hint.Visible = seen < 2
		base = workspace.CurrentCamera.CFrame
		punch = 0
		-- Сервер уже поставил персонажа, но новое место приходит чуть позже события.
		overShoulder(root)
		task.delay(0.15, function()
			if mine == token then
				overShoulder(root)
				Kraken.foe = root.Position
			end
		end)
		Kraken.foe = root.Position
		view = fightView
		rings.start((own :: Own).volley, seed, 1)
		shout("GET READY!", Ui.WHITE, 1.1)
		RunService:BindToRenderStep(CAMERA_STEP, Enum.RenderPriority.Camera.Value + 1, function(dt)
			local frame = view
			if frame then
				frame(dt)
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
	-- Сервер отпустил раньше конца: ушёл сам, не тапал или персонаж пересоздан.
	me:GetAttributeChangedSignal("Fighting"):Connect(function()
		local fight = own
		if fight and not fight.over and me:GetAttribute("Fighting") == nil then
			close()
		end
	end)
	me.CharacterAdded:Connect(close)
	ui.leave.Activated:Connect(function()
		local fight = own
		if fight and not fight.over then
			Leave:FireServer(fight.id)
		end
	end)
	attack.Activated:Connect(function()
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
		local fight = own
		if fight and not fight.over then
			while t >= fight.begins + fight.volley.length do
				fight.begins += fight.volley.length
				fight.round += 1
				fight.volley = Rules.volley(fight.seed, fight.round)
				fight.charge, fight.perfect = 0, true
				seen += 1
				ui.hint.Visible = seen < 2
				rings.start(fight.volley, fight.seed, fight.round)
			end
			rings.step(t - fight.begins)
			-- Сервер так и не ответил на залп: рука опускается сама.
			if windup > 0 and t > windup + 0.5 then
				windup = 0
			end
			if crew[me] and not crew[me].blow then
				Poses.acts[me] = if windup > 0 and t > windup - 0.45 then "windup" else nil
			end
		end
		crewStep(dt)

		-- Кнопка ATTACK.
		local root = rootOf(me)
		local free = not me:GetAttribute("Casting") and not Ui.hasWindow()
		local away = if root then flat(root.Position - CENTER).Magnitude else math.huge
		-- С рыбой в руках внизу ещё кнопка BACKPACK.
		attackHolder.Position =
			UDim2.new(0.5, 0, 1, if me:GetAttribute("Carrying") ~= nil then -112 else -34)
		attackHolder.Visible = free
			and not beaten
			and t > openAt + F.Rise
			and t < closeAt - (if most > 0 then F.LastJoin else 0.5)
			and away <= F.Reach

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
