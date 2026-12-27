--!strict
-- Интрига перед вылуплением: общая у яйца из моря (client/HaulScene) и яйца Кракена
-- (client/KrakenPrize). Чем реже, крупнее и необычнее улов, тем дольше яйцо трескается. Сколько денег
-- внутри, до самого раскрытия не видно (владелец, 27.12.2026).

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local Fishing = require(game:GetService("ReplicatedStorage").Shared.Fishing)
local ScreenFx = require(script.Parent.ScreenFx)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local Suspense = {}

local LEAST = 2 -- секунд у самой обычной рыбы
local RARITY, SIZE, MUTATION = 3, 1.1, 1 -- и ещё столько за самую редкую, крупную и необычную
local CRACKS = { 0.3, 0.56, 0.78 } -- когда появляются трещины, доля времени
Suspense.HUSH = 0.9 -- дальше яйцо замирает: сейчас лопнет

function Suspense.seconds(fish: Types.CaughtFish): number
	local size = 0
	for i, one in Config.Sizes do
		if one.id == fish.size then
			size = (i - 1) / (#Config.Sizes - 1)
		end
	end
	local mutation = Fishing.mutationById(fish.mutation)
	-- Доход мутаций — от ×2 до ×50: по нему и видно, насколько она необычная.
	local odd = if mutation then math.clamp(math.log(mutation.income, 2) / 5.6, 0, 1) else 0
	return LEAST
		+ RARITY * ScreenFx.hype(Config.FishById[fish.id].rarity)
		+ SIZE * size
		+ MUTATION * odd
end

-- Сколько трещин уже есть, когда прошла доля k.
function Suspense.cracks(k: number): number
	local count = 0
	for _, at in CRACKS do
		if k >= at then
			count += 1
		end
	end
	return count
end

-- Насколько яйцо выросло: рывком на каждую трещину. 0…1.
function Suspense.swell(k: number): number
	local grown = 0
	for _, at in CRACKS do
		grown += 1 - math.exp(-9 * math.max(0, k - at) / 0.22)
	end
	return grown / #CRACKS
end

-- Насколько сильно дрожит: нарастает, а перед самым раскрытием замирает.
function Suspense.tremble(k: number): number
	if k > Suspense.HUSH then
		return 0.08
	end
	return 0.15 + 0.85 * (k / Suspense.HUSH) ^ 1.6
end

-- Ведёт яйцо до раскрытия. crack — новая трещина (1…3), knock — толчок изнутри; strong — 0…1.
-- Возвращает false, если сцену оборвали.
function Suspense.run(
	seconds: number,
	alive: () -> boolean,
	crack: (count: number) -> (),
	knock: (strong: number) -> ()
): boolean
	local from = os.clock()
	local shown, knockAt = 0, 0.35
	while true do
		local t = os.clock() - from
		local k = t / seconds
		if not alive() then
			return false
		elseif k >= 1 then
			return true
		end
		local count = Suspense.cracks(k)
		if count > shown then
			shown = count
			crack(count)
			knockAt = t + 0.42
		elseif t >= knockAt and k < Suspense.HUSH then
			-- Стучится всё чаще.
			knock(k)
			knockAt = t + 0.62 - 0.3 * k
		end
		task.wait()
	end
end

return Suspense
