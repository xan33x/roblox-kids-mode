--!strict
-- Интерфейс в стиле Stud UI: кнопки-кубики со штырьками, «губой» снизу и стеклянными бликами,
-- тёмные прозрачные окна с цветной шапкой, жирный выпуклый текст, значки-наклейки.
-- Цвета, размеры и движение взяты из скила .claude/skills/stud-ui-clean-roblox (лицензия MIT,
-- файл LICENSE там же). Картинки скила, кроме значков, в нашей игре не загружаются, поэтому
-- штырьки (art/ui/stud.py) и лучи (art/ui/fx.py) свои.
-- Размеры в коде — для экрана 1050×580 точек. Телефон, планшет, компьютер и приставка растягивают их
-- каждый по-своему и по-своему ставят кнопки меню: таблица LAYOUTS (владелец, 27.12.2026).

local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Ui = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Окна — Montserrat, кнопки и деньги — Gotham. Других шрифтов в игре нет.
Ui.HEAVY = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
Ui.BOLD = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Bold)
Ui.GOTHAM = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

Ui.WHITE = Color3.new(1, 1, 1)
Ui.INK = rgb(12, 20, 26) -- обводка текста и рамок
Ui.ACCENT = rgb(255, 210, 63)
Ui.GOOD = rgb(150, 255, 70)
Ui.BAD = rgb(255, 104, 112)
Ui.BLUE = rgb(79, 180, 253)
Ui.ORANGE = rgb(255, 160, 40)
Ui.PURPLE = rgb(180, 90, 255)
Ui.PINK = rgb(255, 98, 168)
Ui.GREY = rgb(150, 160, 176)
Ui.SOFT = rgb(220, 235, 245) -- мелкий поясняющий текст

-- Темы ----------------------------------------------------------------------------------------

-- Переход цвета: { место 0…1, цвет }.
local function seq(points: { { any } }): ColorSequence
	local keys = {}
	for _, point in points do
		table.insert(keys, ColorSequenceKeypoint.new(point[1], point[2]))
	end
	return ColorSequence.new(keys)
end
local function two(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new(a, b)
end

-- face — лицо кнопки, lip — «губа» снизу, edge — обводка и тёмный блик, ink — обводка текста.
export type Theme = { face: ColorSequence, lip: ColorSequence, edge: Color3, ink: Color3 }
-- Смысл цвета: зелёный — деньги и «да», красный — магазин и «стоп», синий — переход,
-- жёлтый — выгодно, серый — нельзя или уже сделано.
local THEMES: { [string]: Theme } = {
	green = {
		face = seq({
			{ 0, rgb(243, 254, 85) },
			{ 0.22, rgb(200, 254, 3) },
			{ 0.33, rgb(174, 255, 0) },
			{ 0.8, rgb(72, 254, 0) },
			{ 1, rgb(50, 251, 16) },
		}),
		lip = two(rgb(8, 131, 6), rgb(22, 102, 10)),
		edge = rgb(15, 51, 4),
		ink = rgb(26, 36, 2),
	},
	red = {
		face = seq({ { 0, rgb(253, 2, 122) }, { 0.49, rgb(255, 0, 77) }, { 1, rgb(239, 2, 14) } }),
		lip = two(rgb(140, 0, 0), rgb(98, 4, 7)),
		edge = rgb(42, 4, 16),
		ink = rgb(38, 2, 10),
	},
	blue = {
		face = seq({
			{ 0, rgb(143, 227, 252) },
			{ 0.5, rgb(79, 180, 253) },
			{ 0.85, rgb(31, 142, 245) },
			{ 1, rgb(12, 120, 239) },
		}),
		lip = two(rgb(2, 68, 125), rgb(9, 58, 90)),
		edge = rgb(1, 46, 51),
		ink = rgb(2, 40, 38),
	},
	yellow = {
		face = seq({
			{ 0, rgb(255, 240, 130) },
			{ 0.5, rgb(255, 206, 50) },
			{ 1, rgb(255, 160, 0) },
		}),
		lip = two(rgb(170, 100, 0), rgb(120, 60, 0)),
		edge = rgb(60, 32, 0),
		ink = rgb(70, 40, 0),
	},
	purple = {
		face = seq({
			{ 0, rgb(226, 130, 255) },
			{ 0.5, rgb(170, 60, 255) },
			{ 1, rgb(120, 20, 230) },
		}),
		lip = two(rgb(90, 10, 150), rgb(60, 0, 110)),
		edge = rgb(30, 0, 50),
		ink = rgb(40, 0, 60),
	},
	gray = {
		face = seq({
			{ 0, rgb(206, 212, 222) },
			{ 0.5, rgb(160, 168, 182) },
			{ 1, rgb(122, 132, 150) },
		}),
		lip = two(rgb(80, 88, 100), rgb(56, 62, 72)),
		edge = rgb(30, 34, 40),
		ink = rgb(40, 44, 52),
	},
	meadow = {
		face = seq({
			{ 0, rgb(178, 255, 88) },
			{ 0.49, rgb(102, 222, 40) },
			{ 1, rgb(52, 176, 18) },
		}),
		lip = two(rgb(34, 124, 8), rgb(20, 82, 4)),
		edge = rgb(10, 44, 2),
		ink = rgb(12, 40, 4),
	},
	aqua = {
		face = seq({
			{ 0, rgb(176, 255, 240) },
			{ 0.49, rgb(62, 230, 212) },
			{ 1, rgb(20, 188, 178) },
		}),
		lip = two(rgb(10, 128, 120), rgb(4, 84, 80)),
		edge = rgb(0, 44, 44),
		ink = rgb(4, 44, 44),
	},
	close = {
		face = seq({
			{ 0, rgb(249, 106, 172) },
			{ 0.55, rgb(247, 71, 124) },
			{ 1, rgb(245, 15, 34) },
		}),
		lip = two(rgb(138, 10, 16), rgb(90, 4, 4)),
		edge = rgb(60, 10, 28),
		ink = rgb(20, 6, 10),
	},
	-- Глянцевая кнопка покупки за игровые деньги.
	cash = {
		face = seq({
			{ 0, rgb(238, 251, 58) },
			{ 0.35, rgb(198, 251, 32) },
			{ 0.7, rgb(146, 247, 22) },
			{ 1, rgb(98, 236, 18) },
		}),
		lip = two(rgb(63, 164, 10), rgb(28, 98, 6)),
		edge = rgb(43, 52, 0),
		ink = rgb(20, 23, 13),
	},
}

-- Тот же цвет темнее и гуще.
function Ui.deep(color: Color3, k: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * (1 + 0.25 * k)), v * (1 - k))
end

-- Тема из любого цвета: вкладки биомов, редкости.
function Ui.theme(color: Color3): Theme
	return {
		face = seq({
			{ 0, color:Lerp(Ui.WHITE, 0.45) },
			{ 0.49, color },
			{ 1, Ui.deep(color, 0.22) },
		}),
		lip = two(Ui.deep(color, 0.5), Ui.deep(color, 0.66)),
		edge = Ui.deep(color, 0.84),
		ink = Ui.deep(color, 0.82),
	}
