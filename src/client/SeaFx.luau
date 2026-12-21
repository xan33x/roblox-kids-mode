--!strict
-- Всплеск на воде: капли вверх и кольцо пены по поверхности. Всё только на клиенте.

local Debris = game:GetService("Debris")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Ui = require(script.Parent.Ui)

local SeaFx = {}

local FOAM = "rbxasset://textures/particles/smoke_main.dds"

-- at — точка на воде, scale — размер: 1 для поплавка, больше для крупной рыбы.
function SeaFx.splash(at: Vector3, scale: number)
	local holder = Ui.new("Part", {
		Name = "Splash",
		Size = Vector3.new(2 * scale, 0.1, 2 * scale),
		Position = Vector3.new(at.X, Config.Harbor.WaterLevel + 0.7, at.Z),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = workspace,
	})
	local drops = Ui.new("ParticleEmitter", {
		Texture = FOAM,
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(235, 248, 255)),
		LightInfluence = 1,
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(9 * scale, 18 * scale),
		SpreadAngle = Vector2.new(28, 28),
		Acceleration = Vector3.new(0, -42, 0),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.55 * scale),
			NumberSequenceKeypoint.new(1, 0.1),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 0.9),
		}),
		Parent = holder,
	})
	-- Пятно пены: клубы лежат плашмя на воде, расплываются и тают.
	local ring = Ui.new("ParticleEmitter", {
		Texture = FOAM,
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(240, 250, 255)),
		LightInfluence = 0.8,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.02),
		Lifetime = NumberRange.new(1, 1.7),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.8 * scale),
			NumberSequenceKeypoint.new(1, 4.5 * scale),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = holder,
	})
	drops:Emit(math.floor(26 * scale))
	ring:Emit(math.floor(12 * scale))
	Debris:AddItem(holder, 2)
end

return SeaFx
