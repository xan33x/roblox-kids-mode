--!strict
-- Гроза Кракена. Подходит постепенно: за полминуты до него темнеет небо и густеют облака (цвета —
-- Controllers/DayNight и Clouds по атрибуту Lighting.Storm), потом первый дождь и дальний гром, а
-- молнии — когда он вырывается. Вызвал его ADMIN — гроза сразу. Победили — снова солнце.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local SoundService = game:GetService("SoundService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local KrakenStrike = require(script.Parent.KrakenStrike)
local ScreenFx = require(script.Parent.ScreenFx)
local Ui = require(script.Parent.Ui)

local KrakenStorm = {}

local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight, K.Z)
local FLASH = Color3.fromRGB(190, 224, 255)
local COME, GO = 0.7, 0.45 -- как быстро темнеет и светлеет, долей в секунду
-- За сколько секунд до Кракена начинаются тучи, дождь, дальний гром и молнии.
local GLOOM, DRIZZLE, RUMBLE, BOLTS = 30, 18, 12, 1.5
local HEAVY = 190 -- капель в секунду в разгар
local THUNDER =
	{ -- ProSoundEffects, настоящий гром: { запись, с какой секунды, громкость }
		{ 9120015370, 1.2, 0.34 },
		{ 9120015146, 1, 0.5 },
		{ 9120015495, 0.3, 0.8 },
	}

local level = 0
local boltAt = 0
local wet = 0 -- сила дождя 0..1
local rain: { part: Part, drops: ParticleEmitter, hiss: Sound }? = nil
local lastLeft = 0
local urgent = false -- его вызвали: ждать нечего, гроза сразу
local flash: ColorCorrectionEffect? = nil

