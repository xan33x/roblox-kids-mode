--!strict
-- Мультяшный интерфейс: общий стиль всех экранов. Толстый тёмный контур, яркие объёмные
-- кнопки с «губой» снизу, круглый шрифт, свои 3D-значки (art/ui/icons.py).
-- Размеры в коде — для экрана высотой от 560 точек; на телефоне всё уменьшается,
-- но не меньше 0,6, чтобы кнопки оставались удобными для пальца.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Ui = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

Ui.FONT = Enum.Font.FredokaOne
Ui.WHITE = Color3.new(1, 1, 1)
Ui.INK = rgb(27, 35, 72) -- контур и тёмный текст
Ui.PANEL = rgb(46, 104, 214) -- окна
Ui.BOARD = rgb(226, 243, 255) -- светлая доска внутри окна
Ui.CARD = rgb(255, 255, 255)
Ui.ACCENT = rgb(255, 205, 50)
Ui.GOOD = rgb(92, 220, 96)
Ui.BAD = rgb(255, 84, 92)
Ui.BLUE = rgb(66, 170, 255)
Ui.ORANGE = rgb(255, 150, 44)
Ui.PURPLE = rgb(158, 104, 255)
Ui.PINK = rgb(255, 98, 168)
Ui.GREY = rgb(148, 158, 186)

-- Атлас значков 4×4 по 256 точек, порядок — как ICONS в art/ui/icons.py.
Ui.ATLAS = "rbxassetid://119303969434934"
local ATLAS_SMALL = "rbxassetid://98993914161260" -- те же значки, клетки по 96
local ICONS = {
	"coin",
	"cash",
	"dumbbell",
	"anchor",
	"rod",
	"book",
	"fish",
	"flame",
	"clover",
	"trophy",
	"lock",
	"hand",
	"bolt",
	"bag",
	"gem",
	"crown",
}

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

local scales: { UIScale } = {}
local current = 1

local function refresh()
	local camera = workspace.CurrentCamera
	current = math.clamp(camera.ViewportSize.Y / 560, 0.6, 1)
	for _, s in scales do
		s.Scale = current
	end
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(refresh)
refresh()

function Ui.scale(): number
	return current
end

-- Масштабирует элемент под высоту экрана.
function Ui.scaled(target: GuiObject): UIScale
	local s = target:FindFirstChildOfClass("UIScale")
	local scale: UIScale = if s then s else Ui.new("UIScale", { Parent = target })
	scale.Scale = current
	table.insert(scales, scale)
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

-- Формы ------------------------------------------------------------------------------------------

function Ui.corner(parent: Instance, radius: number)
	Ui.new("UICorner", { CornerRadius = UDim.new(0, radius), Parent = parent })
end

-- Скругление: если у элемента уже есть UICorner (его ставит Ui.button), меняет его радиус.
function Ui.round(parent: Instance, radius: UDim)
	local corner = parent:FindFirstChildOfClass("UICorner")
	if corner then
		corner.CornerRadius = radius
	else
		Ui.new("UICorner", { CornerRadius = radius, Parent = parent })
	end
end

-- Контур по краю элемента, без обводки текста.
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
		Parent = parent,
	})
end
Ui.stroke = Ui.border

-- Мягкий объём: сверху светлее, снизу темнее. lip — доля «губы» снизу, 0 — без неё.
function Ui.volume(parent: Instance, lip: number)
	local keys = {
		ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
		ColorSequenceKeypoint.new(math.max(0.01, 1 - lip - 0.01), Color3.new(0.95, 0.95, 0.97)),
	}
	if lip > 0 then
		table.insert(keys, ColorSequenceKeypoint.new(1 - lip, Color3.new(0.72, 0.7, 0.8)))
		table.insert(keys, ColorSequenceKeypoint.new(1, Color3.new(0.72, 0.7, 0.8)))
	else
		keys[2] = ColorSequenceKeypoint.new(1, Color3.new(0.9, 0.9, 0.95))
	end
	Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(keys), Parent = parent })
