--!strict
-- Рыбу вытаскивают из воды (Controllers/Cast, после икринки). Всё в мире, в 3D:
--   рывки — двойник тянет, удочка гнётся, под водой кружит настоящая рыба, тапы тянут её ближе;
--   прыжок — столб воды, рыба летит дугой с замедлением и падает в поднятые руки;
--   иксы — точность, серия и рывок вылетают по одному и схлопываются в общий, сыплются монеты.
-- Сколько тапов засчитано и сколько денег — решает сервер (Systems/Fishing).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local FishFx = require(script.Parent.FishFx)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local RodBend = require(script.Parent.RodBend)
local ScreenFx = require(script.Parent.ScreenFx)
local SeaFx = require(script.Parent.SeaFx)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local HaulScene = {}

local H = Config.Haul
local WATER = Config.Harbor.WaterLevel
local WHITE = Color3.new(1, 1, 1)
local LEAP = 1.55 -- секунд летит рыба
local EDGE = Config.Harbor.Pier.StemLength + Config.Harbor.Pier.BarWidth -- край пирса, дальше вода
-- Цвет ступени рывка: ×1 → ×3.
local STEP_COLOR = {
	Color3.fromRGB(230, 238, 250),
	Color3.fromRGB(130, 236, 120),
	Color3.fromRGB(70, 226, 240),
	Color3.fromRGB(190, 120, 255),
	Color3.fromRGB(255, 190, 50),
}

-- Что сцене нужно от катсцены заброса.
export type Stage = {
	gui: ScreenGui,
	stand: Vector3, -- точка на пирсе, где стоит двойник
	land: Vector3, -- куда упал крючок
	hook: Model,
	rod: RodBend.Rod?,
	alive: () -> boolean,
	view: (frame: ((dt: number) -> ())?) -> (), -- кадр сцены
	tap: (action: (() -> ())?) -> (), -- что делает тап
	pose: (name: string) -> (),
	tug: () -> (), -- двойник дёрнул удочку
	pull: () -> (), -- сообщить серверу о рывке
	cut: () -> (), -- рыба в руках: леска больше не нужна
	ask: () -> (), -- вытащил: пусть сервер посчитает
	haul: () -> Types.HaulResult?, -- его ответ
}

local function sound(id: string, volume: number): Sound
	return Ui.new("Sound", {
		SoundId = "rbxasset://sounds/" .. id,
		Volume = volume,
		Parent = SoundService,
	})
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function icon(value: number): string
	return "×" .. string.format("%.4g", value)
end

-- Интерфейс рывка ----------------------------------------------------------------------------

local function buildUi(gui: ScreenGui)
	local root = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.91, -18),
		Size = UDim2.fromOffset(660, 190),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	Ui.scaled(root)
	local call = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(360, 46),
		Size = UDim2.fromOffset(430, 88),
		Outline = 6,
		ZIndex = 3,
		Parent = root,
	})
	local callScale = Ui.new("UIScale", { Parent = call })
	local hand = Ui.icon("hand", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(104, 46),
		Size = UDim2.fromOffset(124, 124),
		ZIndex = 4,
		Parent = root,
	})
	-- Шкала рывка: по ней едет рыба, на ступенях — значки иксов, они загораются.
	local bar = Ui.bar({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -14),
		Size = UDim2.fromOffset(580, 40),
		Parent = root,
	}, STEP_COLOR[1])
	Ui.border(bar.frame, Ui.WHITE, 5)
	local most = H.Pull[#H.Pull][1]
	local badges: { any } = {}
	for i, row in H.Pull do
		if i == 1 then
			continue
		end
		local side = 58 + i * 5
		local badge = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(row[1] / most, 0.5),
			Size = UDim2.fromOffset(side, side),
			BackgroundColor3 = Ui.GREY,
			ZIndex = 3,
			Parent = bar.frame,
		})
		Ui.round(badge, UDim.new(0.5, 0))
		Ui.border(badge, Ui.INK, 5)
		Ui.volume(badge, 0.1)
		Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.48),
			Size = UDim2.fromScale(0.86, 0.56),
			Text = icon(row[2]),
			Outline = 3,
			ZIndex = 4,
			Parent = badge,
		})
		badges[i] = { frame = badge, scale = Ui.new("UIScale", { Parent = badge }) }
	end
	local runner = Ui.icon("fish", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0, 0.5),
		Size = UDim2.fromOffset(86, 86),
		ZIndex = 5,
		Flip = true,
		Parent = bar.frame,
	})
	return {
		root = root,
		call = call,
		callScale = callScale,
		hand = hand,
		bar = bar,
		badges = badges,
		runner = runner,
		most = most,
	}
