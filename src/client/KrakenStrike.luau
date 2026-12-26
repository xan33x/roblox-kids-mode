--!strict
-- Удар по Кракену (Controllers/KrakenFight): прыжок бойца с сальто, заряд перед броском, камера вслед
-- за гарпуном и само попадание — молнии, волна по воде, столбы брызг, осколки. Только вид: сколько
-- снял удар и попал ли он, решает сервер.

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Ui = require(script.Parent.Ui)

local KrakenStrike = {}

local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight + 0.35, K.Z)
local TEXTURES = "rbxasset://textures/particles/"
local INK = Color3.fromRGB(58, 18, 66)
local HIDE = Color3.fromRGB(128, 44, 110) -- клочья шкуры

local RISE, HANG, FALL = 0.34, 0.14, 0.6 -- взлёт, зависание после попадания, сальто назад
KrakenStrike.Lands = HANG + FALL -- через сколько после попадания боец снова на ногах

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

local function flatLook(at: CFrame): Vector3
	local v = at.LookVector * Vector3.new(1, 0, 1)
	return if v.Magnitude > 0.01 then v.Unit else Vector3.zAxis
end

function KrakenStrike.keys(points: { { number } }): NumberSequence
	local out = {}
	for _, point in points do
		table.insert(out, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(out)
end
local keys = KrakenStrike.keys

function KrakenStrike.ghost(props: { [string]: any }): Part
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = props.Parent or workspace
	return Ui.new("Part", props)
end
local ghost = KrakenStrike.ghost

-- Прыжок -------------------------------------------------------------------------------------------

export type Leap = {
	home: CFrame, -- откуда прыгнул и куда вернётся
	begins: number,
	throws: number,
	hits: number,
	power: number, -- 0…1: чем точнее залп, тем выше
	style: number, -- 1 с замаха, 2 с винтом, 3 с сальто вперёд
}

function KrakenStrike.leap(
	home: CFrame,
	t: number,
	throws: number,
	hits: number,
	power: number,
	style: number
): Leap
	-- Удар пришёл с опозданием — взлетает быстрее, но не рывком.
	local begins = math.max(throws - RISE, t)
	return {
		home = home,
		begins = begins,
		throws = math.max(throws, begins + 0.12),
		hits = hits,
		power = power,
		style = style,
	}
end

-- Где боец в этот миг; второе — уже приземлился.
function KrakenStrike.pose(leap: Leap, t: number): (CFrame, boolean)
	local top, ahead = 3.5 + 6 * leap.power, 2 + 4 * leap.power
	local out = flatLook(leap.home)
	local up = math.clamp((t - leap.begins) / (leap.throws - leap.begins), 0, 1)
	local down = math.clamp((t - leap.hits - HANG) / FALL, 0, 1)
	local high = top * (1 - (1 - up) ^ 2) * (1 - down ^ 2)
	local forth = ahead * smooth(up) * (1 - smooth(down))
	-- Замах назад, на броске всем телом вперёд, после попадания — сальто назад.
	local fling = smooth((t - leap.throws + 0.05) / 0.14)
	local pitch = 0.5 * smooth(up) - 0.95 * fling
	pitch += (0.45 + math.pi * 2) * smooth(down * 1.08)
	local twist = 0
	if leap.style == 2 then
		twist = math.pi * 2 * (smooth(up) - 1)
	elseif leap.style == 3 then
		pitch -= math.pi * 2 * (smooth(up) - 1)
	end
	local at = leap.home.Position + out * forth + Vector3.new(0, high, 0)
	return CFrame.new(at) * leap.home.Rotation * CFrame.Angles(0, twist, 0) * CFrame.Angles(
		pitch,
		0,
		0
	),
		down >= 1
end

-- Насколько боец сжат в комок: чуть на взлёте, целиком в сальто назад.
function KrakenStrike.tuck(leap: Leap, t: number): number
	local down = (t - leap.hits - HANG) / FALL
	if down > 0 then
		return math.clamp(math.min(5 * down + 0.3, 4 * (1 - down)), 0, 1)
	end
	return 0.3 * smooth((t - leap.begins) / (leap.throws - leap.begins))
end

-- Камера: снизу на замахе, вслед за гарпуном в полёте, облёт раненого Кракена. nil — пора за плечо.
-- harpoon — где гарпун; head — голова Кракена. Возвращает кадр, угол обзора и как быстро к нему идти.
function KrakenStrike.shot(
	leap: Leap,
	t: number,
	harpoon: CFrame,
	head: Vector3
): (CFrame?, number, number)
	local toward = flatLook(leap.home)
	local side = toward:Cross(Vector3.yAxis) * (if leap.style == 2 then -1 else 1)
	local feet = leap.home.Position
	if t < leap.throws then
		local eye = feet - toward * 7 + side * 3.4 + Vector3.new(0, -1.2, 0)
		return CFrame.lookAt(eye, head:Lerp(feet + Vector3.new(0, 7, 0), 0.45)), 66, 9
	end
	if t < leap.hits then
		local u = (t - leap.throws) / math.max(0.05, leap.hits - leap.throws)
		local along = harpoon.LookVector
		local eye = harpoon.Position - along * (7 + 2.5 * u) + side * 2.2 + Vector3.new(0, 1.7, 0)
		return CFrame.lookAt(eye, harpoon.Position + along * 9) * CFrame.Angles(
			0,
			0,
			side:Dot(toward:Cross(Vector3.yAxis)) * 0.2 * math.sin(u * math.pi)
		),
			78 + 14 * u,
			16
	end
	local since = t - leap.hits
	-- Чем сильнее удар, тем дольше замирает кадр.
	local freeze = 0.05 + 0.09 * leap.power
	if since < freeze then
		return nil, 0, 0
	end
	if since < 0.75 then
		local turn = CFrame.Angles(0, (if leap.style == 2 then -1 else 1) * (0.5 + 0.35 * since), 0)
		local out = turn * -toward
		local eye = CENTER + out * (23 + 4 * since) + Vector3.new(0, 7.5 + 2 * since, 0)
		return CFrame.lookAt(eye, head + Vector3.new(0, 1.5, 0)), 64, 9
	end
	return nil, 0, 1
end

-- Заряд ----------------------------------------------------------------------------------------------

export type Aura = {
	place: (tip: Vector3, feet: Vector3, power: number, color: Color3) -> (),
	launch: (from: CFrame, feet: Vector3, color: Color3, power: number) -> (),
	destroy: () -> (),
}

local function emit(parent: Instance, count: number, props: { [string]: any })
	props.Enabled = false
	props.Rotation = props.Rotation or NumberRange.new(0, 360)
	props.Parent = parent
	local emitter = Ui.new("ParticleEmitter", props)
	emitter:Emit(count)
end

-- Искры стягиваются к острию, по земле сходятся кольца.
function KrakenStrike.aura(): Aura
	local ball = ghost({
		Name = "KrakenAura",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 7,
		Transparency = 1,
	})
	local floor = ghost({ Name = "KrakenAura", Size = Vector3.new(1, 0.1, 1), Transparency = 1 })
	local sparks = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "sparkles_main.dds",
		LightEmission = 1,
		LightInfluence = 0,
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Speed = NumberRange.new(10, 13),
		Lifetime = NumberRange.new(0.26, 0.32),
		Size = keys({ { 0, 0 }, { 0.4, 0.9 }, { 1, 0.2 } }),
		Rate = 0,
		Parent = ball,
	})
	local rings = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "explosion01_shockwave_main.dds",
		LightEmission = 1,
		LightInfluence = 0,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.05),
		Lifetime = NumberRange.new(0.4),
		Size = keys({ { 0, 13 }, { 1, 2 } }),
		Transparency = keys({ { 0, 1 }, { 0.4, 0.35 }, { 1, 0.9 } }),
		Rate = 0,
		Parent = floor,
	})
	local light =
		Ui.new("PointLight", { Range = 16, Brightness = 0, Shadows = false, Parent = ball })
	return {
		place = function(tip, feet, power, color)
			ball.Position, floor.Position = tip, feet + Vector3.new(0, 0.15, 0)
			local tone = ColorSequence.new(color:Lerp(Ui.WHITE, 0.4), color)
			sparks.Color, rings.Color, light.Color = tone, tone, color
			sparks.Rate = 110 * power
			rings.Rate = if power > 0.2 then 7 else 0
			light.Brightness = 2.2 * power
		end,
		launch = function(from, feet, color, power)
			-- Хлопок воздуха за гарпуном и пыль из-под ног.
			local holder = ghost({ Size = Vector3.one * 0.2, CFrame = from, Transparency = 1 })
			local ring = ColorSequence.new(color:Lerp(Ui.WHITE, 0.6))
			for i = 1, 2 do
				emit(holder, 1, {
					Texture = TEXTURES .. "explosion01_shockwave_main.dds",
					Color = ring,
					LightEmission = 1,
					LightInfluence = 0,
					Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
					EmissionDirection = Enum.NormalId.Front,
					SpreadAngle = Vector2.zero,
					Speed = NumberRange.new(2 + 14 * (i - 1)),
					Lifetime = NumberRange.new(0.3 + 0.08 * i),
					Size = keys({ { 0, 0.5 }, { 1, 5 + 6 * power / i } }),
					Transparency = keys({ { 0, 0.1 }, { 1, 1 } }),
				})
			end
			Debris:AddItem(holder, 1)
			KrakenStrike.dust(feet, 0.6 + power)
		end,
		destroy = function()
			ball:Destroy()
			floor:Destroy()
		end,
	}
