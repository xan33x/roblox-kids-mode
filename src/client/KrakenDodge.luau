--!strict
-- Боец уходит от щупалец перед выстрелом (Controllers/KrakenFight): первое бьёт туда, где он стоял, —
-- перекат вбок; второе — туда, куда он откатился, — сальто через него обратно на место. Дальше
-- прыжок и выстрел (client/KrakenStrike). Только вид: на сервере боец стоит на месте.

local Players = game:GetService("Players")

local Rubble = require(script.Parent.Rubble)

local KrakenDodge = {}

local ROLL = { from = 0.2, to = 0.72 } -- перекат
local FLIP = { from = 0.94, to = 1.52 } -- сальто обратно
local HITS = { 0.52, 1.2 } -- когда бьют щупальца
local LONG = 1.62
local LEAP = 0.36 -- за столько до выстрела он уже на месте: пора прыгать
local FAR, HIGH = 6.8, 5.6 -- длина переката и высота сальто
KrakenDodge.Before = LONG + LEAP -- за сколько до выстрела начинает

export type Hit = { at: Vector3, time: number, done: boolean }
export type Dodge = {
	home: CFrame,
	away: Vector3, -- куда откатился
	side: number, -- 1 — вправо
	begins: number,
	hits: { Hit },
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- throwsAt — когда выстрел (время сервера); turn — номер залпа: стороны чередуются.
function KrakenDodge.start(home: CFrame, throwsAt: number, turn: number): Dodge
	local params = RaycastParams.new()
	local skipped: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skipped, player.Character)
		end
	end
	params.FilterDescendantsInstances = skipped
	params.RespectCanCollide = true
	-- Туда, где свободно; тесно с обеих сторон — перекат короче.
	local side, far = 1, 0
	for _, try in if turn % 2 == 0 then { 1, -1 } else { -1, 1 } do
		local out = home.RightVector * try
		local hit = workspace:Raycast(home.Position, out * (FAR + 1.5), params)
		local room = if hit then hit.Distance - 1.5 else FAR
		if room > far + 0.1 then
			side, far = try, room
		end
	end
	local away = home.Position + home.RightVector * side * math.max(far, 1)
	local here, there = Rubble.ground(home.Position), Rubble.ground(away)
	if here and there then
		away += Vector3.new(0, math.clamp(there.at.Y - here.at.Y, -2, 2), 0)
	end
	local begins = throwsAt - KrakenDodge.Before
	return {
		home = home,
		away = away,
		side = side,
		begins = begins,
		hits = {
			{ at = home.Position, time = begins + HITS[1], done = false },
			{ at = away, time = begins + HITS[2], done = false },
		},
	}
end

-- Где боец, насколько сжался в комок, насколько присел; последнее — уже закончил.
function KrakenDodge.pose(dodge: Dodge, t: number): (CFrame, number, number, boolean)
	local k = t - dodge.begins
	local home, away = dodge.home.Position, dodge.away
	local turn = dodge.home.Rotation
	if k < ROLL.from then
		return dodge.home, 0, 0.9, false
	elseif k < ROLL.to then
		local u = (k - ROLL.from) / (ROLL.to - ROLL.from)
		local face = math.min(1, u * 5) * (1 - smooth((u - 0.8) / 0.2))
		local at = home:Lerp(away, 1 - (1 - u) ^ 1.6)
			- Vector3.new(0, 1.25 * math.sin(u * math.pi), 0)
		return CFrame.new(at)
			* turn
			* CFrame.Angles(0, -dodge.side * 1.4 * face, 0)
			* CFrame.Angles(-math.pi * 2 * smooth(u), 0, 0),
			math.min(1, 5 * u, 5 * (1 - u)),
			0.8,
			false
	elseif k < FLIP.from then
		return CFrame.new(away) * turn, 0, 0.8, false
	elseif k < FLIP.to then
		local u = (k - FLIP.from) / (FLIP.to - FLIP.from)
		local at = away:Lerp(home, u) + Vector3.new(0, HIGH * 4 * u * (1 - u), 0)
		return CFrame.new(at) * turn * CFrame.Angles(0, 0, dodge.side * math.pi * 2 * smooth(u)),
			math.min(1, 4 * u, 4 * (1 - u)),
			0.4,
			false
	end
	return dodge.home, 0, 0.4, k >= LONG
end

-- Камера: шире обычного, чтобы видеть и бойца, и летящее щупальце.
function KrakenDodge.shot(dodge: Dodge): CFrame
	local toward = dodge.home.LookVector
	local middle = dodge.home.Position:Lerp(dodge.away, 0.5)
	local eye = middle
		- toward * 14
		+ Vector3.new(0, 5.4, 0)
		+ dodge.home.RightVector * dodge.side * 2
	return CFrame.lookAt(eye, middle + toward * 7 + Vector3.new(0, 3.2, 0))
end

return KrakenDodge
