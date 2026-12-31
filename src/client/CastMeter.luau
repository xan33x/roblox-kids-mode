--!strict
-- Полоса броска (Controllers/Cast): шесть зон, шесть стихий (client/BandFx). Рисунок каждой ползёт
-- вверх, соседние зоны мягко перетекают друг в друга, а свечение вокруг полосы принимает цвет той
-- зоны, где сейчас маркер. Справа — что даёт зона: множитель денег и кубик удачи.
-- Тап: чужие зоны гаснут, своя вспыхивает и рассыпается частицами.

local TweenService = game:GetService("TweenService")

local BandFx = require(script.Parent.BandFx)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Ui = require(script.Parent.Ui)

local CastMeter = {}

local BANDS = Config.Cast.Bands
local INK = Color3.fromRGB(14, 20, 38)
local TALL = 380

type Strip = {
	id: string,
	low: number,
	high: number,
	image: ImageLabel,
	tile: number,
	lit: Frame, -- белая вспышка поверх зоны
	dim: Frame, -- тень, когда выиграла другая зона
	pops: { UIScale }, -- плашки награды
	heat: number,
}

export type Meter = {
	frame: Frame,
	reset: () -> (),
	-- mark — высота маркера 0…1, t — секунд с начала
	step: (mark: number, t: number, dt: number) -> (),
	hit: (id: string) -> (),
	spot: () -> Vector2, -- где маркер, в точках экрана
}

