--!strict
-- Икринка и вылупление. Икринка дрожит на крючке и лопается → чёрный силуэт крутится, а сверху,
-- как на барабане, выбирается редкость → вспышка, существо в цвете, имя, доход.
-- Что внутри, уже решил сервер (Systems/Fishing); здесь только показ.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local Hatch = {}

local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new()
-- Secret в справочнике почти чёрный: на тёмном фоне его не видно.
local function rarityColor(rarity: Types.Rarity): Color3
	return if rarity.id == "secret" then Color3.fromRGB(225, 225, 240) else rarity.color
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
	-- Лучи за существом: клинья-рамки по кругу, цвет — по редкости.
	local burst = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 240),
		Size = UDim2.fromOffset(10, 10),
		BackgroundTransparency = 1,
		Parent = body,
	})
	local rays: { Frame } = {}
	for i = 1, 9 do
		local ray = Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(46, 620),
			Rotation = i * 20,
			BorderSizePixel = 0,
			Parent = burst,
		})
		Ui.new("UIGradient", {
			Rotation = 90,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.5, 0.45),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = ray,
		})
		rays[i] = ray
	end
	local view = Ui.new("ViewportFrame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 240),
		Size = UDim2.fromOffset(420, 330),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(225, 232, 245),
		LightColor = Color3.fromRGB(255, 245, 225),
		LightDirection = Vector3.new(-0.6, -1, 0.8),
		ZIndex = 3,
		Parent = body,
	})
	local world = Ui.new("WorldModel", { Parent = view })
	local eye = Ui.new("Camera", { FieldOfView = 30, Parent = view })
	view.CurrentCamera = eye

	local function label(y: number, height: number, z: number?): TextLabel
		local l = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.fromOffset(740, height),
			ZIndex = z or 4,
			Parent = body,
		})
		Ui.new("UIStroke", { Thickness = 4, Color = Color3.fromRGB(12, 16, 30), Parent = l })
		return l
	end
	local rarityText = label(0, 66)
	local pop = Ui.new("UIScale", { Parent = rarityText })
	local odds = label(64, 34)
	local name = label(388, 50)
	local info = label(438, 28)
	info.Font = Enum.Font.GothamBold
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

	local function hide()
		frame.Visible = false
		if spin then
			spin:Disconnect()
			spin = nil
		end
		world:ClearAllChildren()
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
		local model = FishModel.create(fish.id, 2, result.fish.mutation)
		local extents = model:GetExtentsSize()
		local away = math.max(extents.Y * 2.6, math.max(extents.X, extents.Z) * 2)
		model.Parent = world
		eye.CFrame = CFrame.lookAt(Vector3.new(0, away * 0.16, -away), Vector3.zero)
		local rig = FishModel.rig(model)
		view.ImageColor3 = BLACK -- силуэт
		name.Text, info.Text, income.Text, odds.Text = "???", "", "", ""
		name.TextColor3 = WHITE
		frame.BackgroundTransparency = 0.45
		flash.BackgroundTransparency = 0
		TweenService:Create(flash, TweenInfo.new(0.35), { BackgroundTransparency = 1 }):Play()
		frame.Visible = true
		local from = os.clock()
		local whirl = 5.5
		local angle = 0
		spin = RunService.RenderStepped:Connect(function(dt: number)
			angle += whirl * dt
			whirl += (1.5 - whirl) * math.min(1, dt * 0.9)
			model:PivotTo(CFrame.Angles(0, angle, 0))
			FishModel.animate(rig, os.clock() - from)
			burst.Rotation = (os.clock() - from) * 22
		end)

		-- Барабан редкостей: мелькает всё медленнее и останавливается на настоящей.
		local steps = 19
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
			for _, ray in rays do
				ray.BackgroundColor3 = rarityColor(r)
			end
			pop.Scale = 1.18
			TweenService:Create(pop, TweenInfo.new(0.1), { Scale = 1 }):Play()
			tick.PlaybackSpeed = 1 + i * 0.04
			tick:Play()
			if not skipped and i < steps then
				task.wait(0.045 + (i / steps) ^ 3 * 0.36)
			end
		end
		task.wait(if skipped then 0 else 0.45)
		if not alive() then
			return
		end

		-- Вспышка: силуэт становится существом.
		flash.BackgroundTransparency = 0
		TweenService:Create(flash, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		view.ImageColor3 = WHITE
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
		name.TextColor3 = if mutation then Ui.ACCENT else WHITE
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
