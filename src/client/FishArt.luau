--!strict
-- Портреты рыб для карточек и списков: готовые рендеры (art/ui/portraits.py) вместо живой
-- 3D-рамки. ViewportFrame не сглаживает края, и маленькая рыба в нём пиксельная.
-- Мутация — второй слой: белое тело без глаз, покрашенное градиентом поверх рыбы.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local FishFx = require(script.Parent.FishFx)
local Ui = require(script.Parent.Ui)

local FishArt = {}

-- Листы по 16 видов, порядок — как SHEETS в art/ui/portraits.py.
type Sheet = { fish: string, clay: string, ids: string }
local SHEETS: { Sheet } = {
	{
		fish = "rbxassetid://103674884669194",
		clay = "rbxassetid://117585344547068",
		ids = "sardine crab pufferfish seahorse jellyfish baby_shark ghost_shrimp dock_kraken "
			.. "clownfish starfish sea_turtle lionfish manta_ray reef_dragon rainbow_eel coral_golem",
	},
	{
		fish = "rbxassetid://135170879844518",
		clay = "rbxassetid://103312313743916",
		ids = "mudskipper catfish piranha electric_eel gator_gar swamp_serpent bog_hydra mangrove_titan "
			.. "tuna flying_fish swordfish hammerhead orca sea_serpent storm_whale leviathan",
	},
	{
		fish = "rbxassetid://97863142050644",
		clay = "rbxassetid://104981333595336",
		ids = "ice_cod penguin walrus narwhal frost_shark ice_kraken aurora_whale glacier_leviathan "
			.. "lava_eel magma_crab obsidian_ray fire_angler phoenix_fish molten_megalodon volcano_kraken rift_titan",
	},
	{
		fish = "rbxassetid://94535532758176",
		clay = "rbxassetid://138018786913787",
		ids = "anchovy hermit_crab flounder sea_snail octopus stingray parrotfish golden_koi treasure_clam "
			.. "damselfish cleaner_shrimp angelfish sea_slug moray_eel triggerfish cuttlefish",
	},
	{
		fish = "rbxassetid://140267316653499",
		clay = "rbxassetid://127590346319555",
		ids = "nautilus crystal_octopus tadpole perch newt crayfish axolotl snapping_turtle archerfish "
			.. "giant_frog moss_crocodile herring mackerel squid barracuda sunfish",
	},
	{
		fish = "rbxassetid://105114339268634",
		clay = "rbxassetid://99894932608941",
		ids = "dolphin mako_shark blue_whale thunder_manta krill arctic_char snow_crab seal_pup beluga "
			.. "sea_otter ice_angler crystal_seahorse yeti_crab ember_guppy ash_shrimp coal_urchin",
	},
	{
		fish = "rbxassetid://81003177761958",
		clay = "rbxassetid://103728328017971",
		ids = "cinder_snail lava_turtle salamander blaze_barracuda obsidian_octopus inferno_dragon",
	},
}

-- Загружены листы с клеткой 256×256. Новые, 256×192, лежат в art/ui и чётче на карточках:
-- когда будут загружены, поменять ссылки и поставить TALL = 192 (задача 45).
local WIDE, TALL = 256, 256
local PLACE: { [string]: { sheet: Sheet, at: Vector2 } } = {}
for _, sheet in SHEETS do
	for i, id in string.split(sheet.ids, " ") do
		PLACE[id] = { sheet = sheet, at = Vector2.new((i - 1) % 4 * WIDE, (i - 1) // 4 * TALL) }
	end
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function ramp(colors: { Color3 }): ColorSequence
	local keys = {}
	for i, color in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keys)
end

-- Окраска мутации сверху вниз.
local PAINT: { [string]: ColorSequence } = {
	silver = ramp({ rgb(255, 255, 255), rgb(196, 210, 232), rgb(134, 150, 184) }),
	gold = ramp({ rgb(255, 246, 150), rgb(255, 198, 44), rgb(226, 128, 12) }),
	frost = ramp({ rgb(255, 255, 255), rgb(156, 224, 255), rgb(92, 164, 246) }),
	ember = ramp({ rgb(255, 232, 92), rgb(255, 118, 34), rgb(164, 26, 26) }),
	toxic = ramp({ rgb(226, 255, 112), rgb(98, 230, 54), rgb(24, 140, 58) }),
	diamond = ramp({
		rgb(255, 255, 255),
		rgb(134, 244, 255),
		rgb(98, 176, 255),
		rgb(230, 252, 255),
	}),
	shadow = ramp({ rgb(122, 100, 166), rgb(54, 44, 86), rgb(22, 16, 40) }),
	rainbow = ramp({
		rgb(255, 92, 110),
		rgb(255, 178, 64),
		rgb(255, 240, 92),
		rgb(96, 236, 128),
		rgb(84, 190, 255),
		rgb(186, 110, 255),
	}),
	galaxy = ramp({ rgb(255, 136, 232), rgb(136, 72, 240), rgb(46, 34, 146) }),
	abyssal = ramp({ rgb(72, 214, 232), rgb(26, 84, 168), rgb(10, 24, 82) }),
}

local function layer(image: string, at: Vector2, parent: Instance): ImageLabel
	return Ui.new("ImageLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Image = image,
		ImageRectOffset = at,
		ImageRectSize = Vector2.new(WIDE, TALL),
		Parent = parent,
	})
