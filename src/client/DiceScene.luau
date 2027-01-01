--!strict
-- Кубики удачи перед забросом: рыбак подбросил их из кармана (PocketDice), они растут, крутятся над
-- головой, останавливаются по
-- одному числом к камере, потом слетаются вместе и перемножаются в общую удачу. Модели —
-- art/harbor/dice.py. Что выпало, уже решил сервер (Systems/Fishing): сцена только показывает.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)
local ScreenFx = require(script.Parent.ScreenFx)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local DiceScene = {}

local D = Config.Dice
local MERGE = 0.34 -- сколько из D.Sum секунд кубики стоят на месте, прежде чем слететься
local FLY = 0.24 -- и сколько летят друг к другу
local COMBO_WAIT = 0.36 -- пауза после последнего кубика: его число ещё вливается в общее
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local PLASTIC, METAL = Enum.Material.SmoothPlastic, Enum.Material.Metal
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Paint = { color: Color3, material: Enum.Material, shine: number }
local function paint(color: Color3, material: Enum.Material, shine: number): Paint
	return { color = color, material = material, shine = shine }
end

local NUMBER, EDGE = paint(Color3.new(1, 1, 1), PLASTIC, 0), paint(rgb(27, 35, 72), PLASTIC, 0)
local LOOKS: { [string]: { [string]: Paint } } = {
	gray = {
		Body = paint(rgb(98, 100, 108), PLASTIC, 0.02),
		Panel = paint(rgb(158, 160, 168), PLASTIC, 0),
		Trim = paint(rgb(222, 224, 230), METAL, 0.05),
		Corner = paint(rgb(212, 214, 222), METAL, 0.06),
	},
	gold = {
		Body = paint(rgb(255, 150, 0), PLASTIC, 0.03),
		Panel = paint(rgb(204, 92, 0), PLASTIC, 0.02),
		Trim = paint(rgb(255, 196, 22), PLASTIC, 0.07),
		Corner = paint(rgb(255, 24, 72), PLASTIC, 0.08),
	},
	rainbow = {
		Body = paint(rgb(78, 40, 190), PLASTIC, 0.08),
		Trim = paint(rgb(255, 255, 255), PLASTIC, 0.05),
		Corner = paint(rgb(255, 226, 70), PLASTIC, 0.05),
	},
	royal = { -- мрамор, золото и бирюза Sunken City
		Body = paint(rgb(20, 150, 140), PLASTIC, 0.08),
		Panel = paint(rgb(250, 246, 232), PLASTIC, 0.03),
		Trim = paint(rgb(255, 190, 30), PLASTIC, 0.08),
		Corner = paint(rgb(60, 250, 205), PLASTIC, 0.06),
		Number = paint(rgb(255, 176, 0), PLASTIC, 0.05),
	},
}
-- Насколько громко празднуется кубик: искры, свет, тряска.
local LOUD: { [string]: number } = { gray = 0.25, gold = 0.6, rainbow = 1, royal = 1.2 }
local PITCH: { [string]: number } = { gray = 0.85, gold = 1, rainbow = 1.15, royal = 1.3 }

-- Куда смотрит каждая грань и где у её числа верх (up_of в dice.py).
local FACE_DIRS = {
	Vector3.xAxis,
	Vector3.yAxis,
	Vector3.zAxis,
	-Vector3.zAxis,
	-Vector3.yAxis,
	-Vector3.xAxis,
}

-- Поворот кубика, при котором грань face смотрит на +Z, а её число стоит ровно.
local function faceTurn(face: number): CFrame
	local out = FACE_DIRS[face]
	local up = if math.abs(out.Y) < 0.5 then Vector3.yAxis else Vector3.new(0, 0, -out.Y)
	return CFrame.fromMatrix(Vector3.zero, up:Cross(out), up, out):Inverse()
end

type Piece = { part: BasePart, at: CFrame, size: Vector3 }
export type Body = {
	at: CFrame, -- где сейчас и какого размера
	size: number,
	core: BasePart,
	kind: string,
	pieces: { Piece },
	panels: { BasePart },
	corner: BasePart?,
	sparks: ParticleEmitter,
	light: PointLight,
	trail: Trail,
	place: (at: CFrame, size: number) -> (),
	destroy: () -> (),
}

