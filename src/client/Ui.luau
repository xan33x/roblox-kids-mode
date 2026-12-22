--!strict
-- Общие помощники интерфейса: создание объектов, скругления, масштаб под экран,
-- цвета и шрифты. Размеры в коде — для экрана высотой от 560 точек; на телефоне
-- всё уменьшается, но не меньше 0,6, чтобы кнопки оставались удобными для пальца.

local Players = game:GetService("Players")

local Ui = {}

Ui.WHITE = Color3.new(1, 1, 1)
Ui.PANEL = Color3.fromRGB(20, 40, 70)
Ui.ACCENT = Color3.fromRGB(255, 205, 70)
Ui.GOOD = Color3.fromRGB(110, 230, 130)
Ui.BLUE = Color3.fromRGB(70, 170, 255)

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

function Ui.stroke(parent: Instance, color: Color3, thickness: number)
	Ui.new("UIStroke", { Color = color, Thickness = thickness, Parent = parent })
end

-- Обводка только по краю кнопки, без обводки текста.
function Ui.border(parent: Instance, color: Color3, thickness: number)
	Ui.new("UIStroke", {
		Color = color,
		Thickness = thickness,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		Parent = parent,
	})
end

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

-- Масштабирует элемент под высоту экрана.
function Ui.scaled(target: GuiObject): UIScale
	local s = Ui.new("UIScale", { Scale = current, Parent = target })
	table.insert(scales, s)
	return s
end

function Ui.label(props: { [string]: any }): TextLabel
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or Enum.Font.GothamBlack
	props.TextScaled = if props.TextScaled == nil then true else props.TextScaled
	props.TextColor3 = props.TextColor3 or Ui.WHITE
	return Ui.new("TextLabel", props)
end

function Ui.button(props: { [string]: any }): TextButton
	props.Font = props.Font or Enum.Font.GothamBlack
	props.TextScaled = if props.TextScaled == nil then true else props.TextScaled
	props.TextColor3 = props.TextColor3 or Ui.WHITE
	props.AutoButtonColor = true
	local button = Ui.new("TextButton", props)
	Ui.corner(button, 12)
	return button
end

return Ui
