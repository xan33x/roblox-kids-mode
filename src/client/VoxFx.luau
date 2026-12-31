--!strict
-- Шоу вокруг рыбы (решение владельца от 30.12.2026: вместо крупных кубиков — мелкие и лёгкие).
-- Правило кадра: главная — рыба. За ней мягкое сияние, вокруг пыль её стихии и не больше двух-трёх
-- тонких украшений: кометы с лентами, спираль, лучи, монетки, молнии. Всё маленькое, появляется и
-- тает плавно, цвета — три из палитры рыбы (client/VoxShows).
-- Рисует и двигает только этот клиент; в аквариуме остаются одни частицы (client/FishFx).

local RunService = game:GetService("RunService")

local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)
local VoxShows = require(script.Parent.VoxShows)

local VoxFx = {}

local TAU = math.pi * 2

type Act = VoxShows.Act

function VoxFx.has(id: string): boolean
	return VoxShows.of(id) ~= nil
end

-- Цвета и картинка пыли — для частиц в аквариуме.
function VoxFx.dust(id: string): ({ Color3 }?, string)
	local show = VoxShows.of(id)
	if not show then
		return nil, "mote"
	end
	return show[1].colors, show[1].sprite
end

-- Стихия: крутится ли картинка и какая она по величине рядом с пылинкой.
local SPINS: { [string]: boolean } =
	{ petal = true, leaf = true, flake = true, shard = true, glint = true }
local FLAT: { [string]: boolean } = { petal = true, leaf = true, flake = true }

-- Сцена шоу стоит на месте рыбы и не вертится; всё остальное — точки и источники на ней.
type Stage = { part: BasePart, shell: BasePart, rng: Random, whole: boolean }
type Piece = {
	step: ((t: number, long: number, back: Vector3) -> ())?, -- back — от камеры за рыбу
	size: ((long: number) -> ())?, -- рыба выросла или сжалась
}

local function spot(stage: Stage): Attachment
	return Ui.new("Attachment", { Parent = stage.part })
end

-- Картинка в воздухе, лицом к камере.
local function sticker(
	at: Attachment,
	sprite: string,
	color: Color3,
	clear: number
): (BillboardGui, ImageLabel)
	local gui = Ui.new("BillboardGui", {
		Adornee = at,
		Size = UDim2.fromScale(0.1, 0.1),
		LightInfluence = 0,
		Brightness = 1.2,
		Parent = at,
	})
	local image = Ui.new("ImageLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = Sprites.Id[sprite],
		ImageColor3 = color,
		ImageTransparency = clear,
		Parent = gui,
	})
	return gui, image
end

-- Комета: искра и тонкая лента за ней. Ширину и место задаёт тот, кто её ведёт.
type Comet = { put: (at: Vector3, width: number) -> (), size: (long: number) -> () }
local function comet(stage: Stage, color: Color3, life: number): Comet
	local top, low, head = spot(stage), spot(stage), spot(stage)
	Ui.new("Trail", {
		Attachment0 = top,
		Attachment1 = low,
		Lifetime = life,
		MinLength = 0.02,
		FaceCamera = true,
		LightEmission = 0.35,
		LightInfluence = 0,
		Texture = Sprites.Id.ribbon,
		TextureMode = Enum.TextureMode.Stretch,
		Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.2), color),
		Transparency = Sprites.keys({ { 0, 0.1 }, { 0.5, 0.4 }, { 1, 1 } }),
		WidthScale = Sprites.keys({ { 0, 1 }, { 1, 0.15 } }),
		Parent = stage.part,
	})
	local gui, image = sticker(head, "glint", color:Lerp(Ui.WHITE, 0.6), 0.05)
	local reach = 1
	return {
		put = function(at: Vector3, width: number)
			local half = Vector3.new(0, 0.02 * reach * width, 0)
			top.Position, low.Position, head.Position = at + half, at - half, at
			image.ImageTransparency = 1 - 0.95 * width
			image.Rotation += 2
		end,
		size = function(long: number)
			reach = long
			gui.Size = UDim2.fromScale(long * 0.15, long * 0.15)
		end,
	}
end

local MAKERS: { [string]: (Stage, Act) -> Piece } = {}

