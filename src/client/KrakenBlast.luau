--!strict
-- Большой огненный взрыв (client/KrakenAmmo) и пуля, которая к нему летит.
--
-- Огонь снят с расчёта настоящего пламени (art/harbor/blast.py): 64 кадра — вспышка,
-- клубы огня, чёрный дым. Главный клуб идёт на щите лицом к камере, соседние кадры перетекают друг в
-- друга, поэтому движется плавно. Вокруг — такие же клубы поменьше частицами, горящие обломки с
-- дымными хвостами, угли, ударная волна и столб дыма.
-- Только вид и только у клиента.

local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")

local KrakenFx = require(script.Parent.KrakenFx)
local KrakenStrike = require(script.Parent.KrakenStrike)
local Ui = require(script.Parent.Ui)

local KrakenBlast = {}

-- Четыре листа 1024² по 4 × 4 кадра: один лист 2048² Roblox сам ужимает вдвое, и огонь мылится.
local SHEETS = {
	"rbxassetid://127210276757658",
	"rbxassetid://95029434914495",
	"rbxassetid://131175598313137",
	"rbxassetid://108673065821211",
}
local SMALL = "rbxassetid://136597374882237" -- все 64 кадра на одном листе 1024²: для частиц
local CELL, SIDE, FRAMES = 256, 4, 64
local TEXTURES = "rbxasset://textures/particles/"
local ghost, keys, emit, keep = KrakenStrike.ghost, KrakenStrike.keys, KrakenFx.emit, KrakenFx.keep
local rng = Random.new()

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local FLAME = ColorSequence.new({
	ColorSequenceKeypoint.new(0, rgb(255, 240, 180)),
	ColorSequenceKeypoint.new(0.3, rgb(255, 160, 44)),
	ColorSequenceKeypoint.new(1, rgb(190, 34, 8)),
})

-- Листы нужны в тот миг, когда пуля долетела. Качаем заранее и держим на экране почти прозрачными:
-- в видеопамять картинка попадает, только когда нарисована.
local warmed = false
function KrakenBlast.warm()
	if warmed then
		return
	end
	warmed = true
	task.spawn(function()
		local sheets = {}
		local gui = Ui.screen("KrakenBlastWarm", 0)
		for i, id in { SMALL, table.unpack(SHEETS) } do
			sheets[i] = Ui.new("ImageLabel", {
				Image = id,
				Size = UDim2.fromOffset(4, 4),
				Position = UDim2.fromOffset(4 * i, 0),
				BackgroundTransparency = 1,
				ImageTransparency = 0.98,
				Parent = gui,
			})
		end
		ContentProvider:PreloadAsync(sheets)
	end)
end

