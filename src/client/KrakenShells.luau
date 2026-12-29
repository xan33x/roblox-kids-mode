--!strict
-- Пять патронов гарпунного ружья (Config.Kraken.Ammo, модели — art/harbor/shells.py): цвет, место в
-- патронташе на левом боку и путь из него в ствол. Все места — в осях ружья (client/Harpoon).
-- Патрон стоит носом вверх, в стволе смотрит вперёд.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)

local KrakenShells = {}

local SCALE = 1 / 10 -- модели нарисованы вдесятеро крупнее: так на них хватает мелкой фактуры
local ORDER = Config.Kraken.Ammo
local FORWARD = CFrame.Angles(-math.pi / 2, 0, 0) -- нос вверх → нос вперёд

KrakenShells.Tray = Vector3.new(0, 0.4, -0.78) -- лоток над корпусом
KrakenShells.Chamber = Vector3.new(0, 0.38, -1.5)

local COLORS: { [string]: Color3 } = {
	plasma = Color3.fromRGB(110, 205, 255),
	fire = Color3.fromRGB(255, 116, 28),
	volt = Color3.fromRGB(52, 120, 255),
	ice = Color3.fromRGB(186, 234, 255),
	tracker = Color3.fromRGB(255, 58, 44),
}
function KrakenShells.color(ammo: string): Color3
	return COLORS[ammo] or COLORS.plasma
end

function KrakenShells.slot(ammo: string): CFrame
	local i = table.find(ORDER, ammo) or 1
	return CFrame.new(-0.43, 0, 0.42 - 0.25 * (i - 1))
end

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Путь патрона: u 0 — в гнезде, 0.25 — вылетел и вертится сбоку, 0.6 — летит к лотку, 0.88 — лёг,
-- 1 — в патроннике. spin — сколько оборотов уже сделал в воздухе.
function KrakenShells.path(ammo: string, u: number, spin: number): CFrame
	local slot = KrakenShells.slot(ammo)
	local out = Vector3.new(-1.02, 0.5, slot.Z * 0.35 - 0.2)
	if u < 0.25 then
		local v = u / 0.25
		-- Сначала вверх из зажимов, потом вбок.
		local at = slot.Position:Lerp(out, v * v) + Vector3.new(0, 0.5 * v * (1 - v), 0)
		return CFrame.new(at)
			* CFrame.Angles(0.35 * v, 0, 0.5 * v)
			* CFrame.Angles(0, spin * math.pi * 2, 0)
	end
	local free = CFrame.new(out)
		* CFrame.Angles(0.35, 0, 0.5)
		* CFrame.Angles(0, spin * math.pi * 2, 0)
	if u < 0.6 then
		return free
	end
	local over = CFrame.new(KrakenShells.Tray + Vector3.new(0, 0.42, 0.06)) * FORWARD
	if u < 0.8 then
		local v = smooth((u - 0.6) / 0.2)
		return free:Lerp(over, v) + Vector3.new(0, 0.35 * 4 * v * (1 - v), 0)
	end
	local lain = CFrame.new(KrakenShells.Tray) * FORWARD
	if u < 0.88 then
		return over:Lerp(lain, ((u - 0.8) / 0.08) ^ 2)
	end
	return lain:Lerp(CFrame.new(KrakenShells.Chamber) * FORWARD, smooth((u - 0.88) / 0.12))
end

-- Быстрая подача между залпами, без сцены: k — секунды с начала. Второе — обороты.
KrakenShells.Quick = 0.72
function KrakenShells.quick(k: number): (number, number)
	if k < 0.14 then
		return 0.25 * k / 0.14, 0
	elseif k < 0.2 then
		return 0.3, 0
	end
	return 0.6 + 0.4 * math.clamp((k - 0.2) / 0.52, 0, 1), 0
end

export type Shell = {
	ammo: string,
	model: Model,
	put: (at: CFrame, scale: number?) -> (),
	show: (on: boolean) -> (),
	-- Мигает огонёк маяка (не чаще трёх раз в секунду), остальные ровно горят.
	blink: (now: number) -> (),
	-- Когти маяка: 0 сложены вдоль корпуса, 1 раскрыты, −1 впились.
	claws: (open: number) -> (),
}

-- fangs — с когтями маяка: нужны, только когда его видно вблизи.
function KrakenShells.build(ammo: string, parent: Instance, fangs: boolean?): Shell?
	local prop = Skins.prop("shell_" .. ammo, parent, SCALE)
	if not prop then
		return nil
	end
	local claws: { Skins.Prop } = {}
	if fangs and ammo == "tracker" then
		for i = 1, 5 do
			local claw = Skins.prop("tracker_claw", prop.model, SCALE)
			if claw then
				claws[i] = claw
			end
		end
	end
	local lamp: MeshPart? = nil
	for name, part in prop.glow do
		if name:find("Lamp") then
			lamp = part
		end
	end
	local at, size, open, shown, lit = CFrame.identity, 1, 0, true, true
	local function pose()
		for i, claw in claws do
			local seat = CFrame.Angles(0, i / #claws * math.pi * 2, 0)
				* CFrame.new(0.072, 0.205, 0)
				* CFrame.Angles(0, 0, -1.05 * math.max(0, open) + 0.22 * math.max(0, -open))
			claw.put(at * (seat.Rotation + seat.Position * size), size)
		end
	end
	return {
		ammo = ammo,
		model = prop.model,
		put = function(where, scale)
			at, size = where, scale or 1
			prop.put(where, size)
			pose()
		end,
		show = function(on)
			if on == shown then
				return
			end
			shown = on
			for _, part in prop.model:GetDescendants() do
				if part:IsA("BasePart") then
					part.Transparency = if on then 0 else 1
				end
			end
		end,
		blink = function(now)
			local on = (now * 2.5) % 1 < 0.5
			if lamp and on ~= lit then
				lit = on
				lamp.Color = if on then Color3.fromRGB(255, 60, 44) else Color3.fromRGB(70, 8, 8)
			end
		end,
		claws = function(k)
			open = k
			pose()
		end,
	}
end

return KrakenShells
