--!strict
-- Вертолёт спасательной станции (server/Game/HeliStation), только вид и только у клиента.
--
-- Живёт по кругу: стоит на площадке с опущенными лопастями → раскручивает винт → зависает над
-- плитой → летит в залив или вдоль русла за скалы → возвращается, садится → винт замирает. Круг
-- считается от общих часов, поэтому у всех игроков вертолёт в одном месте.
-- Путь — точки со временем, между ними гладкая кривая; наклон корпуса выводится из ускорения:
-- винт тянет туда, куда летит машина, как у настоящей.
-- Лопасти: на стоянке провисают, под нагрузкой выгибаются конусом вверх. На оборотах кадры за ними
-- не успевают, поэтому они тают, а вместо них виден размытый диск.
-- Красные огни (тег HeliLight и хвост) мигают только в темноте.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Parent.Ui)

local Helicopter = {}

local WHEELS = 3.7 -- от нулевой точки модели до земли
local HUB = Vector3.new(0, 4.75, -0.3) -- втулка несущего винта
local TAIL = CFrame.new(0.62, 6.05, 16.35) -- ось рулевого
local ROTOR, TAIL_ROTOR = 13.9, 2.3 -- радиусы
local BLADES, HINGE = 5, 1.18
local PARKED = 35 -- носом к заливу, градусов
local REST = 42 -- секунд на площадке между полётами вместе с остановкой и разгоном винта
local SPIN_UP, SPIN_DOWN = 9, 13
local TURN, TAIL_TURN = 17, 31 -- рад/с на полных оборотах: быстрее на экране рябит
local GRAVITY = 34
local BLINK, LIT = 1.5, 0.45 -- период мигания и сколько горит
local RED = Color3.fromRGB(255, 44, 30)

-- { секунда, x, y, z, курс в градусах }. Без курса — носом по пути. Скалы по бокам залива до 100
-- студов, игла до 56, самолёт и дирижабль над лагуной выше 125: проходим под ними.
type Stop = { number }
local PAD_X, PAD_Y, PAD_Z = 128, 90 + WHEELS, 484
local function lift(at: number): { Stop }
	return {
		{ at, PAD_X, PAD_Y, PAD_Z, PARKED },
		{ at + 3.5, PAD_X, PAD_Y + 7, PAD_Z, PARKED },
		{ at + 6, PAD_X, PAD_Y + 8, PAD_Z - 1, PARKED - 4 },
	}
end
local function land(at: number): { Stop }
	return {
		{ at, PAD_X, PAD_Y + 11, PAD_Z - 2, PARKED + 5 },
		{ at + 3, PAD_X, PAD_Y + 8, PAD_Z, PARKED },
		{ at + 8, PAD_X, PAD_Y + 0.5, PAD_Z, PARKED },
		{ at + 9, PAD_X, PAD_Y, PAD_Z, PARKED },
	}
end
local ROUTES: { { going: { Stop }, home: number } } = {
	-- В лагуну: висит низко над водой, осматривается и уходит.
	{
		going = {
			{ 10.5, 108, 100, 440 },
			{ 14, 74, 86, 366 },
			{ 17.5, 40, 60, 296 },
			{ 21, 6, 38, 238 },
			{ 24.5, -12, 29, 200, 10 },
			{ 30, -14, 27, 192, -30 },
			{ 36, -4, 26, 186, -75 },
			{ 41, 2, 29, 194, -130 },
			{ 45, 6, 38, 216, -165 },
			{ 49, 22, 58, 268 },
			{ 53, 48, 82, 336 },
			{ 57.5, 84, 100, 410 },
			{ 62, 116, 105, 462 },
		},
		home = 66,
	},
	-- За скалы, вдоль русла: пропадает из виду и возвращается с другой стороны.
	{
		going = {
			{ 11, 146, 102, 436 },
			{ 16, 214, 92, 372 },
			{ 21, 330, 80, 358 },
			{ 26, 430, 78, 372 },
			{ 30, 436, 84, 350 },
			{ 35, 330, 92, 346 },
			{ 40, 214, 98, 352 },
			{ 45, 140, 102, 390 },
			{ 50, 122, 105, 454 },
		},
		home = 54,
	},
	-- Большой облёт: через лагуну к пляжу и назад над водой.
	{
		going = {
			{ 10.5, 104, 100, 436 },
			{ 14.5, 62, 86, 350 },
			{ 19, 24, 66, 256 },
			{ 23.5, -26, 56, 168 },
			{ 27.5, -44, 56, 98 },
			{ 31.5, -8, 58, 62 },
			{ 35.5, 38, 67, 98 },
			{ 40, 60, 78, 184 },
			{ 44.5, 46, 85, 274 },
			{ 49, 60, 96, 360 },
			{ 53.5, 100, 105, 436 },
		},
		home = 58.5,
	},
}

