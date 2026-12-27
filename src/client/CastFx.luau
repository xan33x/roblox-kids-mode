--!strict
-- Красота заброса (Controllers/Cast): сила закручивается вокруг кончика удочки, хлыст оставляет в
-- воздухе дугу, поплавок летит кометой сквозь кольца и режет под собой воду, у воды вспыхивает
-- звездой и бьёт в неё столбом. Цвет — от кубиков удачи, сила — от того, как точно тапнули.
-- Только вид: всё лежит в одной папке и пропадает вместе со сценой.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local KrakenFx = require(script.Parent.KrakenFx)
local ScreenFx = require(script.Parent.ScreenFx)
local SeaFx = require(script.Parent.SeaFx)
local Ui = require(script.Parent.Ui)

local CastFx = {}

export type Look = {
	color: Color3,
	power: number, -- 0…1
	stand: Vector3, -- где стоит рыбак, на досках
	tip: () -> Vector3, -- кончик удочки
	grip: () -> Vector3, -- руки
}
export type Fx = {
	charge: (u: number) -> (), -- замах, 0…1, каждый кадр
	release: () -> (),
	fly: (at: Vector3, u: number, dt: number) -> (), -- полёт, каждый кадр
	glint: (at: Vector3) -> (), -- застыл над водой
	land: (at: Vector3) -> (),
	destroy: () -> (),
}

-- Свои звуки, art/sounds/epic.py: куски по 2,4 секунды.
local SOUNDS = "rbxassetid://111128777744778"
local SLOT = 2.4
local TEXTURES = "rbxasset://textures/particles/"
local SPARK = TEXTURES .. "sparkles_main.dds"
local SMOKE = TEXTURES .. "smoke_main.dds"
local WAVE = TEXTURES .. "explosion01_shockwave_main.dds"
local WATER = Config.Harbor.WaterLevel
local ARMS = 3 -- сколько лент кружит вокруг силы
local HOOPS = { 0.16, 0.36, 0.58, 0.8 } -- на каких долях пути поплавок пробивает кольца

local function keys(list: { { number } }): NumberSequence
	local out = {}
	for i, key in list do
		out[i] = NumberSequenceKeypoint.new(key[1], key[2])
	end
	return NumberSequence.new(out)
end

