--!strict
-- Орбитальный удар механического патрона. Маяк впивается когтями в лоб Кракена, камера взлетает на
-- орбиту: над ней проходит огромная станция (art/harbor/station.py), её пушка бьёт мимо камеры в
-- планету, луч падает с неба (Config.Kraken.Orbit секунд от попадания до луча) и
-- вбивает Кракена в логово; на коже остаётся дымящаяся подпалина. Кат-сцену видит только свой боец,
-- маяк, луч и подпалину — все рядом. Урон считает сервер.

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Kraken = require(script.Parent.Controllers.Kraken)
local KrakenFx = require(script.Parent.KrakenFx)
local KrakenShells = require(script.Parent.KrakenShells)
local KrakenSound = require(script.Parent.KrakenSound)
local KrakenStrike = require(script.Parent.KrakenStrike)
local ScreenFx = require(script.Parent.ScreenFx)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Ui)

local KrakenOrbit = {}

local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight + 0.35, K.Z)
local TEXTURES = "rbxasset://textures/particles/"
local ghost, keys, emit = KrakenStrike.ghost, KrakenStrike.keys, KrakenFx.emit
local SPACE = Vector3.new(K.X, 5200, K.Z) -- где висит спутник: выше погружения и облаков
local BEACON = 2.6 -- маяк на коже крупнее, чем в ружье: иначе когтей не видно
-- Кадры, секунды от попадания: вгрызся, взгляд в небо, станция пролетает над камерой, кадр спереди,
-- залп, снова бой. Луч бьёт в LONG.
local BITE, RISE, CUT, FIRE, BACK = 1.62, 1.86, 3.2, 3.9, 4.55
-- Укус: завис над кожей с раскрытыми когтями, удар, три рывка вглубь.
local SLAM = 0.46
local GNAWS = { 0.72, 0.95, 1.18 }
local LONG = Config.Kraken.Orbit
local STAY = 1.05 -- сколько держится луч
KrakenOrbit.Watch = 1.15 -- столько после удара камера смотрит на Кракена
KrakenOrbit.warm = false -- картинки планеты уже в видеопамяти (KrakenAmmo.warm)
local AZURE, PALE = Color3.fromRGB(70, 190, 255), Color3.fromRGB(224, 248, 255)
local BEAM = Color3.fromRGB(44, 122, 255) -- неон светлеет: чистая лазурь на нём уходит в зелень

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Космос --------------------------------------------------------------------------------------------

-- Огни станции (art/harbor/station.py, LAMPS): вспышек в секунду (не чаще трёх) и доля времени, когда горит.
type Blink = { color: Color3, rate: number, on: number }
local BLINKS: { [string]: Blink } = {
	Red = { color = Color3.fromRGB(255, 40, 28), rate = 1.6, on = 0.5 },
	Green = { color = Color3.fromRGB(40, 255, 96), rate = 1.1, on = 0.7 },
	Amber = { color = Color3.fromRGB(255, 160, 24), rate = 2.4, on = 0.45 },
	White = { color = Color3.fromRGB(240, 250, 255), rate = 2.8, on = 0.18 },
}

type Space = {
	step: (k: number) -> (),
	shot: (k: number) -> (CFrame, number, number, string),
	destroy: () -> (),
}

-- Станция смотрит в −Z, в ней шестьдесят студов длины и семьдесят размаха, а громадной её делает камера:
-- она проходит вплотную. Больше нельзя: предметы дальше нескольких сотен студов Roblox на слабом
-- телефоне прячет, и вместо космоса видно небо.
local HULL = 1
local PLANET = SPACE + Vector3.new(-138, -124, -276) -- середина планеты
local GLOBE = 207 -- её радиус
-- Пролёт: станция выходит из-за камеры, проносится над ней и уходит к планете.
local COURSE = Vector3.new(-0.22, -0.1, -1).Unit
local LANE = SPACE + Vector3.new(15.7, 8.3, 0)
-- Залп: станция уже довернулась, пушка смотрит прямо в планету.
local AIM = (PLANET - SPACE).Unit
local POST = CFrame.lookAlong(SPACE - AIM * 53, AIM)
local PARTS: { { any } } = {
	{ "station_core", CFrame.identity },
	{ "station_drum", CFrame.identity },
	{ "station_nose", CFrame.identity },
	{ "station_aft", CFrame.identity },
	{ "station_wing", CFrame.new(6.2 * HULL, 0, 5.6 * HULL) },
	{ "station_wing", CFrame.new(6.2 * HULL, 0, -5 * HULL) },
	{ "station_wing", CFrame.new(-6.2 * HULL, 0, 5.6 * HULL) * CFrame.Angles(0, 0, math.pi) },
	{ "station_wing", CFrame.new(-6.2 * HULL, 0, -5 * HULL) * CFrame.Angles(0, 0, math.pi) },
}

