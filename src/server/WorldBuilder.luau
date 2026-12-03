--!strict
-- Procedurally constructs the North Pole Outpost Cabin, Hearth Fireplace, Safe-Zone Ring,
-- Trail Lanterns, Snow-Dusted Pine Forest, and the Hearthside muster props (Departure Bell,
-- Expedition Night Tally, log benches) so the game is immediately playable in Studio.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local BuildKit = require(script.Parent.BuildKit)

export type HearthsideRefs = {
	BellPivot: BasePart,
	BellRestCFrame: CFrame,
	BellPrompt: ProximityPrompt,
	BellSparks: ParticleEmitter,
	BellLight: PointLight,
	TallyNotches: { Frame },
	TallyRecord: TextLabel,
	TallyStatus: TextLabel,
	Seats: { Seat },
	ReturnPrompt: ProximityPrompt,
}

export type BuiltWorld = {
	WorldFolder: Folder,
	NodesFolder: Folder,
	HearthPart: BasePart,
	HearthLight: PointLight,
	HearthFire: Fire,
	HearthEmbers: ParticleEmitter,
	SafeRingPart: BasePart,
	FeedPrompt: ProximityPrompt,
	Hearthside: HearthsideRefs,
}

local TIMBER = Color3.fromRGB(78, 50, 36)
local TIMBER_DARK = Color3.fromRGB(66, 42, 30)
local BRASS = Color3.fromRGB(176, 132, 64)
local CHALK = Color3.fromRGB(238, 228, 206)
local NOTCH_UNLIT = Color3.fromRGB(40, 28, 22)
local NOTCH_LIT = Color3.fromRGB(255, 209, 102)

local makePart = BuildKit.MakePart
local makeWedge = BuildKit.MakeWedge
local buildPineTree = BuildKit.BuildPineTree
local buildTrailLantern = BuildKit.BuildTrailLantern

-- Unanchored decorative part welded to an anchored root, so the whole bell swings as one.
local function weldedPart(
	root: BasePart,
	props: {
		Name: string,
		Size: Vector3,
		Offset: CFrame,
		Color: Color3,
		Material: Enum.Material,
		Shape: Enum.PartType?,
	}
): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.CFrame = root.CFrame * props.Offset
	part.Color = props.Color
	part.Material = props.Material
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		part.Shape = props.Shape
	end
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = part
	weld.Parent = part
	part.Parent = root
	return part
end

-- A brass bell hung in a timber gate framing the north trail exit. Ringing it = "I'm ready to
-- head out." Diegetic, readable at a glance, and works the same on touch, gamepad, and keyboard.
local function buildDepartureBell(
	parent: Instance
): (BasePart, CFrame, ProximityPrompt, ParticleEmitter, PointLight)
	local pivot = Config.DepartureBellPosition
	local gate = Instance.new("Model")
	gate.Name = "DepartureBell"

	for _, x in { -3.4, 3.4 } do
		makePart({
			Name = "GatePost",
			Size = Vector3.new(1, 10.2, 1),
			CFrame = CFrame.new(pivot.X + x, 1 + 5.1, pivot.Z),
			Color = TIMBER,
			Material = Enum.Material.Wood,
			Parent = gate,
		})
		-- Small warm cap bulb on each post (gold = guidance)
		makePart({
			Name = "PostBulb",
			Size = Vector3.new(0.7, 0.7, 0.7),
			CFrame = CFrame.new(pivot.X + x, 11.75, pivot.Z),
			Color = NOTCH_LIT,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Shape = Enum.PartType.Ball,
			Parent = gate,
		})
	end

	makePart({
		Name = "Crossbeam",
		Size = Vector3.new(8.2, 1, 1.2),
		CFrame = CFrame.new(pivot.X, 11.2, pivot.Z),
		Color = TIMBER_DARK,
		Material = Enum.Material.Wood,
		Parent = gate,
	})

	local restCFrame = CFrame.new(pivot)
	local root = makePart({
		Name = "BellPivot",
		Size = Vector3.new(0.4, 0.4, 0.4),
		CFrame = restCFrame,
		Color = BRASS,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Transparency = 1,
		Parent = gate,
	})
	root.CanQuery = false

	local upright = CFrame.Angles(0, 0, math.rad(90)) -- cylinders run along X; stand them up
	weldedPart(root, {
		Name = "BellCrown",
		Size = Vector3.new(0.8, 0.8, 0.8),
		Offset = CFrame.new(0, -0.35, 0),
		Color = BRASS,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
	})
	weldedPart(root, {
		Name = "BellBody",
		Size = Vector3.new(1.9, 1.7, 1.7),
		Offset = CFrame.new(0, -1.35, 0) * upright,
		Color = BRASS,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
	})
	local lip = weldedPart(root, {
		Name = "BellLip",
		Size = Vector3.new(0.45, 2.5, 2.5),
		Offset = CFrame.new(0, -2.4, 0) * upright,
		Color = BRASS,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
	})
	weldedPart(root, {
		Name = "Clapper",
		Size = Vector3.new(0.55, 0.55, 0.55),
		Offset = CFrame.new(0, -2.85, 0),
		Color = TIMBER_DARK,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
	})

	local light = Instance.new("PointLight")
	light.Name = "BellGlow"
	light.Color = Color3.fromRGB(255, 196, 110)
	light.Brightness = 0.9
	light.Range = 10
	light.Shadows = false
	light.Parent = lip

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "RingSparks"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 232, 138), Color3.fromRGB(255, 168, 72))
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Lifetime = NumberRange.new(0.6, 1.3)
	sparks.Rate = 0
	sparks.Speed = NumberRange.new(5, 11)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -9, 0)
	sparks.LightEmission = 1
	sparks.Parent = lip

	-- Prompt lives on an anchored, non-swinging part so it never jitters while the bell rings
	local promptAnchor = makePart({
		Name = "BellRope",
		Size = Vector3.new(0.18, 4.6, 0.18),
		CFrame = CFrame.new(pivot.X + 0.9, pivot.Y - 4.4, pivot.Z),
		Color = Color3.fromRGB(196, 54, 58),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = gate,
	})
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DepartureBellPrompt"
	prompt.ActionText = "Ring In (Ready)"
	prompt.ObjectText = "Departure Bell"
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = Config.MaxInteractDistance - 2
	prompt.RequiresLineOfSight = false
	prompt.UIOffset = Vector2.new(0, 40)
	prompt.Parent = promptAnchor

	gate.Parent = parent
	return root, restCFrame, prompt, sparks, light