end

-- Пыль кольцом от ног: толчок и приземление.
function KrakenStrike.dust(feet: Vector3, scale: number)
	local holder = ghost({ Size = Vector3.new(2, 0.1, 2), Position = feet, Transparency = 1 })
	emit(holder, math.floor(12 * scale) + 4, {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(236, 222, 196)),
		LightInfluence = 0.8,
		Shape = Enum.ParticleEmitterShape.Disc,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(82, 82),
		Speed = NumberRange.new(5, 12 * scale),
		Drag = 5,
		Lifetime = NumberRange.new(0.35, 0.7),
		Size = keys({ { 0, 0.7 }, { 1, 2.6 * scale } }),
		Transparency = keys({ { 0, 0.45 }, { 1, 1 } }),
	})
	Debris:AddItem(holder, 1.2)
end

-- Попадание ----------------------------------------------------------------------------------------

-- Молния из точки: ломаная из тонких светящихся палочек, быстро гаснет.
local function bolt(from: Vector3, to: Vector3, color: Color3, thick: number)
	local pieces = 5
	local last = from
	local across = (to - from).Magnitude * 0.16
	for i = 1, pieces do
		local at = from:Lerp(to, i / pieces)
		if i < pieces then
			at += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 2 * across
		end
		local long = (at - last).Magnitude
		local wide = thick * (1 - 0.65 * i / pieces)
		local part = ghost({
			Name = "Bolt",
			Size = Vector3.new(wide, wide, long + wide * 0.5),
			CFrame = CFrame.lookAt(last:Lerp(at, 0.5), at),
			Color = color,
			Material = Enum.Material.Neon,
		})
		TweenService:Create(
			part,
			TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Transparency = 1, Size = Vector3.new(0.05, 0.05, long) }
		):Play()
		Debris:AddItem(part, 0.32)
		last = at
	end
