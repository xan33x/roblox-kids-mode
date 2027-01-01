--!strict
-- Ворота между секциями и биомами погружения (client/DiveScene). Они едут навстречу крючку вместе со
-- скалами, и он их пробивает:
--   секция — венок из частиц биома с тонким светящимся кольцом, медленно кружит;
--   биом — плёнка из бликов воды цвета следующего биома во всю ширину ущелья, как поверхность моря
--   снизу; за ней уже другая вода.
-- На пробое — кольца, залп частиц биома в стороны и такие же по краям экрана.

local DiveMoods = require(script.Parent.DiveMoods)
local ScreenBits = require(script.Parent.ScreenBits)
local ScreenFx = require(script.Parent.ScreenFx)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local DiveGate = {}

local PETALS = 18 -- частиц в венке
local CANVAS = 512

export type Gate = {
	place: (at: Vector3, t: number, near: number) -> (), -- near: 0 — только показались, 1 — у крючка
	burst: (at: Vector3) -> (),
	destroy: () -> (),
}

type Layer = { image: ImageLabel, clear: number, spin: number }

local function face(part: BasePart, side: Enum.NormalId): SurfaceGui
	return Ui.new("SurfaceGui", {
		Face = side,
		SizingMode = Enum.SurfaceGuiSizingMode.FixedSize,
		CanvasSize = Vector2.new(CANVAS, CANVAS),
		LightInfluence = 0,
		Brightness = 1.15,
		Adornee = part,
		Parent = part,
	})
end

function DiveGate.new(parent: Instance, zone: number, section: number, big: boolean): Gate
	local mood, theme = DiveMoods.of(zone, section), DiveMoods.theme(zone)
	local wide = if big then 116 else 40
	-- Собраны заранее, в мире появляются с первым place.
	local plate = Sprites.ghost(CFrame.identity, Vector3.new(wide, 0.05, wide), parent)
	plate.Name = "Gate"
	plate.Parent = nil
	local layers: { Layer } = {}
	local wreaths: { { holder: Frame, spin: number } } = {}
	local clears: { { image: ImageLabel, clear: number } } = {}

	for _, side in { Enum.NormalId.Top, Enum.NormalId.Bottom } do
		local gui = face(plate, side)
		local function layer(
			image: string,
			size: number,
			color: Color3,
			clear: number,
			spin: number,
			tile: number?
		): ImageLabel
			local label = Ui.new("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.5),
				Size = UDim2.fromScale(size, size),
				BackgroundTransparency = 1,
				Image = image,
				ImageColor3 = color,
				ImageTransparency = 1,
				Parent = gui,
			})
			if tile then
				label.ScaleType = Enum.ScaleType.Tile
				label.TileSize = UDim2.fromScale(tile, tile)
				Ui.round(label, UDim.new(0.5, 0))
			end
			table.insert(layers, { image = label, clear = clear, spin = spin })
			return label
		end
		if big then
			-- Плёнка: подложка темнее новой воды — под ней глубже, — и две тонкие сетки бликов.
			layer(Sprites.Id.mote, 2.4, mood.fog:Lerp(mood.deep, 0.6), 0.35, 0)
			layer(Sprites.Id.caustic, 1.3, mood.top, 0.74, 7, 0.24)
			layer(Sprites.Id.caustic, 1.3, mood.accent, 0.84, -11, 0.17)
			layer(Sprites.Id.ring, 0.42, mood.accent, 0.25, 0)
		else
			layer(Sprites.Id.ring, 0.94, mood.accent, 0.15, 0)
			layer(Sprites.Id.ring, 0.66, mood.top, 0.45, 0)
		end
		-- Венок.
		local holder = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(if big then 0.5 else 1, if big then 0.5 else 1),
			BackgroundTransparency = 1,
			Parent = gui,
		})
		table.insert(
			wreaths,
			{ holder = holder, spin = if side == Enum.NormalId.Top then 34 else -34 }
		)
		for i = 1, PETALS do
			local a = i / PETALS * math.pi * 2
			local far = if i % 2 == 0 then 0.4 else 0.445
			local size = if i % 2 == 0 then 0.14 else 0.09
			local image = Ui.new("ImageLabel", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5 + math.cos(a) * far, 0.5 + math.sin(a) * far),
				Size = UDim2.fromScale(size, size),
				Rotation = math.deg(a) + 90 + (if i % 2 == 0 then 24 else -24),
				BackgroundTransparency = 1,
				Image = Sprites.Id[theme.burst],
				ImageColor3 = theme.bits[i % #theme.bits + 1],
				ImageTransparency = 1,
				Parent = holder,
			})
			table.insert(clears, { image = image, clear = 0.05 })
		end
	end

	return {
		place = function(at: Vector3, t: number, near: number)
			plate.CFrame = CFrame.new(at)
			if not plate.Parent then
				plate.Parent = parent
			end
			local shown = math.clamp(near * 1.8, 0, 1)
			for _, layer in layers do
				layer.image.ImageTransparency = 1 - (1 - layer.clear) * shown
				layer.image.Rotation = layer.spin * t
			end
			for _, item in clears do
				item.image.ImageTransparency = 1 - (1 - item.clear) * shown
			end
			for _, wreath in wreaths do
				wreath.holder.Rotation = wreath.spin * t
			end
		end,
		burst = function(at: Vector3)
			DiveGate.burst(at, zone, section, big)
		end,
		destroy = function()
			plate:Destroy()
		end,
	}
