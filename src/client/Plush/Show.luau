--!strict
-- Всё, что вокруг хинкаля во время трюков: след катаны, фрукты, сок, удар о землю, пыль.
-- Только на экране игрока, без столкновений и без влияния на правила.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Fruits = require(script.Parent.Fruits)
local Hinkal = require(script.Parent.Hinkal)

local SLICE = Hinkal.SLICE
local JUICE = { Apple = "FF4B5C", Banana = "FFE03D", Peach = "FF9A3D", Melon = "FF3D7F" }
local RAINBOW = { "FF4B5C", "FFB02E", "FFE93D", "4BE08A", "3DC8FF", "A76BFF", "FF6BD0" }
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

type Fruit = { parts: { MeshPart }, size: Vector3 }

-- Хвостик повязки оставляет в воздухе красную ленту.
type Ribbon = { side: string, a: Attachment, b: Attachment, trail: Trail }

export type Show = {
	root: BasePart,
	base: Attachment,
	tip: Attachment,
	trail: Trail,
	ribbons: { Ribbon },
	sparkAt: number,
	glint: ParticleEmitter,
	dust: ParticleEmitter,
	ground: Attachment,
	lastTip: Vector3?,
	lastHold: number,
	lastTime: number,
	gesture: string?,
	origin: CFrame?,
	fruits: { Fruit }?,
	folder: Folder?,
}

local Show = {}

local function make(class: string, properties: { [string]: any }): any
	local item = Instance.new(class) :: any
	for key, value in properties do
		if key ~= "Parent" then
			item[key] = value
		end
	end
	item.Parent = properties.Parent
	return item
end

local function fade(from: number): NumberSequence
	return NumberSequence.new(from, 1)
end

function Show.new(root: BasePart): Show
	local base = make("Attachment", { Name = "BladeBase", Parent = root })
	local tip = make("Attachment", { Name = "BladeTip", Parent = root })
	local ground = make("Attachment", { Name = "Ground", Parent = root })
	local ribbons: { Ribbon } = {}
	for _, side in { "L", "R" } do
		local a = make("Attachment", { Name = "Ribbon", Parent = root })
		local b = make("Attachment", { Name = "Ribbon", Parent = root })
		local trail = make("Trail", {
			Attachment0 = a,
			Attachment1 = b,
			Color = ColorSequence.new(Color3.fromHex("FF3B48"), Color3.fromHex("FFB02E")),
			Transparency = fade(0.25),
			LightEmission = 0.4,
			Lifetime = 0.4,
			WidthScale = NumberSequence.new(1, 0.1),
			MinLength = 0.04,
			Enabled = false,
			Parent = root,
		})
		table.insert(ribbons, { side = side, a = a, b = b, trail = trail })
	end
	return {
		root = root,
		base = base,
		tip = tip,
		ground = ground,
		trail = make("Trail", {
			Attachment0 = base,
			Attachment1 = tip,
			Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("FF6B75")),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(1, 1),
			}),
			LightEmission = 0.7,
			LightInfluence = 0.2,
			Lifetime = 0.16,
			MinLength = 0.02,
			Enabled = false,
			Parent = root,
		}),
		glint = make("ParticleEmitter", {
			Texture = SPARK,
			Enabled = false,
			Lifetime = NumberRange.new(0.2, 0.45),
			Speed = NumberRange.new(1, 4),
			SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(0.5, 0),
			LightEmission = 1,
			Parent = tip,
		}),
		dust = make("ParticleEmitter", {
			Texture = SMOKE,
			Enabled = false,
			Color = ColorSequence.new(Color3.fromHex("FFF3DC")),
			Lifetime = NumberRange.new(0.35, 0.7),
			Speed = NumberRange.new(3, 7),
			SpreadAngle = Vector2.new(75, 75),
			Size = NumberSequence.new(0.5, 1.6),
			Transparency = fade(0.55),
			Drag = 4,
			Rotation = NumberRange.new(0, 360),
			Parent = ground,
		}),
		ribbons = ribbons,
		sparkAt = 0,
		lastTip = nil,
		lastHold = 0,
		lastTime = 0,
		gesture = nil,
		origin = nil,
		fruits = nil,
		folder = nil,
	}
end

-- Цвет следа катаны: под сок фрукта, радуга в вихре, обычный — белый с красным.
local function tint(show: Show, color: ColorSequence?)
	show.trail.Color = color
		or ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("FF6B75"))
	show.trail.Lifetime = if color then 0.26 else 0.16
