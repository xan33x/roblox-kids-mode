--!strict
-- Эффекты на весь экран для крутых уловов: тряска камеры, вспышка, затемнение по краям,
-- конфетти. Силу выбирает редкость: у Common почти ничего, у Monster — всё сразу.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Ui = require(script.Parent.Ui)

local ScreenFx = {}

local gui: ScreenGui? = nil
local flash: Frame
local dark: Frame
local edges: { Frame } = {}

local function build()
	if gui then
		return
	end
	local screen = Ui.screen("ScreenFx", 9) -- под текстом катсцены (Cast — 10)
	-- Весь экран вместе с вырезом: иначе виньетка на телефоне обрывается полосой у его края.
	screen.ScreenInsets = Enum.ScreenInsets.None
	gui = screen
	dark = Ui.new("Frame", {
		BackgroundColor3 = Color3.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Parent = screen,
	})
	Ui.fullBleed(screen, dark)
	-- Виньетка: четыре края, каждый тает к середине.
	for _, side in
		{
			{ UDim2.fromScale(0, 0.5), Vector2.new(0, 0.5), UDim2.fromScale(0.34, 1), 0 },
			{ UDim2.fromScale(1, 0.5), Vector2.new(1, 0.5), UDim2.fromScale(0.34, 1), 180 },
			{ UDim2.fromScale(0.5, 0), Vector2.new(0.5, 0), UDim2.fromScale(1, 0.4), 90 },
			{ UDim2.fromScale(0.5, 1), Vector2.new(0.5, 1), UDim2.fromScale(1, 0.4), 270 },
		}
	do
		local edge = Ui.new("Frame", {
			Position = side[1],
			AnchorPoint = side[2],
			Size = side[3],
			BackgroundColor3 = Color3.new(),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			Parent = screen,
		})
		Ui.new("UIGradient", {
			Rotation = side[4],
			Transparency = NumberSequence.new(0, 1),
			Parent = edge,
		})
		table.insert(edges, edge)
	end
	flash = Ui.new("Frame", {
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 5,
		Parent = screen,
	})
	Ui.fullBleed(screen, flash)
end

-- Насколько громко праздновать: 0 (Common) … 1 (Monster).
function ScreenFx.hype(rarityId: string): number
	for i, rarity in Config.Rarities do
		if rarity.id == rarityId then
			return (i - 1) / (#Config.Rarities - 1)
		end
	end
	return 0
end

-- Тряска --------------------------------------------------------------------------------------------

local power = 0
local clock = 0

-- power — студов размаха; складывается, но не бесконечно.
function ScreenFx.shake(value: number)
	power = math.min(2.2, power + value)
end

-- Дрожь держится на этом уровне, пока её не сменят (нарастание перед раскрытием).
local hold = 0
function ScreenFx.rumble(value: number)
	hold = value
end

-- Сдвиг камеры за этот кадр; умножать на CFrame камеры в самом конце кадра.
function ScreenFx.offset(dt: number): CFrame
	clock += dt
	power *= math.exp(-5.5 * dt)
	local k = power + hold
	if k < 0.01 then
		return CFrame.identity
	end
	local t = clock * 24
	local x, y, z = math.noise(t, 1.5), math.noise(t, 7.5), math.noise(t, 13.5)
	return CFrame.new(x * k * 0.55, y * k * 0.55, 0)
		* CFrame.Angles(y * k * 0.02, x * k * 0.02, z * k * 0.05)
end

-- Вспышки и темнота -----------------------------------------------------------------------------------

-- Можно ли вспыхнуть на весь экран: вспышки из разных мест вместе не чаще трёх раз в секунду.
-- Если да — место занято, следующая подождёт.
local flashedAt = -10
function ScreenFx.spaced(): boolean
	local t = os.clock()
	if t - flashedAt < 0.36 then
		return false
	end
	flashedAt = t
	return true
end

function ScreenFx.flash(color: Color3, strength: number, seconds: number)
	build()
	flash.BackgroundColor3 = color
	flash.BackgroundTransparency = 1 - strength
	TweenService:Create(flash, TweenInfo.new(seconds), { BackgroundTransparency = 1 }):Play()
end

-- amount — 0 светло, 1 почти темно; tint красит края (цвет редкости).
function ScreenFx.darken(amount: number, tint: Color3, seconds: number)
	build()
	local info = TweenInfo.new(seconds)
	TweenService:Create(dark, info, { BackgroundTransparency = 1 - amount * 0.5 }):Play()
	for _, edge in edges do
		TweenService:Create(edge, info, {
			BackgroundTransparency = 1 - amount,
			BackgroundColor3 = tint:Lerp(Color3.new(), 0.72),
		}):Play()
	end
end

-- Конфетти сыплется сверху вниз.
local PARTY = {
	Color3.fromRGB(255, 208, 84),
	Color3.fromRGB(255, 132, 150),
	Color3.fromRGB(96, 214, 255),
	Color3.fromRGB(150, 236, 170),
	Color3.fromRGB(255, 250, 236),
}
function ScreenFx.confetti(count: number)
	build()
	local screen = gui :: ScreenGui
	for _ = 1, count do
		local x = math.random()
		local size = math.random(7, 13) * Ui.scale()
		local piece = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(x, -0.05 - math.random() * 0.3),
			Size = UDim2.fromOffset(size, size * (0.5 + math.random() * 0.6)),
			BackgroundColor3 = PARTY[math.random(#PARTY)],
			Rotation = math.random(0, 360),
			BorderSizePixel = 0,
			ZIndex = 4,
			Parent = screen,
		})
		Ui.corner(piece, 3)
		local life = 1.5 + math.random() * 1.2
		TweenService
			:Create(piece, TweenInfo.new(life, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromScale(x + math.random() * 0.24 - 0.12, 1.1),
				Rotation = piece.Rotation + math.random(-540, 540),
			})
			:Play()
		task.delay(life, piece.Destroy, piece)
	end
end

-- Всё выключить: катсцена кончилась или оборвалась.
function ScreenFx.clear()
	power, hold = 0, 0
	if gui then
		ScreenFx.darken(0, Color3.new(), 0.2)
		flash.BackgroundTransparency = 1
	end
end

-- Обычной камере тряска тоже нужна (прорыв Кракена): включается, когда катсцена не идёт.
function ScreenFx.bind()
	RunService:BindToRenderStep("ScreenShake", Enum.RenderPriority.Camera.Value + 2, function(dt)
		local camera = workspace.CurrentCamera
		if camera.CameraType == Enum.CameraType.Custom then
			camera.CFrame *= ScreenFx.offset(dt)
		end
	end)
end

return ScreenFx
