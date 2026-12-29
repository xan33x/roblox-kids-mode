--!strict
-- Что происходит между кругами и выстрелом (Controllers/KrakenFight): Кракен атакует, боец уходит.
-- Атак восемь (Config.Kraken.Attacks, порядок — shared/KrakenFight), и у каждой своё всё: чем бьёт
-- Кракен, как уворачивается боец, что летит и откуда смотрит камера. Девятая — smack: все круги мимо,
-- и бойца сбивает с ног. Только вид: на сервере боец стоит на месте.
--
-- Атака — таблица: события по времени, pose(k) — где боец, shot(k) — откуда камера; k — секунды от
-- начала. Новую добавляем сюда же и в Config.Kraken.Attacks.

local Players = game:GetService("Players")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Kraken = require(script.Parent.Controllers.Kraken)
local KrakenFx = require(script.Parent.KrakenFx)
local KrakenHead = require(script.Parent.KrakenHead)
local KrakenSnare = require(script.Parent.KrakenSnare)
local KrakenStrike = require(script.Parent.KrakenStrike)
local Rubble = require(script.Parent.Rubble)

local KrakenActs = {}

local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight + 0.35, K.Z)
local GAP = 0.5 -- пауза от последнего круга до начала атаки
local LEAP = 0.36 -- за столько до выстрела боец свободен: пора прыгать
local FEET = Vector3.new(0, 2.75, 0)
local UP = Vector3.yAxis
KrakenActs.Leap = LEAP

local TIMES: { [string]: number } = { smack = 2 }
for _, attack in Config.Kraken.Attacks do
	TIMES[attack.id] = attack.time - GAP
end

-- Стойка бойца: где он, сжат ли в комок, насколько присел, упёрся ли кулаком в землю.
export type Pose = { at: CFrame, tuck: number, crouch: number, fist: number? }
type Event = { time: number, run: () -> () }
-- Что слышно и как трясёт: делает Controllers/KrakenFight, и только своему бойцу.
export type Feel = (kind: string, power: number) -> ()
export type Act = {
	id: string,
	home: CFrame,
	begins: number,
	long: number, -- к этому времени боец свободен
	events: { Event },
	next: number,
	pose: (k: number) -> Pose,
	shot: (k: number) -> (CFrame, number, number), -- кадр, угол обзора, как быстро к нему идти
}

local function sat(x: number): number
	return math.clamp(x, 0, 1)
end
local function smooth(t: number): number
	t = sat(t)
	return t * t * (3 - 2 * t)
end
local function part(k: number, from: number, to: number): number
	return sat((k - from) / (to - from))
end
local function ease(k: number, from: number, to: number): number
	return smooth(part(k, from, to))
end
-- Горб: 0 → 1 → 0.
local function hump(u: number): number
	return 4 * u * (1 - u)
end
local function mix(a: number, b: number, k: number): number
	return a + (b - a) * k
end

local function sight(): RaycastParams
	local params = RaycastParams.new()
	local skipped: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skipped, player.Character)
		end
	end
	params.FilterDescendantsInstances = skipped
	params.RespectCanCollide = true
	return params
end

-- Насколько раньше начинается атака, чем выстрел.
function KrakenActs.before(id: string): number
	return TIMES[id] or TIMES.slam
end

type Move = {
	from: number,
	to: number,
	at: Vector3, -- куда придёт
	kind: string, -- roll, side, flip, back, slide, run, dive, still
	high: number?,
}

-- Боец движется отрезками: между ними стоит и пружинит на согнутых ногах.
local function track(home: CFrame, moves: { Move }): (k: number) -> Pose
	local turn = home.Rotation
	local right = home.RightVector
	return function(k: number): Pose
		local last = home.Position
		for _, move in moves do
			if k < move.from then
				-- Приземлился: просел и выпрямился.
				return { at = CFrame.new(last) * turn, tuck = 0, crouch = 0.75 }
			end
			if k >= move.to then
				last = move.at
				continue
			end
			local u = part(k, move.from, move.to)
			local high = move.high or 0
			local way = move.at - last
			local hand = if way:Dot(right) >= 0 then 1 else -1
			local ball = math.min(1, 5 * u, 5 * (1 - u))
			if move.kind == "roll" then
				local face = math.min(1, u * 5) * (1 - smooth((u - 0.8) / 0.2))
				local at = last:Lerp(move.at, 1 - (1 - u) ^ 1.6) - UP * 1.25 * math.sin(u * math.pi)
				return {
					at = CFrame.new(at)
						* turn
						* CFrame.Angles(0, -hand * 1.4 * face, 0)
						* CFrame.Angles(-math.pi * 2 * smooth(u), 0, 0),
					tuck = ball,
					crouch = 0.8,
				}
			elseif move.kind == "slide" then
				-- На коленях, откинувшись назад.
				local lean = math.min(1, 6 * u, 5 * (1 - u))
				return {
					at = CFrame.new(last:Lerp(move.at, 1 - (1 - u) ^ 1.8) - UP * 0.55 * lean)
						* turn
						* CFrame.Angles(0.62 * lean, 0, 0),
					tuck = 0,
					crouch = 1,
				}
			elseif move.kind == "run" then
				local at = last:Lerp(move.at, u * u * (2 - u))
				return {
					at = CFrame.new(at + UP * 0.35 * math.abs(math.sin(u * math.pi * 3)))
						* turn
						* CFrame.Angles(-0.28 * hump(u), 0, 0),
					tuck = 0,
					crouch = 0.3,
				}
			end
			local at = last:Lerp(move.at, u) + UP * high * hump(u)
			local spin = CFrame.identity
			if move.kind == "side" then
				spin = CFrame.Angles(0, 0, -hand * math.pi * 2 * smooth(u))
			elseif move.kind == "flip" then
				spin = CFrame.Angles(-math.pi * 2 * smooth(u), 0, 0)
			elseif move.kind == "back" then
				spin = CFrame.Angles(math.pi * 2 * smooth(u), 0, 0)
			elseif move.kind == "dive" then
				-- Рыбкой с винтом.
				spin = CFrame.Angles(-1.1 * math.sin(u * math.pi), 0, 0)
					* CFrame.Angles(0, 0, hand * math.pi * 2 * smooth(u))
				ball *= 0.35
			end
			return { at = CFrame.new(at) * turn * spin, tuck = ball, crouch = 0.4 }
		end
		return { at = CFrame.new(last) * turn, tuck = 0, crouch = 0.55 }
	end