end

local function themeOf(theme: any): Theme
	return if typeof(theme) == "table" then theme else THEMES[theme] or THEMES.blue
end

-- Переходы для крупного текста.
Ui.MONEY = seq({
	{ 0, rgb(192, 255, 5) },
	{ 0.4, rgb(164, 255, 1) },
	{ 0.75, rgb(111, 255, 0) },
	{ 1, rgb(82, 249, 10) },
})
Ui.GOLD = seq({ { 0, rgb(255, 240, 130) }, { 0.5, rgb(255, 200, 45) }, { 1, rgb(255, 128, 20) } })
Ui.MONEY_INK = rgb(15, 51, 0)

function Ui.new(className: string, props: { [string]: any }): any
	local inst: any = Instance.new(className :: any)
	for key, value in props do
		if key ~= "Parent" then
			inst[key] = value
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

-- Куда лететь наградам: Controllers/Hud кладёт сюда счётчики, остальные берут.
Ui.anchors = {} :: { [string]: GuiObject }

-- Экран и масштаб ----------------------------------------------------------------------------

function Ui.screen(name: string, order: number?): ScreenGui
	return Ui.new("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		DisplayOrder = order or 0,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	})
end

-- Запас за краями безопасной зоны телефона (вырез камеры, полоска «домой»).
Ui.BLEED = 200

-- Растягивает фон на весь экран, вместе с вырезом. Интерфейс остаётся в безопасной зоне.
function Ui.fullBleed(gui: ScreenGui, frame: GuiObject)
	gui.ClipToDeviceSafeArea = false
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.new(1, Ui.BLEED * 2, 1, Ui.BLEED * 2)
end

-- Своя раскладка у каждой платформы.
--   fit — на какой экран рассчитаны размеры, least и most — границы масштаба;
--   window — предел масштаба окон; dock — во сколько раз кнопки меню крупнее остального;
--   edge — от края до худа, top — от полосы Roblox до него;
--   menu — где кнопки: «corners» — парами в верхних углах, подальше от больших пальцев;
--   «side» — квадратом 2×2 слева посередине, под мышью;
--   raised — правая пара поднимается на полосу Roblox: на телефоне мало высоты.
export type Platform = "phone" | "tablet" | "pc" | "console"
type Layout = {
	fit: Vector2,
	least: number,
	most: number,
	window: number,
	dock: number,
	edge: number,
	top: number,
	menu: "corners" | "side",
	raised: boolean,
}
local LAYOUTS: { [Platform]: Layout } = {
	phone = {
		fit = Vector2.new(1050, 580),
		least = 0.6,
		most = 1,
		window = 1.18,
		dock = 1,
		edge = 10,
		top = 3,
		menu = "corners",
		raised = true,
	},
	tablet = {
		fit = Vector2.new(1050, 720),
		least = 0.8,
		most = 1.5,
		window = 1.35,
		dock = 1.12,
		edge = 18,
		top = 10,
		menu = "corners",
		raised = false,
	},
	pc = {
		fit = Vector2.new(1180, 660),
		least = 0.7,
		most = 2.2,
		window = 1.8,
		dock = 1.12,
		edge = 22,
		top = 10,
		menu = "side",
		raised = false,
	},
	-- Телевизор: дальше от глаз, а края экрана он может обрезать.
	console = {
		fit = Vector2.new(1100, 620),
		least = 0.7,
		most = 2.4,
		window = 1.8,
		dock = 1.15,
		edge = 64,
		top = 24,
		menu = "side",
		raised = false,
	},
}

local scales: { [UIScale]: boolean } = {} -- true — кнопки меню, у них своя добавка к размеру
local placers: { () -> () } = {}
local current = 1
local platform: Platform = "pc"
local layout: Layout = LAYOUTS.pc

-- Чем игрок управляет прямо сейчас, а не что у устройства есть: ноутбук с сенсорным экраном — всё ещё
-- компьютер, пока не коснулись экрана. Геймпад у телефона раскладку не меняет.
local function detect(view: Vector2): Platform
	if GuiService:IsTenFootInterface() then
		return "console"
	end
	local input = UserInputService.PreferredInput
	local touch = input == Enum.PreferredInput.Touch
		or (
			input == Enum.PreferredInput.Gamepad
			and UserInputService.TouchEnabled
			and not UserInputService.MouseEnabled
		)
	if not touch then
		return "pc"
	end
	return if math.min(view.X, view.Y) < 560 then "phone" else "tablet"
end

local function refresh()
	local view = workspace.CurrentCamera.ViewportSize
	platform = detect(view)
	layout = LAYOUTS[platform]
	current = math.clamp(
		math.min(view.X / layout.fit.X, view.Y / layout.fit.Y),
		layout.least,
		layout.most
	)
	for scale, dock in scales do
		scale.Scale = current * (if dock then layout.dock else 1)
	end
	for _, place in placers do
		place()
	end
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(refresh)
refresh()

function Ui.platform(): Platform
	return platform
end

function Ui.scale(): number
	return current
end

-- Расставить сейчас и после каждой смены размера экрана, когда масштаб уже пересчитан.
function Ui.placed(place: () -> ())
	table.insert(placers, place)
	place()
end

-- Масштабирует элемент под размер экрана.
-- dock — это кнопки меню, у них своя добавка к размеру.
function Ui.scaled(target: GuiObject, dock: boolean?): UIScale
	local s = target:FindFirstChildOfClass("UIScale")
	local scale: UIScale = if s then s else Ui.new("UIScale", { Parent = target })
	scale.Scale = current * (if dock then layout.dock else 1)
	if scales[scale] == nil then
		-- Элемент удалили — забываем и его масштаб, иначе таблица растёт всю игру.
		scale.Destroying:Connect(function()
			scales[scale] = nil
		end)
	end
	scales[scale] = dock == true
	return scale
end

-- Бесконечная анимация: остановится сама, когда элемент удалят. Без этого Roblox продолжает
-- двигать удалённое, и анимации копятся.
function Ui.loop(target: Instance, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(target, info, goal)
	target.Destroying:Connect(function()
		tween:Cancel()
	end)
	tween:Play()
end

-- Звуки ------------------------------------------------------------------------------------------

local SOUNDS: { [string]: { any } } = {
	hover = { "rbxassetid://6895079853", 0.18, 1 },
	click = { "rbxassetid://103866342467024", 0.5, 1 },
	open = { "rbxassetid://109359226723492", 0.55, 1 },
	close = { "rbxassetid://117813075686953", 0.4, 0.82 },
	buy = { "rbxassetid://1319346243", 0.5, 1 },
	level = { "rbxasset://sounds/electronicpingshort.wav", 0.4, 1.35 },
}
local made: { [string]: Sound } = {}

function Ui.sound(name: string)
	local info = SOUNDS[name]
	local s = made[name]
	if not s then
		s = Ui.new("Sound", {
			Name = "Ui_" .. name,
			SoundId = info[1],
			Volume = info[2],
			PlaybackSpeed = info[3],
			Parent = SoundService,
		})
		made[name] = s
	end
	s:Play()
end

-- Формы ------------------------------------------------------------------------------------------

function Ui.corner(parent: Instance, radius: number)
	Ui.new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

function Ui.round(parent: Instance, radius: UDim)
	local corner = parent:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = radius
	else
		Ui.new("UICorner", { CornerRadius = radius, Parent = parent })
	end
end

-- Рамка по краю элемента. Повторный вызов меняет цвет и толщину.
function Ui.border(parent: Instance, color: Color3, thickness: number)
	local old = parent:FindFirstChild("Border")
	if old and old:IsA("UIStroke") then
		old.Color, old.Thickness = color, thickness
		return
	end
	Ui.new("UIStroke", {
		Name = "Border",
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		-- У кубиков углы острые, у скруглённых плашек рамка повторяет скругление.
		LineJoinMode = if parent:FindFirstChildOfClass("UICorner")
			then Enum.LineJoinMode.Round
			else Enum.LineJoinMode.Miter,
		Parent = parent,
	})
end

-- Тонкая светлая линия внутри элемента.
local function inner(parent: Instance, inset: number, thickness: number, clear: number, z: number)
	local line = Ui.new("Frame", {
		Name = "Line",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		BackgroundTransparency = 1,
		ZIndex = z,
		Parent = parent,
	})
	Ui.new("UIStroke", {
		Color = Ui.WHITE,
		Thickness = thickness,
		Transparency = clear,
		LineJoinMode = Enum.LineJoinMode.Miter,
		Parent = line,
	})
	return line
end

-- Стеклянные блики: жёсткие косые полосы. Белый кадр, у которого прозрачность скачет.
local function streaks(bands: { { number } }): NumberSequence
	local keys = { NumberSequenceKeypoint.new(0, 1) }
	for _, band in bands do
		table.insert(keys, NumberSequenceKeypoint.new(band[1], 1))
		table.insert(keys, NumberSequenceKeypoint.new(band[1] + 0.001, band[3]))
		table.insert(keys, NumberSequenceKeypoint.new(band[2], band[3]))
		table.insert(keys, NumberSequenceKeypoint.new(band[2] + 0.001, 1))
	end
	table.insert(keys, NumberSequenceKeypoint.new(1, 1))
	return NumberSequence.new(keys)
end
local WIDE = streaks({ { 0.326, 0.391, 0.74 }, { 0.538, 0.572, 0.76 }, { 0.641, 0.694, 0.79 } })
local THIN = streaks({ { 0.448, 0.494, 0.9 } })
local GLOSS = streaks({ { 0.28, 0.33, 0.8 }, { 0.34, 0.35, 0.82 }, { 0.54, 0.58, 0.84 } })
local HEAD = streaks({ { 0.287, 0.289, 0.74 }, { 0.293, 0.301, 0.76 }, { 0.317, 0.326, 0.79 } })

local function reflect(
	parent: Instance,
	bands: NumberSequence,
	turn: number,
	color: Color3,
	corner: number
): Frame
	local frame = Ui.new("Frame", {
		Name = "Streaks",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = parent,
	})
	Ui.new("UIGradient", { Transparency = bands, Rotation = turn, Parent = frame })
	if corner > 0 then
		Ui.corner(frame, corner)
	end
	return frame
end

-- Штырьки: проступают к правому нижнему углу или ровно по всей плоскости (flat).
local STUDS = "rbxassetid://135004689565062"
function Ui.studs(parent: Instance, z: number, flat: number?): ImageLabel
	local image = Ui.new("ImageLabel", {
		Name = "Studs",
		BackgroundTransparency = 1,
		Image = STUDS,
		ImageTransparency = flat or 0,
		ScaleType = Enum.ScaleType.Tile,
		TileSize = UDim2.fromOffset(80, 80),
		Size = UDim2.fromScale(1, 1),
		ZIndex = z,
		Parent = parent,
	})
	if not flat then
		Ui.new("UIGradient", {
			Rotation = 55,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.45, 0.88),
				NumberSequenceKeypoint.new(1, 0.3),
			}),
			Parent = image,
		})
	end
	return image
