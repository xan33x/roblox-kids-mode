--!strict
-- Твёрдые стволы пальм. Сама модель сталкивается коробкой по габариту кроны: к пальме было бы не
-- подойти. Поэтому ствол повторяют невидимые цилиндры вдоль его изгиба, листья остаются мягкими.

local Kit = require(script.Parent.Kit)

local Palms = {}

type Trunk = { path: (t: number) -> Vector3, base: number, tip: number }

-- Изгиб и толщина — как в моделях (art/harbor/nature.py и scenery.py, palm_trunk).
local TRUNKS: { [string]: Trunk } = {
	palm = {
		path = function(t: number): Vector3
			return Vector3.new(3.2 * t ^ 1.8, 14.5 * t - 0.3, 0.3 * math.sin(t * 3))
		end,
		base = 0.95,
		tip = 0.46,
	},
	nature_palm_fan = {
		path = function(t: number): Vector3
			return Vector3.new(0.5 * math.sin(t * 2.2), 7.2 * t - 0.3, 0.35 * math.sin(t * 3))
		end,
		base = 0.92,
		tip = 0.72,
	},
	nature_palm_lean = {
		path = function(t: number): Vector3
			return Vector3.new(
				8.6 * t ^ 1.25 - 0.9 * math.sin(t * math.pi),
				10.6 * (1 - (1 - t) ^ 1.7) - 0.3,
				0.35 * math.sin(t * 4)
			)
		end,
		base = 0.92,
		tip = 0.42,
	},
}
-- Стыки цилиндров: у земли чаще, там ствол расширяется.
local CUTS = { 0, 0.05, 0.14, 0.3, 0.5, 0.75, 1 }
local MARGIN = 0.3 -- запас: иначе в кору заходят нос и руки

-- frame и scale — те же, с какими поставлена модель name.
function Palms.solid(name: string, frame: CFrame, parent: Instance, scale: number)
	local trunk = TRUNKS[name]
	for i = 2, #CUTS do
		local low, high = CUTS[i - 1], CUTS[i]
		local from, to = trunk.path(low) * scale, trunk.path(high) * scale
		local t = (low + high) / 2
		local radius = trunk.base
			+ (trunk.tip - trunk.base) * t ^ 0.7
			+ trunk.base * 0.55 * math.exp(-t * 16)
		local wide = radius * 2 * scale + MARGIN * 2
		local part = Kit.body(
			parent,
			frame * CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0),
			Vector3.new((to - from).Magnitude + 0.2, wide, wide)
		)
		part.Shape = Enum.PartType.Cylinder
		part.Name = "PalmTrunk"
	end
end

return Palms
