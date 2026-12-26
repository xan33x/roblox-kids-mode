--!strict
-- Подсказка пловцу на экране, под полосой цели: слишком глубоко (Controllers/Depths) или впереди
-- мины (Controllers/SeaEdge). Значок и две строки; появляется с прыжком.

local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent.Ui)

local SwimHint = {}

function SwimHint.build(icon: string, title: string, line: string): (visible: boolean) -> ()
	local gui = Ui.screen("SwimHint", 3)
	gui.IgnoreGuiInset = true
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromOffset(500, 96),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(holder)
	-- Ниже полосы здоровья Кракена: она видна и тем, кто плавает, пока другие дерутся.
	Ui.placed(function()
		holder.Position = UDim2.new(0.5, 0, 0, 152 * Ui.scale())
	end)
	local pop = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local scale = Ui.new("UIScale", { Parent = pop })
	Ui.icon(icon, {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(48, 48),
		Size = UDim2.fromOffset(92, 92),
		Rotation = -8,
		Parent = pop,
	})
	for i, text in { title, line } do
		Ui.label({
			Position = UDim2.fromOffset(100, if i == 1 then 8 else 54),
			Size = UDim2.fromOffset(396, if i == 1 then 44 else 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = text,
			TextColor3 = if i == 1 then Ui.ACCENT else Ui.WHITE,
			Outline = if i == 1 then 4.5 else 3.5,
			Parent = pop,
		})
	end
	return function(visible)
		if holder.Visible == visible then
			return
		end
		holder.Visible = visible
		if visible then
			scale.Scale = 0.3
			TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
		end
	end
end

return SwimHint