end

-- Монеты -----------------------------------------------------------------------------------------

type Coin = { part: BasePart, at: Vector3, speed: Vector3, spin: Vector3, floor: number }

local function burst(folder: Instance, at: Vector3, count: number, floor: number): { Coin }
	local coins: { Coin } = {}
	for _ = 1, count do
		local d = 0.55 + math.random() * 0.4
		local part = Ui.new("Part", {
			Name = "Coin",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.14, d, d),
			Position = at,
			Color = Color3.fromRGB(255, 200 + math.random(-20, 20), 54),
			Material = Enum.Material.Metal,
			Reflectance = 0.25,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = folder,
		})
		local a = math.random() * math.pi * 2
		local out = 3 + math.random() * 7
		table.insert(coins, {
			part = part,
			at = at,
			speed = Vector3.new(
				math.cos(a) * out,
				9 + math.random() * 10,
				math.sin(a) * out * 0.7 + 2
			),
			spin = Vector3.new(
				math.random() * 14 - 7,
				math.random() * 14 - 7,
				math.random() * 14 - 7
			),
			floor = floor,
		})
	end
	return coins
end

local function moveCoins(coins: { Coin }, dt: number)
	for _, coin in coins do
		coin.speed -= Vector3.new(0, 38 * dt, 0)
		coin.at += coin.speed * dt
		if coin.at.Z > EDGE then
			if coin.at.Y < WATER then
				coin.part.Transparency = 1 -- улетела за край и утонула
			end
		elseif coin.at.Y < coin.floor and coin.speed.Y < 0 then
			coin.at = Vector3.new(coin.at.X, coin.floor, coin.at.Z)
			coin.speed *= Vector3.new(0.55, -0.38, 0.55)
			coin.spin *= 0.6
		end
		local turn = coin.spin * dt
		coin.part.CFrame = CFrame.new(coin.at)
			* coin.part.CFrame.Rotation
			* CFrame.Angles(turn.X, turn.Y, turn.Z)
	end
end

-- Иксы в мире ------------------------------------------------------------------------------------

type Chip = { board: BillboardGui, anchor: Attachment, scale: UIScale, value: TextLabel }

local function chip(at: Vector3, title: string, value: string, color: Color3, height: number): Chip
	local anchor = Ui.new("Attachment", { Parent = workspace.Terrain })
	anchor.WorldPosition = at
	local board = Ui.new("BillboardGui", {
		Name = "Chip",
		Size = UDim2.fromScale(height * 3.4, height),
		LightInfluence = 0,
		Parent = anchor, -- вне детали или точки крепления движок надпись не рисует
	})
	local body = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = board,
	})
	local scale = Ui.new("UIScale", { Scale = 0.01, Parent = body })
	local function line(text: string, y: number, h: number, tint: Color3): TextLabel
		local label = Ui.label({
			Position = UDim2.fromScale(0, y),
			Size = UDim2.fromScale(1, h),
			Text = text,
			TextColor3 = tint,
			Outline = 6,
			Parent = body,
		})
		return label
	end
	if title ~= "" then
		line(title, 0, 0.32, WHITE)
	end
	local big = line(value, if title ~= "" then 0.32 else 0, if title ~= "" then 0.68 else 1, color)
	return { board = board, anchor = anchor, scale = scale, value = big }
