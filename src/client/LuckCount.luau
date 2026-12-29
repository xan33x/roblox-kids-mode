--!strict
-- Общий икс: удача под кубиками (Controllers/Cast) и иксы улова (HaulScene). Число каждого кубика
-- отрывается от него, летит вниз и вливается в одно общее: оно прокручивается до нового значения.
-- Комбо прокручивает его ещё раз, а в конце остаётся «LUCK ×384» и что это даёт, а у улова — просто
-- «×240». Подарок по пути вниз удваивает готовую удачу (gift). Числа считает сервер, здесь только показ.

local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Ui)

local LuckCount = {}

local FLY = 0.2 -- секунд летит число кубика
local SPIN = 0.24 -- и прокручивается общее

export type LuckCount = {
	-- from — где кубик на экране (точки экрана); value — его число, total — стало всего.
	add: (value: number, total: number, color: Color3, from: Vector3) -> (),
	combo: (name: string, times: number, total: number) -> (),
	-- hint — что эта удача даёт: «RARE OR BETTER 37%».
	final: (total: number, color: Color3, hint: string) -> (),
	-- Подарок ×2 вливается в «LUCK ×384»: надпись остаётся, hint — что удача даёт теперь.
	gift: (value: number, total: number, color: Color3, from: Vector3, hint: string) -> (),
	hide: () -> (),
}

local function times(value: number): string
	-- ×1.25 пишем точно, как на прицеле и в магазине; большие числа — коротко.
	return "×"
		.. (
			if value < 100
				then string.format("%.4g", math.floor(value * 100 + 0.5) / 100)
				else Format.big(value + 0.04)
		)
end

function LuckCount.new(gui: ScreenGui, holder: Frame): LuckCount
	local total = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.34),
		Size = UDim2.new(1, 0, 0, 100),
		Outline = 6,
		Visible = false,
		ZIndex = 3,
		Parent = holder,
	})
	local pop = Ui.new("UIScale", { Parent = total })
	local note = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.34, 78),
		Size = UDim2.new(1, 0, 0, 56),
		Outline = 4.5,
		Visible = false,
		ZIndex = 3,
		Parent = holder,
	})
	local notePop = Ui.new("UIScale", { Parent = note })

	local run = 0 -- новый показ отменяет хвосты старого
	local shown = 1 -- что сейчас написано
	local spin: RBXScriptConnection? = nil
	local flying: { TextLabel } = {}

	local function bounce(scale: UIScale, from: number, seconds: number)
		scale.Scale = from
		TweenService:Create(scale, TweenInfo.new(seconds, Enum.EasingStyle.Back), { Scale = 1 })
			:Play()
	end

	-- Прокрутить число до goal. Растёт по степени: и ×2 → ×8, и ×2K → ×40K крутятся одинаково.
	local function roll(goal: number, prefix: string, seconds: number)
		if spin then
			spin:Disconnect()
		end
		local from, start = math.max(1, shown), os.clock()
		shown = goal
		total.Visible = true
		spin = RunService.RenderStepped:Connect(function()
			local u = math.clamp((os.clock() - start) / seconds, 0, 1)
			local now = from * (goal / from) ^ u
			now = if u >= 1
				then goal
				elseif now >= 10 then math.floor(now + 0.5)
				else math.floor(now * 10) / 10
			total.Text = prefix .. times(now)
			total.Rotation = math.sin(u * math.pi * 5) * 3 * (1 - u)
			if u >= 1 and spin then
				spin:Disconnect()
				spin = nil
			end
		end)
	end

	-- Число value летит из from (точки экрана) в общее; долетело — landed.
	local function fly(value: number, color: Color3, from: Vector3, landed: () -> ())
		local mine = run
		local size = 74 * Ui.scale()
		local label = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(from.X, from.Y),
			Size = UDim2.fromOffset(size * 3, size),
			Text = times(value),
			TextColor3 = color,
			Outline = 5,
			ZIndex = 2, -- за общим: вливается в него, а не ложится сверху
			Parent = gui,
		})
		table.insert(flying, label)
		local goal = holder.AbsolutePosition
			+ Vector2.new(holder.AbsoluteSize.X * 0.5, holder.AbsoluteSize.Y * 0.34)
			- gui.AbsolutePosition
		TweenService
			:Create(label, TweenInfo.new(FLY, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Position = UDim2.fromOffset(goal.X, goal.Y),
				Size = UDim2.fromOffset(size * 0.9, size * 0.3), -- втягивается в общее
			})
			:Play()
		task.delay(FLY, function()
			label:Destroy()
			if mine == run then
				landed()
			end
		end)
	end

	local self: LuckCount
	self = {
		add = function(value: number, sum: number, color: Color3, from: Vector3)
			fly(value, color, from, function()
				total.TextColor3 = color
				roll(sum, "", if shown <= 1 then 0.01 else SPIN)
				bounce(pop, 1.45, 0.26)
			end)
		end,
		gift = function(value: number, sum: number, color: Color3, from: Vector3, hint: string)
			fly(value, color, from, function()
				total.TextColor3 = color
				roll(sum, "LUCK ", SPIN)
				bounce(pop, 1.5, 0.3)
				note.Text = hint
				TweenService:Create(
					notePop,
					TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true),
					{ Scale = 0.72 }
				):Play()
			end)
		end,
		combo = function(name: string, by: number, sum: number)
			run += 1 -- число последнего кубика уже учтено в sum
			note.Text = name .. "  ×" .. tostring(by)
			note.TextColor3 = Ui.ACCENT
			note.Visible = true
			bounce(notePop, 0.3, 0.3)
			total.TextColor3 = Ui.ACCENT
			roll(sum, "", 0.55)
			bounce(pop, 1.6, 0.4)
		end,
		final = function(sum: number, color: Color3, hint: string)
			run += 1 -- недолетевшие числа уже не нужны
			note.Text = hint
			note.TextColor3 = Ui.WHITE
			note.Visible = true
			notePop.Scale = 0.62
			total.TextColor3 = color
			roll(sum, "LUCK ", 0.01)
			bounce(pop, 0.5, 0.32)
		end,
		hide = function()
			run += 1
			shown = 1
			if spin then
				spin:Disconnect()
				spin = nil
			end
			for _, label in flying do
				label:Destroy()
			end
			table.clear(flying)
			total.Visible, note.Visible = false, false
		end,
	}
	return self
end

return LuckCount
