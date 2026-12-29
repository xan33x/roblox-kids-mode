--!strict
-- Шоу из кубиков вокруг рыбы («живые кубики», решение владельца от 29.12.2026). Чем реже рыба, тем
-- больше шоу: у обычных пузырьки, у редких кольца воды, дальше молнии, монеты с лучами, радуга.
-- Кубики — обычные светящиеся детали, их двигает только этот клиент. Полное шоу идёт в кадре улова
-- и над головой игрока; в аквариуме остаются только частицы (client/FishFx).

local RunService = game:GetService("RunService")

local Ui = require(script.Parent.Ui)

local VoxFx = {}

local TAU = math.pi * 2

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Все меры — в долях длины рыбы, скорость — в оборотах в секунду.
-- ring — кольцо из кубиков; rays — лучи за спиной; bolts — молнии; helix — радужный след;
-- drift — кубики поднимаются со всех сторон; coins — монеты по кругу.
type Act = {
	kind: string,
	count: number,
	colors: { Color3 },
	radius: number?,
	height: number?, -- от середины рыбы
	speed: number?,
	tilt: number?,
	size: number?,
}
local WATER = { rgb(40, 140, 255), rgb(90, 216, 255), rgb(150, 236, 255) }
local BUBBLE = { rgb(130, 222, 255), rgb(70, 180, 255) }
local SAND = { rgb(255, 204, 104), rgb(232, 160, 70), rgb(255, 226, 150) }
local PINK = { rgb(255, 84, 180), rgb(255, 150, 214), rgb(70, 206, 255) }
local GOLD = { rgb(255, 184, 20), rgb(255, 220, 80), rgb(255, 126, 10) }
local VOLT = { rgb(40, 214, 255), rgb(255, 222, 40), rgb(200, 120, 255) }
local GHOST = { rgb(50, 240, 214), rgb(130, 250, 240), rgb(50, 160, 255) }
local INK = { rgb(150, 50, 255), rgb(70, 230, 255), rgb(255, 70, 200) }
local PARTY = {
	rgb(255, 90, 110),
	rgb(255, 210, 60),
	rgb(90, 236, 140),
	rgb(80, 170, 255),
	rgb(200, 110, 255),
}

local function drift(count: number, colors: { Color3 }): Act
	return { kind = "drift", count = count, colors = colors, size = 0.045, speed = 0.3 }
end

local SHOWS: { [string]: { Act } } = {
	sardine = { drift(10, BUBBLE) },
	anchovy = { drift(10, BUBBLE) },
	hermit_crab = { drift(10, SAND) },
	crab = {
		drift(14, SAND),
		{ kind = "ring", count = 16, colors = SAND, radius = 0.72, height = -0.3, speed = 0.12 },
	},
	flounder = {
		drift(14, SAND),
		{ kind = "ring", count = 16, colors = SAND, radius = 0.72, height = -0.12, speed = 0.14 },
	},
	sea_snail = {
		drift(14, PINK),
		{ kind = "ring", count = 16, colors = PINK, radius = 0.7, height = -0.25, speed = 0.1 },
	},
	pufferfish = {
		drift(12, BUBBLE),
		{ kind = "ring", count = 30, colors = GOLD, radius = 0.78, speed = 0.22, tilt = 0.35 },
	},
	octopus = {
		drift(12, BUBBLE),
		{ kind = "ring", count = 36, colors = WATER, radius = 0.8, height = -0.34, speed = 0.2 },
		{ kind = "ring", count = 18, colors = WATER, radius = 0.34, height = 0.52, speed = -0.35 },
	},
	stingray = {
		drift(10, BUBBLE),
		{ kind = "ring", count = 28, colors = WATER, radius = 0.74, speed = 0.24, tilt = 0.3 },
		{ kind = "ring", count = 28, colors = VOLT, radius = 0.88, speed = -0.2, tilt = -0.3 },
	},
	seahorse = {
		drift(14, PINK),
		{ kind = "helix", count = 60, colors = PARTY, radius = 0.42, height = 1.1, speed = 0.4 },
	},
	parrotfish = {
		drift(26, PARTY),
		{ kind = "ring", count = 34, colors = PARTY, radius = 0.78, speed = 0.3, tilt = 0.4 },
		{ kind = "ring", count = 34, colors = PARTY, radius = 0.78, speed = -0.3, tilt = -0.4 },
	},
	jellyfish = {
		drift(20, PINK),
		{ kind = "bolts", count = 5, colors = VOLT, radius = 0.95 },
		{ kind = "ring", count = 30, colors = INK, radius = 0.7, height = 0.3, speed = 0.3 },
	},
	golden_koi = {
		drift(22, GOLD),
		{ kind = "rays", count = 16, colors = GOLD, radius = 0.72, speed = 0.05 },
		{ kind = "coins", count = 12, colors = GOLD, radius = 0.85, speed = 0.12, size = 0.13 },
	},
	baby_shark = {
		drift(20, WATER),
		{ kind = "helix", count = 90, colors = PARTY, radius = 0.5, height = 0.95, speed = 0.5 },
		{ kind = "ring", count = 30, colors = WATER, radius = 0.82, height = -0.3, speed = 0.3 },
	},
	treasure_clam = {
		drift(24, GOLD),
		{ kind = "rays", count = 18, colors = PINK, radius = 0.74, speed = 0.06 },
		{ kind = "coins", count = 14, colors = GOLD, radius = 0.88, speed = 0.15, size = 0.13 },
	},
	ghost_shrimp = {
		drift(34, GHOST),
		{ kind = "rays", count = 20, colors = GHOST, radius = 0.72, speed = -0.05 },
		{ kind = "ring", count = 34, colors = GHOST, radius = 0.8, speed = 0.35, tilt = 0.55 },
		{ kind = "ring", count = 34, colors = GHOST, radius = 0.8, speed = -0.35, tilt = -0.55 },
	},
	dock_kraken = {
		drift(36, INK),
		{ kind = "rays", count = 20, colors = INK, radius = 0.74, speed = 0.05 },
		{ kind = "ring", count = 54, colors = INK, radius = 0.86, height = -0.38, speed = 0.3 },
		{ kind = "bolts", count = 7, colors = VOLT, radius = 1.05 },
	},
}