end

-- Клочья шкуры или камни (stone) летят по дугам и крутятся.
function KrakenStrike.chunks(
	at: Vector3,
	out: Vector3,
	count: number,
	color: Color3,
	stone: boolean?
)
	local parts: { BasePart }, places: { Vector3 } = {}, {}
	local speeds: { Vector3 }, spins: { Vector3 } = {}, {}
	for i = 1, count do
		local size = 0.35 + math.random() * 0.75
		parts[i] = ghost({
			Name = "Chunk",
			Size = Vector3.new(size, size * 0.7, size * 0.9),
			Position = at,
			Color = if stone
				then color:Lerp(Color3.new(), math.random() * 0.4)
				elseif i % 4 == 0 then color
				elseif i % 2 == 0 then HIDE
				else INK,
			Material = if stone
				then Enum.Material.Slate
				elseif i % 4 == 0 then Enum.Material.Neon
				else Enum.Material.SmoothPlastic,
		})
		places[i] = at
		local wild = Vector3.new(math.random() - 0.5, math.random() * 0.9, math.random() - 0.5)
		speeds[i] = (out * 0.6 + wild * 1.7) * (16 + math.random() * 20) + Vector3.new(0, 14, 0)
		spins[i] = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 26
	end
	task.spawn(function()
		local t = 0
		while t < 1.3 do
			local dt = math.min(task.wait(), 0.05)
			t += dt
			local frames: { CFrame } = {}
			for i, part in parts do
				speeds[i] -= Vector3.new(0, 62 * dt, 0)
				places[i] += speeds[i] * dt
				local turn = spins[i] * t
				frames[i] = CFrame.new(places[i]) * CFrame.Angles(turn.X, turn.Y, turn.Z)
				if t > 1 then
					part.Transparency = (t - 1) / 0.3
				end
			end
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end
		for _, part in parts do
			part:Destroy()
		end
	end)
