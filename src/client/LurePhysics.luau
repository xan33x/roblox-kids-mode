--!strict
-- Физика поплавка на тренировке (Controllers/TrainRod): груз на леске, без деталей движка.
--   water — плавает: качается на волнах, на рывке его тянет к удочке и топит;
--   line  — выдернут: висит на леске, раскачивается за кончиком удочки, крутится;
--   fly   — летит обратно по дуге и шлёпается в воду.
-- Наклон — отдельная пружина: поплавок отстаёт от движения, заваливается и успокаивается.

local LurePhysics = {}

local GRAVITY = Vector3.new(0, -58, 0)
local STEP = 1 / 120
local ROPE = 2.7 -- на такой леске он висит у кончика удочки
local FAST = 24 -- быстрее на леске не разгоняется
local ROAM = 0.9 -- дальше от середины воды не уплывает

-- Направление на пружине: тянется к цели, проскакивает её и качается.
export type Sway = {
	up: Vector3,
	speed: Vector3,
	step: (goal: Vector3, stiff: number, damp: number, h: number) -> (),
}

function LurePhysics.sway(): Sway
	local self: Sway
	self = {
		up = Vector3.yAxis,
		speed = Vector3.zero,
		step = function(goal: Vector3, stiff: number, damp: number, h: number)
			self.speed += ((goal - self.up) * stiff - self.speed * damp) * h
			local up = self.up + self.speed * h
			self.up = if up.Magnitude > 0.05 then up.Unit else Vector3.yAxis
		end,
	}
	return self
end

export type Body = {
	mode: string,
	pos: Vector3,
	speed: Vector3,
	tilt: Sway,
	yaw: number,
	whirl: number, -- скорость вращения вокруг лески
	tug: (tip: Vector3) -> (), -- рывок, предмет ещё в воде
	launch: (tip: Vector3) -> (), -- выдернули
	cast: (goal: Vector3, seconds: number) -> (), -- отпустили обратно в воду
	step: (dt: number, tip: Vector3, water: Vector3, lift: number, strain: number) -> boolean,
	frame: (face: Vector3) -> CFrame,
	slack: () -> number, -- насколько провисла леска
}

local rng = Random.new()

local function flat(v: Vector3): Vector3
	return v * Vector3.new(1, 0, 1)
end