local function source(kind: string): Instance?
	local models = ReplicatedStorage.Shared:FindFirstChild("Models")
	local folder = if models then models:FindFirstChild("dice") else nil
	return if folder then folder:FindFirstChild("die_" .. kind) else nil
end

-- Радуга, которая бежит по граням: у каждой свой сдвиг.
local function shimmer(t: number, shift: number): Color3
	return Color3.fromHSV((t * 0.45 + shift) % 1, 0.72, 1)
end

local function build(parent: Instance, kind: string): Body
	local folder: Folder = Ui.new("Folder", { Name = "Die", Parent = parent })
	local pieces: { Piece } = {}
	local panels: { BasePart } = {}
	local corner: BasePart? = nil
	local core: BasePart? = nil
	local origin = source(kind)
	local info = ModelInfo["die_" .. kind]
	if origin and info then
		local copy = origin:Clone()
		local body = copy:FindFirstChild("Body", true)
		local yaw = copy:GetAttribute("Yaw")
		local turn = CFrame.Angles(0, math.rad(if typeof(yaw) == "number" then yaw else 0), 0)
		if body and body:IsA("BasePart") then
			-- Импорт мог сбить масштаб: приводим к стороне 2 студа из ModelInfo.
			local k, zero = info.size.Y / body.Size.Y, body.CFrame
			for _, inst in copy:GetDescendants() do
				if inst:IsA("BasePart") then
					local offset = zero:ToObjectSpace(inst.CFrame)
					table.insert(pieces, {
						part = inst,
						at = turn * (CFrame.new(offset.Position * k) * offset.Rotation),
						size = inst.Size * k,
					})
					if string.match(inst.Name, "^Panel%d") then
						local index = tonumber(string.sub(inst.Name, 6)) or 1
						panels[index] = inst
					elseif inst.Name == "Corner" then
						corner = inst
					end
				end
			end
			core = body
		end
		for _, piece in pieces do
			piece.part.Parent = folder
		end
		copy:Destroy()
	end
	if not core then
		-- Модель ещё не загружена в проект: простой кубик, чтобы сцена не сломалась.
		local cube = Ui.new("Part", { Name = "Body", Parent = folder })
		core = cube
		pieces[1] = { part = cube, at = CFrame.identity, size = Vector3.one * 2 }
	end
	local parts: { BasePart } = {}
	for _, piece in pieces do
		local part = piece.part
		local look = LOOKS[kind][part.Name]
			or (if part.Name == "Number" then NUMBER elseif part.Name == "Edge" then EDGE else nil)
		if look then
			part.Color, part.Material, part.Reflectance = look.color, look.material, look.shine
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = part.Name == "Body"
		table.insert(parts, part)
	end
	local heart = core :: BasePart
	local tint = D.Kinds[kind].color
	local loud = LOUD[kind]
	local rainbow = kind == "rainbow"
	local colors = if rainbow
		then ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 96, 150)),
			ColorSequenceKeypoint.new(0.35, rgb(255, 214, 80)),
			ColorSequenceKeypoint.new(0.7, rgb(80, 220, 255)),
			ColorSequenceKeypoint.new(1, rgb(190, 110, 255)),
		})
		else ColorSequence.new(tint:Lerp(Color3.new(1, 1, 1), 0.35), tint)
	local light = Ui.new("PointLight", {
		Color = tint,
		Brightness = 0.12 + 0.3 * loud,
		Range = 6,
		Parent = heart,
	})
	local sparks = Ui.new("ParticleEmitter", {
		Texture = if kind == "gray" then SMOKE else SPARK,
		Color = colors,
		LightEmission = if kind == "gray" then 0.1 else 0.6,
		LightInfluence = 0,
		Rate = 8 + 18 * loud,
		Lifetime = NumberRange.new(0.35, 0.75),
		Speed = NumberRange.new(1.5, 4),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-120, 120),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, if kind == "gray" then 0.25 else 0.36),
			NumberSequenceKeypoint.new(1, if kind == "gray" then 0.7 else 0),
		}),
		Transparency = NumberSequence.new(if kind == "gray" then 0.65 else 0.05, 1),
		Parent = heart,
	})
	local high = Ui.new("Attachment", { Parent = heart })
	local low = Ui.new("Attachment", { Parent = heart })
	local trail = Ui.new("Trail", {
		Attachment0 = high,
		Attachment1 = low,
		Color = colors,
		LightEmission = 0.2 + 0.4 * loud,
		Lifetime = 0.16 + 0.16 * loud,
		Transparency = NumberSequence.new(0.5, 1),
		FaceCamera = true,
		Parent = heart,
	})
	local self: Body
	self = {
		at = CFrame.identity,
		size = 0,
		core = heart,
		kind = kind,
		pieces = pieces,
		panels = panels,
		corner = corner,
		sparks = sparks,
		light = light,
		trail = trail,
		place = function(at: CFrame, size: number)
			self.at = at
			if math.abs(size - self.size) > 0.001 then
				self.size = size
				for _, piece in pieces do
					piece.part.Size = piece.size * size
				end
				high.Position = Vector3.new(0, 0.7 * size, 0)
				low.Position = Vector3.new(0, -0.7 * size, 0)
			end
			local frames: { CFrame } = {}
			for i, piece in pieces do
				frames[i] = at * (CFrame.new(piece.at.Position * size) * piece.at.Rotation)
			end
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end,
		destroy = function()
			folder:Destroy()
		end,
	}
	return self
