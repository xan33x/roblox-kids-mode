--!strict
-- Гнущаяся удочка для катсцены: детали удилища (Shared/RodModel) встают вдоль дуги,
-- а пружина даёт дрожь после рывка. Работает на двойнике, настоящую удочку не трогает.

local RodModel = require(game:GetService("ReplicatedStorage").Shared.RodModel)

local RodBend = {}

local FROM, LENGTH = 1.15, 5.17 -- где начинается гибкая часть и её длина (см. RodModel)
local STEPS = 14
local STIFF, DAMP = 190, 15 -- пружина: жёсткость и трение

type Piece = { weld: Weld, s: number, at: CFrame }
export type Rod = {
	aim: Vector3?, -- куда смотрит удочка в мире; nil — как лежит в руке
	follow: number, -- как быстро поворачивается к aim, в секунду
	direction: Vector3?, -- куда повернулась на самом деле
	loose: CFrame?, -- удочка не в руке, а здесь (рукоять, −Z к кончику): client/PocketDice
	held: () -> CFrame, -- где она была бы в кулаке
	tuck: number, -- 0 — лежит на пальцах, 1 — глубоко в кулаке: держит одна рука
	goal: number, -- к какому изгибу тянется, радиан на кончике; + вниз, к воде
	kick: (power: number) -> (),
	step: (dt: number) -> (),
}

-- rod — модель удочки в руке; её WeldConstraint заменяются обычными Weld, которые можно двигать.
function RodBend.new(rod: Instance?): Rod?
	if not (rod and rod:IsA("Model")) then
		return nil
	end
	local origin = rod:GetPivot()
	local hand: BasePart? = nil
	for _, inst in rod:GetDescendants() do
		if inst:IsA("WeldConstraint") and inst.Part0 then
			hand = inst.Part0
			break
		end
	end
	if not hand then
		return nil
	end
	local palm: BasePart = hand
	-- Место в кулаке не измеряем, а берём готовое: у только что сделанного двойника рука уже встала в
	-- другую позу, а удочка ещё нет, и измеренный сдвиг остался бы на всю сцену.
	local base = RodModel.grip(palm)
	local pieces: { Piece } = {}
	for _, part in rod:GetChildren() do
		if not part:IsA("BasePart") then
			continue
		end
		local at = origin:ToObjectSpace(part.CFrame)
		for _, old in part:GetChildren() do
			if old:IsA("WeldConstraint") then
				old:Destroy()
			end
		end
		local weld = Instance.new("Weld")
		weld.Part0 = palm
		weld.Part1 = part
		weld.C0 = base * at
		weld.Parent = part
		local s = (-at.Z - FROM) / LENGTH
		-- s < 0 — жёсткая часть: рукоять и катушка. У гибкой запоминаем место поперёк удочки,
		-- без её собственного Z: его даст дуга.
		local soft = s > 0.001 -- навершие чуть дальше кончика: до 1,3
		table.insert(pieces, {
			weld = weld,
			s = if soft then math.min(s, 1.3) else -1,
			at = if soft then CFrame.new(0, 0, -at.Z) * at else at,
		})
	end

	local self: Rod = {
		aim = nil :: Vector3?,
		follow = 9,
		direction = nil :: Vector3?,
		loose = nil :: CFrame?,
		held = function(): CFrame
			return CFrame.identity
		end,
		tuck = 0,
		goal = 0,
		kick = function(_: number) end,
		step = function(_: number) end,
	}
	local bend, speed = 0, 0
	local curve: { CFrame } = {}
	local pointing: Vector3? = nil

	local function place()
		-- Дуга: чем ближе к кончику, тем сильнее угол.
		local pos = Vector3.new(0, 0, -FROM)
		local angle = 0
		curve[1] = CFrame.new(pos)
		for i = 1, STEPS do
			local s = i / STEPS
			angle = -bend * s ^ 1.7
			local turn = CFrame.Angles(angle, 0, 0)
			pos += turn.LookVector * (LENGTH / STEPS)
			curve[i + 1] = CFrame.new(pos) * turn
		end
		local frameBase = palm.CFrame:Inverse() * (self.loose or self.held())
		for _, piece in pieces do
			if piece.s < 0 then
				piece.weld.C0 = frameBase * piece.at
				continue
			end
			local x = piece.s * STEPS
			local i = math.clamp(math.floor(x) + 1, 1, STEPS)
			local frame = curve[i]:Lerp(curve[i + 1], x - (i - 1))
			piece.weld.C0 = frameBase * frame * piece.at
		end
	end

	self.held = function(): CFrame
		local fist = palm.CFrame * (base + (RodModel.fist(palm) - base.Position) * self.tuck)
		return if pointing then CFrame.lookAlong(fist.Position, pointing) else fist
	end
	self.kick = function(power: number)
		speed += power
	end
	self.step = function(dt: number)
		-- Мелкие шаги: на 20 кадрах в секунду пружина иначе разлетается.
		local left = math.min(dt, 0.1)
		while left > 0 do
			local h = math.min(left, 1 / 120)
			speed += ((self.goal - bend) * STIFF - speed * DAMP) * h
			bend += speed * h
			left -= h
		end
		bend = math.clamp(bend, -1.2, 2.4)
		local aim = self.aim
		if aim then
			local now = pointing or (palm.CFrame * base).LookVector
			pointing = now:Lerp(aim.Unit, 1 - math.exp(-self.follow * dt)).Unit
			self.direction = pointing
		end
		place()
	end
	return self
end

return RodBend
