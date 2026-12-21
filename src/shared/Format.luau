--!strict
-- Короткая запись больших чисел: 1.5K, 25M, 3.2B ... до Sxd (10^51).

local Format = {}

local SUFFIXES = {
	"",
	"K",
	"M",
	"B",
	"T",
	"Qa",
	"Qi",
	"Sx",
	"Sp",
	"Oc",
	"No",
	"Dc",
	"Ud",
	"Dd",
	"Td",
	"Qad",
	"Qid",
	"Sxd",
}

function Format.big(n: number): string
	if n ~= n then
		return "0"
	end
	local sign = if n < 0 then "-" else ""
	n = math.abs(n)
	if n < 1000 then
		return sign .. tostring(math.floor(n))
	end
	local tier = math.min(math.floor(math.log10(n) / 3), #SUFFIXES - 1)
	local value = n / 10 ^ (tier * 3)
	local text = if value >= 100
		then string.format("%d", math.floor(value))
		elseif value >= 10 then string.format("%.1f", math.floor(value * 10) / 10)
		else string.format("%.2f", math.floor(value * 100) / 100)
	if string.find(text, ".", 1, true) then
		-- Убираем только нули после запятой: 2.50K → 2.5K, 3.00M → 3M.
		text = string.gsub(text, "0+$", "")
		text = string.gsub(text, "%.$", "")
	end
	return sign .. text .. SUFFIXES[tier + 1]
end

function Format.meters(n: number): string
	return Format.big(n) .. " m"
end

return Format