end

local function rainbow(): ColorSequence
	local keys = {}
	for k, hex in RAINBOW do
		keys[k] = ColorSequenceKeypoint.new((k - 1) / (#RAINBOW - 1), Color3.fromHex(hex))
	end
	return ColorSequence.new(keys)
end

-- Убрать фрукты и след: трюк закончился, его прервали или хинкаль далеко.
function Show.clear(show: Show)
	show.trail.Enabled = false
	tint(show, nil)
	for _, ribbon in show.ribbons do
		ribbon.trail.Enabled = false
	end
	show.gesture = nil
	show.origin = nil
	show.fruits = nil
	show.lastTip = nil
	if show.folder then
		show.folder:Destroy()
		show.folder = nil
	end
end

local function takeFruits(show: Show)
	local templates = ReplicatedStorage.Shared:FindFirstChild("Fruits")
	if not templates then
		return
	end
	local folder = make("Folder", { Name = "SlicedFruits", Parent = Workspace })
	local list: { Fruit } = {}
	for i = 1, Fruits.COUNT do
		local template = templates:FindFirstChild(Fruits.at(i, 0).kind)
		if not template or not template:IsA("MeshPart") then
			folder:Destroy()
			return
		end
		local parts = {}
		for side = 1, 2 do
			local part = template:Clone()
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part.Transparency = 1
			part.Parent = folder
			parts[side] = part
		end
		list[i] = { parts = parts, size = template.Size }
	end
	show.folder = folder
	show.fruits = list
end

local function effectPart(properties: { [string]: any }, life: number): BasePart
	local part = make("Part", {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Material = Enum.Material.Neon,
	})
	for key, value in properties do
		part[key] = value
	end
	part.Parent = Workspace
	Debris:AddItem(part, life)
	return part
end

-- Светящаяся деталь, которая за time секунд переходит в goal и исчезает.
local function flash(from: { [string]: any }, goal: { [string]: any }, time: number, wait: number?)
	local part = effectPart(from, time + (wait or 0) + 0.1)
	goal.Transparency = 1
	local info =
		TweenInfo.new(time, Enum.EasingStyle.Quart, Enum.EasingDirection.Out, 0, false, wait or 0)
	TweenService:Create(part, info, goal):Play()
end

-- Разноцветные брызги из одной точки.
local function splash(at: Vector3, colors: { string }, count: number, speed: number, size: number)
	local point = make("Attachment", { Parent = Workspace.Terrain })
	point.WorldPosition = at
	Debris:AddItem(point, 1.6)
	for _, hex in colors do
		local drops = make("ParticleEmitter", {
			Texture = SPARK,
			Enabled = false,
			Color = ColorSequence.new(Color3.fromHex(hex)),
			Lifetime = NumberRange.new(0.4, 1),
			Speed = NumberRange.new(speed * 0.35, speed),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, -20, 0),
			Drag = 2,
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-200, 200),
			Size = NumberSequence.new(size, 0),
			LightEmission = 0.5,
			Parent = point,
		})
		drops:Emit(count)
	end
end