end

-- Блик в верхней части, как на пластике.
function Ui.shine(parent: Instance, radius: number, z: number?)
	local shine = Ui.new("Frame", {
		Name = "Shine",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.new(1, -12, 0.36, 0),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 0.72,
		BorderSizePixel = 0,
		ZIndex = z or 1,
		Parent = parent,
	})
	Ui.corner(shine, radius)
end

-- Текст и значки ---------------------------------------------------------------------------------

-- Свои поля: Outline — толщина контура (0 — без него), Ink — тёмный текст без контура.
function Ui.label(props: { [string]: any }): TextLabel
	local outline = props.Outline
	local ink = props.Ink
	props.Outline, props.Ink = nil, nil
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or Ui.FONT
	props.TextScaled = if props.TextScaled == nil then true else props.TextScaled
	props.TextColor3 = props.TextColor3 or (if ink then Ui.INK else Ui.WHITE)
	props.TextStrokeTransparency = 1
	local label = Ui.new("TextLabel", props)
	local width = if outline then outline elseif ink then 0 else 2.5
	if width > 0 then
		Ui.new("UIStroke", {
			Name = "Outline",
			Color = Ui.INK,
			Thickness = math.max(1.2, width * current),
			LineJoinMode = Enum.LineJoinMode.Round,
			Parent = label,
		})
	end
	return label
end

function Ui.icon(name: string, props: { [string]: any }): ImageLabel
	local index = (table.find(ICONS, name) or 1) - 1
	-- Flip — отразить: рыба и рука нарисованы лицом влево.
	local flip = props.Flip
	props.Flip = nil
	props.BackgroundTransparency = 1
	props.Image = Ui.ATLAS
	props.ImageRectSize = Vector2.new(if flip then -256 else 256, 256)
	props.ImageRectOffset =
		Vector2.new(index % 4 * 256 + (if flip then 256 else 0), index // 4 * 256)
	props.ScaleType = Enum.ScaleType.Fit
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
local BIOMES = "rbxassetid://108127337446619"
function Ui.biome(zone: number, radius: number, shift: number, props: { [string]: any }): ImageLabel
	local column, row = (zone - 1) % 2, (zone - 1) // 2
	props.BackgroundTransparency = 1
	props.Image = BIOMES
	props.ImageRectSize = Vector2.new(440, 337)
	props.ImageRectOffset = Vector2.new(column * 512 + (2 + 68 * shift) // 1, row * 341 + 2)
	props.ScaleType = Enum.ScaleType.Crop
	local image = Ui.new("ImageLabel", props)
	Ui.corner(image, radius)
	return image
end

-- Объёмная кнопка. Надпись лежит в отдельной метке «Caption» и следит за Text, поэтому
-- снаружи это обычный TextButton. Icon — значок слева (или по центру, если текста нет).
function Ui.button(props: { [string]: any }): TextButton
	local icon = props.Icon
	local radius = props.Radius or 16
	props.Icon, props.Radius = nil, nil
	props.Font = props.Font or Ui.FONT
	props.Text = props.Text or ""
	props.TextTransparency = 1
	props.TextSize = 1
	props.AutoButtonColor = false
	props.BorderSizePixel = 0
	local button: TextButton = Ui.new("TextButton", props)
	Ui.corner(button, radius)
	Ui.border(button, Ui.INK, 4)
	Ui.volume(button, 0.12)
	Ui.shine(button, math.max(6, radius - 5))
	local caption = Ui.label({
		Name = "Caption",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = if icon then UDim2.new(0.5, 18, 0.46, 0) else UDim2.fromScale(0.5, 0.46),
		Size = if icon then UDim2.new(1, -62, 0.62, 0) else UDim2.new(1, -18, 0.66, 0),
		Text = button.Text,
		ZIndex = 3,
		Parent = button,
	})
	button:GetPropertyChangedSignal("Text"):Connect(function()
		caption.Text = button.Text
	end)
	if icon then
		Ui.icon(icon, {
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 5, 0.46, 0),
			Size = UDim2.new(0, 44, 0.86, 0),
			ZIndex = 3,
			Parent = button,
		})
	end
	-- Нажатие: кнопка вдавливается и пружинит назад.
	local scale = Ui.new("UIScale", { Parent = button })
	local rest = 1
	button.MouseButton1Down:Connect(function()
		rest = scale.Scale
		scale.Scale = rest * 0.9
	end)
	local function release()
		if scale.Scale < rest then
			TweenService:Create(
				scale,
				TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = rest }
			):Play()
		end
	end
	button.MouseButton1Up:Connect(release)
	button.MouseLeave:Connect(release)
	return button