end

-- Текст и значки ---------------------------------------------------------------------------------

local CANDY = seq({
	{ 0, Color3.new(1, 1, 1) },
	{ 0.5, Color3.new(1, 1, 1) },
	{ 0.54, rgb(222, 230, 244) },
	{ 1, rgb(196, 208, 230) },
})

-- Свои поля: Outline — толщина обводки (0 — без неё), Edge — её цвет, Tone — переход цвета текста.
function Ui.label(props: { [string]: any }): TextLabel
	local outline, edge, tone = props.Outline, props.Edge, props.Tone
	props.Outline, props.Edge, props.Tone = nil, nil, nil
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.FontFace = props.FontFace or Ui.HEAVY
	props.TextScaled = if props.TextScaled == nil then true else props.TextScaled
	props.TextColor3 = props.TextColor3 or Ui.WHITE
	props.TextStrokeTransparency = 1
	local label = Ui.new("TextLabel", props)
	local width = outline or 2.6
	if width > 0 then
		Ui.new("UIStroke", {
			Name = "Outline",
			Color = edge or Ui.INK,
			Thickness = math.max(1.4, width * current),
			LineJoinMode = Enum.LineJoinMode.Round,
			Parent = label,
		})
	end
	-- Без своего перехода — конфетный: верх светлый, низ чуть темнее, граница посередине резкая.
	Ui.tone(label, tone or CANDY)
	return label
end

function Ui.tone(label: TextLabel, tone: ColorSequence?)
	local old = label:FindFirstChildOfClass("UIGradient")
	if old then
		old:Destroy()
	end
	if tone then
		Ui.new("UIGradient", { Rotation = 90, Color = tone, Parent = label })
	end
end

-- Выпуклый текст: тёмная копия на пару точек ниже. Сама повторяет надпись и видимость.
function Ui.extrude(label: TextLabel, color: Color3, drop: number?): TextLabel
	local shade = label:Clone()
	local tone = shade:FindFirstChildOfClass("UIGradient")
	if tone then
		tone:Destroy()
	end
	shade.Name = "Shade"
	shade.TextColor3 = color
	shade.Position = label.Position + UDim2.fromOffset(0, drop or 2)
	label.ZIndex += 1
	for _, key in { "Text", "Visible", "TextTransparency", "Size" } do
		label:GetPropertyChangedSignal(key):Connect(function()
			(shade :: any)[key] = (label :: any)[key]
		end)
	end
	shade.Parent = label.Parent
	return shade
end

