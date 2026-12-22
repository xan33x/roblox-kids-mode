--!strict
-- Икринка и вылупление. Икринка дрожит на крючке и лопается → чёрный силуэт крутится, а сверху,
-- как на барабане, выбирается редкость → вспышка, существо в цвете, имя, доход.
-- Что внутри, уже решил сервер (Systems/Fishing); здесь только показ.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local DiveScene = require(script.Parent.DiveScene)
local FishFx = require(script.Parent.FishFx)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local ScreenFx = require(script.Parent.ScreenFx)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local Hatch = {}

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new()
local SPOT = DiveScene.Origin + Vector3.new(0, 1, 3) -- тут рыба висит перед камерой
local RAYS = 30 -- поперечник лучей за рыбой, студов
local function rarityColor(rarity: Types.Rarity): Color3
	return FishFx.color(rarity.id)
end

local function sound(id: string, volume: number, speed: number): Sound
	return Ui.new("Sound", {
		SoundId = id,
		Volume = volume,
		PlaybackSpeed = speed,
		Parent = SoundService,
	})
end

-- Икринка ----------------------------------------------------------------------------------

export type Roe = { model: Model, shell: BasePart, core: BasePart, rainbow: boolean }

function Hatch.roe(timing: string): Roe
	local info = Config.Roe[timing] or Config.Roe.normal
	local model = Instance.new("Model")
	model.Name = "Roe"
	local function ball(
		name: string,
		size: Vector3,
		at: Vector3,
		color: Color3,
		material: any,
		clear: number
	): BasePart
		local p = Ui.new("Part", {
			Name = name,
			Size = size,
			Position = at,
			Color = color,
			Material = material,
			Transparency = clear,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Parent = model,
		})
		Ui.new("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Parent = p })
		return p
	end
	local M = Enum.Material
	local dark = info.color:Lerp(BLACK, 0.55)
	local shell =
		ball("Shell", Vector3.new(7, 7.4, 7), Vector3.zero, info.color, M.SmoothPlastic, 0.42)
	shell.Reflectance = 0.12
	-- Внутри светлый желток и тёмный свернувшийся зародыш.
	local core = ball(
		"Core",
		Vector3.new(4.4, 4.2, 4.4),
		Vector3.new(0, -0.5, 0),
		info.color:Lerp(WHITE, 0.35),
		M.Neon,
		0.35
	)
	ball(
		"Embryo",
		Vector3.new(1.5, 1.5, 2.6),
		Vector3.new(-0.3, -0.3, 1.3),
		dark,
		M.SmoothPlastic,
		0
	)
	ball("Embryo", Vector3.new(0.9, 0.9, 1.7), Vector3.new(0.9, 0.1, 1.5), dark, M.SmoothPlastic, 0)
	ball("Glint", Vector3.new(1.6, 0.9, 0.4), Vector3.new(-1.6, 2.2, 2.4), WHITE, M.Neon, 0.25)
	Ui.new("PointLight", { Color = info.color, Range = 34, Brightness = 3, Parent = core })
	model.PrimaryPart = shell
	return { model = model, shell = shell, core = core, rainbow = timing == "frame" }
end

function Hatch.spinRoe(roe: Roe, t: number)
	if roe.rainbow then
		roe.shell.Color = Color3.fromHSV(t * 0.35 % 1, 0.6, 1)
		roe.core.Color = Color3.fromHSV((t * 0.35 + 0.3) % 1, 0.4, 1)
	end
end

-- Экран вылупления -----------------------------------------------------------------------------

export type Screen = {
	play: (result: Types.CatchResult, extra: any, alive: () -> boolean) -> (),
	hide: () -> (),
	skip: () -> (),
}

function Hatch.screen(gui: ScreenGui): Screen
	local frame = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = BLACK,
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	Ui.fullBleed(gui, frame)
	local body = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(760, 500),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	Ui.scaled(body)
	-- Рыба стоит прямо в подводной сцене, а не на картинке: на неё падает свет, вокруг пузыри.
	-- За ней — лучи цвета редкости, на щите, который всегда повёрнут к камере.
	local back = Ui.new("Part", {
		Name = "Rays",
		Size = Vector3.one * 0.2,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	})
	local board = Ui.new("BillboardGui", {
		Size = UDim2.fromScale(RAYS, RAYS),
		LightInfluence = 0,
		Parent = back,
	})
	local burst = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = board,
	})
	local rays: { Frame } = {}
	for i = 1, 9 do
		local ray = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.075, 0.98),
			Rotation = i * 20,
			BorderSizePixel = 0,
			Parent = burst,
		})
		Ui.new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.3),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = ray,
		})
		rays[i] = ray
	end
	local function lamp(at: Vector3, range: number, brightness: number): PointLight
		local part = Ui.new("Part", {
			Size = Vector3.one * 0.2,
			Position = SPOT + at,
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = back,
		})
		return Ui.new("PointLight", {
			Range = range,
			Brightness = brightness,
			Color = Color3.fromRGB(255, 244, 226),
			Shadows = false,
			Parent = part,
		})
	end
	lamp(Vector3.new(-7, 8, 12), 30, 2.4)
	local rim = lamp(Vector3.new(7, 3, -8), 24, 3)
	-- Разлетаются в миг, когда силуэт становится рыбой.
	local sparks = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		Enabled = false,
		LightEmission = 1,
		LightInfluence = 0,
		Lifetime = NumberRange.new(0.6, 1.3),
		Speed = NumberRange.new(10, 26),
		Drag = 2.5,
		SpreadAngle = Vector2.new(180, 180),
		RotSpeed = NumberRange.new(-180, 180),
		Size = NumberSequence.new(0.9, 0),
		Parent = back,
	})

	local function label(y: number, height: number, z: number?): TextLabel
		local l = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.fromOffset(740, height),
			Outline = if height > 45 then 6 elseif height > 32 then 4 else 3,
			ZIndex = z or 4,
			Parent = body,
		})
		return l
	end
	local rarityText = label(0, 66)
	local pop = Ui.new("UIScale", { Parent = rarityText })
	local odds = label(64, 34)
	local name = label(388, 50)
	local info = label(438, 28)
	local income = label(466, 36)
	income.TextColor3 = Ui.GOOD
	local flash = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = WHITE,
		BackgroundTransparency = 1,
		ZIndex = 9,
		Parent = frame,
	})

	local tick = sound("rbxasset://sounds/clickfast.wav", 0.5, 1.4)
	local win = sound("rbxasset://sounds/victory.wav", 0.6, 1)
	local spin: RBXScriptConnection? = nil
	local skipped = false

	local model: Model? = nil
	local function hide()
		frame.Visible = false
		DiveScene.focus(false)
		back.Parent = nil
		if model then
			model:Destroy()
			model = nil
		end
		if spin then
			spin:Disconnect()
			spin = nil
		end
	end

	local function play(result: Types.CatchResult, extra: any, alive: () -> boolean)
		hide()
		skipped = false
		local fish = Config.FishById[result.fish.id]
		local rarity = Config.RarityById[fish.rarity]
		local final = 1
		for i, r in Config.Rarities do
			if r.id == rarity.id then
				final = i
			end
		end
		local shown = FishModel.create(
			fish.id,
			4.7 * math.min(1.35, Fishing.sizeById(result.fish.size).scale ^ 0.35),
			result.fish.mutation
		)
		model = shown
		shown:PivotTo(CFrame.new(SPOT))
		local full = shown:GetScale()
		local rig = FishModel.rig(shown)
		local tilt = FishModel.tilt(shown)
		-- Чёрный силуэт с каймой: цвет каймы бежит вместе с барабаном редкостей.
		local shade = Ui.new("Highlight", {
			FillColor = BLACK,
			FillTransparency = 0,
			OutlineColor = WHITE,
			OutlineTransparency = 0,
			DepthMode = Enum.HighlightDepthMode.Occluded,
			Parent = shown,
		})
		shown.Parent = workspace
		back.Parent = workspace
		DiveScene.focus(true)
		name.Text, info.Text, income.Text, odds.Text = "???", "", "", ""
		name.TextColor3 = WHITE
		flash.BackgroundTransparency = 0
		TweenService:Create(flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		frame.Visible = true
		local from = os.clock()
		local whirl = 5.5
		local angle = 0
		spin = RunService.RenderStepped:Connect(function(dt: number)
			angle += whirl * dt
			whirl += (1.5 - whirl) * math.min(1, dt * 0.9)
			local t = os.clock() - from
			local at = SPOT + Vector3.new(0, math.sin(t * 2) * 0.35, 0)
			shown:PivotTo(CFrame.new(at) * CFrame.Angles(tilt, angle, 0))
			local eye = workspace.CurrentCamera.CFrame.Position
			back.Position = at + (at - eye).Unit * 7
			FishModel.animate(rig, os.clock() - from)
			burst.Rotation = (os.clock() - from) * 22
		end)

		-- Чем реже рыба, тем темнее вокруг и тем сильнее дрожит кадр перед раскрытием.
		local hype = ScreenFx.hype(rarity.id)
		local tint = rarityColor(rarity)

		-- Барабан редкостей: мелькает всё медленнее и останавливается на настоящей.
		-- Название мелькает быстро, а большие лучи меняют цвет не чаще трёх раз в секунду:
		-- частое мигание во весь экран опасно для глаз.
		local steps = 19
		local tintAt = 0
		for i = 1, steps do
			if not alive() then
				return
			end
			-- Последние шаги идут подряд к финалу: чем реже существо, тем дольше надежда.
			local index = if i == steps
				then final
				else (final - (steps - i) - 1) % #Config.Rarities + 1
			local r = Config.Rarities[index]
			rarityText.Text = string.upper(r.name)
			rarityText.TextColor3 = rarityColor(r)
			if i == steps or os.clock() - tintAt >= 0.36 then
				tintAt = os.clock()
				for _, ray in rays do
					ray.BackgroundColor3 = rarityColor(r)
				end
				shade.OutlineColor = rarityColor(r)
				rim.Color = rarityColor(r)
			end
			pop.Scale = 1.18
			TweenService:Create(pop, TweenInfo.new(0.1), { Scale = 1 }):Play()
			tick.PlaybackSpeed = 1 + i * 0.04
			tick:Play()
			if hype > 0.4 and i > steps - 7 then
				local near = (i - steps + 7) / 7
				ScreenFx.rumble(near * near * hype * 0.5)
				ScreenFx.darken(near * hype * 0.9, tint, 0.2)
			end
			if not skipped and i < steps then
				task.wait(0.045 + (i / steps) ^ 3 * 0.36)
			end
		end
		-- У легендарных и выше — пауза в темноте: вот-вот.
		task.wait(if skipped then 0 else 0.4 + 0.7 * math.max(0, hype - 0.5))
		if not alive() then
			return
		end

		-- Вспышка: силуэт становится существом.
		flash.BackgroundTransparency = 0
		TweenService:Create(flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		ScreenFx.rumble(0)
		ScreenFx.shake(0.25 + 1.7 * hype)
		ScreenFx.flash(tint:Lerp(WHITE, 0.25), 0.35 + 0.6 * hype, 0.45 + 0.5 * hype)
		ScreenFx.darken(if hype > 0.5 then 0.45 else 0, tint, 0.6)
		if hype > 0.6 then
			ScreenFx.confetti(math.floor(110 * hype))
		end
		shade:Destroy()
		FishFx.attach(shown, true, 1.4)
		sparks.Color = ColorSequence.new(WHITE, rarityColor(rarity))
		sparks:Emit(14 + final * 9)
		-- Рыба «выпрыгивает» из силуэта: сжата, больше обычного, на месте.
		task.spawn(function()
			local at = os.clock()
			while model == shown and os.clock() - at < 0.4 do
				local u = (os.clock() - at) / 0.4
				shown:ScaleTo(full * (1 + math.sin(u * math.pi * 1.5) * 0.28 * (1 - u)))
				task.wait()
			end
			if model == shown then
				shown:ScaleTo(full)
			end
		end)
		win.PlaybackSpeed = 0.9 + final * 0.04
		win:Play()
		pop.Scale = 1.7
		TweenService:Create(pop, TweenInfo.new(0.45, Enum.EasingStyle.Back), { Scale = 1 }):Play()
		local size = Fishing.sizeById(result.fish.size)
		local mutation = Fishing.mutationById(result.fish.mutation)
		odds.Text = "[1 in " .. Format.big(result.oneIn) .. "]"
		odds.TextColor3 = rarityColor(rarity):Lerp(WHITE, 0.3)
		name.Text = (if size.id == "normal" then "" else string.upper(size.name) .. " ")
			.. (if mutation then mutation.name .. " " else "")
			.. fish.name
		name.TextColor3 = if mutation then mutation.color:Lerp(WHITE, 0.2) else WHITE
		info.Text = (if extra.isNew then "NEW!  ·  " else "")
			.. Config.Zones[result.zone].name
			.. "  ·  "
			.. Format.meters(result.depth)
		income.Text = "+$" .. Format.big(result.fish.income) .. "/s"
	end

	return {
		play = play,
		hide = hide,
		skip = function()
			skipped = true
		end,
	}
end

return Hatch
