--!strict
-- Бой с Кракеном на экране. Кнопка ATTACK есть у тех, кто подошёл к вылезшему Кракену; нажал — встал
-- в бой там же, где стоял: камера за плечом, в руках гарпунное ружьё (client/Harpoon, стойка —
-- client/GunPose). Залп за залпом тапаешь круги в такт (client/KrakenRings): чем точнее, тем сильнее
-- заряжен гарпун. Потом боец уходит от двух щупалец (client/KrakenDodge, след на земле —
-- client/Rubble), прыгает и стреляет: гарпун летит на верёвке, втыкается, возвращается в ствол, и
-- ружьё перезаряжено; камера и эффекты удара — client/KrakenStrike. Победили —
-- Кракен убегает в яму и выбрасывает яйцо (client/KrakenPrize); ушёл сам — остаётся только опыт.
-- Кнопка и стрелка к люку — client/KrakenCall.
-- Гарпуны и попадания видны всем рядом. Удары, опыт и монстра считает сервер (Systems/Kraken).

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
local Format = require(ReplicatedStorage.Shared.Format)
local GunPose = require(script.Parent.Parent.GunPose)
local Harpoon = require(script.Parent.Parent.Harpoon)
local Kraken = require(script.Parent.Kraken)
local KrakenCall = require(script.Parent.Parent.KrakenCall)
local KrakenDodge = require(script.Parent.Parent.KrakenDodge)
local KrakenPrize = require(script.Parent.Parent.KrakenPrize)
local KrakenRings = require(script.Parent.Parent.KrakenRings)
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
local DEEP = 1.4 -- на сколько студов остриё уходит в шкуру
local CALM = Color3.fromRGB(90, 230, 255) -- незаряженный гарпун
local RELOAD = 0.95 -- секунд на перезарядку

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
	dodge: KrakenDodge.Dodge?, -- уходит от щупалец
	dodged: number, -- выстрел, перед которым уже увернулся (его время)
	stance: GunPose.State,
	reloadAt: number, -- когда начал перезаряжать
	clicked: boolean, -- затвор уже щёлкнул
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
	-- Счёт иксов яйца — там же, где у обычного улова.
	local score = holder(Vector2.new(760, 150), Vector2.new(0.5, 1), UDim2.new(0.5, 0, 0.91, -6), 6)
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
		count = LuckCount.new(gui, score),
		lines = KrakenStrike.lines(gui),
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
	-- Ниже кнопки BACKPACK (её слой 4): нарисованный гарпун не должен закрывать её надпись.
	local attack = KrakenCall.attack(Ui.screen("KrakenAttack", 3))
	local pointer = KrakenCall.pointer(Ui.screen("KrakenPointer", 3))

	local ping = sound("electronicpingshort.wav", 0.4, 1)
	local tick = sound("clickfast.wav", 0.3, 0.8)
	local whoosh = sound("swoosh.wav", 0.55, 1)
	local thump = sound("action_jump_land.mp3", 0.7, 0.6)
	local squish = sound("splat.wav", 0.3, 0.8)
	local boom = sound("bass.wav", 0.55, 1)
	local plunge = sound("impact_water.mp3", 0.35, 0.9)
	local win = sound("victory.wav", 0.5, 1)
	local shot = sound("impact_explosion_03.mp3", 0.3, 1.9)
	local crush = sound("impact_explosion_03.mp3", 0.4, 0.8)
	local clack = sound("clickfast.wav", 0.5, 0.6)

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

	local function strikeColor(blow: Types.KrakenBlow): Color3
		return if blow.crit
			then KrakenRings.Grades.perfect.color
			elseif blow.quality > 0.6 then Ui.ACCENT
			else CALM
	end

	-- Где боец стоит: в прыжке его тело не там.
	local function homeOf(player: Player): CFrame?
		local fighter, root = crew[player], rootOf(player)
		return if fighter and fighter.leap
			then fighter.leap.home
			elseif fighter and fighter.dodge then fighter.dodge.home
			elseif root then root.CFrame
			else nil
	end
	local function feetOf(player: Player): Vector3
		local home = homeOf(player)
		return if home then home.Position - Vector3.new(0, 2.8, 0) else CENTER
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
		local throwsAt = if blow then blow.throwsAt else 0
		if player == me and not blow and fight and not fight.over and fight.charge > 0 then
			throwsAt = fight.begins + fight.volley.throws
		end
		if
			not fighter.dodge
			and not fighter.leap
			and root.Anchored
			and throwsAt > fighter.dodged + 1
			and t >= throwsAt - KrakenDodge.Before
			and t < throwsAt - KrakenDodge.Before * 0.6
		then
			local turn = if player == me and fight then fight.round else (blow and blow.spot or 1)
			local dodge = KrakenDodge.start(root.CFrame, throwsAt, turn)
			fighter.dodge, fighter.dodged = dodge, throwsAt
			for _, hit in dodge.hits do
				Kraken.slam(hit.at, hit.time)
			end
			if player == me then
				rings.clear()
			end
		end
		local dodge = fighter.dodge
		if not dodge then
			return
		end
		if not root.Anchored then
			root.CFrame = dodge.home
			fighter.dodge = nil
			return
		end
		for i, hit in dodge.hits do
			if not hit.done and t >= hit.time then
				hit.done = true
				Rubble.slam(hit.at, CENTER)
				if player == me then
					ScreenFx.shake(0.7)
					punch = 5
					crush.PlaybackSpeed = 0.75 + 0.12 * i
					crush:Play()
				end
			end
		end
		local at, tuck, crouch, over = KrakenDodge.pose(dodge, t)
		root.CFrame = at
		fighter.stance.crouch = crouch
		if tuck > 0 and fighter.stance.tuck <= 0 then
			KrakenStrike.dust(at.Position - Vector3.new(0, 2.6, 0), 0.8)
			if player == me then
				whoosh.PlaybackSpeed = 1.25
				whoosh:Play()
			end
		elseif tuck <= 0 and fighter.stance.tuck > 0 then
			KrakenStrike.dust(at.Position - Vector3.new(0, 2.6, 0), 0.6)
			if player == me then
				thump.PlaybackSpeed = 1.3
				thump:Play()
			end
		end
		fighter.stance.tuck = tuck
		if over then
			fighter.dodge = nil
		end
	end

	-- Прыжок виден у каждого на своём экране: на сервере боец закреплён и стоит на месте.
	local function jump(player: Player, fighter: Fighter)
		local root, t = rootOf(player), now()
		local blow = fighter.blow
		if not root then
			fighter.leap = nil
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
			fighter.leap = KrakenStrike.leap(
				root.CFrame,
				t,
				blow.throwsAt,
				blow.hitsAt,
				blow.quality,
				(blow.spot - 1) % 3 + 1
			)
			KrakenStrike.dust(feetOf(player), 0.8)
		end
		local leap = fighter.leap
		if not leap then
			return
		end
		-- Сервер уже отпустил: дальше его ведёт сама игра.
		if not root.Anchored then
			root.CFrame = leap.home
			fighter.leap = nil
			return
		end
		local at, over = KrakenStrike.pose(leap, t)
		root.CFrame = if over then leap.home else at
		fighter.stance.tuck = if over then 0 else KrakenStrike.tuck(leap, t)
		if over then
			fighter.leap = nil
			KrakenStrike.dust(feetOf(player), 0.7 + 0.5 * leap.power)
			if player == me then
				-- Закреплённый персонаж сам приземления не замечает и так и висит с поджатыми ногами.
				local character = me.Character
				local humanoid = if character
					then character:FindFirstChildOfClass("Humanoid")
					else nil
				if humanoid then
					humanoid:ChangeState(Enum.HumanoidStateType.Running)
				end
				ScreenFx.shake(0.25)
				thump.PlaybackSpeed = 1.1
				thump:Play()
			end
		end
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
		local color = strikeColor(blow)
		local holder = KrakenStrike.impact(at, color, blow.quality, blow.crit, mine, Kraken.splash)
		Kraken.strike(blow.quality, color:Lerp(Ui.WHITE, 0.3))
		KrakenStrike.tally(
			holder,
			(if blow.crit then "CRIT! " else "") .. "-" .. blow.damage,
			if blow.crit then color elseif mine then Ui.ACCENT else Ui.WHITE,
			if mine then 2.6 + 1.6 * blow.quality else 2
		)
		if mine then
			ScreenFx.shake(0.5 + 1.1 * blow.quality)
			ScreenFx.flash(color, 0.06 + 0.1 * blow.quality, 0.3)
			punch = -8 - 9 * blow.quality
			thump.PlaybackSpeed = 0.7 - 0.2 * blow.quality
			thump:Play()
			squish:Play()
			if blow.quality > 0.45 then
				boom.PlaybackSpeed = if blow.crit then 0.8 else 1.05
				boom:Play()
			end
		end
		fighter.stuck = Kraken.face:ToObjectSpace(fighter.at)
	end

	-- Стойка: куда целится, насколько присел, отдача и перезарядка.
	local function stanceStep(player: Player, fighter: Fighter, root: BasePart, dt: number)
		local stance, t = fighter.stance, now()
		local gun = gunOf(player, root)
		local toward = goal(player, 1) - gun.Position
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
		if not fighter.dodge then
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
			if not fighter.leap then
				stance.tuck = 0
			end
		end
		Poses.guns[player] = stance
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
		harpoon.hold(gun, GunPose.bolt(reload))
		-- В стволе; пока перезаряжает — выдвинут и въезжает вместе с затвором.
		local loaded = gun
			* Harpoon.Load
			* CFrame.new(0, 0, -1.1 * (1 - smooth((reload - 0.28) / 0.24)))
		if not fighter.launched then
			local back, color = 0, CALM
			if blow then
				back = if blow.damage > 0
					then (0.3 + 0.7 * blow.quality) * smooth(1 - (blow.throwsAt - t) / 0.4)
					else 0
				color = strikeColor(blow)
			elseif mine then
				back = if windup > 0 then smooth(1 - (windup - t) / 0.4) else 0
				color = if own and own.perfect then KrakenRings.Grades.perfect.color else Ui.ACCENT
			end
			local shiver = back * 0.04
			fighter.at = loaded
				* CFrame.new(math.noise(t * 30, 1) * shiver, math.noise(t * 30, 5) * shiver, 0)
			harpoon.place(fighter.at)
			fighter.aura.place((fighter.at * Harpoon.Core).Position, feetOf(player), back, color)
			-- Луч прицела, пока стоит и целится.
			local steady = not blow and not fighter.dodge and not fighter.leap and reload >= 1
			harpoon.laser(if steady then goal(player, 1) else nil, if mine then color else CALM)
		end
		if not blow or (t < blow.throwsAt and not fighter.launched) then
			return
		end
		if not fighter.launched then
			fighter.launched = true
			fighter.from = CFrame.lookAt(loaded.Position, goal(player, blow.spot))
			fighter.stance.kick = 1
			harpoon.flying(true)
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
		local flight = math.max(0.12, blow.hitsAt - blow.throwsAt)
		local u = math.clamp((t - blow.throwsAt) / flight, 0, 1)
		local mark = goal(player, blow.spot)
		if blow.damage <= 0 then
			-- Все круги мимо: гарпун уходит в воду рядом с головой.
			local side = flat(fighter.from.Position - CENTER).Unit:Cross(Vector3.yAxis)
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
				* CFrame.Angles(0, 0, u * 24)
			harpoon.place(fighter.at)
			harpoon.rope(muzzle, 1.5)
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
			harpoon.rope(muzzle, 0.2)
			return
		end
		local v = math.clamp((since - STICK) / BACK, 0, 1) ^ 1.7
		if v < 1 then
			local at = held.Position:Lerp(loaded.Position, v)
				+ Vector3.new(0, 4 * 2.4 * v * (1 - v), 0)
			fighter.at = CFrame.new(at) * held.Rotation:Lerp(loaded.Rotation, v)
			harpoon.place(fighter.at)
			harpoon.rope(muzzle, 0.4)
			return
		end
		-- Снова в стволе: осталось передёрнуть затвор.
		harpoon.rope(nil, 0)
		harpoon.charge(0, CALM)
		fighter.at = loaded
		fighter.blow, fighter.launched, fighter.landed = nil, false, false
		fighter.reloadAt, fighter.clicked = t, false
	end

	local function drop(player: Player)
		local fighter = crew[player]
		if fighter then
			crew[player] = nil
			Poses.guns[player] = nil
			fighter.harpoon.destroy()
			fighter.aura.destroy()
		end
	end

	local function crewStep(dt: number)
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			local armed = player:GetAttribute("Fighting") == true
				and player:GetAttribute("CastPose") ~= "cheer"
			local eye = workspace.CurrentCamera.CFrame.Position
			local fighter = crew[player]
			-- Последний удар: сначала приземлится, потом опустит ружьё.
			if fighter and fighter.leap then
				armed = true
			end
			if not armed or not root or (root.Position - eye).Magnitude > 170 then
				if fighter and root then
					local home = if fighter.leap
						then fighter.leap.home
						elseif fighter.dodge then fighter.dodge.home
						else nil
					root.CFrame = home or root.CFrame
				end
				drop(player)
				continue
			end
			if not fighter then
				local at = root.CFrame * GunPose.Simple
				local stance = GunPose.rest()
				local fresh: Fighter = {
					harpoon = Harpoon.build(),
					blow = nil,
					launched = false,
					landed = false,
					from = at,
					stuck = at,
					at = at,
					aura = KrakenStrike.aura(),
					leap = nil,
					dodge = nil,
					dodged = 0,
					stance = stance,
					reloadAt = now() + 0.3, -- достал ружьё — передёрнул затвор
					clicked = false,
				}
				fresh.harpoon.charge(0, CALM)
				crew[player] = fresh
				fighter = fresh
			end
			evade(player, fighter)
			jump(player, fighter)
			carry(player, fighter, root, dt)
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
		local eye = root.Position - toward * 7.2 + side * 6.6 + Vector3.new(0, 2.9, 0)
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
		shoulder = CFrame.lookAt(eye, CENTER + Vector3.new(0, 5.2, 0) + side * 1.6)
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
	local rush = 0 -- линии скорости
	local function fightView(dt: number)
		local fighter = crew[me]
		local leap = if fighter then fighter.leap else nil
		local fight = own
		if fighter and fighter.dodge and fight then
			look(KrakenDodge.shot(fighter.dodge), 74, dt, 8)
			return
		end
		-- Последний удар оборвал бой: доигрываем кадр до облёта.
		if fighter and leap and fight then
			local at = now()
			local frame, fov, speed =
				KrakenStrike.shot(leap, at, fighter.at, Kraken.face.Position + Vector3.new(0, 5, 0))
			local flying = at >= leap.throws and at < leap.hits
			rush += ((if flying then 1 else 0) - rush) * (1 - math.exp(-16 * dt))
			ui.lines(rush, if fighter.blow then strikeColor(fighter.blow) else CALM)
			if frame then
				look(frame, fov, dt, speed)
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
		local t = os.clock()
		pull += ((if windup > 0 and now() > windup - 0.6 then 1 else 0) - pull) * (1 - math.exp(
			-7 * dt
		))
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
		Rubble.clear()
		Kraken.foe = nil
		for _, element in { ui.leave, ui.combo, ui.hint, ui.big, ui.small } do
			element.Visible = false
		end
		ui.card.hide()
		ui.count.hide()
		ui.lines(0, CALM)
		-- Вышел посреди прыжка или уворота: сначала на место, иначе камера встанет по перевёрнутому
		-- персонажу. Далеко от места боя — это уже новый персонаж, его не трогаем.
		local fighter, root = crew[me], rootOf(me)
		if fighter and root then
			local home = if fighter.leap
				then fighter.leap.home
				elseif fighter.dodge then fighter.dodge.home
				else nil
			if home and (root.Position - home.Position).Magnitude < 20 then
				root.CFrame = home
			end
			fighter.leap, fighter.dodge = nil, nil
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

	-- Облёт: Кракен мечется, прячет руки и тонет в воронке.
	local function flyRound(place: Vector3)
		local from = os.clock()
		local out = flat(place - CENTER)
		local home, far = math.atan2(out.Z, out.X), out.Magnitude
		ui.lines(0, CALM)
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
			look = look,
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