-- Чёрная коробка со звёздами, планета и станция. Строится, пока маяк впивается, а видна станет в
-- RISE: иначе кадр подвис бы на склейке. Свет на эти секунды тоже космический.
local function buildSpace(): Space
	local model = Ui.new("Model", { Name = "KrakenSpace" })
	local far = 330
	local veiled: { BasePart } = {} -- прячутся до склейки: с земли коробку было бы видно
	for _, way in
		{
			Vector3.xAxis,
			-Vector3.xAxis,
			Vector3.yAxis,
			-Vector3.yAxis,
			Vector3.zAxis,
			-Vector3.zAxis,
		}
	do
		local side = Vector3.new(1, 1, 1) - way:Abs()
		table.insert(
			veiled,
			ghost({
				Name = "Void",
				Size = side * far * 2 + way:Abs(),
				Position = SPACE + way * far,
				Color = Color3.fromRGB(2, 3, 8),
				Material = Enum.Material.Neon,
				Transparency = 1,
				Parent = model,
			})
		)
	end
	local rng = Random.new(7)
	for i = 1, 170 do
		local wide = rng:NextNumber(0.35, 0.95)
		local tone = rng:NextNumber()
		ghost({
			Name = "Star",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * wide * (if i % 25 == 0 then 1.7 else 1),
			Position = SPACE + rng:NextUnitVector() * 274,
			Color = if tone < 0.6
				then Color3.fromRGB(236, 242, 255)
				elseif tone < 0.8 then Color3.fromRGB(150, 196, 255)
				else Color3.fromRGB(255, 220, 170),
			Material = Enum.Material.Neon,
			Parent = model,
		})
	end
	-- Планета — шапка сферы, верхом к камере (art/harbor/globe.py: +X — вправо на экране, −Z — вверх).
	local front = (SPACE - PLANET).Unit
	local right = (-front):Cross(Vector3.yAxis).Unit
	local globe = Skins.prop("planet", model, GLOBE / 40)
	local tiles: { MeshPart } = {}
	if globe then
		globe.put(CFrame.fromMatrix(PLANET, right, front, right:Cross(front)))
		for _, part in globe.model:GetDescendants() do
			if part:IsA("MeshPart") then
				part.Transparency = 1
				table.insert(tiles, part)
			end
		end
	end
	-- Под шапкой тёмный шар: пока картинки грузятся, видна ночная планета, а не белая.
	table.insert(
		veiled,
		ghost({
			Name = "Night",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * GLOBE * 1.985,
			Position = PLANET,
			Color = Color3.fromRGB(3, 7, 18),
			Transparency = 1,
			Parent = model,
		})
	)
	-- Сияние воздуха: кольцо вокруг видимого края, лицом к камере.
	local halo = Skins.prop("planet_air", model, GLOBE / 40)
	if halo then
		for _, part in halo.model:GetDescendants() do
			if part:IsA("MeshPart") then
				part.Transparency = 1
				table.insert(tiles, part)
			end
		end
	end
	local function breathe()
		local toward = workspace.CurrentCamera.CFrame.Position - PLANET
		local gap = toward.Magnitude
		if halo and gap > GLOBE * 1.02 and gap < GLOBE * 4 then
			local dip = GLOBE / gap
			local face = toward / gap
			local x = (right - face * right:Dot(face)).Unit
			halo.put(
				CFrame.fromMatrix(PLANET + face * GLOBE * dip, x, face, x:Cross(face)),
				math.sqrt(1 - dip * dip)
			)
		end
	end
	-- Пока картинки нет, Roblox рисует деталь белой. Поэтому шапка и сияние показываются, только когда
	-- картинки скачаны и уже побывали в кадре (0.98 — глазу не видно, а в видеопамять попадают).
	local loaded, ready, seen = false, false, 0
	task.spawn(function()
		local list: { Instance } = {}
		for _, prop in { globe, halo } :: { Skins.Prop } do
			table.insert(list, prop.model)
		end
		ContentProvider:PreloadAsync(list)
		loaded = true
	end)
	local function unveil()
		if ready then
			return
		end
		seen = if loaded and seen == 0 then os.clock() else seen
		ready = loaded and (KrakenOrbit.warm or os.clock() - seen > 0.3)
		for _, tile in tiles do
			tile.Transparency = if ready then 0 else 0.98
		end
	end

	-- Что ушло из кадра, Roblox тут же выгружает: глаза и щупальца Кракена после космоса были серыми, а планета
	-- мутной. Почти прозрачные копии всю сцену стоят перед камерой и держат картинки в памяти.
	local pupil, orb = Skins.prop("kraken_eye", model), Skins.prop("planet", model, 7 / 40)
	local arm = Skins.prop("kraken_tentacle", model)
	local sheets = Skins.prop("station_sheets", model) -- листы обшивки станции: одни на все её части
	for _, prop in { pupil, orb, arm, sheets } :: { Skins.Prop } do
		for _, part in prop.model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Transparency, part.CastShadow = 0.98, false
			end
		end
	end
	local function hold(k: number)
		local view = workspace.CurrentCamera.CFrame
		if pupil then
			pupil.put(view * CFrame.new(-1.2, -0.5, -2.6) * CFrame.Angles(0, math.pi, 0), 0.16)
		end
		if arm then
			arm.put(view * CFrame.new(0.9, -1, -2), 0.02)
		end
		if sheets then
			-- До склейки — почти во весь экран, иначе Roblox загрузит их мутными; дальше станция
			-- держит их сама, и листы уходят за спину.
			local near = if k < RISE then -1.1 else 6
			sheets.put(view * CFrame.new(0, 0, near), 0.9)
		end
		if orb and k < RISE then
			-- Ещё с укуса, во весь экран: чем крупнее деталь, тем чётче картинку грузит Roblox, и к
			-- выходу в космос планета уже резкая.
			orb.put(view * CFrame.new(0, 0, -2.3) * CFrame.Angles(math.pi / 2, 0, 0), 0.2)
		elseif orb then
			orb.put(view * CFrame.new(-0.5, -0.3, -1.4) * CFrame.Angles(math.pi / 2, 0, 0), 0.05)
		end
	end

	local lamps: { { part: MeshPart, blink: Blink, shift: number } } = {}
	local lit: { MeshPart } = {}
	local function dress(name: string): Skins.Prop?
		local prop = Skins.prop(name, model, HULL)
		if prop then
			for _, part in prop.model:GetDescendants() do
				if part:IsA("MeshPart") then
					part.CastShadow = true -- тени надстроек на корпусе показывают размер
				end
			end
			for key, part in prop.glow do
				local color = key:match("Lamp(%a+)$")
				local blink = if color then BLINKS[color] else nil
				if blink then
					part.Color = blink.color
					-- Соседние части мигают вразнобой.
					table.insert(lamps, { part = part, blink = blink, shift = #lamps * 0.37 })
				elseif key:find("Win") then
					part.Color = Color3.fromRGB(255, 226, 160)
				else
					part.Color = BEAM
					if name == "station_gun" then
						table.insert(lit, part)
					end
				end
			end
		end
		return prop
	end
	local hull: { { any } } = {}
	for _, spec in PARTS do
		local prop = dress(spec[1])
		if prop then
			table.insert(hull, { prop, spec[2] })
		end
	end
	local ring, gun = dress("station_ring"), dress("station_gun")

	-- Дуло: свет, стягивающиеся искры, шар заряда, блик.
	local muzzle = ghost({ Size = Vector3.one * 0.3, Transparency = 1, Parent = model })
	local heat = Ui.new(
		"PointLight",
		{ Color = BEAM, Range = 44, Brightness = 0, Shadows = false, Parent = muzzle }
	)
	-- Отсвет планеты снизу слева: теневой борт станции не проваливается в черноту.
	local shine = ghost({ Size = Vector3.one * 0.3, Transparency = 1, Parent = model })
	local fill = Ui.new("PointLight", {
		Color = Color3.fromRGB(170, 200, 255),
		Range = 60,
		Brightness = 0,
		Shadows = false,
		Parent = shine,
	})
	local gather = ghost({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 11.4,
		Transparency = 1,
		Parent = model,
	})
	local inward = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(PALE, AZURE),
		LightEmission = 1,
		LightInfluence = 0,
		Shape = Enum.ParticleEmitterShape.Sphere,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(1.6),
		Speed = NumberRange.new(13, 17),
		Lifetime = NumberRange.new(0.28, 0.36),
		Size = keys({ { 0, 0 }, { 0.5, 0.65 }, { 1, 0.15 } }),
		LockedToPart = true,
		Rate = 0,
		Parent = gather,
	})
	-- Блик: мягкий ореол и длинная черта, как в объективе. ahead — сколько студов к камере: ореол
	-- выглядывает из-за корпуса.
	local function glint(ahead: number, size: number, seconds: number)
		for _, spec in
			{ { size, 0, 0.35 }, { size * 0.45, 0, 0 }, { size * 0.5, -2.6, 0.1 } } :: { { number } }
		do
			emit(muzzle, 1, {
				Texture = TEXTURES .. "sparkles_main.dds",
				Color = ColorSequence.new(PALE, AZURE),
				LightEmission = 1,
				LightInfluence = 0,
				Brightness = 2,
				ZOffset = ahead,
				LockedToPart = true,
				Speed = NumberRange.new(0),
				Lifetime = NumberRange.new(seconds),
				Squash = NumberSequence.new(spec[2]),
				Size = keys({ { 0, 0 }, { 0.4, spec[1] }, { 1, 0 } }),
				Transparency = keys({ { 0, 1 }, { 0.35, spec[3] }, { 1, 1 } }),
			})
		end
	end
	local ball = ghost({
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.1,
		Color = PALE,
		Material = Enum.Material.Neon,
		Parent = model,
	})
	local rays: { Part } = {}
	for i, tone in { PALE, BEAM, BEAM } do
		rays[i] = ghost({
			Name = "Ray",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, 0.1, 0.1),
			Color = tone,
			Material = if i == 3 then Enum.Material.ForceField else Enum.Material.Neon,
			Transparency = 1,
			Parent = model,
		})
	end
	model.Parent = workspace

	local keep: { [string]: any } = {}
	local air: Atmosphere? = nil
	local tints: { ColorCorrectionEffect } = {} -- грозовая синева арены: в космосе её нет
	local entered, turned, glinted, passed = false, false, false, false
	local function sun(clock: number, latitude: number)
		Lighting.ClockTime, Lighting.GeographicLatitude = clock, latitude
	end
	local deep: ColorCorrectionEffect? = nil
	local function enter()
		entered = true
		for _, part in veiled do
			part.Transparency = 0
		end
		for _, name in
			{
				"Brightness",
				"Ambient",
				"OutdoorAmbient",
				"ExposureCompensation",
				"ClockTime",
				"GeographicLatitude",
				"EnvironmentDiffuseScale",
				"EnvironmentSpecularScale",
			}
		do
			keep[name] = (Lighting :: any)[name]
		end
		for _, inst in Lighting:GetChildren() do
			if
				inst:IsA("ColorCorrectionEffect")
				and inst.Enabled
				and (inst:GetAttribute("Harbor") or inst.Name == "KrakenTone")
			then
				inst.Enabled = false
				table.insert(tints, inst)
			end
		end
		air = Lighting:FindFirstChildOfClass("Atmosphere")
		Lighting:SetAttribute("Dive", true) -- Controllers/DayNight пока не трогает свет
		if air then
			air.Parent = nil
		end
		Lighting.Brightness, Lighting.ExposureCompensation = 3.4, 0
		Lighting.Ambient, Lighting.OutdoorAmbient =
			Color3.fromRGB(62, 74, 104), Color3.fromRGB(62, 74, 104)
		-- Небо лагуны здесь не отражается: с ним ночная сторона планеты серела.
		Lighting.EnvironmentDiffuseScale, Lighting.EnvironmentSpecularScale = 0, 0
		-- Ночь чёрная, облака белые: солнце чуть подсвечивает и матовую ночную сторону.
		deep = Ui.new("ColorCorrectionEffect", {
			Name = "KrakenDeep",
			Contrast = 0.2,
			Saturation = 0.1,
			Parent = Lighting,
		})
		sun(15, 60) -- слева сверху из-за камеры: освещён тот борт, что виден
	end

	-- Где станция и насколько выдвинута пушка.
	local function pose(k: number): (CFrame, number)
		local out = 3.4 * HULL * smooth((k - CUT - 0.05) / 0.4)
		if k < CUT then
			local u = math.clamp((k - RISE) / (CUT - RISE), 0, 1)
			local gone = -46 + 100 * (1 - (1 - u) ^ 1.75)
			return CFrame.lookAlong(LANE + COURSE * gone, COURSE) * CFrame.Angles(
				0,
				0,
				-0.2 + 0.1 * u
			),
				0
		end
		local kick = if k > FIRE then 1.7 * math.exp(-6 * (k - FIRE)) else 0
		return POST * CFrame.new(0, 0, -1.7 * (k - CUT) + kick) * CFrame.Angles(
			0,
			0,
			0.32 + 0.05 * (k - CUT)
		),
			out - kick
	end
	return {
		step = function(k: number)
			if not entered and k >= RISE then
				enter()
			end
			if entered then
				unveil()
				breathe()
			end
			if k > -1 then
				hold(k)
			end
			if not turned and k >= CUT then
				turned = true
				sun(9, 0) -- справа спереди: на щите видна граница света и тени
			end
			local body, out = pose(k)
			for _, spec in hull do
				spec[1].put(body * spec[2])
			end
			if ring then
				ring.put(body * CFrame.new(0, 0, 14 * HULL) * CFrame.Angles(0, 0, k * 0.5))
			end
			local barrel = body * CFrame.new(0, 0, -17.6 * HULL - out)
			if gun then
				gun.put(barrel * CFrame.Angles(0, 0, k * 0.4))
			end
			for _, lamp in lamps do
				local blink = lamp.blink
				local beat = (k * blink.rate + lamp.shift) % 1
				lamp.part.Transparency = if beat < blink.on then 0 else 0.88
			end
			local charge = smooth((k - FIRE + 0.62) / 0.58)
			local tip = barrel * CFrame.new(0, 0, -11.2 * HULL)
			for _, part in lit do
				part.Color = BEAM:Lerp(AZURE, charge)
			end
			muzzle.CFrame, gather.CFrame = tip, tip
			if entered then
				shine.CFrame = workspace.CurrentCamera.CFrame * CFrame.new(-14, -12, -6)
				fill.Brightness = if k < CUT then 1.6 else 0.9
			end
			inward.Rate = if k > CUT and k < FIRE then 260 * charge else 0
			heat.Brightness = if k > CUT then 0.8 * charge else 0
			if not glinted and k > CUT - 0.5 then
				glinted = true
				glint(40, 30, 0.5)
				task.delay(0.62, function()
					if model.Parent then
						glint(2, 15, FIRE - CUT)
					end
				end)
			end
			local hum = 1 + 0.07 * math.sin(k * 70)
			ball.CFrame = tip
			ball.Size = Vector3.one
				* math.max(0.05, (if k < FIRE then 1.8 * charge ^ 1.5 else 3) * hum)
			-- Рокот, пока громада идёт над головой; толчок, когда луч проходит у самой камеры.
			local over = math.exp(-((k - RISE - 0.5) / 0.32) ^ 2)
			ScreenFx.rumble(
				if k < RISE
					then 0
					elseif k < CUT then 0.3 * over
					elseif k < FIRE then 0.1 * charge
					else 0.46
			)
			if k >= FIRE then
				if not passed then
					passed = true
					ScreenFx.shake(1.1)
				end
				local since = k - FIRE
				local long = math.min(1, since / 0.14) * 187
				for i, ray in rays do
					local wide = (if i == 1 then 1.5 elseif i == 2 then 2.9 else 4.6)
						* hum
						* (1 + 0.6 * math.exp(-14 * since))
					ray.Transparency = if i == 1 then 0 elseif i == 2 then 0.62 else 0
					ray.Size = Vector3.new(long, wide, wide)
					ray.CFrame = tip
						* CFrame.new(0, 0, -long / 2)
						* CFrame.Angles(0, math.pi / 2, 0)
				end
			end
		end,
		shot = function(k: number): (CFrame, number, number, string)
			if k < CUT then
				-- Планета наискосок, станция выползает из-за головы и заслоняет полнеба.
				local u = math.clamp((k - RISE) / (CUT - RISE), 0, 1)
				local at = SPACE + Vector3.new(-10 + 34 * smooth(u), 14 - 14 * smooth(u), -200) / 3
				return CFrame.lookAt(SPACE + Vector3.new(0, 0, 3.3 * u), at) * CFrame.Angles(
					0,
					0,
					0.07 - 0.05 * u
				),
					66 - 8 * u,
					60,
					"craft"
			end
			-- Перед носом: медленный наезд, луч бьёт мимо камеры, она разворачивается за ним и падает.
			local u = math.clamp((k - CUT) / (FIRE - CUT), 0, 1)
			local since = math.max(0, k - FIRE)
			local swing = smooth((since - 0.1) / 0.34)
			local fall = math.clamp((since - 0.16) / (BACK - FIRE - 0.16), 0, 1)
			local eye = POST
				* CFrame.new(7.6 - u - 1.6 * swing, 3.2 - 0.3 * u, -59 + 3 * u - 104 * fall * fall)
			return eye * CFrame.Angles(0, 2.9 - 2.84 * swing, 0) * CFrame.Angles(
				-0.09 + 0.06 * swing,
				0,
				-0.1 * swing
			),
				48 - 4 * u + 42 * swing,
				60,
				if since > 0 then "fall" else "front"
		end,
		destroy = function()
			ScreenFx.rumble(0)
			model:Destroy()
			if not entered then
				return
			end
			for name, value in keep do
				(Lighting :: any)[name] = value
			end
			for _, inst in tints do
				inst.Enabled = true
			end
			if air then
				air.Parent = Lighting
			end
			if deep then
				deep:Destroy()
			end
			Lighting:SetAttribute("Dive", nil)
		end,
	}