end

-- power 0…1; grand — свой удар: со всеми эффектами, у чужих только главное. splash — всплеск в люке.
function KrakenStrike.impact(
	at: Vector3,
	color: Color3,
	power: number,
	crit: boolean,
	grand: boolean,
	splash: (Vector3, number) -> ()
): Part
	local holder = ghost({ Size = Vector3.one * 0.4, Position = at, Transparency = 1 })
	emit(holder, math.floor(16 + 34 * power), {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.6), color),
		LightEmission = 1,
		LightInfluence = 0,
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(14, 30 + 26 * power),
		Drag = 4,
		Lifetime = NumberRange.new(0.35, 0.85),
		Size = keys({ { 0, 1.3 + power }, { 1, 0 } }),
		ZOffset = 2,
	})
	-- Кольца одно за другим: второе шире и слабее.
	for i = 1, (if grand then 2 else 1) do
		emit(holder, 1, {
			Texture = TEXTURES .. "explosion01_shockwave_main.dds",
			Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.6 - 0.25 * i)),
			LightEmission = 1,
			LightInfluence = 0,
			Speed = NumberRange.new(0),
			Lifetime = NumberRange.new(0.2 + 0.2 * i),
			Size = keys({ { 0, 1 }, { 1, (8 + 9 * power) * (0.6 + 0.5 * i) } }),
			Transparency = keys({ { 0, 0.1 }, { 1, 1 } }),
			ZOffset = 1,
		})
	end
	emit(holder, math.floor(10 + 16 * power), {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(INK),
		LightInfluence = 0.7,
		SpreadAngle = Vector2.new(75, 75),
		EmissionDirection = Enum.NormalId.Top,
		Speed = NumberRange.new(10, 24),
		Acceleration = Vector3.new(0, -46, 0),
		Lifetime = NumberRange.new(0.5, 1),
		Size = keys({ { 0, 0.8 }, { 0.3, 1.9 }, { 1, 0.3 } }),
		Transparency = keys({ { 0, 0.1 }, { 1, 0.9 } }),
	})
	Debris:AddItem(holder, 2.4)
	if not grand then
		return holder
	end
	local out = at - CENTER
	out = if out.Magnitude > 0.1 then out.Unit else Vector3.zAxis
	KrakenStrike.chunks(at, out, math.floor(6 + 10 * power), color)
	local bright = color:Lerp(Ui.WHITE, 0.45)
	for _ = 1, math.floor(2 + 4 * power) do
		local wild = Vector3.new(math.random() - 0.5, math.random() - 0.3, math.random() - 0.5)
		bolt(at, at + (wild.Unit + out * 0.5) * (6 + 8 * power), bright, 0.3 + 0.2 * power)
	end
	-- Волна по всей воде люка и столбы брызг по кругу.
	local water = ghost({ Size = Vector3.new(1, 0.1, 1), Position = CENTER, Transparency = 1 })
	emit(water, 1, {
		Texture = TEXTURES .. "explosion01_shockwave_main.dds",
		Color = ColorSequence.new(bright),
		LightEmission = 0.8,
		LightInfluence = 0,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.05),
		Lifetime = NumberRange.new(0.55),
		Size = keys({ { 0, 8 }, { 1, 46 + 24 * power } }),
		Transparency = keys({ { 0, 0.2 }, { 1, 1 } }),
	})
	Debris:AddItem(water, 1)
	local first = math.atan2(out.Z, out.X)
	local columns = math.floor(1 + 4 * power)
	for i = 1, columns do
		task.delay(0.05 * i, function()
			local a = first + (i - (columns + 1) / 2) * 1.1
			splash(CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * 11.5, 1.5 + 1.5 * power)
		end)
	end
	if crit then
		-- Идеальный залп: столб света из люка.
		local beam = ghost({
			Name = "CritBeam",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(110, 10, 10),
			-- За спиной Кракена: морду не закрывает.
			CFrame = CFrame.new(CENTER + Vector3.new(-out.X * 12, 50, -out.Z * 12))
				* CFrame.Angles(0, 0, math.pi / 2),
			Color = bright,
			Material = Enum.Material.Neon,
			Transparency = 0.55,
		})
		TweenService:Create(
			beam,
			TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Size = Vector3.new(110, 0.4, 0.4), Transparency = 0.9 }
		):Play()
		Debris:AddItem(beam, 0.55)
	end
	return holder
