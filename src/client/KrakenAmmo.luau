--!strict
-- Чем бьёт каждый патрон (client/KrakenShells): полёт и попадание. Плазма отбрасывает Кракена, огонь
-- взрывается и поджигает, ток пускает по нему молнии и пар, лёд сковывает на пару секунд и осыпается
-- обломками, маяк зовёт луч со спутника (client/KrakenOrbit). Как он сам от этого корчится —
-- Controllers/Kraken.woe. Только вид: урон считает сервер.

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Kraken = require(script.Parent.Controllers.Kraken)
local KrakenFrost = require(script.Parent.KrakenFrost)
local KrakenFx = require(script.Parent.KrakenFx)
local KrakenOrbit = require(script.Parent.KrakenOrbit)
local KrakenShells = require(script.Parent.KrakenShells)
local KrakenSound = require(script.Parent.KrakenSound)
local KrakenStrike = require(script.Parent.KrakenStrike)
local Ui = require(script.Parent.Ui)

local KrakenAmmo = {}

local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight + 0.35, K.Z)
local TEXTURES = "rbxasset://textures/particles/"
local ARMS = 6
local ghost, keys, emit = KrakenStrike.ghost, KrakenStrike.keys, KrakenFx.emit
local rng = Random.new()

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local FLAME = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(255, 244, 190)),
	ColorSequenceKeypoint.new(0.35, rgb(255, 170, 40)),
	ColorSequenceKeypoint.new(1, rgb(214, 40, 10)),
})
local FLAME_SIZE = keys({ { 0, 0.8 }, { 0.25, 3.1 }, { 1, 0.3 } })
local ARC, ARC_CORE = rgb(60, 130, 255), rgb(214, 234, 255)

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Что сейчас идёт: каждый кадр зовём, пока не вернёт false. stop убирает всё сразу.
local stops: { [{}]: () -> () } = {}
local function run(seconds: number, step: (k: number, dt: number) -> (), stop: () -> ())
	local key, over = {}, false
	local begins = workspace:GetServerTimeNow()
	local function finish()
		if not over then
			over = true
			stops[key] = nil
			stop()
		end
	end
	stops[key] = finish
	KrakenFx.run(function(t, dt)
		if over then
			return false
		end
		local k = t - begins
		if k >= seconds then
			finish()
			return false
		end
		step(k, dt)
		return true
	end)
end

function KrakenAmmo.clear()
	for _, stop in table.clone(stops) do
		stop()
	end
end

-- Модели станции, льда и патронов готовятся заранее. Одной загрузки мало: в видеопамять картинки
-- попадают, лишь когда модель впервые нарисована, и посреди сцены это рывок и белая планета. Поэтому
-- каждая показывается в окошке, которого не видно. Планета и станция — первыми и остаются там, пока бой
-- рядом: память их не выбросит. Зовётся каждый кадр, пока Кракен близко.
local FIRST = { "planet", "planet_air", "station_sheets", "station_core", "station_gun" }
-- Скачать их вскоре после входа, пока Кракен далеко: к первому бою останется только нарисовать.
function KrakenAmmo.fetch()
	task.delay(12, function()
		local folder = ReplicatedStorage.Shared:FindFirstChild("Models")
		local orbit = if folder then folder:FindFirstChild("orbit") else nil
		if orbit then
			ContentProvider:PreloadAsync({ orbit })
		end
	end)
end