-- Клуб огня из листа: size — поперёк, студов (растёт), seconds — весь фильм.
local function fireball(at: Vector3, size: number, seconds: number, tilt: number)
	local holder = ghost({ Size = Vector3.one * 0.2, Position = at, Transparency = 1 })
	local gui = Ui.new("BillboardGui", {
		Adornee = holder,
		Size = UDim2.fromScale(size, size),
		StudsOffset = Vector3.new(0, 0, 5), -- к камере: иначе щит разрежет голову пополам
		LightInfluence = 0,
		Brightness = 1.15,
		ClipsDescendants = false,
		ResetOnSpawn = false,
		Parent = holder,
	})
	local layers: { ImageLabel } = {}
	for i = 1, 2 do
		layers[i] = Ui.new("ImageLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Image = SHEETS[1],
			ImageRectSize = Vector2.new(CELL, CELL),
			ImageTransparency = 1,
			Rotation = tilt,
			ZIndex = i,
			Parent = gui,
		})
	end
	keep(holder, seconds + 0.2)
	local begins = workspace:GetServerTimeNow()
	KrakenFx.run(function(t)
		if not holder.Parent then
			return false
		end
		local u = math.clamp((t - begins) / seconds, 0, 1)
		-- Вспышка быстрая, дым ленивый.
		local film = (FRAMES - 1) * (1 - (1 - u) ^ 1.4)
		local frame = math.floor(film)
		local mix = film - frame
		for i, layer in layers do
			local n = math.min(frame + i - 1, FRAMES - 1)
			local sheet, cell = n // SIDE ^ 2, n % SIDE ^ 2
			layer.Image = SHEETS[sheet + 1]
			layer.ImageRectOffset = Vector2.new(cell % SIDE, cell // SIDE) * CELL
		end
		local fade = math.clamp((u - 0.78) / 0.22, 0, 1)
		-- Нижний кадр держится целиком, верхний проявляется на нём: клуб не мерцает.
		layers[1].ImageTransparency = fade
		layers[2].ImageTransparency = 1 - mix * (1 - fade)
		-- На первых кадрах клуб занимает 0,4 клетки, на последних 0,8: сам он вспухает рывком и дальше
		-- растёт медленно.
		local grown = 0.3 + 0.45 * (1 - math.exp(-30 * u)) + 0.3 * u
		local wide = size * grown / (0.4 + 0.4 * math.min(1, film / 32))
		gui.Brightness = 1.45 - 0.5 * math.min(1, u * 4)
		gui.Size = UDim2.fromScale(wide, wide)
		gui.StudsOffset = Vector3.new(0, wide * (0.04 + 0.12 * u), 5)
		return u < 1
	end)
end

-- Горящий обломок: летит по дуге, за ним огонь и дым.
local function debris(at: Vector3, out: Vector3, power: number)
	local size = rng:NextNumber(0.4, 0.95)
	local part = ghost({
		Name = "Ember",
		Size = Vector3.new(size, size * 0.7, size * 1.2),
		Position = at,
		Color = rgb(255, 122, 30),
		Material = Enum.Material.Neon,
	})
	Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "fire_main.dds",
		Color = FLAME,
		LightEmission = 0.9,
		LightInfluence = 0,
		Brightness = 2.4,
		Rotation = NumberRange.new(0, 360),
		Speed = NumberRange.new(0, 2),
		Lifetime = NumberRange.new(0.25, 0.5),
		Size = keys({ { 0, size * 2 }, { 1, 0.2 } }),
		Transparency = keys({ { 0, 0.1 }, { 1, 1 } }),
		Rate = 46,
		ZOffset = 1,
		Parent = part,
	})
	Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(rgb(64, 50, 44), rgb(30, 28, 30)),
		LightInfluence = 0.6,
		Rotation = NumberRange.new(0, 360),
		Speed = NumberRange.new(0, 1.5),
		Acceleration = Vector3.new(0, 3, 0),
		Lifetime = NumberRange.new(0.8, 1.4),
		Size = keys({ { 0, size }, { 1, size * 3.4 } }),
		Transparency = keys({ { 0, 0.4 }, { 1, 1 } }),
		Rate = 26,
		Parent = part,
	})
	local speed = (rng:NextUnitVector() + out * 0.6 + Vector3.new(0, 0.9, 0)).Unit
		* rng:NextNumber(30, 58)
		* power
	local turn = rng:NextUnitVector() * 9
	local begins, long = workspace:GetServerTimeNow(), rng:NextNumber(1, 1.7)
	keep(part, long + 1.4)
	KrakenFx.run(function(t)
		if not part.Parent then
			return false
		end
		local k = t - begins
		if k >= long then
			part.Transparency = 1
			for _, one in part:GetChildren() do
				if one:IsA("ParticleEmitter") then
					one.Enabled = false
				end
			end
			return false
		end
		part.CFrame = CFrame.new(at + speed * k - Vector3.new(0, 32 * k * k, 0))
			* CFrame.Angles(turn.X * k, turn.Y * k, turn.Z * k)
		-- Раскалённый камень остывает: корка темнеет, жар виден только в трещинах.
		if k > long * 0.3 and part.Material == Enum.Material.Neon then
			part.Material = Enum.Material.CrackedLava
			part.Color = rgb(190, 96, 48)
		end
		return true
	end)
end