-- Значки: свои 3D-наклейки двумя листами 1024×1024 (art/ui/icons3d.py). Пачка денег — из библиотеки
-- скила (references/icon-catalog.md): владельцу она нравится и такой.
local CASH = "rbxassetid://88694661500877"
local ICONS: { { image: string, at: { [string]: Vector2 } } } = {
	{
		image = "rbxassetid://102290259647555",
		at = {
			rod = Vector2.new(0, 0),
			fish = Vector2.new(256, 0),
			book = Vector2.new(512, 0),
			scroll = Vector2.new(768, 0),
			anchor = Vector2.new(0, 256),
			dumbbell = Vector2.new(256, 256),
			backpack = Vector2.new(512, 256),
			bolt = Vector2.new(768, 256),
			upgrade = Vector2.new(0, 512),
			heart = Vector2.new(256, 512),
			crown = Vector2.new(512, 512),
			trophy = Vector2.new(768, 512),
			lock = Vector2.new(0, 768),
			bag = Vector2.new(256, 768),
			coin = Vector2.new(512, 768),
			hand = Vector2.new(768, 768),
		},
	},
	{
		image = "rbxassetid://72595682159397",
		at = {
			gem = Vector2.new(0, 0),
			clover = Vector2.new(256, 0),
			flame = Vector2.new(512, 0),
			egg = Vector2.new(768, 0),
			star = Vector2.new(0, 256),
			check = Vector2.new(256, 256),
			pin = Vector2.new(512, 256),
			alert = Vector2.new(768, 256),
			timer = Vector2.new(0, 512),
			swap = Vector2.new(256, 512),
			gift = Vector2.new(512, 512),
			power = Vector2.new(768, 512),
		},
	},
}

-- Кубики удачи (art/harbor/dice.py -- icons): die_gray, die_gold, die_rainbow, die_royal.
local DICE = "rbxassetid://83498981505706"
local DICE_AT: { [string]: number } =
	{ die_gray = 0, die_gold = 256, die_rainbow = 512, die_royal = 768 }

function Ui.icon(name: string, props: { [string]: any }): ImageLabel
	-- Flip — отразить: рыба нарисована лицом влево.
	local flip = props.Flip
	props.Flip = nil
	props.BackgroundTransparency = 1
	props.ScaleType = Enum.ScaleType.Fit
	if DICE_AT[name] then
		props.Image = DICE
		props.ImageRectOffset = Vector2.new(DICE_AT[name], 0)
		props.ImageRectSize = Vector2.new(256, 256)
		return Ui.new("ImageLabel", props)
	end
	props.Image = CASH
	for _, sheet in ICONS do
		local at = sheet.at[name]
		if at then
			props.Image = sheet.image
			props.ImageRectOffset = at + Vector2.new(if flip then 256 else 0, 0)
			props.ImageRectSize = Vector2.new(if flip then -256 else 256, 256)
		end
	end
	return Ui.new("ImageLabel", props)
end

-- Сияния и узоры (art/ui/fx.py): белые, цвет задаёт ImageColor3.
local FX = "rbxassetid://78942174966084"
local FX_CELL: { [string]: number } = { glow = 0, rays = 1, spark = 2, gloss = 3 }
local FX_STRIP: { [string]: number } = { coins = 1, bubbles = 2, waves = 3 }

function Ui.fx(name: string, props: { [string]: any }): ImageLabel
	props.BackgroundTransparency = 1
	props.Image = FX
	props.ImageRectSize = Vector2.new(256, 256)
	local cell: number = FX_CELL[name] or 0
	props.ImageRectOffset = Vector2.new(cell * 256, 0)
	props.ScaleType = Enum.ScaleType.Fit
	return Ui.new("ImageLabel", props)
end

-- Узор во всю ширину элемента: из ленты 1024×256 берётся кусок тех же пропорций.
function Ui.pattern(name: string, props: { [string]: any }): ImageLabel
	props.BackgroundTransparency = 1
	props.Image = FX
	props.ImageRectOffset = Vector2.new(0, (FX_STRIP[name] or 1) * 256)
	props.ImageRectSize = Vector2.new(1024, 256)
	local image: ImageLabel = Ui.new("ImageLabel", props)
	local function fit()
		local size = image.AbsoluteSize
		if size.Y > 0 then
			image.ImageRectSize = Vector2.new(math.clamp(256 * size.X / size.Y, 16, 1024) // 1, 256)
		end
	end
	image:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return image
end

-- Подводный фон биома (art/ui/biomes.py). shift 0…1 — какой кусок кадра показать.
local BIOMES = { "rbxassetid://108127337446619", "rbxassetid://132328061178789" } -- по шесть биомов на лист
function Ui.biome(zone: number, radius: number, shift: number, props: { [string]: any }): ImageLabel
	local cell = (zone - 1) % 6
	local column, row = cell % 2, cell // 2
	props.BackgroundTransparency = 1
	props.Image = BIOMES[(zone - 1) // 6 + 1]
	props.ImageRectSize = Vector2.new(440, 337)
	props.ImageRectOffset = Vector2.new(column * 512 + (2 + 68 * shift) // 1, row * 341 + 2)
	props.ScaleType = Enum.ScaleType.Crop
	local image = Ui.new("ImageLabel", props)
	Ui.corner(image, radius)
	return image
end

-- Кнопки -----------------------------------------------------------------------------------------

-- Кнопка-кубик. Theme — имя или Ui.theme(цвет); Glossy — глянцевая, для покупок; Icon — значок
-- слева, вылезает за край, как наклейка; TextHeight — доля высоты под надпись.
-- Надпись лежит в метках Caption и следит за Text: снаружи это обычный TextButton.
function Ui.button(props: { [string]: any }): TextButton
	local theme, glossy, icon = themeOf(props.Theme), props.Glossy == true, props.Icon
	local tall = props.TextHeight or (if glossy then 0.6 else 0.56)
	props.Theme, props.Glossy, props.Icon, props.TextHeight = nil, nil, nil, nil
	props.Text = props.Text or ""
	props.TextTransparency = 1
	props.TextSize = 1
	props.AutoButtonColor = false
	props.BorderSizePixel = 0
	props.BackgroundColor3 = theme.edge
	local button: TextButton = Ui.new("TextButton", props)
	local round = if glossy then 6 else 0
	local lip = if glossy then 8 elseif button.Size.Y.Offset >= 80 then 7 else 5
	if round > 0 then
		Ui.corner(button, round)
	end
	local under = Ui.new("Frame", {
		Name = "Lip",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 2, 1, -2),
		Size = UDim2.new(1, -4, 0, lip * 2),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		Parent = button,
	})
	Ui.new("UIGradient", { Rotation = 90, Color = theme.lip, Parent = under })
	local face = Ui.new("Frame", {
		Name = "Face",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4 - lip),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		Parent = button,
	})
	Ui.new("UIGradient", {
		Name = "Paint",
		Rotation = if glossy then 28 else 90,
		Color = theme.face,
		Parent = face,
	})
	if round > 0 then
		Ui.corner(under, round - 2)
		Ui.corner(face, round - 2)
	end
	if glossy then
		reflect(face, GLOSS, 62, Ui.WHITE, round - 2)
		inner(face, 2, 1.5, 0.35, 3)
	else
		reflect(face, WIDE, 60.6, Ui.WHITE, 0)
		reflect(face, THIN, 60.6, theme.edge, 0).Name = "Dark"
		Ui.studs(face, 2)
		inner(face, 2, 1, 0.3, 3)
		inner(face, 4, 1, 0.72, 3)
	end
	Ui.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, round, 1, 0),
		Size = UDim2.new(1, -round * 2, 0, 2),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 0.5,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = face,
	})
	local high = button.Size.Y.Offset
	local caption = Ui.label({
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, if icon then high * 0.36 else 0, 0.5, -lip / 2 - 1),
		Size = UDim2.new(1, if icon then -high * 0.9 - 10 else -16, tall, 0),
		FontFace = if glossy then Ui.HEAVY else Ui.GOTHAM,
		Text = button.Text,
		Edge = theme.ink,
		Outline = if high >= 44 then 3 else 2.4,
		ZIndex = 5,
		Parent = button,
	})
	Ui.extrude(caption, theme.ink)
	button:GetPropertyChangedSignal("Text"):Connect(function()
		caption.Text = button.Text
	end)
	if icon then
		Ui.icon(icon, {
			Name = "Icon",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(0, high * 0.52, 0.5, -lip / 2 - 1),
			Size = UDim2.fromOffset(high * 0.92, high * 0.92),
			Rotation = -8,
			ZIndex = 5,
			Parent = button,
		})
	end
	Ui.springy(button)
	return button
