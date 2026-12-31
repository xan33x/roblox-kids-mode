--!strict
-- Яйцо, которое вытаскивают из-под воды вместо рыбы: форма настоящего яйца из множества мелких
-- кубиков (art/harbor/egg.py). Скорлупа, узор и украшения — под биом, где клюнуло: песок и
-- волны, кораллы, листья, огни глубины, лёд, лава. Круглые пятна показывают редкость и меняют
-- цвет, пока считаются иксы (client/HaulScene). В конце скорлупа трескается светом и
-- разлетается мелкими осколками и искрами. Только вид: что внутри, уже решил сервер.
-- Яйцо Кракена (зона Egg.Kraken) — не кубики, а своя модель (art/harbor/kraken_egg.py): кожистая
-- скорлупа, вокруг неё щупальца, пузыри светятся цветом редкости. Глаз и веки — те же, что у
-- большого Кракена, только меньше: он моргает и смотрит по сторонам.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local Egg = {}

export type Egg = {
	folder: Folder,
	height: number, -- высота при размере 1
	place: (at: CFrame, size: number) -> (),
	gems: (color: Color3, glow: boolean) -> (), -- цвет редкости; glow — пятна светятся
	crack: (stage: number) -> (), -- 1…3, трещин всё больше
	burst: (power: number) -> (), -- разлетается и гаснет само
	-- Только у яйца Кракена: куда смотрит зрачок (−1…1) и закрыт ли глаз. Лицо яйца — ось −Z.
	eye: (x: number, y: number, closed: boolean) -> (),
}

local WHITE = Color3.new(1, 1, 1)
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Look = {
	shell: Color3,
	shade: Color3, -- второй оттенок скорлупы: по нему видны кубики
	pattern: Color3,
	deco: Color3,
	patternGlow: boolean?,
	decoGlow: boolean?,
	shape: number?, -- узор какого биома взять, если своего в модели нет
}
Egg.Kraken = 8 -- за всеми биомами Config.Zones
-- По биомам из Config.Zones.
local BIOMES: { Look } = {
	{
		shell = rgb(255, 226, 158),
		shade = rgb(246, 208, 132),
		pattern = rgb(52, 196, 214),
		deco = rgb(255, 122, 74),
	},
	{
		shell = rgb(255, 150, 158),
		shade = rgb(246, 128, 142),
		pattern = rgb(255, 214, 206),
		deco = rgb(190, 70, 200),
	},
	{
		shell = rgb(116, 178, 86),
		shade = rgb(98, 158, 74),
		pattern = rgb(48, 104, 52),
		deco = rgb(168, 230, 72),
	},
	{
		shell = rgb(38, 74, 166),
		shade = rgb(30, 60, 146),
		pattern = rgb(96, 236, 255),
		deco = rgb(110, 250, 230),
		patternGlow = true,
		decoGlow = true,
	},
	{
		shell = rgb(176, 224, 250),
		shade = rgb(156, 208, 242),
		pattern = rgb(250, 253, 255),
		deco = rgb(120, 206, 255),
	},
	{
		shell = rgb(66, 52, 56),
		shade = rgb(54, 42, 46),
		pattern = rgb(255, 120, 26),
		deco = rgb(30, 26, 32),
		patternGlow = true,
	},
	{ -- мрамор, бирюзовый меандр, золотые трезубцы
		shell = rgb(250, 240, 218),
		shade = rgb(232, 216, 184),
		pattern = rgb(30, 188, 180),
		deco = rgb(255, 196, 62),
		patternGlow = true,
	},
	{
		shell = rgb(104, 50, 150),
		shade = rgb(86, 38, 130),
		pattern = rgb(255, 104, 190),
		deco = rgb(255, 170, 60),
		shape = 4,
	},
}

local HEIGHT = 6
local SHARDS = 30 -- осколков скорлупы: мелкие, остальное дорисовывают искры
local PLAIN, NEON = Enum.Material.SmoothPlastic, Enum.Material.Neon