-- Клубы поменьше из того же листа, частицами: каждый проигрывает фильм один раз.
local function puffs(holder: Instance, count: number, size: number, speed: number)
	emit(holder, count, {
		Texture = SMALL,
		FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
		FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
		LightInfluence = 0,
		Brightness = 1,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-14, 14),
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(speed * 0.5, speed),
		Drag = 3.2,
		Acceleration = Vector3.new(0, 5, 0),
		Lifetime = NumberRange.new(1.1, 1.9),
		Size = keys({ { 0, size * 0.8 }, { 0.15, size * 1.25 }, { 1, size * 1.35 } }),
		Transparency = keys({ { 0, 0 }, { 0.75, 0.15 }, { 1, 1 } }),
		ZOffset = 3,
	})
end

-- out — от чего отлетает; power 0…1; grand — мой бой: всё сразу, чужой легче.
function KrakenBlast.boom(at: Vector3, out: Vector3, power: number, grand: boolean)
	local big = 0.8 + 0.35 * power
	local holder =
		ghost({ Size = Vector3.one * 3, CFrame = CFrame.lookAlong(at, out), Transparency = 1 })
	keep(holder, 5)

	-- Одна белая вспышка: раскалённый шар вспухает и тает.
	local core = ghost({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 3,
		Position = at,
		Color = rgb(255, 246, 214),
		Material = Enum.Material.Neon,
		Transparency = 0,
	})
	TweenService:Create(
		core,
		TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * 17 * big, Transparency = 1 }
	):Play()
	keep(core, 0.2)

	fireball(at + out * 2, 46 * big, 2.6, rng:NextNumber(-18, 18))
	puffs(holder, if grand then 7 else 3, 20 * big, 30)
	-- Вторая волна: рвануло то, что разлетелось.
	task.delay(0.18, function()
		if holder.Parent then
			puffs(holder, if grand then 5 else 2, 25 * big, 46)
			KrakenFx.sparks(at, out + Vector3.yAxis, 30, KrakenFx.Hot, 80)
		end
	end)

	-- Ударная волна: только кольца. Стеклянный пузырь (KrakenFx.bubble) нельзя: сквозь стекло Roblox
	-- не рисует ни частиц, ни щитов, и взрыв пропадает.
	KrakenFx.ring(at, 60 * big, rgb(255, 190, 110), 0.5)
	local ground = Vector3.new(at.X, 2, at.Z)
	KrakenFx.ring(ground + out * 6, 74 * big, rgb(255, 214, 160), 0.7)
	KrakenFx.puff(ground + out * 14, 14, rgb(196, 170, 138), 6, 58)

	KrakenFx.sparks(at, out + Vector3.yAxis, math.floor(60 + 40 * power), KrakenFx.Hot, 92)
	for _ = 1, if grand then 11 else 4 do
		debris(at + out * 2, out, big)
	end

	-- Угли долго кружат и гаснут, над головой висит дым.
	emit(holder, if grand then 90 else 30, {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(rgb(255, 226, 150), rgb(255, 82, 14)),
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = 3,
		SpreadAngle = Vector2.new(180, 180),
		Speed = NumberRange.new(12, 46),
		Drag = 2.4,
		Acceleration = Vector3.new(2, 3.5, 0),
		Lifetime = NumberRange.new(1.4, 3.4),
		Size = keys({ { 0, 0.55 }, { 0.7, 0.35 }, { 1, 0 } }),
	})
	task.delay(0.5, function()
		if holder.Parent then
			emit(holder, if grand then 16 else 6, {
				Texture = TEXTURES .. "smoke_main.dds",
				Color = ColorSequence.new(rgb(58, 46, 42), rgb(24, 23, 26)),
				LightInfluence = 0.7,
				Rotation = NumberRange.new(0, 360),
				RotSpeed = NumberRange.new(-24, 24),
				SpreadAngle = Vector2.new(180, 180),
				Speed = NumberRange.new(3, 11),
				Drag = 1.6,
				Acceleration = Vector3.new(0.8, 7, 0),
				Lifetime = NumberRange.new(2, 3.6),
				Size = keys({ { 0, 5 }, { 0.4, 11 * big }, { 1, 17 * big } }),
				Transparency = keys({ { 0, 1 }, { 0.12, 0.45 }, { 0.6, 0.68 }, { 1, 1 } }),
			})
		end
	end)

	local light = Ui.new("PointLight", {
		Color = rgb(255, 156, 64),
		Range = 60,
		Brightness = 5,
		Shadows = false,
		Parent = holder,
	})
	TweenService:Create(
		light,
		TweenInfo.new(1.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Brightness = 0 }
	):Play()