function CastFx.new(look: Look): Fx
	-- Цвет сочнее исходного: сложенный со светом неба, бледный станет просто белым.
	local hue, thick, bright = look.color:ToHSV()
	local color = Color3.fromHSV(hue, math.min(1, thick * 1.35), bright)
	local power = look.power
	local pale = color:Lerp(Ui.WHITE, 0.35)
	local folder: Folder = Ui.new("Folder", { Name = "CastFx", Parent = workspace })
	local function ghost(name: string, size: Vector3): Part
		return Ui.new("Part", {
			Name = name,
			Size = size,
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Position = look.tip(),
			Parent = folder,
		})
	end

	local sounds: { Sound } = {}
	local function play(slot: number, volume: number, speed: number)
		local sound: Sound = Ui.new("Sound", {
			SoundId = SOUNDS,
			Volume = volume,
			PlaybackSpeed = speed,
			TimePosition = slot * SLOT,
			Parent = SoundService,
		})
		table.insert(sounds, sound)
		sound:Play()
		task.delay((SLOT - 0.04) / speed, function()
			sound:Destroy()
		end)
	end

	-- Ядро силы: сияние, лучи и свет. Сидит на кончике удочки, потом летит с поплавком.
	local core = ghost("Force", Vector3.one * 0.2)
	local light = Ui.new("PointLight", { Color = color, Range = 0, Brightness = 0, Parent = core })
	local board = Ui.new("BillboardGui", {
		Size = UDim2.fromScale(1, 1),
		LightInfluence = 0,
		Brightness = 1.1,
		Parent = core,
	})
	local function layer(cell: string, tint: Color3, clear: number): ImageLabel
		return Ui.fx(cell, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			ImageColor3 = tint,
			ImageTransparency = clear,
			Parent = board,
		})
	end
	local rays = layer("rays", color, 0.35)
	layer("glow", color, 0.4)
	local heart = layer("spark", Ui.WHITE, 0.15)
	local function glow(size: number, spin: number)
		board.Size = UDim2.fromScale(size, size)
		rays.Rotation = spin * 70
		heart.Size = UDim2.fromScale(0.42, 0.42)
		heart.Rotation = -spin * 40
	end

	-- Искры стягиваются со всех сторон.
	local shell = ghost("Shell", Vector3.one * 9)
	local inward = Ui.new("ParticleEmitter", {
		Texture = SPARK,
		Color = ColorSequence.new(pale, color),
		LightEmission = 0.8,
		LightInfluence = 0,
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(1.6),
		Speed = NumberRange.new(9, 13),
		Lifetime = NumberRange.new(0.3, 0.42),
		Size = keys({ { 0, 0 }, { 0.3, 0.42 }, { 1, 0.1 } }),
		Rate = 0,
		LockedToPart = true,
		Parent = shell,
	})

	-- Ленты: кружат вокруг ядра, в полёте завиваются за поплавком.
	local arms: { Attachment } = {}
	local ribbons: { Trail } = {}
	for i = 1, ARMS do
		local a: Attachment = Ui.new("Attachment", { Parent = core })
		local b: Attachment = Ui.new("Attachment", { Parent = core })
		table.insert(arms, a)
		table.insert(arms, b)
		ribbons[i] = Ui.new("Trail", {
			Attachment0 = a,
			Attachment1 = b,
			Lifetime = 0.32,
			MinLength = 0.05,
			LightEmission = 0.5,
			LightInfluence = 0,
			Brightness = 1.3,
			FaceCamera = true,
			Color = ColorSequence.new(pale, color),
			Transparency = keys({ { 0, 0.05 }, { 0.6, 0.45 }, { 1, 1 } }),
			WidthScale = NumberSequence.new(1, 0),
			Parent = core,
		})
	end
	local spun = 0
	local last = os.clock()
	local function orbit(at: CFrame, radius: number, speed: number, flat: boolean)
		local t = os.clock()
		spun += (t - last) * speed
		last = t
		core.CFrame = at
		for i = 1, ARMS do
			local a = spun + i / ARMS * math.pi * 2
			local spot = Vector3.new(math.cos(a), math.sin(a), 0) * radius
			if not flat then
				-- Каждая в своей плоскости, как электроны.
				spot = CFrame.Angles(i * 1.05, i * 2.1, 0) * spot
			end
			arms[i * 2 - 1].Position = spot
			arms[i * 2].Position = spot * (1 + 0.24 / math.max(radius, 0.3))
		end
	end

	-- Дуга хлыста: широкая лента от кончика до середины удочки.
	local whip = ghost("Whip", Vector3.one * 0.2)
	local far: Attachment = Ui.new("Attachment", { Parent = whip })
	local near: Attachment = Ui.new("Attachment", { Parent = whip })
	local arc = Ui.new("Trail", {
		Attachment0 = far,
		Attachment1 = near,
		Lifetime = 0.34,
		MinLength = 0.05,
		LightEmission = 0.7,
		LightInfluence = 0,
		Brightness = 2,
		Color = ColorSequence.new(Ui.WHITE, color),
		Transparency = keys({ { 0, 0.15 }, { 0.5, 0.55 }, { 1, 1 } }),
		Enabled = false,
		Parent = whip,
	})

	-- Комета: огненный хвост из клубов и искр.
	local tail = Ui.new("ParticleEmitter", {
		Texture = SMOKE,
		Color = ColorSequence.new(color),
		LightEmission = 0.45,
		LightInfluence = 0,
		Rate = 0,
		Speed = NumberRange.new(0, 1.4),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		Lifetime = NumberRange.new(0.3, 0.55),
		Size = keys({ { 0, 1.1 }, { 1, 0.2 } }),
		Transparency = keys({ { 0, 0.45 }, { 1, 1 } }),
		Parent = core,
	})
	local embers = Ui.new("ParticleEmitter", {
		Texture = SPARK,
		Color = ColorSequence.new(Ui.WHITE, color),
		LightEmission = 1,
		LightInfluence = 0,
		Rate = 0,
		Speed = NumberRange.new(2, 7),
		SpreadAngle = Vector2.new(180, 180),
		Drag = 2,
		Acceleration = Vector3.new(0, -9, 0),
		Lifetime = NumberRange.new(0.5, 1),
		Size = NumberSequence.new(0.5, 0),
		Parent = core,
	})
	-- Ветер полёта: белые штрихи несутся мимо камеры.
	local wind = ghost("Wind", Vector3.new(26, 16, 4))
	local streaks = Ui.new("ParticleEmitter", {
		Texture = SPARK,
		Color = ColorSequence.new(Ui.WHITE),
		LightEmission = 0.6,
		LightInfluence = 0,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(2.8),
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(55, 80),
		Lifetime = NumberRange.new(0.35, 0.5),
		Size = NumberSequence.new(0.28),
		Transparency = keys({ { 0, 1 }, { 0.25, 0.35 }, { 1, 0.9 } }),
		Rate = 0,
		Parent = wind,
	})
	-- Вода под поплавком расходится бороздой.
	local wake = ghost("Wake", Vector3.new(1.2, 0.1, 1.2))
	local spray = Ui.new("ParticleEmitter", {
		Texture = SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(232, 247, 255)),
		LightInfluence = 0.9,
		Rate = 0,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(62, 10),
		Speed = NumberRange.new(9, 19),
		Acceleration = Vector3.new(0, -40, 0),
		Lifetime = NumberRange.new(0.45, 0.85),
		Rotation = NumberRange.new(0, 360),
		Size = keys({ { 0, 0.5 }, { 1, 1.7 } }),
		Transparency = keys({ { 0, 0.2 }, { 1, 1 } }),
		Parent = wake,
	})

	-- Кольцо поперёк полёта: распахивается и тает.
	local function hoop(at: Vector3, way: Vector3, size: number)
		local holder = ghost("Hoop", Vector3.one * 0.2)
		holder.CFrame = CFrame.lookAlong(at, way)
		Ui.new("ParticleEmitter", {
			Texture = WAVE,
			Enabled = false,
			Color = ColorSequence.new(pale, color),
			LightEmission = 0.6,
			LightInfluence = 0,
			Brightness = 1.5,
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.zero,
			Speed = NumberRange.new(0.05),
			Lifetime = NumberRange.new(0.6),
			Size = keys({ { 0, size * 0.2 }, { 0.35, size * 0.8 }, { 1, size } }),
			Transparency = keys({ { 0, 0.05 }, { 0.5, 0.4 }, { 1, 1 } }),
			Parent = holder,
		}):Emit(2)
	end

	local sung, passed = false, 0
	local was: Vector3? = nil
	local self: Fx = {
		charge = function(u: number)
			if not sung then
				sung = true
				play(2, 0.55, 1.3 / Config.Cast.WindUp)
				KrakenFx.ring(look.stand + Vector3.new(0, 0.15, 0), 11, color, 0.7)
			end
			local at = look.tip()
			local e = u * u
			shell.Position = at
			inward.Rate = 30 + 90 * u * power
			orbit(CFrame.new(at), 3.2 - 2.4 * e, 9 + 16 * u, false)
			glow((1 + 4.2 * e) * (0.75 + 0.35 * power), os.clock())
			light.Range, light.Brightness = 6 + 16 * u, 0.4 + 2.2 * e
			ScreenFx.rumble(0.16 * e * power)
			-- Дуга наготове: лента тянется с самого начала взмаха.
			far.WorldPosition, near.WorldPosition = at, at:Lerp(look.grip(), 0.42)
		end,
		release = function()
			ScreenFx.rumble(0)
			inward.Rate = 0
			play(3, 0.75, 1)
			arc.Enabled = true
			local feet = look.stand + Vector3.new(0, 0.2, 0)
			KrakenFx.ring(feet, 20 + 14 * power, color, 0.55)
			KrakenFx.puff(feet, 14, Color3.fromRGB(226, 214, 190), 1.8, 15)
			KrakenFx.sparks(look.tip(), Vector3.new(0, 0.5, 1), 18, color, 38)
			-- Вода по сторонам пирса вздрагивает.
			for _, side in { -1, 1 } do
				SeaFx.splash(look.stand + Vector3.new(9 * side, 0, 4), 0.8 + 0.5 * power)
			end
			tail.Rate, embers.Rate = 70, 40 + 50 * power
		end,
		fly = function(at: Vector3, u: number, dt: number)
			local tip = look.tip()
			far.WorldPosition, near.WorldPosition = tip, tip:Lerp(look.grip(), 0.42)
			if u > 0.3 then
				arc.Enabled = false
			end
			local before = was or at
			was = at
			local way = at - before
			local speed = way.Magnitude / math.max(dt, 1 / 240)
			local frame = if way.Magnitude > 0.01
				then CFrame.lookAlong(at, way)
				else CFrame.new(at) * core.CFrame.Rotation
			orbit(frame, 1.15 + 0.25 * math.sin(u * 9), 24, true)
			glow(3.6 + 1.2 * power, os.clock())
			light.Range, light.Brightness = 22, 2.4
			if speed > 1 and HOOPS[passed + 1] and u >= HOOPS[passed + 1] then
				passed += 1
				hoop(at, way, (9 + 3 * passed) * (0.7 + 0.3 * power))
			end
			wind.CFrame = CFrame.lookAlong(at + Vector3.new(0, 0, 16), -Vector3.zAxis)
			streaks.Rate = math.clamp(speed * 1.6, 0, 90)
			-- Борозда: чем ниже и быстрее летит, тем выше брызги.
			wake.Position = Vector3.new(at.X, WATER + 0.3, at.Z)
			spray.Rate = if at.Z > look.stand.Z + 5 and speed > 6 then 46 else 0
		end,
		glint = function(at: Vector3)
			streaks.Rate, spray.Rate = 0, 0
			glow(8, os.clock())
			KrakenFx.sparks(at, Vector3.yAxis, 14, color, 20)
			hoop(at, Vector3.yAxis, 9)
			-- На воде загорается цель.
			KrakenFx.ring(Vector3.new(at.X, WATER + 0.5, at.Z), 15, color, 0.4)
		end,
		land = function(at: Vector3)
			local spot = Vector3.new(at.X, WATER + 0.5, at.Z)
			play(4, 0.8, 1)
			tail.Rate, embers.Rate = 0, 0
			board.Enabled = false
			for _, ribbon in ribbons do
				ribbon.Enabled = false
			end
			SeaFx.geyser(spot, 1.25 + 0.55 * power)
			KrakenFx.ring(spot, 34 + 16 * power, color, 0.8)
			KrakenFx.ring(spot + Vector3.new(0, 0.1, 0), 20, Ui.WHITE, 0.5)
			KrakenFx.sparks(spot, Vector3.yAxis, 34, color, 58)
			-- Столб света в небо: у воды яркий, кверху тает.
			local mast = ghost("Pillar", Vector3.one * 0.2)
			mast.Position = spot - Vector3.new(0, 1, 0)
			local low = Ui.new("Attachment", { Parent = mast })
			local high = Ui.new("Attachment", { Position = Vector3.new(0, 46, 0), Parent = mast })
			for i, wide in { 7, 2.6 } do
				local beam = Ui.new("Beam", {
					Attachment0 = low,
					Attachment1 = high,
					FaceCamera = true,
					Width0 = wide,
					Width1 = wide * 0.7,
					LightEmission = 0.8,
					LightInfluence = 0,
					Texture = SMOKE,
					TextureLength = 30,
					TextureSpeed = -2,
					Color = ColorSequence.new(if i == 1 then color else pale),
					Transparency = keys({ { 0, 0.1 }, { 0.35, 0.45 }, { 1, 1 } }),
					Parent = mast,
				})
				TweenService:Create(beam, TweenInfo.new(0.7, Enum.EasingStyle.Quad), {
					Width0 = 0,
					Width1 = 0,
				}):Play()
			end
		end,
		destroy = function()
			ScreenFx.rumble(0)
			for _, sound in sounds do
				sound:Destroy()
			end
			folder:Destroy()
		end,
	}
	return self
end

return CastFx