local warmed, wanted = false, 0
function KrakenAmmo.warm()
	KrakenSound.warm()
	wanted = os.clock()
	if warmed then
		return
	end
	warmed = true
	task.spawn(function()
		local models = ReplicatedStorage.Shared:FindFirstChild("Models")
		if not models then
			return
		end
		local gui = Ui.screen("KrakenWarm", 0)
		local window = Ui.new("ViewportFrame", {
			Size = UDim2.fromOffset(24, 24),
			BackgroundTransparency = 1,
			ImageTransparency = 0.98,
			Parent = gui,
		})
		window.CurrentCamera = Ui.new("Camera", { CFrame = CFrame.identity, Parent = window })
		local queue: { Instance } = {}
		for _, name in { "orbit", "gun" } do
			local folder = models:FindFirstChild(name)
			for _, source in if folder then folder:GetChildren() else {} do
				if source:IsA("Model") then
					table.insert(queue, source)
				end
			end
		end
		local function place(model: Instance): number
			return table.find(FIRST, model.Name) or #FIRST + 1
		end
		table.sort(queue, function(a, b)
			return place(a) < place(b)
		end)
		for _, source in queue do
			ContentProvider:PreloadAsync({ source })
			local shown = source:Clone() :: Model
			shown:PivotTo(CFrame.new(0, 0, -shown:GetExtentsSize().Magnitude))
			shown.Parent = window
			task.wait(0.6)
			if source.Name == "planet" then
				KrakenOrbit.warm = true
			elseif source.Parent and source.Parent.Name ~= "orbit" then
				shown:Destroy() -- патроны и так всё время перед глазами
			end
		end
		while os.clock() - wanted < 30 do
			task.wait(5)
		end
		gui:Destroy()
		warmed, KrakenOrbit.warm = false, false
	end)
end

-- Звено руки, до которого можно дотронуться: над водой.
local function link(arm: number, index: number): (CFrame?, number)
	local at, thick = Kraken.limb(arm, index)
	return if at.Position.Y > CENTER.Y + 0.5 then at else nil, thick
end

-- Полёт --------------------------------------------------------------------------------------------

export type Flight = {
	-- at — гарпун; now — время для мигания.
	step: (at: CFrame, now: number) -> (),
	stop: () -> (),
}

local function flame(
	parent: Instance,
	rate: number,
	size: NumberSequence,
	seconds: number
): ParticleEmitter
	return Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "fire_main.dds",
		Color = FLAME,
		LightEmission = 0.85,
		LightInfluence = 0,
		Brightness = 2.2,
		Rotation = NumberRange.new(-40, 40),
		RotSpeed = NumberRange.new(-80, 80),
		Speed = NumberRange.new(3, 8),
		SpreadAngle = Vector2.new(28, 28),
		Acceleration = Vector3.new(0, 13, 0),
		Lifetime = NumberRange.new(seconds * 0.55, seconds),
		Size = size,
		Transparency = keys({ { 0, 0.3 }, { 0.2, 0.05 }, { 0.7, 0.35 }, { 1, 1 } }),
		Rate = rate,
		Parent = parent,
	})
end

local function vapour(
	parent: Instance,
	rate: number,
	color: Color3,
	size: number,
	clear: number
): ParticleEmitter
	return Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(color),
		LightInfluence = 0.55,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-50, 50),
		Speed = NumberRange.new(4, 9),
		SpreadAngle = Vector2.new(34, 34),
		Acceleration = Vector3.new(0, 7, 0),
		Drag = 1,
		Lifetime = NumberRange.new(0.9, 1.7),
		Size = keys({ { 0, size * 0.35 }, { 1, size * 1.7 } }),
		Transparency = keys({ { 0, 1 }, { 0.15, clear }, { 1, 1 } }),
		Rate = rate,
		Parent = parent,
	})
end

