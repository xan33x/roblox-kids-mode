--!strict
-- Частицы на экране: залпы картинок поверх кадра (полоса броска, нырок, границы биомов). Каждая летит,
-- тормозит, падает и тает. Двигает всех один обработчик; разом не больше MOST, лишних не выпускаем.

local RunService = game:GetService("RunService")

local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local ScreenBits = {}

local MOST = 110

-- Все меры — в точках макета (Ui.scale сжимает под экран), углы — в градусах, 0 — вправо, 90 — вверх.
export type Spec = {
	sprite: string,
	count: number,
	colors: { Color3 },
	size: { number }, -- от и до
	speed: { number },
	life: { number },
	angle: number?, -- куда; без него во все стороны
	spread: number?, -- разброс в обе стороны от angle
	gravity: number?, -- минус — всплывает
	drag: number?,
	spin: number?, -- градусов в секунду, не больше
	area: Vector2?, -- вылетают не из точки, а из прямоугольника
	aim: boolean?, -- повёрнуты по полёту
	clear: number?, -- прозрачность в расцвете
	z: number?,
}

type Bit = {
	image: ImageLabel,
	at: Vector2,
	speed: Vector2,
	spec: Spec,
	size: number,
	born: number,
	life: number,
	spin: number,
}
local bits: { Bit } = {}
local link: RBXScriptConnection? = nil

local function between(range: { number }): number
	return range[1] + (range[2] - range[1]) * math.random()
end

local function step(dt: number)
	dt = math.min(dt, 0.05)
	local now = os.clock()
	for i = #bits, 1, -1 do
		local bit = bits[i]
		local k = (now - bit.born) / bit.life
		if k >= 1 or not bit.image.Parent then
			bit.image:Destroy()
			bits[i] = bits[#bits]
			bits[#bits] = nil
			continue
		end
		local spec = bit.spec
		bit.speed = bit.speed * math.exp(-(spec.drag or 2) * dt)
			+ Vector2.new(0, (spec.gravity or 0) * Ui.scale()) * dt
		bit.at += bit.speed * dt
		local grow = math.min(k / 0.16, 1)
		local size = bit.size * (1 - (1 - grow) ^ 3) * (1 - 0.35 * k)
		bit.image.Position = UDim2.fromOffset(bit.at.X, bit.at.Y)
		bit.image.Size = UDim2.fromOffset(size, size)
		local low = spec.clear or 0
		bit.image.ImageTransparency = low + (1 - low) * math.clamp((k - 0.45) / 0.55, 0, 1) ^ 1.5
		if spec.aim then
			bit.image.Rotation = math.deg(math.atan2(bit.speed.Y, bit.speed.X)) + 90
		else
			bit.image.Rotation += bit.spin * dt
		end
	end
	if #bits == 0 and link then
		link:Disconnect()
		link = nil
	end
end

-- at — точка внутри parent, в пикселях.
function ScreenBits.burst(parent: Instance, at: Vector2, spec: Spec)
	local k = Ui.scale()
	for _ = 1, math.min(spec.count, MOST - #bits) do
		local angle = math.rad(
			if spec.angle
				then spec.angle + (math.random() * 2 - 1) * (spec.spread or 20)
				else math.random() * 360
		)
		local size = between(spec.size) * k
		local area = spec.area or Vector2.zero
		local spot = at
			+ Vector2.new((math.random() - 0.5) * area.X, (math.random() - 0.5) * area.Y)
		local image = Ui.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(spot.X, spot.Y),
			Size = UDim2.new(),
			BackgroundTransparency = 1,
			Image = Sprites.Id[spec.sprite],
			ImageColor3 = spec.colors[math.random(#spec.colors)],
			Rotation = if spec.spin then math.random(0, 360) else 0,
			ZIndex = spec.z or 12,
			Parent = parent,
		})
		table.insert(bits, {
			image = image,
			at = spot,
			speed = Vector2.new(math.cos(angle), -math.sin(angle)) * between(spec.speed) * k,
			spec = spec,
			size = size,
			born = os.clock(),
			life = between(spec.life),
			spin = (math.random() * 2 - 1) * (spec.spin or 0),
		})
	end
	if #bits > 0 and not link then
		link = RunService.RenderStepped:Connect(step)
	end
end

function ScreenBits.clear()
	for _, bit in bits do
		bit.image:Destroy()
	end
	table.clear(bits)
end

return ScreenBits