end

-- Тот же цвет темнее и гуще: низ кнопки, гнездо значка.
function Ui.deep(color: Color3, k: number): Color3
	local h, s, v = color:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * (1 + 0.25 * k)), v * (1 - k))
end

-- «Леденец»: переход цвета, узор, светлый ободок и блик. Всё содержимое — с ZIndex от 2.
-- sheen — раз в несколько секунд по поверхности пробегает отсвет.
function Ui.candy(parent: GuiObject, color: Color3, radius: UDim, pattern: string?, sheen: boolean?)
	parent.BackgroundColor3 = Ui.WHITE
	parent.BorderSizePixel = 0
	Ui.round(parent, radius)
	local old = parent:FindFirstChildOfClass("UIGradient")
	if old then
		old:Destroy()
	end
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, color:Lerp(Ui.WHITE, 0.3)),
			ColorSequenceKeypoint.new(0.45, color),
			ColorSequenceKeypoint.new(1, Ui.deep(color, 0.3)),
		}),
		Parent = parent,
	})
	local function film(props: { [string]: any }): Frame
		props.BorderSizePixel = 0
		props.Parent = parent
		local frame = Ui.new("Frame", props)
		Ui.round(frame, radius)
		return frame
	end
	if pattern then
		local image = Ui.pattern(pattern, {
			Size = UDim2.fromScale(1, 1),
			ImageTransparency = 0.86,
			Parent = parent,
		})
		Ui.round(image, radius)
	end
	-- Блик: верхняя половина светлее, к середине гаснет.
	local gloss = film({
		Name = "Gloss",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 3),
		Size = UDim2.new(1, -8, 0.46, 0),
		BackgroundColor3 = Ui.WHITE,
	})
	Ui.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0.42, 0.94),
		Parent = gloss,
	})
	local rim = film({
		Name = "Rim",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -5, 1, -5),
		BackgroundTransparency = 1,
	})
	local line = Ui.new("UIStroke", { Thickness = 2, Color = Ui.WHITE, Parent = rim })
	Ui.new("UIGradient", {
		Rotation = 90,
		Transparency = NumberSequence.new(0.25, 0.85),
		Parent = line,
	})
	if sheen then
		local flash = film({
			Name = "Sheen",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = Ui.WHITE,
		})
		local band = Ui.new("UIGradient", {
			Rotation = 24,
			Offset = Vector2.new(-1, 0),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.4, 1),
				NumberSequenceKeypoint.new(0.5, 0.4),
				NumberSequenceKeypoint.new(0.6, 1),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = flash,
		})
		local info =
			TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, false, 4.5)
		Ui.loop(band, info, { Offset = Vector2.new(1, 0) })
	end
end

