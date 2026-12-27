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

-- Возвращает true, если пришлось собирать заново: это дорого, за шаг собираем одного.
local function step(player: Player, eye: Vector3, build: boolean): boolean
	local character = player.Character
	local torso = if character then BackGear.torso(character) else nil
	if not (character and torso) then
		drop(player)
		return false
	end
	if (torso.Position - eye).Magnitude > RANGE then
		-- Далеко — прячем, а не ломаем: на забросе камера улетает от пирса и сразу возвращается.
		local far = worn[player]
		if far then
			for _, model in far.gear :: { [string]: Model } do
				model.Parent = nil
			end
		end
		return false
	end
	local value = player:GetAttribute("RodEquipped")
	local tier = if typeof(value) == "number" then value else 1
	local one = worn[player]
	-- Внешность подгружается позже персонажа и меняет туловище.
	if one and (one.torso ~= torso or one.tier ~= tier or one.size ~= torso.Size) then
		drop(player)
		one = nil
	end
	local fresh = one == nil
	if not one then
		if not build then
			return false
		end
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
			if on then
				-- Пока модели не было, чужая катсцена могла кончиться и оставить её невидимой.
				for _, part in model:GetDescendants() do
					if part:IsA("BasePart") then
						part.LocalTransparencyModifier = 0
					end
				end
			end
			model.Parent = parent
		end
	end
	show(gear.holster, true)
	show(gear.rod, not inHand)
	show(gear.gun, not BackGear.armed[player])
	return fresh
end

function Gear.start()
	Players.PlayerRemoving:Connect(function(player: Player)
		drop(player)
		BackGear.armed[player] = nil
	end)
	while true do
		local camera = workspace.CurrentCamera
		if camera then
			local built = false
			for _, player in Players:GetPlayers() do
				built = step(player, camera.CFrame.Position, not built) or built
			end
		end
		task.wait(STEP)
	end
end

return Gear
