--!strict
-- Гарпунное ружьё для боя с Кракеном (Controllers/KrakenFight): есть только у клиента, у каждого бойца
-- в руках (стойка — client/GunPose). Модели — art/harbor/shells.py: ружьё с патронташем на левом боку,
-- затвор, гарпун и пять патронов (client/KrakenShells). Гарпун лежит в стволе, вылетает на верёвке,
-- втыкается и возвращается. Ствол и остриё смотрят в −Z; ноль ружья — рукоять, ноль гарпуна —
-- середина древка.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local KrakenFrost = require(script.Parent.KrakenFrost)
local KrakenShells = require(script.Parent.KrakenShells)
local Skins = require(game:GetService("ReplicatedStorage").Shared.Skins)
local Ui = require(script.Parent.Ui)

local Harpoon = {}

local SCALE = 1 / 8 -- модели нарисованы крупнее: так на них хватает мелкой фактуры
local AMMO = Config.Kraken.Ammo
Harpoon.Tip = 2.95 -- от нуля гарпуна до острия
Harpoon.Core = CFrame.new(0, 0, -1.95) -- светящаяся сердцевина
Harpoon.Load = CFrame.new(0, 0.38, -1.75) -- где гарпун лежит в ружье
Harpoon.Muzzle = Vector3.new(0, 0.38, -2.95)
-- Хваты: рукоять, цевьё, затвор и на сколько он отводится.
Harpoon.Grip = Vector3.new(0, -0.3, 0.1)
Harpoon.Fore = Vector3.new(0, -0.3, -1.18)
Harpoon.Handle = Vector3.new(-0.3, 0.47, -0.62)
Harpoon.Pull = 0.6
local EYE = Vector3.new(0, 0.78, -0.72) -- линза прицела