type Piece = { part: BasePart, at: CFrame, size: Vector3 }

-- Модель ещё не загружена в проект: простое гладкое яйцо, чтобы сцена не сломалась.
local function source(): Instance?
	local models = ReplicatedStorage.Shared:FindFirstChild("Models")
	local folder = if models then models:FindFirstChild("egg") else nil
	return if folder then folder:FindFirstChild("egg") else nil
end

-- Живое яйцо: глаз и веки ставим каждый кадр, остальное неподвижно. Места — в осях яйца.
type Face = { eye: { Piece }, lids: { { Piece } }, turn: CFrame, gape: number }
local EYE = CFrame.lookAt(Vector3.new(0, 0.55, -1.72), Vector3.new(0, 0.63, -2.72))
local EYE_SIZE = 0.46 -- глаз Кракена диаметром 4 уменьшаем до глазницы яйца

-- Собирает яйцо Кракена из готовых моделей. Нет их — пустое лицо и обычное яйцо.
local function dress(folder: Folder, pieces: { Piece }): Face?
	local function take(name: string, frame: CFrame, scale: number): { Piece }
		local list: { Piece } = {}
		local model = Skins.place(name, frame, folder, scale)
		if model then
			for _, inst in model:GetDescendants() do
				if inst:IsA("BasePart") and inst.Transparency < 1 then
					local piece: Piece = { part = inst, at = inst.CFrame, size = inst.Size }
					table.insert(list, piece)
					table.insert(pieces, piece)
				end
			end
			for _, piece in list do
				piece.part.Parent = folder
			end
			model:Destroy()
		end
		return list
	end
	if #take("kraken_egg", CFrame.identity, 1) == 0 then
		return nil
	end
	-- Глаз и веки: места — относительно глазницы, туда их и возвращает eye().
	return {
		eye = take("kraken_eye", CFrame.identity, EYE_SIZE),
		lids = {
			take("kraken_lid", CFrame.identity, EYE_SIZE),
			take("kraken_lid", CFrame.identity, EYE_SIZE),
		},
		turn = CFrame.identity,
		gape = 0,
	}
end