end
DiceScene.die = build

-- Грани радужного переливаются, рубины золотого вспыхивают по очереди.
function DiceScene.shine(body: Body, t: number, i: number)
	for k, panel in body.panels do
		panel.Color = shimmer(t, k / 6)
	end
	if body.kind == "rainbow" then
		local hue = shimmer(t, 0.5)
		body.light.Color = hue
		if body.corner then
			body.corner.Color = rgb(255, 226, 70):Lerp(hue, 0.35)
		end
	elseif body.kind == "gold" and body.corner then
		body.corner.Reflectance = 0.05 + 0.35 * math.max(0, math.sin(t * 6 + i * 2)) ^ 4
	end
end

-- Кольцо и искры в точке: кубик остановился или все сложились.
local function burst(parent: Instance, at: Vector3, colors: ColorSequence, power: number)
	local holder = Ui.new("Part", {
		Name = "DiceBurst",
		Size = Vector3.one * 0.2,
		Position = at,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
	local stars = Ui.new("ParticleEmitter", {
		Texture = SPARK,
		Enabled = false,
		Color = colors,
		LightEmission = 0.65,
		LightInfluence = 0,
		Lifetime = NumberRange.new(0.35, 0.8),
		Speed = NumberRange.new(5 + 5 * power, 10 + 12 * power),
		Drag = 4,
		SpreadAngle = Vector2.new(180, 180),
		RotSpeed = NumberRange.new(-200, 200),
		Size = NumberSequence.new(0.35 + 0.35 * power, 0),
		Parent = holder,
	})
	stars:Emit(math.floor(10 + 22 * power))
	task.delay(1, holder.Destroy, holder)
end

export type Scene = {
	step: (camera: Camera) -> (),
	finish: () -> (), -- сложить сразу, если кадры не шли и сцена не успела
	destroy: () -> (),
	color: Color3, -- цвет самого сильного кубика: им светится и крючок
}

type Hooks = {
	-- Остановился кубик i: running — сколько уже перемножено, at — где он висит.
	landed: (i: number, running: number, at: Vector3) -> (),
	-- Одинаковые числа: count штук, удача выросла до total.
	struck: (i: number, running: number, at: Vector3) -> (), -- молния: кубик упал заново
	matched: (count: number, total: number) -> (),
	-- Все сложились в общую удачу.
	summed: () -> (),
}

-- dice — что выпало; last — последний кубик дан за точный тап, он прилетает от шкалы справа.
-- given — кубики, которые уже летят: они идут первыми, остальные сцена делает сама. center — где
-- кубики висят.
function DiceScene.new(
	parent: Instance,
	dice: { Types.Die },
	last: boolean,
	given: { Body },
	center: Vector3,
	hooks: Hooks
): Scene
	local folder: Folder = Ui.new("Folder", { Name = "Dice", Parent = parent })
	local bodies: { Body } = {}
	local axes: { Vector3 } = {}
	local starts: { { at: CFrame, size: number }? } = {}
	local top = "gray"
	for i, die in dice do
		local flying = given[i]
		if flying and flying.kind == die.kind then
			bodies[i] = flying
			starts[i] = { at = flying.at, size = flying.size }
		else
			if flying then
				flying.destroy() -- заказ торговца мог смениться, пока ждали тапа
			end
			bodies[i] = build(folder, die.kind)
		end
		axes[i] = Vector3.new(math.random() - 0.5, math.random() + 0.4, math.random() - 0.5).Unit
		if LOUD[die.kind] > LOUD[top] then
			top = die.kind
		end
	end
	local n = #dice
	local startAt = os.clock()
	local landed, summed, gone = 0, false, false
	local running = 1
	local allAt = D.Toss + D.Step * (n - 1) -- остановился последний
	local count, value, times = Fishing.combo(dice)
	-- Молния (способность удочки): худший кубик упал на was, получил разряд и падает ещё раз.
	local struck: number? = nil
	for i, die in dice do
		if die.was then
			struck = i
		end
	end
	local calmAt = allAt + (if struck then D.Strike else 0)
	local boltAt = allAt + 0.3
	local hit = false
	local sumAt = calmAt + (if times > 1 then D.ComboShow else 0)
	local matched = false
	local scene: Scene
	-- Кубики слились: искры живут сами по себе, сцену уже можно убирать.
	local function add()
		if summed then
			return
		end
		summed, gone = true, true
		local colors = bodies[1].trail.Color
		for i, body in bodies do
			if dice[i].kind == top then
				colors = body.trail.Color
			end
			body.destroy()
		end
		burst(parent, center, colors, 0.5 + LOUD[top])
		ScreenFx.shake(0.35 + 0.6 * LOUD[top])
		ScreenFx.flash(scene.color, 0.18 + 0.27 * LOUD[top], 0.4)
		hooks.summed()
	end
	scene = {
		finish = add,
		color = D.Kinds[top].color,
		step = function(camera: Camera)
			if gone then
				return
			end
			local t = os.clock() - startAt
			-- Ряд во всю ширину кадра, но не крупнее 1,25 студа на полстороны.
			local view = camera.CFrame
			local far = math.max(1, (center - view.Position):Dot(view.LookVector))
			local tall = 2 * far * math.tan(math.rad(camera.FieldOfView / 2))
			local aspect = camera.ViewportSize.X / math.max(1, camera.ViewportSize.Y)
			local room = tall * math.min(aspect, 1.9) * 0.78
			local gap = math.min(tall * 0.4, room / n)
			local size = gap * 0.32 -- сторона кубика 2 студа × size, остальное — просвет
			local eye, right = view.Position, view.RightVector
			for i, body in bodies do
				local stop = D.Toss + D.Step * (i - 1)
				local late = if last and i == n then 0.12 else (i - 1) * 0.05
				local u = math.clamp((t - late) / (stop - late), 0, 1)
				local slot = center + right * ((i - (n + 1) / 2) * gap)
				local began = starts[i]
				local begin = if began
					then began.at.Position
					elseif last and i == n then center + right * (room * 0.62) - Vector3.new(
						0,
						0.4,
						0
					)
					else center - Vector3.new(0, 1.5, 0)
				-- Вылет с перелётом вверх и мягкая посадка на своё место.
				-- Подброшенные висят в верхней точке: с неё они срываются плавно.
				local ease = 1 - (1 - (if began then u ^ 1.4 else u)) ^ 3
				local at = begin:Lerp(slot, ease)
					+ Vector3.new(
						0,
						math.sin(math.min(1, u * 1.15) * math.pi)
							* (if began then 0.25 else 1.1)
							* (1 - u * 0.5),
						0
					)
				-- Чуть повёрнут, чтобы были видны бок и верх; числом всё равно к камере.
				local lean = CFrame.Angles(0.18, -0.26 + math.sin(t * 2.2 + i) * 0.07, 0)
				local spin = CFrame.fromAxisAngle(axes[i], (1 - u) ^ 1.5 * (17 + i))
				if began and u < 0.2 then
					spin = (began.at.Rotation * faceTurn(dice[i].face):Inverse()):Lerp(spin, u * 5)
				end
				-- Растут в полёте и проносятся ближе к экрану, чем встанут.
				local grow = if began
					then began.size / size + (1 - began.size / size) * math.min(1, u * 1.5) ^ 1.5
					else math.min(1, u * 3)
				if u < 1 then
					at += (eye - at).Unit * 1.3 * math.sin(u * math.pi) * (if began then 1 else 0)
				end
				if u >= 1 then
					-- «Прыжок» размера в момент остановки.
					local since = t - stop
					grow = 1 + 0.42 * math.exp(-9 * since) * math.cos(since * 16)
					at += Vector3.new(0, math.sin(since * 3) * 0.05, 0)
				end
				-- Комбо: одинаковые выступают вперёд, растут и подпрыгивают, остальные отходят.
				if times > 1 and t > calmAt + COMBO_WAIT then
					local since = t - calmAt - COMBO_WAIT
					local out = math.min(1, since / 0.18)
					if dice[i].value == value then
						grow *= 1 + 0.24 * out + 0.05 * math.sin(since * 11 - i)
						at += (eye - at).Unit * 0.7 * out + Vector3.new(
							0,
							math.abs(math.sin(since * 6 - i * 0.7)) * 0.28 * out,
							0
						)
					else
						grow *= 1 - 0.3 * out
						at -= (eye - at).Unit * 0.8 * out
					end
				end
				-- Слетаются в середину и закручиваются.
				local join = math.clamp((t - sumAt - MERGE) / FLY, 0, 1)
				if join > 0 then
					at = at:Lerp(center, join * join)
					spin = CFrame.fromAxisAngle(axes[i], join * join * 9)
					grow *= 1 - 0.55 * join
				end
				local face = dice[i].face
				if i == struck and t < boltAt + 0.42 then
					if t < boltAt then
						face = table.find(D.Kinds[body.kind].faces, dice[i].was or 0) or face
					else
						local again = (t - boltAt) / 0.42
						spin = CFrame.fromAxisAngle(axes[i], (1 - again) ^ 1.5 * 15)
						at += Vector3.new(0, math.sin(again * math.pi) * 0.9, 0)
					end
				end
				body.place(
					-- Каждый смотрит на камеру сам: иначе крайние видны боком.
					CFrame.lookAt(at, at * 2 - eye) * lean * spin * faceTurn(face),
					math.max(0.02, size * grow)
				)
				DiceScene.shine(body, t, i)
				if u >= 1 and landed < i then
					landed = i
					running *= dice[i].was or dice[i].value
					body.trail.Enabled = false
					body.sparks.Rate *= 0.35
					local loud = LOUD[body.kind]
					burst(folder, slot, body.trail.Color, loud)
					ScreenFx.shake(0.12 + 0.4 * loud)
					hooks.landed(i, running, slot)
				end
			end
			if struck and not hit and t >= boltAt then
				hit = true
				local was, die = running, dice[struck]
				running = was / (die.was or die.value) * die.value
				local at = bodies[struck].core.Position
				burst(folder, at, ColorSequence.new(rgb(90, 220, 255), rgb(255, 240, 120)), 1.2)
				ScreenFx.shake(0.7)
				if ScreenFx.spaced() then
					ScreenFx.flash(rgb(150, 230, 255), 0.35, 0.3)
				end
				hooks.struck(struck, running, at)
			end
			if times > 1 and not matched and t > calmAt + COMBO_WAIT then
				matched = true
				local power = math.min(1.6, 0.35 + count * 0.2)
				for i, body in bodies do
					if dice[i].value == value then
						body.sparks.Rate *= 4
						burst(folder, body.core.Position, body.trail.Color, power)
					end
				end
				ScreenFx.shake(0.3 * count)
				if count >= 3 then
					ScreenFx.flash(scene.color, math.min(0.55, 0.12 * count), 0.5)
					ScreenFx.confetti(20 * count)
				end
				hooks.matched(count, running * times)
			end
			if t >= sumAt + MERGE + FLY then
				add()
			end
		end,
		destroy = function()
			gone = true
			for _, body in bodies do
				body.destroy()
			end
			folder:Destroy()
		end,
	}
	return scene
end

DiceScene.Pitch = PITCH

return DiceScene