end

-- Перекрасить кнопку: доступна, недоступна, выбрана.
function Ui.paint(button: TextButton, name: any)
	local theme = themeOf(name)
	button.BackgroundColor3 = theme.edge
	for _, part in button:GetDescendants() do
		if part.Name == "Paint" and part:IsA("UIGradient") then
			part.Color = theme.face
		elseif part:IsA("UIGradient") and part.Parent and part.Parent.Name == "Lip" then
			part.Color = theme.lip
		elseif part.Name == "Dark" and part:IsA("Frame") then
			part.BackgroundColor3 = theme.edge
		elseif part.Name == "Shade" and part:IsA("TextLabel") then
			part.TextColor3 = theme.ink
		elseif part.Name == "Outline" and part:IsA("UIStroke") then
			part.Color = theme.ink
		end
	end
end

-- Нажатие: сжалась за 0,05 с и пружинит назад. Мышь сверху — чуть больше.
local PRESS = TweenInfo.new(0.05, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE = TweenInfo.new(0.16, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
function Ui.springy(button: GuiButton)
	local scale = button:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = button })
	local spring: UIScale = scale :: UIScale
	local over = false
	local function to(k: number, info: TweenInfo)
		-- Обычный размер считаем заново: живое значение может быть посреди пружины.
		local dock = scales[spring]
		local rest = if dock == nil then 1 elseif dock then current * layout.dock else current
		TweenService:Create(spring, info, { Scale = rest * k }):Play()
	end
	button.MouseEnter:Connect(function()
		-- У пальца нет «навёл»: после нажатия кнопка осталась бы крупнее соседних.
		if not over and UserInputService.PreferredInput ~= Enum.PreferredInput.Touch then
			over = true
			to(1.04, RELEASE)
		end
	end)
	button.MouseLeave:Connect(function()
		if over then
			over = false
			to(1, RELEASE)
		end
	end)
	-- Отпустить палец могут и мимо кнопки: тогда MouseButton1Up не приходит, и она навсегда
	-- осталась бы сжатой, меньше соседних. Поэтому ждём конец самого касания, а с геймпада и
	-- клавиатуры — конец нажатия на выбранную кнопку.
	button.MouseButton1Down:Connect(function()
		Ui.sound("click")
		to(0.92, PRESS)
		local ended: RBXScriptConnection
		ended = UserInputService.InputEnded:Connect(function(input: InputObject)
			local kind, key = input.UserInputType, input.KeyCode
			if
				kind == Enum.UserInputType.MouseButton1
				or kind == Enum.UserInputType.Touch
				or key == Enum.KeyCode.ButtonA
				or key == Enum.KeyCode.Return
			then
				ended:Disconnect()
				to(if over then 1.04 else 1, RELEASE)
			end
		end)
	end)
end

-- Квадратная кнопка меню: крупный значок вылезает сверху, подпись у нижнего края.
function Ui.tile(icon: string, text: string, theme: any, props: { [string]: any }): TextButton
	props.Theme = theme
	props.Text = text
	local button = Ui.button(props)
	local side = button.Size.X.Offset
	local large = math.min(side * 0.8, button.Size.Y.Offset * 0.78)
	Ui.icon(icon, {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, button.Size.Y.Offset * 0.36),
		Size = UDim2.fromOffset(large, large),
		ZIndex = 4,
		Parent = button,
	})
	for _, name in { "Caption", "Shade" } do
		local label = button:FindFirstChild(name) :: TextLabel
		label.Position = UDim2.new(0.5, 0, 1, if name == "Shade" then -22 else -24)
		label.Size = UDim2.new(1, -6, 0, side * 0.24)
	end
	return button
end

-- Красный кружок «!» на кнопке: есть что сделать.
function Ui.badge(parent: GuiObject): Frame
	local dot = Ui.new("Frame", {
		Name = "Badge",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -5, 0, 5),
		Size = UDim2.fromOffset(30, 30),
		BackgroundColor3 = Ui.WHITE,
		Visible = false,
		ZIndex = 8,
		Parent = parent,
	})
	Ui.round(dot, UDim.new(0.5, 0))
	Ui.border(dot, rgb(30, 4, 10), 2.6)
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = two(rgb(255, 82, 96), rgb(222, 10, 34)),
		Parent = dot,
	})
	Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.48),
		Size = UDim2.fromScale(0.8, 0.8),
		FontFace = Ui.GOTHAM,
		Text = "!",
		Edge = rgb(60, 4, 14),
		Outline = 2,
		ZIndex = 9,
		Parent = dot,
	})
	local pulse = Ui.new("UIScale", { Parent = dot })
	local info = TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	Ui.loop(pulse, info, { Scale = 1.16 })
	return dot
end

-- Плашки, ячейки и карточки ------------------------------------------------------------------------

-- Тёмная плашка: значок слева и надпись. Возвращает и метку с надписью.
function Ui.pill(icon: string, props: { [string]: any }): (Frame, TextLabel)
	props.BackgroundColor3 = rgb(28, 36, 44)
	props.BackgroundTransparency = props.BackgroundTransparency or 0.12
	local frame = Ui.new("Frame", props)
	local high = frame.Size.Y.Offset
	Ui.round(frame, UDim.new(0.5, 0))
	Ui.border(frame, rgb(10, 12, 16), 2.5)
	Ui.icon(icon, {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, high * 0.5, 0.5, -1),
		Size = UDim2.fromOffset(high * 1.18, high * 1.18),
		Rotation = -8,
		ZIndex = 3,
		Parent = frame,
	})
	local text = Ui.label({
		Name = "Value",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, high * 1.12, 0.5, -1),
		Size = UDim2.new(1, -high * 1.12 - 10, 0.68, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		FontFace = Ui.GOTHAM,
		Outline = 2,
		ZIndex = 3,
		Parent = frame,
	})
	return frame, text
end