-- Патрон летит на гарпуне сразу за наконечником, вокруг него — его стихия.
function KrakenAmmo.fly(ammo: string): Flight
	local color = KrakenShells.color(ammo)
	local shell = KrakenShells.build(ammo, workspace, ammo == "tracker")
	local heart = ghost({ Name = "AmmoHeart", Size = Vector3.one * 0.6, Transparency = 1 })
	Ui.new(
		"PointLight",
		{ Color = color, Range = 18, Brightness = 3, Shadows = false, Parent = heart }
	)
	local extra: { BasePart } = {}
	if ammo == "plasma" then
		for i, wide in { 1.3, 2.1 } do
			extra[i] = ghost({
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * wide,
				Color = if i == 1 then rgb(214, 246, 255) else color,
				Material = if i == 1 then Enum.Material.Neon else Enum.Material.ForceField,
				Transparency = if i == 1 then 0.25 else 0,
			})
		end
		Ui.new("ParticleEmitter", {
			Texture = TEXTURES .. "sparkles_main.dds",
			Color = ColorSequence.new(Ui.WHITE, color),
			LightEmission = 1,
			LightInfluence = 0,
			Speed = NumberRange.new(1, 5),
			SpreadAngle = Vector2.new(180, 180),
			Lifetime = NumberRange.new(0.25, 0.5),
			Size = keys({ { 0, 1.1 }, { 1, 0 } }),
			Rate = 110,
			Parent = heart,
		})
	elseif ammo == "fire" then
		flame(heart, 130, keys({ { 0, 1.7 }, { 1, 0.3 } }), 0.32)
		vapour(heart, 40, rgb(52, 44, 44), 1.4, 0.45)
	elseif ammo == "ice" then
		vapour(heart, 60, rgb(226, 244, 255), 1.6, 0.35)
		Ui.new("ParticleEmitter", {
			Texture = TEXTURES .. "sparkles_main.dds",
			Color = ColorSequence.new(rgb(230, 248, 255)),
			LightEmission = 0.8,
			Speed = NumberRange.new(2, 7),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -12, 0),
			Lifetime = NumberRange.new(0.4, 0.8),
			Size = keys({ { 0, 0.5 }, { 1, 0 } }),
			Rate = 80,
			Parent = heart,
		})
	end
	local zapAt, dead = 0, false
	return {
		step = function(at, now)
			if dead then
				return
			end
			local nose = at * CFrame.new(0, 0, -2.2)
			heart.CFrame = nose
			for _, ball in extra do
				ball.CFrame = nose
			end
			if shell then
				shell.put(nose * CFrame.Angles(-math.pi / 2, 0, 0), 1.7)
				shell.blink(now)
				shell.claws(0.5)
			end
			if ammo == "volt" and now > zapAt then
				zapAt = now + 0.045
				for _ = 1, 2 do
					local from = nose * CFrame.new(0, 0, rng:NextNumber(-0.6, 1.6))
					KrakenStrike.bolt(
						from.Position,
						from.Position + rng:NextUnitVector() * 3.4,
						ARC_CORE:Lerp(ARC, rng:NextNumber()),
						0.13
					)
				end
			end
		end,
		stop = function()
			if dead then
				return
			end
			dead = true
			if shell then
				shell.model:Destroy()
			end
			for _, ball in extra do
				ball:Destroy()
			end
			for _, inst in heart:GetChildren() do
				if inst:IsA("ParticleEmitter") then
					inst.Enabled = false
				else
					inst:Destroy()
				end
			end
			Debris:AddItem(heart, 1.8)
		end,
	}
end

-- Плазма -------------------------------------------------------------------------------------------

