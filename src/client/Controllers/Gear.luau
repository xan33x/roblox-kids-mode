--!strict
-- Вешает снаряжение за спину всем игрокам рядом (client/BackGear): держатель виден всегда, удочка —
-- пока её нет в руках, ружьё — пока не идёт бой. Собирается у каждого клиента своё, серверу это не
-- нужно: удочку в руку он даёт только на время заброса (Systems/Shop).

local Players = game:GetService("Players")

local BackGear = require(script.Parent.Parent.BackGear)

local Gear = {}

local RANGE = 140 -- дальше камеры не собираем
local STEP = 0.15

type Worn = { torso: BasePart, size: Vector3, tier: number, gear: BackGear.Gear }
local worn: { [Player]: Worn } = {}

local function drop(player: Player)
	local one = worn[player]
	if one then
		worn[player] = nil
		for _, model in one.gear :: { [string]: Model } do
			model:Destroy()
		end
	end
end

local function step(player: Player, eye: Vector3)
	local character = player.Character
	local torso = if character then BackGear.torso(character) else nil
	if not (character and torso) or (torso.Position - eye).Magnitude > RANGE then
		drop(player)
		return
	end
	local value = player:GetAttribute("RodEquipped")
	local tier = if typeof(value) == "number" then value else 1
	local one = worn[player]
	-- Внешность подгружается позже персонажа и меняет туловище.
	if one and (one.torso ~= torso or one.tier ~= tier or one.size ~= torso.Size) then
		drop(player)
		one = nil
	end
	if not one then
		one = {
			torso = torso,
			size = torso.Size,
			tier = tier,
			gear = BackGear.build(torso, tier),
		}
		worn[player] = one
	end
	local gear = (one :: Worn).gear
	local inHand = character:FindFirstChild("HeldRod") ~= nil
		or player:GetAttribute("Training") == true
	local function show(model: Model, on: boolean)
		local parent = if on then character else nil
		if model.Parent ~= parent then
			model.Parent = parent
		end
	end
	show(gear.holster, true)
	show(gear.rod, not inHand)
	show(gear.gun, not BackGear.armed[player])
end

function Gear.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		drop(player)
		BackGear.armed[player] = nil
	end)
	while true do
		local camera = workspace.CurrentCamera
		if camera then
			for _, player in Players:GetPlayers() do
				step(player, camera.CFrame.Position)
			end
		end
		task.wait(STEP)
	end
end

return Gear
