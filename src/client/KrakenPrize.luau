--!strict
-- Награда за Кракена (Controllers/KrakenFight): он прячется в люк, и вода выбивает оттуда его яйцо.
-- Оно висит на струе над люком, моргает и озирается, пока считаются иксы редкости, размера и
-- мутации — те же, что у обычного улова (HaulScene). Потом падает к победителю, он отскакивает и
-- таращится на него (client/HatchAct), яйцо растёт, трескается, и вылупляется монстр, которого
-- победитель ловит в прыжке. Остальные видят то же яйцо без чисел (client/KrakenGuest). Кто внутри и сколько денег, уже решил сервер (Systems/Kraken).

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CatchCard = require(script.Parent.CatchCard)
local Config = require(ReplicatedStorage.Shared.Config)
local Egg = require(script.Parent.Egg)
local FishFx = require(script.Parent.FishFx)
local FishHold = require(ReplicatedStorage.Shared.FishHold)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local HatchAct = require(script.Parent.HatchAct)
local KrakenStrike = require(script.Parent.KrakenStrike)
local LuckCount = require(script.Parent.LuckCount)
local ScreenFx = require(script.Parent.ScreenFx)
local Suspense = require(script.Parent.Suspense)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local KrakenPrize = {}

local H = Config.Haul
local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight + 0.35, K.Z)
local TEXTURES = "rbxasset://textures/particles/"
local HOVER = 17 -- на какой высоте над люком висит яйцо
local LEAP = 1.05 -- падает в руки
local keys = KrakenStrike.keys

-- Яиц может быть несколько: у каждого бойца своё, поэтому висят они рядом.
local LANES = { 0, 1, -1, 2, -2 }
local function nothing() end
local QUIET = { shake = nothing, flash = nothing, darken = nothing, confetti = nothing } :: any

