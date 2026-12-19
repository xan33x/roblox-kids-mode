--!strict
-- Автотест анимаций плюша. В игре не запускается; Claude запускает его в Studio (режим Edit):
--   require(копия src/server/Tests/PlushAnimations)(копия src/client/Plush)
-- Проверяет каждое движение в каждой позе, прерывание любого движения любым событием и
-- десятки минут случайной игры: нет ли рывков, провалов под землю, NaN и зависаний.

local STEP = 1 / 60

return function(plush: Instance): { [string]: any }
	local folder = plush :: any
	local Bear = require(folder.Bear) :: any
	local Clips = require(folder.Clips) :: any
	local Rig = require(folder.Rig) :: any

	local problems: { string } = {}
	local counts: { [string]: number } = {}
	local worst = {
		turn = 0,
		turnAt = "",
		shift = 0,
		shiftAt = "",
		low = 0,
		lowAt = "",
		face = 1,
		faceAt = "",
	}
	local runs = 0

	local function fail(text: string)
		if #problems < 25 and not table.find(problems, text) then
			table.insert(problems, text)
		end
	end

	local function senses(speed: number?, distance: number?, yaw: number?): any
		local s = Bear.newSenses()
		s.speed = speed or 0
		s.playerDistance = distance or math.huge
		s.playerYaw = yaw or 0
		return s
	end

	-- Предел скорости костей: веки, ушки и хвостик двигаются быстрее остальных.
	local function limits(name: string): (number, number)
		if name:sub(1, 3) == "Lid" then
			return 1, 0.2
		elseif name == "Tail" or name:sub(1, 3) == "Ear" or name == "Hair" then
			return 26, 0.06
		elseif name:sub(1, 4) == "Shin" or name:sub(1, 4) == "Foot" then
			return 27, 0.17 -- колено и ступня на бегу самые быстрые
		end
		return 22, 0.17
	end

	local previous = Rig.newPose()
	local breath = os.clock()
	local function advance(bear: any, s: any, where: string, fresh: boolean?)
		if os.clock() - breath > 0.05 then
			task.wait() -- чтобы Studio не замирала
			breath = os.clock()
		end
		local pose = Bear.step(bear, s, STEP)
		local label = string.format("%s [%s/%s]", where, bear.state, bear.gesture or bear.posture)
		counts[bear.gesture or bear.state] = (counts[bear.gesture or bear.state] or 0) + 1
		for i = 1, Rig.SIZE do
			if pose[i] ~= pose[i] or math.abs(pose[i]) > 1000 then
				fail("NaN или бесконечность: " .. label)
				return
			end
		end
		if not fresh then
			for index, name in Rig.NAMES do
				local at = (index - 1) * 6
				local maxTurn, maxShift = limits(name)
				for k = 1, 6 do
					local change = math.abs(pose[at + k] - previous[at + k])
					if name == "Root" and k == 2 then
						change = math.min(change, math.abs(360 - change))
					end
					if k <= 3 then
						if change > worst.turn then
							worst.turn, worst.turnAt = change, name .. " " .. label
						end
						if change > maxTurn then
							fail(
								string.format("Рывок %s на %.1f°: %s", name, change, label)
							)
						end
					else
						if change > worst.shift then
							worst.shift, worst.shiftAt = change, name .. " " .. label
						end
						if change > maxShift then
							fail(
								string.format("Скачок %s на %.2f: %s", name, change, label)
							)
						end
					end
				end
			end
		end
		for _, side in { "L", "R" } do
			local gap = Rig.faceGap(pose, side)
			if gap < worst.face then
				worst.face, worst.faceAt = gap, side .. " " .. label
			end
			if gap < -0.06 then
				fail(string.format("Лапка %s в голове (%.2f): %s", side, gap, label))
			end
		end
		local low = Rig.lowestPoint(pose)
		if math.abs(low) > math.abs(worst.low) then
			worst.low, worst.lowAt = low, label
		end
		if math.abs(low) > 0.01 or pose[Rig.INDEX.Root + 5] < -0.001 then
			fail(string.format("Под землёй или висит (%.2f): %s", low, label))
		end
		Rig.copy(pose, previous)
	end

	local quiet = senses()
	local function settle(posture: string, seed: number): any
		local bear = Bear.new("wild", seed)
		bear.posture = posture
		bear.nextAct = math.huge
		bear.restLeft = math.huge
		for i = 1, 30 do
			advance(bear, quiet, "покой", i == 1)
		end
		return bear
	end

	local function waitIdle(bear: any, where: string)
		for _ = 1, 60 * 8 do
			if bear.state == "Idle" and bear.fade >= 1 then
				return
			end
			advance(bear, quiet, where)
			bear.nextAct = math.huge
		end
		fail("Завис: " .. where .. " в состоянии " .. bear.state)
	end

	local POSTURES = { "stand", "sit", "back" }

	-- События, которые могут прервать любое движение в любой момент.
	local INTERRUPTS: { [string]: (any) -> any } = {
		["пошёл"] = function()
			return senses(3)
		end,
		["побежал"] = function()
			return senses(16)
		end,
		["испуг"] = function()
			local s = senses(0, 6)
			s.threatDistance = 6
			s.threatApproach = 16
			return s
		end,
		["подобрали"] = function(bear)
			Bear.setMode(bear, "carried")
			return quiet
		end,
		["украли"] = function(bear)
			Bear.setMode(bear, "stolen")
			return quiet
		end,
		["на полку"] = function(bear)
			Bear.setMode(bear, "shelf")
			return quiet
		end,
		["тень"] = function(bear)
			Bear.setMode(bear, "ghost")
			return quiet
		end,
	}
	local EXPECT: { [string]: { [string]: boolean } } = {
		["пошёл"] = { Move = true },
		["побежал"] = { Move = true },
		["испуг"] = { Idle = true, Gesture = true },
		["подобрали"] = { Carried = true },
		["украли"] = { Carried = true },
		["на полку"] = { Idle = true, Gesture = true },
		["тень"] = { Idle = true },
	}

	-- 1. Каждый жест в каждой позе: целиком и с прерыванием на каждой десятой части.
	local starts: { { name: string, posture: string, begin: (any) -> boolean, length: number } } =
		{}
	for name, gesture in Clips.GESTURES do
		for _, posture in POSTURES do
			if gesture.postures[posture] then
				table.insert(starts, {
					name = name,
					posture = posture,
					length = gesture.duration,
					begin = function(bear)
						return Bear.play(bear, name)
					end,
				})
			elseif Bear.play(settle(posture, 1), name) then
				fail(
					"Жест "
						.. name
						.. " запустился в неподходящей позе "
						.. posture
				)
			end
		end
	end
	-- 2. Каждая смена позы.
	for _, from in POSTURES do
		for _, to in POSTURES do
			if from ~= to then
				table.insert(starts, {
					name = from .. "→" .. to,
					posture = from,
					length = 1.2,
					begin = function(bear)
						return Bear.pose(bear, to)
					end,
				})
			end
		end
	end
	for _, start in starts do
		local bear = settle(start.posture, 11)
		if not start.begin(bear) then
			fail("Не запустилось: " .. start.name)
		end
		waitIdle(bear, start.name)
		runs += 1
		for event, interrupt in INTERRUPTS do
			for part = 0, 9 do
				local b = settle(start.posture, 100 + part)
				start.begin(b)
				for _ = 1, math.floor(start.length * part / 10 / STEP) do
					advance(b, quiet, start.name)
					b.nextAct = math.huge
				end
				local s = interrupt(b)
				local where = start.name .. " → " .. event
				for frame = 1, 110 do
					advance(b, s, where)
					b.nextAct = math.huge
					if event == "испуг" and frame == 1 then
						s = quiet
					end
				end
				if not EXPECT[event][b.state] then
					fail(
						where
							.. ": ждали другое состояние, получили "
							.. b.state
					)
				end
				if (event == "испуг" or s.speed > 0) and b.posture ~= "stand" then
					fail(where .. ": не встал, поза " .. b.posture)
				end
				runs += 1
			end
		end
	end

	-- 3. Все скорости, разгон, остановка и развороты на бегу.
	for _, target in { 1, 2, 4, 6, 7, 9, 12, 16, 24, 40 } do
		local bear = settle("stand", target)
		local s = senses(0)
		for frame = 1, 60 * 6 do
			s.speed = math.min(target, s.speed + 60 * STEP)
			s.moveYaw = if frame % 120 < 60 then 0 else math.pi * 0.9
			advance(bear, s, "скорость " .. target)
		end
		if bear.state ~= "Move" then
			fail("Не идёт на скорости " .. target)
		end
		s.speed = 0
		waitIdle(bear, "остановка с " .. target)
		runs += 1
	end

	-- 4. Случайная игра: всё подряд, в том числе на рваном fps.
	for seed = 1, 24 do
		local random = Random.new(seed)
		local modes = { "wild", "wild", "wild", "shelf", "carried", "stolen", "ghost" }
		local bear = Bear.new(if seed % 3 == 0 then "shelf" else "wild", seed)
		local s = senses()
		for frame = 1, 60 * 60 do
			if frame % 90 == 0 then
				local roll = random:NextNumber()
				s.speed = if roll < 0.65
					then 0
					elseif roll < 0.8 then 3
					else random:NextNumber(5, 25)
				s.moveYaw = random:NextNumber(-math.pi, math.pi)
				s.playerDistance = if random:NextNumber() < 0.7
					then random:NextNumber(3, 40)
					else math.huge
				s.playerYaw = random:NextNumber(-math.pi, math.pi)
				s.playerPitch = random:NextNumber(-60, 60)
				s.threatDistance = s.playerDistance
				s.threatApproach = random:NextNumber(-5, 20)
				s.party = random:NextNumber() < 0.3
			end
			if seed > 12 and frame % 600 == 0 then
				Bear.setMode(bear, modes[random:NextInteger(1, #modes)])
			end
			advance(bear, s, "случайная игра " .. seed, frame == 1)
		end
		runs += 1
	end

	for name in Clips.GESTURES do
		if not counts[name] then
			fail("Ни разу не показан жест " .. name)
		end
	end
	for name in Clips.DURATION do
		if not counts[name] then
			fail("Ни разу не показан переход " .. name)
		end
	end

	return { ok = #problems == 0, problems = problems, runs = runs, worst = worst, frames = counts }
end
