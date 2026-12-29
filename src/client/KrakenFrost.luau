--!strict
-- Лёд ледяного патрона: корка на ружье, на голове и на щупальцах Кракена (модели gun_ice, kraken_ice,
-- arm_ice из art/harbor). Корка сложена из отдельных кусков: они нарастают от места попадания, потом
-- трескаются и осыпаются. Зовут client/KrakenAmmo и Controllers/KrakenFight.

local RunService = game:GetService("RunService")

local Skins = require(game:GetService("ReplicatedStorage").Shared.Skins)

local KrakenFrost = {}

local GRAVITY = 74
local MELT = 0.45 -- последние секунды полёта кусок тает

type Piece = { part: BasePart, at: Vector3, turn: CFrame, size: Vector3, order: number }
type Shard = {
	part: BasePart,
	at: Vector3,
	turn: CFrame,
	speed: Vector3,
	spin: Vector3,
	left: number,
}

export type Crust = {
	-- at — где предмет сейчас; grow 0…1 — насколько оброс; shake — на сколько студов дрожит перед тем,
	-- как треснуть.
	step: (at: CFrame, scale: number, grow: number, shake: number) -> (),
	-- Осыпается: куски летят от середины со скоростью speed и падают. delay — не все разом.
	shatter: (speed: number, delay: number) -> (),
	destroy: () -> (),
}

local flying: { Shard } = {}
local parts: { BasePart }, frames: { CFrame } = {}, {}

RunService.Heartbeat:Connect(function(dt: number)
	if #flying == 0 then
		return
	end
	dt = math.min(dt, 0.05)
	table.clear(parts)
	table.clear(frames)
	for i = #flying, 1, -1 do
		local shard = flying[i]
		shard.left -= dt
		if shard.left <= 0 or not shard.part.Parent then
			shard.part:Destroy()
			table.remove(flying, i)
			continue
		end
		shard.speed -= Vector3.new(0, GRAVITY * dt, 0)
		shard.at += shard.speed * dt
		local w = shard.spin * dt
		shard.turn *= CFrame.Angles(w.X, w.Y, w.Z)
		if shard.left < MELT then
			shard.part.Transparency = 1 - shard.left / MELT
		end
		table.insert(parts, shard.part)
		table.insert(frames, CFrame.new(shard.at) * shard.turn)
	end
	workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end)

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- from — точка, с которой начинает обмерзать, в осях модели.
function KrakenFrost.crust(name: string, scale: number, from: Vector3): Crust?
	local model = Skins.place(name, CFrame.identity, workspace, scale)
	if not model then
		return nil
	end
	local pieces: { Piece } = {}
	local far = 0.01
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CastShadow = false
			part.Transparency = 1
			local away = (part.Position - from).Magnitude
			far = math.max(far, away)
			table.insert(pieces, {
				part = part,
				at = part.Position,
				turn = part.CFrame.Rotation,
				size = part.Size,
				order = away,
			})
		end
	end
	for _, piece in pieces do
		piece.order /= far
	end
	local whole, gone = CFrame.identity, false
	return {
		step = function(at, size, grow, shake)
			if gone then
				return
			end
			whole = at
			local t = os.clock() * 40
			for i, piece in pieces do
				-- Кусок вырастает из середины с маленьким перелётом: лёд схватывается рывком.
				local k = math.clamp((grow - piece.order * 0.7) / 0.3, 0, 1)
				local swell = size * (0.25 + 0.75 * smooth(k * 1.25))
				piece.part.Transparency = if k <= 0 then 1 else 0
				piece.part.Size = piece.size * swell
				local place = piece.at * size
				if shake > 0 then
					place += Vector3.new(math.noise(t, i), math.noise(t, i, 5), math.noise(t, i, 9)) * shake
				end
				piece.part.CFrame = at * CFrame.new(place) * piece.turn
			end
		end,
		shatter = function(speed, delay)
			if gone then
				return
			end
			gone = true
			for _, piece in pieces do
				local part = piece.part
				if part.Transparency >= 1 then
					part:Destroy()
					continue
				end
				task.delay(math.random() * delay, function()
					if not part.Parent then
						return
					end
					local out = part.Position - whole.Position
					local wild =
						Vector3.new(math.random() - 0.5, math.random() * 0.8, math.random() - 0.5)
					local way = (if out.Magnitude > 0.05 then out.Unit else Vector3.yAxis) + wild
					table.insert(flying, {
						part = part,
						at = part.Position,
						turn = part.CFrame.Rotation,
						speed = way * speed * (0.5 + 0.7 * math.random()),
						spin = Vector3.new(
							math.random() - 0.5,
							math.random() - 0.5,
							math.random() - 0.5
						) * 13,
						left = 1.1 + 0.5 * math.random(),
					})
				end)
			end
			task.delay(delay + 2.2, model.Destroy, model)
		end,
		destroy = function()
			gone = true
			model:Destroy()
		end,
	}
end

return KrakenFrost