function LurePhysics.new(at: Vector3): Body
	local rope = 0
	local flown, lasts = 0, 0.5
	local self: Body

	local function water(h: number, tip: Vector3, surface: Vector3, lift: number, strain: number)
		local t = os.clock()
		local line = tip - self.pos
		local toTip = if line.Magnitude > 0.1 then line.Unit else Vector3.yAxis
		local wave =
			Vector3.new(math.sin(t * 1.3) * 0.25, math.sin(t * 3.1) * 0.1, math.cos(t * 1.1) * 0.25)
		local off = surface + wave - self.pos
		-- Вода выталкивает и тормозит; леска тянет к удочке, а тот, кто на дне, — вниз.
		local force = flat(off) * 34 + Vector3.new(0, off.Y * 95, 0)
		force += flat(toTip) * 30 * lift - Vector3.new(0, 38 * lift, 0)
		force += Vector3.new(
			math.noise(t * 17, 3) * 60,
			math.noise(t * 19, 9) * 70,
			math.noise(t * 16, 21) * 60
		) * strain
		self.speed += (force - self.speed * 5) * h
		self.pos += self.speed * h
		local away = flat(self.pos - surface)
		if away.Magnitude > ROAM then
			self.pos -= away - away.Unit * ROAM
			self.speed -= away.Unit * math.max(0, self.speed:Dot(away.Unit)) * 1.5
		end
		local rock = Vector3.new(math.sin(t * 2.3) * 0.13, 1, math.sin(t * 1.9) * 0.15)
		self.tilt.step((rock + toTip * 1.6 * lift).Unit, 120, 6, h)
	end

	local function line(h: number, tip: Vector3)
		rope += (ROPE - rope) * (1 - math.exp(-7 * h))
		local before = self.pos
		self.speed += (GRAVITY - self.speed * 0.9) * h
		-- Высоко не залетает: иначе перемахнул бы через удочку и ушёл за верх экрана.
		local high = (before.Y - tip.Y) / rope + 0.45
		if high > 0 then
			self.speed -= Vector3.new(0, 150 * high * h, 0)
			self.speed *= math.exp(-9 * math.min(high, 1) * h)
		end
		-- Груз тяжёлый, леска всегда натянута: точка остаётся на её длине, это маятник.
		local away = before + self.speed * h - tip
		local out = if away.Magnitude > 0.05 then away.Unit else -Vector3.yAxis
		self.pos = tip + out * rope
		self.speed = (self.pos - before) / h
		if self.speed.Magnitude > FAST then
			self.speed = self.speed.Unit * FAST
		end
		-- Верхом к удочке, но с опозданием: на махе заваливается, вверх дном не встаёт.
		local up = Vector3.new(-out.X, math.max(0.4, -out.Y), -out.Z).Unit
		self.tilt.step(up, 150, 9, h)
	end

	self = {
		mode = "fly",
		pos = at,
		speed = Vector3.zero,
		tilt = LurePhysics.sway(),
		yaw = 0,
		whirl = 0,
		tug = function(tip: Vector3)
			if self.mode ~= "water" then
				return
			end
			local side = flat(tip - self.pos)
			self.speed += Vector3.new(rng:NextNumber(-3, 3), -6, rng:NextNumber(-3, 3))
			if side.Magnitude > 0.1 then
				self.speed += side.Unit * 7
			end
			self.whirl += rng:NextNumber(-5, 5)
		end,
		launch = function(tip: Vector3)
			self.mode = "line"
			local out = tip - self.pos
			rope = math.max(0.6, out.Magnitude) -- дальше плавно до ROPE
			-- Каждый раз по-своему: то влево, то вправо.
			local across = flat(out):Cross(Vector3.yAxis)
			local turn = if rng:NextNumber() < 0.5 then -1 else 1
			self.speed = Vector3.new(0, 10, 0)
			if across.Magnitude > 0.1 then
				self.speed += across.Unit * turn * rng:NextNumber(6, 10)
			end
			self.whirl = turn * rng:NextNumber(9, 14)
			self.tilt.speed += Vector3.new(rng:NextNumber(-4, 4), 0, rng:NextNumber(-4, 4))
		end,
		cast = function(goal: Vector3, seconds: number)
			self.mode = "fly"
			flown, lasts = 0, seconds
			-- Скорость, с которой он упадёт ровно в воду через seconds.
			self.speed = (goal - self.pos) / seconds - GRAVITY * seconds / 2
			self.whirl += (if self.whirl < 0 then -1 else 1) * rng:NextNumber(3, 7)
		end,
		step = function(
			dt: number,
			tip: Vector3,
			surface: Vector3,
			lift: number,
			strain: number
		): boolean
			local landed = false
			local left = math.min(dt, 0.1)
			while left > 1e-4 do
				local h = math.min(left, STEP)
				left -= h
				if self.mode == "water" then
					water(h, tip, surface, lift, strain)
				elseif self.mode == "line" then
					line(h, tip)
				else
					flown += h
					self.pos += self.speed * h + GRAVITY * h * h / 2
					self.speed += GRAVITY * h
					-- Летит когтями вниз и чуть вперёд: верх отстаёт.
					self.tilt.step((Vector3.yAxis - flat(self.speed) * 0.05).Unit, 110, 8, h)
					if (self.speed.Y < 0 and self.pos.Y <= surface.Y) or flown > lasts + 0.3 then
						self.mode = "water"
						self.speed *= Vector3.new(0.15, 0.32, 0.15)
						self.whirl *= 0.4
						landed = true
					end
				end
				-- Леска скручивается и раскручивает его обратно лицом к игроку.
				self.whirl += (-math.sin(self.yaw) * 14 - self.whirl * 1.8) * h
				self.yaw += self.whirl * h
			end
			return landed
		end,
		frame = function(face: Vector3): CFrame
			local up = self.tilt.up
			local ahead = face - up * face:Dot(up)
			local look = if ahead.Magnitude > 0.05 then ahead.Unit else up:Cross(Vector3.xAxis)
			return CFrame.lookAlong(self.pos, look, up) * CFrame.Angles(0, self.yaw, 0)
		end,
		slack = function(): number
			return if self.mode == "fly" then 1.6 else 0
		end,
	}
	return self
end

return LurePhysics