-- Утопленная тёмная панель.
function Ui.inset(props: { [string]: any }): Frame
	props.BackgroundColor3 = props.BackgroundColor3 or rgb(20, 30, 36)
	props.BackgroundTransparency = props.BackgroundTransparency or 0.12
	local frame = Ui.new("Frame", props)
	Ui.corner(frame, 6)
	Ui.border(frame, rgb(8, 12, 14), 2.5)
	local line = inner(frame, 3, 1.2, 0.45, 1)
	Ui.corner(line, 4)
	line.UIStroke.Color = rgb(75, 125, 145)
	return frame
end

-- Цветная панель со штырьками: шапка награды, крупная карточка.
function Ui.panel(props: { [string]: any }, tone: ColorSequence): Frame
	props.BackgroundColor3 = Ui.WHITE
	local frame = Ui.new("Frame", props)
	Ui.corner(frame, 6)
	Ui.border(frame, Ui.INK, 3)
	Ui.new("UIGradient", { Rotation = 90, Color = tone, Parent = frame })
	Ui.studs(frame, 1, 0.62)
	Ui.corner(inner(frame, 3, 1.4, 0.35, 1), 4)
	return frame
end

-- Крутящиеся лучи за наградой.
function Ui.sun(
	parent: Instance,
	color: Color3,
	clear: number,
	props: { [string]: any }
): ImageLabel
	props.AnchorPoint = Vector2.new(0.5, 0.5)
	props.Position = props.Position or UDim2.fromScale(0.5, 0.5)
	props.ImageColor3 = color
	props.ImageTransparency = clear
	props.Parent = parent
	local image = Ui.fx("rays", props)
	Ui.loop(image, TweenInfo.new(24, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), {
		Rotation = 360,
	})
	return image
end

-- Тёмная ячейка предмета: чёрная рамка, светлая линия, внутри клади что угодно с ZIndex от 2.
-- Возвращает кнопку и функцию «выбрана» (лаймовая рамка).
function Ui.slot(props: { [string]: any }): (TextButton, (boolean) -> ())
	props.Text = ""
	props.AutoButtonColor = false
	props.BackgroundColor3 = rgb(20, 18, 16)
	props.BackgroundTransparency = 0.35
	props.BorderSizePixel = 0
	local slot = Ui.new("TextButton", props)
	Ui.border(slot, rgb(4, 3, 2), 3)
	local line = inner(slot, 4, 1.6, 0.15, 6)
	local stroke: UIStroke = line.UIStroke
	Ui.springy(slot)
	return slot,
		function(on: boolean)
			stroke.Color = if on then rgb(180, 255, 25) else rgb(235, 232, 228)
			stroke.Thickness = if on then 3.4 else 1.6
			stroke.Transparency = if on then 0 else 0.15
		end
end

-- Широкая тёмная карточка с двойной рамкой: товар в магазине.
function Ui.card(props: { [string]: any }): Frame
	props.BackgroundColor3 = rgb(30, 34, 38)
	props.BackgroundTransparency = 0.45
	props.BorderSizePixel = 0
	local card = Ui.new("Frame", props)
	Ui.border(card, rgb(4, 4, 4), 2.5)
	inner(card, 3, 2, 0.3, 1)
	return card
end

-- Кнопки меню. На телефоне и планшете — двумя парами в верхних углах, середина экрана и место под
-- большими пальцами свободны (владелец, 25.12.2026): слева, под деньгами, — где тратить и зарабатывать
-- (удочки, заказы), справа — своя коллекция (рыбы, индекс). На компьютере и приставке все четыре стоят
-- крупным квадратом слева посередине (владелец, 27.12.2026).
type Side = "left" | "right"
local docks: { [Side]: Frame } = {}
local TILE, TILE_GAP = Vector2.new(86, 80), 8
local DOCK_WIDTH = TILE.X * 2 + TILE_GAP
Ui.STATS_HIGH = 98 -- деньги, сила и глубина в левом углу; кнопки сразу под ними

-- От полосы Roblox до худа.
function Ui.top(): number
	return layout.top
end

Ui.corners = {} :: { GuiObject } -- что ещё стоит в углах: деньги, сила, глубина

-- От края экрана до худа. У телефона с вырезом Roblox сам отступает от краёв примерно на 60 точек, а
-- вырезу хватает 48, и то лишь посередине высоты. Берём часть этого поля себе: справа больше, там
-- кнопки в самом углу, выше выреза. Весь экран видит только слой без отступов — по нему и меряем.
local probe: ScreenGui? = nil
function Ui.edge(gui: ScreenGui, corner: boolean?): number
	-- Вырез бывает только у телефона: остальным хватает обычного поля.
	if platform ~= "phone" then
		return layout.edge
	end
	local whole = probe
	if not whole then
		local fresh = Ui.screen("ScreenProbe", 0)
		fresh.ScreenInsets = Enum.ScreenInsets.None
		probe, whole = fresh, fresh
		-- Слой узнаёт новый размер экрана позже остальных: тогда расставляем ещё раз.
		fresh:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			for _, place in placers do
				place()
			end
		end)
	end
	local wide = gui.AbsoluteSize.X
	local spare = if wide > 0 then ((whole :: ScreenGui).AbsoluteSize.X - wide) / 2 else 0
	return if spare < 40 then layout.edge elseif corner then -20 else -9
end

function Ui.dockEnd(): number
	return layout.edge + DOCK_WIDTH * current * layout.dock
end

local function dock(side: Side): Frame
	local ready = docks[side]
	if ready then
		return ready
	end
	local right = side == "right"
	local gui = Ui.screen(if right then "DockRight" else "DockLeft", 3)
	gui.ClipToDeviceSafeArea = false -- кнопки чуть заходят на поле у выреза
	local frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(if right then 1 else 0, 0),
		Size = UDim2.fromOffset(DOCK_WIDTH, TILE.Y),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.scaled(frame, true)
	docks[side] = frame
	local function place()
		local k = current * layout.dock
		if layout.menu == "side" then
			-- Квадрат 2×2: левая пара сверху, правая под ней. Не выше денег в углу.
			local tall = (TILE.Y * 2 + TILE_GAP) * k
			local under = layout.top + Ui.STATS_HIGH * current + 14
			local y = math.max((gui.AbsoluteSize.Y - tall) / 2, under)
			frame.AnchorPoint = Vector2.zero
			frame.Position =
				UDim2.fromOffset(Ui.edge(gui), y + (if right then (TILE.Y + TILE_GAP) * k else 0))
			return
		end
		frame.AnchorPoint = Vector2.new(if right then 1 else 0, 0)
		if right then
			-- На телефоне полоса Roblox справа пустая (список игроков выключен): кнопки встают на неё.
			local y = if layout.raised then 8 - GuiService:GetGuiInset().Y else layout.top
			frame.Position = UDim2.new(1, -Ui.edge(gui, true), 0, y)
		else
			frame.Position = UDim2.fromOffset(
				Ui.edge(gui),
				layout.top + Ui.STATS_HIGH * current + (if layout.raised then 0 else 8)
			)
		end
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	Ui.placed(place)
	return frame
end