end

-- Луч с неба -----------------------------------------------------------------------------------------

type Beam = { step: (k: number, at: Vector3) -> (), destroy: () -> () }

-- k — секунды от удара (до него — отрицательные: в небе разгорается пятно).
local function buildBeam(grand: boolean): Beam
	local model = Ui.new("Model", { Name = "OrbitBeam", Parent = workspace })
	local high = 420
	local function rod(name: string, color: Color3, material: Enum.Material): Part
		return ghost({
			Name = name,
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(1, 0.1, 0.1),
			Color = color,
			Material = material,
			Transparency = 1,
			Parent = model,
		})
	end
	local core, coat = rod("Core", PALE, Enum.Material.Neon), rod("Coat", BEAM, Enum.Material.Neon)
	local skin = rod("Skin", BEAM, Enum.Material.ForceField)
	-- Кольца бегут по лучу вниз.
	local rings: { Part } = {}
	for i = 1, if grand then 9 else 4 do
		rings[i] = rod("Ring", PALE, Enum.Material.Neon)
	end
	-- Витки энергии вокруг луча: две спирали из следов.
	local whirls: { Part } = {}
	for i = 1, 2 do
		local part =
			ghost({ Name = "Whirl", Size = Vector3.one * 0.2, Transparency = 1, Parent = model })
		Ui.new("Trail", {
			Attachment0 = Ui.new(
				"Attachment",
				{ Position = Vector3.new(0, 0.9, 0), Parent = part }
			),
			Attachment1 = Ui.new(
				"Attachment",
				{ Position = Vector3.new(0, -0.9, 0), Parent = part }
			),
			FaceCamera = true,
			Color = ColorSequence.new(PALE, AZURE),
			LightEmission = 1,
			LightInfluence = 0,
			Lifetime = 0.3,
			Transparency = keys({ { 0, 0.1 }, { 1, 1 } }),
			WidthScale = keys({ { 0, 1 }, { 1, 0.1 } }),
			Parent = part,
		})
		whirls[i] = part
	end
	local foot =
		ghost({ Name = "Foot", Size = Vector3.new(4, 0.4, 4), Transparency = 1, Parent = model })
	local light = Ui.new(
		"PointLight",
		{ Color = AZURE, Range = 60, Brightness = 0, Shadows = false, Parent = foot }
	)
	local spray = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "sparkles_main.dds",
		Color = ColorSequence.new(PALE, AZURE),
		LightEmission = 1,
		LightInfluence = 0,
		Brightness = 3,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		Squash = NumberSequence.new(2, 0.6),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(85, 85),
		Speed = NumberRange.new(24, 62),
		Acceleration = Vector3.new(0, -60, 0),
		Drag = 1.5,
		Lifetime = NumberRange.new(0.3, 0.75),
		Size = keys({ { 0, 0.9 }, { 1, 0 } }),
		Rate = 0,
		Parent = foot,
	})
	-- Облака расходятся кольцом там, где луч их пробил.
	local sky =
		ghost({ Name = "Sky", Size = Vector3.new(1, 0.1, 1), Transparency = 1, Parent = model })
	local opened = false
	return {
		step = function(k: number, at: Vector3)
			local grow = math.clamp((k + 0.16) / 0.16, 0, 1) -- падает к цели
			local power = grow * (1 - smooth((k - STAY + 0.4) / 0.4))
			local hum = 1 + 0.05 * math.sin(k * 60) + 0.05 * math.noise(k * 24, 2)
			local bottom = at + Vector3.new(0, high * (1 - grow), 0)
			local span = math.max(1, high * grow)
			local middle = CFrame.new(bottom + Vector3.new(0, span / 2, 0))
				* CFrame.Angles(0, 0, math.pi / 2)
			local wide = 4.6 * power * hum * (1 + 0.7 * math.exp(-9 * math.max(0, k)))
			local on = power > 0.01
			for _, spec in
				{ { core, wide, 0 }, { coat, wide * 1.75, 0.68 }, { skin, wide * 2.5, 0 } } :: { { any } }
			do
				local part: Part = spec[1]
				part.Transparency = if on then spec[3] else 1
				part.Size = Vector3.new(span, math.max(0.05, spec[2]), math.max(0.05, spec[2]))
				part.CFrame = middle
			end
			for i, ring in rings do
				local v = (k * 2.6 + i / #rings) % 1
				local y = 95 * (1 - v)
				ring.Transparency = if on and y < span and k > 0 then 0.35 + 0.5 * v else 1
				ring.Size = Vector3.new(0.35, wide * (1.9 + 0.9 * v), wide * (1.9 + 0.9 * v))
				ring.CFrame = CFrame.new(at + Vector3.new(0, y, 0))
					* CFrame.Angles(0, 0, math.pi / 2)
			end
			for i, whirl in whirls do
				local v = (k * 3.2) % 1
				local a = v * 16 + i * math.pi
				whirl.CFrame = CFrame.new(
					at
						+ Vector3.new(
							math.cos(a) * wide * 1.35,
							60 * (1 - v),
							math.sin(a) * wide * 1.35
						)
				)
			end
			foot.Position = at
			spray.Rate = if k > 0 and on then (if grand then 260 else 110) * power else 0
			light.Brightness = 10 * power
			if not opened and k > -0.2 then
				opened = true
				sky.Position = at + Vector3.new(0, 130, 0)
				for i = 1, 2 do
					emit(sky, 1, {
						Texture = TEXTURES .. "explosion01_shockwave_main.dds",
						Color = ColorSequence.new(PALE, AZURE),
						LightEmission = 1,
						LightInfluence = 0,
						Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
						EmissionDirection = Enum.NormalId.Top,
						SpreadAngle = Vector2.zero,
						Speed = NumberRange.new(0.05),
						Lifetime = NumberRange.new(0.7 + 0.3 * i),
						Size = keys({ { 0, 10 }, { 1, 110 + 50 * i } }),
						Transparency = keys({ { 0, 0.1 }, { 0.6, 0.55 }, { 1, 1 } }),
					})
				end
			end
		end,
		destroy = function()
			model:Destroy()
		end,
	}
end

-- Подпалина -----------------------------------------------------------------------------------------

-- Держится на лбу и едет вместе с головой: тлеет, дымит, потом сходит.
local function scorch(mark: CFrame)
	local prop = Skins.prop("scorch", workspace)
	if not prop then
		return
	end
	local holder = ghost({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3, Transparency = 1 })
	local embers = Ui.new("PointLight", {
		Color = Color3.fromRGB(255, 120, 40),
		Range = 16,
		Brightness = 3,
		Shadows = false,
		Parent = holder,
	})
	local fire = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "fire_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(255, 220, 130), Color3.fromRGB(226, 60, 16)),
		LightEmission = 0.85,
		LightInfluence = 0,
		Speed = NumberRange.new(2, 6),
		SpreadAngle = Vector2.new(30, 30),
		Acceleration = Vector3.new(0, 10, 0),
		Lifetime = NumberRange.new(0.35, 0.65),
		Size = keys({ { 0, 0.5 }, { 0.3, 1.7 }, { 1, 0.2 } }),
		Transparency = keys({ { 0, 0.3 }, { 0.6, 0.3 }, { 1, 1 } }),
		Rate = 26,
		Parent = holder,
	})
	local smoke = Ui.new("ParticleEmitter", {
		Texture = TEXTURES .. "smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(56, 52, 56)),
		LightInfluence = 0.5,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-40, 40),
		Speed = NumberRange.new(4, 8),
		SpreadAngle = Vector2.new(18, 18),
		Acceleration = Vector3.new(0, 6, 0),
		Lifetime = NumberRange.new(1, 1.9),
		Size = keys({ { 0, 1 }, { 1, 5 } }),
		Transparency = keys({ { 0, 1 }, { 0.15, 0.45 }, { 1, 1 } }),
		Rate = 14,
		Parent = holder,
	})
	KrakenFx.keep(prop.model, 9)
	KrakenFx.keep(holder, 9)
	local from = workspace:GetServerTimeNow()
	KrakenFx.run(function(t)
		local k = t - from
		if k > 7.4 or not holder.Parent then
			prop.model:Destroy()
			holder:Destroy()
			return false
		end
		local at = Kraken.face * mark
		holder.CFrame = at
		-- Появляется под вспышкой луча, сходит, утягиваясь в шкуру.
		prop.put(
			at * CFrame.new(0, -0.35 - 1.1 * smooth((k - 6.2) / 1.2), 0),
			0.2 + 0.8 * smooth(k / 0.2)
		)
		fire.Enabled, smoke.Enabled = k < 1.7, k < 4.4
		embers.Brightness = 3 * (1 - smooth(k / 5))
		return true
	end)