end

-- Freestanding wooden Night Tally board: twelve carved notches that glow gold as Nights are
-- survived. Tells the expedition story without a single text box popping onto the HUD.
local function buildExpeditionTally(parent: Instance): ({ Frame }, TextLabel, TextLabel)
	local base = Config.ExpeditionTallyPosition
	local facing = CFrame.lookAt(
		Vector3.new(base.X, 0, base.Z),
		Vector3.new(Config.HearthPosition.X, 0, Config.HearthPosition.Z)
	)
	local model = Instance.new("Model")
	model.Name = "ExpeditionTally"

	for _, x in { -2.9, 2.9 } do
		makePart({
			Name = "TallyLeg",
			Size = Vector3.new(0.5, 6.4, 0.5),
			CFrame = facing * CFrame.new(x, base.Y + 3.2, 0.3),
			Color = TIMBER,
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end

	local board = makePart({
		Name = "TallyBoard",
		Size = Vector3.new(6.6, 3.7, 0.35),
		CFrame = facing * CFrame.new(0, base.Y + 4.6, 0),
		Color = Color3.fromRGB(96, 64, 44),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "TallySnowCap",
		Size = Vector3.new(6.9, 0.3, 0.6),
		CFrame = facing * CFrame.new(0, base.Y + 6.6, 0),
		Color = Color3.fromRGB(230, 240, 250),
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	-- Warm iron wall-bracket sconce lighting the twelve Night Notches
	makePart({
		Name = "TallySconceArm",
		Size = Vector3.new(0.22, 0.22, 1.05),
		CFrame = facing * CFrame.new(0, base.Y + 6.95, -0.45),
		Color = BuildKit.Palette.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.BuildFramedLantern(
		model,
		facing * CFrame.new(0, base.Y + 6.45, -0.88),
		0.72,
		NOTCH_LIT,
		true,
		1.0,
		12
	)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "TallyFace"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.LightInfluence = 0.35
	gui.Brightness = 1.4
	gui.Parent = board

	local function label(
		name: string,
		y: number,
		h: number,
		font: Enum.Font,
		color: Color3
	): TextLabel
		local lbl = Instance.new("TextLabel")
		lbl.Name = name
		lbl.Position = UDim2.fromScale(0.05, y)
		lbl.Size = UDim2.fromScale(0.9, h)
		lbl.BackgroundTransparency = 1
		lbl.Font = font
		lbl.TextColor3 = color
		lbl.TextScaled = true
		lbl.Text = ""
		lbl.Parent = gui
		return lbl
	end

	local header = label("Header", 0.06, 0.17, Enum.Font.GothamBlack, CHALK)
	header.Text = "NIGHTS SURVIVED"

	local row = Instance.new("Frame")
	row.Name = "Notches"
	row.Position = UDim2.fromScale(0.05, 0.3)
	row.Size = UDim2.fromScale(0.9, 0.24)
	row.BackgroundTransparency = 1
	row.Parent = gui

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0.012, 0)
	layout.Parent = row

	local notches: { Frame } = {}
	for i = 1, Config.MaxNights do
		local notch = Instance.new("Frame")
		notch.Name = `Notch_{i}`
		notch.LayoutOrder = i
		notch.Size = UDim2.fromScale(0.07, 0.86)
		notch.BackgroundColor3 = NOTCH_UNLIT
		notch.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.2, 0)
		corner.Parent = notch
		local stroke = Instance.new("UIStroke")
		stroke.Color = CHALK
		stroke.Transparency = 0.6
		stroke.Thickness = 2
		stroke.Parent = notch
		notch.Parent = row
		table.insert(notches, notch)
	end

	local record = label("Record", 0.6, 0.14, Enum.Font.GothamMedium, CHALK)
	record.TextTransparency = 0.2
	local status = label("Status", 0.78, 0.15, Enum.Font.GothamBold, NOTCH_LIT)

	model.Parent = parent
	return notches, record, status
end

-- Two log benches facing the fire. Seats are only enabled at the Hearthside so nobody ever
-- snags on one while sprinting back from the Stalker during a run.
local function buildHearthBenches(parent: Instance): { Seat }
	local seats: { Seat } = {}
	for _, side in { -1, 1 } do
		local benchSeats = BuildKit.BuildLogBench(
			parent,
			Vector3.new(side * 8.6, 1.0, 1.5),
			math.rad(90),
			Config.HearthPosition,
			false
		)
		table.move(benchSeats, 1, #benchSeats, #seats + 1, seats)
	end
	return seats
end

-- A cargo sled parked at the south-east corner of the deck: ride it back to Workshop Square
-- between expeditions (only usable at the Hearthside).
local function buildReturnSled(parent: Instance): ProximityPrompt
	local pos = Vector3.new(10.2, 1.0, 10.2)
	local sled = BuildKit.BuildSled(parent, CFrame.lookAt(pos, pos + Vector3.new(1, 0, 1)), false)
	sled.Name = "ReturnSled"

	local post = makePart({
		Name = "ReturnSledLamp",
		Size = Vector3.new(0.4, 4.2, 0.4),
		CFrame = CFrame.new(pos + Vector3.new(-2.2, 2.1, 1.1)),
		Color = BuildKit.Palette.Timber,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = sled,
	})
	BuildKit.BuildFramedLantern(
		sled,
		CFrame.new(pos + Vector3.new(-2.2, 4.55, 1.1)),
		0.9,
		Color3.fromRGB(255, 198, 108),
		true,
		1.2,
		12
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ReturnSledPrompt"
	prompt.ActionText = "Ride to Workshop Square"
	prompt.ObjectText = "Return Sled"
	prompt.HoldDuration = 0.8
	prompt.MaxActivationDistance = Config.MaxInteractDistance - 2
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt.Parent = post
	return prompt
end

local WorldBuilder = {}

-- `outpostSpawnEnabled` is false when this server's spawn lives in Workshop Square (Studio hub
-- hosting a local Outpost); expedition scouts are then placed at the Hearth on enrollment.
function WorldBuilder.Build(outpostSpawnEnabled: boolean): BuiltWorld
	BuildKit.ConfigureLighting()

	local existing = workspace:FindFirstChild("NorthPoleWorld")
	if existing then
		existing:Destroy()
	end

	-- Remove default Baseplate if present so our snow terrain owns y = 0
	local defaultBaseplate = workspace:FindFirstChild("Baseplate")
	if defaultBaseplate then
		defaultBaseplate:Destroy()
	end

	local worldFolder = Instance.new("Folder")
	worldFolder.Name = "NorthPoleWorld"

	local nodesFolder = Instance.new("Folder")
	nodesFolder.Name = "ResourceNodes"
	nodesFolder.Parent = worldFolder

	local mapSpan = Config.MapHalfSize * 2

	-- Main snowy ground
	makePart({
		Name = "SnowGround",
		Size = Vector3.new(mapSpan, 6, mapSpan),
		CFrame = CFrame.new(0, -3, 0),
		Color = Color3.fromRGB(220, 232, 244),
		Material = Enum.Material.Snow,
		Parent = worldFolder,
	})

	-- Perimeter snow cliffs so players cannot walk into the void
	local wallHeight = 24
	local wallThickness = 12
	local half = Config.MapHalfSize
	local perimeter = {
		{
			Vector3.new(mapSpan, wallHeight, wallThickness),
			Vector3.new(0, wallHeight * 0.5, -half),
		},
		{ Vector3.new(mapSpan, wallHeight, wallThickness), Vector3.new(0, wallHeight * 0.5, half) },
		{
			Vector3.new(wallThickness, wallHeight, mapSpan),
			Vector3.new(-half, wallHeight * 0.5, 0),
		},
		{ Vector3.new(wallThickness, wallHeight, mapSpan), Vector3.new(half, wallHeight * 0.5, 0) },
	}
	for index, wall in perimeter do
		makePart({
			Name = `IceRidge_{index}`,
			Size = wall[1],
			CFrame = CFrame.new(wall[2]),
			Color = Color3.fromRGB(185, 206, 228),
			Material = Enum.Material.Ice,
			Transparency = 1,
			Parent = worldFolder,
		})
	end

	-- Santa's Outpost Cabin (cozy timber refuge with log half-walls, dormer & glowing hearth)
	local cabinModel = Instance.new("Model")
	cabinModel.Name = "OutpostCabin"

	makePart({
		Name = "CabinDeck",
		Size = Vector3.new(34, 1.2, 34),
		CFrame = CFrame.new(0, 0.4, 0),
		Color = Color3.fromRGB(108, 72, 48),
		Material = Enum.Material.WoodPlanks,
		Parent = cabinModel,
	})

	-- Subtle radial warmth halo on the snow (softened so it reads as firelight glow, not a sharp disc)
	local safeRingPart = makePart({
		Name = "SafeWarmthRing",
		Size = Vector3.new(0.25, Config.SafeZoneRadius * 2, Config.SafeZoneRadius * 2),
		CFrame = CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 165, 68),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Transparency = 0.91,
		Shape = Enum.PartType.Cylinder,
		Parent = cabinModel,
	})

	-- Eight low stone perimeter cairns marking the safe threshold along non-cardinal angles
	for i = 0, 7 do
		local a = math.rad(22.5 + i * 45)
		local cairnPos =
			Vector3.new(math.cos(a) * Config.SafeZoneRadius, 0, math.sin(a) * Config.SafeZoneRadius)
		makePart({
			Name = `SafeCairn_{i}`,
			Size = Vector3.new(1.1, 1.7, 1.7),
			CFrame = CFrame.new(cairnPos + Vector3.new(0, 0.55, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = BuildKit.Palette.Slate,
			Material = Enum.Material.Cobblestone,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = cabinModel,
		})
		makePart({
			Name = `SafeCairnSnow_{i}`,
			Size = Vector3.new(0.28, 1.45, 1.45),
			CFrame = CFrame.new(cairnPos + Vector3.new(0, 1.15, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = BuildKit.Palette.SnowCap,
			Material = Enum.Material.Snow,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = cabinModel,
		})
		BuildKit.BuildFramedLantern(
			cabinModel,
			CFrame.new(cairnPos + Vector3.new(0, 1.58, 0)),
			0.45,
			NOTCH_LIT,
			false
		)
	end

	-- Four corner timber pillars, hanging framed brass lanterns, and knee-braces
	local pillarOffsets = {
		Vector3.new(-15, 0, -15),
		Vector3.new(15, 0, -15),
		Vector3.new(-15, 0, 15),
		Vector3.new(15, 0, 15),
	}
	for i, offset in pillarOffsets do
		makePart({
			Name = `Pillar_{i}`,
			Size = Vector3.new(2.2, 14, 2.2),
			CFrame = CFrame.new(offset + Vector3.new(0, 7.5, 0)),
			Color = Color3.fromRGB(78, 50, 36),
			Material = Enum.Material.Wood,
			Parent = cabinModel,
		})
		makePart({
			Name = `PillarPlinth_{i}`,
			Size = Vector3.new(3.1, 1.8, 3.1),
			CFrame = CFrame.new(offset + Vector3.new(0, 1.7, 0)),
			Color = BuildKit.Palette.Slate,
			Material = Enum.Material.Cobblestone,
			CanCollide = false,
			Parent = cabinModel,
		})
		local sx = if offset.X > 0 then -1 else 1
		local sz = if offset.Z > 0 then -1 else 1
		makePart({
			Name = `KneeBraceX_{i}`,
			Size = Vector3.new(0.8, 4.2, 0.8),
			CFrame = CFrame.new(offset + Vector3.new(sx * 1.9, 12.6, 0))
				* CFrame.Angles(0, 0, math.rad(sx * -42)),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = cabinModel,
		})
		makePart({
			Name = `KneeBraceZ_{i}`,
			Size = Vector3.new(0.8, 4.2, 0.8),
			CFrame = CFrame.new(offset + Vector3.new(0, 12.6, sz * 1.9))
				* CFrame.Angles(math.rad(sz * 42), 0, 0),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = cabinModel,
		})
		makePart({
			Name = `LanternChain_{i}`,
			Size = Vector3.new(0.1, 0.9, 0.1),
			CFrame = CFrame.new(offset + Vector3.new(sx * 2.1, 12.15, sz * 2.1)),
			Color = BuildKit.Palette.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = cabinModel,
		})
		BuildKit.BuildFramedLantern(
			cabinModel,
			CFrame.new(offset + Vector3.new(sx * 2.1, 11.15, sz * 2.1)),
			1.05,
			if i % 2 == 0 then BuildKit.Palette.Gold else BuildKit.Palette.Amber,
			true,
			1.1,
			18
		)

		-- Waist-high stacked horizontal Cylinder log half-walls anchoring each corner
		-- (keeps wide 17-stud cardinal doorways completely clear so scouts never snag)
		for logIdx = 0, 3 do
			local logY = 1.32 + logIdx * 0.64
			local logColor = if logIdx % 2 == 0 then TIMBER else BuildKit.Palette.TimberWarm
			makePart({
				Name = `CornerLogX_{i}_{logIdx}`,
				Size = Vector3.new(5.8, 0.68, 0.68),
				CFrame = CFrame.new(offset.X + sx * 3.6, logY, offset.Z),
				Color = logColor,
				Material = Enum.Material.Wood,
				Shape = Enum.PartType.Cylinder,
				Parent = cabinModel,
			})
			makePart({
				Name = `CornerLogZ_{i}_{logIdx}`,
				Size = Vector3.new(5.8, 0.68, 0.68),
				CFrame = CFrame.new(offset.X, logY, offset.Z + sz * 3.6)
					* CFrame.Angles(0, math.rad(90), 0),
				Color = logColor,
				Material = Enum.Material.Wood,
				Shape = Enum.PartType.Cylinder,
				Parent = cabinModel,
			})
		end
		-- Timber sill caps + entry-framing end posts on each corner wing
		makePart({
			Name = `CornerSillX_{i}`,
			Size = Vector3.new(6.1, 0.36, 0.95),
			CFrame = CFrame.new(offset.X + sx * 3.6, 3.68, offset.Z),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			Parent = cabinModel,
		})
		makePart({
			Name = `CornerSillZ_{i}`,
			Size = Vector3.new(0.95, 0.36, 6.1),
			CFrame = CFrame.new(offset.X, 3.68, offset.Z + sz * 3.6),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			Parent = cabinModel,
		})
		makePart({
			Name = `WingPostX_{i}`,
			Size = Vector3.new(0.9, 3.1, 0.9),
			CFrame = CFrame.new(offset.X + sx * 6.5, 2.5, offset.Z),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			Parent = cabinModel,
		})
		makePart({
			Name = `WingPostZ_{i}`,
			Size = Vector3.new(0.9, 3.1, 0.9),
			CFrame = CFrame.new(offset.X, 2.5, offset.Z + sz * 6.5),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			Parent = cabinModel,
		})
	end

	-- Perimeter header beams connecting the four pillars
	for _, z in { -15, 15 } do
		makePart({
			Name = "HeaderBeamX",
			Size = Vector3.new(32.5, 1.4, 1.4),
			CFrame = CFrame.new(0, 14.4, z),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			Parent = cabinModel,
		})
	end
	for _, x in { -15, 15 } do
		makePart({
			Name = "HeaderBeamZ",
			Size = Vector3.new(1.4, 1.4, 32.5),
			CFrame = CFrame.new(x, 14.4, 0),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			Parent = cabinModel,
		})
	end

	-- Pitched snow-capped gable roof + exposed rafter tails + bargeboard fascia
	local roofPitch = math.rad(28)
	local halfSpan = 18.5
	local roofRise = halfSpan * math.tan(roofPitch)
	local slopeLen = (halfSpan / math.cos(roofPitch)) + 2.4
	for _, side in { -1, 1 } do
		local slabCFrame = CFrame.new(0, 15.1 + roofRise * 0.5, side * (halfSpan * 0.5))
			* CFrame.Angles(side * roofPitch, 0, 0)
		makePart({
			Name = "RoofTimber",
			Size = Vector3.new(40, 1.4, slopeLen),
			CFrame = slabCFrame,
			Color = Color3.fromRGB(66, 42, 30),
			Material = Enum.Material.WoodPlanks,
			Parent = cabinModel,
		})
		makePart({
			Name = "RoofSnowCap",
			Size = Vector3.new(40.6, 0.9, slopeLen + 0.4),
			CFrame = slabCFrame * CFrame.new(0, 1.0, 0),
			Color = Color3.fromRGB(230, 240, 250),
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = cabinModel,
		})
		-- Exposed under-eave rafter tails + horizontal fascia beam
		makePart({
			Name = `EaveFascia_{side}`,
			Size = Vector3.new(40.4, 0.72, 0.4),
			CFrame = CFrame.new(0, 14.0, side * 19.6),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = cabinModel,
		})
		for rx = -16, 16, 4 do
			makePart({
				Name = `RafterTail_{side}_{rx}`,
				Size = Vector3.new(0.68, 0.72, 2.5),
				CFrame = CFrame.new(rx, 14.1, side * 18.6) * CFrame.Angles(side * roofPitch, 0, 0),
				Color = TIMBER_DARK,
				Material = Enum.Material.Wood,
				CanCollide = false,
				Parent = cabinModel,
			})
		end
	end

	-- Timber ridge beam + East/West triangular gable ends with dark verge trim
	makePart({
		Name = "RoofRidge",
		Size = Vector3.new(41, 1.3, 1.3),
		CFrame = CFrame.new(0, 15.1 + roofRise + 0.3, 0),
		Color = TIMBER_DARK,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = cabinModel,
	})
	for _, x in { -15.5, 15.5 } do
		for _, side in { -1, 1 } do
			makeWedge({
				Name = "CabinGable",
				Size = Vector3.new(1.2, roofRise, halfSpan),
				CFrame = CFrame.new(x, 15.1 + roofRise * 0.5, side * (halfSpan * 0.5))
					* CFrame.Angles(0, if side > 0 then math.pi else 0, 0),
				Color = TIMBER,
				Material = Enum.Material.WoodPlanks,
				CanCollide = false,
				Parent = cabinModel,
			})
			makePart({
				Name = "GableVergeTrim",
				Size = Vector3.new(0.75, 0.85, slopeLen),
				CFrame = CFrame.new(
					if x > 0 then 15.9 else -15.9,
					15.1 + roofRise * 0.5,
					side * (halfSpan * 0.5)
				) * CFrame.Angles(side * roofPitch, 0, 0),
				Color = TIMBER_DARK,
				Material = Enum.Material.Wood,
				CanCollide = false,
				Parent = cabinModel,
			})
		end
	end

	-- Front (South) pitched timber dormer with warm glowing paned loft window
	makePart({
		Name = "CabinDormerBox",
		Size = Vector3.new(10.2, 4.4, 7.6),
		CFrame = CFrame.new(0, 19.9, 7.2),
		Color = TIMBER,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = cabinModel,
	})
	for _, dx in { -4.9, 4.9 } do
		makePart({
			Name = "DormerPost",
			Size = Vector3.new(0.7, 4.6, 0.8),
			CFrame = CFrame.new(dx, 19.9, 11.0),
			Color = TIMBER_DARK,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = cabinModel,
		})
	end
	for _, xSign in { -1, 1 } do
		makeWedge({
			Name = "DormerGable",
			Size = Vector3.new(7.6, 2.6, 5.1),
			CFrame = CFrame.new(xSign * 2.55, 23.4, 7.2)
				* CFrame.Angles(0, math.rad(if xSign < 0 then 90 else -90), 0),
			Color = TIMBER,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = cabinModel,
		})
		local dSlab = CFrame.new(xSign * 2.75, 23.3, 7.5)
			* CFrame.Angles(0, 0, xSign * math.rad(-26))
		makePart({
			Name = "DormerRoof",
			Size = Vector3.new(6.4, 0.55, 8.6),
			CFrame = dSlab,
			Color = TIMBER_DARK,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = cabinModel,
		})
		makePart({
			Name = "DormerRoofSnow",
			Size = Vector3.new(6.55, 0.42, 8.8),
			CFrame = dSlab * CFrame.new(0, 0.45, 0),
			Color = BuildKit.Palette.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = cabinModel,
		})
	end
	makePart({
		Name = "DormerRidge",
		Size = Vector3.new(0.75, 0.75, 8.8),
		CFrame = CFrame.new(0, 24.75, 7.5),
		Color = TIMBER_DARK,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = cabinModel,
	})
	makePart({
		Name = "DormerWindowFrame",
		Size = Vector3.new(5.6, 3.0, 0.45),
		CFrame = CFrame.new(0, 20.3, 11.15),
		Color = TIMBER_DARK,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = cabinModel,
	})
	makePart({
		Name = "DormerWindowGlow",
		Size = Vector3.new(4.8, 2.3, 0.25),
		CFrame = CFrame.new(0, 20.3, 11.3),
		Color = Color3.fromRGB(255, 184, 92),
		Material = Enum.Material.Neon,
		Transparency = 0.15,
		CanCollide = false,
		Parent = cabinModel,
	})
	makePart({
		Name = "DormerMuntinV",
		Size = Vector3.new(0.24, 2.4, 0.34),
		CFrame = CFrame.new(0, 20.3, 11.38),
		Color = TIMBER_DARK,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = cabinModel,
	})
	makePart({
		Name = "DormerWindowSill",
		Size = Vector3.new(6.0, 0.38, 0.8),
		CFrame = CFrame.new(0, 18.7, 11.4),
		Color = BuildKit.Palette.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = cabinModel,
	})

	-- Prominent staggered fieldstone chimney + flue + smoke plume rising visibly above the ridge
	local chimneyBase = Vector3.new(-6.8, 21.0, -4.8)
	makePart({
		Name = "ChimneyShoulder",
		Size = Vector3.new(5.2, 4.6, 5.2),
		CFrame = CFrame.new(chimneyBase + Vector3.new(0, 2.3, 0)),
		Color = BuildKit.Palette.SlateDark,
		Material = Enum.Material.Cobblestone,
		CanCollide = false,
		Parent = cabinModel,
	})
	makePart({
		Name = "ChimneyStack",
		Size = Vector3.new(4.2, 7.4, 4.2),
		CFrame = CFrame.new(chimneyBase + Vector3.new(0, 8.2, 0)),
		Color = Color3.fromRGB(88, 92, 104),
		Material = Enum.Material.Cobblestone,
		CanCollide = false,
		Parent = cabinModel,
	})
	local chimneyCap = makePart({
		Name = "ChimneyCap",
		Size = Vector3.new(5.2, 1.0, 5.2),
		CFrame = CFrame.new(chimneyBase + Vector3.new(0, 12.1, 0)),
		Color = Color3.fromRGB(72, 76, 88),
		Material = Enum.Material.Slate,
		CanCollide = false,
		Parent = cabinModel,
	})
	makePart({
		Name = "ChimneyCapSnow",
		Size = Vector3.new(5.0, 0.35, 5.0),
		CFrame = CFrame.new(chimneyBase + Vector3.new(0, 12.75, 0)),
		Color = BuildKit.Palette.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = cabinModel,
	})
	makePart({
		Name = "ChimneyFluePot",
		Size = Vector3.new(2.2, 1.1, 2.2),
		CFrame = CFrame.new(chimneyBase + Vector3.new(0, 13.25, 0)),
		Color = BuildKit.Palette.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = cabinModel,
	})
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "ChimneySmoke"
	smoke.Color = ColorSequence.new(Color3.fromRGB(224, 210, 196), Color3.fromRGB(142, 162, 190))
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.8),
		NumberSequenceKeypoint.new(0.4, 4.4),
		NumberSequenceKeypoint.new(1, 7.5),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.55),
		NumberSequenceKeypoint.new(0.5, 0.72),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(5.5, 8.0)
	smoke.Rate = 7
	smoke.Speed = NumberRange.new(6, 9)
	smoke.SpreadAngle = Vector2.new(12, 12)
	smoke.Acceleration = Vector3.new(3.5, 0.8, 1.5)
	smoke.LightEmission = 0.15
	smoke.Parent = chimneyCap

	-- Central circular stone-rimmed Hearth Fireplace with iron grate ring & crossed charred logs
	makePart({
		Name = "HearthApron",
		Size = Vector3.new(0.7, 10.6, 10.6),
		CFrame = CFrame.new(0, 1.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = BuildKit.Palette.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = cabinModel,
	})
	makePart({
		Name = "HearthStoneBase",
		Size = Vector3.new(1.65, 8.2, 8.2),
		CFrame = CFrame.new(0, 1.85, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(92, 96, 108),
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = cabinModel,
	})
	local hearthGrateR = 3.65
	local hearthChord = 2 * hearthGrateR * math.sin(math.pi / 8) + 0.16
	for i = 0, 7 do
		local a = i * (math.pi * 0.25)
		local nextA = (i + 1) * (math.pi * 0.25)
		local p1 = Vector3.new(math.cos(a) * hearthGrateR, 3.05, math.sin(a) * hearthGrateR)
		local p2 = Vector3.new(math.cos(nextA) * hearthGrateR, 3.05, math.sin(nextA) * hearthGrateR)
		makePart({
			Name = `HearthPost_{i}`,
			Size = Vector3.new(0.32, 0.85, 0.32),
			CFrame = CFrame.new(math.cos(a) * hearthGrateR, 2.75, math.sin(a) * hearthGrateR),
			Color = BuildKit.Palette.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = cabinModel,
		})
		makePart({
			Name = `HearthGrateBar_{i}`,
			Size = Vector3.new(0.22, 0.22, hearthChord),
			CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2),
			Color = BuildKit.Palette.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = cabinModel,
		})
	end
	for i = 0, 3 do
		local a = i * (math.pi * 0.25) + 0.22
		makePart({
			Name = `HearthLog_{i}`,
			Size = Vector3.new(4.9, 0.58, 0.58),
			CFrame = CFrame.new(0, 2.75, 0) * CFrame.Angles(0, a, math.rad(22)),
			Color = Color3.fromRGB(46, 30, 22),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Shape = Enum.PartType.Cylinder,
			Parent = cabinModel,
		})
	end

	local hearthPart = makePart({
		Name = "HearthEmberCore",
		Size = Vector3.new(0.65, 4.4, 4.4),
		CFrame = CFrame.new(Config.HearthPosition) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 148, 32),
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Cylinder,
		Parent = cabinModel,
	})

	local hearthLight = Instance.new("PointLight")
	hearthLight.Name = "HearthLight"
	hearthLight.Color = Color3.fromRGB(255, 168, 72)
	hearthLight.Brightness = 4.2
	hearthLight.Range = 54
	hearthLight.Shadows = true
	hearthLight.Parent = hearthPart

	local hearthFire = Instance.new("Fire")
	hearthFire.Name = "HearthFlame"
	hearthFire.Color = Color3.fromRGB(255, 148, 42)
	hearthFire.SecondaryColor = Color3.fromRGB(255, 224, 128)
	hearthFire.Heat = 10
	hearthFire.Size = 7
	hearthFire.Parent = hearthPart

	local hearthEmbers = Instance.new("ParticleEmitter")
	hearthEmbers.Name = "EmberSparks"
	hearthEmbers.Color =
		ColorSequence.new(Color3.fromRGB(255, 214, 102), Color3.fromRGB(255, 92, 24))
	hearthEmbers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 0),
	})
	hearthEmbers.Lifetime = NumberRange.new(1.0, 2.2)
	hearthEmbers.Rate = 16
	hearthEmbers.Speed = NumberRange.new(4, 10)
	hearthEmbers.SpreadAngle = Vector2.new(25, 25)
	hearthEmbers.LightEmission = 1
	hearthEmbers.Parent = hearthPart

	local feedPrompt = Instance.new("ProximityPrompt")
	feedPrompt.Name = "FeedHearthPrompt"
	feedPrompt.ActionText = "Feed Hearth"
	feedPrompt.ObjectText = "Outpost Fireplace"
	feedPrompt.HoldDuration = 0.35
	feedPrompt.MaxActivationDistance = Config.MaxInteractDistance
	feedPrompt.RequiresLineOfSight = false
	feedPrompt.Parent = hearthPart

	-- Spawn location right beside the hearth
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "OutpostSpawn"
	spawnLoc.Size = Vector3.new(6, 0.5, 6)
	spawnLoc.CFrame = CFrame.new(0, 1.25, 10)
	spawnLoc.Anchored = true
	spawnLoc.Transparency = 1
	spawnLoc.CanCollide = false
	spawnLoc.Neutral = true
	spawnLoc.Duration = 0
	spawnLoc.Enabled = outpostSpawnEnabled
	spawnLoc.Parent = cabinModel

	local bellPivot, bellRest, bellPrompt, bellSparks, bellLight = buildDepartureBell(cabinModel)
	local tallyNotches, tallyRecord, tallyStatus = buildExpeditionTally(cabinModel)
	local seats = buildHearthBenches(cabinModel)
	local returnPrompt = buildReturnSled(cabinModel)

	cabinModel.Parent = worldFolder

	-- Four breadcrumb trail lanterns pointing out from the cabin doors
	local lanternOffsets = {
		Vector3.new(0, 0, -28),
		Vector3.new(0, 0, 28),
		Vector3.new(-28, 0, 0),
		Vector3.new(28, 0, 0),
	}
	for _, pos in lanternOffsets do
		buildTrailLantern(worldFolder, pos)
	end

	-- Procedural snow-dusted pine forest (deterministic seed for balanced sightlines)
	local rng = Random.new(12252026)
	local forestFolder = Instance.new("Folder")
	forestFolder.Name = "PineForest"
	for _ = 1, Config.TreeCount do
		local angle = rng:NextNumber(0, math.pi * 2)
		local radius = rng:NextNumber(Config.ForestInnerRadius, Config.ForestOuterRadius)
		local x = math.cos(angle) * radius
		local z = math.sin(angle) * radius
		-- Leave slight clearings along the cardinal lantern paths
		if math.abs(x) < 6 and math.abs(z) < 42 then
			x += if x >= 0 then 9 else -9
		elseif math.abs(z) < 6 and math.abs(x) < 42 then
			z += if z >= 0 then 9 else -9
		end
		local scale = rng:NextNumber(0.85, 1.55)
		local yaw = rng:NextNumber(0, math.pi * 2)
		buildPineTree(forestFolder, Vector3.new(x, 0, z), scale, yaw)
	end
	-- Tall outer sentinel pines framing the perimeter ridge behind the woods
	for _ = 1, 24 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local radius = rng:NextNumber(122, 156)
		buildPineTree(
			forestFolder,
			Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius),
			rng:NextNumber(1.25, 1.85),
			rng:NextNumber(0, math.pi * 2)
		)
	end
	forestFolder.Parent = worldFolder

	-- Ring of jagged snow-capped Alpine peaks framing the entire Outpost horizon
	local outpostPeaks = Instance.new("Folder")
	outpostPeaks.Name = "OutpostPeaks"
	for i = 0, 27 do
		local deg = (i / 28) * 360 + rng:NextNumber(-4, 4)
		local r = rng:NextNumber(162, 182)
		local a = math.rad(deg)
		local peakPos = Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local height = rng:NextNumber(55, 105)
		local radius = rng:NextNumber(24, 38)
		BuildKit.BuildMountainPeak(
			outpostPeaks,
			peakPos,
			radius,
			height,
			rng:NextNumber(0, math.pi * 2)
		)
		if height > 74 then
			local subA = a + math.rad(rng:NextNumber(-6, 6))
			BuildKit.BuildMountainPeak(
				outpostPeaks,
				Vector3.new(math.cos(subA) * (r - 12), 0, math.sin(subA) * (r - 12)),
				radius * 0.72,
				height * 0.62,
				rng:NextNumber(0, math.pi * 2)
			)
		end
	end
	outpostPeaks.Parent = worldFolder

	-- Environmental storytelling: Ring 4 Crashed Sleigh Landmark + scattered snowdrifts
	local wreckModel = Instance.new("Model")
	wreckModel.Name = "CrashedSleighLandmark"
	local wreckOrigin = Vector3.new(84, 0, -82) -- ~117 studs NE (Ring 4: Wreckage Rim)
	local wreckCFrame = CFrame.new(wreckOrigin + Vector3.new(0, 1.4, 0))
		* CFrame.Angles(math.rad(-14), math.rad(38), math.rad(18))

	local drift = makePart({
		Name = "WreckSnowbank",
		Size = Vector3.new(18, 4.8, 14),
		CFrame = CFrame.new(wreckOrigin + Vector3.new(2, 0.2, -1))
			* CFrame.Angles(0, math.rad(25), 0),
		Color = Color3.fromRGB(228, 238, 248),
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = wreckModel,
	})
	local driftMesh = Instance.new("SpecialMesh")
	driftMesh.MeshType = Enum.MeshType.Sphere
	driftMesh.Parent = drift

	-- Tilted crimson sleigh hull half-buried in the snowbank
	makePart({
		Name = "SleighHull",
		Size = Vector3.new(6.8, 3.2, 11.5),
		CFrame = wreckCFrame,
		Color = Color3.fromRGB(168, 36, 44),
		Material = Enum.Material.WoodPlanks,
		Parent = wreckModel,
	})
	makePart({
		Name = "SleighGoldRail",
		Size = Vector3.new(7.1, 0.45, 11.8),
		CFrame = wreckCFrame * CFrame.new(0, 1.75, 0),
		Color = BRASS,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = wreckModel,
	})
	-- Snapped brass runner jutting up from the snowbank (iconic silhouette in fog)
	makePart({
		Name = "SnappedRunner",
		Size = Vector3.new(0.45, 0.55, 10.5),
		CFrame = CFrame.new(wreckOrigin + Vector3.new(-4.8, 3.4, 3.2))
			* CFrame.Angles(math.rad(36), math.rad(-22), math.rad(8)),
		Color = BRASS,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = wreckModel,
	})
	-- Spilled wooden cargo crates + dim flickering survivor lantern
	for idx, crateOffset in { Vector3.new(-7, 1.1, -3), Vector3.new(6.5, 0.9, 5.2) } do
		makePart({
			Name = `SpilledCrate_{idx}`,
			Size = Vector3.new(2.4, 2.2, 2.4),
			CFrame = CFrame.new(wreckOrigin + crateOffset) * CFrame.Angles(0, idx * 0.9, 0.12),
			Color = TIMBER,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = wreckModel,
		})
	end
	local wreckLantern = makePart({
		Name = "WreckLantern",
		Size = Vector3.new(0.9, 1.1, 0.9),
		CFrame = CFrame.new(wreckOrigin + Vector3.new(-5.5, 0.7, 5.8))
			* CFrame.Angles(0, 0, math.rad(28)),
		Color = NOTCH_LIT,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = wreckModel,
	})
	local wreckLight = Instance.new("PointLight")
	wreckLight.Color = Color3.fromRGB(255, 178, 86)
	wreckLight.Brightness = 1.4
	wreckLight.Range = 20
	wreckLight.Shadows = false
	wreckLight.Parent = wreckLantern
	wreckModel.Parent = worldFolder

	-- Low wind-swept snowdrifts softening the flat snow floor across the forest rings
	for _ = 1, 18 do
		local angle = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(30, 142)
		local w = rng:NextNumber(8, 15)
		local mound = makePart({
			Name = "ForestSnowdrift",
			Size = Vector3.new(w * 1.35, w * 0.16, w * 0.58),
			CFrame = CFrame.new(math.cos(angle) * r, -0.1, math.sin(angle) * r)
				* CFrame.Angles(0, rng:NextNumber(0, math.pi), 0),
			Color = Color3.fromRGB(228, 238, 248),
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = worldFolder,
		})
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = mound
	end

	worldFolder.Parent = workspace

	return {
		WorldFolder = worldFolder,
		NodesFolder = nodesFolder,
		HearthPart = hearthPart,
		HearthLight = hearthLight,
		HearthFire = hearthFire,
		HearthEmbers = hearthEmbers,
		SafeRingPart = safeRingPart,
		FeedPrompt = feedPrompt,
		Hearthside = {
			BellPivot = bellPivot,
			BellRestCFrame = bellRest,
			BellPrompt = bellPrompt,
			BellSparks = bellSparks,
			BellLight = bellLight,
			TallyNotches = tallyNotches,
			TallyRecord = tallyRecord,
			TallyStatus = tallyStatus,
			Seats = seats,
			ReturnPrompt = returnPrompt,
		},
	}
end

return WorldBuilder