-- far 0..1: насколько далеко гремит. Дальний гром тише и глуше.
local function thunder(far: number)
	local take = THUNDER[math.random(1, #THUNDER)]
	local sound: Sound = Ui.new("Sound", {
		Name = "Thunder",
		SoundId = "rbxassetid://" .. take[1],
		Volume = take[3] * (1 - 0.55 * far),
		PlaybackSpeed = 0.88 + math.random() * 0.2 - 0.1 * far,
		TimePosition = take[2],
		Parent = SoundService,
	})
	Ui.new("EqualizerSoundEffect", {
		HighGain = -10 - 20 * far,
		MidGain = -2 - 6 * far,
		LowGain = 0,
		Parent = sound,
	})
	sound:Play()
	task.delay(8, sound.Destroy, sound)
end

local function lightning(eye: Vector3)
	-- За Кракеном, если смотреть от игрока: молния высвечивает его силуэт.
	local way = (CENTER - eye) * Vector3.new(1, 0, 1)
	local ahead = if way.Magnitude > 1 then way.Unit else Vector3.zAxis
	local side = ahead:Cross(Vector3.yAxis)
	local foot = CENTER + ahead * (150 + 90 * math.random()) + side * (math.random() - 0.5) * 260
	local top = foot + Vector3.new((math.random() - 0.5) * 80, 190, 0)
	KrakenStrike.bolt(top, foot, FLASH, 3.4)
	local fork = top:Lerp(foot, 0.4)
	KrakenStrike.bolt(
		fork,
		fork + side * 60 * (math.random() - 0.5) - Vector3.yAxis * 70,
		FLASH,
		1.8
	)
	local light = flash
		or Ui.new("ColorCorrectionEffect", { Name = "KrakenFlash", Parent = Lighting })
	flash = light
	if ScreenFx.spaced() then
		light.Brightness = 0.16
	end
	task.delay(0.35 + math.random() * 0.5, thunder, 0)
end

-- Под водой, внутри аквариума и в погружении дождя нет.
local function sheltered(eye: Vector3): boolean
	if eye.Y < Config.Harbor.WaterLevel then
		return true
	end
	for _, inst in CollectionService:GetTagged("AquariumInside") do
		if inst:IsA("BasePart") then
			local p, half = inst.CFrame:PointToObjectSpace(eye), inst.Size / 2
			if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
				return true
			end
		end
	end
	return false
end

local function shower(eye: CFrame, power: number)
	local now = rain
	local on = power > 0.02
	if not now then
		if not on then
			return
		end
		local part = KrakenStrike.ghost({
			Name = "KrakenRain",
			Size = Vector3.new(46, 1, 40),
			Transparency = 1,
		})
		now = {
			part = part,
			drops = Ui.new("ParticleEmitter", {
				Texture = "rbxasset://textures/particles/sparkles_main.dds",
				Color = ColorSequence.new(Color3.fromRGB(176, 210, 236)),
				LightEmission = 0.6,
				LightInfluence = 0.6,
				Orientation = Enum.ParticleOrientation.VelocityParallel,
				Squash = NumberSequence.new(-2.9),
				Transparency = NumberSequence.new(0.38),
				Size = NumberSequence.new(0.6),
				EmissionDirection = Enum.NormalId.Bottom,
				Speed = NumberRange.new(62, 78),
				SpreadAngle = Vector2.new(3, 3),
				Lifetime = NumberRange.new(0.5, 0.62),
				Rate = HEAVY,
				Parent = part,
			}),
			hiss = Ui.new("Sound", {
				Name = "Rain",
				SoundId = "rbxassetid://1516791621",
				Volume = 0,
				Looped = true,
				Parent = SoundService,
			}),
		}
		rain = now
	end
	local this = now :: { part: Part, drops: ParticleEmitter, hiss: Sound }
	if this.drops.Enabled ~= on then
		this.drops.Enabled = on
	end
	if this.hiss.Playing ~= on then
		this.hiss.Playing = on
	end
	if on then
		this.drops.Rate = math.ceil(HEAVY * power / 10) * 10
		this.hiss.Volume = 0.7 * power
		local ahead = eye.LookVector * Vector3.new(1, 0, 1)
		local way = if ahead.Magnitude > 0.05 then ahead.Unit else Vector3.zAxis
		this.part.CFrame = CFrame.lookAlong(eye.Position + way * 22 + Vector3.new(0, 20, 0), way)
			* CFrame.Angles(0, 0, 0.12)
	end
end

-- 0..1: какая доля времени между «за start секунд» и «за stop секунд» уже прошла.
local function nearing(left: number, start: number, stop: number): number
	return math.clamp((start - left) / (start - stop), 0, 1)
end

-- out — Кракен снаружи, left — секунд до его выхода, own — игрок сам в бою. Каждый кадр.
function KrakenStorm.step(out: boolean, left: number, own: boolean, dt: number)
	local eye = workspace.CurrentCamera.CFrame
	local near = (eye.Position - CENTER).Magnitude < 260 and Lighting:GetAttribute("Dive") ~= true
	-- До выхода было далеко, и вдруг три секунды — его вызвали.
	if left > 0 and left < 4 and lastLeft > left + 5 then
		urgent = true
	elseif out or left > 4 then
		urgent = false
	end
	lastLeft = left
	local coming = left > 0 and left < GLOOM
	local want, pour = 0, 0
	if out or urgent then
		want, pour = if own then 1 else 0.85, if own then 1 else 0.7
	elseif coming then
		local k = nearing(left, GLOOM, 2)
		want = 0.8 * k * k * (3 - 2 * k)
		pour = 0.55 * nearing(left, DRIZZLE, 1)
	end
	if level ~= want then
		level = if level < want
			then math.min(want, level + COME * dt)
			else math.max(want, level - GO * dt)
		Lighting:SetAttribute("Storm", level)
	end
	local light = flash
	if light then
		light.Brightness = math.max(0, light.Brightness - 0.42 * dt)
	end
	wet += math.clamp(pour - wet, -0.35 * dt, (if out or urgent then 0.6 else 0.1) * dt)
	shower(eye, if near and not sheltered(eye.Position) then wet else 0)
	local t = os.clock()
	local wild = out or urgent or (coming and left < BOLTS)
	if not near or not (wild or (coming and left < RUMBLE)) then
		boltAt = 0
	elseif boltAt == 0 then
		boltAt = t + (if urgent then 0.8 else 1.2)
	elseif t > boltAt then
		if wild and level > 0.5 then
			lightning(eye.Position)
			boltAt = t + 4 + math.random() * 4.5
		else
			thunder(1) -- пока только погромыхивает вдали
			boltAt = t + 4.5 + math.random() * 2
		end
	end
end

return KrakenStorm
