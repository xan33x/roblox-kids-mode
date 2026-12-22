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

-- Столб воды: рыба вырвалась наверх. Высокая струя, тяжёлые капли и обычный всплеск снизу.
function SeaFx.geyser(at: Vector3, scale: number)
	SeaFx.splash(at, scale)
	local holder = Ui.new("Part", {
		Name = "Geyser",
		Size = Vector3.new(1.6 * scale, 0.1, 1.6 * scale),
		Position = Vector3.new(at.X, Config.Harbor.WaterLevel + 0.6, at.Z),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = workspace,
	})
	local column = Ui.new("ParticleEmitter", {
		Texture = FOAM,
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(226, 244, 255)),
		LightInfluence = 1,
		Lifetime = NumberRange.new(0.6, 1.1),
		Speed = NumberRange.new(20 * scale, 34 * scale),
		SpreadAngle = Vector2.new(9, 9),
		Acceleration = Vector3.new(0, -44 * scale, 0),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.1 * scale),
			NumberSequenceKeypoint.new(1, 2.4 * scale),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.15),
			NumberSequenceKeypoint.new(0.6, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = holder,
	})
	local beads = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Enabled = false,
		Color = ColorSequence.new(Color3.fromRGB(235, 250, 255)),
		LightEmission = 0.5,
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(16 * scale, 32 * scale),
		SpreadAngle = Vector2.new(38, 38),
		Acceleration = Vector3.new(0, -46 * scale, 0),
		Size = NumberSequence.new(0.5 * scale ^ 0.5, 0.1),
		Parent = holder,
	})
	column:Emit(math.floor(24 * scale))
	beads:Emit(math.floor(30 * scale))
	Debris:AddItem(holder, 2.5)
end

-- Бурлящая вода там, где бьётся рыба. Двигать деталь, силу менять через churn.power (0..1).
export type Churn = { part: BasePart, power: (value: number) -> (), stop: () -> () }

function SeaFx.churn(scale: number): Churn
	local part = Ui.new("Part", {
		Name = "Churn",
		Size = Vector3.new(3.4 * scale, 0.1, 3.4 * scale),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = workspace,
	})
	local foam = Ui.new("ParticleEmitter", {
		Texture = FOAM,
		Color = ColorSequence.new(Color3.fromRGB(232, 246, 252)),
		LightInfluence = 0.9,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.02),
		Lifetime = NumberRange.new(0.9, 1.5),
		Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new(1.1 * scale, 3.4 * scale),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = part,
	})
	local spray = Ui.new("ParticleEmitter", {
		Texture = FOAM,
		Color = ColorSequence.new(Color3.fromRGB(240, 250, 255)),
		LightInfluence = 1,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(40, 40),
		Speed = NumberRange.new(6 * scale, 13 * scale),
		Acceleration = Vector3.new(0, -34, 0),
		Lifetime = NumberRange.new(0.4, 0.75),
		Size = NumberSequence.new(0.5 * scale, 0.12),
		Transparency = NumberSequence.new(0.15, 0.9),
		Parent = part,
	})
	return {
		part = part,
		power = function(value: number)
			foam.Rate = 8 + 26 * value
			spray.Rate = 6 + 60 * value
		end,
		stop = function()
			foam.Enabled, spray.Enabled = false, false
			Debris:AddItem(part, 2)
		end,
	}
end

return SeaFx
