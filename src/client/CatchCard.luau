--!strict
-- Карточка улова у нижнего края экрана: редкость, имя, доход и крупная строка под ними. Одна и та же
-- в забросе (HaulScene: деньги) и в награде за Кракена (Controllers/KrakenFight: опыт).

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
	-- note — что дописать к редкости, например шанс.
	show: (fish: Types.CaughtFish, note: string, isNew: boolean) -> (),
	hide: () -> (),
}

function CatchCard.new(gui: ScreenGui): Card
	local card = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 0.91, -6),
		Size = UDim2.fromOffset(820, 200),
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
	local rarity = line(0, 56, 5)
	local name = line(56, 48, 5)
	local info = line(105, 28, 3)
	local bottom = line(134, 62, 5)
	bottom.FontFace = Ui.GOTHAM
	for _, label in { rarity, name, bottom } do
		Ui.extrude(label, Ui.INK, 3)
	end
	return {
		bottom = bottom,
		show = function(fish, note, isNew)
			local species = Config.FishById[fish.id]
			local size, mutation = Fishing.sizeById(fish.size), Fishing.mutationById(fish.mutation)
			rarity.Text = string.upper(Config.RarityById[species.rarity].name) .. note
			Ui.tone(rarity, Ui.theme(FishFx.color(species.rarity)).face)
			name.Text = (if size.id == "normal" then "" else string.upper(size.name) .. " ")
				.. (if mutation then mutation.name .. " " else "")
				.. species.name
			name.TextColor3 = if mutation then mutation.color:Lerp(Ui.WHITE, 0.35) else Ui.WHITE
			info.Text = (if isNew then "NEW!   " else "")
				.. "+$"
				.. Format.big(fish.income)
				.. "/s in your aquarium"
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
	}
end

return CatchCard
