--!strict
-- Шкала уровня внизу экрана, пока идёт тренировка (раздел 3.6). Уровни мелкие и приходят каждые
-- несколько секунд (Fishing.rank), поэтому каждый — маленький праздник прямо на шкале: вспышка,
-- «LEVEL 23!» и мускул, который улетает в счётчик силы. Сверху в это время обычная полоса
-- «до следующего биома» (Controllers/Hud): видно, ради чего качаешься.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local ScreenFx = require(script.Parent.Parent.ScreenFx)
local Ui = require(script.Parent.Parent.Ui)

local LevelBar = {}

local XP = Color3.fromRGB(96, 222, 70)
local FLY = 0.55 -- секунд мускул летит до счётчика
local STAY = 1.1 -- секунд висит «LEVEL 23!»
local PARTY = 10 -- каждый такой уровень — ещё и конфетти

local function number(player: Player, name: string, default: number): number
	local value = player:GetAttribute(name)
	return if typeof(value) == "number" then value else default
end

function LevelBar.start()
	local player = Players.LocalPlayer
	local gui = Ui.screen("Level", 2)
	local bar = Ui.bar({
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -20),
		Size = UDim2.fromOffset(430, 44),
		Visible = false,
		Parent = gui,
	}, XP)
	local frame = bar.frame
	Ui.scaled(frame)
	local function text(left: boolean, size: UDim2, x: number): TextLabel
		local label = Ui.label({
			AnchorPoint = Vector2.new(if left then 0 else 1, 0.5),
			Position = UDim2.new(if left then 0 else 1, x, 0.5, -1),
			Size = size,
			TextXAlignment = if left then Enum.TextXAlignment.Left else Enum.TextXAlignment.Right,
			ZIndex = 4,
			Parent = frame,
		})
		Ui.extrude(label, Ui.INK, 3)
		return label
	end
	local levelText = text(true, UDim2.new(0.44, -16, 0.62, 0), 16)
	local xpText = text(false, UDim2.new(0.56, -54, 0.52, 0), -46)
	local badge = Ui.icon("power", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -6, 0.5, 0),
		Size = UDim2.fromOffset(66, 66),
		Rotation = 8,
		ZIndex = 5,
		Parent = frame,
	})
	-- Вспышка поверх заливки на новом уровне.
	local flash = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.WHITE,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = frame,
	})
	Ui.corner(flash, 6)
	-- Надпись с тенью в одной рамке: подпрыгивают вместе.
	local stand = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0, -8),
		Size = UDim2.fromOffset(400, 38),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = frame,
	})
	local pop = Ui.new("UIScale", { Parent = stand })
	local shout = Ui.label({
		Size = UDim2.fromScale(1, 1),
		TextColor3 = Ui.ACCENT,
		Outline = 4,
		Visible = false,
		ZIndex = 6,
		Parent = stand,
	})
	Ui.extrude(shout, Ui.INK, 3)

	-- Мускул вылетает из шкалы и влетает в счётчик силы слева сверху.
	local function fly()
		local goal = Ui.anchors.power
		if not (goal and goal.Visible) then
			return
		end
		local size = 58 * Ui.scale()
		local from = badge.AbsolutePosition + badge.AbsoluteSize / 2
		local to = goal.AbsolutePosition + goal.AbsoluteSize / 2
		local icon = Ui.icon("power", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(from.X, from.Y),
			Size = UDim2.fromOffset(size, size),
			ZIndex = 8,
			Parent = gui,
		})
		local info = TweenInfo.new(FLY, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local tween = TweenService:Create(icon, info, {
			Position = UDim2.fromOffset(to.X, to.Y),
			Size = UDim2.fromOffset(size * 0.5, size * 0.5),
			Rotation = -200,
		})
		tween.Completed:Connect(function()
			icon:Destroy()
			local scale = goal:FindFirstChild("Pop")
			if scale and scale:IsA("UIScale") then
				scale.Scale = 1.3
				TweenService:Create(scale, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 })
					:Play()
			end
		end)
		tween:Play()
	end

	local shoutAt = 0
	local function celebrate(level: number, gained: number)
		Ui.sound("level")
		flash.BackgroundTransparency = 0.1
		TweenService:Create(flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		shout.Text = string.format(
			"LEVEL %d!  +%d POWER",
			level,
			gained * Config.Power.PerLevel // Config.Power.Steps
		)
		shout.Visible = true
		shoutAt = os.clock()
		pop.Scale = 0.5
		TweenService:Create(pop, TweenInfo.new(0.3, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		if level // PARTY > (level - gained) // PARTY then
			ScreenFx.confetti(36)
		end
		fly()
	end

	local last = number(player, "Level", 1)
	player:GetAttributeChangedSignal("Level"):Connect(function()
		local level = number(player, "Level", 1)
		-- Открыто окно — шкалы не видно, и праздновать негде.
		if level > last and player:GetAttribute("Training") == true and not Ui.hasWindow() then
			celebrate(level, level - last)
		end
		last = level
	end)

	-- Заливка едет плавно и считает в уровнях: 2.4 — это 40 % второго отрезка, поэтому на новом
	-- уровне полоса доезжает до конца и начинает сначала.
	local glide = Ui.glide(0.45)
	local shownAt = 0
	RunService.RenderStepped:Connect(function(dt: number)
		local on = player:GetAttribute("Training") == true and not Ui.hasWindow()
		local snap = on and not frame.Visible
		frame.Visible = on
		if not on then
			shout.Visible = false
			return
		end
		if shout.Visible and os.clock() - shoutAt > STAY then
			shout.Visible = false
		end
		local level = number(player, "Level", 1)
		local full = math.max(1, number(player, "XpFull", 1))
		local target = level + math.min(number(player, "Xp", 0) / full, 0.995)
		-- Назад полоса не ползёт; прыжок через несколько уровней не крутит её много раз.
		if not snap then
			target = math.max(target, shownAt)
			snap = target - shownAt > 2
		end
		shownAt = glide(target, dt, snap)
		local shown = math.floor(shownAt)
		local part = shownAt - shown
		bar.set(part)
		levelText.Text = "LEVEL " .. shown
		xpText.Text = Format.big(math.floor(part * full))
			.. " / "
			.. Format.big(math.floor(full))
			.. " XP"
	end)
end

return LevelBar
