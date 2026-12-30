--!strict
-- Карточка улова у нижнего края экрана: редкость, шанс, имя, доход и крупная строка под ними. Одна и
-- та же в забросе (HaulScene: деньги) и в награде за Кракена (Controllers/KrakenFight: опыт), там
-- без шанса. «1 in 50 BILLION» — настоящий шанс при удаче ×1 (Fishing.odds), рядом — удача игрока.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local FishFx = require(script.Parent.FishFx)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Ui = require(script.Parent.Ui)

local CatchCard = {}

export type Card = {
	bottom: TextLabel, -- крупная строка: сколько денег или опыта
	-- note — что дописать к редкости; oneIn — «1 из N» при удаче ×1, luck — какая была у игрока.
	show: (
		fish: Types.CaughtFish,
		note: string,
		isNew: boolean,
		oneIn: number?,
		luck: number?,
		twin: boolean? -- вторая такая же уже в рюкзаке
	) -> (),
	hide: () -> (),
	-- Какую долю экрана снизу займёт карточка: выше неё камера держит рыбу (HaulScene).
	room: (oneIn: number?) -> number,
}

local TALL = 250
local PLAIN = 70 -- на столько ниже карточка без шанса

function CatchCard.new(gui: ScreenGui): Card
	local card = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.91, -6),
		Size = UDim2.fromOffset(820, TALL),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 6,
		Parent = gui,
	})
	local scale = Ui.scaled(card)
	local function line(y: number, height: number, outline: number): TextLabel
		return Ui.label({
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, y),
			Size = UDim2.fromOffset(820, height),
			Outline = outline,
			Parent = card,
		})
	end
	local rarity = line(0, 48, 5)
	local odds = line(47, 43, 4.5) -- «1 in 50 BILLION»
	local base = line(90, 27, 2.6) -- при какой удаче это число
	local name = line(117, 43, 5)
	local info = line(161, 27, 3)
	local bottom = line(189, 58, 5)
	bottom.FontFace = Ui.GOTHAM
	Ui.tone(odds, Ui.GOLD)
	local shade = Ui.extrude(rarity, Ui.INK, 3)
	for _, label in { odds, name, bottom } do
		Ui.extrude(label, Ui.INK, 3)
	end
	return {
		bottom = bottom,
		show = function(fish, note, isNew, oneIn, luck, twin)
			local species = Config.FishById[fish.id]
			local size, mutation = Fishing.sizeById(fish.size), Fishing.mutationById(fish.mutation)
			rarity.Text = string.upper(Config.RarityById[species.rarity].name) .. note
			Ui.tone(rarity, Ui.theme(FishFx.color(species.rarity)).face)
			-- Обычная рыба без мутации: хвастаться нечем, строк меньше — карточка ниже.
			local bragging = oneIn ~= nil and oneIn >= 2
			odds.Visible, base.Visible = bragging, bragging
			local top = if bragging then 0 else PLAIN
			rarity.Position = UDim2.new(0.5, 0, 0, top)
			shade.Position = UDim2.new(0.5, 0, 0, top + 3)
			if oneIn and bragging then
				odds.Text = "1 in " .. Format.words(oneIn)
				base.Text = "at LUCK ×1"
					.. (if luck and luck >= 2 then "   YOU HAD ×" .. Format.big(luck) else "")
			end
			name.Text = (if size.id == "normal" then "" else string.upper(size.name) .. " ")
				.. (if mutation then mutation.name .. " " else "")
				.. species.name
				.. (if twin then " ×2" else "")
			name.TextColor3 = if mutation then mutation.color:Lerp(Ui.WHITE, 0.35) else Ui.WHITE
			info.Text = (if isNew then "NEW!   " else "")
				.. "+$"
				.. Format.big(fish.income)
				.. (if twin then "/s each in your aquarium" else "/s in your aquarium")
			info.TextColor3 = if isNew then Ui.ACCENT else Ui.SOFT
			card.Visible = true
			local rest = Ui.scale()
			scale.Scale = rest * 1.5
			TweenService:Create(
				scale,
				TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = rest }
			):Play()
		end,
		hide = function()
			card.Visible = false
		end,
		room = function(oneIn)
			local tall = if oneIn and oneIn >= 2 then TALL else TALL - PLAIN
			return 0.09 + (tall * Ui.scale() + 14) / math.max(1, gui.AbsoluteSize.Y)
		end,
	}
end

return CatchCard
