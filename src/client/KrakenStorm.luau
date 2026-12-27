--!strict
-- Гроза, пока Кракен снаружи: небо темнеет (цвета — Controllers/DayNight по атрибуту Lighting.Storm),
-- за ним бьют молнии, гремит гром; бойцу ещё и дождь перед камерой. Победили — снова солнце.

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

local level = 0
local boltAt = 0
local rain: { part: Part, drops: ParticleEmitter }? = nil
local thunder: Sound? = nil
local flash: ColorCorrectionEffect? = nil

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
	local boom = thunder
		or Ui.new("Sound", {
			SoundId = "rbxasset://sounds/impact_explosion_03.mp3",
			Volume = 0.22,
			Parent = SoundService,
		})
	thunder = boom
	task.delay(0.35 + math.random() * 0.5, function()
		boom.PlaybackSpeed = 0.28 + math.random() * 0.12
		boom:Play()
	end)
end

local function shower(eye: CFrame, on: boolean)
	local now = rain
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
				Rate = 190,
				Parent = part,
			}),
		}
		rain = now
	end
	local this = now :: { part: Part, drops: ParticleEmitter }
	this.drops.Enabled = on
	if on then
		local ahead = eye.LookVector * Vector3.new(1, 0, 1)
		local way = if ahead.Magnitude > 0.05 then ahead.Unit else Vector3.zAxis
		this.part.CFrame = CFrame.lookAlong(eye.Position + way * 22 + Vector3.new(0, 20, 0), way)
			* CFrame.Angles(0, 0, 0.12)
	end
end

-- out — Кракен снаружи, own — игрок сам в бою. Каждый кадр.
function KrakenStorm.step(out: boolean, own: boolean, dt: number)
	local eye = workspace.CurrentCamera.CFrame
	local near = (eye.Position - CENTER).Magnitude < 260 and Lighting:GetAttribute("Dive") ~= true
	local want = if not out then 0 elseif own then 1 else 0.85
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
	shower(eye, own and out and near)
	local t = os.clock()
	if out and near and level > 0.5 and t > boltAt then
		if boltAt > 0 then
			lightning(eye.Position)
		end
		boltAt = t + 3.5 + math.random() * 4
	elseif not out then
		boltAt = 0
	end
end

return KrakenStorm
