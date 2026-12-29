--!strict
-- Движение декора моря, только на клиенте и только рядом с камерой. Теги ставит сервер
-- (Game/SeaProps):
--   SeaBob — качается на месте. Атрибуты Amp, Phase и Tilt — доля наклона: большие суда
--     почти не кренятся;
--   SeaRoute — ходит по овалу: Center, Wide, Deep, Speed, Lift, Bank, Pitch, Wake;
--   SkyFlight — пролетает по прямой From → To раз в Period секунд, со сдвигом Offset, по часам сервера:
--     у всех игроков одинаково. Между пролётами спрятана;
--   SkyTow — баннер внутри SkyFlight: висит на крюке Hook и покачивается;
--   SeaSpin — винт внутри модели, атрибуты Axis и Speed (радиан в секунду);
--   SeaBlink — огонь, который вспыхивает раз в PERIOD секунд.
-- Списки собираются один раз и обновляются по сигналам тегов, в кадре поиска нет.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Ui = require(script.Parent.Parent.Ui)

local SeaProps = {}

local RANGE = 700
local NEAR = 240 -- дальше качаем через кадр: разницы не видно
local WAKE_RANGE = 330
local PERIOD, FLASH = 1.4, 0.16
local AWAY = CFrame.new(0, 5000, 0) -- здесь ждут своего пролёта

type Bob = { model: Model, base: CFrame, amp: number, phase: number, lean: number }
type Flight = {
	model: Model,
	from: Vector3,
	way: Vector3, -- направление, длина 1
	long: number,
	speed: number,
	offset: number,
	period: number,
	sway: number,
	hidden: boolean,
}
type Tow = { model: Model, hook: CFrame }
type Route = {
	model: Model,
	center: Vector3,
	wide: number,
	deep: number,
	speed: number,
	lift: number,
	bank: number,
	pitch: number,
	a: number, -- место на овале, радиан
	tilt: number, -- сглаженный крен
	yaw: number,
	foam: { ParticleEmitter },
}
type Spin = {
	model: Model,
	parent: Model,
	offset: CFrame,
	axis: Vector3,
	speed: number,
	turn: number,
}
type Blink = { part: BasePart, phase: number, lit: boolean }

local function num(inst: Instance, name: string, default: number): number
	local value = inst:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

-- Следит за тегом: add на каждую вещь, что уже есть и что появится; drop — когда исчезла.
local function watch(tag: string, add: (Instance) -> (), drop: (Instance) -> ())
	for _, inst in CollectionService:GetTagged(tag) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(tag):Connect(drop)
end

local function forget(list: { any }, key: string): (Instance) -> ()
	return function(inst: Instance)
		for i = #list, 1, -1 do
			if list[i][key] == inst then
				table.remove(list, i)
			end
		end
	end
end

-- Пена за кормой: клубы ложатся плашмя на воду и расплываются. Вторая — брызги от винта.
local function wake(model: Model, stern: number): { ParticleEmitter }
	local big = stern > 10
	local part = Ui.new("Part", {
		Name = "Wake",
		Size = Vector3.new(if big then 9 else 1.6, 0.1, if big then 6 else 1),
		CFrame = model:GetPivot() * CFrame.new(0, 0.15, stern),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	local foam = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(244, 252, 255)),
		LightInfluence = 0.8,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.02),
		Lifetime = NumberRange.new(1.6, 2.6),
		Rotation = NumberRange.new(0, 360),
		Rate = if big then 9 else 16,
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if big then 5 else 1.4),
			NumberSequenceKeypoint.new(1, if big then 12 else 5),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.25),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Enabled = false,
		Parent = part,
	})
	if big then
		return { foam }
	end
	local spray = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Color = ColorSequence.new(Color3.fromRGB(236, 250, 255)),
		EmissionDirection = Enum.NormalId.Back,
		SpreadAngle = Vector2.new(24, 14),
		Speed = NumberRange.new(5, 10),
		Acceleration = Vector3.new(0, -26, 0),
		Lifetime = NumberRange.new(0.35, 0.6),
		Rate = 14,
		Size = NumberSequence.new(0.9, 0.2),
		Transparency = NumberSequence.new(0.25, 1),
		Enabled = false,
		Parent = part,
	})
	return { foam, spray }