export type Harpoon = {
	model: Model, -- ружьё, патроны и гарпун вместе
	-- Ружьё в руках; bolt — насколько отведён затвор, 0…1.
	hold: (at: CFrame, bolt: number) -> (),
	-- Из-за спины ружьё достают уменьшенным: там оно короче, чем в руках.
	scale: (k: number) -> (),
	-- Какой патрон сейчас не в патронташе и где он на пути в ствол (KrakenShells.path); nil — все на
	-- месте: на пустое гнездо встаёт новый.
	feed: (ammo: string?, u: number, spin: number) -> (),
	-- Где сейчас этот патрон в мире.
	shell: (ammo: string) -> CFrame,
	-- Обледенение от патронника, 0…1.
	frost: (grow: number) -> (),
	-- Лёд осыпается.
	thaw: () -> (),
	-- Гарпун.
	place: (at: CFrame) -> (),
	-- Насколько заряжен попаданиями: сердцевина светится и сыплет искрами, на ружье горят деления.
	charge: (share: number, color: Color3) -> (),
	-- Верёвка от ружья до хвоста гарпуна; nil — убрать. slack — провисание, студов.
	rope: (from: Vector3?, slack: number) -> (),
	flying: (on: boolean) -> (),
	-- Луч прицела до точки to; nil — погасить.
	laser: (to: Vector3?, color: Color3) -> (),
	destroy: () -> (),
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local ROPE, CYAN, DIM = rgb(255, 176, 60), rgb(90, 230, 255), rgb(28, 44, 58)

local function ghost(name: string, size: number, parent: Instance): Part
	return Ui.new("Part", {
		Name = name,
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * size,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
end

type Parts = {
	gun: Skins.Prop?,
	bolt: Skins.Prop?,
	spear: Skins.Prop?,
	shells: { [string]: KrakenShells.Shell },
	cells: { BasePart }, -- четыре деления и кольцо у дула
}
local function assemble(model: Model): Parts
	local gun = Skins.prop("harpoon_gun", model, SCALE)
	local cells: { BasePart } = {}
	if gun then
		for name, part in gun.glow do
			local index = tonumber(name:match("Cell(%d)$"))
			if index then
				cells[index] = part
			elseif name:find("Muzzle") then
				cells[5] = part
			else
				part.Color = CYAN
			end
		end
	end
	local shells: { [string]: KrakenShells.Shell } = {}
	for _, ammo in AMMO do
		local shell = KrakenShells.build(ammo, model)
		if shell then
			shells[ammo] = shell
		end
	end
	return {
		gun = gun,
		bolt = Skins.prop("harpoon_bolt", model, SCALE),
		spear = Skins.prop("harpoon_spear", model, SCALE),
		shells = shells,
		cells = cells,
	}
end

-- Ружьё с гарпуном и патронами для спины (client/BackGear): просто модель, ноль — рукоять.
function Harpoon.display(): Model
	local model = Ui.new("Model", { Name = "Harpoon" })
	local made = assemble(model)
	if made.bolt then
		made.bolt.put(CFrame.new(Harpoon.Handle))
	end
	if made.spear then
		made.spear.put(Harpoon.Load)
	end
	for ammo, shell in made.shells do
		shell.put(KrakenShells.slot(ammo))
	end
	-- Не заряжено: огоньки едва тлеют.
	for _, part in made.cells do
		part.Material, part.Color = Enum.Material.SmoothPlastic, rgb(40, 84, 100)
	end
	model.WorldPivot = CFrame.identity
	return model
end

function Harpoon.build(): Harpoon
	local model = Ui.new("Model", { Name = "Harpoon" })
	local made = assemble(model)
	-- На сердцевине держатся свет, искры, следы и верёвка.
	local core = ghost("Core", 0.42, model)
	core.Material, core.Transparency, core.Color = Enum.Material.Neon, 0, CYAN
	local light = Ui.new("PointLight", {
		Color = CYAN,
		Range = 9,
		Brightness = 0.6,
		Shadows = false,
		Parent = core,
	})
	local sparks = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		LightEmission = 1,
		LightInfluence = 0,
		Rate = 0,
		Lifetime = NumberRange.new(0.25, 0.6),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-200, 200),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = core,
	})
	local function streak(from: Vector3, to: Vector3, seconds: number, clear: number): Trail
		return Ui.new("Trail", {
			Attachment0 = Ui.new("Attachment", { Position = from, Parent = core }),
			Attachment1 = Ui.new("Attachment", { Position = to, Parent = core }),
			FaceCamera = true,
			Enabled = false,
			Lifetime = seconds,
			LightEmission = 0.9,
			LightInfluence = 0,
			Transparency = NumberSequence.new(clear, 1),
			WidthScale = NumberSequence.new(1, 0.05),
			Parent = core,
		})
	end
	-- В полёте он вращается, и два тонких следа по бокам закручиваются спиралью.
	local V = Vector3.new
	local trails = {
		streak(V(-0.3, 0, 0), V(0.3, 0, 0), 0.22, 0.15),
		streak(V(-0.8, 0, 0.8), V(-1.15, 0, 0.8), 0.34, 0.1),
		streak(V(0.8, 0, 0.8), V(1.15, 0, 0.8), 0.34, 0.1),
	}
	-- Верёвка: от ружья до хвоста гарпуна.
	local hand = Ui.new("Attachment", { Name = "HarpoonHand", Parent = workspace.Terrain })
	local tail = Ui.new("Attachment", { Parent = core })
	local rope = Ui.new("Beam", {
		Attachment0 = hand,
		Attachment1 = tail,
		Color = ColorSequence.new(ROPE),
		LightInfluence = 1,
		Width0 = 0.15,
		Width1 = 0.15,
		Segments = 14,
		FaceCamera = true,
		Enabled = false,
		Parent = core,
	})
	-- Луч прицела и точка на цели.
	local eye = Ui.new("Attachment", { Name = "HarpoonEye", Parent = workspace.Terrain })
	local mark = Ui.new("Attachment", { Name = "HarpoonMark", Parent = workspace.Terrain })
	local sight = Ui.new("Beam", {
		Attachment0 = eye,
		Attachment1 = mark,
		Width0 = 0.05,
		Width1 = 0.12,
		Segments = 1,
		FaceCamera = true,
		LightEmission = 1,
		LightInfluence = 0,
		Transparency = NumberSequence.new(0.75, 0.35),
		Enabled = false,
		Parent = core,
	})
	local dot = ghost("HarpoonDot", 0.5, model)
	dot.Material = Enum.Material.Neon
	model.Parent = workspace

	local size = 1
	local out: { ammo: string, u: number, spin: number }? = nil
	local born: { [string]: number } = {} -- когда гнездо снова заняли
	local places: { [string]: CFrame } = {}
	local crust: KrakenFrost.Crust? = nil
	local frozen, last = 0, CFrame.identity
	return {
		model = model,
		hold = function(at, bolt)
			last = at
			if made.gun then
				made.gun.put(at, size)
			end
			if made.bolt then
				local back = Harpoon.Handle + Vector3.new(0, 0, Harpoon.Pull * bolt)
				made.bolt.put(at * CFrame.new(back * size), size)
			end
			local t = os.clock()
			for ammo, shell in made.shells do
				local slot = KrakenShells.slot(ammo)
				local grown = math.clamp((t - (born[ammo] or 0)) / 0.3, 0, 1)
				local away = out
				if away and away.ammo == ammo then
					slot = KrakenShells.path(ammo, away.u, away.spin)
					shell.show(away.u < 0.985) -- дальше он внутри ствола
					grown = 1
				elseif grown < 1 then
					slot += Vector3.new(0, -0.25 * (1 - grown) ^ 2, 0)
				end
				local place = at * CFrame.new(slot.Position * size) * slot.Rotation
				places[ammo] = place
				shell.put(place, size * (0.2 + 0.8 * grown))
				shell.blink(t)
			end
			eye.WorldPosition = at * (EYE * size)
			if crust then
				crust.step(at, size, frozen, 0)
			end
		end,
		scale = function(k)
			size = k
		end,
		feed = function(ammo, u, spin)
			local before = out
			if before and before.ammo ~= ammo then
				born[before.ammo] = os.clock()
				local shell = made.shells[before.ammo]
				if shell then
					shell.show(true)
				end
			end
			out = if ammo then { ammo = ammo, u = u, spin = spin } else nil
		end,
		shell = function(ammo)
			return places[ammo] or last
		end,
		frost = function(grow)
			frozen = grow
			if grow > 0 and not crust and model.Parent then
				crust = KrakenFrost.crust("gun_ice", SCALE, KrakenShells.Tray)
			end
		end,
		thaw = function()
			if crust then
				crust.shatter(9, 0.12)
				crust = nil
			end
			frozen = 0
		end,
		place = function(at)
			if made.spear then
				made.spear.put(at, size)
			end
			core.CFrame = at * CFrame.new(Harpoon.Core.Position * size)
			tail.Position = Vector3.new(0, 0, (0.6 - Harpoon.Core.Z) * size)
		end,
		charge = function(share, color)
			local bright = color:Lerp(Color3.new(1, 1, 1), 0.15 + 0.3 * share)
			core.Color = bright
			light.Color = color
			light.Brightness = 0.4 + 0.9 * share
			light.Range = 6 + 4 * share
			sparks.Rate = 34 * share
			sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
			for _, trail in trails do
				trail.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
			end
			for i, cell in made.cells do
				cell.Color = if i > 4 or share * 4 > i - 0.6 then bright else DIM
			end
		end,
		rope = function(from, slack)
			rope.Enabled = from ~= nil
			if from then
				hand.WorldPosition = from
				-- Концы смотрят вниз: чем больше провис, тем сильнее тянет середину к земле.
				hand.WorldAxis = -Vector3.yAxis
				tail.WorldAxis = Vector3.yAxis
				rope.CurveSize0, rope.CurveSize1 = slack, slack
			end
		end,
		flying = function(on)
			for _, trail in trails do
				trail.Enabled = on
			end
		end,
		laser = function(to, color)
			sight.Enabled = to ~= nil
			dot.Transparency = if to then 0.15 else 1
			if to then
				mark.WorldPosition = to
				dot.Position = to
				dot.Color = color
				sight.Color = ColorSequence.new(color)
			end
		end,
		destroy = function()
			if crust then
				crust.destroy()
			end
			hand:Destroy()
			eye:Destroy()
			mark:Destroy()
			model:Destroy()
		end,
	}
end

return Harpoon
