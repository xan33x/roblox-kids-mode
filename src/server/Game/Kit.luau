--!strict
-- Общие детали мира: создать предмет, блок, столбик, шар, надпись. Ими пользуются World, Aquariums,
-- Nature и другие строители в Game.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)

local Kit = {}

function Kit.create(className: string, props: { [string]: any }): any
	local inst: any = Instance.new(className :: any)
	for key, value in props do
		if key ~= "Parent" then
			inst[key] = value
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

-- Лампа, которая горит только в темноте; Brightness — её ночная яркость (client/Controllers/DayNight).
function Kit.nightLight(light: Light)
	CollectionService:AddTag(light, "NightLight")
end

-- Светящаяся деталь (лампочка, окно): ночью Neon своего цвета, днём погасшее стекло.
function Kit.nightBulb(part: BasePart, day: Color3?)
	part:SetAttribute("Day", day or part.Color:Lerp(Color3.fromRGB(222, 214, 200), 0.45))
	CollectionService:AddTag(part, "NightBulb")
end

function Kit.part(props: { [string]: any }): Part
	props.Anchored = true
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	return Kit.create("Part", props)
end

-- Вертикальный цилиндр: центр, высота, диаметр.
function Kit.pillar(
	props: { [string]: any },
	center: Vector3,
	height: number,
	diameter: number
): Part
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, diameter, diameter)
	props.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.pi / 2)
	return Kit.part(props)
end

function Kit.ball(props: { [string]: any }, center: Vector3, diameter: number): Part
	props.Shape = Enum.PartType.Ball
	props.Size = Vector3.new(diameter, diameter, diameter)
	props.Position = center
	return Kit.part(props)
end

-- Невидимое тело: у моделей (Shared/Skins) столкновений нет, а сквозь вещи ходить нельзя.
-- at — середина. Лучи его не видят: камера и расстановка смотрят на саму модель.
function Kit.body(parent: Instance, at: CFrame, size: Vector3): Part
	return Kit.part({
		Name = "Solid",
		Size = size,
		CFrame = at,
		Transparency = 1,
		CastShadow = false,
		CanQuery = false,
		CanTouch = false,
		Parent = parent,
	})
end

-- Место, куда садятся птицы (client/Controllers/Gulls): лапы встанут на середину at.
-- group — вид места: птица сперва выбирает его, потом само место. big — уместится и пеликан.
function Kit.perch(parent: Instance, at: CFrame, group: string, big: boolean?): Part
	local spot = Kit.body(parent, at, Vector3.new(0.4, 0.1, 0.4))
	spot.Name = "Perch"
	spot.CanCollide = false
	spot:SetAttribute("Group", group)
	spot:SetAttribute("Big", big == true)
	CollectionService:AddTag(spot, "BirdPerch")
	return spot
end

-- Тело по габаритам модели name, поставленной в frame; fill — какую их долю она занимает.
function Kit.bodyOf(
	name: string,
	frame: CFrame,
	parent: Instance,
	scale: number,
	fill: Vector3
): Part
	local info = ModelInfo[name]
	return Kit.body(parent, frame * CFrame.new(info.center * scale), info.size * scale * fill)
end

-- Надписи мира — тем же шрифтом и с тем же контуром, что интерфейс (client/Ui).
function Kit.inked(label: TextLabel, thickness: number): TextLabel
	label.FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
	label.TextStrokeTransparency = 1
	Kit.create("UIStroke", {
		Color = Color3.fromRGB(27, 35, 72),
		Thickness = thickness,
		LineJoinMode = Enum.LineJoinMode.Round,
		Parent = label,
	})
	-- Как в интерфейсе (client/Ui, CANDY): низ букв чуть темнее.
	Kit.create("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.5, Color3.new(1, 1, 1)),
			ColorSequenceKeypoint.new(0.54, Color3.fromRGB(222, 230, 244)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(196, 208, 230)),
		}),
		Parent = label,
	})
	return label
end

function Kit.label(adornee: BasePart, text: string, offsetY: number, color: Color3?): TextLabel
	local gui = Kit.create("BillboardGui", {
		Size = UDim2.fromOffset(260, 70),
		StudsOffset = Vector3.new(0, offsetY, 0),
		MaxDistance = 220,
		Adornee = adornee,
		Parent = adornee,
	})
	return Kit.inked(
		Kit.create("TextLabel", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = text,
			TextScaled = true,
			TextColor3 = color or Color3.new(1, 1, 1),
			Parent = gui,
		}),
		3
	)
end

function Kit.surfaceText(target: BasePart, face: Enum.NormalId, text: string): TextLabel
	local gui = Kit.create("SurfaceGui", {
		Face = face,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		LightInfluence = 0,
		Parent = target,
	})
	return Kit.create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		FontFace = Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy),
		TextScaled = true,
		TextColor3 = Color3.new(1, 1, 1),
		Text = text,
		Parent = gui,
	})
end

-- Красит детали модели без текстур: имя детали → цвет и материал.
function Kit.paint(model: Instance, looks: { [string]: { any } })
	for _, inst in model:GetDescendants() do
		local look = looks[inst.Name]
		if look and inst:IsA("BasePart") then
			inst.Color, inst.Material = look[1], look[2]
		end
	end
end

return Kit
