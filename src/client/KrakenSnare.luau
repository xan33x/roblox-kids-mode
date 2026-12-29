--!strict
-- Атака «snare» (client/KrakenActs): щупальца уходят в люк, ползут под землёй к бойцу змейкой —
-- выныривают и снова зарываются, — обхватывают его и поднимают. Здесь их путь и следы на нём: сами
-- щупальца ведёт Controllers/Kraken, приподнятую землю со щелями ставит client/Rubble.
-- Только вид и только у клиента.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local KrakenFx = require(script.Parent.KrakenFx)
local KrakenStrike = require(script.Parent.KrakenStrike)
local Rubble = require(script.Parent.Rubble)

local KrakenSnare = {}

local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight + 0.35, K.Z)
local UP = Vector3.yAxis
local WAVE = 7 -- студов от одного горба до другого
local HIGH, DEEP = 2.3, 2 -- горб над землёй и нырок под неё
local STEP = 0.4 -- точек пути хватает на такой шаг

export type Trail = {
	points: { Vector3 }, -- через равные STEP вдоль пути, вместе с горбами
	long: number,
	hole: Vector3, -- откуда вырвется рядом с бойцом
	-- Где щупальце протыкает землю: далеко ли от начала, куда ползёт, наружу ли.
	cuts: { { far: number, at: Vector3, way: Vector3, out: boolean } },
}

-- Место на пути в far студах от начала; до начала щупальце тянется из глубины.
function KrakenSnare.at(trail: Trail, far: number): Vector3
	local points = trail.points
	if far <= 0 then
		return points[1] + Vector3.new(0, far * 0.8, 0)
	end
	local place = far / STEP + 1
	local i = math.min(math.floor(place), #points - 1)
	return points[i]:Lerp(points[i + 1], math.min(place - i, 1))
end

-- from — у обода люка, to — где вырвется; swing — в какую сторону огибает бойца.
local function trail(from: Vector3, to: Vector3, foe: Vector3, bulge: number, sway: number): Trail
	local out = ((from - CENTER) * Vector3.new(1, 0, 1)).Unit
	local away = ((to - foe) * Vector3.new(1, 0, 1)).Unit
	local a, b = from + out * bulge, to + away * bulge
	local function flat(u: number): Vector3
		local v = 1 - u
		return from * v ^ 3 + a * (3 * v * v * u) + b * (3 * v * u * u) + to * u ^ 3
	end
	local count = 90
	local long = 0
	for i = 1, count do
		long += ((flat(i / count) - flat((i - 1) / count)) * Vector3.new(1, 0, 1)).Magnitude
	end
	local humps = math.max(2, math.round(long / WAVE))
	local raw: { Vector3 }, high: { number } = {}, {}
	for i = 0, count do
		local u = i / count
		local way = (flat(math.min(1, u + 0.01)) - flat(math.max(0, u - 0.01)))
			* Vector3.new(1, 0, 1)
		local side = way.Unit:Cross(UP)
		-- Вбок качается вдвое реже, чем вверх-вниз: так ползёт змея.
		local at = flat(u) + side * sway * math.sin(u * humps * math.pi) * math.sin(u * math.pi)
		local soil = Rubble.ground(at)
		local floor = if soil then soil.at.Y else to.Y
		local wave = -math.cos(u * humps * math.pi * 2)
		high[i + 1] = if wave > 0 then wave * HIGH else wave * DEEP
		raw[i + 1] = Vector3.new(at.X, floor + high[i + 1], at.Z)
	end

	-- Раскладываем точки через равные отрезки: щупальце не растягивается на склонах горбов.
	local points, cuts = { raw[1] }, {}
	local far, last = 0, raw[1]
	for i = 2, #raw do
		local goal = raw[i]
		local before = (raw[i] - raw[i - 1]) * Vector3.new(1, 0, 1)
		if high[i] * high[i - 1] < 0 and before.Magnitude > 0.01 then
			local t = high[i - 1] / (high[i - 1] - high[i])
			table.insert(cuts, {
				far = far + (raw[i - 1]:Lerp(goal, t) - last).Magnitude,
				at = raw[i - 1]:Lerp(goal, t),
				way = before.Unit,
				out = high[i] > 0,
			})
		end
		while (goal - last).Magnitude >= STEP do
			last += (goal - last).Unit * STEP
			far += STEP
			table.insert(points, last)
		end
	end
	return { points = points, long = far, hole = to, cuts = cuts }
end

-- Три пути к бойцу: слева, справа и в обход за спину. at — место под ногами.
function KrakenSnare.trails(at: Vector3, round: number): { Trail }
	local rng = Random.new(round * 53 + 5)
	local out = ((at - CENTER) * Vector3.new(1, 0, 1)).Unit
	local side = out:Cross(UP)
	local first = math.atan2(out.Z, out.X)
	local turn = if round % 2 == 0 then 1 else -1
	local list = {}
	for i, one in
		{
			{ start = 1.05, ends = 0.5, bulge = 5, sway = 1.3 },
			{ start = -1.05, ends = -0.5, bulge = 5, sway = 1.3 },
			{ start = 0.5 * turn, ends = 2.6 * turn, bulge = 9, sway = 0.8 },
		}
	do
		-- Угол от направления на люк: щупальца расходятся веером и сходятся вокруг бойца.
		local a = first + one.start + rng:NextNumber(-0.12, 0.12)
		local from = CENTER + Vector3.new(math.cos(a), 0, math.sin(a)) * (K.Radius + 2.6)
		-- side повёрнут в ту же сторону, куда растёт угол.
		local to = at + (side * math.sin(one.ends) - out * math.cos(one.ends) * 0.9) * 3.1
		local soil = Rubble.ground(to)
		to = Vector3.new(to.X, if soil then soil.at.Y else at.Y, to.Z)
		list[i] = trail(from, to, at, one.bulge, one.sway)
	end
	return list
end

-- Щупальце дошло до места, где протыкает землю: дыра, вал до следующей, комья и пыль.
function KrakenSnare.cut(one: Trail, index: number, color: Color3)
	local cut = one.cuts[index]
	local size = 0.78 + 0.1 * math.random()
	Rubble.raise("burrow_hole", cut.at, cut.way, size)
	local before = one.cuts[index - 1]
	if cut.out and before then
		-- Между двумя дырами оно шло под самой землёй и вспучило её.
		local gap = cut.at - before.at
		Rubble.raise(
			"burrow_ridge",
			before.at + gap / 2,
			gap,
			math.clamp(gap.Magnitude / 4.6, 0.6, 1)
		)
	elseif not cut.out and before then
		-- Под аркой земля треснула, но почти не поднялась.
		local gap = cut.at - before.at
		Rubble.raise("burrow_ridge", before.at + gap / 2 - UP * 0.22, gap, 0.62)
	end
	if cut.out then
		KrakenStrike.chunks(cut.at + UP * 0.4, (cut.way + UP) * 0.7, 5, color, true)
	end
	KrakenFx.puff(cut.at + UP * 0.5, 4, Color3.fromRGB(206, 186, 150), 2.2, 12)
end

-- Вырвались вокруг бойца.
function KrakenSnare.burst(one: Trail, color: Color3)
	local way = (one.hole - CENTER) * Vector3.new(1, 0, 1)
	Rubble.raise("burrow_hole", one.hole, way, 1)
	KrakenStrike.chunks(one.hole + UP * 0.6, UP * 1.2, 9, color, true)
	KrakenFx.puff(one.hole + UP, 9, Color3.fromRGB(206, 186, 150), 3.2, 24)
end

return KrakenSnare