function VoxFx.has(id: string): boolean
	return SHOWS[id] ~= nil
end

-- Цвета кубиков рыбы — для частиц в аквариуме.
function VoxFx.colors(id: string): { Color3 }?
	local show = SHOWS[id]
	return if show then show[1].colors else nil
end

-- Места всех кубиков шоу за кадр: переносим их одним вызовом, это в разы дешевле.
local moved: { BasePart } = {}
local places: { CFrame } = {}
local function move(part: BasePart, at: CFrame)
	table.insert(moved, part)
	table.insert(places, at)
end

type Mover = (t: number, at: CFrame, long: number, face: CFrame) -> ()

local function cube(place: Instance, color: Color3, shape: string?): BasePart
	return Ui.new("Part", {
		Name = "Vox",
		Shape = if shape == "coin" then Enum.PartType.Cylinder else Enum.PartType.Block,
		Material = Enum.Material.Neon,
		Color = color,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = place,
	})
end

local function pick(rng: Random, colors: { Color3 }): Color3
	return colors[rng:NextInteger(1, #colors)]
end

local MAKERS: { [string]: (Instance, Act, Random) -> Mover } = {}

function MAKERS.drift(place: Instance, act: Act, rng: Random): Mover
	local bits = {}
	for i = 1, act.count do
		bits[i] = {
			part = cube(place, pick(rng, act.colors)),
			a = rng:NextNumber(0, TAU),
			r = rng:NextNumber(0.3, 0.85),
			phase = rng:NextNumber(),
			size = rng:NextNumber(0.6, 1.5),
			spin = rng:NextNumber(-3, 3),
		}
	end
	return function(t, at, long)
		for _, b in bits do
			local k = (b.phase + t * (act.speed or 0.3)) % 1
			local a = b.a + k * 0.8
			b.part.Size = Vector3.one
				* math.max(0.02, long * (act.size or 0.03) * b.size * math.sin(k * math.pi))
			move(
				b.part,
				CFrame.new(
					at.Position
						+ Vector3.new(math.cos(a) * b.r, (k - 0.5) * 1.2, math.sin(a) * b.r)
							* long
				) * CFrame.Angles(t * b.spin, t * b.spin * 0.7, 0)
			)
		end
	end
end

function MAKERS.ring(place: Instance, act: Act, rng: Random): Mover
	local bits = {}
	for i = 1, act.count do
		bits[i] = {
			part = cube(place, pick(rng, act.colors)),
			a = i / act.count * TAU + rng:NextNumber(-0.06, 0.06),
			off = rng:NextNumber(-0.03, 0.03),
			up = rng:NextNumber(-0.03, 0.03),
			size = rng:NextNumber(0.6, 1.5),
			beat = rng:NextNumber(0, TAU),
		}
	end
	local radius, tilt = act.radius or 0.8, act.tilt or 0
	local was = 0
	return function(t, at, long)
		for _, b in bits do
			local a = b.a + t * (act.speed or 0.2) * TAU
			local r = radius + b.off
			local x, z = math.cos(a) * r, math.sin(a) * r
			local y = (act.height or 0) + b.up + x * tilt + 0.02 * math.sin(t * 5 + b.beat)
			if long ~= was then
				b.part.Size = Vector3.one * long * 0.05 * b.size
			end
			move(
				b.part,
				CFrame.new(at.Position + Vector3.new(x, y, z) * long) * CFrame.Angles(0, -a, 0)
			)
		end
		was = long
	end
end

-- Лучи всегда лицом к камере и за рыбой.
function MAKERS.rays(place: Instance, act: Act, _: Random): Mover
	local bits = {}
	local each = 5
	for i = 1, act.count do
		local color = act.colors[(i - 1) % #act.colors + 1]
		for j = 1, each do
			table.insert(bits, {
				part = cube(place, color),
				a = i / act.count * TAU,
				j = j,
				beat = i * 1.7,
				long = if i % 2 == 0 then 1 else 0.72,
			})
		end
	end
	return function(t, at, long, face)
		for _, b in bits do
			local reach = (act.radius or 0.7)
				+ b.j * 0.085 * b.long * (1 + 0.12 * math.sin(t * 3 + b.beat))
			local a = b.a + t * (act.speed or 0.05) * TAU
			b.part.Size = Vector3.one * long * 0.08 * (1 - 0.14 * b.j)
			move(
				b.part,
				CFrame.new(at.Position)
					* face
					* CFrame.new(
						math.cos(a) * reach * long,
						math.sin(a) * reach * long,
						-0.55 * long
					)
					* CFrame.Angles(0, 0, a)
			)
		end
	end
end

function MAKERS.coins(place: Instance, act: Act, rng: Random): Mover
	local bits = {}
	for i = 1, act.count do
		local coin = cube(place, act.colors[1], "coin")
		coin.Material = Enum.Material.SmoothPlastic
		local core = cube(place, act.colors[2])
		core.Material = Enum.Material.SmoothPlastic
		bits[i] = {
			coin = coin,
			core = core,
			a = i / act.count * TAU,
			up = rng:NextNumber(-0.42, 0.42),
			spin = rng:NextNumber(2.2, 4),
			beat = rng:NextNumber(0, TAU),
		}
	end
	local size = act.size or 0.12
	return function(t, at, long)
		for _, b in bits do
			local a = b.a + t * (act.speed or 0.12) * TAU
			local r = act.radius or 0.85
			local cf = CFrame.new(
				at.Position
					+ Vector3.new(
							math.cos(a) * r,
							b.up + 0.05 * math.sin(t * 2 + b.beat),
							math.sin(a) * r
						)
						* long
			) * CFrame.Angles(0, t * b.spin + b.beat, 0)
			b.coin.Size = Vector3.new(size * 0.2, size, size) * long
			move(b.coin, cf)
			b.core.Size = Vector3.new(size * 0.26, size * 0.42, size * 0.42) * long
			move(b.core, cf)
		end
	end
end

-- Молния — ломаная из кубиков: пробегает от рыбы наружу и тает. Все молнии вместе начинаются не
-- чаще трёх раз в секунду и ни одна не вспыхивает сразу целиком: мигание чаще вредно для глаз.
function MAKERS.bolts(place: Instance, act: Act, rng: Random): Mover
	local LINKS, RUN = 14, 0.55
	local pace = math.min(1.6, 2.6 / act.count)
	local grain = 0.06
	local bolts = {}
	for i = 1, act.count do
		local links = {}
		for j = 1, LINKS do
			links[j] = cube(place, act.colors[(i - 1) % #act.colors + 1])
		end
		bolts[i] = { links = links, round = -1, path = {} :: { Vector3 }, shift = i / act.count }
	end
	return function(t, at, long)
		for _, b in bolts do
			local clock = t * pace + b.shift
			local round, k = math.floor(clock), clock % 1
			if round ~= b.round then
				b.round = round
				local way = rng:NextUnitVector()
				local p = way * 0.3
				for j = 1, LINKS do
					b.path[j] = Vector3.new(
						math.round(p.X / grain) * grain,
						math.round(p.Y / grain) * grain,
						math.round(p.Z / grain) * grain
					)
					p += way * ((act.radius or 1) - 0.3) / LINKS + rng:NextUnitVector() * 0.05
				end
			end
			for j, link in b.links do
				-- Кубик проявляется, когда до него добежала молния, и тает к концу.
				local come = (k - j / LINKS * RUN) / (1 - RUN)
				local shown = math.sin(math.clamp(come, 0, 1) * math.pi)
				link.Size = Vector3.one * math.max(0.02, long * grain * shown)
				move(link, CFrame.new(at.Position + b.path[j] * long))
			end
		end
	end
end

-- Радужная лента вьётся вокруг рыбы снизу вверх.
function MAKERS.helix(place: Instance, act: Act, _: Random): Mover
	local bits = {}
	for i = 1, act.count do
		bits[i] = { part = cube(place, act.colors[1]), k = i / act.count }
	end
	return function(t, at, long)
		for _, b in bits do
			local a = b.k * TAU * 2.2 - t * (act.speed or 0.4) * TAU
			local r = (act.radius or 0.5) * (0.8 + 0.35 * b.k)
			b.part.Color = Color3.fromHSV((b.k * 1.5 - t * 0.4) % 1, 0.75, 1)
			b.part.Size = Vector3.one * long * 0.068 * (0.35 + 0.65 * math.sin(b.k * math.pi))
			move(
				b.part,
				CFrame.new(
					at.Position
						+ Vector3.new(
								math.cos(a) * r,
								(b.k - 0.5) * (act.height or 1),
								math.sin(a) * r
							)
							* long
				) * CFrame.Angles(0, -a, 0)
			)
		end
	end
end

-- Чужих рыб с шоу одновременно не больше NEAR и только рядом: у причала бывает толпа, а каждый
-- кубик двигает этот телефон. Дальше остаются частицы.
local NEAR, SIGHT = 3, 45
local shows: { [Instance]: number } = {} -- папка шоу → расстояние до камеры

local function allowed(place: Instance, away: number, whole: boolean): boolean
	shows[place] = away
	if whole then
		return true
	end
	local closer = 0
	for other, distance in shows do
		if other ~= place and distance < away then
			closer += 1
		end
	end
	return away < SIGHT and closer < NEAR
end

export type Show = { destroy: () -> (), enable: (on: boolean) -> () }

-- power — сколько кубиков из полного набора показать: в кадре улова 1, над головой меньше.
function VoxFx.attach(model: Model, long: number, power: number): Show?
	local id = model:GetAttribute("FishId")
	local show = if typeof(id) == "string" then SHOWS[id] else nil
	if not show then
		return nil
	end
	local rng = Random.new()
	local place = Instance.new("Folder")
	place.Name = "VoxShow"
	local movers: { Mover } = {}
	for _, act in show do
		local less = table.clone(act)
		less.count = math.max(3, math.floor(act.count * power + 0.5))
		table.insert(movers, MAKERS[act.kind](place, less, rng))
	end
	place.Parent = workspace
	local scale = model:GetScale()
	local on = true
	local link: RBXScriptConnection
	local function destroy()
		link:Disconnect()
		shows[place] = nil
		place:Destroy()
	end
	link = RunService.RenderStepped:Connect(function()
		if not model:IsDescendantOf(workspace) then
			destroy()
			return
		end
		local eye = workspace.CurrentCamera.CFrame
		local at = model:GetPivot()
		local visible = on and allowed(place, (at.Position - eye.Position).Magnitude, power >= 1)
		local parent = if visible then workspace else nil
		if place.Parent ~= parent then
			place.Parent = parent
		end
		if not visible then
			if not on then
				shows[place] = nil
			end
			return
		end
		local size = long * model:GetScale() / scale
		-- Плоскость лучей: ось −Z смотрит от камеры, поэтому они встают за рыбой.
		local face = CFrame.lookAt(Vector3.zero, at.Position - eye.Position)
		local t = os.clock()
		for _, act in movers do
			act(t, at, size, face)
		end
		workspace:BulkMoveTo(moved, places, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(moved)
		table.clear(places)
	end)
	return {
		destroy = destroy,
		enable = function(want: boolean)
			on = want
		end,
	}
end

return VoxFx
