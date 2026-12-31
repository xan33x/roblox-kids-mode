--!strict
-- Портреты рыб для карточек и списков: готовые рендеры (art/ui/portraits.py) вместо живой
-- 3D-рамки. ViewportFrame не сглаживает края, и маленькая рыба в нём пиксельная.
-- Мутация — второй слой: белое тело без глаз, покрашенное градиентом поверх рыбы.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local FishFx = require(script.Parent.FishFx)
local Ui = require(script.Parent.Ui)

local FishArt = {}

-- Листы по 16 видов, порядок — как SHEETS в art/ui/portraits.py.
type Sheet = { fish: string, clay: string, ids: string }
local SHEETS: { Sheet } = {
	{
		fish = "rbxassetid://109819498487236",
		clay = "rbxassetid://122760583542557",
		ids = "sardine crab pufferfish seahorse jellyfish baby_shark ghost_shrimp dock_kraken "
			.. "clownfish starfish sea_turtle lionfish manta_ray reef_dragon rainbow_eel coral_golem",
	},
	{
		fish = "rbxassetid://117130416463021",
		clay = "rbxassetid://73508047496460",
		ids = "mudskipper catfish piranha electric_eel gator_gar swamp_serpent bog_hydra mangrove_titan "
			.. "tuna flying_fish swordfish hammerhead orca sea_serpent storm_whale leviathan",
	},
	{
		fish = "rbxassetid://93414390935627",
		clay = "rbxassetid://121942070809485",
		ids = "ice_cod penguin walrus narwhal frost_shark ice_kraken aurora_whale glacier_leviathan "
			.. "lava_eel magma_crab obsidian_ray fire_angler phoenix_fish molten_megalodon volcano_kraken rift_titan",
	},
	{
		fish = "rbxassetid://124288670035321",
		clay = "rbxassetid://73772143839609",
		ids = "anchovy hermit_crab flounder sea_snail octopus stingray parrotfish golden_koi treasure_clam "
			.. "damselfish cleaner_shrimp angelfish sea_slug moray_eel triggerfish cuttlefish",
	},
	{
		fish = "rbxassetid://120239229680421",
		clay = "rbxassetid://100866348260221",
		ids = "nautilus crystal_octopus tadpole perch newt crayfish axolotl snapping_turtle archerfish "
			.. "giant_frog moss_crocodile herring mackerel squid barracuda sunfish",
	},
	{
		fish = "rbxassetid://77412023865569",
		clay = "rbxassetid://85059811368101",
		ids = "dolphin mako_shark blue_whale thunder_manta krill arctic_char snow_crab seal_pup beluga "
			.. "sea_otter ice_angler crystal_seahorse yeti_crab ember_guppy ash_shrimp coal_urchin",
	},
	{
		fish = "rbxassetid://107974087138363",
		clay = "rbxassetid://95815728473810",
		ids = "cinder_snail lava_turtle salamander blaze_barracuda obsidian_octopus inferno_dragon",
	},
	{
		fish = "rbxassetid://74125137364200",
		clay = "rbxassetid://98336512721372",
		ids = "blobfish kissy_batfish knight_isopod gulper rattlebones mimic_chest vampire_squid demon_fish "
			.. "ghost_captain twin_shark cyclops_urchin baby_kraken shipwreck_turtle abyss_angel kraken_queen",
	},
	{
		fish = "rbxassetid://136242989189580",
		clay = "rbxassetid://90478625074424",
		ids = "marble_minnow column_crab mosaic_guppy coin_fish temple_shrimp amphora_eel statue_seahorse harp_fish "
			.. "scroll_ray laurel_koi gladiator_crab bronze_turtle medusa_jelly hippocampus clockwork_crab siren_fish",
	},
	{
		fish = "rbxassetid://89435643664542",
		clay = "rbxassetid://134438615625569",
		ids = "golden_dolphin triton_guard sphinx_ray mosaic_whale minotaur_shark royal_hydra pegasus_seahorse "
			.. "oracle_octopus poseidon_colossus",
	},
}

local WIDE, TALL = 256, 192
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
	-- У монстров Кракена своя вода: открытый океан в пурпуре.
	local lair = fish.zone == Config.KrakenZone.id
	Ui.biome(if lair then 4 else zone, radius, shift, {
		Size = UDim2.fromScale(1, 1),
		ImageColor3 = if lair then rgb(214, 116, 178) else Ui.WHITE,
		Parent = frame,
	})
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
	Ui.loop(frame, info, {
		Rotation = 2.5,
		Position = frame.Position + UDim2.fromOffset(0, -height),
	})
end

return FishArt