end

-- Всё вместе ----------------------------------------------------------------------------------------

-- Как маяк вгрызается: когти (1 раскрыты, 0 сведены), высота над кожей, поворот, дрожь.
local function bite(k: number): (number, number, number, number)
	local slam = math.clamp((k - SLAM) / 0.07, 0, 1)
	local open = smooth(k / 0.3) * (1 - slam) + 0.3 * slam -- вошли широко, вокруг огонька
	local height = 0.34 + 0.3 * smooth(k / 0.32) - 0.5 * slam * slam
	local turn = 0.35 * smooth(k / SLAM)
	local shiver = math.exp(-16 * math.max(0, k - SLAM)) * slam * math.sin(k * 90) * 0.06
	for _, at in GNAWS do
		-- Перед рывком когти чуть отпускают, потом тянут корпус глубже с доворотом.
		local slack = math.clamp((k - at + 0.13) / 0.1, 0, 1)
		local pull = math.clamp((k - at) / 0.07, 0, 1)
		open += 0.45 * slack * (1 - pull) - 0.1 * pull
		height += 0.035 * slack * (1 - pull) - 0.03 * pull
		turn += 0.32 * smooth(pull)
		shiver += math.exp(-20 * math.max(0, k - at)) * pull * math.sin(k * 100) * 0.03
	end
	return open, height, turn, shiver