function Egg.build(parent: Instance, zone: number): Egg
	local folder: Folder = Ui.new("Folder", { Name = "Egg", Parent = parent })
	local look = BIOMES[zone] or BIOMES[1]
	local pieces: { Piece } = {}
	local named: { [string]: BasePart } = {}
	local face: Face? = if zone == Egg.Kraken then dress(folder, pieces) else nil
	for _, piece in pieces do
		named[piece.part.Name] = piece.part
	end
	local origin = if face then nil else source()
	if origin then
		local copy = origin:Clone()
		-- Импорт в Roblox сбивает масштаб и поворот: приводим к размеру и нулю из art/harbor/egg.py.
		local shellAt: BasePart? = copy:FindFirstChild("ShellA", true) :: BasePart?
		local yaw = copy:GetAttribute("Yaw")
		local turn = CFrame.Angles(0, math.rad(if typeof(yaw) == "number" then yaw else 0), 0)
		if shellAt then
			local k = ModelInfo.egg.size.Y / shellAt.Size.Y
			local zero = shellAt.CFrame
			for _, inst in copy:GetDescendants() do
				if not inst:IsA("BasePart") then
					continue
				end
				local suffix = string.match(inst.Name, "^%a+(%d)$")
				local theme = string.match(inst.Name, "^Pattern")
					or string.match(inst.Name, "^Deco")
				if theme and tonumber(suffix) ~= (look.shape or zone) then
					continue -- узоры чужих биомов
				end
				local offset = zero:ToObjectSpace(inst.CFrame)
				local at = turn * (CFrame.new(offset.Position * k) * offset.Rotation)
				table.insert(pieces, { part = inst, at = at, size = inst.Size * k })
				named[string.gsub(inst.Name, "%d$", "")] = inst
				if string.match(inst.Name, "^Crack") then
					named[inst.Name] = inst
				end
			end
		end
		for _, piece in pieces do
			piece.part.Parent = folder
		end
		copy:Destroy()
	end
	if #pieces == 0 then
		local ball =
			Ui.new("Part", { Shape = Enum.PartType.Ball, Name = "ShellA", Parent = folder })
		named.ShellA = ball
		pieces[1] = { part = ball, at = CFrame.new(), size = Vector3.new(4.7, HEIGHT, 4.7) }
	end
	local function paint(name: string, color: Color3, glow: boolean?)
		local part = named[name]
		if part then
			part.Color = color
			part.Material = if glow then NEON else PLAIN
		end
	end
	local parts: { BasePart } = {}
	for _, piece in pieces do
		local part = piece.part
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = part.Name == "ShellA" or part.Name == "kraken_egg"
		if not part:FindFirstChildOfClass("SurfaceAppearance") then
			part.Material = PLAIN
		end
		table.insert(parts, part)
	end
	-- Глаз и веки стоят в глазнице; веко закрыто при нуле и открывается вокруг оси X.
	local fitted: { { piece: Piece, own: CFrame, lid: number } } = {}
	if face then
		for _, piece in face.eye do
			table.insert(fitted, { piece = piece, own = piece.at, lid = 0 })
		end
		for i, lid in face.lids do
			for _, piece in lid do
				table.insert(fitted, { piece = piece, own = piece.at, lid = i })
			end
		end
	end
	local function watch(turn: CFrame, gape: number)
		for _, one in fitted do
			one.piece.at = EYE
				* turn
				* (if one.lid > 0
					then CFrame.Angles(0, 0, (one.lid - 1) * math.pi) * CFrame.Angles(gape, 0, 0)
					else CFrame.identity)
				* one.own
		end
	end
	watch(CFrame.identity, 0)
	paint("ShellA", look.shell)
	paint("ShellB", look.shade)
	paint("Pattern", look.pattern, look.patternGlow)
	paint("Deco", look.deco, look.decoGlow)
	paint("Gems", rgb(226, 230, 236))
	for stage = 1, 3 do
		paint("Crack" .. stage, WHITE, true)
		if named["Crack" .. stage] then
			named["Crack" .. stage].Transparency = 1
		end
	end

	local pivot, scale, gone = CFrame.new(), 0, false
	local gemColor = WHITE
	local self: Egg
	self = {
		folder = folder,
		height = HEIGHT,
		place = function(at: CFrame, size: number)
			if gone then
				return
			end
			if math.abs(size - scale) > 0.001 then
				scale = size
				for _, piece in pieces do
					piece.part.Size = piece.size * size
				end
			end
			pivot = at
			local frames: { CFrame } = {}
			for i, piece in pieces do
				frames[i] = at * (CFrame.new(piece.at.Position * size) * piece.at.Rotation)
			end
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end,
		gems = function(color: Color3, glow: boolean)
			gemColor = color
			paint("Gems", color, glow)
		end,
		crack = function(stage: number)
			for i = 1, math.min(stage, 3) do
				local part = named["Crack" .. i]
				if part then
					part.Transparency = 0
					part.Color = gemColor:Lerp(WHITE, 0.7)
				end
			end
		end,
		eye = function(x: number, y: number, closed: boolean)
			if gone then
				return
			end
			if not face then
				return
			end
			-- Взгляд доворачивается, веки хлопают быстро, но не мгновенно.
			local goal = CFrame.Angles(y * 0.3, -x * 0.42, 0)
			face.turn = face.turn:Lerp(goal, 0.5)
			face.gape += ((if closed then 0 else 0.92) - face.gape) * 0.45
			watch(face.turn, face.gape)
		end,
		burst = function(power: number)
			if gone then
				return
			end
			gone = true
			for _, part in parts do
				part:Destroy()
			end
			-- Кубики скорлупы, узора и пятен: разложены по поверхности яйца.
			local tints = { look.shell, look.shell, look.shade, look.pattern, look.deco, gemColor }
			-- У яйца Кракена скорлупа кожистая: летят плоские лоскуты, а не кубики.
			local shape = if face then Vector3.new(1.7, 1.4, 0.4) else Vector3.one
			local shards: { BasePart } = {}
			local places: { Vector3 }, speeds: { Vector3 } = {}, {}
			local spins: { Vector3 }, sizes: { number } = {}, {}
			for i = 1, SHARDS do
				local s = 1 - 2 * (i - 0.5) / SHARDS
				local a = i * 2.39996
				local r = HEIGHT * 0.385 * math.sqrt(1 - s * s) * (1 - 0.16 * s)
				local out = Vector3.new(math.cos(a) * r, s * HEIGHT / 2, math.sin(a) * r)
				local which = (i * 7) % #tints + 1
				sizes[i] = (0.07 + math.random() * 0.08) * scale
				local shard: BasePart = Ui.new("Part", {
					Name = "Shard",
					Size = shape * sizes[i],
					Color = tints[which],
					Material = if which == 6 then NEON else PLAIN,
					Anchored = true,
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					CastShadow = false,
					Parent = folder,
				})
				shards[i] = shard
				places[i] = pivot * (out * scale)
				-- В стороны, а не в объектив: у самой камеры осколок закрывал полкадра.
				speeds[i] = (pivot.Rotation * out.Unit)
						* Vector3.new(1, 1, 0.3)
						* (7 + math.random() * 10)
						* power
						* scale ^ 0.5
					+ Vector3.new(0, 4 + math.random() * 7, 0)
				spins[i] = Vector3.new(
					math.random() * 18 - 9,
					math.random() * 18 - 9,
					math.random() * 18 - 9
				)
			end
			-- Мягкая вспышка: волна, искры и пыль цвета скорлупы.
			local center = pivot.Position
			local bright = { look.deco, gemColor, look.shell }
			local eye = workspace.CurrentCamera.CFrame.LookVector
			Sprites.ring(center, eye, HEIGHT * scale * 1.7, look.deco, 0.55)
			local function pop(
				sprite: string,
				count: number,
				size: number,
				speed: number,
				drop: number
			)
				Sprites.pop(
					CFrame.new(center),
					Vector3.new(0.6, 0.8, 0.6) * HEIGHT * scale,
					sprite,
					count,
					bright,
					{
						SpreadAngle = Vector2.new(180, 180),
						Speed = NumberRange.new(speed * 0.4, speed),
						Drag = 3,
						Acceleration = Vector3.new(0, drop, 0),
						Lifetime = NumberRange.new(0.6, 1.2),
						Rotation = NumberRange.new(0, 360),
						RotSpeed = NumberRange.new(-160, 160),
						Size = Sprites.swell(size * scale),
					}
				)
			end
			pop("shard", 24, 0.24, 17 * power, -12)
			pop("glint", 18, 0.34, 13 * power, 0)
			pop("mote", 12, 0.6, 7 * power, 2)
			task.spawn(function()
				local t = 0
				while t < 1.1 and folder.Parent do
					local dt = math.min(task.wait(), 0.05)
					t += dt
					local frames: { CFrame } = {}
					for i, shard in shards do
						speeds[i] -= Vector3.new(0, 40 * dt, 0)
						places[i] += speeds[i] * dt
						local turn = spins[i] * t
						frames[i] = CFrame.new(places[i]) * CFrame.Angles(turn.X, turn.Y, turn.Z)
						if t > 0.45 then
							shard.Size = shape * sizes[i] * math.max(0.03, (1.1 - t) / 0.65)
						end
					end
					workspace:BulkMoveTo(shards, frames, Enum.BulkMoveMode.FireCFrameChanged)
				end
				folder:Destroy()
			end)
		end,
	}
	return self
end

return Egg