end

-- Точка овала и касательная к нему.
local function onRoute(r: Route, a: number): (Vector3, Vector3)
	local at = r.center
		+ Vector3.new(math.cos(a) * r.wide, math.sin(a * 2) * r.lift, math.sin(a) * r.deep)
	local slope =
		Vector3.new(-math.sin(a) * r.wide, math.cos(a * 2) * 2 * r.lift, math.cos(a) * r.deep)
	return at, slope
end

function SeaProps.start()
	local bobs: { Bob } = {}
	local routes: { Route } = {}
	local flights: { Flight } = {}
	local tows: { Tow } = {}
	local spins: { Spin } = {}
	local blinks: { Blink } = {}

	watch("SeaBob", function(inst)
		if inst:IsA("Model") then
			table.insert(bobs, {
				model = inst,
				base = inst:GetPivot(),
				amp = num(inst, "Amp", 0.3),
				phase = num(inst, "Phase", 0),
				lean = num(inst, "Tilt", 1),
			})
		end
	end, forget(bobs, "model"))
	watch("SeaRoute", function(inst)
		local center = inst:GetAttribute("Center")
		if not inst:IsA("Model") or typeof(center) ~= "Vector3" then
			return
		end
		local stern = num(inst, "Wake", 0)
		local foam: { ParticleEmitter } = if stern > 0 then wake(inst, stern) else {}
		local route: Route = {
			model = inst,
			center = center,
			wide = num(inst, "Wide", 30),
			deep = num(inst, "Deep", 30),
			speed = num(inst, "Speed", 10),
			lift = num(inst, "Lift", 0),
			bank = num(inst, "Bank", 0),
			pitch = num(inst, "Pitch", 0),
			a = num(inst, "Phase", #routes * 1.7),
			tilt = 0,
			yaw = 0,
			foam = foam,
		}
		table.insert(routes, route)
	end, forget(routes, "model"))
	watch("SkyFlight", function(inst)
		local from, to = inst:GetAttribute("From"), inst:GetAttribute("To")
		if not inst:IsA("Model") or typeof(from) ~= "Vector3" or typeof(to) ~= "Vector3" then
			return
		end
		table.insert(flights, {
			model = inst,
			from = from,
			way = (to - from).Unit,
			long = (to - from).Magnitude,
			speed = num(inst, "Speed", 40),
			offset = num(inst, "Offset", 0),
			period = num(inst, "Period", 180),
			sway = num(inst, "Sway", 1),
			hidden = false,
		})
	end, forget(flights, "model"))
	watch("SkyTow", function(inst)
		local hook = inst:GetAttribute("Hook")
		if inst:IsA("Model") and typeof(hook) == "CFrame" then
			table.insert(tows, { model = inst, hook = hook })
		end
	end, forget(tows, "model"))
	watch("SeaSpin", function(inst)
		local parent = inst.Parent
		if inst:IsA("Model") and parent and parent:IsA("Model") then
			local axis = inst:GetAttribute("Axis")
			table.insert(spins, {
				model = inst,
				parent = parent,
				offset = parent:GetPivot():ToObjectSpace(inst:GetPivot()),
				axis = if axis == "X"
					then Vector3.xAxis
					elseif axis == "Z" then Vector3.zAxis
					else Vector3.yAxis,
				speed = num(inst, "Speed", 10),
				turn = 0,
			})
		end
	end, forget(spins, "model"))
	watch("SeaBlink", function(inst)
		if inst:IsA("BasePart") then
			table.insert(blinks, { part = inst, phase = num(inst, "Phase", 0), lit = true })
		end
	end, forget(blinks, "part"))

	local odd = 0
	RunService.RenderStepped:Connect(function(step)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local dt = math.min(step, 0.1)
		local eye = camera.CFrame.Position
		local t = os.clock()
		odd = 1 - odd

		for i, bob in bobs do
			local far = (bob.base.Position - eye).Magnitude
			if far > RANGE or (far > NEAR and i % 2 == odd) then
				continue
			end
			local wave = t * 1.4 + bob.phase
			bob.model:PivotTo(
				bob.base
					* CFrame.new(0, math.sin(wave) * bob.amp, 0)
					* CFrame.Angles(
						math.sin(wave * 0.8) * 0.04 * bob.lean,
						0,
						math.cos(wave * 0.7) * 0.05 * bob.lean
					)
			)
		end

		for _, r in routes do
			local _, before = onRoute(r, r.a)
			r.a += r.speed * dt / math.max(1, before.Magnitude)
			local at, slope = onRoute(r, r.a)
			local way = if r.speed < 0 then -1 else 1
			local ahead = slope * way
			local yaw = math.atan2(-ahead.X, -ahead.Z)
			local turning = ((yaw - r.yaw + math.pi) % (2 * math.pi) - math.pi)
				/ math.max(dt, 0.001)
			r.yaw = yaw
			-- Крен растёт со скоростью и крутизной поворота; первый кадр и рывки гасит сглаживание.
			local lean = math.clamp(turning, -1.5, 1.5) * math.abs(r.speed) / 34 * r.bank
			r.tilt += (math.clamp(lean, -0.6, 0.6) - r.tilt) * (1 - math.exp(-2.5 * dt))
			local far = (at - eye).Magnitude
			if far > RANGE then
				continue
			end
			local rise = math.atan2(ahead.Y, Vector3.new(ahead.X, 0, ahead.Z).Magnitude)
			-- Лодки прыгают на волне, а воздух держит ровнее.
			local onWater = r.center.Y < 5
			local hop = if onWater
				then math.sin(t * 2.6 + r.a * 9) * 0.22
				else math.sin(t * 0.9 + r.wide) * 0.5
			local rock = if onWater then math.sin(t * 2.1 + r.a * 7) * 0.05 else 0
			r.model:PivotTo(
				CFrame.new(at + Vector3.new(0, hop, 0))
					* CFrame.Angles(0, yaw, 0)
					* CFrame.Angles(rise + r.pitch + rock, 0, 0)
					* CFrame.Angles(0, 0, r.tilt)
			)
			local wet = far < WAKE_RANGE
			for _, foam in r.foam do
				if foam.Enabled ~= wet then
					foam.Enabled = wet
				end
			end
		end

		local now = workspace:GetServerTimeNow()
		for _, f in flights do
			local gone = ((now - f.offset) % f.period) * f.speed
			if gone > f.long then
				if not f.hidden then
					f.hidden = true
					f.model:PivotTo(AWAY)
				end
				continue
			end
			f.hidden = false
			local bob = Vector3.new(0, math.sin(t * 0.7) * 1.2 * f.sway, 0)
			local at = CFrame.lookAlong(f.from + f.way * gone + bob, f.way)
				* CFrame.Angles(
					math.cos(t * 0.7) * 0.02 * f.sway,
					math.sin(t * 0.37) * 0.02 * f.sway,
					math.sin(t * 0.9) * 0.06 * f.sway
				)
			f.model:PivotTo(at)
			for _, tow in tows do
				if tow.model.Parent == f.model then
					-- Полотно запаздывает за самолётом и не повторяет его крен.
					local hook = (at * tow.hook).Position
					tow.model:PivotTo(
						CFrame.lookAlong(hook, f.way)
							* CFrame.Angles(
								math.sin(t * 0.7 - 1.3) * 0.016,
								math.sin(t * 1.1) * 0.02,
								math.sin(t * 1.7) * 0.05
							)
					)
				end
			end
		end

		for _, spin in spins do
			spin.turn = (spin.turn + spin.speed * dt) % (2 * math.pi)
			local base = spin.parent:GetPivot() * spin.offset
			if (base.Position - eye).Magnitude < RANGE then
				spin.model:PivotTo(base * CFrame.fromAxisAngle(spin.axis, spin.turn))
			end
		end

		for _, blink in blinks do
			local lit = (t + blink.phase) % PERIOD < FLASH
			if lit ~= blink.lit then
				blink.lit = lit
				blink.part.Transparency = if lit then 0 else 0.75
			end
		end
	end)
end

return SeaProps