-- Узкая кнопка с одной надписью под парой кнопок меню.
function Ui.dockNote(side: Side, text: string): TextButton
	return Ui.button({
		Position = UDim2.fromOffset(0, TILE.Y + TILE_GAP),
		Size = UDim2.fromOffset(DOCK_WIDTH, 40),
		Theme = "gray",
		Text = text,
		Parent = dock(side),
	})
end

-- Кнопка меню: сторона экрана и место в паре, 1 или 2. Все одного размера.
function Ui.dockTile(side: Side, place: number, icon: string, text: string, theme: any): TextButton
	return Ui.tile(icon, text, theme, {
		Position = UDim2.fromOffset((place - 1) * (TILE.X + TILE_GAP), 0),
		Size = UDim2.fromOffset(TILE.X, TILE.Y),
		Parent = dock(side),
	})
end

-- Модель в рамке: рыба или удочка крутится в окне магазина и списках.
function Ui.showcase(props: { [string]: any }, spin: number): (ViewportFrame, (Model?) -> ())
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Ambient = Color3.fromRGB(190, 200, 222)
	props.LightColor = Color3.fromRGB(255, 250, 238)
	props.LightDirection = Vector3.new(-0.5, -1, -0.7)
	local view = Ui.new("ViewportFrame", props)
	local world = Ui.new("WorldModel", { Parent = view })
	local camera = Ui.new("Camera", { FieldOfView = 24, Parent = view })
	view.CurrentCamera = camera
	local shown: Model? = nil
	local function show(model: Model?)
		world:ClearAllChildren()
		shown = model
		if not model then
			return
		end
		model:PivotTo(CFrame.new())
		model.Parent = world
		local center, size = model:GetBoundingBox()
		-- Рыба смотрит в −Z: камера спереди-сбоку, модель во весь кадр по длине или по высоте.
		local room = view.AbsoluteSize
		local aspect = if room.Y > 0 then math.max(0.6, room.X / room.Y) else 1.35
		local wide = if spin == 0
			then size.X * 0.78 + size.Z * 0.62
			else Vector3.new(size.X, 0, size.Z).Magnitude
		local half = math.max(size.Y * 0.62, wide * 0.56 / aspect)
		local away = half / math.tan(math.rad(12)) + size.Magnitude * 0.25
		camera.CFrame = CFrame.lookAt(
			center.Position + Vector3.new(-0.62, 0.22, -0.78).Unit * away,
			center.Position
		)
	end
	if spin ~= 0 then
		task.spawn(function()
			local angle = 0
			while view.Parent do
				local dt = task.wait()
				local model = shown
				if model and view.AbsoluteSize.X > 0 then
					angle += spin * dt
					model:PivotTo(CFrame.Angles(0, angle, 0))
				end
			end
		end)
	end
	return view, show
end

-- Окно -------------------------------------------------------------------------------------------

export type Window = {
	frame: Frame, -- всё окно, его и показывать
	board: Frame, -- тёмное стекло под шапкой: сюда класть содержимое
	title: TextLabel,
	show: (visible: boolean) -> (),
	scale: () -> number, -- во сколько раз окно сжато под экран
	closed: { () -> () }, -- что ещё сделать, когда окно закрылось
}

local HEADERS: { [string]: ColorSequence } = {
	blue = seq({ { 0, rgb(124, 214, 255) }, { 0.5, rgb(58, 166, 255) }, { 1, rgb(26, 112, 238) } }),
	gold = seq({ { 0, rgb(255, 222, 80) }, { 0.5, rgb(255, 170, 30) }, { 1, rgb(245, 120, 10) } }),
	pink = seq({ { 0, rgb(255, 100, 180) }, { 0.5, rgb(255, 40, 110) }, { 1, rgb(225, 20, 60) } }),
	aqua = seq({ { 0, rgb(150, 255, 236) }, { 0.5, rgb(40, 214, 214) }, { 1, rgb(10, 150, 190) } }),
}

local opened: Window? = nil
local BASE_FOV, ZOOM = 70, 8

-- Что прятать, пока открыто окно: полоса цели лежит ровно под его шапкой.
Ui.underWindow = {} :: { GuiObject }

-- Мир за окном размыт и чуть дальше. instant — вернуть сразу: начинается катсцена.
local blur: BlurEffect? = nil
local softening: { Tween } = {}
local function soften(on: boolean, instant: boolean?)
	local effect = blur
	if not effect then
		effect = Ui.new("BlurEffect", { Name = "MenuBlur", Size = 0, Parent = Lighting })
		blur = effect
	end
	for _, item in Ui.underWindow do
		item.Visible = not on
	end
	local camera = workspace.CurrentCamera
	for _, tween in softening do
		tween:Cancel()
	end
	table.clear(softening)
	if instant then
		(effect :: BlurEffect).Size = if on then 16 else 0
		camera.FieldOfView = if on then BASE_FOV + ZOOM else BASE_FOV
		return
	end
	local info = TweenInfo.new(0.22, Enum.EasingStyle.Quad)
	local soft = TweenService:Create(effect :: BlurEffect, info, { Size = if on then 16 else 0 })
	soft:Play()
	table.insert(softening, soft)
	if camera.CameraType == Enum.CameraType.Custom then
		local zoom = TweenService:Create(camera, info, {
			FieldOfView = if on then BASE_FOV + ZOOM else BASE_FOV,
		})
		zoom:Play()
		table.insert(softening, zoom)
	end
end

function Ui.hasWindow(): boolean
	return opened ~= nil
end

-- Закрыть открытое окно, если есть: началась катсцена или открывается другое.
function Ui.closeWindow(instant: boolean?)
	local window = opened
	if window then
		window.show(false)
	end
	-- Даже если окно уже закрыто: обзор мог не успеть вернуться.
	if instant then
		soften(false, true)
	end
end