-- Круглое гнездо со значком: значок целиком внутри, за край ничего не торчит.
function Ui.socket(icon: string, color: Color3, props: { [string]: any }): Frame
	props.BackgroundColor3 = Ui.deep(color, 0.68):Lerp(Ui.INK, 0.35)
	props.SizeConstraint = Enum.SizeConstraint.RelativeYY
	local socket = Ui.new("Frame", props)
	Ui.round(socket, UDim.new(0.5, 0))
	Ui.new("UIStroke", {
		Color = color:Lerp(Ui.WHITE, 0.55),
		Thickness = 2,
		Transparency = 0.15,
		Parent = socket,
	})
	Ui.fx("glow", {
		Size = UDim2.fromScale(1, 1),
		ImageColor3 = color:Lerp(Ui.WHITE, 0.35),
		ImageTransparency = 0.3,
		Parent = socket,
	})
	local image = Ui.icon(icon, {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		ZIndex = 2,
		Parent = socket,
	})
	-- Чёткие размеры: при уменьшении Roblox берёт копию картинки вдвое мельче, поэтому значок
	-- ставим ровно в одну из ступеней: 128, 64, 32 — большой атлас, 96, 48, 24 — мелкий.
	local index = (table.find(ICONS, icon) or 1) - 1
	local function fit()
		local room = socket.AbsoluteSize.Y
		for _, step in { 128, 96, 64, 48, 32, 24, 16 } do
			if step <= room * 0.95 or step == 16 then
				local small = step % 24 == 0
				local cell = if small then 96 else 256
				image.Image = if small then ATLAS_SMALL else Ui.ATLAS
				image.ImageRectSize = Vector2.new(cell, cell)
				image.ImageRectOffset = Vector2.new(index % 4 * cell, index // 4 * cell)
				image.Size = UDim2.fromScale(step / math.max(room, 1), step / math.max(room, 1))
				return
			end
		end
	end
	socket:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return socket
end

-- Кнопка-плитка: крупный значок на лучах, подпись на тёмной плашке внизу.
function Ui.iconButton(
	icon: string,
	text: string,
	color: Color3,
	props: { [string]: any }
): TextButton
	props.BackgroundColor3 = color
	props.Text = text
	props.Radius = 20
	local button = Ui.button(props)
	local shine = button:FindFirstChild("Shine")
	if shine then
		shine:Destroy()
	end
	Ui.candy(button, color, UDim.new(0.2, 0), "bubbles", true)
	Ui.fx("rays", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.38),
		Size = UDim2.fromScale(1.05, 1.05),
		ImageTransparency = 0.6,
		Parent = button,
	})
	Ui.icon(icon, {
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.06),
		Size = UDim2.fromScale(0.64, 0.64),
		ZIndex = 2,
		Parent = button,
	})
	local plate = Ui.new("Frame", {
		Name = "Plate",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -5),
		Size = UDim2.new(1, -10, 0.27, 0),
		BackgroundColor3 = Ui.deep(color, 0.55),
		BackgroundTransparency = 0.15,
		ZIndex = 2,
		Parent = button,
	})
	Ui.round(plate, UDim.new(0.5, 0))
	local caption = button:FindFirstChild("Caption") :: TextLabel
	caption.AnchorPoint = Vector2.new(0.5, 1)
	caption.Position = UDim2.new(0.5, 0, 1, -7)
	caption.Size = UDim2.new(1, -20, 0.23, 0)
	return button
end