end

-- Пуля горит: раскалённое ядро, длинный рваный язык и густой дым. put ставит её каждый кадр.
function KrakenBlast.meteor(): { put: (at: CFrame) -> (), stop: () -> () }
	local core = ghost({
		Name = "Meteor",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.1,
		Color = rgb(255, 232, 170),
		Material = Enum.Material.Neon,
	})
	Ui.new("PointLight", {
		Color = rgb(255, 150, 50),
		Range = 34,
		Brightness = 7,
		Shadows = false,
		Parent = core,
	})
	local tails: { Trail } = {}
	local function tail(
		wide: number,
		color: ColorSequence,
		clear: number,
		seconds: number,
		glow: number
	)
		local up = Ui.new("Attachment", { Position = Vector3.new(0, wide / 2, 0), Parent = core })
		local down =
			Ui.new("Attachment", { Position = Vector3.new(0, -wide / 2, 0), Parent = core })
		table.insert(
			tails,
			Ui.new("Trail", {
				Attachment0 = up,
				Attachment1 = down,
				Color = color,
				Transparency = NumberSequence.new(clear, 1),
				WidthScale = keys({ { 0, 1 }, { 1, 0.1 } }),
				Lifetime = seconds,
				MinLength = 0.1,
				FaceCamera = true,
				LightEmission = glow,
				LightInfluence = 0,
				Parent = core,
			})
		)
	end
	tail(1, ColorSequence.new(rgb(255, 250, 220), rgb(255, 180, 60)), 0, 0.12, 1)
	tail(2, ColorSequence.new(rgb(255, 170, 50), rgb(200, 40, 10)), 0.35, 0.26, 0.9)
	local fires: { ParticleEmitter } = {}
	local function burn(props: { [string]: any })
		props.Parent = core
		table.insert(fires, Ui.new("ParticleEmitter", props))
	end
	burn({
		Texture = TEXTURES .. "fire_main.dds",
		Color = FLAME,
		LightEmission = 0.9,
		LightInfluence = 0,
		Brightness = 3,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-160, 160),
		Speed = NumberRange.new(0, 5),
		SpreadAngle = Vector2.new(180, 180),
		Lifetime = NumberRange.new(0.2, 0.46),
		Size = keys({ { 0, 2.5 }, { 0.3, 3.4 }, { 1, 0.4 } }),
		Transparency = keys({ { 0, 0.05 }, { 0.6, 0.35 }, { 1, 1 } }),
		Rate = 190,
		ZOffset = 1,
	})
	burn({
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(rgb(84, 58, 44), rgb(30, 28, 30)),
		LightInfluence = 0.5,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		Speed = NumberRange.new(0, 3),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 4, 0),
		Lifetime = NumberRange.new(0.9, 1.7),
		Size = keys({ { 0, 1.2 }, { 0.3, 3 }, { 1, 5.4 } }),
		Transparency = keys({ { 0, 0.8 }, { 0.15, 0.35 }, { 0.6, 0.62 }, { 1, 1 } }),
		Rate = 80,
	})
	burn({
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(rgb(255, 230, 150), rgb(255, 90, 20)),
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = 3,
		Speed = NumberRange.new(4, 14),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -22, 0),
		Lifetime = NumberRange.new(0.4, 0.9),
		Size = keys({ { 0, 0.45 }, { 1, 0 } }),
		Rate = 90,
	})
	local dead = false
	return {
		put = function(at)
			core.CFrame = at
		end,
		stop = function()
			if dead then
				return
			end
			dead = true
			core.Transparency = 1
			for _, one in fires do
				one.Enabled = false
			end
			for _, one in tails do
				one.Enabled = false
			end
			for _, light in core:GetChildren() do
				if light:IsA("PointLight") then
					light.Enabled = false
				end
			end
			keep(core, 2) -- хвост дотлевает
		end,
	}
end

return KrakenBlast