end

-- Сколько снял: число выпрыгивает из раны и всплывает.
function KrakenStrike.tally(holder: Part, text: string, color: Color3, tall: number)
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
		Rotation = math.random(-7, 7),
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

-- Линии скорости -------------------------------------------------------------------------------------

-- Штрихи от краёв экрана, пока гарпун летит. Зовётся каждый кадр: power 0 — убрать.
function KrakenStrike.lines(gui: ScreenGui): (power: number, color: Color3) -> ()
	local holder = Ui.new("Frame", {
		Name = "SpeedLines",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 3,
		Parent = gui,
	})
	local lines: { { frame: Frame, angle: number, phase: number, speed: number } } = {}
	for i = 1, 26 do
		local frame = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundColor3 = Ui.WHITE,
			BorderSizePixel = 0,
			ZIndex = 3,
			Parent = holder,
		})
		Ui.new("UIGradient", { Transparency = NumberSequence.new(1, 0), Parent = frame })
		lines[i] = {
			frame = frame,
			angle = (i + math.random() * 0.7) / 26 * math.pi * 2,
			phase = math.random(),
			speed = 1.6 + math.random() * 1.2,
		}
	end
	return function(power: number, color: Color3)
		holder.Visible = power > 0.02
		if not holder.Visible then
			return
		end
		local size = holder.AbsoluteSize
		local half = size.Magnitude / 2
		local t = os.clock()
		for _, line in lines do
			local v = (t * line.speed + line.phase) % 1
			local way = Vector2.new(math.cos(line.angle), math.sin(line.angle))
			local at = size / 2 + way * half * (0.62 + 0.4 * v)
			line.frame.Position = UDim2.fromOffset(at.X, at.Y)
			line.frame.Size = UDim2.fromOffset(half * (0.2 + 0.18 * v), half * 0.006 + 1.5)
			line.frame.Rotation = math.deg(line.angle)
			line.frame.BackgroundColor3 = color:Lerp(Ui.WHITE, 0.6)
			line.frame.BackgroundTransparency = 1 - 0.75 * power * math.sin(v * math.pi)
		end
	end
end

return KrakenStrike