-- Пилюля: значок в гнезде слева, число справа. Возвращает метку с числом.
-- Pattern — узор (coins, bubbles, waves), Sheen — отсвет.
function Ui.pill(icon: string, color: Color3, props: { [string]: any }): (Frame, TextLabel)
	local pattern, sheen = props.Pattern or "bubbles", props.Sheen
	props.Pattern, props.Sheen = nil, nil
	local frame = Ui.new("Frame", props)
	Ui.candy(frame, color, UDim.new(0.5, 0), pattern, sheen)
	Ui.border(frame, Ui.INK, 4)
	local socket = Ui.socket(icon, color, {
		Name = "Socket",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 5, 0.5, 0),
		Size = UDim2.new(1, -10, 1, -10),
		ZIndex = 2,
		Parent = frame,
	})
	local text = Ui.label({
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.new(1, -54, 0.68, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		ZIndex = 3,
		Parent = frame,
	})
	-- Число начинается сразу за гнездом, какой бы высоты ни была пилюля.
	local function fit()
		local share = socket.AbsoluteSize.X / math.max(1, frame.AbsoluteSize.X)
		text.Size = UDim2.new(1 - share, -27, text.Size.Y.Scale, 0)
	end
	frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	socket:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	fit()
	return frame, text
end

-- Ряд больших кнопок справа от панели денег: магазин, индекс. order — место в ряду.
-- Под панелью им нельзя: там на телефоне лежит джойстик.
local dock: Frame? = nil
Ui.DOCK_LEFT = 264 -- столько слева занимает панель денег
local DOCK_WIDTH = 214 -- две кнопки по 100 и зазор

-- Правый край ряда кнопок, точек экрана.
function Ui.dockEnd(): number
	return 12 + (Ui.DOCK_LEFT + DOCK_WIDTH) * current
end

function Ui.dock(): Frame
	if dock then
		return dock
	end
	local gui = Ui.screen("Dock", 3)
	local frame = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, 14),
		Size = UDim2.fromOffset(700, 106),
		BackgroundTransparency = 1,
		Parent = gui,
	})
	Ui.scaled(frame)
	Ui.new("UIPadding", { PaddingLeft = UDim.new(0, Ui.DOCK_LEFT), Parent = frame })
	Ui.new("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		Padding = UDim.new(0, 14),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = frame,
	})
	dock = frame
	return frame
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
	board: Frame, -- светлая доска: сюда класть содержимое
	title: TextLabel,
	show: (visible: boolean) -> (),
	closed: { () -> () }, -- что ещё сделать, когда окно закрылось
}

local opened: Window? = nil

-- Закрыть открытое окно, если есть: началась катсцена или открывается другое.
function Ui.closeWindow()
	local window = opened
	if window then
		window.show(false)
	end
end

function Ui.window(
	gui: ScreenGui,
	title: string,
	icon: string,
	width: number,
	height: number
): Window
	local frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = Ui.PANEL,
		Visible = false,
		Active = true, -- нажатие на окно не проходит к кнопкам под ним
		Parent = gui,
	})
	Ui.corner(frame, 28)
	Ui.border(frame, Ui.INK, 5)
	Ui.volume(frame, 0)
	-- Окно всегда целиком на экране: на низком телефоне уменьшается сильнее остального.
	local scale = Ui.new("UIScale", { Parent = frame })
	local function room(): number
		local area = gui.AbsoluteSize
		return math.clamp(
			math.min(current, (area.Y - 10) / (height + 40), (area.X - 16) / (width + 16)),
			0.4,
			1
		)
	end
	local function place()
		scale.Scale = room()
		frame.Position = UDim2.new(0.5, 0, 0.5, 10 * scale.Scale) -- лента выступает сверху
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(place)
	place()
	local board = Ui.new("Frame", {
		Position = UDim2.fromOffset(16, 52),
		Size = UDim2.new(1, -32, 1, -68),
		BackgroundColor3 = Ui.BOARD,
		Parent = frame,
	})
	Ui.corner(board, 18)
	Ui.border(board, Ui.INK, 3)
	-- Заголовок-лента выступает над окном.
	local ribbon = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(26, 10),
		Size = UDim2.fromOffset(math.min(width - 110, 330), 58),
		BackgroundColor3 = Ui.ORANGE,
		Active = true,
		ZIndex = 3,
		Parent = frame,
	})
	Ui.corner(ribbon, 20)
	Ui.border(ribbon, Ui.INK, 4)
	Ui.candy(ribbon, Ui.ORANGE, UDim.new(0, 20), "bubbles")
	Ui.socket(icon, Ui.ORANGE, {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 4, 0.5, 0),
		Size = UDim2.new(1, -8, 1, -8),
		ZIndex = 4,
		Parent = ribbon,
	})
	local text = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 64, 0.48, 0),
		Size = UDim2.new(1, -80, 0.62, 0),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = title,
		Outline = 3,
		ZIndex = 4,
		Parent = ribbon,
	})
	local close = Ui.button({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -24, 0, 12),
		Size = UDim2.fromOffset(58, 58),
		BackgroundColor3 = Ui.BAD,
		Text = "X",
		Radius = 20,
		ZIndex = 5,
		Parent = frame,
	})
	local self: Window
	self = {
		frame = frame,
		board = board,
		title = text,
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
			-- Узкий экран: окно накрывает кнопки RODS и INDEX, прячем их.
			if dock then
				local left = (gui.AbsoluteSize.X - width * room()) / 2
				dock.Visible = not visible or left > Ui.dockEnd()
			end
			if visible then
				place()
				scale.Scale = room() * 0.7
				TweenService:Create(
					scale,
					TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = room() }
				):Play()
			else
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