end

local layer: Frame? = nil -- частицы у краёв экрана

-- Крючок пробил ворота.
function DiveGate.burst(at: Vector3, zone: number, section: number, big: boolean)
	local mood, theme = DiveMoods.of(zone, section), DiveMoods.theme(zone)
	Sprites.ring(at, Vector3.yAxis, if big then 74 else 46, mood.accent, if big then 0.8 else 0.6)
	if big then
		task.delay(0.1, function()
			Sprites.ring(at, Vector3.yAxis, 50, mood.top, 0.8)
		end)
		-- Ещё одно — лицом к камере: видно, что крючок пробил воду насквозь.
		Sprites.ring(at, workspace.CurrentCamera.CFrame.LookVector, 40, mood.top, 0.6)
	end
	Sprites.pop(
		CFrame.new(at),
		Vector3.new(5, 1, 5),
		theme.burst,
		if big then 54 else 24,
		theme.bits,
		{
			Speed = NumberRange.new(12, if big then 44 else 30),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 2.2,
			Lifetime = NumberRange.new(0.7, 1.5),
			LightEmission = if theme.flat then 0.15 else 0.75,
			Brightness = if theme.flat then 1.2 else 1.8,
			Size = Sprites.swell(if big then 1.9 else 1.35),
			Rotation = NumberRange.new(0, if theme.spin then 360 else 0),
			RotSpeed = NumberRange.new(
				if theme.spin then -200 else 0,
				if theme.spin then 200 else 0
			),
		}
	)
	if not big then
		return
	end
	if not layer or not layer.Parent then
		local gui = Ui.screen("DiveBits", 9)
		gui.IgnoreGuiInset = true
		layer = Ui.new("Frame", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Parent = gui,
		})
	end
	local place = layer :: Frame
	local size = place.AbsoluteSize
	-- С боков кадра: середину, где крючок и подарки, не закрываем.
	for side = 0, 1 do
		ScreenBits.burst(place, Vector2.new(size.X * side, size.Y * 0.6), {
			sprite = theme.burst,
			count = 11,
			colors = theme.bits,
			size = { 44, 110 },
			speed = { 260, 900 },
			life = { 0.7, 1.3 },
			angle = if side == 0 then 50 else 130,
			spread = 55,
			drag = 2.4,
			gravity = 120,
			spin = if theme.spin then 160 else nil,
			area = Vector2.new(20, size.Y * 0.7),
			clear = 0.1,
		})
	end
	if ScreenFx.spaced() then
		ScreenFx.flash(mood.accent, 0.12, 0.5)
	end
end

return DiveGate