local function plasma(at: Vector3, out: Vector3, power: number, grand: boolean)
	local color = KrakenShells.color("plasma")
	-- Сначала всё втягивается в точку, потом шар плазмы раздувается и лопается.
	for i, spec in
		{
			{
				size = 5 + 4 * power,
				color = rgb(226, 250, 255),
				material = Enum.Material.Neon,
				seconds = 0.32,
			},
			{
				size = 17 + 9 * power,
				color = color,
				material = Enum.Material.ForceField,
				seconds = 0.6,
			},
			{
				size = 10 + 5 * power,
				color = color,
				material = Enum.Material.ForceField,
				seconds = 0.42,
			},
		}
	do
		local ball = ghost({
			Name = "Plasma",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.8,
			Position = at,
			Color = spec.color,
			Material = spec.material,
			Transparency = if i == 1 then 0.1 else 0,
		})
		TweenService:Create(
			ball,
			TweenInfo.new(spec.seconds, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
			{ Size = Vector3.one * spec.size, Transparency = 1 }
		):Play()
		KrakenFx.keep(ball, spec.seconds)
	end
	local holder =
		ghost({ Size = Vector3.one * 0.3, CFrame = CFrame.lookAlong(at, out), Transparency = 1 })
	for i = 1, 3 do
		-- Кольца уходят от раны одно за другим, как от хлопка.
		emit(holder, 1, {
			Texture = TEXTURES .. "explosion01_shockwave_main.dds",
			Color = ColorSequence.new(Ui.WHITE, color),
			LightEmission = 1,
			LightInfluence = 0,
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.zero,
			Speed = NumberRange.new(4 + 13 * i),
			Drag = 2,
			Lifetime = NumberRange.new(0.34 + 0.1 * i),
			Size = keys({ { 0, 1.5 }, { 1, (18 + 8 * power) / i ^ 0.4 } }),
			Transparency = keys({ { 0, 0.05 }, { 0.5, 0.4 }, { 1, 1 } }),
		})
	end
	emit(holder, math.floor(26 + 30 * power), {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(Ui.WHITE, color),
		LightEmission = 1,
		LightInfluence = 0,
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(8, 42),
		Drag = 5,
		Lifetime = NumberRange.new(0.5, 1.2),
		Size = keys({ { 0, 1.9 }, { 0.3, 1 }, { 1, 0 } }),
	})
	local light = Ui.new(
		"PointLight",
		{ Color = color, Range = 46, Brightness = 9, Shadows = false, Parent = holder }
	)
	TweenService:Create(light, TweenInfo.new(0.5), { Brightness = 0 }):Play()
	KrakenFx.keep(holder, 1.4)
	for _ = 1, if grand then 5 else 2 do
		KrakenStrike.bolt(
			at,
			at + (rng:NextUnitVector() + out * 0.7) * (8 + 6 * power),
			rgb(190, 238, 255),
			0.4
		)
	end
	local now = workspace:GetServerTimeNow()
	Kraken.woe("shove", now, now + 1.05, 0.1, 0.8)
end

-- Огонь --------------------------------------------------------------------------------------------

local BURN = 2.3
local function fire(at: Vector3, out: Vector3, power: number, grand: boolean)
	local holder =
		ghost({ Size = Vector3.one * 0.5, CFrame = CFrame.lookAlong(at, out), Transparency = 1 })
	-- Взрыв слоями: белая вспышка, огненный клуб, чёрный дым следом.
	emit(holder, 3, {
		Texture = TEXTURES .. "explosion01_core_main.dds",
		Color = ColorSequence.new(rgb(255, 250, 220), rgb(255, 180, 60)),
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = 4,
		Rotation = NumberRange.new(0, 360),
		Speed = NumberRange.new(0),
		Lifetime = NumberRange.new(0.16, 0.26),
		Size = keys({ { 0, 5 }, { 1, 15 + 7 * power } }),
		Transparency = keys({ { 0, 0 }, { 1, 1 } }),
		ZOffset = 3,
	})
	emit(holder, math.floor(26 + 20 * power), {
		Texture = TEXTURES .. "fire_main.dds",
		Color = FLAME,
		LightEmission = 0.8,
		LightInfluence = 0,
		Brightness = 2.6,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-120, 120),
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(10, 34 + 16 * power),
		Drag = 6,
		Acceleration = Vector3.new(0, 9, 0),
		Lifetime = NumberRange.new(0.4, 0.95),
		Size = keys({ { 0, 2 }, { 0.3, 5 + 2.4 * power }, { 1, 1 } }),
		Transparency = keys({ { 0, 0 }, { 0.55, 0.2 }, { 1, 1 } }),
		ZOffset = 2,
	})
	emit(holder, math.floor(14 + 10 * power), {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(rgb(70, 46, 34), rgb(26, 24, 26)),
		LightInfluence = 0.5,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-50, 50),
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(6, 22),
		Drag = 4,
		Acceleration = Vector3.new(0, 10, 0),
		Lifetime = NumberRange.new(1, 1.9),
		Size = keys({ { 0, 2 }, { 0.4, 6 }, { 1, 9 } }),
		Transparency = keys({ { 0, 1 }, { 0.15, 0.35 }, { 0.6, 0.6 }, { 1, 1 } }),
	})
	local light = Ui.new(
		"PointLight",
		{ Color = rgb(255, 150, 50), Range = 56, Brightness = 11, Shadows = false, Parent = holder }
	)
	TweenService:Create(light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
	KrakenFx.keep(holder, 2.1)
	KrakenFx.sparks(at, out + Vector3.yAxis, math.floor(40 + 30 * power), KrakenFx.Hot, 70)
	if grand then
		KrakenStrike.chunks(at, out, 9, rgb(255, 130, 30))
	end

	local now = workspace:GetServerTimeNow()
	Kraken.woe("burn", now, now + BURN, 0.18, 0.7)
	-- Пламя сидит на голове и на руках и едет вместе с ними.
	type Spot = {
		part: Part,
		fire: ParticleEmitter,
		smoke: ParticleEmitter,
		place: () -> Vector3?,
		from: number,
	}
	local spots: { Spot } = {}
	local mark = Kraken.face:PointToObjectSpace(at)
	local function add(from: number, wide: number, place: () -> Vector3?)
		local part = ghost({
			Name = "Flame",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * wide,
			Transparency = 1,
		})
		table.insert(spots, {
			part = part,
			fire = flame(part, 0, FLAME_SIZE, 0.75),
			smoke = vapour(part, 0, rgb(44, 40, 42), 3, 0.5),
			place = place,
			from = from,
		})
	end
	for i, shift in
		{ Vector3.zero, Vector3.new(4, 5, 1), Vector3.new(-5, 7, 2), Vector3.new(1, 9, 3) }
	do
		if grand or i <= 2 then
			add(0.05 + 0.13 * i, 3.4, function()
				return Kraken.face * (mark + shift)
			end)
		end
	end
	for arm = 1, ARMS do
		for i, index in if grand then { 5, 8 } else { 7 } do
			add(0.15 + 0.1 * i + 0.05 * arm, 2, function()
				local where = link(arm, index)
				return if where then where.Position else nil
			end)
		end
	end
	local lamp = Ui.new("PointLight", {
		Color = rgb(255, 140, 40),
		Range = 40,
		Brightness = 0,
		Shadows = false,
		Parent = spots[1].part,
	})
	local douse = 0.55
	run(BURN + 1.7, function(k)
		local heat = smooth(k / 0.25) * (1 - smooth((k - BURN + 0.7) / 0.7))
		for _, spot in spots do
			local where = spot.place()
			local on = where ~= nil and k > spot.from
			if where then
				spot.part.Position = where
			end
			spot.fire.Rate = if on then 34 * heat else 0
			-- Погасло — ещё дымится.
			spot.smoke.Rate = if on and k < BURN + 0.2 then 7 + 5 * (1 - heat) else 0
		end
		lamp.Brightness = heat * (2.6 + math.noise(k * 9, 3) * 1.4)
		if k > douse and k < BURN then
			-- Бьёт горящим по воде: всплеск и пар.
			douse = k + 0.42
			local a = rng:NextNumber(0, math.pi * 2)
			local wet = CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * 11
			Kraken.splash(wet, 1.8)
			KrakenFx.puff(wet + Vector3.new(0, 1.5, 0), 6, rgb(236, 242, 246), 3.4, 12)
			if grand then
				KrakenSound.play("steam", 0.55)
			end
		end
	end, function()
		for _, spot in spots do
			spot.part:Destroy()
		end
	end)
	if grand then
		KrakenSound.play("explode")
		KrakenSound.play("burn")
	end
end

-- Ток ----------------------------------------------------------------------------------------------

local SHOCK, KINKS = 1.75, 6
-- Дуга: яркая нить в голубом ореоле. Раз в 50 мс перескакивает на новое место, как настоящая.
type Arc = { core: { BasePart }, halo: { BasePart }, arm: number, live: number }
local function volt(at: Vector3, _out: Vector3, power: number, grand: boolean)
	local now = workspace:GetServerTimeNow()
	Kraken.woe("shock", now, now + SHOCK, 0.06, 0.4)
	local arcs: { Arc } = {}
	local all: { BasePart } = {}
	for i = 1, if grand then 14 else 7 do
		local arc: Arc =
			{ core = {}, halo = {}, arm = if i <= 5 then 0 else (i - 1) % ARMS + 1, live = 0 }
		for k = 1, KINKS do
			arc.core[k] = ghost({
				Name = "Arc",
				Color = ARC_CORE,
				Material = Enum.Material.Neon,
				Transparency = 1,
			})
			arc.halo[k] = ghost({
				Name = "Arc",
				Color = ARC,
				Material = Enum.Material.Neon,
				Transparency = 1,
			})
			table.insert(all, arc.core[k])
			table.insert(all, arc.halo[k])
		end
		arcs[i] = arc
	end
	-- Точка на шкуре: у головы — на яйце её формы, у руки — на поверхности звена.
	local function skin(arm: number, along: number, turn: number): Vector3?
		if arm == 0 then
			local tall = math.sin(turn)
			return Kraken.face
				* Vector3.new(
					math.sin(along) * 8.6 * math.cos(turn),
					8 + tall * 11.5,
					1 - math.cos(along) * 8.4 * math.cos(turn)
				)
		end
		local where, thick = link(arm, math.clamp(math.floor(along), 2, 12))
		if not where then
			return nil
		end
		return where
			* Vector3.new(
				math.cos(turn) * thick * 1.2,
				(along % 1) * 3.6,
				math.sin(turn) * thick * 1.2
			)
	end
	local function strike(arc: Arc)
		local first: Vector3?, second: Vector3?
		if arc.arm == 0 then
			local a, b = rng:NextNumber(-1.6, 1.6), rng:NextNumber(-0.7, 1.2)
			first = skin(0, a, b)
			second = skin(0, a + rng:NextNumber(-1, 1), b + rng:NextNumber(-0.9, 0.9))
		else
			local along, turn = rng:NextNumber(3, 9), rng:NextNumber(0, 6.28)
			first = skin(arc.arm, along, turn)
			second = skin(arc.arm, along + rng:NextNumber(1, 2.4), turn + rng:NextNumber(-1.6, 1.6))
		end
		if not first or not second then
			arc.live = 0
			return
		end
		local from, to = first :: Vector3, second :: Vector3
		local middle = (from + to) / 2
		local long = (to - from).Magnitude
		local bulge = middle
			- (if arc.arm == 0 then Kraken.face * Vector3.new(0, 8, 1) else middle - Vector3.yAxis)
		local lift = (if bulge.Magnitude > 0.1 then bulge.Unit else Vector3.yAxis) * long * 0.22
		local last = from
		for k = 1, KINKS do
			local u = k / KINKS
			local spot = from:Lerp(to, u) + lift * 4 * u * (1 - u)
			if k < KINKS then
				spot += rng:NextUnitVector() * long * 0.11
			end
			local frame = CFrame.lookAt(last:Lerp(spot, 0.5), spot)
			local reach = (spot - last).Magnitude
			local thin = 0.1 + 0.12 * math.sin(u * math.pi)
			arc.core[k].Size = Vector3.new(thin, thin, reach + thin * 0.5)
			arc.halo[k].Size = Vector3.new(thin * 3.2, thin * 3.2, reach + thin)
			arc.core[k].CFrame, arc.halo[k].CFrame = frame, frame
			last = spot
		end
		arc.live = 1
	end
	-- Пар и дым: ток кипятит воду на шкуре.
	local steams: { { part: Part, smoke: ParticleEmitter, place: () -> Vector3? } } = {}
	local function steam(place: () -> Vector3?, dark: boolean)
		local part = ghost({
			Name = "Steam",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 3,
			Transparency = 1,
		})
		table.insert(steams, {
			part = part,
			smoke = vapour(
				part,
				0,
				if dark then rgb(96, 102, 116) else rgb(232, 240, 248),
				3.4,
				0.5
			),
			place = place,
		})
	end
	for i, shift in { Vector3.new(0, 17, 2), Vector3.new(-6, 11, -1), Vector3.new(6, 9, -1) } do
		steam(function()
			return Kraken.face * shift
		end, i == 1)
	end
	for arm = 1, ARMS, if grand then 1 else 2 do
		steam(function()
			local where = link(arm, 5)
			return if where then where.Position else nil
		end, arm % 2 == 0)
	end
	local lamp = ghost({ Size = Vector3.one * 0.2, Position = at, Transparency = 1 })
	local light = Ui.new(
		"PointLight",
		{ Color = ARC, Range = 50, Brightness = 0, Shadows = false, Parent = lamp }
	)
	local nextAt = 0
	run(SHOCK + 1.6, function(k)
		local charge = 1 - smooth((k - SHOCK + 0.45) / 0.45)
		lamp.Position = Kraken.face * Vector3.new(0, 10, -9)
		-- Свет дрожит слегка: ярких миганий нет.
		light.Brightness = charge * (3 + math.noise(k * 15, 1) * 0.8)
		if k >= nextAt then
			nextAt = k + 0.05
			for i, arc in arcs do
				if rng:NextNumber() < 0.62 or k < 0.06 then
					strike(arc)
				end
				local on = arc.live > 0 and k < SHOCK and i / #arcs <= charge + 0.1
				for n = 1, KINKS do
					arc.core[n].Transparency = if on then 0 else 1
					arc.halo[n].Transparency = if on then 0.62 else 1
				end
			end
		end
		for _, one in steams do
			local where = one.place()
			if where then
				one.part.Position = where
			end
			one.smoke.Rate = if where and k > 0.15 and k < SHOCK + 0.5 then 13 else 0
		end
	end, function()
		for _, part in all do
			part:Destroy()
		end
		for _, one in steams do
			one.part:Destroy()
		end
		lamp:Destroy()
	end)
	KrakenFx.sparks(at, Vector3.yAxis, math.floor(30 + 20 * power), rgb(120, 190, 255), 56)
	-- Разряд уходит в воду.
	for i = 1, if grand then 5 else 2 do
		task.delay(0.12 * i, function()
			local a = rng:NextNumber(0, 6.28)
			local wet = CENTER + Vector3.new(math.cos(a) * 11, 0.4, math.sin(a) * 11)
			KrakenStrike.bolt(wet + Vector3.new(0, 9, 0), wet, ARC_CORE, 0.32)
			KrakenFx.ring(wet, 8, ARC, 0.4)
		end)
	end
	if grand then
		KrakenSound.play("zap")
		KrakenSound.play("arcs")
		KrakenSound.play("steam", 0.7)
	end
end

-- Лёд ----------------------------------------------------------------------------------------------

local FROZEN, GROW = 1.75, 0.34
local function ice(at: Vector3, out: Vector3, power: number, grand: boolean)
	local now = workspace:GetServerTimeNow()
	Kraken.woe("frost", now, now + FROZEN + 0.12, 0.3, 0.1)
	local mark = Kraken.face:PointToObjectSpace(at)
	type Cover = { crust: KrakenFrost.Crust, place: () -> (CFrame?, number), from: number }
	local covers: { Cover } = {}
	local head = KrakenFrost.crust("kraken_ice", 1, mark)
	if head then
		table.insert(covers, {
			crust = head,
			place = function()
				return Kraken.face, 1
			end,
			from = 0,
		})
	end
	for arm = 1, ARMS do
		for i, index in if grand then { 5, 8 } else { 6 } do
			local sleeve = KrakenFrost.crust("arm_ice", 1, Vector3.new(0, -2.5, 0))
			if sleeve then
				local turn = CFrame.Angles(0, arm * 1.9 + i, 0)
				table.insert(covers, {
					crust = sleeve,
					place = function()
						local where, thick = link(arm, index)
						return if where then where * turn else nil, thick * 1.12
					end,
					from = 0.08 + 0.12 * i + 0.02 * arm,
				})
			end
		end
	end
	local holder = ghost({ Size = Vector3.new(14, 12, 12), Transparency = 1 })
	local mist = vapour(holder, 26, rgb(226, 242, 255), 4, 0.6)
	mist.Acceleration = Vector3.new(0, -7, 0) -- холодный туман стекает вниз
	mist.Shape = Enum.ParticleEmitterShape.Sphere
	local flakes = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(rgb(236, 249, 255)),
		LightEmission = 0.7,
		Shape = Enum.ParticleEmitterShape.Sphere,
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(1, 6),
		Acceleration = Vector3.new(0, -5, 0),
		Lifetime = NumberRange.new(0.7, 1.4),
		Size = keys({ { 0, 0 }, { 0.2, 0.55 }, { 1, 0 } }),
		Rate = 60,
		Parent = holder,
	})
	local cracked, broken = false, false
	run(FROZEN + 2.6, function(k)
		holder.CFrame = Kraken.face * CFrame.new(0, 7, -2)
		if broken then
			return
		end
		-- Перед тем как осыпаться, лёд дважды трещит и дрожит.
		local strain = smooth((k - FROZEN + 0.5) / 0.5)
		for _, cover in covers do
			local where, size = cover.place()
			local grow = if where then math.clamp((k - cover.from) / GROW, 0, 1) else 0
			cover.crust.step(where or CFrame.new(0, -60, 0), size, grow, 0.22 * strain * strain)
		end
		if grand and not cracked and k > FROZEN - 0.5 then
			cracked = true
			KrakenSound.play("crack")
		end
		if k >= FROZEN then
			broken = true
			mist.Enabled, flakes.Enabled = false, false
			for i, cover in covers do
				cover.crust.shatter(if i == 1 then 19 else 11, 0.22)
			end
			local face = Kraken.face
			for _ = 1, if grand then 5 else 2 do
				local spot = face * Vector3.new(rng:NextNumber(-7, 7), rng:NextNumber(2, 17), -7)
				KrakenFx.puff(spot, 6, rgb(232, 246, 255), 3, 16)
				KrakenFx.sparks(spot, spot - face.Position, 14, rgb(200, 236, 255), 34)
			end
			-- Обломки плюхаются в воду.
			for i = 1, 6 do
				task.delay(0.35 + 0.09 * i, function()
					local a = rng:NextNumber(0, 6.28)
					Kraken.splash(
						CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * rng:NextNumber(8, 11.5),
						1.1
					)
				end)
			end
			if grand then
				KrakenSound.play("shatter")
				KrakenSound.play("shards")
			end
		end
	end, function()
		if not broken then
			for _, cover in covers do
				cover.crust.destroy()
			end
		end
		holder:Destroy()
	end)
	local burst =
		ghost({ Size = Vector3.one * 0.4, CFrame = CFrame.lookAlong(at, out), Transparency = 1 })
	emit(burst, 1, {
		Texture = TEXTURES .. "explosion01_shockwave_main.dds",
		Color = ColorSequence.new(rgb(230, 248, 255)),
		LightEmission = 0.8,
		LightInfluence = 0,
		Speed = NumberRange.new(0),
		Lifetime = NumberRange.new(0.4),
		Size = keys({ { 0, 1 }, { 1, 18 + 8 * power } }),
		Transparency = keys({ { 0, 0.1 }, { 1, 1 } }),
		ZOffset = 2,
	})
	KrakenFx.keep(burst, 0.8)
	KrakenFx.puff(at, 14, rgb(226, 244, 255), 4, 26)
	if grand then
		KrakenSound.play("freeze")
	end
end

-- Попал. out — от раны наружу; grand — свой удар: со всеми эффектами и звуком.
function KrakenAmmo.hit(ammo: string, at: Vector3, out: Vector3, power: number, grand: boolean)
	if ammo == "fire" then
		fire(at, out, power, grand)
	elseif ammo == "volt" then
		volt(at, out, power, grand)
	elseif ammo == "ice" then
		ice(at, out, power, grand)
	elseif ammo == "plasma" then
		plasma(at, out, power, grand)
		if grand then
			KrakenSound.play("plasma")
		end
	end
end

return KrakenAmmo