end

-- id — чем бьёт; lead — это мой бой: голова Кракена делает атаку сама. Чужому бойцу хватает рук.
function KrakenActs.start(
	id: string,
	home: CFrame,
	throwsAt: number,
	round: number,
	lead: boolean,
	feel: Feel
): Act
	local before = KrakenActs.before(id)
	local begins, long = throwsAt - before, before - LEAP
	local H = home.Position
	local fwd = (home.LookVector * Vector3.new(1, 0, 1)).Unit
	local right = fwd:Cross(UP)
	local params = sight()
	local under = Rubble.ground(H)
	local floor = if under then under.at.Y else H.Y - FEET.Y
	local soil = if under then under.color else Color3.fromRGB(190, 170, 130)

	-- Сколько места в эту сторону: стена, обрыв или вода останавливают раньше.
	local function room(way: Vector3, want: number): number
		local hit = workspace:Raycast(H, way * (want + 1.5), params)
		local far = if hit then math.max(0.5, hit.Distance - 1.5) else want
		local ground = Rubble.ground(H + way * far)
		if not ground or math.abs(ground.at.Y - floor) > 2.2 then
			far = math.min(far, want * 0.35)
		end
		return far
	end
	-- Точка рядом с домом: x — вправо, z — вперёд, к Кракену. Высота — по земле.
	local function place(x: number, z: number): Vector3
		local at = H + right * x + fwd * z
		local ground = Rubble.ground(at)
		return at + UP * (if ground then math.clamp(ground.at.Y - floor, -2, 2) else 0)
	end
	-- Свободная сторона; если обе — стороны чередуются.
	local side, wide = 1, 0
	for _, try in if round % 2 == 0 then { 1, -1 } else { -1, 1 } do
		local far = room(right * try, 7)
		if far > wide + 0.1 then
			side, wide = try, far
		end
	end
	local other = room(right * -side, 6)
	local rear = room(-fwd, 6)

	local events: { Event } = {}
	local function on(time: number, run: () -> ())
		table.insert(events, { time = time, run = run })
	end
	local function ground(at: Vector3): Vector3
		return at - FEET
	end
	-- Искры из-под колен и подошв, пока скользит.
	local pose: (k: number) -> Pose
	local function grind(from: number, to: number, out: Vector3)
		for time = from, to, 0.07 do
			on(time, function()
				KrakenFx.sparks(ground(pose(time).at.Position), out + UP * 0.5, 7, KrakenFx.Hot, 26)
			end)
		end
	end
	local function crush(time: number, at: Vector3)
		on(time, function()
			Rubble.slam(at, CENTER)
			KrakenFx.blast(ground(at), 0.9, KrakenFx.Hot)
			feel("crush", 1)
		end)
	end
	-- Голова: только в своём бою, иначе смотрит не туда.
	local function act(
		from: number,
		to: number,
		frame: (k: number, face: KrakenHead.Face, move: Kraken.Move) -> ()
	)
		if lead then
			Kraken.act(begins + from, begins + to, function(k, face, move)
				frame(k + from, face, move)
			end)
		end
	end

	-- Камера: x, y, z — откуда, от бойца p; focus — насколько смотрит на голову, а не на него.
	local function from(p: Vector3, x: number, y: number, z: number, focus: number): CFrame
		local eye = p + right * x + UP * y + fwd * z
		local start = p + UP * 1.5
		local hit = workspace:Raycast(start, eye - start, params)
		if hit and hit.Distance > 1 then
			eye = hit.Position + (start - hit.Position).Unit * 0.7
		end
		local head = Kraken.face.Position + UP * 6
		return CFrame.lookAt(eye, (p + UP * 1.5):Lerp(head, focus))
	end
	local shot: (k: number) -> (CFrame, number, number)

	if id == "sweep" then
		-- Две косы: через первую сальто, под второй — на коленях.
		local ahead = place(0, 5)
		pose = track(home, {
			{ from = 0.34, to = 0.92, at = place(side * 1.5, -1.5), kind = "flip", high = 5.6 },
			{ from = 1.06, to = 1.62, at = ahead, kind = "slide" },
		})
		Kraken.sweep(H, begins + 0.62, side, 1.4)
		Kraken.sweep(H, begins + 1.34, -side, 5)
		for _, time in { 0.56, 1.28 } do
			on(time, function()
				feel("swish", 1)
				KrakenFx.puff(ground(H), 8, Color3.fromRGB(226, 212, 186), 2.4, 20)
				KrakenFx.sparks(
					ground(H),
					right * side * (if time < 1 then -1 else 1),
					14,
					KrakenFx.Hot,
					40
				)
			end)
		end
		grind(1.1, 1.56, -fwd)
		act(0, 1.7, function(k, face, move)
			local swing = ease(k, 0.35, 0.75) - 2 * ease(k, 1.05, 1.45)
			face.jaw, face.brow, face.fins = 0.55, 0.9, 0.8
			move.yaw, move.roll = side * 0.4 * swing, side * 0.22 * swing
			move.side = -side * 3 * swing
		end)
		shot = function(k)
			local p = pose(k).at.Position
			if k < 0.98 then
				return from(p, -side * 5, 0.4, -11, 0.4), 72, 8
			end
			-- Сбоку у самой земли: щупальце проносится над лицом.
			return from(p, side * 8.5, -0.9, 1.5, 0.12), 66, 9
		end
	elseif id == "snare" then
		-- Щупальца ныряют в люк и ползут под землёй змейкой: выныривают, зарываются и снова выныривают.
		-- У ног вырываются, хватают и поднимают. Боец рвёт их, взлетает и приземляется на кулак.
		local CRAWL, BURST, GRIP, UPON, FREE, LANDS, RISES = 0.35, 2.15, 2.5, 3.3, 4.2, 4.86, 5.36
		local trails = KrakenSnare.trails(ground(H), round)
		local caught = H + UP * 2.4 - fwd * 0.6
		local held = H + UP * 10.5 + fwd * 1.5
		local top = held + UP * 3.6
		pose = function(k): Pose
			if k < BURST then
				-- Ждёт: приседает всё ниже и крутится за буграми.
				local look = math.sin(k * 3.4) * 0.5 * ease(k, 0.5, 1) * (1 - ease(k, 1.8, 2.1))
				return {
					at = CFrame.new(H) * home.Rotation * CFrame.Angles(0, look, 0),
					tuck = 0,
					crouch = 0.3 + 0.6 * ease(k, 0.2, BURST),
				}
			elseif k < GRIP then
				-- Подпрыгнул, но поздно.
				local u = part(k, BURST, GRIP)
				return {
					at = CFrame.new(H:Lerp(caught, math.sin(u * math.pi * 0.5))) * home.Rotation,
					tuck = 0.45 * u,
					crouch = 0.6 * (1 - u),
				}
			elseif k < FREE then
				local u = ease(k, GRIP, UPON)
				local fight = ease(k, UPON, UPON + 0.3)
				local jerk = math.sin(k * 24) * 0.2 * fight + math.noise(k * 9, 2) * 0.45
				local swing = right * math.noise(k * 2.9, 1) + UP * math.noise(k * 2.3, 5)
				return {
					at = CFrame.new(caught:Lerp(held, u) + swing * 1.8 * u)
						* home.Rotation
						* CFrame.Angles(0.3 * hump(u) + jerk * 0.5, 0.5 * hump(u), jerk),
					tuck = 0.4 + 0.45 * math.abs(math.sin(k * 11)) * fight,
					crouch = 0,
				}
			elseif k < LANDS then
				-- Раскинулся, сальто и камнем вниз.
				local u = part(k, FREE, LANDS)
				local rise = part(u, 0, 0.36)
				local fall = part(u, 0.36, 1)
				local at = if u < 0.36
					then held:Lerp(top, 1 - (1 - rise) ^ 2)
					else top:Lerp(H, fall * fall)
				local spin = smooth(part(u, 0.1, 0.78))
				return {
					at = CFrame.new(at) * home.Rotation * CFrame.Angles(-math.pi * 2 * spin, 0, 0),
					tuck = math.min(1, 6 * part(u, 0.08, 1), 5 * (1 - part(u, 0, 0.8))),
					crouch = 0.2 + 0.8 * part(u, 0.8, 1),
					fist = ease(u, 0.82, 1),
				}
			end
			-- Кулак в песке, взгляд в землю; поднял глаза на Кракена; встал.
			local up = ease(k, RISES, long)
			local glare = ease(k, LANDS + 0.18, RISES)
			return {
				at = home,
				tuck = 0,
				crouch = 1 - 0.5 * up,
				fist = (1 - 0.2 * glare) * (1 - up),
			}
		end
		local cut = { 1, 1, 1 }
		local snare: Kraken.Snare = {
			trails = trails,
			starts = begins + CRAWL,
			burst = begins + BURST,
			grip = begins + GRIP,
			free = begins + FREE,
			ends = begins + FREE + 0.95,
			prey = function()
				return pose(workspace:GetServerTimeNow() - begins).at.Position - UP * 0.5
			end,
			seen = function(index, far)
				local trail = trails[index]
				while trail.cuts[cut[index]] and trail.cuts[cut[index]].far <= far do
					KrakenSnare.cut(trail, cut[index], soil)
					cut[index] += 1
					feel("dig", 0.6)
				end
			end,
		}
		if Kraken.snare(snare, lead) then
			on(BURST, function()
				for _, trail in trails do
					KrakenSnare.burst(trail, soil)
				end
				feel("crush", 1)
				KrakenFx.ring(ground(H) + UP * 0.3, 16, Color3.fromRGB(226, 208, 172), 0.5)
			end)
		else
			-- Щупальца заняты другим бойцом: этого хватает рука из люка.
			Kraken.grab(begins + GRIP, begins + FREE, snare.prey)
		end
		on(CRAWL, function()
			-- Руки ушли в люк: у обода плещет, земля вздрогнула.
			for _, trail in trails do
				Kraken.splash(CENTER:Lerp(trail.points[1], 0.7), 1.6)
			end
			feel("swish", 1)
		end)
		on(GRIP, function()
			feel("grab", 1)
			KrakenFx.puff(ground(H), 10, Color3.fromRGB(214, 198, 168), 2.8, 18)
		end)
		if lead then
			KrakenFx.roar(Kraken.mouth, held, begins + UPON + 0.05, begins + UPON + 0.6)
			on(UPON + 0.05, function()
				feel("roar", 0.8)
			end)
		end
		for time = UPON + 0.3, FREE - 0.05, 0.15 do
			on(time, function()
				KrakenFx.sparks(pose(time).at.Position, UP, 12, KrakenFx.Hot, 28)
			end)
		end
		on(FREE, function()
			feel("free", 1.2)
			KrakenFx.sparks(held, UP, 60, KrakenFx.Hot, 62)
			KrakenFx.bubble(held, 13, 0.4)
			KrakenFx.ring(held, 18, KrakenFx.Hot, 0.45)
			KrakenStrike.chunks(held, -fwd, 10, KrakenFx.Poison)
		end)
		on(FREE + 0.36, function()
			feel("swish", 1)
		end)
		on(LANDS, function()
			-- Кулаком в песок: плиты встали кольцом, пыль и песок разлетелись кругом.
			local at = ground(H)
			feel("crush", 1.6)
			Rubble.crater(H)
			KrakenFx.blast(at, 1.3, KrakenFx.Hot)
			KrakenFx.glow(at + UP * 5 + fwd * 4, Color3.fromRGB(255, 214, 150), 20, 1.1, 1.1)
			KrakenFx.ring(at + UP * 0.4, 34, Color3.fromRGB(238, 222, 188), 0.6)
			KrakenFx.puff(at + UP * 0.6, 14, Color3.fromRGB(222, 204, 170), 3.6, 34)
			KrakenStrike.chunks(at + UP * 0.5, UP * 1.4, 14, soil, true)
		end)
		act(0, long, function(k, face, move)
			local cock = ease(k, 0, 0.3) * (1 - ease(k, 0.3, 0.6)) -- замахнулся
			local push = ease(k, 0.28, 0.6) * (1 - ease(k, GRIP, UPON)) -- держит руки под землёй
			local roar = ease(k, UPON, UPON + 0.12) * (1 - ease(k, UPON + 0.6, FREE - 0.05))
			local shock = ease(k, FREE, FREE + 0.1)
			move.dive = ease(k, 0.05, 0.4) * (1 - ease(k, FREE + 0.3, FREE + 1))
			move.pitch = -0.28 * cock + 0.12 * push - 0.2 * ease(k, GRIP, UPON) * (1 - shock)
			move.lift = 3 * cock - 2.5 * push + 2 * roar
			move.forward = 3 * roar - 5 * shock * (1 - ease(k, LANDS, long))
			move.roll = 0.1 * math.sin(k * 5) * push
			face.jaw = mix(0.25 + 0.2 * push, 1.15, roar)
			face.brow, face.shiver = mix(1, -0.9, shock), math.max(0.35 * push, roar)
			face.throat, face.tongue, face.fins = 0.3 + 0.7 * roar, roar, 0.4 + 0.6 * roar
		end)
		-- Третье щупальце заходит со спины: камера держится другого бока, чтобы оно не перекрыло кадр.
		local rearmost = trails[3].points[#trails[3].points // 2]
		local open = if (rearmost - H):Dot(right) > 0 then -1 else 1
		local index = if (trails[1].points[1] - H):Dot(right) * open > 0 then 1 else 2
		local chased = trails[index]
		-- Первый кадр новой точки — склейка, а не пролёт.
		local function speedOf(k: number, since: number, speed: number): number
			return if k - since < 0.04 then 1e6 else speed
		end
		shot = function(k)
			local p = pose(k).at.Position
			if k < 0.62 then
				return from(H, side * 2.4, 0.5, -7.5, 0.8), mix(64, 56, ease(k, 0, 0.6)), 8
			elseif k < 1.74 then
				-- Пятится у самой земли перед горбами: змейка несётся на зрителя, за ней Кракен.
				local far = Kraken.crawl(snare, index, begins + k)
				local head = KrakenSnare.at(chased, math.max(far, 0))
				local low = Vector3.new(head.X, floor, head.Z)
				local way = ((H - low) * Vector3.new(1, 0, 1)).Unit
				local eye = low
					+ way * 4.5
					+ right * open * mix(6, 4, ease(k, 0.62, 1.7))
					+ UP * 1.9
				return CFrame.lookAt(eye, low - way * 5 - right * open * 1.5 + UP * 1.6),
					76,
					speedOf(k, 0.62, 10)
			elseif k < 2.62 then
				-- Снизу и сзади: щупальца взлетают вокруг бойца.
				local u = ease(k, 1.74, 2.62)
				return from(p, open * mix(6, 5, u), mix(0, -1.6, u), -mix(7.6, 6.6, u), 0.12),
					84,
					speedOf(k, 1.74, 9)
			elseif k < UPON then
				-- Облетает по спирали и поднимается вместе с ним.
				local a = mix(0.65, 1.35, ease(k, 2.62, UPON)) * open
				local out = right * math.sin(a) - fwd * math.cos(a)
				local eye = p + out * 12.5 + UP * mix(-3.5, 1.5, ease(k, 2.62, UPON))
				return CFrame.lookAt(eye, p:Lerp(Kraken.face.Position + UP * 5, 0.2)), 76, 9
			elseif k < FREE - 0.04 then
				-- Из-за плеча прямо в ревущую пасть.
				local u = ease(k, UPON, FREE)
				return CFrame.lookAt(
					p - fwd * mix(7, 5, u) + right * open * 4.4 + UP * mix(3.6, 2.6, u),
					Kraken.mouth() + UP * 2.5
				),
					mix(68, 54, u),
					9
			elseif k < LANDS - 0.1 then
				-- Рывок назад и вниз: весь размах, боец над головой.
				local eye = H - fwd * 11 + right * side * 8 + UP * 0.6
				return CFrame.lookAt(eye, p:Lerp(Kraken.face.Position, 0.18)), 82, 12
			elseif k < RISES + 0.1 then
				-- Геройский кадр: у самой земли, медленно к нему.
				local u = ease(k, LANDS - 0.1, RISES + 0.1)
				local eye = H + fwd * mix(7, 5.6, u) + right * side * mix(6, 4.6, u) - UP * 0.7
				return CFrame.lookAt(eye, H - UP * mix(1, 0.6, u)), 58, speedOf(k, LANDS - 0.1, 8)
			end
			return from(H, side * 3, 1.8, -9, 0.6), 72, speedOf(k, RISES + 0.1, 8)
		end
	elseif id == "ink" then
		-- Набирает воздух и плюётся чернилами: три бомбы вдогонку.
		local spots = {
			H,
			place(side * math.min(wide, 6.5), 0),
			place(-side * math.min(other, 3), 3.5),
		}
		pose = track(home, {
			{ from = 0.56, to = 1, at = spots[2], kind = "roll" },
			{ from = 1.06, to = 1.5, at = spots[3], kind = "side", high = 4 },
			{ from = 1.58, to = 2, at = H, kind = "back", high = 4.6 },
		})
		local SPITS, LANDS = { 0.42, 0.78, 1.14 }, { 0.84, 1.3, 1.74 }
		for i, at in spots do
			local leaves, lands = SPITS[i], LANDS[i]
			KrakenFx.bomb(Kraken.mouth, begins + leaves, ground(at), begins + lands)
			on(leaves, function()
				feel("spit", 1)
				KrakenFx.warn(ground(at), 3.4, begins + lands, KrakenFx.Poison)
			end)
			on(lands, function()
				feel("splat", 1)
				if lead then
					KrakenFx.lens(if i == 3 then 3 else 1)
				end
			end)
		end
		act(0, 1.7, function(k, face, move)
			local breath = ease(k, 0, 0.34) * (1 - ease(k, 1.1, 1.4))
			local spit = 0
			for _, leaves in SPITS do
				spit = math.max(
					spit,
					ease(k, leaves - 0.07, leaves) * (1 - ease(k, leaves, leaves + 0.24))
				)
			end
			face.breath, face.brow, face.fins = 0.9 * breath, 0.7, 0.9
			face.jaw, face.throat = 0.1 + 0.85 * spit, 0.5 + 0.5 * spit
			face.stretch = 0.5 * breath - 0.9 * spit
			move.pitch, move.forward = mix(-0.32 * breath, 0.24, spit), -2 * breath + 4.5 * spit
		end)
		shot = function(k)
			if k < 0.42 then
				-- Рывок к пасти.
				return from(H, side * 2.5, 1.2, 1.5, 1), 46, 7
			end
			local p = pose(k).at.Position
			return from(p, side * -3, 3.4, -13, 0.35), 78, 9
		end
	elseif id == "roar" then
		-- Ревёт в упор: бойца сдувает, он упирается и бежит обратно.
		local far = math.min(rear, 6)
		local back = place(0, -far)
		local rush = track(home, {})
		pose = function(k): Pose
			if k < 0.5 then
				local one = rush(k)
				one.crouch = ease(k, 0.1, 0.45)
				return one
			elseif k < 1.52 then
				local u = part(k, 0.5, 1.52)
				local jitter = Vector3.new(math.noise(k * 21, 1), 0, math.noise(k * 21, 7)) * 0.3
				return {
					at = CFrame.new(H:Lerp(back, 1 - (1 - u) ^ 1.7) + jitter)
						* home.Rotation
						* CFrame.Angles(-0.42 * math.min(1, u * 6), 0, math.noise(k * 13, 3) * 0.16),
					tuck = 0,
					crouch = 0.95,
				}
			end
			local u = part(k, 1.52, long)
			local at = back:Lerp(H, u * u)
			return {
				at = CFrame.new(at + UP * 0.4 * math.abs(math.sin(u * math.pi * 2)))
					* home.Rotation
					* CFrame.Angles(-0.4 * hump(u), 0, 0),
				tuck = 0,
				crouch = 0.35 * (1 - u) + 0.3,
			}
		end
		KrakenFx.roar(Kraken.mouth, H, begins + 0.5, begins + 1.45)
		on(0.02, function()
			feel("inhale", 1)
		end)
		on(0.5, function()
			feel("roar", 1)
			KrakenFx.bubble(Kraken.mouth(), 26, 0.6)
		end)
		grind(0.52, 1.46, -fwd)
		for time = 0.56, 1.4, 0.14 do
			on(time, function()
				-- Песок и мелкие камни несёт мимо.
				local at = ground(pose(time).at.Position)
				KrakenFx.puff(at + fwd * 2, 3, Color3.fromRGB(214, 198, 168), 2.2, 26)
				KrakenStrike.chunks(at + fwd * 3 + UP * 0.4, -fwd, 2, soil, true)
			end)
		end
		act(0, 1.75, function(k, face, move)
			local breath = ease(k, 0, 0.42) * (1 - ease(k, 0.46, 0.6))
			local roar = ease(k, 0.44, 0.56) * (1 - ease(k, 1.4, 1.7))
			face.breath, face.stretch = breath, 0.9 * breath - 0.2 * roar
			face.jaw = mix(0.1, 1.15, roar)
			face.shiver, face.throat, face.tongue = roar, 0.3 + 0.8 * roar, roar
			face.brow, face.fins = 1, roar
			move.pitch = -0.45 * breath + 0.16 * roar
			move.lift, move.forward = 3 * breath + 1.5 * roar, -4 * breath + 4.5 * roar
			move.flare = math.max(0.4 * breath, roar)
		end)
		shot = function(k)
			if k < 0.5 then
				return from(H, side * 1.6, 0.4, 4, 1), mix(58, 40, ease(k, 0, 0.5)), 7
			end
			local p = pose(k).at.Position
			return from(p, side * 3.4, -0.9, -8, 0.5), 86, 10
		end
	elseif id == "rock" then
		-- Швыряет глыбы: под первой проезжает, от второй уходит вбок.
		local ahead = place(0, 5)
		local aside = place(side * math.min(wide, 5.5), 3)
		pose = track(home, {
			{ from = 0.62, to = 1.14, at = ahead, kind = "slide" },
			{ from = 1.24, to = 1.8, at = aside, kind = "side", high = 4.4 },
		})
		local function toss(hand: number, leaves: number, to: Vector3, lands: number, size: number)
			local arm = Kraken.fling(H, begins + leaves, hand * 0.7)
			local function grip(): Vector3
				return if arm then Kraken.tip(arm, 12) else Kraken.mouth()
			end
			KrakenFx.rock(
				grip,
				begins + math.max(0, leaves - 0.6),
				begins + leaves,
				to,
				begins + lands,
				size,
				function()
					Rubble.slam(to + FEET, CENTER)
				end
			)
			on(leaves, function()
				feel("swish", 1)
			end)
			on(lands, function()
				feel("crush", 1.2)
				KrakenFx.blast(to, 1, KrakenFx.Hot)
			end)
		end
		toss(side, 0.5, ground(place(0, -math.max(rear, 4) - 2)), 1.02, 4.6)
		toss(-side, 1.02, ground(ahead), 1.52, 5.4)
		on(0.5, function()
			KrakenFx.warn(ground(H), 3, begins + 0.9, KrakenFx.Hot)
		end)
		on(1.02, function()
			KrakenFx.warn(ground(ahead), 3.6, begins + 1.52, KrakenFx.Hot)
		end)
		grind(0.66, 1.1, -fwd)
		act(0, 1.7, function(k, face, move)
			local first = ease(k, 0.05, 0.4) - 2 * ease(k, 0.42, 0.56) + ease(k, 0.6, 0.75)
			local second = ease(k, 0.6, 0.92) - 2 * ease(k, 0.94, 1.08) + ease(k, 1.15, 1.5)
			face.jaw, face.brow = 0.35 + 0.5 * math.max(0, -first, -second), 0.95
			move.pitch = -0.26 * (first + second)
			move.forward = -3 * (first + second)
			move.roll = side * 0.2 * (first - second)
		end)
		shot = function(k)
			local p = pose(k).at.Position
			if k < 1.16 then
				return from(p, side * 3, -1.2, -9, 0.5), 80, 8
			end
			return from(p, -side * 9, 2.2, -7, 0.25), 74, 7
		end
	elseif id == "grab" then
		-- Хватает, подносит к пасти и ревёт в лицо. Боец вырывается и стреляет в упор.
		local far = math.max(16.5, (H - CENTER).Magnitude * 0.66)
		local lifted = CENTER - fwd * far + UP * 9.5
		local loose = lifted - fwd * 4 + UP * 2.5
		pose = function(k): Pose
			if k < 0.52 then
				-- Отпрыгнул, но поздно.
				local u = part(k, 0.26, 0.52)
				return {
					at = CFrame.new(H - fwd * 2 * u + UP * 1.6 * math.sin(u * math.pi * 0.5))
						* home.Rotation,
					tuck = 0.3 * u,
					crouch = 0.8 * (1 - u),
				}
			elseif k < 2.26 then
				local start = H - fwd * 2 + UP * 1.6
				local u = ease(k, 0.66, 1.3)
				local fight = ease(k, 1.3, 1.6)
				local jerk = math.sin(k * 23) * 0.22 * fight + math.noise(k * 9, 2) * 0.5
				local swing = Vector3.new(math.noise(k * 3.1, 1), math.noise(k * 2.7, 5), 0)
					* 2.6
					* u
				return {
					at = CFrame.new(
						start:Lerp(lifted, u) + UP * 5 * hump(u) + right * swing.X + UP * swing.Y
					)
						* home.Rotation
						* CFrame.Angles(0.35 * hump(u) + jerk * 0.6, 0, jerk + side * 0.7 * hump(u)),
					tuck = 0.45 + 0.35 * math.abs(math.sin(k * 11)) * fight,
					crouch = 0,
				}
			end
			local u = part(k, 2.26, long)
			return {
				at = CFrame.new(lifted:Lerp(loose, 1 - (1 - u) ^ 2))
					* home.Rotation
					* CFrame.Angles(math.pi * 2 * smooth(u), 0, 0),
				tuck = math.min(1, 5 * u, 5 * (1 - u)),
				crouch = 0,
			}
		end
		Kraken.grab(begins + 0.52, begins + 2.26, function()
			return pose(workspace:GetServerTimeNow() - begins).at.Position - UP * 0.4
		end)
		on(0.52, function()
			feel("grab", 1)
			KrakenFx.puff(ground(H), 10, Color3.fromRGB(214, 198, 168), 2.4, 18)
		end)
		if lead then
			KrakenFx.roar(Kraken.mouth, lifted, begins + 1.42, begins + 2.05)
			on(1.42, function()
				feel("roar", 0.8)
			end)
		end
		for time = 1.7, 2.2, 0.16 do
			on(time, function()
				KrakenFx.sparks(pose(time).at.Position, UP, 12, KrakenFx.Hot, 26)
			end)
		end
		on(2.26, function()
			local at = pose(2.26).at.Position
			feel("free", 1)
			KrakenFx.sparks(at, UP, 46, KrakenFx.Hot, 54)
			KrakenFx.bubble(at, 11, 0.4)
			KrakenStrike.chunks(at, -fwd, 9, KrakenFx.Poison)
		end)
		act(0.4, 2.62, function(k, face, move)
			local see = ease(k, 0.6, 1.2)
			local roar = ease(k, 1.36, 1.5) * (1 - ease(k, 2, 2.2))
			local shock = ease(k, 2.24, 2.34)
			face.jaw = mix(0.35 * see, 1.15, roar)
			face.tongue, face.throat = math.max(0.8 * see * (1 - shock), roar), 0.4 + 0.6 * roar
			face.brow, face.shiver = mix(1, -0.9, shock), roar
			face.fins = 0.5 + 0.5 * roar
			move.pitch, move.lift = -0.3 * see * (1 - shock), 1.5 * see
			move.forward = 2.5 * roar - 5 * shock
			move.roll = 0.16 * math.sin(k * 3) * see
		end)
		shot = function(k)
			local p = pose(k).at.Position
			if k < 0.62 then
				return from(p, side * 6, 1.5, -10, 0.35), 70, 8
			elseif k < 1.36 then
				-- Сбоку: видно и пасть, и болтающегося бойца.
				local middle = p:Lerp(Kraken.face.Position + UP * 5, 0.4)
				return CFrame.lookAt(p + right * side * 17 - fwd * 6 + UP * 1.5, middle), 62, 6
			elseif k < 2.2 then
				-- Из-за спины прямо в пасть.
				local u = ease(k, 1.36, 2.2)
				return CFrame.lookAt(
					p - fwd * mix(6.5, 4.6, u) + right * side * 2.4 + UP * 1.7,
					Kraken.mouth() + UP * 2
				),
					mix(66, 54, u),
					9
			end
			return CFrame.lookAt(
				p - fwd * 9 - right * side * 6 - UP * 2.5,
				p:Lerp(Kraken.face.Position + UP * 6, 0.4)
			),
				76,
				9
		end
	elseif id == "bite" then
		-- Бросается сам, пастью: от первого укуса — кувырок, через второй — прыжок над головой.
		local aside = place(side * math.min(wide, 6.5), 0)
		pose = track(home, {
			{ from = 0.52, to = 0.98, at = aside, kind = "roll" },
			{ from = 1.24, to = 2.02, at = H, kind = "flip", high = 9.5 },
		})
		local BITES = { 0.78, 1.5 }
		local reach = math.clamp((H - CENTER).Magnitude - 11.5, 6, 13)
		if lead then
			local angle = math.atan2(side * math.min(wide, 6.5), (H - CENTER).Magnitude)
			act(0, 2.1, function(k, face, move)
				local rear1 = ease(k, 0, 0.42) * (1 - ease(k, 0.6, 0.72))
				local go1 = ease(k, 0.6, 0.76) * (1 - ease(k, 0.92, 1.2))
				local rear2 = ease(k, 0.96, 1.26) * (1 - ease(k, 1.34, 1.44))
				local go2 = ease(k, 1.34, 1.48) * (1 - ease(k, 1.66, 2.05))
				local up, go = rear1 + rear2, go1 + go2
				-- Захлопывает в миг удара.
				local shut = math.max(
					ease(k, 0.74, 0.8) * (1 - ease(k, 0.98, 1.1)),
					ease(k, 1.46, 1.52) * (1 - ease(k, 1.75, 1.95))
				)
				face.jaw = math.max(0.75 * up, 1.2 * go) * (1 - shut)
				face.brow, face.throat, face.tongue = 1, 0.4 + 0.5 * go, 0.7 * up
				face.stretch, face.fins = 0.7 * go - 0.5 * up, 1 - 0.8 * go
				move.forward = -5 * up + reach * go
				move.lift = 3.5 * up + 2.5 * go
				move.pitch = -0.35 * up + 0.62 * go
				move.yaw = side * angle * ease(k, 0.98, 1.3) * (1 - ease(k, 1.8, 2.1))
			end)
		else
			Kraken.slam(H, begins + BITES[1])
			Kraken.slam(aside, begins + BITES[2])
		end
		for i, time in BITES do
			local at = if i == 1 then H else aside
			on(time - 0.12, function()
				feel("swish", 0.7)
			end)
			crush(time, at)
			on(time, function()
				feel("snap", 1)
				KrakenFx.sparks(at, fwd, 26, Color3.fromRGB(255, 240, 200), 40)
			end)
		end
		shot = function(k)
			local p = pose(k).at.Position
			if k < 1.12 then
				return from(p, -side * 6, 2.4, -10, 0.42), 78, 8
			end
			-- Сбоку и ниже: пролетает над пастью.
			return from(aside, side * 7, 0.5, -11, 0.4), 80, 6
		end
	elseif id == "smack" then
		-- Все круги мимо: щупальце сносит бойца, он катится и встаёт.
		local fall = place(-side * math.min(other, 6), -math.min(rear, 3.5))
		local rest = place(-side * math.min(other, 4), -math.min(rear, 2))
		pose = function(k): Pose
			if k < 0.5 then
				return { at = home, tuck = 0, crouch = 0.4 }
			elseif k < 1.06 then
				local u = part(k, 0.5, 1.06)
				return {
					at = CFrame.new(H:Lerp(fall, u) + UP * (4.6 * hump(u) - 1.3 * u))
						* home.Rotation
						* CFrame.Angles(math.pi * 0.5 * u, 0, side * math.pi * 2 * u),
					tuck = 0.55,
					crouch = 0,
				}
			elseif k < 1.3 then
				local u = part(k, 1.06, 1.3)
				return {
					at = CFrame.new(fall - UP * 1.3 + UP * 0.7 * hump(u))
						* home.Rotation
						* CFrame.Angles(math.pi * 0.5, 0, 0),
					tuck = 0.3,
					crouch = 0,
				}
			end
			local u = ease(k, 1.3, long)
			return {
				at = CFrame.new(fall:Lerp(rest, u) - UP * 1.3 * (1 - u))
					* home.Rotation
					* CFrame.Angles(math.pi * 0.5 * (1 - u), 0, 0),
				tuck = 0.3 * (1 - u),
				crouch = 1 - 0.5 * u,
			}
		end
		Kraken.sweep(H, begins + 0.5, side, 2.6)
		on(0.5, function()
			feel("smack", 1)
			KrakenFx.sparks(H, -right * side + UP, 26, KrakenFx.Hot, 44)
			KrakenFx.bubble(H, 6, 0.3)
		end)
		on(1.06, function()
			feel("fall", 1)
			KrakenStrike.dust(ground(fall), 1.4)
		end)
		act(0.4, 1.7, function(k, face, move)
			-- Хохочет.
			local laugh = ease(k, 0.6, 0.8) * (1 - ease(k, 1.5, 1.7))
			face.jaw = 0.35 + 0.45 * laugh * math.abs(math.sin(k * 14))
			face.brow, face.shiver = -0.3 * laugh, 0.5 * laugh
			move.pitch = -0.2 * laugh + 0.08 * math.sin(k * 14) * laugh
			move.lift = math.sin(k * 14) * laugh
		end)
		shot = function(k)
			return from(H:Lerp(pose(k).at.Position, 0.6), side * 4, 2.6, -12, 0.4), 72, 7
		end
	else
		-- slam: сверху туда, где стоял, — перекат; туда, куда откатился, — сальто обратно.
		local away = place(side * math.max(wide, 1), 0)
		pose = track(home, {
			{ from = 0.2, to = 0.72, at = away, kind = "roll" },
			{ from = 0.94, to = 1.54, at = H, kind = "side", high = 5.8 },
		})
		for i, time in { 0.52, 1.2 } do
			local at = if i == 1 then H else away
			Kraken.slam(at, begins + time)
			crush(time, at)
		end
		act(0, 1.6, function(k, face, move)
			local hit = math.max(
				ease(k, 0.4, 0.52) * (1 - ease(k, 0.55, 0.85)),
				ease(k, 1.08, 1.2) * (1 - ease(k, 1.23, 1.55))
			)
			face.jaw, face.brow, face.stretch = 0.3 + 0.6 * hit, 0.9, 0.5 - 1.2 * hit
			move.pitch, move.forward = mix(-0.16, 0.3, hit), 3 * hit
			move.roll = side * 0.14 * (if k < 0.86 then -1 else 1)
		end)
		shot = function(k)
			local p = H:Lerp(pose(k).at.Position, 0.5)
			return from(p, side * mix(3, -3.5, ease(k, 0.7, 1.4)), 3.8, -14, 0.36), 74, 8
		end
	end

	table.sort(events, function(a: Event, b: Event)
		return a.time < b.time
	end)
	return {
		id = id,
		home = home,
		begins = begins,
		long = long,
		events = events,
		next = 1,
		pose = pose,
		shot = shot,
	}
end

-- Каждый кадр: события, чьё время пришло, и где боец. Второе — уже свободен.
function KrakenActs.step(act: Act, t: number): (Pose, boolean)
	local k = t - act.begins
	while act.next <= #act.events and act.events[act.next].time <= k do
		local event = act.events[act.next]
		act.next += 1
		-- Подключился поздно: пропущенное не играем залпом.
		if k - event.time < 0.35 then
			event.run()
		end
	end
	return act.pose(math.clamp(k, 0, act.long)), k >= act.long
end

return KrakenActs
