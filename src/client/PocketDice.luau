--!strict
-- Начало заброса, до тапа (Controllers/Cast; решение владельца от 01.01.2027). Правой рукой рыбак
-- достаёт удочку из-за спины и держит её у бедра, левой вынимает из кармана штанов маленькие кубики
-- удачи. Кубики только оторвались от ладони — и время почти останавливается: появляется полоса,
-- кубики крутятся каждый на своей оси. Тапнул — время идёт дальше: кубики падают в ладонь, рыбак
-- приседает, подпрыгивает и подбрасывает их. Они веером взлетают в небо, на миг виснут, и
-- дальше их ведёт DiceScene. Те же самые кубики: сцена забирает их из dice, когда ready.
-- Тело двигает client/CastPose, удочку вне руки — client/RodBend (loose). У старого R6 стоек нет,
-- кубики появляются у его левого бока.

local CastPose = require(script.Parent.CastPose)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local DiceScene = require(script.Parent.DiceScene)
local RodBend = require(script.Parent.RodBend)
local RodModel = require(game:GetService("ReplicatedStorage").Shared.RodModel)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local PocketDice = {}

-- Секунды от начала. Полоса появляется вместе с замедлением (Slow), маркер побежит в Cast.Ready.
local DRAW, HELD, DIG, SHOW = 0.2, 0.5, 0.38, 0.92
PocketDice.Slow = Config.Cast.Ready - 0.1
local CRAWL = 0.05 -- во сколько раз время медленнее, пока ждём тапа
-- После тапа: присел с кубиками в ладони, мах рукой вверх, взлёт до верхней точки.
local DIP, SWING, RISE = 0.16, 0.1, 0.32
local TWIRL = 3.4 -- радиан в секунду: как быстро кубик над ладонью крутится на своей оси
local SMALL = 0.19 -- сторона кубика в ладони — 2 студа × SMALL

local GLOW = Color3.fromRGB(255, 226, 120)

export type Pocket = {
	dice: { DiceScene.Body }, -- слева направо, в том же порядке, что придёт с сервера
	rate: number, -- с какой скоростью идёт время, 1 — обычная
	focus: Vector3, -- где сейчас кубики
	ready: boolean, -- подброшены и зависли в верхней точке: пора отдавать их DiceScene
	step: (dt: number) -> (),
	toss: () -> (), -- тапнули
	give: () -> (), -- кубики забрала DiceScene
	destroy: () -> (),
}

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Светлая дуга за кончиком, пока удочка вылетает из-за спины.
local function arcOf(double: Model, tier: number): Trail?
	local tip = double:FindFirstChild("RodTip", true)
	if not (tip and tip:IsA("Attachment")) then
		return nil
	end
	local glow = RodModel.palette(tier).glow
	return Ui.new("Trail", {
		Attachment0 = tip,
		Attachment1 = Ui.new("Attachment", {
			Position = tip.Position + Vector3.new(0, 0, 0.7),
			Parent = tip.Parent,
		}),
		Lifetime = 0.28,
		LightEmission = 0.8,
		LightInfluence = 0,
		Color = ColorSequence.new(glow:Lerp(Ui.WHITE, 0.6), glow),
		Transparency = NumberSequence.new(0.25, 1),
		WidthScale = NumberSequence.new(1, 0.2),
		Enabled = false,
		Parent = tip.Parent,
	})
end