function CastMeter.new(parent: Instance): Meter
	local frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(700, 400),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 4,
		Parent = parent,
	})
	Ui.scaled(frame)
	local track = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -244, 0.5, 0),
		Size = UDim2.fromOffset(86, TALL),
		BackgroundColor3 = INK,
		ZIndex = 4,
		Parent = frame,
	})
	Ui.corner(track, 36)
	Ui.new("UIStroke", {
		Thickness = 2,
		Color = Ui.WHITE,
		Transparency = 0.55,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = track,
	})
	local pop = Ui.new("UIScale", { Parent = track })
	-- Мягкое сияние вокруг: цвет зоны под маркером.
	local halo = Ui.fx("glow", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, 220, 1, 240),
		ImageTransparency = 0.35,
		ZIndex = 3,
		Parent = track,
	})
	halo.ScaleType = Enum.ScaleType.Stretch
	local spark = Ui.fx("glow", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(220, 150),
		ImageTransparency = 0.2,
		ZIndex = 3,
		Parent = track,
	})
	spark.ScaleType = Enum.ScaleType.Stretch

	local tube = Ui.new("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -12, 1, -12),
		BackgroundTransparency = 1,
		ZIndex = 4,
		Parent = track,
	})
	Ui.corner(tube, 30)
	local strips: { Strip } = {}
	local low = 0
	local function cover(strip: Instance, color: Color3, z: number): Frame
		return Ui.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = color,
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ZIndex = z,
			Parent = strip,
		})
	end
	for i, band in BANDS do
		local look = BandFx.look(band.id)
		local strip = Ui.new("Frame", {
			Position = UDim2.fromScale(0, 1 - band.to),
			Size = UDim2.fromScale(1, band.to - low),
			BackgroundColor3 = look.color,
			BorderSizePixel = 0,
			ClipsDescendants = true,
			ZIndex = 1,
			Parent = tube,
		})
		-- Рисунок выше зоны на одну плитку: он ползёт вверх и повторяется без шва.
		local image = Ui.new("ImageLabel", {
			Size = UDim2.new(1, 0, 1, look.tile),
			BackgroundTransparency = 1,
			Image = look.image,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(look.tile, look.tile),
			ZIndex = 1,
			Parent = strip,
		})
		if i > 1 then
			-- Перелив на границе: цвет соседей сходится в светлую тонкую черту.
			local under = BandFx.look(BANDS[i - 1].id)
			local blend = Ui.new("Frame", {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.fromScale(0, 1 - low),
				Size = UDim2.new(1, 0, 0, 26),
				BackgroundColor3 = Ui.WHITE,
				BorderSizePixel = 0,
				ZIndex = 2,
				Parent = tube,
			})
			Ui.new("UIGradient", {
				Rotation = 90,
				Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, look.color),
					ColorSequenceKeypoint.new(0.44, look.color),
					ColorSequenceKeypoint.new(0.5, Ui.WHITE),
					ColorSequenceKeypoint.new(0.56, under.color),
					ColorSequenceKeypoint.new(1, under.color),
				}),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.42, 0.25),
					NumberSequenceKeypoint.new(0.5, 0.05),
					NumberSequenceKeypoint.new(0.58, 0.25),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Parent = blend,
			})
		end
		strips[i] = {
			id = band.id,
			low = low,
			high = band.to,
			image = image,
			tile = look.tile,
			lit = cover(strip, Ui.WHITE, 3),
			dim = cover(strip, INK, 4),
			pops = {},
			heat = 0,
		}
		-- Награда зоны: столбик денег и столбик кубиков.
		local middle = 1 - (low + band.to) / 2
		local function reward(icon: string, text: string, x: number, width: number)
			local pill, label = Ui.pill(icon, {
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(1, x, 0.5, (middle - 0.5) * (TALL - 12)),
				Size = UDim2.fromOffset(width, 36),
				ZIndex = 5,
				Parent = track,
			})
			label.Text = text
			label.TextColor3 = look.color:Lerp(Ui.WHITE, 0.25)
			table.insert(strips[i].pops, Ui.new("UIScale", { Parent = pill }))
		end
		if band.cash > 1 then
			reward("cash", string.format("×%.4g", band.cash), 28, 100)
		end
		if band.die then
			reward("die_" .. band.die, "+1", 136, 82)
		end
		low = band.to
	end

	-- Объём трубки: края темнее, слева блик.
	local shade = cover(tube, Color3.new(), 5)
	shade.BackgroundTransparency = 0
	Ui.new("UIGradient", {
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.62),
			NumberSequenceKeypoint.new(0.3, 1),
			NumberSequenceKeypoint.new(0.64, 1),
			NumberSequenceKeypoint.new(1, 0.55),
		}),
		Parent = shade,
	})
	local glass = Ui.new("Frame", {
		Position = UDim2.new(0.13, 0, 0, 16),
		Size = UDim2.new(0.12, 0, 1, -32),
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 6,
		Parent = tube,
	})
	Ui.round(glass, UDim.new(0.5, 0))
	Ui.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0.35, 0.86),
		Parent = glass,
	})

	local marker = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 1),
		-- Тонкая: сразу видно, в какой она зоне.
		Size = UDim2.new(1, 30, 0, 7),
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 7,
		Parent = track,
	})
	Ui.round(marker, UDim.new(0.5, 0))
	Ui.border(marker, INK, 2.5)
	local fish = Ui.icon("fish", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, -20, 0.5, 0),
		Size = UDim2.fromOffset(60, 60),
		Flip = true,
		ZIndex = 8,
		Parent = marker,
	})

	local tint = BandFx.look("soft").color
	local was = 0
	local won: string? = nil

	return {
		frame = frame,
		reset = function()
			won = nil
			for _, strip in strips do
				strip.dim.BackgroundTransparency, strip.lit.BackgroundTransparency = 1, 1
				strip.heat = 0
				for _, scale in strip.pops do
					scale.Scale = 1
				end
			end
			pop.Scale = 1
		end,
		step = function(mark: number, t: number, dt: number)
			local y = 1 - mark
			marker.Position = UDim2.new(0.5, 0, 0.5, (y - 0.5) * (TALL - 12))
			spark.Position = marker.Position
			-- Рыбка кивает по ходу движения.
			local speed = (mark - was) / math.max(dt, 1 / 240)
			was = mark
			fish.Rotation = math.clamp(-speed * 26, -26, 26)
			local ease = 1 - math.exp(-10 * dt)
			for _, strip in strips do
				strip.image.Position = UDim2.fromOffset(0, -(t * 18 % strip.tile))
				local here = mark >= strip.low and (mark < strip.high or strip.high >= 1)
				if here then
					tint = tint:Lerp(BandFx.look(strip.id).color, ease)
				end
				if not won then
					strip.heat += ((if here then 1 else 0) - strip.heat) * ease
					strip.lit.BackgroundTransparency = 1 - 0.2 * strip.heat
					for _, scale in strip.pops do
						scale.Scale = 1 + 0.14 * strip.heat
					end
				end
			end
			halo.ImageColor3, spark.ImageColor3 = tint, tint
			halo.ImageTransparency = 0.42 + 0.1 * math.sin(t * 2.6)
		end,
		hit = function(id: string)
			won = id
			local quick = TweenInfo.new(0.16)
			for _, strip in strips do
				if strip.id == id then
					strip.lit.BackgroundTransparency = 0.1
					TweenService
						:Create(strip.lit, TweenInfo.new(0.55), { BackgroundTransparency = 0.85 })
						:Play()
					for _, scale in strip.pops do
						scale.Scale = 1.5
						TweenService:Create(
							scale,
							TweenInfo.new(0.5, Enum.EasingStyle.Elastic),
							{ Scale = 1.28 }
						):Play()
					end
				else
					TweenService:Create(strip.dim, quick, { BackgroundTransparency = 0.42 }):Play()
					for _, scale in strip.pops do
						TweenService:Create(scale, quick, { Scale = 0.86 }):Play()
					end
				end
			end
			pop.Scale = 1.07
			TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
		end,
		spot = function(): Vector2
			return marker.AbsolutePosition + marker.AbsoluteSize / 2
		end,
	}
end

return CastMeter