-- Пыль стихии: всплывает или падает вокруг рыбы.
function MAKERS.drift(stage: Stage, act: Act): Piece
	local list: { ParticleEmitter } = {}
	local spin = SPINS[act.sprite] == true
	for i, color in act.colors do
		list[i] = Sprites.emitter(stage.shell, act.sprite, {
			Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.35), color),
			LightEmission = if FLAT[act.sprite] then 0.15 else 0.7,
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			EmissionDirection = if (act.speed or 1) > 0
				then Enum.NormalId.Top
				else Enum.NormalId.Bottom,
			SpreadAngle = Vector2.new(24, 24),
			Lifetime = NumberRange.new(1.3, 2.1),
			Rate = act.count / #act.colors * (if stage.whole then 1 else 0.6),
			Rotation = NumberRange.new(0, if spin then 360 else 0),
			RotSpeed = NumberRange.new(if spin then -70 else 0, if spin then 70 else 0),
		})
	end
	return {
		size = function(long: number)
			for _, emitter in list do
				emitter.Size = Sprites.swell(long * (act.size or 0.05))
				emitter.Speed = NumberRange.new(long * 0.1, long * 0.24)
			end
		end,
	}
end

-- Кометы бегут по кругу друг за другом.
function MAKERS.ring(stage: Stage, act: Act): Piece
	local comets: { Comet } = {}
	for i = 1, act.count do
		comets[i] = comet(stage, act.colors[(i - 1) % #act.colors + 1], 0.75)
	end
	local radius, tilt = act.radius or 0.7, act.tilt or 0
	return {
		size = function(long: number)
			for _, item in comets do
				item.size(long)
			end
		end,
		step = function(t: number, long: number)
			for i, item in comets do
				local a = (i / #comets + t * (act.speed or 0.3)) * TAU
				local x = math.cos(a) * radius
				item.put(
					Vector3.new(
						x,
						(act.height or 0) + x * tilt + 0.03 * math.sin(t * 2.4 + i),
						math.sin(a) * radius
					) * long,
					1
				)
			end
		end,
	}
end

-- Ленты вьются вокруг рыбы снизу вверх: внизу рождаются, наверху тают.
function MAKERS.helix(stage: Stage, act: Act): Piece
	local comets: { Comet } = {}
	for i = 1, act.count do
		comets[i] = comet(stage, act.colors[(i - 1) % #act.colors + 1], 0.7)
	end
	return {
		size = function(long: number)
			for _, item in comets do
				item.size(long)
			end
		end,
		step = function(t: number, long: number)
			for i, item in comets do
				local k = (t * (act.speed or 0.4) + i / #comets) % 1
				local a = (k * 1.7 + i / #comets) * TAU
				local r = (act.radius or 0.55) * (0.8 + 0.3 * math.sin(k * math.pi))
				item.put(
					Vector3.new(math.cos(a) * r, (k - 0.5) * (act.height or 1), math.sin(a) * r)
						* long,
					math.sin(k * math.pi)
				)
			end
		end,
	}
end

-- Лучи за рыбой: два слоя медленно кружат навстречу друг другу.
function MAKERS.rays(stage: Stage, act: Act): Piece
	local at = spot(stage)
	local wide, first = sticker(at, "halo", act.colors[1], 0.5)
	local small, second = sticker(at, "halo", act.colors[2], 0.6)
	return {
		size = function(long: number)
			wide.Size = UDim2.fromScale(long * 1.9, long * 1.9)
			small.Size = UDim2.fromScale(long * 1.45, long * 1.45)
		end,
		step = function(t: number, long: number, back: Vector3)
			at.Position = back * long * 0.55
			first.Rotation, second.Rotation = t * 14, -t * 20
			first.ImageTransparency = 0.5 + 0.08 * math.sin(t * 1.8)
		end,
	}
end

-- Монетки и камешки плывут по кругу, каждая в своём ритме.
local function carousel(stage: Stage, act: Act, sprite: string, flips: boolean): Piece
	local items = {}
	for i = 1, act.count do
		local at = spot(stage)
		local color = if flips then Ui.WHITE else act.colors[(i - 1) % #act.colors + 1]
		local gui, image = sticker(at, sprite, color, 0)
		items[i] = {
			at = at,
			gui = gui,
			image = image,
			up = stage.rng:NextNumber(-0.34, 0.38),
			beat = stage.rng:NextNumber(0, TAU),
			share = stage.rng:NextNumber(0.8, 1.2),
		}
	end
	return {
		size = function(long: number)
			for _, item in items do
				local size = long * (act.size or 0.08) * item.share
				item.gui.Size = UDim2.fromScale(size, size)
			end
		end,
		step = function(t: number, long: number)
			for i, item in items do
				local a = (i / #items + t * (act.speed or 0.12)) * TAU
				local r = (act.radius or 0.72) * (0.92 + 0.08 * math.sin(t + item.beat))
				item.at.Position = Vector3.new(
					math.cos(a) * r,
					item.up + 0.05 * math.sin(t * 1.8 + item.beat),
					math.sin(a) * r
				) * long
				if flips then
					item.image.Size =
						UDim2.fromScale(math.max(0.12, math.abs(math.cos(t * 2.2 + item.beat))), 1)
				else
					item.image.Rotation = (t * 40 + item.beat * 57) % 360
				end
			end
		end,
	}
end
function MAKERS.coins(stage: Stage, act: Act): Piece
	return carousel(stage, act, "coin", true)
end
function MAKERS.rocks(stage: Stage, act: Act): Piece
	return carousel(stage, act, "shard", false)
end

-- Короткие молнии по краю рыбы: не чаще двух с половиной в секунду и небольшие, глазам не вредно.
function MAKERS.bolts(stage: Stage, act: Act): Piece
	local list: { ParticleEmitter } = {}
	for i = 1, 2 do
		local color = act.colors[i]
		list[i] = Sprites.emitter(stage.shell, "bolt", {
			Color = ColorSequence.new(color:Lerp(Ui.WHITE, 0.5), color),
			Shape = Enum.ParticleEmitterShape.Sphere,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface,
			Speed = NumberRange.new(0.05),
			Rate = 1.2,
			Lifetime = NumberRange.new(0.32, 0.5),
			Rotation = NumberRange.new(0, 360),
			Transparency = Sprites.keys({ { 0, 1 }, { 0.2, 0 }, { 0.5, 0.2 }, { 1, 1 } }),
		})
	end
	return {
		size = function(long: number)
			for _, emitter in list do
				emitter.Size =
					Sprites.keys({ { 0, long * 0.2 }, { 0.25, long * 0.32 }, { 1, long * 0.34 } })
			end
		end,
	}
end

-- Звуковые волны: тонкие кольца расходятся от рыбы.
function MAKERS.sonar(stage: Stage, act: Act): Piece
	local emitter = Sprites.emitter(stage.part, "ring", {
		Color = ColorSequence.new(act.colors[2]:Lerp(Ui.WHITE, 0.4), act.colors[1]),
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.02),
		Rate = 0.9,
		Lifetime = NumberRange.new(1.7),
		LockedToPart = true,
		Transparency = Sprites.keys({ { 0, 1 }, { 0.2, 0.35 }, { 0.6, 0.65 }, { 1, 1 } }),
	})
	return {
		size = function(long: number)
			emitter.Size = Sprites.keys({ { 0, long * 0.5 }, { 1, long * 2 } })
		end,
	}
end

-- Небольшая тучка над рыбой: мягкие клубы, косой дождик и редкая молния.
function MAKERS.storm(stage: Stage, act: Act): Piece
	local cloud = Sprites.ghost(CFrame.identity, Vector3.one, stage.part)
	local puffs = Sprites.emitter(cloud, "mote", {
		Color = ColorSequence.new(Color3.fromRGB(150, 160, 200), Color3.fromRGB(78, 84, 122)),
		LightEmission = 0.1,
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Speed = NumberRange.new(0.05),
		Rate = 16,
		Lifetime = NumberRange.new(1.4, 2),
		Transparency = Sprites.keys({ { 0, 1 }, { 0.3, 0.35 }, { 0.7, 0.4 }, { 1, 1 } }),
		LockedToPart = true,
	})
	local rain = Sprites.emitter(cloud, "streak", {
		Color = ColorSequence.new(act.colors[1]:Lerp(Ui.WHITE, 0.4)),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		EmissionDirection = Enum.NormalId.Bottom,
		Orientation = Enum.ParticleOrientation.VelocityParallel,
		SpreadAngle = Vector2.zero,
		Rate = 18,
		Lifetime = NumberRange.new(0.5, 0.7),
		Transparency = Sprites.keys({ { 0, 1 }, { 0.2, 0.3 }, { 0.7, 0.4 }, { 1, 1 } }),
	})
	local strike = MAKERS.bolts(stage, act)
	return {
		size = function(long: number)
			cloud.Size = Vector3.new(0.62, 0.08, 0.36) * long
			puffs.Size = Sprites.swell(long * 0.3)
			rain.Size = NumberSequence.new(long * 0.09)
			rain.Speed = NumberRange.new(long * 1.3, long * 1.6)
			if strike.size then
				strike.size(long)
			end
		end,
		step = function(_: number, long: number)
			cloud.CFrame = stage.part.CFrame * CFrame.new(0, (act.height or 0.6) * long, 0)
		end,
	}
end

-- Сияние за рыбой: отделяет её от фона и собирает всё шоу в один цвет.
local function glow(stage: Stage, colors: { Color3 }): Piece
	local at = spot(stage)
	local gui, image = sticker(at, "mote", colors[1], 0.55)
	return {
		size = function(long: number)
			gui.Size = UDim2.fromScale(long * 1.7, long * 1.7)
		end,
		step = function(t: number, long: number, back: Vector3)
			at.Position = back * long * 0.6
			image.ImageTransparency = 0.58 + 0.07 * math.sin(t * 1.6)
		end,
	}
end

-- Чем занять кадр, если у рыбы задумано много: сначала самое особенное.
local ORDER = { "drift", "storm", "helix", "bolts", "coins", "sonar", "rays", "rocks", "ring" }
local function choose(show: { Act }, most: number): { Act }
	local list = table.clone(show)
	table.sort(list, function(a: Act, b: Act)
		local x, y = table.find(ORDER, a.kind) or 99, table.find(ORDER, b.kind) or 99
		return if x == y then (a.rank or 0) < (b.rank or 0) else x < y
	end)
	while #list > most + 1 do
		table.remove(list)
	end
	return list
end

-- Чужих рыб с шоу одновременно не больше NEAR и только рядом: у причала бывает толпа, а шоу двигает
-- этот телефон. Дальше остаются частицы.
local NEAR, SIGHT = 3, 45
local shows: { [Instance]: number } = {} -- папка шоу → расстояние до камеры

local function allowed(place: Instance, away: number, whole: boolean): boolean
	shows[place] = away
	if whole then
		return true
	end
	local closer = 0
	for other, distance in shows do
		if other ~= place and distance < away then
			closer += 1
		end
	end
	return away < SIGHT and closer < NEAR
end

export type Show = { destroy: () -> (), enable: (on: boolean) -> () }

-- power: 1 — кадр улова, всё шоу; меньше — рыба над головой, пыль и одно украшение.
function VoxFx.attach(model: Model, long: number, power: number): Show?
	local id = model:GetAttribute("FishId")
	local show = if typeof(id) == "string" then VoxShows.of(id) else nil
	if not show then
		return nil
	end
	local whole = power >= 1
	local place = Instance.new("Folder")
	place.Name = "VoxShow"
	local stage: Stage = {
		part = Sprites.ghost(CFrame.new(model:GetPivot().Position), Vector3.one * 0.2, place),
		shell = Sprites.ghost(CFrame.new(model:GetPivot().Position), Vector3.one, place),
		rng = Random.new(),
		whole = whole,
	}
	local pieces: { Piece } = {}
	if whole then
		table.insert(pieces, glow(stage, show[1].colors))
	end
	for _, act in choose(show, if not whole then 1 elseif #show > 4 then 3 else 2) do
		table.insert(pieces, MAKERS[act.kind](stage, act))
	end
	place.Parent = workspace
	local scale = model:GetScale()
	local was = 0
	local on = true
	local link: RBXScriptConnection
	local function destroy()
		link:Disconnect()
		shows[place] = nil
		place:Destroy()
	end
	link = RunService.RenderStepped:Connect(function()
		if not model:IsDescendantOf(workspace) then
			destroy()
			return
		end
		local eye = workspace.CurrentCamera.CFrame.Position
		local at = model:GetPivot().Position
		local visible = on and allowed(place, (at - eye).Magnitude, whole)
		local parent = if visible then workspace else nil
		if place.Parent ~= parent then
			place.Parent = parent
		end
		if not visible then
			if not on then
				shows[place] = nil
			end
			return
		end
		local size = long * model:GetScale() / scale
		stage.part.CFrame, stage.shell.CFrame = CFrame.new(at), CFrame.new(at)
		if math.abs(size - was) > was * 0.04 then
			was = size
			stage.shell.Size = Vector3.one * size * 1.05
			for _, piece in pieces do
				if piece.size then
					piece.size(size)
				end
			end
		end
		local way = at - eye
		local back = if way.Magnitude > 0.01 then way.Unit else -Vector3.zAxis
		local t = os.clock()
		for _, piece in pieces do
			if piece.step then
				piece.step(t, size, back)
			end
		end
	end)
	return {
		destroy = destroy,
		enable = function(want: boolean)
			on = want
		end,
	}
end

return VoxFx