-- Лучи звездой в плоскости X–Y; colors идут по кругу.
local function star(
	at: CFrame,
	colors: { string },
	count: number,
	near: number,
	far: number,
	w: number
)
	for k = 1, count do
		local turn = at * CFrame.Angles(0, 0, (k + 0.3 * (k % 2)) / count * 2 * math.pi)
		local reach = if k % 2 == 0 then far else far * 0.72
		flash({
			Color = Color3.fromHex(colors[(k - 1) % #colors + 1]),
			Size = Vector3.new(w, (far - near) * 0.35, w),
			CFrame = turn * CFrame.new(0, near, 0),
		}, {
			Size = Vector3.new(0.02, (far - near) * 0.6, 0.02),
			CFrame = turn * CFrame.new(0, reach, 0),
		}, 0.42)
	end
end

local function ball(at: Vector3, color: string, from: number, to: number, time: number)
	flash({
		Shape = Enum.PartType.Ball,
		Color = Color3.fromHex(color),
		Transparency = 0.35,
		Size = Vector3.one * from,
		CFrame = CFrame.new(at),
	}, { Size = Vector3.one * to }, time)
end

local function ring(
	floor: CFrame,
	color: string,
	to: number,
	time: number,
	wait: number,
	up: number
)
	flash({
		Shape = Enum.PartType.Cylinder,
		Color = Color3.fromHex(color),
		Transparency = 0.15,
		Size = Vector3.new(0.04, 1, 1),
		CFrame = floor * CFrame.new(0, up, 0) * CFrame.Angles(0, 0, math.pi / 2),
	}, { Size = Vector3.new(0.02, to, to) }, time, wait)
end

local FLAT = CFrame.Angles(-math.pi / 2, 0, 0) -- кладёт звезду на землю

-- Разрез: полоса вдоль клинка, звезда в плоскости удара, вспышка и сок.
local function slash(show: Show, i: number, origin: CFrame)
	local plane = origin * Fruits.plane(i)
	local color = JUICE[Fruits.at(i, 0).kind]
	flash(
		{ Color = Color3.fromHex("FFFDF2"), Size = Vector3.new(0.14, 0.14, 1.6), CFrame = plane },
		{ Size = Vector3.new(0.01, 0.01, 9) },
		0.36
	)
	star(plane * CFrame.Angles(0, math.pi / 2, 0), { color, "FFFFFF" }, 8, 0.7, 2.1, 0.1)
	ball(plane.Position, color, 0.6, 2.6, 0.24)
	splash(plane.Position, { color }, 22, 13, 0.55)
	splash(plane.Position, { RAINBOW[i % 7 + 1], RAINBOW[(i + 3) % 7 + 1] }, 5, 9, 0.4)
	tint(show, ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex(color)))
	show.glint:Emit(5)
end

-- Оттолкнулся: кольцо и короткая звезда на земле.
local function launch(show: Show, origin: CFrame)
	show.dust:Emit(22)
	local floor = origin * CFrame.new(0, 0.06, 0)
	ring(floor, "3DC8FF", 6, 0.45, 0, 0)
	ring(floor, "FFFFFF", 4, 0.35, 0.05, 0.02)
	star(floor * FLAT, { "3DC8FF", "FFE93D" }, 10, 1.2, 3.2, 0.1)
end

-- Застыл над землёй: за спиной вспыхивает радужная звезда.
local function pause(origin: CFrame, middle: Vector3)
	local at = CFrame.new(origin * middle) * origin.Rotation * CFrame.new(0, 0, 1.4)
	star(at, RAINBOW, 21, 2.2, 6.5, 0.16)
	ball(at.Position, "FFE93D", 1.5, 6, 0.4)
	splash(at.Position, RAINBOW, 7, 18, 0.6)
end

-- Удар о землю: волны, радужные лучи, столбы света, купол и фонтан искр.
local function slam(show: Show, origin: CFrame)
	show.dust:Emit(50)
	local floor = origin * CFrame.new(0, 0.06, 0)
	for k, color in { "FF3B48", "FFB02E", "FFE93D", "3DC8FF", "A76BFF" } do
		ring(floor, color, 17 - 2.2 * k, 0.75, 0.05 * (k - 1), 0.02 * k)
	end
	star(floor * CFrame.new(0, 0.12, 0) * FLAT, RAINBOW, 21, 1.5, 8, 0.2)
	ball(floor.Position + Vector3.new(0, 0.6, 0), "FFFFFF", 1, 9, 0.35)
	for k = 1, 14 do
		local turn = floor * CFrame.Angles(0, k / 14 * 2 * math.pi, 0)
		local high = if k % 2 == 0 then 4.6 else 3
		flash({
			Color = Color3.fromHex(RAINBOW[(k - 1) % 7 + 1]),
			Transparency = 0.1,
			Size = Vector3.new(0.3, 0.3, 0.3),
			CFrame = turn * CFrame.new(0, 0.1, -2.6),
		}, {
			Size = Vector3.new(0.04, high, 0.04),
			CFrame = turn * CFrame.new(0, high / 2, -4.6),
		}, 0.6, 0.04)
	end
	splash(floor.Position + Vector3.new(0, 0.5, 0), RAINBOW, 14, 26, 0.7)
end

-- В вихре вокруг хинкаля взлетают цветные искры-полоски.
local function whirl(show: Show, origin: CFrame, middle: Vector3, t: number)
	if t < show.sparkAt then
		return
	end
	show.sparkAt = t + 0.03
	local k = math.floor(t / 0.03)
	local turn = CFrame.new(origin * middle) * CFrame.Angles(0, k * 0.9, 0)
	local high = (k % 9) / 9 * 3.4 - 2.2
	flash({
		Color = Color3.fromHex(RAINBOW[k % 7 + 1]),
		Size = Vector3.new(0.9, 0.1, 0.1),
		CFrame = turn * CFrame.new(0, high, -2),
	}, {
		Size = Vector3.new(1.6, 0.02, 0.02),
		CFrame = turn * CFrame.Angles(0, 1.1, 0) * CFrame.new(0, high + 1.3, -3.6),
	}, 0.45)
end

-- Каждый кадр: body — посчитанное тело, gesture и t — какой трюк идёт, yaw — куда смотрит хинкаль.
function Show.update(
	show: Show,
	body: Hinkal.Body,
	gesture: string?,
	t: number,
	yaw: number,
	dt: number
)
	local base, tip = Hinkal.blade(body, 0.9), Hinkal.blade(body, Hinkal.TIP)
	show.base.Position, show.tip.Position = base, tip
	local last = show.lastTip or tip
	local speed = (tip - last).Magnitude / math.max(dt, 1 / 240)
	show.lastTip = tip
	show.trail.Enabled = body.hold > 0.95 and speed > 14
	if body.hold > 0.6 and show.lastHold <= 0.6 or body.hold < 0.1 and show.lastHold >= 0.1 then
		show.glint:Emit(7) -- блеснула: выхватил или убрал
	end
	show.lastHold = body.hold

	local flying = body.lift > 0.5 and (gesture == "FruitSlice" or gesture == "Backflip")
	for _, ribbon in show.ribbons do
		local frame = body.frames.Root * body.frames["Tip" .. ribbon.side]
		ribbon.a.Position = frame * Vector3.new(0.14, -0.2, 0)
		ribbon.b.Position = frame * Vector3.new(-0.14, -0.2, 0)
		ribbon.trail.Enabled = flying
	end

	local place = body.frames.Root * Vector3.new(0, 1.15, 0)
	show.ground.Position = Vector3.new(place.X, 0.15, place.Z)
	if body.lie > 0.7 and math.random() < dt * 16 then
		show.dust:Emit(1)
	end

	if gesture ~= show.gesture then
		Show.clear(show)
		show.gesture = gesture
		show.lastTip = tip
		show.lastTime = t
	end
	local function passed(moment: number): boolean
		return show.lastTime < moment and t >= moment
	end
	if gesture == "Backflip" then
		if passed(0.42) or passed(1.14) then
			show.dust:Emit(9)
		end
	elseif gesture == "BarrelRoll" then
		if passed(0.75) or passed(3) then
			show.dust:Emit(8)
		end
	elseif gesture == "FruitSlice" then
		-- Хинкаль уже повернулся к игроку: дальше фрукты живут в мире, а не на нём.
		if not show.origin and t >= SLICE.tosses[1] - 0.02 and t < SLICE.tosses[1] + 0.5 then
			show.origin = show.root.CFrame * CFrame.Angles(0, yaw, 0)
			takeFruits(show)
		end
		local origin = show.origin
		if origin then
			for i, fruit in show.fruits or {} do
				local state = Fruits.at(i, t)
				for side, part in fruit.parts do
					local half = state.halves[side]
					part.Transparency = if state.shown then 0 else 1
					part.Size = fruit.size * half.scale
					-- Пока фрукт растёт, половинки держатся вместе.
					local other = state.halves[3 - side].cframe.Position
					local middle = half.cframe.Position:Lerp(other, 0.5)
					local near =
						middle:Lerp(half.cframe.Position, if state.cut then 1 else half.scale)
					part.CFrame = origin * (half.cframe.Rotation + near)
				end
			end
			for i, moment in SLICE.cuts do
				if passed(moment) then
					slash(show, i, origin)
				end
			end
			local middle = body.frames.Root * Vector3.new(0, 1.6, 0)
			if passed(SLICE.throw) then
				show.dust:Emit(8)
				for _, x in { -1.1, 1.1 } do
					splash(origin * Vector3.new(x, 2.2, -1.2), RAINBOW, 2, 12, 0.45)
				end
			end
			if passed(SLICE.jump) then
				launch(show, origin)
				show.sparkAt = 0
			end
			if t > SLICE.whirl + 0.1 and t < SLICE.freeze - 0.1 then
				whirl(show, origin, middle, t)
				if t > SLICE.cuts[4] + 0.25 then
					tint(show, rainbow())
				end
			end
			if passed(SLICE.freeze + 0.08) then
				pause(origin, middle)
			end
			if passed(SLICE.land) then
				slam(show, origin)
			end
		end
	end
	show.lastTime = t
end

return Show