end

local function popIn(c: Chip, from: number)
	c.scale.Scale = from
	TweenService:Create(
		c.scale,
		TweenInfo.new(0.26, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()
end

-- Сцена ------------------------------------------------------------------------------------------

local ui: any = nil
local sounds: { [string]: Sound } = {}
local folder: Folder? = nil
local chips: { Chip } = {}
local churn: SeaFx.Churn? = nil

-- Убрать всё, что сцена поставила в мир. Зовётся и при обычном конце, и при обрыве.
function HaulScene.clear()
	if ui then
		ui.root.Visible = false
	end
	if churn then
		churn.stop()
		churn = nil
	end
	for _, c in chips do
		c.board:Destroy()
		c.anchor:Destroy()
	end
	table.clear(chips)
	if folder then
		folder:Destroy()
		folder = nil
	end
end

function HaulScene.play(stage: Stage, caught: Types.CatchResult, streak: number)
	HaulScene.clear()
	ui = ui or buildUi(stage.gui)
	if not next(sounds) then
		sounds.tug = sound("clickfast.wav", 0.5)
		sounds.step = sound("electronicpingshort.wav", 0.6)
		sounds.whoosh = sound("swoosh.wav", 0.8)
		sounds.water = sound("impact_water.mp3", 1)
		sounds.slam = sound("bass.wav", 0.9)
		sounds.win = sound("victory.wav", 0.55)
	end
	local function play(name: string, speed: number)
		sounds[name].PlaybackSpeed = speed
		sounds[name]:Play()
	end
	local alive = stage.alive
	local rod = stage.rod
	local camera = workspace.CurrentCamera
	local place = Ui.new("Folder", { Name = "Haul", Parent = workspace })
	folder = place

	local info = Config.FishById[caught.fish.id]
	local tint = FishFx.color(info.rarity)
	local fish = FishModel.create(
		caught.fish.id,
		math.max(Fishing.girth(caught.fish.id, caught.fish.size, 9), 2.4),
		caught.fish.mutation
	)
	local extents = fish:GetExtentsSize()
	local tilt = FishModel.tilt(fish)
	local long = math.max(extents.X, extents.Y, extents.Z)
	fish.Parent = place
	FishFx.attach(fish, true, 1.6)
	local rig = FishModel.rig(fish)
	-- Свет редкости под водой: выдаёт, что поднимается что-то особенное.
	local glow = Ui.new("PointLight", {
		Color = tint,
		Brightness = 1.6,
		Range = 9 + long,
		Shadows = false,
		Parent = fish:FindFirstChildWhichIsA("BasePart", true),
	})

	local function mouth(cf: CFrame): Vector3
		return (cf * CFrame.new(0, 0, -extents.Z / 2)).Position
	end
	local function putHook(at: Vector3)
		stage.hook:PivotTo(CFrame.new(at + Vector3.new(0, 1.6, 0)))
	end

	-- 1. Рывки. Камера за плечом: видно залив, удочку и рыбу под водой.
	local stand = stage.stand
	local far = stage.land:Lerp(stage.stand * Vector3.new(1, 0, 1), 0.26)
	local near = Vector3.new(stand.X, WATER, stand.Z + 17)
	local taps, step = 0, 1
	local pulled = 0 -- 0 — далеко, 1 — у пирса; догоняет тапы плавно
	local shake = 0
	local from = os.clock()
	local spot = far
	local wet = SeaFx.churn(1.1 + long * 0.13)
	churn = wet
	stage.pose("haul")
	if rod then
		rod.goal = 0.9
		rod.kick(6)
	end
	ui.bar.set(0, STEP_COLOR[1])
	for _, badge in ui.badges do
		badge.frame.BackgroundColor3 = Ui.GREY
	end
	ui.root.Visible = true
	local hype = ScreenFx.hype(info.rarity)

	local eyeA = stand + Vector3.new(6.2, 5.6, -9.5)
	camera.CFrame = CFrame.lookAt(eyeA, stand + Vector3.new(-2, 2.5, 16))
	camera.FieldOfView = 66
	local rippleAt = 0
	stage.view(function(dt: number)
		local t = os.clock() - from
		local want = math.clamp(taps / ui.most, 0, 1) * 0.75 + math.min(t / H.PullTime, 1) * 0.25
		pulled += (want - pulled) * (1 - math.exp(-5 * dt))
		shake *= math.exp(-9 * dt)
		-- Рыба мечется восьмёркой и всплывает ближе к пирсу.
		local wide = 6.5 - 4 * pulled
		local base = far:Lerp(near, pulled)
		local a = t * 3.1
		spot = base + Vector3.new(math.sin(a) * wide, 0, math.sin(a * 2) * wide * 0.4)
		local ahead = Vector3.new(math.cos(a) * wide, 0.12, math.cos(a * 2) * wide * 0.8 - 1.5).Unit
		local depth = 1.4 + long * 0.32 + 2.2 * (1 - pulled)
		local cf = CFrame.lookAlong(spot + Vector3.new(0, WATER - depth, 0), ahead)
		fish:PivotTo(cf * CFrame.Angles(0, 0, math.sin(a * 1.6) * 0.35))
		FishModel.animate(rig, t * 2.2)
		wet.part.Position = Vector3.new(spot.X, WATER + 0.7, spot.Z)
		wet.power(0.25 + 0.55 * pulled + shake * 0.4)
		putHook(Vector3.new(spot.X, WATER - 1.4, spot.Z))
		if t > rippleAt then
			rippleAt = t + 0.55 - 0.25 * pulled
			SeaFx.splash(spot, 0.7 + 0.5 * pulled)
		end
		if rod then
			-- Кончик смотрит на рыбу и вверх; рывок задирает удочку.
			local flat = (spot - stand) * Vector3.new(1, 0, 1)
			rod.aim = flat.Unit + Vector3.new(0, 0.85 + 0.45 * shake, 0)
			rod.goal = 1.05 + 0.5 * pulled + math.noise(t * 5, 3) * 0.18
		end
		-- Камера чуть едет вперёд и вздрагивает от рывков.
		local jolt = Vector3.new(math.noise(t * 22, 1), math.noise(t * 22, 7), 0) * shake * 0.6
		local eye = eyeA + Vector3.new(-0.8 * pulled, -0.5 * pulled, 2.2 * pulled) + jolt
		local aim = stand + Vector3.new(-2, 2.6, 16):Lerp(Vector3.new(0, 1.6, 15), pulled)
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, aim), 1 - math.exp(-8 * dt))
		camera.FieldOfView += (66 - 10 * pulled - 4 * shake - camera.FieldOfView) * (1 - math.exp(
			-8 * dt
		))
		ui.callScale.Scale = 1 + 0.06 * math.sin(t * 16)
		ui.hand.Rotation = -8 + 16 * math.sin(t * 20)
		-- Шкала догоняет тапы плавно, рыба подпрыгивает на ней.
		local at = ui.bar.fill.Size.X.Scale
		at += (math.min(1, taps / ui.most) - at) * (1 - math.exp(-14 * dt))
		ui.bar.set(at)
		ui.runner.Position = UDim2.new(at, 0, 0.5, -10 * shake * math.abs(math.sin(t * 18)))
		ui.runner.Rotation = math.sin(t * 14) * (6 + 14 * shake)
	end)
	stage.tap(function()
		taps += 1
		stage.pull()
		stage.tug()
		shake = math.min(1.2, shake + 0.5)
		if rod then
			rod.kick(7)
		end
		play("tug", 0.9 + math.min(taps, 20) * 0.03)
		local _, now = Fishing.pullStep(taps)
		if now > step then
			step = now
			play("step", 0.9 + step * 0.14)
			ui.call.Text = if step == #H.Pull
				then icon(H.Pull[step][2]) .. " MAX!"
				else icon(H.Pull[step][2]) .. " PULL!"
			ui.call.TextColor3 = STEP_COLOR[step]
			ui.bar.set(ui.bar.fill.Size.X.Scale, STEP_COLOR[step])
			local badge = ui.badges[step]
			badge.frame.BackgroundColor3 = STEP_COLOR[step]
			badge.scale.Scale = 1.7
			TweenService:Create(
				badge.scale,
				TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			):Play()
			ScreenFx.shake(0.25 + step * 0.12)
			SeaFx.splash(spot, 1.2)
		end
	end)
	ui.call.Text = "TAP FAST!"
	ui.call.TextColor3 = WHITE
	task.wait(H.PullTime)
	if not alive() then
		return
	end

	-- 2. Прыжок: столб воды, дуга с зависанием наверху, поднятые руки.
	stage.tap(nil)
	stage.ask()
	ui.root.Visible = false
	play("water", 0.7)
	play("whoosh", 0.7)
	ScreenFx.shake(0.6 + 0.9 * hype)
	ScreenFx.flash(tint:Lerp(WHITE, 0.4), 0.25 + 0.35 * hype, 0.5)
	local out = Vector3.new(spot.X, WATER, spot.Z)
	SeaFx.geyser(out, math.clamp(0.8 + long * 0.13, 1.1, 2.1))
	wet.stop()
	churn = nil
	if rod then
		rod.aim = Vector3.new(0, 1, 0.35)
		rod.goal = 0.15
		rod.kick(-26)
	end
	local trailA = Ui.new("Attachment", { Position = Vector3.new(0, extents.Y * 0.3, 0) })
	local trailB = Ui.new("Attachment", { Position = Vector3.new(0, -extents.Y * 0.3, 0) })
	local carrier = Ui.new("Part", {
		Name = "Wake",
		Size = Vector3.one * 0.2,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = place,
	})
	trailA.Parent, trailB.Parent = carrier, carrier
	Ui.new("Trail", {
		Attachment0 = trailA,
		Attachment1 = trailB,
		Lifetime = 0.45,
		LightEmission = 0.7,
		Color = ColorSequence.new(WHITE, tint),
		Transparency = NumberSequence.new(0.45, 1),
		WidthScale = NumberSequence.new(1, 0.2),
		Parent = carrier,
	})
	-- Вода стекает с рыбы, пока она летит.
	local drip = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(230, 248, 255)),
		LightEmission = 0.4,
		Rate = 70,
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -40, 0),
		Size = NumberSequence.new(0.34, 0.08),
		Parent = carrier,
	})

	local top = stand + Vector3.new(0, 8.2 + extents.Y / 2, 0) -- над поднятыми руками
	local away = 12.5 + long * 1.05
	local hero = stand + Vector3.new(-away * 0.42, 4.2 + long * 0.22, away)
	local focus = stand + Vector3.new(0, 5.4 + extents.Y * 0.42, 0)
	local leapAt = os.clock()
	local eyeB = camera.CFrame.Position
	local start = out + Vector3.new(0, -long * 0.3, 0)
	local pose = "haul"
	local last = start
	stage.view(function(dt: number)
		local t = math.clamp((os.clock() - leapAt) / LEAP, 0, 1)
		-- Быстро вырвалась, зависла наверху, быстро упала в руки.
		local u = 0.42 * t + 0.58 * (0.5 + 4 * (t - 0.5) ^ 3)
		local at = start:Lerp(top, u) + Vector3.new(0, math.sin(u * math.pi) * (8 + long * 0.5), 0)
		local along = at - last
		last = at
		local face = CFrame.lookAt(at, at + Vector3.new(-0.42, 0, 1)) -- в конце смотрит в камеру
		local cf = face
		if t < 0.72 and along.Magnitude > 0.001 then
			local fly = CFrame.lookAlong(at, along.Unit) * CFrame.Angles(0, 0, u * math.pi * 4)
			cf = fly:Lerp(face, smooth((t - 0.45) / 0.27))
		end
		fish:PivotTo(cf)
		carrier.CFrame = CFrame.new(at)
		FishModel.animate(rig, (os.clock() - from) * 3)
		putHook(mouth(cf))
		if t > 0.62 and pose == "haul" then
			pose = "carry"
			stage.pose("carry")
			if rod then
				rod.aim = Vector3.new(-0.75, 1, -0.15) -- в отведённой руке, рыбу не закрывает
			end
		end
		-- Камера перелетает со спины на сторону моря и смотрит на рыбу.
		local k = smooth(t * 1.05)
		local side =
			Vector3.new(-away * 0.75 * math.sin(k * math.pi), 2.5 * math.sin(k * math.pi), 0)
		local eye = eyeB:Lerp(hero, k) + side
		local aim = at:Lerp(focus, smooth((t - 0.55) / 0.45))
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, aim), 1 - math.exp(-14 * dt))
		camera.FieldOfView += (52 - camera.FieldOfView) * (1 - math.exp(-5 * dt))
	end)
	task.wait(LEAP)
	if not alive() then
		return
	end

	-- 3. Герой с рыбой: иксы, общий икс, монеты.
	drip.Rate = 12
	glow:Destroy() -- вблизи он выжигает руки и пирс; дальше светит только FishFx
	stage.cut()
	play("slam", 0.8)
	ScreenFx.shake(0.5 + 0.7 * hype)
	SeaFx.splash(stand + Vector3.new(0, 0, 6), 1)
	local heroAt = os.clock()
	local punch = 1
	local coins: { Coin } = {}
	local zoom = 0
	stage.view(function(dt: number)
		local t = os.clock() - heroAt
		punch *= math.exp(-7 * dt)
		zoom += dt
		local bob = math.sin(t * 2.4) * 0.18 - 0.5 * punch
		local cf = CFrame.lookAt(top, top + Vector3.new(-0.42, 0, 1))
			* CFrame.Angles(0, math.sin(t * 1.1) * 0.55, 0)
		-- Плоских — ската, мант — показываем спиной к камере, а не ребром.
		cf = CFrame.new(top) * CFrame.Angles(tilt * smooth(t / 0.4), 0, 0) * cf.Rotation
		fish:PivotTo(cf + Vector3.new(0, bob, 0))
		carrier.CFrame = CFrame.new(top)
		FishModel.animate(rig, t * 1.6)
		putHook(mouth(cf))
		local jolt = Vector3.new(math.noise(t * 25, 2), math.noise(t * 25, 8), 0) * punch * 0.7
		local eye = hero + Vector3.new(math.sin(t * 0.5) * 1.6, 0, -zoom * 0.35) + jolt
		camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(eye, focus), 1 - math.exp(-9 * dt))
		camera.FieldOfView += (52 - 3 * punch - camera.FieldOfView) * (1 - math.exp(-9 * dt))
		moveCoins(coins, dt)
	end)

	local waited = os.clock()
	while alive() and not stage.haul() and os.clock() - waited < 2 do
		task.wait()
	end
	local haul = stage.haul()
	if not alive() or not haul then
		return
	end
	local done = false
	local function rest(seconds: number)
		done = false -- один тап пролистывает один шаг
		local at = os.clock()
		while alive() and not done and os.clock() - at < seconds do
			task.wait()
		end
	end
	-- Не сразу: ребёнок ещё тапает по инерции после рывка и пролистал бы все иксы.
	task.delay(0.6, function()
		if alive() then
			stage.tap(function()
				done = true
			end)
		end
	end)

	-- Иксы встают справа и слева от рыбы, каждый со своим ударом.
	local right = camera.CFrame.RightVector
	local reach = math.max(4.6, long * 0.75 + 2.4)
	local tall = 1.9 + long * 0.1
	local rows = {
		{
			title = if caught.timing == "frame"
				then "FRAME PERFECT"
				elseif caught.timing == "perfect" then "PERFECT"
				elseif caught.timing == "good" then "GOOD"
				else "CAST",
			value = haul.timing,
			color = Color3.fromRGB(70, 240, 225),
			at = top - right * reach + Vector3.new(0, 1.6, 0),
		},
		{
			title = if streak > 1 then "STREAK " .. streak else "STREAK",
			value = haul.streak,
			color = Color3.fromRGB(255, 140, 60),
			at = top - right * reach * 0.9 - Vector3.new(0, tall * 1.25, 0),
		},
		{
			title = "PULL",
			value = haul.pull,
			color = STEP_COLOR[step] or WHITE,
			at = top + right * reach + Vector3.new(0, 0.6, 0),
		},
	}
	for i, row in rows do
		local c = chip(row.at, row.title, icon(row.value), row.color, tall)
		if row.value <= 1 then
			c.value.TextTransparency = 0.35
		end
		table.insert(chips, c)
		popIn(c, 2.6)
		play("tug", 0.8 + i * 0.18)
		punch = math.max(punch, 0.35)
		if row.value > 1 then
			ScreenFx.shake(0.18 * row.value)
		end
		rest(0.3)
		if not alive() then
			return
		end
	end
	rest(0.35)
	if not alive() then
		return
	end

	-- Схлопываются в один общий.
	local middle = stand + Vector3.new(0, 4.6 + long * 0.12, 3.4)
	for _, c in chips do
		TweenService:Create(
			c.anchor,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ WorldPosition = middle }
		):Play()
		TweenService:Create(c.scale, TweenInfo.new(0.2), { Scale = 0.3 }):Play()
	end
	task.wait(0.2)
	if not alive() then
		return
	end
	for _, c in chips do
		c.board:Destroy()
		c.anchor:Destroy()
	end
	table.clear(chips)
	local power = math.clamp(math.log(haul.total, 2) / math.log(27, 2), 0, 1)
	local hot = haul.total >= 6
	local total = chip(
		middle,
		"",
		icon(haul.total),
		if hot then Ui.ACCENT else WHITE,
		3.8 + 2.4 * power + long * 0.12
	)
	table.insert(chips, total)
	if hot then
		Ui.new("UIGradient", {
			Rotation = 90,
			Color = ColorSequence.new(Color3.fromRGB(255, 244, 150), Color3.fromRGB(255, 120, 40)),
			Parent = total.value,
		})
		total.value.TextColor3 = WHITE
	end
	popIn(total, 3.2)
	punch = 0.7 + 0.8 * power
	play("slam", 0.95 + 0.25 * power)
	play("win", 0.95 + 0.2 * power)
	ScreenFx.shake(0.4 + 1.5 * power)
	if hot then
		ScreenFx.flash(Ui.ACCENT, 0.3 + 0.35 * power, 0.55)
	end
	if power > 0.62 or hype > 0.7 then
		ScreenFx.confetti(math.floor(40 + 60 * power))
	end
	coins = burst(place, top, math.floor(14 + 34 * power), stand.Y + 0.1)

	-- Деньги набегают под иксом.
	local cash = chip(
		middle - Vector3.new(0, 2.9 + power * 1.2 + long * 0.08, 0),
		"",
		"+$0",
		Ui.GOOD,
		2 + 0.7 * power + long * 0.06
	)
	table.insert(chips, cash)
	popIn(cash, 0.3)
	local countAt = os.clock()
	while alive() and os.clock() - countAt < 0.7 do
		local k = smooth((os.clock() - countAt) / 0.65)
		cash.value.Text = "+$" .. Format.big(math.floor(haul.cash * k + 0.5))
		task.wait()
	end
	if not alive() then
		return
	end
	cash.value.Text = "+$" .. Format.big(haul.cash)
	play("step", 1.5)
	rest(0.7 + 0.7 * power)
	stage.tap(nil)
end

return HaulScene
