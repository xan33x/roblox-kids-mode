--!strict
-- Снаряжение за спиной (решение владельца от 27.12.2026): удочка в кожаном держателе у правого бедра,
-- кончиком вверх, и гарпунное ружьё наискосок через плечо, на ремне. Здесь — где что висит и как
-- выглядит; вешает и снимает Controllers/Gear, достают PocketDice (удочку) и GunPose (ружьё).
-- Место задано в системе туловища (UpperTorso): +X вправо, −Z вперёд. Размеры — от самого туловища,
-- поэтому подходит и большим, и маленьким.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Harpoon = require(script.Parent.Harpoon)
local Ui = require(script.Parent.Ui)

local BackGear = {}

-- Кто уже взял ружьё в руки: за спиной его нет (ставит Controllers/KrakenFight).
BackGear.armed = {} :: { [Player]: boolean }

local M = Enum.Material
local LEATHER, DARK = Color3.fromRGB(122, 74, 42), Color3.fromRGB(78, 46, 28)
local BRASS = Color3.fromRGB(206, 164, 84)
local ROD_SIZE = 0.84 -- за спиной удочка чуть короче, чем в руке: не цепляет камеру
BackGear.GunSize = 0.68

function BackGear.torso(character: Model): BasePart?
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	return if torso and torso:IsA("BasePart") then torso else nil
end

-- Рукоять удочки за спиной, −Z к кончику.
function BackGear.rodSlot(size: Vector3): CFrame
	local at = Vector3.new(size.X * 0.36, -size.Y * 0.52, size.Z / 2 + 0.44)
	return CFrame.lookAlong(at, Vector3.new(-0.3, 0.93, 0.17), -Vector3.zAxis)
end

-- Рукоять ружья: приклад над правым плечом, дуло вниз к левому бедру, плашмя к спине.
function BackGear.gunSlot(size: Vector3): CFrame
	local at = Vector3.new(size.X * 0.27, size.Y * 0.36, size.Z / 2 + 0.36)
	local dir = Vector3.new(-0.5, -0.87, 0).Unit
	return CFrame.lookAlong(at, dir, Vector3.new(-dir.Y, dir.X, 0))
end

local function piece(parent: Instance, name: string, size: Vector3, at: CFrame, color: Color3): Part
	return Ui.new("Part", {
		Name = name,
		Size = size,
		CFrame = at,
		Color = color,
		Material = M.Leather,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
		Parent = parent,
	})
end

-- Держатель: стакан под рукоять, зажим на бланке, подкладка и ремень через грудь.
local function holster(parent: Instance, size: Vector3)
	local model = Ui.new("Model", { Name = "Holster", Parent = parent })
	local slot = BackGear.rodSlot(size)
	local function tube(name: string, z: number, long: number, d: number, color: Color3): Part
		local at = slot * CFrame.new(0, 0, z) * CFrame.Angles(0, math.pi / 2, 0)
		local part = piece(model, name, Vector3.new(long, d, d), at, color)
		part.Shape = Enum.PartType.Cylinder
		return part
	end
	tube("Cup", 0.42, 0.62, 0.42, LEATHER)
	tube("Rim", 0.13, 0.08, 0.48, BRASS).Material = M.Metal
	tube("Heel", 0.74, 0.08, 0.36, DARK)
	tube("Clip", -1.55, 0.2, 0.3, LEATHER)
	tube("Clip", -1.55, 0.06, 0.34, BRASS).Material = M.Metal
	-- Подкладка между спиной и зажимами.
	local back = size.Z / 2 + 0.05
	for _, z in { 0.4, -1.55 } do
		local at = slot * Vector3.new(0, 0, z)
		local deep = at.Z - back
		piece(
			model,
			"Pad",
			Vector3.new(0.34, 0.3, deep),
			CFrame.new(at.X, at.Y, back + deep / 2),
			DARK
		)
	end
	-- Ремень: спереди и сзади от левого плеча к правому бедру.
	local wide, high = size.X * 0.8, size.Y * 0.96
	local long, turn = math.sqrt(wide * wide + high * high), math.atan2(wide, high)
	for _, side in { -1, 1 } do
		local z = side * (size.Z / 2 + 0.02)
		local at = CFrame.new(0, 0, z) * CFrame.Angles(0, 0, turn)
		piece(model, "Strap", Vector3.new(0.26, long, 0.07), at, LEATHER)
		for _, edge in { -0.1, 0.1 } do
			piece(
				model,
				"Stitch",
				Vector3.new(0.025, long * 0.98, 0.075),
				at * CFrame.new(edge, 0, side * 0.004),
				DARK
			)
		end
		if side < 0 then
			local buckle = piece(
				model,
				"Buckle",
				Vector3.new(0.38, 0.3, 0.1),
				at * CFrame.new(0, -0.1, 0),
				BRASS
			)
			buckle.Material = M.Metal
			piece(model, "Hole", Vector3.new(0.2, 0.15, 0.12), at * CFrame.new(0, -0.1, 0), LEATHER)
		end
	end
	piece(
		model,
		"Strap",
		Vector3.new(0.28, 0.07, size.Z + 0.1),
		CFrame.new(-size.X * 0.4, size.Y * 0.49, 0) * CFrame.Angles(0, 0, turn * 0.5),
		LEATHER
	)
	return model
end

-- Прикрепить модель, стоящую в системе туловища, к самому туловищу.
local function attach(model: Model, torso: BasePart)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part.Massless = true
			part.CastShadow = false -- полсотни мелких деталей на игрока
			part.CFrame = torso.CFrame * part.CFrame
			part.Anchored = false
			Ui.new("WeldConstraint", { Part0 = torso, Part1 = part, Parent = part })
		end
	end
end

export type Gear = { holster: Model, rod: Model, gun: Model }

function BackGear.build(torso: BasePart, tier: number): Gear
	local size = torso.Size
	local rod = RodModel.build(tier)
	rod.Name = "BackRod"
	rod:ScaleTo(ROD_SIZE)
	rod:PivotTo(BackGear.rodSlot(size))
	local gun = Harpoon.display()
	gun.Name = "BackGun"
	gun:ScaleTo(BackGear.GunSize)
	gun:PivotTo(BackGear.gunSlot(size))
	local gear = { holster = holster(nil :: any, size), rod = rod, gun = gun }
	for _, model in gear :: { [string]: Model } do
		attach(model, torso)
	end
	return gear
end

return BackGear
