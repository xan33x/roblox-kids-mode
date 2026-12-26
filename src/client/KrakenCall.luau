--!strict
-- Что зовёт игрока в бой с Кракеном (Controllers/KrakenFight): кнопка ATTACK у люка, а пока игрок
-- далеко — значок с мордой Кракена. Он держится над люком, если тот в кадре, иначе у края экрана
-- острым концом туда, куда идти; под ним — сколько осталось.

local GuiService = game:GetService("GuiService")
local TweenService = game:GetService("TweenService")

local FishArt = require(script.Parent.FishArt)
local Harpoon = require(script.Parent.Harpoon)
local Ui = require(script.Parent.Ui)

local KrakenCall = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function box(props: { [string]: any }): Frame
	props.AnchorPoint = props.AnchorPoint or Vector2.new(0.5, 0.5)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.BorderSizePixel = 0
	return Ui.new("Frame", props)
end

-- Кнопка ----------------------------------------------------------------------------------------------

export type Attack = {
	button: TextButton,
	-- low — отступ от низа экрана; left — секунд до конца.
	set: (visible: boolean, low: number, left: number) -> (),
}

function KrakenCall.attack(gui: ScreenGui): Attack
	local holder = box({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -34),
		Size = UDim2.fromOffset(360, 104),
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(holder)
	local whole = UDim2.fromScale(1, 1)
	local middle = UDim2.fromScale(0.5, 0.5)
	local enter = box({ Position = middle, Size = whole, Parent = holder })
	local entry = Ui.new("UIScale", { Parent = enter })
	local beat = box({ Position = middle, Size = whole, Parent = enter })
	local pulse = Ui.new("UIScale", { Parent = beat })
	Ui.loop(
		pulse,
		TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.05 }
	)
	Ui.sun(beat, rgb(255, 96, 70), 0.35, { Size = UDim2.fromOffset(470, 470), ZIndex = 0 })
	-- Волна расходится от кнопки: сюда жать.
	local wave = box({ Position = middle, Size = whole, ZIndex = 1, Parent = beat })
	local ring = Ui.new("UIStroke", {
		Color = rgb(255, 214, 120),
		Thickness = 5,
		LineJoinMode = Enum.LineJoinMode.Miter,
		Parent = wave,
	})
	local swell = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, -1)
	Ui.loop(wave, swell, { Size = UDim2.new(1, 70, 1, 70) })
	Ui.loop(ring, swell, { Transparency = 1 })

	-- Ружьё наискось позади: дуло с гарпуном торчит справа сверху, приклад — слева снизу.
	local spear = Ui.new("ViewportFrame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 34, 0.5, -22),
		Size = UDim2.fromOffset(620, 200),
		Rotation = -30,
		BackgroundTransparency = 1,
		Ambient = rgb(190, 200, 222),
		LightColor = rgb(255, 250, 238),
		LightDirection = Vector3.new(-0.6, -1, -0.4),
		ZIndex = 2,
		Parent = beat,
	})
	local built = Harpoon.build()
	built.hold(CFrame.identity, 0)
	built.place(Harpoon.Load)
	built.charge(1, Ui.ACCENT)
	built.model:Clone().Parent = spear
	built.destroy()
	local lens = Ui.new("Camera", { FieldOfView = 8.6, Parent = spear })
	-- Дуло (−Z) вправо.
	lens.CFrame = CFrame.lookAt(Vector3.new(15.2, 2.4, -1.5), Vector3.new(0, 0.15, -1.5))
	spear.CurrentCamera = lens

	local button = Ui.button({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = middle,
		Size = whole,
		Theme = "red",
		Text = "ATTACK!",
		TextHeight = 0.58,
		Icon = "bolt", -- место слева под морду Кракена
		ZIndex = 3,
		Parent = beat,
	})
	local spare = button:FindFirstChild("Icon")
	if spare then
		spare:Destroy()
	end
	local face = FishArt.portrait("dock_kraken", nil, true, {
		Position = UDim2.new(0, 26, 0.5, -16),
		Size = UDim2.fromOffset(180, 135),
		Rotation = -9,
		ZIndex = 6,
		Parent = button,
	})
	Ui.loop(
		face,
		TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Rotation = 3 }
	)
	local clock, clockText = Ui.pill("timer", {
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, 14, 0, -4),
		Size = UDim2.fromOffset(112, 38),
		BackgroundTransparency = 0,
		Rotation = 4,
		ZIndex = 7,
		Parent = button,
	})
	clock.Active = false

	local shown, seconds = false, -1
	return {
		button = button,
		set = function(visible, low, left)
			if visible ~= shown then
				shown = visible
				holder.Visible = visible
				if visible then
					entry.Scale = 0.2
					TweenService:Create(
						entry,
						TweenInfo.new(0.4, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
						{ Scale = 1 }
					):Play()
				end
			end
			if not visible then
				return
			end
			holder.Position = UDim2.new(0.5, 0, 1, -low)
			local now = math.max(0, math.ceil(left))
			if now ~= seconds then
				seconds = now
				clockText.Text = string.format("%d:%02d", now // 60, now % 60)
				clockText.TextColor3 = if now <= 15 then Ui.BAD else Ui.WHITE
			end
		end,
	}
end

-- Стрелка --------------------------------------------------------------------------------------------

-- target — nil: спрятать; away — сколько идти.
export type Pointer = (target: Vector3?, away: number, dt: number) -> ()

function KrakenCall.pointer(gui: ScreenGui): Pointer
	local holder = box({ Size = UDim2.fromOffset(96, 96), Visible = false, Parent = gui })
	Ui.scaled(holder)
	local entry = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local pop = Ui.new("UIScale", { Parent = entry })
	-- Круг и повёрнутый квадрат под ним: вместе — капля с острым концом.
	local turn = box({ Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1) })
	turn.Parent = entry
	local tip = box({
		Position = UDim2.new(0.5, 0, 0, 4),
		Size = UDim2.fromOffset(54, 54),
		Rotation = 45,
		BackgroundTransparency = 0,
		BackgroundColor3 = rgb(255, 210, 63),
		Parent = turn,
	})
	Ui.corner(tip, 5)
	Ui.border(tip, Ui.INK, 4)
	local disk = box({
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 0,
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 2,
		Parent = entry,
	})
	Ui.round(disk, UDim.new(0.5, 0))
	Ui.border(disk, Ui.INK, 4)
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(rgb(255, 122, 104), rgb(196, 22, 62)),
		Parent = disk,
	})
	local rim = box({
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -8, 1, -8),
		ZIndex = 3,
		Parent = disk,
	})
	Ui.round(rim, UDim.new(0.5, 0))
	Ui.new("UIStroke", { Color = rgb(255, 210, 63), Thickness = 4, Parent = rim })
	FishArt.portrait("dock_kraken", nil, true, {
		Position = UDim2.new(0.5, 0, 0.5, -2),
		Size = UDim2.fromOffset(122, 92),
		ZIndex = 4,
		Parent = entry,
	})
	local far = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(150, 34),
		FontFace = Ui.GOTHAM,
		Outline = 4,
		ZIndex = 5,
		Parent = entry,
	})

	local at, way = Vector2.zero, Vector2.new(0, 1)
	local shown, meters = false, -1
	return function(target, away, dt)
		local visible = target ~= nil
		if visible ~= shown then
			shown = visible
			holder.Visible = visible
			if visible then
				pop.Scale = 0.2
				TweenService:Create(pop, TweenInfo.new(0.4, Enum.EasingStyle.Back), { Scale = 1 })
					:Play()
			end
		end
		if not target then
			at = Vector2.zero
			return
		end
		local camera = workspace.CurrentCamera
		local size, scale = gui.AbsoluteSize, Ui.scale()
		local middle = size / 2
		local rel = camera.CFrame:PointToObjectSpace(target)
		local seen = camera:WorldToViewportPoint(target)
		local inset = GuiService:GetGuiInset()
		local spot = Vector2.new(seen.X, seen.Y) - inset - gui.AbsolutePosition
		-- Не выходит за овал посередине экрана: по краям кнопки, джойстик и прыжок.
		-- На узком экране ещё уже, чтобы не ложиться на RODS и ORDERS.
		local wide = math.min(size.X * 0.33, size.X / 2 - Ui.dockEnd() - 60 * scale)
		local oval = Vector2.new(math.max(wide, 60), size.Y * 0.27)
		local from = (spot - middle) / oval
		local goal, point: Vector2
		if rel.Z < 0 and from.Magnitude < 1 then
			-- Люк в кадре: значок над ним, остриём вниз.
			local top = size.Y * 0.3 -- выше — полоса цели и здоровье Кракена
			goal = Vector2.new(spot.X, math.max(spot.Y - 86 * scale, top))
			point = Vector2.new(0, 1)
		else
			-- За спиной проекция зеркальная: ведём по направлению в осях камеры.
			local dir = if rel.Z < 0 then from else Vector2.new(rel.X, math.abs(rel.Z)) / oval
			dir = if dir.Magnitude > 0.001 then dir.Unit else Vector2.new(0, 1)
			goal = middle + dir * oval
			point = (dir * oval).Unit
		end
		local k = if at == Vector2.zero then 1 else 1 - math.exp(-12 * dt)
		at = at:Lerp(goal, k)
		local mixed = way:Lerp(point, k)
		way = if mixed.Magnitude > 0.05 then mixed.Unit else point
		-- Толкается в сторону цели.
		local nudge = (0.5 + 0.5 * math.sin(os.clock() * 6)) * 9 * scale
		local put = at + way * nudge
		holder.Position = UDim2.fromOffset(put.X, put.Y)
		turn.Rotation = math.deg(math.atan2(way.X, -way.Y))
		-- Расстояние — с противоположной от острия стороны, чтобы не ложилось на него.
		far.Position = UDim2.new(0.5, 0, 0.5, if way.Y > 0.35 then -68 else 68)
		local now = math.floor(away + 0.5)
		if now ~= meters then
			meters = now
			far.Text = now .. " m"
		end
	end
end

return KrakenCall