type Knot = { t: number, at: Vector3, yaw: number, speed: Vector3, turn: number }
type Flight = { knots: { Knot }, long: number }

local function near(yaw: number, to: number): number
	return to + (yaw - to + math.pi) % (2 * math.pi) - math.pi
end

-- Скорость в точке — по соседям; у стоянки и посадки ноль.
local function chart(route: { going: { Stop }, home: number }): Flight
	local stops = lift(0)
	table.move(route.going, 1, #route.going, #stops + 1, stops)
	local home = land(route.home)
	table.move(home, 1, #home, #stops + 1, stops)
	local knots: { Knot } = {}
	local yaw = math.rad(PARKED)
	for i, s in stops do
		local at = Vector3.new(s[2], s[3], s[4])
		local a, b = stops[math.max(1, i - 1)], stops[math.min(#stops, i + 1)]
		local speed = (Vector3.new(b[2], b[3], b[4]) - Vector3.new(a[2], a[3], a[4]))
			/ (b[1] - a[1])
		if i == 1 or i == #stops then
			speed = Vector3.zero
		end
		local want = if s[5] then math.rad(s[5]) else math.atan2(-speed.X, -speed.Z)
		yaw = near(want, yaw)
		table.insert(knots, { t = s[1], at = at, yaw = yaw, speed = speed, turn = 0 })
	end
	for i = 2, #knots - 1 do
		local a, b = knots[i - 1], knots[i + 1]
		knots[i].turn = (b.yaw - a.yaw) / (b.t - a.t)
	end
	return { knots = knots, long = knots[#knots].t }
end

local function spot(flight: Flight, t: number): (Vector3, number)
	local knots = flight.knots
	local now = math.clamp(t, 0, flight.long)
	local i = 1
	while i < #knots - 1 and knots[i + 1].t <= now do
		i += 1
	end
	local a, b = knots[i], knots[i + 1]
	local span = b.t - a.t
	local u = math.clamp((now - a.t) / span, 0, 1)
	local u2, u3 = u * u, u * u * u
	local h1, h2, h3, h4 = 2 * u3 - 3 * u2 + 1, u3 - 2 * u2 + u, -2 * u3 + 3 * u2, u3 - u2
	return a.at * h1 + a.speed * (span * h2) + b.at * h3 + b.speed * (span * h4),
		a.yaw * h1 + a.turn * span * h2 + b.yaw * h3 + b.turn * span * h4
end

local flights: { Flight } = {}
local circle = 0
for i, route in ROUTES do
	flights[i] = chart(route)
	circle += REST + flights[i].long
end

local function smooth(x: number): number
	local u = math.clamp(x, 0, 1)
	return u * u * (3 - 2 * u)
end

-- Что делает вертолёт в миг clock: место, обороты винта 0…1, нагрузка на лопасти 0…1.
local function state(clock: number): (CFrame, number, number)
	local t = clock % circle
	local flight = flights[1]
	for _, one in flights do
		flight = one
		if t < REST + one.long then
			break
		end
		t -= REST + one.long
	end
	-- Сначала стоянка: винт после прошлой посадки останавливается, под конец снова раскручивается.
	local fly = t - REST
	local power = if t < SPIN_DOWN
		then (1 - t / SPIN_DOWN) ^ 1.6
		else smooth((t - (REST - SPIN_UP)) / (SPIN_UP - 1))
	if fly <= 0 then
		return CFrame.new(PAD_X, PAD_Y, PAD_Z) * CFrame.Angles(0, math.rad(PARKED), 0), power, 0
	end
	local H = 0.45
	local at, yaw = spot(flight, fly)
	local before, after = spot(flight, fly - H), spot(flight, fly + H)
	local push = (after - 2 * at + before) / (H * H)
	local speed = (after - before) / (2 * H)
	-- Корпус висит под винтом: наклон равен тяге. Встречный ветер добавляет наклон на скорости.
	local up = Vector3.new(push.X + speed.X * 0.24, GRAVITY, push.Z + speed.Z * 0.24)
	local air =
		smooth((at.Y - PAD_Y) / 3 + (Vector3.new(at.X - PAD_X, 0, at.Z - PAD_Z)).Magnitude / 6)
	up = Vector3.new(0, 1, 0):Lerp(up.Unit, air).Unit
	-- Воздух не стоит: машина чуть дышит.
	local sway = Vector3.new(
		math.noise(clock * 0.31, 1.7) * 0.9,
		math.noise(clock * 0.4, 5.1) * 0.8,
		math.noise(clock * 0.27, 9.3) * 0.9
	) * air
	local nose = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local side = nose:Cross(up).Unit
	local frame = CFrame.fromMatrix(at + sway, side, up, side:Cross(up))
	return frame, 1, 0.25 + 0.75 * smooth((fly + 0.6) / 2.4) * smooth((flight.long - fly + 0.4) / 2)
end

type Piece = { parts: { BasePart }, offsets: { CFrame } }

function Helicopter.start()
	local names = { "heli_body", "heli_hub", "heli_blade", "heli_tail", "heli_disc" }
	for _, name in names do
		if not Skins.has(name) then
			return
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = "Helicopter"

	local moved: { BasePart } = {}
	local frames: { CFrame } = {}
	local function piece(name: string, scale: number?): Piece
		local model = Skins.place(name, CFrame.identity, folder, scale)
		local one: Piece = { parts = {}, offsets = {} }
		if model then
			for _, inst in model:GetDescendants() do
				if inst:IsA("BasePart") then
					table.insert(one.parts, inst)
					table.insert(one.offsets, inst.CFrame)
				end
			end
		end
		return one
	end
	local function put(one: Piece, at: CFrame)
		for i, part in one.parts do
			table.insert(moved, part)
			table.insert(frames, at * one.offsets[i])
		end
	end
	local function clear(one: Piece, k: number)
		for _, part in one.parts do
			part.Transparency = k
		end
	end

	local body, hub, tail = piece("heli_body"), piece("heli_hub"), piece("heli_tail")
	local blades: { Piece } = {}
	for i = 1, BLADES do
		blades[i] = piece("heli_blade")
	end
	local disc, tailDisc = piece("heli_disc", ROTOR), piece("heli_disc", TAIL_ROTOR)
	for _, one in { disc, tailDisc } do
		for _, part in one.parts do
			part.CastShadow = false
		end
	end

	-- Красный огонь: шарик и ореол вокруг него, чтобы с пляжа было видно.
	type Lamp = { part: BasePart, halo: ImageLabel, phase: number, lit: number }
	local lamps: { [Instance]: Lamp } = {}
	local function addLamp(inst: Instance)
		if not inst:IsA("BasePart") then
			return
		end
		local phase = inst:GetAttribute("Phase")
		local gui = Ui.new("BillboardGui", {
			Name = "Halo",
			Adornee = inst,
			Size = UDim2.fromScale(inst.Size.X * 7, inst.Size.X * 7),
			LightInfluence = 0,
			Brightness = 1.6,
			Parent = inst,
		})
		lamps[inst] = {
			part = inst,
			halo = Ui.new("ImageLabel", {
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				Image = "rbxasset://textures/particles/sparkles_main.dds",
				ImageColor3 = RED,
				ImageTransparency = 1,
				Parent = gui,
			}),
			phase = if typeof(phase) == "number" then phase else 0,
			lit = 0,
		}
	end
	local function bulb(size: number, phase: number): BasePart
		local part = Ui.new("Part", {
			Name = "Lamp",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * size,
			Color = Color3.fromRGB(96, 26, 24),
			Material = Enum.Material.SmoothPlastic,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = folder,
		})
		part:SetAttribute("Phase", phase)
		addLamp(part)
		return part
	end
	local tailLamp, bellyLamp = bulb(0.7, 0), bulb(0.6, 0.5)
	for _, inst in CollectionService:GetTagged("HeliLight") do
		addLamp(inst)
	end
	CollectionService:GetInstanceAddedSignal("HeliLight"):Connect(addLamp)
	CollectionService:GetInstanceRemovedSignal("HeliLight"):Connect(function(inst)
		lamps[inst] = nil
	end)

	-- Ветер от винта: пыль на площадке и брызги на воде.
	local wash = Ui.new("Part", {
		Name = "Wash",
		Size = Vector3.new(16, 0.2, 16),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = folder,
	})
	local dust = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		LightInfluence = 1,
		Shape = Enum.ParticleEmitterShape.Cylinder,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
		ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward,
		Speed = NumberRange.new(9, 17),
		Drag = 1.4,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-30, 30),
		Lifetime = NumberRange.new(0.9, 1.6),
		Size = NumberSequence.new(3, 9),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.62),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Rate = 0,
		Parent = wash,
	})
	folder.Parent = workspace

	local angle, tailAngle, seen = 0, 0, -1
	RunService.RenderStepped:Connect(function(step)
		local clock = workspace:GetServerTimeNow()
		local at, power, load = state(clock)
		local dt = math.min(step, 0.1)
		angle = (angle + TURN * power * dt) % (2 * math.pi)
		tailAngle = (tailAngle + TAIL_TURN * power * dt) % (2 * math.pi)

		table.clear(moved)
		table.clear(frames)
		put(body, at)
		local top = at * CFrame.new(HUB)
		put(hub, top * CFrame.Angles(0, angle, 0))
		-- Провисание на стоянке пропадает с оборотами, под нагрузкой концы идут вверх.
		local cone = -0.075 * (1 - power) ^ 2 + 0.02 * power + 0.06 * load
		for i, blade in blades do
			local turn = angle + (i - 1) / BLADES * 2 * math.pi
			-- Пока винт медленный, лопасти покачиваются каждая по-своему и отстают на разгоне.
			local slow = power * (1 - power) * 4
			local flap = cone + 0.02 * slow * math.sin(clock * 5 + i * 2.1)
			put(
				blade,
				top
					* CFrame.Angles(0, turn - 0.05 * slow, 0)
					* CFrame.new(HINGE, 0, 0)
					* CFrame.Angles(0, 0, flap)
			)
		end
		put(tail, at * TAIL * CFrame.Angles(tailAngle, 0, 0))
		put(disc, top * CFrame.new(0, 0.3 + 0.5 * load, 0) * CFrame.Angles(0, angle, 0))
		put(tailDisc, at * TAIL * CFrame.new(0.12, 0, 0) * CFrame.Angles(0, 0, math.pi / 2))
		table.insert(moved, tailLamp)
		table.insert(frames, at * CFrame.new(0, 7.22, 16.5))
		table.insert(moved, bellyLamp)
		table.insert(frames, at * CFrame.new(0, -2.36, 0.6))
		workspace:BulkMoveTo(moved, frames, Enum.BulkMoveMode.FireCFrameChanged)

		-- Лопасти тают в размытый диск.
		local blur = math.floor(smooth((power - 0.5) / 0.45) * 20 + 0.5) / 20
		if blur ~= seen then
			seen = blur
			for _, blade in blades do
				clear(blade, 0.68 * blur)
			end
			clear(tail, 0.6 * blur)
			clear(disc, 1 - 0.3 * blur)
			clear(tailDisc, 1 - 0.34 * blur)
		end

		-- Под винтом: бетон площадки или вода.
		local over = Vector3.new(at.X - PAD_X, 0, at.Z - PAD_Z).Magnitude < 22
		local floor = if over then PAD_Y - WHEELS else 0
		local gap = at.Y - WHEELS - floor
		local blow = power * math.clamp(1 - gap / (if over then 16 else 40), 0, 1)
		dust.Rate = if blow > 0.02 then 50 * blow else 0
		if blow > 0.02 then
			wash.CFrame = CFrame.new(at.X, floor + 0.5, at.Z)
			dust.Color = ColorSequence.new(
				if over then Color3.fromRGB(186, 178, 164) else Color3.fromRGB(236, 248, 255)
			)
		end

		local night = workspace:GetAttribute("NightLevel")
		local dark = if typeof(night) == "number" then math.clamp((night - 0.25) / 0.2, 0, 1) else 0
		for _, lamp in lamps do
			local u = (clock / BLINK + lamp.phase) % 1
			-- Загорается быстро, гаснет плавно, как настоящий маяк.
			local lit = dark * smooth(u / 0.08) * (1 - smooth((u - LIT) / 0.2))
			lit = math.floor(lit * 12 + 0.5) / 12
			if lit ~= lamp.lit then
				lamp.lit = lit
				lamp.part.Material = if lit > 0.2
					then Enum.Material.Neon
					else Enum.Material.SmoothPlastic
				lamp.part.Color = Color3.fromRGB(96, 26, 24):Lerp(RED, lit)
				lamp.halo.ImageTransparency = 1 - 0.85 * lit
			end
		end
	end)
end

return Helicopter