-- side — сколько места занять справа от окна: туда ложатся вкладки.
function Ui.window(
	gui: ScreenGui,
	title: string,
	icon: string,
	width: number,
	height: number,
	header: string,
	side: number?
): Window
	local extra = side or 0
	gui.IgnoreGuiInset = true -- окну нужен весь экран: на телефоне верхняя полоса съедает 58 точек
	local HEAD_TALL = 78
	local frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(width + extra, height),
		BackgroundTransparency = 1,
		Visible = false,
		Active = true, -- нажатие на окно не проходит к кнопкам под ним
		Parent = gui,
	})
	-- Окно всегда целиком на экране: на низком телефоне уменьшается сильнее остального.
	local scale = Ui.new("UIScale", { Parent = frame })
	local function room(): number
		local area = gui.AbsoluteSize
		-- Меню сбоку: окно встаёт рядом с ним, чтобы кнопки и деньги оставались видны.
		local beside = if layout.menu == "side"
			then math.max(1, (area.X - 2 * Ui.dockEnd() - 4) / (width + extra))
			else math.huge
		return math.clamp(
			math.min(
				current,
				beside,
				(area.Y - 8) / (height + 24),
				(area.X - 16) / (width + extra + 24)
			),
			0.4,
			layout.window
		)
	end
	local function place()
		scale.Scale = room()
		frame.Position = UDim2.new(0.5, 0, 0.5, 6 * scale.Scale) -- значок шапки выступает сверху
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	Ui.placed(place)

	local body = Ui.new("Frame", {
		Name = "Body",
		Position = UDim2.fromOffset(2, HEAD_TALL),
		Size = UDim2.fromOffset(width - 4, height - HEAD_TALL),
		BackgroundColor3 = rgb(8, 18, 28),
		BackgroundTransparency = 0.38,
		BorderSizePixel = 0,
		Active = true,
		Parent = frame,
	})
	Ui.border(body, rgb(2, 4, 3), 2.5)
	inner(body, 3, 1.5, 0.62, 1)
	local board = Ui.new("Frame", {
		Name = "Board",
		Position = UDim2.fromOffset(12, HEAD_TALL + 10),
		Size = UDim2.fromOffset(width - 24, height - HEAD_TALL - 20),
		BackgroundTransparency = 1,
		ZIndex = 2,
		Parent = frame,
	})
	local head = Ui.new("Frame", {
		Name = "Head",
		Size = UDim2.fromOffset(width, HEAD_TALL),
		BackgroundColor3 = rgb(7, 5, 5),
		BorderSizePixel = 0,
		Active = true,
		ZIndex = 3,
		Parent = frame,
	})
	Ui.corner(head, 4)
	local face = Ui.new("Frame", {
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(1, -4, 1, -4),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		Parent = head,
	})
	Ui.new("UIGradient", { Rotation = 90, Color = HEADERS[header] or HEADERS.blue, Parent = face })
	reflect(face, HEAD, 78.6, Ui.WHITE, 0)
	Ui.studs(face, 2)
	inner(face, 2, 1, 0.3, 3)
	inner(face, 4, 1, 0.72, 3)
	Ui.icon(icon, {
		Name = "Icon",
		Position = UDim2.fromOffset(-16, -16),
		Size = UDim2.fromOffset(100, 100),
		Rotation = -10,
		ZIndex = 5,
		Parent = head,
	})
	local text = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(92, 37),
		Size = UDim2.fromOffset(width - 180, 50),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = title,
		Edge = rgb(10, 22, 40),
		Outline = 4,
		ZIndex = 4,
		Parent = head,
	})
	Ui.extrude(text, rgb(10, 22, 40), 3)
	local close = Ui.button({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(width - 41, 37),
		Size = UDim2.fromOffset(56, 56),
		Theme = "close",
		Glossy = true,
		Text = "X",
		TextHeight = 0.66,
		ZIndex = 5,
		Parent = head,
	})
	local self: Window
	self = {
		frame = frame,
		board = board,
		title = text,
		scale = room,
		closed = {},
		show = function(visible: boolean)
			if visible == frame.Visible then
				return
			end
			if visible then
				Ui.closeWindow() -- одно окно за раз
				opened = self
			elseif opened == self then
				opened = nil
			end
			frame.Visible = visible
			soften(visible)
			-- Узкий экран: окно накрывает углы худа, прячем их целиком — половина цифр хуже, чем ничего.
			local left = (gui.AbsoluteSize.X - (width + extra) * room()) / 2
			local free = not visible or left > Ui.dockEnd()
			for _, item in docks do
				item.Visible = free
			end
			for _, item in Ui.corners do
				item.Visible = free
			end
			if visible then
				Ui.sound("open")
				place()
				scale.Scale = room() * 0.86
				TweenService:Create(
					scale,
					TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = room() }
				):Play()
			else
				Ui.sound("close")
				for _, action in self.closed do
					action()
				end
			end
		end,
	}
	close.Activated:Connect(function()
		self.show(false)
	end)
	return self
end

-- Прокрутка внутри окна. cell — размер ячейки сетки; без него — строки сверху вниз.
function Ui.list(props: { [string]: any }, gap: number, cell: Vector2?): ScrollingFrame
	props.BackgroundTransparency = 1
	props.BorderSizePixel = 0
	props.ScrollBarThickness = 8
	props.ScrollBarImageColor3 = Ui.WHITE
	props.ScrollBarImageTransparency = 0.45
	props.VerticalScrollBarInset = Enum.ScrollBarInset.Always
	props.AutomaticCanvasSize = Enum.AutomaticSize.Y
	props.CanvasSize = UDim2.new()
	local list = Ui.new("ScrollingFrame", props)
	Ui.new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 10),
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		Parent = list,
	})
	if cell then
		Ui.new("UIGridLayout", {
			CellSize = UDim2.fromOffset(cell.X, cell.Y),
			CellPadding = UDim2.fromOffset(gap, gap),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = list,
		})
	else
		Ui.new("UIListLayout", {
			Padding = UDim.new(0, gap),
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = list,
		})
	end
	return list
end

-- Шкала ------------------------------------------------------------------------------------------

-- Плавное число для шкал: каждый кадр подтягивается к цели, разгоняясь и тормозя, без рывков.
-- seconds — примерно за сколько доходит; snap ставит сразу на место.
export type Glide = (target: number, dt: number, snap: boolean?) -> number

function Ui.glide(seconds: number): Glide
	local at, speed = 0, 0
	return function(target: number, dt: number, snap: boolean?): number
		if snap then
			at, speed = target, 0
			return at
		end
		local k = 2 / seconds
		local x = k * dt
		local damp = 1 / (1 + x + 0.48 * x * x + 0.235 * x * x * x)
		local gap = at - target
		local push = (speed + k * gap) * dt
		speed = (speed - k * push) * damp
		at = target + (gap + push) * damp
		return at
	end
end

export type Bar = { frame: Frame, fill: Frame, set: (share: number, color: Color3?) -> () }

function Ui.bar(props: { [string]: any }, color: Color3): Bar
	props.BackgroundColor3 = rgb(14, 22, 26)
	props.BackgroundTransparency = 0.08
	local frame = Ui.new("Frame", props)
	Ui.corner(frame, 6)
	Ui.border(frame, rgb(8, 12, 14), 2.5)
	local fill = Ui.new("Frame", {
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(0, 0, 1, -4),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = frame,
	})
	Ui.corner(fill, 4)
	-- Заливка гладкая, без штырьков (владелец, 25.12.2026).
	local tone = Ui.new("UIGradient", { Rotation = 90, Parent = fill })
	local painted: Color3? = nil
	local function paint(tint: Color3)
		if tint == painted then
			return
		end
		painted = tint
		tone.Color = seq({
			{ 0, tint:Lerp(Ui.WHITE, 0.42) },
			{ 0.5, tint },
			{ 1, Ui.deep(tint, 0.24) },
		})
	end
	paint(color)
	local gloss = Ui.new("Frame", {
		Position = UDim2.fromOffset(3, 2),
		Size = UDim2.new(1, -6, 0.26, 0),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = fill,
	})
	Ui.corner(gloss, 3)
	return {
		frame = frame,
		fill = fill,
		set = function(share: number, tint: Color3?)
			local k = math.clamp(share, 0, 1)
			fill.Size = UDim2.new(k, -4 * k, 1, -4)
			if tint then
				paint(tint)
			end
		end,
	}
end

return Ui