-- double — двойник, rod — его гнущаяся удочка, slot — где она за спиной; kinds — какие кубики в
-- кармане; sky — куда они полетят.
function PocketDice.new(
	stage: {
		body: CastPose.State,
		double: Model,
		rod: RodBend.Rod?,
		tier: number,
		kinds: { string },
		slot: () -> CFrame,
		sky: Vector3,
		act: (name: string) -> (),
		whoosh: () -> (), -- удочка вылетела
		rattle: () -> (), -- кубики показались
		slowed: () -> (), -- время остановилось
		released: () -> (), -- кубики сорвались с ладони
	}
): Pocket
	local double, rod = stage.double, stage.rod
	local root = double:FindFirstChild("HumanoidRootPart") :: BasePart
	local hand = double:FindFirstChild("LeftHand")
	local arc = if rod then arcOf(double, stage.tier) else nil
	local rng = Random.new()
	local n = #stage.kinds
	local side = SMALL * (if n > 3 then 0.85 else 1)

	local dice: { DiceScene.Body } = {}
	local seats: {
		{
			along: number,
			across: number,
			high: number,
			axis: Vector3, -- вокруг чего кувыркается в полёте
			lean: CFrame, -- наклон оси, на которой крутится над ладонью
			twirl: number, -- и на сколько уже повернулся
		}
	} =
		{}
	-- Светлый контур: маленькие кубики должны читаться на любой одежде.
	local outline: Highlight? = nil
	local function pour()
		local model = Ui.new("Model", { Name = "PocketDice", Parent = workspace })
		outline = Ui.new("Highlight", {
			FillTransparency = 1,
			OutlineColor = Ui.WHITE,
			OutlineTransparency = 0.1,
			DepthMode = Enum.HighlightDepthMode.Occluded,
			Parent = model,
		})
		-- Кубики потом убирает DiceScene: с последним уходит и модель.
		model.ChildRemoved:Connect(function()
			if #model:GetChildren() == 0 then
				task.defer(model.Destroy, model)
			end
		end)
		for i, kind in stage.kinds do
			local body = DiceScene.die(model, kind)
			body.trail.Enabled = false
			body.sparks.Enabled = false
			body.light.Enabled = false
			dice[i] = body
		end
	end
	-- Лежат на ладони в два ряда.
	local rows = if n > 2 then 2 else 1
	for i = 1, n do
		local row = (i - 1) % rows
		local inRow = math.ceil((n - row) / rows)
		local column = (i - 1) // rows
		seats[i] = {
			along = (row - (rows - 1) / 2) * side * 2.5,
			across = (column - (inRow - 1) / 2) * side * 2.65,
			-- Дальний ряд взлетает выше: в воздухе видны все.
			high = (if row == 1 then 1.35 else 0.55) + rng:NextNumber(0, 0.15),
			axis = (rng:NextUnitVector() + Vector3.xAxis * 1.2).Unit,
			lean = CFrame.Angles(0.34, 0, if i % 2 == 0 then 0.26 else -0.26),
			twirl = rng:NextNumber(0, 6),
		}
	end

	-- Середина ладони, куда она смотрит и куда идут пальцы (BodyRig.palm).
	local function palm(): (Vector3, Vector3, Vector3)
		if hand and hand:IsA("BasePart") then
			local at = hand.CFrame
			return at * Vector3.new(hand.Size.X * 0.42, -hand.Size.Y * 0.12, 0),
				at.XVector,
				-at.YVector
		end
		return root.CFrame * Vector3.new(-1.5, 0.3, -1.4), Vector3.yAxis, root.CFrame.LookVector
	end

	local age, real = 0, 0 -- время сцены и настоящее
	local phase = ""
	local slowed, thrown, given = false, false, false
	local slowAt, tossAt, flown = 0, 0, 0
	local released = false
	local float, pace = 0, TWIRL -- насколько кубики оторвались от ладони; как быстро крутятся
	local from: { CFrame } = {}
	local start = CFrame.identity

	local self: Pocket
	local function enter(name: string)
		if phase == name then
			return
		end
		phase = name
		stage.act(name)
	end

	self = {
		dice = dice,
		rate = 1,
		focus = root.Position,
		ready = false,
		step = function(dt: number)
			real += dt
			local goal = if slowed and not thrown then CRAWL else 1
			self.rate += (goal - self.rate) * (1 - math.exp(-(if thrown then 40 else 16) * dt))
			age += dt * self.rate

			-- Рыбак.
			if not thrown then
				if age < DRAW then
					enter("reach")
				elseif age < DIG then
					enter("bear")
				elseif age < SHOW then
					enter("dig")
				elseif not slowed then
					enter("show")
				end
				if real >= PocketDice.Slow and not slowed then
					slowed, slowAt = true, real
					enter("lift")
					stage.slowed()
				end
			elseif real - tossAt >= DIP and not released then
				enter("heave")
			end

			-- Удочка: из-за спины дугой сбоку от плеча, чтобы не пройти сквозь тело.
			if rod and hand then
				if age < DRAW then
					start = stage.slot()
					rod.loose = start
				elseif age < HELD then
					if arc and not arc.Enabled then
						arc.Enabled = true
						stage.whoosh()
					end
					local u = (age - DRAW) / (HELD - DRAW)
					local out = root.CFrame.RightVector * 1.5 + Vector3.new(0, 0.5, 0)
					rod.loose = start:Lerp(rod.held(), smooth(u)) + out * math.sin(u * math.pi)
				elseif rod.loose then
					rod.loose = nil
					rod.kick(7)
					CastPose.thud(stage.body, 0.35)
					if arc then
						arc.Enabled = false
					end
				end
			end

			-- Кубики.
			if given or age < SHOW then
				self.focus = palm()
				return
			end
			if #dice == 0 then
				pour()
				stage.rattle()
			end
			local sum = Vector3.zero
			local at, up, fingers = palm()
			if thrown and not released and real - tossAt >= DIP + SWING then
				-- Ладонь наверху: кубики срываются, рука летит дальше, пальцы раскрыты.
				released = true
				enter("fling")
				for i, body in dice do
					from[i] = body.at
					body.trail.Enabled = true
					body.sparks.Enabled = true
					body.light.Enabled = true
				end
				Sprites.ring(at + up * 0.3, up, 3.6, GLOW, 0.35)
				Sprites.pop(CFrame.new(at), Vector3.one * 0.2, "glint", 14, { GLOW }, {
					Lifetime = NumberRange.new(0.25, 0.5),
					Speed = NumberRange.new(4, 9),
					Drag = 4,
					SpreadAngle = Vector2.new(70, 70),
					EmissionDirection = Enum.NormalId.Top,
					Size = Sprites.swell(0.35),
				})
				stage.released()
			end
			if released then
				flown += dt
				for i, body in dice do
					local seat = seats[i]
					-- Взлетают по одному, как брошенный камень: быстро, потом всё медленнее.
					local u = math.clamp((flown - (i - 1) * 0.02) / RISE, 0, 1)
					local top = stage.sky
						+ Vector3.new(
							-(i - (n + 1) / 2) * 0.95,
							0.65 + 0.4 * (seat.high - 0.9),
							-2.1
						)
					local began = from[i].Position
					local spot = Vector3.new(
						began.X + (top.X - began.X) * u,
						began.Y + (top.Y - began.Y) * (1 - (1 - u) ^ 2),
						began.Z + (top.Z - began.Z) * u
					)
					local rest = math.max(0, flown - RISE)
					spot -= Vector3.new(0, 0.5 * math.min(rest, 0.4) ^ 2, 0)
					local spin = CFrame.fromAxisAngle(seat.axis, flown * (15 + i))
					body.place(CFrame.new(spot) * spin * from[i].Rotation, side + (0.36 - side) * u)
					sum += spot
				end
				self.ready = flown >= RISE
			else
				local across = up:Cross(fingers)
				local shown = smooth((age - SHOW) / 0.09)
				-- Оторвались от ладони и крутятся над ней; после тапа падают обратно и ждут маха.
				local wait = if slowed then real - slowAt else 0
				float += ((if slowed and not thrown then 1 else 0) - float) * (1 - math.exp(
					-(if thrown then 22 else 2.2) * dt
				))
				pace += ((if thrown then 0 else TWIRL) - pace) * (1 - math.exp(-14 * dt))
				for i, body in dice do
					local seat = seats[i]
					seat.twirl += pace * (1 + 0.12 * (i % 3)) * dt
					local spot = at
						+ up * (side + 0.03)
						+ fingers * seat.along * (1 + 0.25 * float)
						+ across * seat.across * (1 + 0.25 * float)
						+ Vector3.new(
							0,
							(0.5 * seat.high + 0.05 * math.sin(wait * 2.1 + i * 1.9)) * float,
							0
						)
					local flat = CFrame.fromMatrix(Vector3.zero, across, up)
					local lean = CFrame.new():Lerp(seat.lean, float)
					body.place(
						CFrame.new(spot) * lean * flat * CFrame.Angles(0, seat.twirl, 0),
						math.max(0.02, side * shown)
					)
					sum += spot
				end
			end
			for i, body in dice do
				DiceScene.shine(body, real, i)
			end
			self.focus = if n > 0 then sum / n else palm()
		end,
		toss = function()
			if thrown then
				return
			end
			thrown, tossAt = true, real
			enter("dip")
			if outline then
				outline:Destroy()
				outline = nil
			end
		end,
		give = function()
			given = true
		end,
		destroy = function()
			if rod then
				rod.loose = nil
			end
			if arc then
				arc:Destroy()
				arc = nil
			end
			if not given then
				given = true
				for _, body in dice do
					body.destroy()
				end
				table.clear(dice)
			end
			if outline then
				outline:Destroy()
				outline = nil
			end
		end,
	}
	self.step(0)
	return self
end

return PocketDice
