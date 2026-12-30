--!strict
-- Как рыбу держат в двух руках: где она относительно груди и в каких точках её касаются ладони.
-- Где у рыбы брюхо, знает таблица FishBelly: лучом не узнать, у моделей вместо формы коробка.
-- Небольшую несут перед собой, крупную — на поднятых ладонях. Общее для сервера (Systems/Carry) и
-- сцены с яйцом (client/HatchAct): рыба не прыгает, когда сцена кончилась и её взял настоящий игрок.

local FishBelly = require(script.Parent.FishBelly)

local FishHold = {}

export type Hold = {
	at: CFrame, -- точка рыбы (pivot) в системе верхней части туловища
	left: Vector3, -- где ладони, там же
	right: Vector3,
	belly: { left: Vector3, right: Vector3, middle: Vector3 }, -- те же точки в системе рыбы
	over: boolean, -- крупная: ладони подняты над головой
	size: Vector3, -- рамка рыбы, как её держат: ширина, высота, толщина
	arm: number, -- длина руки против обычной
}

local ARM = 2.35 -- от плеча до середины ладони у обычного R15; та же мера в client/HatchPose

-- На какой доле высоты брюхо в этом месте: t — доля длины рыбы от середины. Пусто — берём соседа.
local function height(line: string?, t: number): number
	if not line then
		return 0.12
	end
	local spot = math.clamp(math.round((t / 0.8 + 0.5) * 16), 0, 16)
	for away = 0, 16 do
		for _, i in { spot - away, spot + away } do
			local value = if i >= 0 and i <= 16
				then tonumber(line:sub(2 + i * 2, 3 + i * 2))
				else nil
			if value then
				return value / 100
			end
		end
	end
	return 0.12
end

local function shoulder(torso: BasePart, side: string): Vector3?
	local mark = torso:FindFirstChild(side .. "ShoulderRigAttachment")
	return if mark and mark:IsA("Attachment") then mark.Position else nil
end

-- Длина кости между двумя суставами.
local function span(character: Model, name: string, from: string, to: string): number
	local part = character:FindFirstChild(name)
	local a = part and part:FindFirstChild(from .. "RigAttachment")
	local b = part and part:FindFirstChild(to .. "RigAttachment")
	return if a
			and a:IsA("Attachment")
			and b
			and b:IsA("Attachment")
		then (a.Position - b.Position).Magnitude
		else 0.85
end

-- nil — у персонажа нет скелета R15.
function FishHold.of(model: Model, character: Model): Hold?
	local torso = character:FindFirstChild("UpperTorso")
	if not (torso and torso:IsA("BasePart")) then
		return nil
	end
	local right, left = shoulder(torso, "Right"), shoulder(torso, "Left")
	if not (right and left) then
		return nil
	end
	-- По суставам, а не по размеру деталей: у коренастых фигур кисть достаёт куда ближе.
	local long = span(character, "RightUpperArm", "RightShoulder", "RightElbow")
		+ span(character, "RightLowerArm", "RightElbow", "RightWrist")
	local hand = character:FindFirstChild("RightHand")
	long += if hand and hand:IsA("BasePart") then hand.Size.Y / 2 else 0.35
	local arm = math.clamp(long / ARM, 0.5, 1.8)

	local box, size = model:GetBoundingBox()
	local center = model:GetPivot():PointToObjectSpace(box.Position)
	local id = model:GetAttribute("FishId")
	local line: string? = if typeof(id) == "string" then FishBelly[id] else nil
	-- Длинную держат поперёк себя.
	local along = if line then line:sub(1, 1) == "z" else size.Z > size.X * 1.12
	local width = if along then size.Z else size.X
	local spread = math.clamp(width * 0.2, 0.4 * arm, 0.92 * arm)
	local function belly(shift: number): Vector3
		local y = center.Y + size.Y * (math.min(height(line, shift / width), 0.5) - 0.5)
		return if along
			then Vector3.new(center.X, y, center.Z + shift)
			else Vector3.new(center.X + shift, y, center.Z)
	end
	-- Ладонь ищет себе место у брюха, а не под плавником: рядом с обычным, но на обычной высоте.
	local levels = {}
	for i = -6, 6 do
		table.insert(levels, belly(spread * i / 5).Y)
	end
	table.sort(levels)
	local base = levels[7]
	local function place(side: number): Vector3
		local best, least = belly(side * spread), math.huge
		for i = 0, 10 do
			local far = math.min((0.35 + 0.085 * i) * arm, width * 0.4)
			local at = belly(side * far)
			local cost = math.abs(at.Y - base) + 0.35 * math.abs(far - spread)
			if cost < least then
				best, least = at, cost
			end
		end
		return best
	end
	local one, two, middle = place(-1), place(1), belly(0)

	local thick = if along then size.X else size.Z
	-- Сколько рыбы над ладонями: плавник снизу свисает между рук и не мешает.
	local tall = center.Y + size.Y / 2 - (one.Y + two.Y) / 2
	local over = tall > 5.2 * arm or thick > 4.4 * arm
	-- Высокую несут перед собой, но чуть сбоку и с наклоном: лицо выглядывает из-за неё.
	local lean = if over then 0 else math.clamp((tall / arm - 1.7) / 1.8, 0, 1)
	local chest = (right + left) / 2 + Vector3.new(0.42 * arm * lean, 0, 0)
	-- Ладони не дальше, чем достаёт рука: иначе рыба повисла бы над ними.
	local aside = math.abs(math.abs(right.X - left.X) / 2 - spread) + 0.42 * arm * lean
	local full = (2.25 * arm) ^ 2 - aside * aside
	local out = math.min(torso.Size.Z / 2 + 0.25 + thick / 2, 1.65 * arm)
	local down = math.sqrt(math.max(0.3, full - out * out))
	local palms = if over
		then chest + Vector3.new(0, math.sqrt(math.max(1, full)), -0.12 * arm)
		-- Спина рыбы не выше подбородка: лицо рыбака видно.
		else chest + Vector3.new(
			0,
			math.clamp(0.15 * arm - tall, -down, math.max(-down, -0.9 * arm)),
			-out
		)
	-- Голова рыбы — к правой руке; нос чуть выше хвоста, как на снимке рыбака.
	local turn = if along then CFrame.Angles(0, -math.pi / 2, 0) else CFrame.identity
	local at = CFrame.new(palms)
		* CFrame.Angles(0, 0, if over then 0.04 else 0.1 - 0.24 * lean)
		* turn
		* CFrame.new(-center.X, -(one.Y + two.Y) / 2 - 0.06, -center.Z)
	-- Передний конец (меньший Z или больший X) достаётся правой руке.
	local mine, other = one, two
	if not along then
		mine, other = two, one
	end
	return {
		at = at,
		right = at * mine,
		left = at * other,
		belly = { right = mine, left = other, middle = middle },
		over = over,
		size = Vector3.new(width, size.Y, thick),
		arm = arm,
	}
end

return FishHold