export type Stage = {
	guest: boolean?, -- чужая награда (client/KrakenGuest): только то, что происходит в мире
	root: BasePart,
	head: BasePart,
	prize: Types.KrakenPrize,
	level: number,
	count: LuckCount.LuckCount,
	card: CatchCard.Card,
	alive: () -> boolean,
	out: () -> number, -- насколько Кракен ещё снаружи
	look: (at: CFrame, fov: number, dt: number, speed: number) -> (),
	view: (frame: (dt: number) -> ()) -> (),
	skip: (action: (() -> ())?) -> (),
	keep: (inst: Instance) -> (), -- уберётся вместе со сценой
	splash: (at: Vector3, scale: number) -> (),
	pose: (name: string?) -> (),
	play: (name: string, speed: number) -> (), -- step, whoosh, water, slam, win, squish
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Моргает сам: закрыт на десятую секунды, иногда дважды подряд.
local function blinks(t: number): boolean
	local beat = t % 1.9
	return beat < 0.1 or (beat > 0.24 and beat < 0.33 and t % 3.8 < 1.9)
end

function KrakenPrize.play(stage: Stage)
	-- Чужое яйцо экран не трясёт и не красит.
	local screen = if stage.guest then QUIET else ScreenFx
	local prize = stage.prize
	local fish, haul = prize.fish, prize.haul
	if not fish or not haul then
		return
	end
	local alive, root = stage.alive, stage.root
	local place: Folder = Ui.new("Folder", { Name = "KrakenPrize", Parent = workspace })
	stage.keep(place)

	local species = Config.FishById[fish.id]
	local tint, hype = FishFx.color(species.rarity), ScreenFx.hype(species.rarity)
	local rank = 1
	for i, r in Config.Rarities do
		if r.id == species.rarity then
			rank = i
		end
	end
	-- Та же величина, что потом над головой (Systems/Carry): подмены не видно.
	local model = FishModel.held(fish)
	stage.keep(model)
	-- Монстра игрок видит впервые: пока висит яйцо, его форма и окраска успевают загрузиться.
	task.spawn(function()
		ContentProvider:PreloadAsync({ model })
	end)
	local extents = model:GetExtentsSize()
	local rig, full, tilt = FishModel.rig(model), model:GetScale(), FishModel.tilt(model)

	local egg = Egg.build(place, Egg.Kraken)
	egg.place(CFrame.new(CENTER - Vector3.new(0, 30, 0)), 0.9)
	local lamp = KrakenStrike.ghost({ Size = Vector3.one * 0.2, Transparency = 1, Parent = place })
	lamp.Position = CENTER
	local glow = Ui.new("PointLight", {
		Color = Ui.WHITE,
		Brightness = 0.6,
		Range = 20,
		Shadows = false,
		Parent = lamp,
	})
	local function edge(y: number): Attachment
		return Ui.new("Attachment", { Position = Vector3.new(0, y, 0), Parent = lamp })
	end
	local wake = Ui.new("Trail", {
		Attachment0 = edge(1.5),
		Attachment1 = edge(-1.5),
		FaceCamera = true,
		Lifetime = 0.4,
		LightEmission = 0.7,
		LightInfluence = 0,
		Color = ColorSequence.new(Ui.WHITE, Color3.fromRGB(150, 90, 230)),
		Transparency = NumberSequence.new(0.35, 1),
		WidthScale = NumberSequence.new(1, 0.1),
		Parent = lamp,
	})
	local drip = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(230, 248, 255)),
		LightEmission = 0.4,
		Rate = 60,
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -40, 0),
		Size = keys({ { 0, 0.45 }, { 1, 0.1 } }),
		Parent = lamp,
	})
	-- Струя, которая держит яйцо.
	local spout = KrakenStrike.ghost({
		Size = Vector3.new(3, 0.1, 3),
		Position = CENTER,
		Transparency = 1,
		Parent = place,
	})
	local jet = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(150, 190, 214)),
		LightInfluence = 1,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(5, 5),
		Speed = NumberRange.new(34, 40),
		Acceleration = Vector3.new(0, -42, 0),
		Lifetime = NumberRange.new(0.7, 1),
		Rotation = NumberRange.new(0, 360),
		Size = keys({ { 0, 2.4 }, { 1, 4 } }),
		Transparency = keys({ { 0, 0.6 }, { 0.6, 0.78 }, { 1, 1 } }),
		Rate = 0,
		Parent = spout,
	})

	local stand = root.Position
	local toward = flat(CENTER - stand).Unit
	local side = toward:Cross(Vector3.yAxis)
	local lane = LANES[prize.lane % #LANES + 1]
	local well = CENTER + side * lane * 6 -- откуда бьёт струя
	local top = well + Vector3.new(0, HOVER + 6 * (prize.lane // #LANES), 0)
	spout.Position = well

	-- 1. Кракен почти скрылся — и вода выстреливает яйцом.
	local waited = os.clock()
	while alive() and stage.out() > 0.3 and os.clock() - waited < 5 do
		task.wait()
	end
	if not alive() then
		return
	end
	stage.play("water", 0.8)
	stage.play("whoosh", 0.7)
	screen.shake(0.9)
	stage.splash(well, 3)
	jet.Rate = 34
	local from = os.clock()
	local size, pulse, lookX, lookY = 0.9, 0, 0, 0
	local shut = true -- глаз открывается, когда яйцо зависло
	stage.view(function(dt: number)
		local t = os.clock() - from
		local u = math.min(1, t / 0.75)
		local rise = 1 - (1 - u) ^ 3
		pulse *= math.exp(-7 * dt)
		local at = well:Lerp(top, rise)
			+ Vector3.new(0, -3 * (1 - rise) + math.sin(t * 2.6) * 0.5 * u, 0)
		-- Вылетает кувырком, а зависнув, смотрит на победителя.
		local eye = stand - toward * 7.5 + side * 5 + Vector3.new(0, 3.2, 0)
		local face = CFrame.lookAt(at, eye:Lerp(stand, 0.3))
		local spin = (1 - smooth(u)) * math.pi * 4
		egg.place(
			face
				* CFrame.Angles(spin, 0, math.sin(t * 5) * 0.09)
				* CFrame.new(math.noise(t * 22, 4) * pulse * 0.6, 0, 0),
			size * (1 + 0.22 * pulse)
		)
		-- Озирается: влево, вправо, потом уставился на игрока.
		local goalX = if t < 1.25 then -0.8 elseif t < 1.75 then 0.8 else math.sin(t * 1.3) * 0.15
		lookX += (goalX - lookX) * (1 - math.exp(-14 * dt))
		lookY += ((if t > 1.75 then -0.5 else 0.1) - lookY) * (1 - math.exp(-10 * dt))
		shut = t < 0.8 or blinks(t)
		egg.eye(lookX, lookY, shut)
		lamp.Position = at
		local zoom = smooth((t - 0.6) / 2.2)
		stage.look(
			CFrame.lookAt(
				eye + toward * 9 * zoom + Vector3.new(0, 3.5 * zoom, 0),
				at - Vector3.new(0, 1.5 + 2.2 * zoom, 0)
			),
			62 - 10 * zoom,
			dt,
			6
		)
	end)
	task.wait(1.25)
	if not alive() then
		return
	end
	wake.Enabled = false

	-- 2. Иксы: редкость по ступеням, потом размер и мутация.
	local total = 1
	local function gain(value: number, color: Color3, power: number, speed: number)
		total *= value
		pulse = 1
		local seen =
			workspace.CurrentCamera:WorldToViewportPoint(lamp.Position - Vector3.new(0, 2.5, 0))
		stage.count.add(value, total, color, seen)
		stage.play("step", speed)
		size += 0.02 + 0.03 * power
		if power > 0.35 then
			screen.shake(0.45 * power)
			stage.splash(well, 1.4 + power)
		end
	end
	for i = 1, rank do
		local r = Config.Rarities[i]
		local color = FishFx.color(r.id)
		local share = (i - 1) / (#Config.Rarities - 1)
		egg.gems(color, share > 0.25)
		glow.Color, glow.Brightness = color, 0.6 + 0.8 * share
		gain(r.income / total, color:Lerp(Ui.WHITE, 0.15), share, 0.8 + i * 0.1)
		if i >= 5 then
			screen.flash(color, 0.12 + 0.12 * share, 0.3)
			screen.darken((share - 0.4) * 0.8, color, 0.25)
		end
		task.wait(H.RarityStep + (if i >= rank - 1 then 0.1 else 0))
		if not alive() then
			return
		end
	end
	local others: { { value: number, color: Color3 } } = {}
	if haul.size > 1 then
		table.insert(others, { value = haul.size, color = Ui.PINK })
	end
	local mutation = Fishing.mutationById(fish.mutation)
	if mutation and haul.mutation > 1 then
		table.insert(others, { value = haul.mutation, color = mutation.color:Lerp(Ui.WHITE, 0.2) })
	end
	for i, one in others do
		gain(one.value, one.color, 0.6, 1 + (rank + i) * 0.08)
		task.wait(H.ChipStep)
		if not alive() then
			return
		end
	end
	total = haul.total
	task.wait(0.4)
	if not alive() then
		return
	end

	-- 3. Струя пропала: яйцо испуганно таращится и падает прямо на победителя.
	local power = math.clamp(math.log10(math.max(1, total)) / 6, 0, 1)
	local palms = stage.head.Position.Y + stage.head.Size.Y / 2 + 1.1
	local feet = stand.Y - 2.8
	-- Кадр: человек и то, что у него над головой, в верхних двух третях; надписи снизу.
	local function shot(high: number, wide: number): CFrame
		local tall = palms + high - feet
		local away = math.max(tall / (2 * math.tan(math.rad(25)) * 0.58), wide * 0.95, 11)
			+ wide * 0.3
		local middle = feet + tall / 2
		return CFrame.lookAt(
			Vector3.new(0, middle + 1.2, 0) + flat(stand + toward * away + side * away * 0.28),
			Vector3.new(0, middle - 0.13 * away, 0) + flat(stand)
		)
	end
	local fighter = root.Parent
	local act = if fighter and fighter:IsA("Model")
		then HatchAct.new(fighter, root, { sound = stage.play, shake = screen.shake })
		else nil
	if act then
		place.Destroying:Connect(act.stop)
	end
	local under = if act then feet + HatchAct.BASE else palms -- где низ яйца
	-- Кадр сценки: и рыбак, и яйцо или монстр рядом с ним. low — доля экрана под надписи.
	local function framed(low: number): CFrame
		local f = (act :: HatchAct.Act).frame()
		local view = workspace.CurrentCamera.ViewportSize
		local half = math.tan(math.rad(25))
		local usable = 0.88 - low
		local away = math.max(
			f.high / (2 * half * usable),
			f.wide / (2 * half * 0.8 * view.X / math.max(1, view.Y)),
			11
		) + f.wide * 0.08
		local y = f.bottom + f.high / 2 - (0.38 - usable / 2) * 2 * away * half
		local aim = Vector3.new(f.center.X, y, f.center.Z)
		return CFrame.lookAt(aim + toward * away + side * away * 0.36 + Vector3.new(0, 1, 0), aim)
	end
	jet.Rate = 0
	wake.Enabled = true
	wake.Color = ColorSequence.new(tint:Lerp(Ui.WHITE, 0.5), tint)
	stage.play("whoosh", 1.1)
	stage.pose("carry")
	local grown = size
	local start = lamp.Position
	local caught = shot(egg.height * grown, egg.height * grown)
	local scared = false
	from = os.clock()
	stage.view(function(dt: number)
		local u = math.clamp((os.clock() - from) / LEAP, 0, 1)
		local high = egg.height * grown
		local goal = Vector3.new(stand.X, under + high / 2, stand.Z)
		-- На миг зависает наверху и рушится вниз.
		local v = u * u
		local at = start:Lerp(goal, v) + Vector3.new(0, 4 * 5 * u * (1 - u), 0)
		egg.place(
			CFrame.lookAt(at, at + flat(caught.Position - at))
				* CFrame.Angles(-math.pi * 2 * smooth(u), 0, 0),
			grown
		)
		egg.eye(math.sin(u * 30) * 0.7, 0.4, false)
		lamp.Position = at
		if act then
			act.watch(at, high * 0.4, high)
			if u > 0.34 and not scared then
				scared = true
				act.startle()
			end
			act.step(dt)
			caught = framed(0.3)
		end
		local watch = CFrame.lookAt(caught.Position + Vector3.new(0, 2, 0), at)
		stage.look(watch:Lerp(caught, smooth((u - 0.6) / 0.4)), 56, dt, 7)
	end)
	task.wait(LEAP)
	if not alive() then
		return
	end

	-- 4. Поймал. Трещина за трещиной: растёт, жмурится от каждой, дрожит.
	wake.Enabled, drip.Rate = false, 0
	if not act then
		stage.play("slam", 0.8)
	end
	screen.shake(0.4)
	KrakenStrike.dust(Vector3.new(stand.X, feet, stand.Z), 1)
	local final = grown * (if act then 1.08 + 0.95 * power else 1.12 + 1.6 * power)
	local crackTime = Suspense.seconds(fish)
	local swell, cracked = grown, os.clock()
	local bump = 0 -- толчок изнутри
	from = os.clock()
	stage.view(function(dt: number)
		local t = os.clock() - from
		local k = math.min(1, t / crackTime)
		local tremble = Suspense.tremble(k)
		bump *= math.exp(-9 * dt)
		swell += (grown + (final - grown) * Suspense.swell(k) - swell) * (1 - math.exp(-12 * dt))
		local high = egg.height * swell
		local jitter = Vector3.new(math.noise(t * 30, 2), math.noise(t * 30, 9), 0)
			* tremble
			* 0.36
			* swell
		local drift = if act then math.sin(t * 2.2) * 0.16 else 0
		local at = Vector3.new(stand.X, under + high / 2 + drift, stand.Z)
		local frame
		if act then
			act.watch(at, high * 0.4, high)
			act.tension(k)
			act.step(dt)
			frame = framed(0.3)
		else
			frame = shot(high, high)
		end
		egg.place(
			CFrame.lookAt(at, at + flat(frame.Position - at))
					* CFrame.Angles(0, 0, math.sin(t * 28) * 0.06 * tremble + 0.16 * bump)
				+ jitter,
			swell * (1 + math.sin(t * 24) * 0.02 * tremble + 0.07 * math.abs(bump))
		)
		egg.eye(math.noise(t * 6, 3) * 1.6, math.noise(t * 6, 8) * 1.2, os.clock() - cracked < 0.16)
		lamp.Position = at
		glow.Brightness = 0.7 + 1.1 * k
		stage.look(frame, 50, dt, 9)
	end)
	-- Сколько это денег, до раскрытия не показываем: на экране только общий икс.
	local lean = 1
	local whole = Suspense.run(crackTime, alive, function(i)
		egg.crack(i)
		if act then
			act.crack()
		end
		cracked = os.clock()
		stage.play("squish", 0.7 + i * 0.15)
		stage.play("slam", 0.9 + i * 0.12)
		screen.shake(0.2 + 0.12 * i + 0.4 * power)
		if hype > 0.4 then
			screen.darken(hype * i / 3, tint, 0.25)
		end
	end, function(strong)
		lean = -lean
		bump = lean * (0.5 + 0.5 * strong)
		if act then
			act.knock(strong)
		end
		cracked = os.clock()
		stage.play("squish", 0.5 + 0.3 * strong)
		screen.shake(0.06 + 0.16 * strong)
	end)
	if not whole then
		return
	end

	-- 5. Вылупился.
	egg.burst(1 + 0.5 * hype)
	glow:Destroy() -- вблизи выжигает лицо; дальше светит только FishFx
	stage.count.hide()
	screen.flash(tint:Lerp(Ui.WHITE, 0.3), 0.45 + 0.4 * hype, 0.5 + 0.4 * hype)
	screen.shake(0.5 + 1.3 * hype)
	screen.confetti(math.floor(40 + 80 * hype))
	screen.darken(if hype > 0.5 then 0.3 else 0, tint, 0.5)
	stage.play("slam", 1.1)
	stage.play("win", 0.9 + 0.3 * hype)
	local hold = if act and fighter then FishHold.of(model, fighter :: Model) else nil
	model:PivotTo(CFrame.new(lamp.Position))
	model.Parent = place
	FishFx.attach(model, true, 1.6)
	if act and hold then
		act.release(model, hold, lamp.Position)
	end
	local spot = Vector3.new(stand.X, palms + 0.3 + extents.Y / 2, stand.Z)
	local hero = shot(extents.Y * 1.1 + 0.3, math.max(extents.X, extents.Z))
	from = os.clock()
	local shownAt = from
	local space = 0.3 -- доля экрана под надписями
	local cuts = 0 -- сколько смен кадра уже было
	stage.view(function(dt: number)
		local t = os.clock() - shownAt
		if t < 0.5 then
			local u = t / 0.5
			model:ScaleTo(full * math.max(0.2, 1 - (1 - u) ^ 3 + math.sin(u * math.pi) * 0.28))
		end
		FishModel.animate(rig, t * 1.6)
		if act then
			act.step(dt)
			space += ((if act.caught() then 0.42 else 0.14) - space) * (1 - math.exp(-6 * dt))
			local cut = act.cuts() ~= cuts
			cuts = act.cuts()
			local film, fov = act.shot()
			if film then
				stage.look(film, fov, dt, 1000)
				return
			end
			if cut then
				space = 0.42
			end
			stage.look(framed(space), 50, dt, if cut then 1000 else 7)
			return
		end
		model:PivotTo(
			CFrame.new(spot + Vector3.new(0, math.sin(t * 2.4) * 0.15, 0))
				* CFrame.Angles(0, math.sin(t * 1.1) * 0.5, 0)
				* CFrame.lookAlong(Vector3.zero, toward + side * 0.45)
				* CFrame.Angles(-tilt * smooth(t / 0.4), 0, 0)
		)
		stage.look(hero * CFrame.new(math.sin(t * 0.5) * 0.8, 0, -t * 0.12), 50, dt, 8)
	end)
	-- Кто это и сколько стоит — в миг, когда он его поймал.
	while act and alive() and not act.held() and os.clock() - shownAt < 5 do
		task.wait()
	end
	if not alive() then
		return
	end
	local countAt = os.clock()
	stage.card.bottom.Text = "+$0"
	-- У редкости «monster» это слово уже есть: «MONSTER KRAKEN», а не «MONSTER KRAKEN MONSTER».
	local monster = Config.FishById[fish.id].rarity == "monster"
	stage.card.show(fish, if monster then " KRAKEN" else " KRAKEN MONSTER", prize.isNew)
	local done = false
	task.delay(if act then 0.5 else 0.7, function()
		if alive() then
			stage.skip(function()
				done = true
			end)
		end
	end)
	local lasts = (if act then 3.4 else 4) + 1.6 * hype
	while alive() and not done and os.clock() - countAt < lasts do
		local t = os.clock() - countAt
		local k = smooth((t - 0.15) / 0.9)
		-- Опыт и новый уровень — в той же строке: большая надпись закрывала бы монстра.
		stage.card.bottom.Text = "+$"
			.. Format.big(math.floor(haul.cash * k + 0.5))
			.. "   +"
			.. Format.big(math.floor(prize.xp * k + 0.5))
			.. " XP"
			.. (if prize.levels > 0 and t > 1.1 then "   LEVEL " .. stage.level .. "!" else "")
		task.wait()
	end
	stage.skip(nil)
end

return KrakenPrize