end

export type Orbit = {
	-- Каждый кадр; t — время сервера. false — всё кончилось.
	step: (t: number) -> boolean,
	-- Кадр кат-сцены или nil — камера свободна.
	shot: (t: number, home: Vector3) -> (CFrame?, number, number, string),
	destroy: () -> (),
}

-- at — куда попал маяк, в мире; lands — когда; grand — свой бой: с кат-сценой и звуком. onHit зовётся,
-- когда луч ударил.
function KrakenOrbit.start(
	at: Vector3,
	lands: number,
	hits: number,
	grand: boolean,
	onHit: (Vector3) -> ()
): Orbit
	local face = Kraken.face
	local spot = face:PointToObjectSpace(at)
	-- Поперёк кожи: лоб смотрит прямо, скулы — вбок и вверх (нормали модели kraken_titan). Чужой
	-- маяк попадает куда придётся — от середины черепа.
	local out = if spot.Z > -2.6
		then (spot - Vector3.new(0, 8.4, 2)).Unit
		elseif math.abs(spot.X) < 3 then Vector3.new(0, 0.06, -1).Unit
		else Vector3.new(0.33 * math.sign(spot.X), 0.47, -0.82).Unit
	local side = out:Cross(Vector3.xAxis)
	side = if side.Magnitude > 0.05 then side.Unit else Vector3.zAxis
	local skin = CFrame.fromMatrix(spot, side:Cross(out), out, side) -- +Y — наружу
	local shell = KrakenShells.build("tracker", workspace, true)
	-- Кожа вспухает валиком там, где вошёл коготь.
	local welts: { Part } = {}
	for i = 1, if grand then 5 else 0 do
		welts[i] = ghost({
			Name = "Welt",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 0.05,
			Color = Color3.fromRGB(104, 52, 196),
			Material = Enum.Material.SmoothPlastic,
		})
	end
	local function swell(base: CFrame, k: number, turn: number)
		local grown = math.clamp((k - SLAM) / 0.1, 0, 1)
		for _, when in GNAWS do
			grown += 0.22 * math.clamp((k - when) / 0.1, 0, 1)
		end
		for i, welt in welts do
			local size = 0.27 * grown
			welt.Size = Vector3.one * math.max(0.05, size)
			welt.CFrame = base
				* CFrame.Angles(0, -turn + i / #welts * math.pi * 2, 0)
				* CFrame.new(0.38, -0.07 * grown, 0)
		end
	end
	local function heal()
		for _, welt in welts do
			welt:Destroy()
		end
		table.clear(welts)
	end
	local space: Space? = nil
	local beam: Beam? = nil
	local done, over = false, false
	local heard: { [string]: boolean } = {}
	local shift = LONG - (hits - lands) -- опоздали с событием: кат-сцена короче, удар вовремя
	local function once(name: string, when: boolean, run: () -> ())
		if when and not heard[name] then
			heard[name] = true
			run()
		end
	end
	local function say(name: string, sound: string, when: boolean, power: number?, speed: number?)
		if grand then
			once(name, when, function()
				KrakenSound.play(sound, power, speed)
			end)
		end
	end
	local function leaveSpace()
		if space then
			space.destroy()
			space = nil
		end
	end
	local orbit: Orbit
	orbit = {
		step = function(t: number): boolean
			if over then
				return false
			end
			local k = t - lands + shift
			local base = Kraken.skin(skin)
			if shell and not done then
				local open, height, turn, shiver = bite(k)
				shell.put(
					base
						* CFrame.new(shiver, (height + 0.27) * BEACON, shiver * 0.6)
						* CFrame.Angles(math.pi, turn, 0),
					BEACON
				)
				shell.claws(open)
				swell(base, k, turn)
				shell.blink(k)
			end
			say("open", "servo", k > 0.02, 0.9)
			say("bite", "bite", k > SLAM, 1.3)
			once("slam", k > SLAM, function()
				KrakenFx.sparks(base.Position, base.UpVector, 16, KrakenFx.Hot, 9, 0.16)
				if grand then
					ScreenFx.shake(0.55)
				end
			end)
			for i, when in GNAWS do
				say("gnaw" .. i, "bite", k > when, 0.8, 1.15 + 0.12 * i)
				say("grind" .. i, "servo", k > when - 0.12, 0.55, 1.2 + 0.15 * i)
				say("beep" .. i, "beep", k > when + 0.08, 0.9, 0.9 + 0.12 * i)
				once("chew" .. i, k > when, function()
					KrakenFx.sparks(base.Position, base.UpVector, 9, KrakenFx.Hot, 7, 0.13)
					if grand then
						ScreenFx.shake(0.22)
					end
				end)
			end
			say("whip", "spin", k > BITE - 0.05, 1.2, 0.6)
			if grand then
				if k < BACK and not space then
					space = buildSpace()
				end
				if space then
					space.step(k)
					if k >= BACK then
						leaveSpace()
					end
				end
				say("over", "flyby", k > RISE - 0.2)
				say("hull", "hull", k > RISE - 0.1)
				say("aim", "servo", k > CUT + 0.05, 1, 0.6)
				say("charge", "charge", k > FIRE - 0.9)
				say("fire", "beam", k > FIRE)
				say("pass", "pass", k > FIRE)
				say("fall", "thunder", k > LONG - 0.12)
			end
			if k > LONG - 0.45 then
				local ray = beam or buildBeam(grand)
				beam = ray
				ray.step(k - LONG, Kraken.skin(skin).Position)
			end
			if k >= LONG and not done then
				done = true
				if shell then
					shell.model:Destroy()
				end
				heal()
				Kraken.woe("duck", hits, hits + 1.7, 0.16, 0.8)
				scorch(skin)
				local place = Kraken.skin(skin).Position
				KrakenFx.ring(CENTER + Vector3.new(0, 0.3, 0), 62, AZURE, 0.7)
				KrakenFx.puff(place, 16, Color3.fromRGB(226, 240, 250), 5, 30)
				onHit(place)
			end
			if k >= LONG + STAY and beam then
				beam.destroy()
				beam = nil
				over = true
				return false
			end
			return true
		end,
		shot = function(t: number, home: Vector3): (CFrame?, number, number, string)
			local k = t - lands + shift
			if k > LONG + KrakenOrbit.Watch then
				return nil, 0, 0, ""
			end
			if k < BITE then
				-- Вплотную к коже, сбоку: видно, как когти раскрылись, вошли и тянут маяк вглубь.
				local base = Kraken.skin(skin)
				local u = smooth(k / BITE)
				local lift = smooth((k - 1.3) / 0.32)
				local swing = (if spot.X >= 0 then 1 else -1) * (0.55 + 0.75 * u)
				local across = base.RightVector * math.cos(swing)
					+ base.LookVector * math.sin(swing)
				if across.Y < -0.2 then
					across = (across + Vector3.new(0, -0.2 - across.Y, 0)).Unit
				end
				local eye = base.Position
					+ base.UpVector * (2 - 0.55 * u + 2.6 * lift)
					+ across * (3.7 - 0.9 * u + 1.8 * lift)
					+ Vector3.new(0, 1 - 0.3 * u, 0)
				local look = base.Position
					+ base.UpVector * (0.8 - 0.45 * smooth(k / 0.7) + 0.5 * lift)
				return CFrame.lookAt(eye, look), 44 - 7 * u + 12 * lift, 30, "bite"
			elseif k < RISE then
				-- Рывок в небо.
				local u = (k - BITE) / (RISE - BITE)
				local base = Kraken.skin(skin)
				local toward = ((home - CENTER) * Vector3.new(1, 0, 1)).Unit
				local eye = base.Position + toward * (8 + 5 * u) + Vector3.new(0, 2 + 60 * u * u, 0)
				local look = toward * -0.55 + Vector3.yAxis * (0.2 + 2.2 * smooth(u * 1.5))
				return CFrame.lookAlong(eye, look), 60 + 34 * u, 14, "sky"
			elseif k < BACK and space then
				return space.shot(k)
			end
			-- Снова бой: снизу, из-за бойца, луч падает в кадр целиком; потом отъезд.
			local since = k - LONG
			local toward = ((home - CENTER) * Vector3.new(1, 0, 1)).Unit
			local left = toward:Cross(Vector3.yAxis)
			local pull = smooth(since / 1.1)
			local eye = CENTER
				+ toward * (24 + 6 * pull)
				+ left * (9 - 4 * pull)
				+ Vector3.new(0, 2.5 + 4 * pull, 0)
			local head = CENTER + Vector3.new(0, 15 - 4 * pull, 0)
			return CFrame.lookAt(eye, head), 76 - 8 * pull, 8, "strike"
		end,
		destroy = function()
			over = true
			leaveSpace()
			heal()
			if beam then
				beam.destroy()
				beam = nil
			end
			if shell then
				shell.model:Destroy()
			end
		end,
	}
	return orbit
end

-- Пока идёт залп с маяком, планета и обшивка станции стоят почти прозрачные во весь экран: чёткую
-- картинку Roblox грузит по нескольку секунд, а только того, что крупно в кадре. Зовётся каждый кадр.
local kept: { model: Model, orb: Skins.Prop?, sheets: Skins.Prop? }? = nil
function KrakenOrbit.keep(on: boolean)
	local old = kept
	if not on then
		if old then
			kept = nil
			old.model:Destroy()
		end
		return
	end
	local now = old
	if not now then
		local model = Ui.new("Model", { Name = "KrakenKeep" })
		local fresh = {
			model = model,
			orb = Skins.prop("planet", model, 7 / 40),
			sheets = Skins.prop("station_sheets", model),
		}
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Transparency, part.CastShadow = 0.98, false
			end
		end
		model.Parent = workspace
		kept, now = fresh, fresh
	end
	local view = workspace.CurrentCamera.CFrame
	if now and now.orb then
		now.orb.put(view * CFrame.new(0, 0, -2.3) * CFrame.Angles(math.pi / 2, 0, 0), 0.2)
	end
	if now and now.sheets then
		now.sheets.put(view * CFrame.new(0, 0, -1.1), 0.9)
	end
end

-- Склейки: в эти мгновения камера не едет, а сразу встаёт в новый кадр.
function KrakenOrbit.cuts(key: string): boolean
	return key == "bite" or key == "craft" or key == "front" or key == "strike"
end

-- Вспышка на склейке: только если с прошлой прошло достаточно.
function KrakenOrbit.flash(key: string)
	if key ~= "front" and key ~= "bite" and ScreenFx.spaced() then
		ScreenFx.flash(PALE, 0.4, 0.22)
	end
end

return KrakenOrbit