end

-- Чёткие размеры портрета: ровно в точку и ровно вдвое меньше (см. art/ui/portraits.py).
FishArt.LARGE = UDim2.fromOffset(256, 192)
FishArt.SMALL = UDim2.fromOffset(128, 96)

-- Картинки грузятся заранее: иначе мутация появляется на карточке с опозданием.
local loaded = false
function FishArt.preload()
	if loaded then
		return
	end
	loaded = true
	task.spawn(function()
		local list = {}
		for _, sheet in SHEETS do
			for _, image in { sheet.fish, sheet.clay } do
				local label = Instance.new("ImageLabel")
				label.Image = image
				table.insert(list, label)
			end
		end
		game:GetService("ContentProvider"):PreloadAsync(list)
	end)
end

-- Рыба по центру своей позиции, Size — LARGE или SMALL. known = false — тёмный силуэт. Возвращает рамку, её можно качать.
function FishArt.portrait(
	id: string,
	mutation: string?,
	known: boolean,
	props: { [string]: any }
): Frame
	props.BackgroundTransparency = 1
	props.AnchorPoint = Vector2.new(0.5, 0.5)
	local frame = Ui.new("Frame", props)
	local place = PLACE[id]
	if not place then
		-- Новый вид, портрета ещё нет: живая модель.
		local _, show = Ui.showcase({
			Size = UDim2.fromScale(1, 1),
			ImageColor3 = if known then Ui.WHITE else Color3.new(0, 0, 0),
			Parent = frame,
		}, 0)
		show(FishModel.create(id, 2, mutation))
		return frame
	end
	local fish = layer(place.sheet.fish, place.at, frame)
	if not known then
		fish.ImageColor3 = rgb(14, 20, 46)
		fish.ImageTransparency = 0.12
		return frame
	end
	local paint = if mutation then PAINT[mutation] else nil
	if paint then
		local clay = layer(place.sheet.clay, place.at, frame)
		clay.ImageTransparency = 0.1 -- рисунок чешуи чуть просвечивает
		Ui.new("UIGradient", {
			Color = paint,
			Rotation = if mutation == "rainbow" then 20 else 78,
			Parent = clay,
		})
	end
	return frame
end

-- Сцена портрета: вода своего биома, сияние редкости, у редких — лучи. Рыбу кладут сверху.
-- shift сдвигает кадр фона: у соседних карточек он разный.
function FishArt.backdrop(
	id: string,
	radius: number,
	shift: number,
	props: { [string]: any }
): Frame
	local fish = Config.FishById[id]
	local zone, rank = 1, 1
	for i, z in Config.Zones do
		if z.id == fish.zone then
			zone = i
		end
	end
	for i, rarity in Config.Rarities do
		if rarity.id == fish.rarity then
			rank = i
		end
	end
	props.BackgroundTransparency = 1
	local frame = Ui.new("Frame", props)
	Ui.biome(zone, radius, shift, { Size = UDim2.fromScale(1, 1), Parent = frame })
	local tint = FishFx.color(fish.rarity)
	if rank >= 5 then
		Ui.fx("rays", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			ImageColor3 = tint:Lerp(Ui.WHITE, 0.4),
			ImageTransparency = 0.45,
			Parent = frame,
		})
	end
	if rank >= 3 then
		Ui.fx("glow", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.1, 1.1),
			ImageColor3 = tint:Lerp(Ui.WHITE, 0.25),
			ImageTransparency = 0.15,
			Parent = frame,
		})
	end
	return frame
end

-- Рыба покачивается, как в воде.
function FishArt.sway(frame: Frame, height: number)
	frame.Rotation = -2.5
	local info = TweenInfo.new(1.7, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
	TweenService:Create(frame, info, {
		Rotation = 2.5,
		Position = frame.Position + UDim2.fromOffset(0, -height),
	}):Play()
end

return FishArt