-- Список с прокруткой внутри доски.
function Ui.list(parent: Instance, padding: number): ScrollingFrame
	local list = Ui.new("ScrollingFrame", {
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.new(1, -16, 1, -16),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 10,
		ScrollBarImageColor3 = Ui.PANEL,
		VerticalScrollBarInset = Enum.ScrollBarInset.Always,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = parent,
	})
	Ui.new("UIPadding", {
		PaddingTop = UDim.new(0, 6),
		PaddingBottom = UDim.new(0, 6),
		PaddingLeft = UDim.new(0, 6),
		PaddingRight = UDim.new(0, 6),
		Parent = list,
	})
	Ui.new("UIListLayout", {
		Padding = UDim.new(0, padding),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = list,
	})
	return list
end

-- Белая карточка с цветным контуром.
function Ui.card(props: { [string]: any }, edge: Color3?): Frame
	props.BackgroundColor3 = props.BackgroundColor3 or Ui.CARD
	local card = Ui.new("Frame", props)
	Ui.corner(card, 16)
	Ui.border(card, edge or Ui.INK, 3)
	return card
end

-- Шкала ------------------------------------------------------------------------------------------

export type Bar = { frame: Frame, fill: Frame, set: (share: number, color: Color3?) -> () }

-- Pattern — узор на заливке.
function Ui.bar(props: { [string]: any }, color: Color3): Bar
	local pattern = props.Pattern or "waves"
	props.Pattern = nil
	props.BackgroundColor3 = Color3.fromRGB(20, 27, 60)
	local frame = Ui.new("Frame", props)
	Ui.round(frame, UDim.new(0.5, 0))
	Ui.border(frame, Ui.INK, 4)
	-- Обрезка: заливка едет внутри, и её скругление не портится на малых долях.
	local clip = Ui.new("CanvasGroup", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	Ui.round(clip, UDim.new(0.5, 0))
	local fill = Ui.new("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = clip,
	})
	local tone = Ui.new("UIGradient", { Rotation = 90, Parent = fill })
	local function paint(tint: Color3)
		tone.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, tint:Lerp(Ui.WHITE, 0.42)),
			ColorSequenceKeypoint.new(0.5, tint),
			ColorSequenceKeypoint.new(1, Ui.deep(tint, 0.3)),
		})
	end
	paint(color)
	local texture = Ui.pattern(pattern, { ImageTransparency = 0.8, Parent = fill })
	local gloss = Ui.new("Frame", {
		Position = UDim2.fromOffset(6, 3),
		Size = UDim2.new(1, -12, 0.34, 0),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 0.62,
		BorderSizePixel = 0,
		Parent = fill,
	})
	Ui.round(gloss, UDim.new(0.5, 0))
	-- Светлая кромка — где сейчас конец полосы.
	Ui.new("Frame", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 4, 1, 0),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Parent = fill,
	})
	return {
		frame = frame,
		fill = fill,
		set = function(share: number, tint: Color3?)
			local k = math.clamp(share, 0, 1)
			fill.Size = UDim2.fromScale(k, 1)
			texture.Size = UDim2.fromScale(1 / math.max(k, 0.001), 1)
			if tint then
				paint(tint)
			end
		end,
	}
end

-- «Прыжок» элемента: цифра выросла, награда пришла.
function Ui.pop(scale: UIScale, power: number)
	local rest = current
	scale.Scale = rest * power
	TweenService:Create(
		scale,
		TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = rest }
	):Play()
end

return Ui
