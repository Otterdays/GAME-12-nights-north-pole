--!strict
-- Procedurally builds Workshop Square: a handcrafted snowbound Alpine village nestled inside
-- an Arctic mountain bowl beneath the boarded-up Great Workshop and its dark Beacon tower.
--
-- Layout (relative to Config.HubOrigin, angle 0 = due east, +Z = south):
--   Centre  : Stone Warming Brazier + supported benches + directional signpost + spawn
--   North   : Tudor/Alpine Great Workshop + stepped stone Beacon lighthouse tower
--   East    : 4 Sled Docks — plank piers, expedition sleds, pitched-roof lantern-arch portals
--   West    : Tinker's Workbench + Lantern Maker Alpine market booths
--   SW      : Hall of Lanterns (global "Most Nights Survived" board)
--   Rim     : Catenary warm string lights, conical pine clusters, snowdrifts & jagged peaks

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local BuildKit = require(script.Parent.BuildKit)

local P = BuildKit.Palette
local makePart = BuildKit.MakePart
local makeWedge = BuildKit.MakeWedge

export type DockRefs = {
	Definition: Types.DockDefinition,
	Center: Vector3, -- top centre of the boarding pad
	GlowRing: BasePart,
	Curtain: BasePart,
	CurtainLight: PointLight,
	Motes: ParticleEmitter,
	NameLabel: TextLabel,
	CountLabel: TextLabel,
	StatusLabel: TextLabel,
}

export type StallRefs = {
	ShopId: Types.ShopId,
	Anchor: BasePart,
	Prompt: ProximityPrompt,
	Sparks: ParticleEmitter,
}

export type BuiltHub = {
	Folder: Folder,
	SpawnCFrame: CFrame,
	Docks: { DockRefs },
	Stalls: { StallRefs },
	LeaderboardRows: { TextLabel },
	LeaderboardStatus: TextLabel,
}

local DOCK_RING_RADIUS = 64

local function origin(): Vector3
	return Config.HubOrigin
end

local function polar(angleDeg: number, radius: number, y: number?): Vector3
	local a = math.rad(angleDeg)
	return origin() + Vector3.new(math.cos(a) * radius, y or 0, math.sin(a) * radius)
end

local function facingCenter(position: Vector3): CFrame
	local o = origin()
	return CFrame.lookAt(position, Vector3.new(o.X, position.Y, o.Z))
end

local function makeSnowdrift(parent: Instance, position: Vector3, size: Vector3, yaw: number)
	local drift = makePart({
		Name = "Snowdrift",
		Size = size,
		CFrame = CFrame.new(position) * CFrame.Angles(0, yaw, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = parent,
	})
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = drift
end

-- Overhead sagging wire + warm fairy bulbs between two world anchors (zero extra PointLights;
-- Bloom gives the bulbs a cozy European winter-market sparkle at near-zero mobile cost).
local function buildStringLightSpan(
	parent: Instance,
	pointA: Vector3,
	pointB: Vector3,
	sag: number,
	segments: number
)
	local prev = pointA
	for i = 1, segments do
		local t = i / segments
		local nextPt = pointA:Lerp(pointB, t) - Vector3.new(0, math.sin(t * math.pi) * sag, 0)
		local segVec = nextPt - prev
		local segLen = segVec.Magnitude
		if segLen > 0.05 then
			makePart({
				Name = "StringWire",
				Size = Vector3.new(0.08, 0.08, segLen),
				CFrame = CFrame.lookAt((prev + nextPt) * 0.5, nextPt),
				Color = P.Iron,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = parent,
			})
		end
		if i < segments then
			local bulbPos = nextPt - Vector3.new(0, 0.28, 0)
			makePart({
				Name = "StringBulb",
				Size = Vector3.new(0.46, 0.46, 0.46),
				CFrame = CFrame.new(bulbPos),
				Color = if i % 2 == 0 then P.Gold else P.Amber,
				Material = Enum.Material.Neon,
				CanCollide = false,
				Shape = Enum.PartType.Ball,
				Parent = parent,
			})
		end
		prev = nextPt
	end
end

-- Stacked firewood rack with snow-capped roof (adds cozy foreground storytelling).
local function buildWoodpile(parent: Instance, baseCFrame: CFrame)
	local model = Instance.new("Model")
	model.Name = "FirewoodRack"
	for _, x in { -1.8, 1.8 } do
		makePart({
			Name = "RackPost",
			Size = Vector3.new(0.28, 2.8, 0.28),
			CFrame = baseCFrame * CFrame.new(x, 1.4, 0),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end
	for row = 0, 2 do
		for col = -2, 2 do
			if row == 2 and math.abs(col) == 2 then
				continue
			end
			makePart({
				Name = "SplitLog",
				Size = Vector3.new(1.5, 0.52, 0.52),
				CFrame = baseCFrame
					* CFrame.new(col * 0.62, 0.35 + row * 0.46, 0)
					* CFrame.Angles(0, math.rad(90), 0),
				Color = if (row + col) % 2 == 0 then P.TimberWarm else P.BoardWood,
				Material = Enum.Material.Wood,
				CanCollide = false,
				Shape = Enum.PartType.Cylinder,
				Parent = model,
			})
		end
	end
	makePart({
		Name = "RackRoof",
		Size = Vector3.new(4.1, 0.2, 2.0),
		CFrame = baseCFrame * CFrame.new(0, 2.85, 0) * CFrame.Angles(math.rad(10), 0, 0),
		Color = P.TimberDark,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "RackSnow",
		Size = Vector3.new(4.2, 0.24, 2.05),
		CFrame = baseCFrame * CFrame.new(0, 3.04, 0) * CFrame.Angles(math.rad(10), 0, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	model.Parent = parent
end

-- Wooden supply barrel + crate cluster for lived-in village clutter.
local function buildBarrelCluster(parent: Instance, baseCFrame: CFrame)
	local model = Instance.new("Model")
	model.Name = "SupplyCluster"
	makePart({
		Name = "Crate",
		Size = Vector3.new(2.2, 2.0, 2.2),
		CFrame = baseCFrame * CFrame.new(-1.1, 1.0, 0) * CFrame.Angles(0, math.rad(14), 0),
		Color = P.Plank,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "CrateSnow",
		Size = Vector3.new(2.1, 0.22, 2.1),
		CFrame = baseCFrame * CFrame.new(-1.1, 2.08, 0) * CFrame.Angles(0, math.rad(14), 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "Barrel",
		Size = Vector3.new(2.6, 1.85, 1.85),
		CFrame = baseCFrame * CFrame.new(1.15, 1.3, 0.4) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.TimberWarm,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	for _, yBand in { 0.65, 1.95 } do
		makePart({
			Name = "BarrelHoop",
			Size = Vector3.new(0.18, 1.92, 1.92),
			CFrame = baseCFrame * CFrame.new(1.15, yBand, 0.4) * CFrame.Angles(0, 0, math.rad(90)),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
	end
	model.Parent = parent
end

-- Carved wooden village signpost near spawn pointing to Shops, Great Workshop, and Sled Docks.
local function buildDirectionalSignpost(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "VillageSignpost"
	makePart({
		Name = "PostBase",
		Size = Vector3.new(1.2, 0.7, 1.2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.35, 0)),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "Post",
		Size = Vector3.new(0.55, 8.6, 0.55),
		CFrame = CFrame.new(position + Vector3.new(0, 4.5, 0)),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	local blades = {
		{ Y = 7.6, Yaw = -12, Text = "SLED DOCKS  →", Color = P.Gold },
		{ Y = 6.3, Yaw = 12, Text = "←  SHOPS & GEAR", Color = P.Chalk },
		{ Y = 5.0, Yaw = 0, Text = "↑  GREAT WORKSHOP", Color = P.Chalk },
	}
	for _, blade in blades do
		local cf = CFrame.new(position + Vector3.new(0, blade.Y, 0))
			* CFrame.Angles(0, math.rad(blade.Yaw), 0)
			* CFrame.new(0, 0, 0.35)
		local _, gui = BuildKit.BuildSignboard(
			model,
			CFrame.lookAt(cf.Position, cf.Position + (cf.LookVector * -1)),
			Vector2.new(4.4, 0.85),
			50
		)
		BuildKit.AddSignLabel(gui, "Dir", 0.1, 0.8, Enum.Font.GothamBold, blade.Color, blade.Text)
	end
	model.Parent = parent
end

local function buildGround(folder: Folder)
	local o = origin()
	local half = Config.HubHalfSize
	local span = half * 2
	makePart({
		Name = "SquareSnow",
		Size = Vector3.new(span, 6, span),
		CFrame = CFrame.new(o + Vector3.new(0, -3, 0)),
		Color = P.Snow,
		Material = Enum.Material.Snow,
		Parent = folder,
	})
	-- Invisible boundary walls behind the jagged mountain crags so no scout can clip into the void
	local wallHeight, thick = 40, 12
	local walls = {
		{ Vector3.new(span, wallHeight, thick), Vector3.new(0, wallHeight * 0.5, -half) },
		{ Vector3.new(span, wallHeight, thick), Vector3.new(0, wallHeight * 0.5, half) },
		{ Vector3.new(thick, wallHeight, span), Vector3.new(-half, wallHeight * 0.5, 0) },
		{ Vector3.new(thick, wallHeight, span), Vector3.new(half, wallHeight * 0.5, 0) },
	}
	for i, wall in walls do
		makePart({
			Name = `ValleyBoundary_{i}`,
			Size = wall[1],
			CFrame = CFrame.new(o + wall[2]),
			Color = P.SlateDark,
			Material = Enum.Material.Snow,
			Transparency = 1,
			Parent = folder,
		})
	end

	-- Cool frosted-slate cobblestone plaza + raised outer stone curb + inner hearth medallion
	makePart({
		Name = "PlazaCurb",
		Size = Vector3.new(0.62, Config.HubPlazaRadius * 2 + 2.6, Config.HubPlazaRadius * 2 + 2.6),
		CFrame = CFrame.new(o + Vector3.new(0, 0.16, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
	makePart({
		Name = "PlazaCobbles",
		Size = Vector3.new(0.45, Config.HubPlazaRadius * 2, Config.HubPlazaRadius * 2),
		CFrame = CFrame.new(o + Vector3.new(0, 0.24, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(112, 128, 152),
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = folder,
	})
	makePart({
		Name = "HearthCourtTrim",
		Size = Vector3.new(0.52, 27.6, 27.6),
		CFrame = CFrame.new(o + Vector3.new(0, 0.27, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = folder,
	})
	makePart({
		Name = "HearthCourtRing",
		Size = Vector3.new(0.56, 26.0, 26.0),
		CFrame = CFrame.new(o + Vector3.new(0, 0.28, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(72, 86, 108),
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = folder,
	})

	-- Radial slate flagstone runners tying the central brazier court directly to every stall, dock, and Workshop
	local spokes: { { Angle: number, StartR: number, EndR: number, Width: number, Curbed: boolean } } =
		{
			{ Angle = -12, StartR = 28, EndR = 46.5, Width = 5.6, Curbed = true },
			{ Angle = 12, StartR = 28, EndR = 46.5, Width = 5.6, Curbed = true },
			{ Angle = -36, StartR = 26, EndR = 46.5, Width = 5.2, Curbed = false },
			{ Angle = 36, StartR = 26, EndR = 46.5, Width = 5.2, Curbed = false },
			{ Angle = 0, StartR = 13, EndR = 30.5, Width = 14.0, Curbed = false }, -- East Promenade fan
			{ Angle = 152, StartR = 13, EndR = 30.5, Width = 5.6, Curbed = true }, -- Tinker's Workbench
			{ Angle = 208, StartR = 13, EndR = 30.5, Width = 5.6, Curbed = true }, -- Lantern Maker
			{ Angle = 122, StartR = 13, EndR = 32.5, Width = 5.0, Curbed = true }, -- Hall of Lanterns
			{ Angle = 270, StartR = 13, EndR = 46.5, Width = 9.0, Curbed = true }, -- North Workshop Promenade
		}
	for idx, spoke in spokes do
		local a = math.rad(spoke.Angle)
		local len = spoke.EndR - spoke.StartR
		local midR = (spoke.StartR + spoke.EndR) * 0.5
		local y = 0.245 + idx * 0.002
		local pA = o + Vector3.new(math.cos(a) * midR, y, math.sin(a) * midR)
		local pB = o + Vector3.new(math.cos(a) * (midR + 2), y, math.sin(a) * (midR + 2))
		local spokeCF = CFrame.lookAt(pA, pB)
		makePart({
			Name = `PlazaSpoke_{idx}`,
			Size = Vector3.new(spoke.Width, 0.48, len),
			CFrame = spokeCF,
			Color = Color3.fromRGB(82, 96, 118),
			Material = Enum.Material.Slate,
			CanCollide = false,
			Parent = folder,
		})
		if spoke.Curbed then
			for _, side in { -1, 1 } do
				makePart({
					Name = `SpokeCurb_{idx}_{side}`,
					Size = Vector3.new(0.55, 0.58, len),
					CFrame = spokeCF * CFrame.new(side * (spoke.Width * 0.5 + 0.26), 0.04, 0),
					Color = P.SlateDark,
					Material = Enum.Material.Slate,
					CanCollide = false,
					Parent = folder,
				})
			end
		end
	end

	-- Segmented raised cobblestone perimeter curb blocks ringing the plaza edge
	for i = 0, 23 do
		local deg = i * 15
		local eastDelta = math.abs(((deg + 180) % 360) - 180)
		local northDelta = math.abs(((deg - 270 + 180) % 360) - 180)
		if eastDelta < 42 or northDelta < 12 then
			continue
		end
		local rCurb = Config.HubPlazaRadius + 0.65
		local curbPos = polar(deg, rCurb, 0.52)
		makePart({
			Name = `PlazaRimStone_{i}`,
			Size = Vector3.new(9.2, 0.68, 1.35),
			CFrame = facingCenter(curbPos),
			Color = P.SlateDark,
			Material = Enum.Material.Cobblestone,
			CanCollide = false,
			Parent = folder,
		})
	end

	-- Stone promenade runner leading north from the plaza to the Great Workshop porch steps
	makePart({
		Name = "WorkshopWalkway",
		Size = Vector3.new(12, 0.45, 29),
		CFrame = CFrame.new(o + Vector3.new(0, 0.22, -57)),
		Color = Color3.fromRGB(104, 120, 144),
		Material = Enum.Material.Cobblestone,
		Parent = folder,
	})
	for _, side in { -6.4, 6.4 } do
		makePart({
			Name = "WalkwayCurb",
			Size = Vector3.new(0.9, 0.72, 29),
			CFrame = CFrame.new(o + Vector3.new(side, 0.36, -57)),
			Color = P.SlateDark,
			Material = Enum.Material.Slate,
			CanCollide = false,
			Parent = folder,
		})
	end
end

-- Low-profile snow-dusted stone planter + small spruce sapling for midground courtyard depth.
local function buildPlanterCluster(parent: Instance, position: Vector3, yaw: number)
	local model = Instance.new("Model")
	model.Name = "PlazaPlanter"
	local rot = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	makePart({
		Name = "PlanterRim",
		Size = Vector3.new(4.2, 0.95, 4.2),
		CFrame = rot * CFrame.new(0, 0.48, 0),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "PlanterSnow",
		Size = Vector3.new(3.6, 0.35, 3.6),
		CFrame = rot * CFrame.new(0, 0.96, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.BuildPyramid(
		model,
		"PlanterSapling",
		position + Vector3.new(0, 1.05, 0),
		2.8,
		2.6,
		2.8,
		yaw + 0.3,
		P.PineDark,
		Enum.Material.LeafyGrass,
		false
	)
	BuildKit.BuildPyramid(
		model,
		"PlanterSaplingSnow",
		position + Vector3.new(0, 2.05, 0),
		1.85,
		1.75,
		1.85,
		yaw + 0.3,
		P.SnowCap,
		Enum.Material.Snow,
		false
	)
	model.Parent = parent
end

-- Low stone lantern bollard framing the East Dock Promenade threshold without blocking sightlines.
local function buildLanternBollard(parent: Instance, position: Vector3, yaw: number)
	local model = Instance.new("Model")
	model.Name = "DockBollard"
	local rot = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	makePart({
		Name = "BollardBase",
		Size = Vector3.new(1.7, 2.2, 1.7),
		CFrame = rot * CFrame.new(0, 1.1, 0),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "BollardCap",
		Size = Vector3.new(1.95, 0.35, 1.95),
		CFrame = rot * CFrame.new(0, 2.35, 0),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.BuildFramedLantern(model, rot * CFrame.new(0, 3.05, 0), 0.95, P.Gold, false)
	model.Parent = parent
end

local function buildBrazierCircle(folder: Folder): CFrame
	local o = origin()
	BuildKit.BuildFirePit(folder, o + Vector3.new(0, 0.45, 0), 3.4)
	for _, deg in { 45, 135, 225, 315 } do
		local a = math.rad(deg)
		local center = o + Vector3.new(math.cos(a) * 9.0, 0.45, math.sin(a) * 9.0)
		local yaw = math.atan2(-math.cos(a), -math.sin(a))
		BuildKit.BuildLogBench(folder, center, yaw, o, true)
	end

	-- Foreground & midground cozy village dressing beside spawn, market court, and dock avenue
	buildDirectionalSignpost(folder, o + Vector3.new(8.5, 0.45, 13.5))
	buildWoodpile(
		folder,
		CFrame.new(o + Vector3.new(-18.5, 0.45, 11.5)) * CFrame.Angles(0, math.rad(34), 0)
	)
	buildBarrelCluster(
		folder,
		CFrame.new(o + Vector3.new(14.0, 0.45, -10.5)) * CFrame.Angles(0, math.rad(-26), 0)
	)
	buildPlanterCluster(folder, polar(62, 24, 0.45), math.rad(18))
	buildPlanterCluster(folder, polar(238, 25, 0.45), math.rad(-24))
	buildLanternBollard(folder, polar(-26, 39.5, 0.45), math.rad(26))
	buildLanternBollard(folder, polar(26, 39.5, 0.45), math.rad(-26))
	buildBarrelCluster(folder, facingCenter(polar(180, 26.5, 0.45)))

	-- Spawn SW of hearth facing NE so first frame reveals Beacon ember, Workshop, Brazier & East Docks
	local spawnPos = o + Vector3.new(-12, 0.55, 21)
	local spawnLookTarget = o + Vector3.new(10, 0.55, -24)
	local spawnLoc = Instance.new("SpawnLocation")
	spawnLoc.Name = "WorkshopSquareSpawn"
	spawnLoc.Size = Vector3.new(10, 1, 6)
	spawnLoc.CFrame = CFrame.lookAt(spawnPos, spawnLookTarget)
	spawnLoc.Anchored = true
	spawnLoc.Transparency = 1
	spawnLoc.CanCollide = false
	spawnLoc.Neutral = true
	spawnLoc.Duration = 0
	spawnLoc.Parent = folder

	-- Twelve wrought-iron lampposts ringing the plaza; open the East Dock gateway spans (-45°..+45°)
	local lampAnchors: { Vector3 } = {}
	for i = 0, 11 do
		local deg = i * 30 + 15
		local pos = polar(deg, Config.HubPlazaRadius - 1.8, 0.45)
		local inwardYaw = math.atan2(o.X - pos.X, o.Z - pos.Z) + math.pi
		BuildKit.BuildTrailLantern(folder, pos, nil, inwardYaw)
		table.insert(lampAnchors, pos + Vector3.new(0, 8.65, 0))
	end
	local garlandFolder = Instance.new("Folder")
	garlandFolder.Name = "PlazaStringLights"
	for i = 1, #lampAnchors do
		-- Leave an unobstructed grand avenue facing East Sled Docks (spans 15->45, 315->345, 345->15)
		if i == 1 or i == 11 or i == 12 then
			continue
		end
		local nextIdx = (i % #lampAnchors) + 1
		buildStringLightSpan(garlandFolder, lampAnchors[i], lampAnchors[nextIdx], 2.2, 6)
	end
	garlandFolder.Parent = folder

	return CFrame.lookAt(o + Vector3.new(-12, 4.5, 21), o + Vector3.new(10, 4.5, -24))
end

-- Handcrafted Tudor/Alpine Great Workshop (boarded doors, timber pilasters, recessed paned
-- windows, porch portico, icicles) crowned by a stepped stone Beacon lighthouse tower.
local function buildWorkshopAndBeacon(folder: Folder)
	local o = origin()
	local base = o + Vector3.new(0, 0, -84)
	local model = Instance.new("Model")
	model.Name = "GreatWorkshop"

	-- Heavy stone plinth foundation + front stair stoop
	makePart({
		Name = "Foundation",
		Size = Vector3.new(68, 3.6, 28),
		CFrame = CFrame.new(base + Vector3.new(0, 1.8, 0)),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "FoundationLedge",
		Size = Vector3.new(69, 0.55, 29),
		CFrame = CFrame.new(base + Vector3.new(0, 3.7, 0)),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	for step = 0, 2 do
		makePart({
			Name = `PorchStep_{step}`,
			Size = Vector3.new(15 + step * 1.4, 1.0, 2.2),
			CFrame = CFrame.new(base + Vector3.new(0, 2.6 - step * 0.95, 15.2 + step * 1.9)),
			Color = P.Slate,
			Material = Enum.Material.Cobblestone,
			Parent = model,
		})
	end

	-- Main timber body + lighter plaster-tinted upper band for rich Tudor facade contrast
	makePart({
		Name = "LowerWalls",
		Size = Vector3.new(64, 9.5, 24),
		CFrame = CFrame.new(base + Vector3.new(0, 8.2, 0)),
		Color = P.Timber,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "UpperWalls",
		Size = Vector3.new(64, 8.8, 24),
		CFrame = CFrame.new(base + Vector3.new(0, 17.2, 0)),
		Color = Color3.fromRGB(64, 74, 94),
		Material = Enum.Material.SmoothPlastic,
		Parent = model,
	})

	-- Projecting Tudor timber pilasters & horizontal belt beams on the front facade
	local front = base.Z + 12.1
	makePart({
		Name = "BeltBeam",
		Size = Vector3.new(65.4, 1.1, 1.2),
		CFrame = CFrame.new(base.X, 13.0, front),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "EaveBeam",
		Size = Vector3.new(66.2, 1.2, 1.3),
		CFrame = CFrame.new(base.X, 21.2, front),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	for _, x in { -31.8, -19.5, -9.2, 9.2, 19.5, 31.8 } do
		makePart({
			Name = "FacadePilaster",
			Size = Vector3.new(1.3, 18.2, 1.1),
			CFrame = CFrame.new(base.X + x, 12.6, front),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Pitched snow-capped gable roof + overhanging eaves + East/West gables
	local pitch = math.rad(32)
	for _, side in { -1, 1 } do
		local slab = CFrame.new(base + Vector3.new(0, 25.0, side * 6.2))
			* CFrame.Angles(side * pitch, 0, 0)
		makePart({
			Name = "Roof",
			Size = Vector3.new(70, 1.6, 16.8),
			CFrame = slab,
			Color = P.TimberDark,
			Material = Enum.Material.WoodPlanks,
			Parent = model,
		})
		makePart({
			Name = "RoofSnow",
			Size = Vector3.new(70.6, 0.85, 17.2),
			CFrame = slab * CFrame.new(0, 1.05, 0),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "RoofRidge",
		Size = Vector3.new(71, 1.4, 1.4),
		CFrame = CFrame.new(base + Vector3.new(0, 29.3, 0)),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	local gableHeight = 12 * math.tan(pitch)
	for _, x in { -32, 32 } do
		for _, side in { -1, 1 } do
			makeWedge({
				Name = "Gable",
				Size = Vector3.new(1.2, gableHeight, 12),
				CFrame = CFrame.new(base + Vector3.new(x, 21.4 + gableHeight * 0.5, side * 6))
					* CFrame.Angles(0, if side > 0 then math.pi else 0, 0),
				Color = Color3.fromRGB(64, 74, 94),
				Material = Enum.Material.WoodPlanks,
				CanCollide = false,
				Parent = model,
			})
		end
	end

	-- Hanging frosted icicles along the front roof eaves (varied natural clusters & lengths)
	for i = -14, 14 do
		if (math.abs(i * 3 + 1) % 7) == 0 then
			continue
		end
		local icicleH = 0.65 + ((math.abs(i * 11 + 5)) % 5) * 0.48
		local width = 0.22 + ((math.abs(i * 5)) % 3) * 0.06
		makeWedge({
			Name = "Icicle",
			Size = Vector3.new(width, icicleH, width),
			CFrame = CFrame.new(
				base.X + i * 2.3 + ((i % 2) * 0.25),
				20.5 - icicleH * 0.5,
				front + 1.35
			) * CFrame.Angles(math.pi, 0, 0),
			Color = Color3.fromRGB(190, 224, 248),
			Material = Enum.Material.Ice,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Central pitched Tudor gable dormer breaking up the wide roof slab over the portico
	local dormerZ = base.Z + 11.4
	makePart({
		Name = "DormerFace",
		Size = Vector3.new(13.6, 5.2, 6.6),
		CFrame = CFrame.new(base.X, 24.0, dormerZ - 3.3),
		Color = Color3.fromRGB(64, 74, 94),
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	for _, dx in { -6.5, 6.5 } do
		makePart({
			Name = "DormerPilaster",
			Size = Vector3.new(0.85, 5.4, 0.9),
			CFrame = CFrame.new(base.X + dx, 24.0, dormerZ + 0.15),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end
	for _, xSign in { -1, 1 } do
		makeWedge({
			Name = "DormerGable",
			Size = Vector3.new(6.8, 3.2, 6.8),
			CFrame = CFrame.new(base.X + xSign * 3.4, 28.2, dormerZ - 3.3)
				* CFrame.Angles(0, math.rad(if xSign < 0 then 90 else -90), 0),
			Color = Color3.fromRGB(64, 74, 94),
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		local dSlab = CFrame.new(base.X + xSign * 3.65, 28.05, dormerZ - 3.1)
			* CFrame.Angles(0, 0, xSign * math.rad(-25))
		makePart({
			Name = "DormerRoof",
			Size = Vector3.new(8.2, 0.65, 8.2),
			CFrame = dSlab,
			Color = P.TimberDark,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "DormerRoofSnow",
			Size = Vector3.new(8.35, 0.45, 8.4),
			CFrame = dSlab * CFrame.new(0, 0.48, 0),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "DormerRidge",
		Size = Vector3.new(0.9, 0.9, 8.6),
		CFrame = CFrame.new(base.X, 29.85, dormerZ - 3.1),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "DormerFinial",
		Size = Vector3.new(0.45, 1.5, 0.45),
		CFrame = CFrame.new(base.X, 30.8, dormerZ + 0.9),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	-- Warm attic dormer window framing the facade focal axis
	local dWinPos = Vector3.new(base.X, 24.4, dormerZ + 0.15)
	makePart({
		Name = "DormerWinFrame",
		Size = Vector3.new(5.6, 3.8, 0.5),
		CFrame = CFrame.new(dWinPos),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "DormerWinGlass",
		Size = Vector3.new(4.7, 3.0, 0.25),
		CFrame = CFrame.new(dWinPos + Vector3.new(0, 0, 0.2)),
		Color = Color3.fromRGB(205, 146, 78),
		Material = Enum.Material.Neon,
		Transparency = 0.2,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "DormerMuntinV",
		Size = Vector3.new(0.24, 3.1, 0.34),
		CFrame = CFrame.new(dWinPos + Vector3.new(0, 0, 0.32)),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "DormerWinSill",
		Size = Vector3.new(6.1, 0.42, 0.85),
		CFrame = CFrame.new(dWinPos + Vector3.new(0, -1.95, 0.32)),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})

	-- East stone workshop chimney adding asymmetrical alpine roofline character
	local wsChimney = base + Vector3.new(21, 22.5, -2.5)
	makePart({
		Name = "WorkshopChimney",
		Size = Vector3.new(4.4, 11.5, 4.4),
		CFrame = CFrame.new(wsChimney + Vector3.new(0, 5.75, 0)),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "WorkshopChimneyCap",
		Size = Vector3.new(5.2, 0.9, 5.2),
		CFrame = CFrame.new(wsChimney + Vector3.new(0, 11.7, 0)),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "WorkshopChimneySnow",
		Size = Vector3.new(5.0, 0.35, 5.0),
		CFrame = CFrame.new(wsChimney + Vector3.new(0, 12.25, 0)),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})

	-- Recessed boarded grand double doors + pitched timber entry portico + twin warm sconces
	makePart({
		Name = "DoorFrame",
		Size = Vector3.new(13.6, 13.4, 1.2),
		CFrame = CFrame.new(base.X, 10.2, front),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	makePart({
		Name = "DoorRecess",
		Size = Vector3.new(11.4, 12.2, 0.6),
		CFrame = CFrame.new(base.X, 9.8, front + 0.3),
		Color = Color3.fromRGB(46, 30, 22),
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	for _, tilt in { 24, -24 } do
		makePart({
			Name = "DoorBoard",
			Size = Vector3.new(14.5, 1.25, 0.55),
			CFrame = CFrame.new(base.X, 9.8, front + 0.85) * CFrame.Angles(0, 0, math.rad(tilt)),
			Color = P.TimberWarm,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Portico pillars + snow-capped entry canopy + flanking brass sconces
	for _, side in { -7.6, 7.6 } do
		makePart({
			Name = "PorchPost",
			Size = Vector3.new(1.1, 12.5, 1.1),
			CFrame = CFrame.new(base.X + side, 9.6, front + 4.4),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			Parent = model,
		})
		local sconce = makePart({
			Name = "PorchSconce",
			Size = Vector3.new(0.7, 1.0, 0.7),
			CFrame = CFrame.new(base.X + side, 11.4, front + 5.15),
			Color = P.Gold,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		})
		local sLight = Instance.new("PointLight")
		sLight.Color = P.LampWarm
		sLight.Brightness = 1.4
		sLight.Range = 18
		sLight.Shadows = false
		sLight.Parent = sconce
	end
	makePart({
		Name = "PorticoCanopy",
		Size = Vector3.new(17.8, 0.9, 6.2),
		CFrame = CFrame.new(base.X, 16.1, front + 2.8) * CFrame.Angles(math.rad(14), 0, 0),
		Color = P.TimberDark,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "PorticoSnow",
		Size = Vector3.new(18.2, 0.55, 6.4),
		CFrame = CFrame.new(base.X, 16.75, front + 2.8) * CFrame.Angles(math.rad(14), 0, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})

	-- Four crafted multi-pane recessed windows with shutters, muntins, and frosted sills
	for idx, x in { -25.6, -14.4, 14.4, 25.6 } do
		local winPos = Vector3.new(base.X + x, 16.8, front + 0.25)
		makePart({
			Name = "WindowFrame",
			Size = Vector3.new(5.8, 5.8, 0.6),
			CFrame = CFrame.new(winPos),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		-- Inner glass: cold frosted blue (symmetric inner upper windows hold a faint warm candle glint)
		local dimWarm = idx == 2 or idx == 3
		makePart({
			Name = "WindowGlass",
			Size = Vector3.new(4.8, 4.8, 0.3),
			CFrame = CFrame.new(winPos + Vector3.new(0, 0, 0.2)),
			Color = if dimWarm then Color3.fromRGB(178, 128, 76) else Color3.fromRGB(48, 70, 104),
			Material = if dimWarm then Enum.Material.Neon else Enum.Material.Glass,
			Transparency = if dimWarm then 0.28 else 0.12,
			CanCollide = false,
			Parent = model,
		})
		-- Cross muntins + snow-covered windowsill + wooden shutters
		makePart({
			Name = "MuntinV",
			Size = Vector3.new(0.28, 4.9, 0.38),
			CFrame = CFrame.new(winPos + Vector3.new(0, 0, 0.32)),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "MuntinH",
			Size = Vector3.new(4.9, 0.28, 0.38),
			CFrame = CFrame.new(winPos + Vector3.new(0, 0, 0.32)),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "WindowSill",
			Size = Vector3.new(6.4, 0.5, 1.0),
			CFrame = CFrame.new(winPos + Vector3.new(0, -3.05, 0.35)),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
		for _, shutterSide in { -3.65, 3.65 } do
			makePart({
				Name = "Shutter",
				Size = Vector3.new(1.3, 5.4, 0.3),
				CFrame = CFrame.new(winPos + Vector3.new(shutterSide, 0, 0.15)),
				Color = P.AwningRed,
				Material = Enum.Material.Wood,
				CanCollide = false,
				Parent = model,
			})
		end
	end

	-- Framed alpine workshop title sign mounted cleanly above the portico
	local _, workshopSign = BuildKit.BuildSignboard(
		model,
		CFrame.lookAt(Vector3.new(base.X, 18.6, front + 4.9), Vector3.new(base.X, 18.6, front + 16)),
		Vector2.new(17, 2.5),
		50
	)
	BuildKit.AddSignLabel(
		workshopSign,
		"Title",
		0.1,
		0.8,
		Enum.Font.GothamBlack,
		P.Gold,
		"THE GREAT WORKSHOP"
	)

	-- Stepped Stone Beacon Lighthouse Tower: wide base, cornice bands, arrow slits, gallery & cage
	local tower = base + Vector3.new(0, 0, -21)
	local tiers = {
		{ Y = 14, H = 28, Dia = 21.5, Color = P.SlateDark },
		{ Y = 41, H = 26, Dia = 17.5, Color = P.Slate },
		{ Y = 66, H = 24, Dia = 14.2, Color = Color3.fromRGB(84, 92, 110) },
	}
	for idx, tier in tiers do
		makePart({
			Name = `BeaconTier_{idx}`,
			Size = Vector3.new(tier.H, tier.Dia, tier.Dia),
			CFrame = CFrame.new(tower + Vector3.new(0, tier.Y, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = tier.Color,
			Material = Enum.Material.Cobblestone,
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
		-- Projecting stone cornice ring + snow ledge between tiers
		local topY = tier.Y + tier.H * 0.5
		makePart({
			Name = `BeaconCornice_{idx}`,
			Size = Vector3.new(1.5, tier.Dia + 2.4, tier.Dia + 2.4),
			CFrame = CFrame.new(tower + Vector3.new(0, topY, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = P.SlateDark,
			Material = Enum.Material.Slate,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = model,
		})
		-- Narrow gothic arrow-slit window on the south (plaza-facing) face
		makePart({
			Name = `TowerSlit_{idx}`,
			Size = Vector3.new(1.4, 5.2, 0.5),
			CFrame = CFrame.new(tower + Vector3.new(0, tier.Y, tier.Dia * 0.5 + 0.05)),
			Color = Color3.fromRGB(36, 52, 78),
			Material = Enum.Material.Glass,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Cantilevered observation gallery deck + wrought-iron railing posts
	makePart({
		Name = "BeaconGallery",
		Size = Vector3.new(2.0, 22, 22),
		CFrame = CFrame.new(tower + Vector3.new(0, 79, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	for i = 0, 7 do
		local a = i * (math.pi * 0.25)
		local rx, rz = math.cos(a) * 10.2, math.sin(a) * 10.2
		makePart({
			Name = "GalleryPost",
			Size = Vector3.new(0.55, 3.6, 0.55),
			CFrame = CFrame.new(tower + Vector3.new(rx, 81.8, rz)),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Six iron lantern-cage columns rising to a pointed cupola crown
	for i = 0, 5 do
		local a = i * (math.pi / 3)
		makePart({
			Name = "CageRib",
			Size = Vector3.new(0.85, 11.5, 0.85),
			CFrame = CFrame.new(tower + Vector3.new(math.cos(a) * 5.8, 85.8, math.sin(a) * 5.8)),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "CageCrown",
		Size = Vector3.new(1.4, 15.5, 15.5),
		CFrame = CFrame.new(tower + Vector3.new(0, 92, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "CupolaSpire",
		Size = Vector3.new(11, 2.2, 2.2),
		CFrame = CFrame.new(tower + Vector3.new(0, 97.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})

	-- Dark Beacon Crystal holding one glowing stubborn ember (visible across the entire valley)
	local lens = makePart({
		Name = "DarkBeaconLens",
		Size = Vector3.new(6.8, 6.8, 6.8),
		CFrame = CFrame.new(tower + Vector3.new(0, 85.2, 0)),
		Color = Color3.fromRGB(142, 92, 50),
		Material = Enum.Material.Glass,
		Transparency = 0.55,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	makePart({
		Name = "LastEmberCore",
		Size = Vector3.new(3.8, 3.8, 3.8),
		CFrame = CFrame.new(tower + Vector3.new(0, 85.2, 0)),
		Color = Color3.fromRGB(255, 186, 68),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	local ember = Instance.new("PointLight")
	ember.Name = "LastEmber"
	ember.Color = Color3.fromRGB(255, 178, 76)
	ember.Brightness = 3.0
	ember.Range = 42
	ember.Shadows = false
	ember.Parent = lens
	local wisps = Instance.new("ParticleEmitter")
	wisps.Color = ColorSequence.new(Color3.fromRGB(255, 210, 110), Color3.fromRGB(255, 128, 48))
	wisps.Size = NumberSequence.new(0.65, 0)
	wisps.Lifetime = NumberRange.new(1.6, 3.2)
	wisps.Rate = 6
	wisps.Speed = NumberRange.new(1.5, 4)
	wisps.LightEmission = 1
	wisps.Parent = lens

	model.Parent = folder
end

-- Grand Nordic timber Sled Dock pier + pitched-roof portal arch + capacity-distinct sled + trail lanterns.
local function buildDock(folder: Folder, def: Types.DockDefinition): DockRefs
	local a = math.rad(def.Angle)
	local outward = Vector3.new(math.cos(a), 0, math.sin(a))
	local tangent = Vector3.new(-outward.Z, 0, outward.X)
	local center = polar(def.Angle, DOCK_RING_RADIUS)
	local isSolo = def.Capacity == 1
	local model = Instance.new("Model")
	model.Name = def.Id

	-- Plank boardwalk with timber side rails from the plaza edge to the raised dock pad
	local walkStart = Config.HubPlazaRadius - 1
	local walkEnd = DOCK_RING_RADIUS - Config.DockRadius + 0.5
	local walkMid = (walkStart + walkEnd) * 0.5
	local walkCF = CFrame.lookAt(polar(def.Angle, walkMid, 0.58), polar(def.Angle, walkEnd, 0.58))
	makePart({
		Name = "Boardwalk",
		Size = Vector3.new(4.8, 0.65, walkEnd - walkStart),
		CFrame = walkCF,
		Color = P.TimberWarm,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	for _, side in { -2.4, 2.4 } do
		makePart({
			Name = "WalkCurb",
			Size = Vector3.new(0.45, 0.88, walkEnd - walkStart),
			CFrame = walkCF * CFrame.new(side, 0.22, 0),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Stepped stone + timber circular boarding pad raised cleanly proud of surrounding snow
	makePart({
		Name = "PadBase",
		Size = Vector3.new(1.0, Config.DockRadius * 2 + 1.5, Config.DockRadius * 2 + 1.5),
		CFrame = CFrame.new(center + Vector3.new(0, 0.48, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "BoardingPad",
		Size = Vector3.new(0.92, Config.DockRadius * 2, Config.DockRadius * 2),
		CFrame = CFrame.new(center + Vector3.new(0, 0.7, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Plank,
		Material = Enum.Material.WoodPlanks,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	local ring = makePart({
		Name = "BoardingGlow",
		Size = Vector3.new(0.32, Config.DockRadius * 2 + 1.7, Config.DockRadius * 2 + 1.7),
		CFrame = CFrame.new(center + Vector3.new(0, 0.48, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Gold,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Transparency = 0.76,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	ring.CanQuery = false

	local padTop = center + Vector3.new(0, 1.15, 0)
	BuildKit.BuildSled(model, CFrame.lookAt(padTop, padTop + outward), isSolo).Name = "DockSled"

	-- Nordic timber portal arch (sleek single-scout frame on LoneSled; wide cargo archway on Docks I-III)
	local archBase = padTop + outward * 6.8
	local archFacing = CFrame.lookAt(archBase, archBase - outward) -- front (-Z) faces the plaza
	local postOff = if isSolo then 4.1 else 4.8
	local beamWidth = if isSolo then 10.4 else 11.8
	local roofWidth = if isSolo then 11.8 else 13.2
	local curtainWidth = if isSolo then 6.8 else 8.2
	for _, side in { -1, 1 } do
		makePart({
			Name = "ArchPlinth",
			Size = Vector3.new(2.2, 2.4, 2.2),
			CFrame = archFacing * CFrame.new(side * postOff, 1.2, 0),
			Color = P.Slate,
			Material = Enum.Material.Cobblestone,
			Parent = model,
		})
		makePart({
			Name = "ArchPost",
			Size = Vector3.new(1.3, 11.4, 1.3),
			CFrame = archFacing * CFrame.new(side * postOff, 7.2, 0),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			Parent = model,
		})
		-- Diagonal knee-brace supporting the lintel
		makePart({
			Name = "ArchBrace",
			Size = Vector3.new(0.65, 3.2, 0.65),
			CFrame = archFacing
				* CFrame.new(side * (postOff - 1.4), 10.6, 0)
				* CFrame.Angles(0, 0, math.rad(side * 42)),
			Color = P.Timber,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		-- Hanging warm brass post lantern
		BuildKit.BuildFramedLantern(
			model,
			archFacing * CFrame.new(side * postOff, 9.25, -1.1),
			0.92,
			P.Gold,
			false
		)
	end

	makePart({
		Name = "ArchBeam",
		Size = Vector3.new(beamWidth, 1.35, 1.6),
		CFrame = archFacing * CFrame.new(0, 12.6, 0),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	-- Pitched snow-capped roof canopy over the arch
	for _, roofSide in { -1, 1 } do
		local slopeCF = archFacing
			* CFrame.new(0, 14.0, roofSide * 1.45)
			* CFrame.Angles(roofSide * math.rad(26), 0, 0)
		makePart({
			Name = "ArchRoof",
			Size = Vector3.new(roofWidth, 0.6, 3.4),
			CFrame = slopeCF,
			Color = P.Timber,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "ArchRoofSnow",
			Size = Vector3.new(roofWidth + 0.2, 0.42, 3.5),
			CFrame = slopeCF * CFrame.new(0, 0.45, 0),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
	end
	if isSolo then
		makePart({
			Name = "ArchSoloFinial",
			Size = Vector3.new(0.55, 1.4, 0.55),
			CFrame = archFacing * CFrame.new(0, 15.2, 0),
			Color = P.Brass,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	else
		for _, fx in { -5.2, 5.2 } do
			makePart({
				Name = "ArchGroupFinial",
				Size = Vector3.new(0.45, 1.1, 0.45),
				CFrame = archFacing * CFrame.new(fx, 15.1, 0),
				Color = P.Brass,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = model,
			})
		end
	end

	-- Warm gold/amber arch bulbs under the lintel
	for i = -2, 2 do
		makePart({
			Name = "ArchBulb",
			Size = Vector3.new(0.52, 0.52, 0.52),
			CFrame = archFacing * CFrame.new(i * (if isSolo then 1.55 else 1.9), 11.75, -0.75),
			Color = if i % 2 == 0 then P.Gold else P.Amber,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Shape = Enum.PartType.Ball,
			Parent = model,
		})
	end

	local curtain = makePart({
		Name = "PortalCurtain",
		Size = Vector3.new(curtainWidth, 11.2, 0.35),
		CFrame = archFacing * CFrame.new(0, 5.9, 0),
		Color = Color3.fromRGB(255, 180, 82),
		Material = Enum.Material.ForceField,
		CanCollide = false,
		Transparency = 0.76,
		Parent = model,
	})
	curtain.CanQuery = false
	local curtainLight = Instance.new("PointLight")
	curtainLight.Color = Color3.fromRGB(255, 188, 96)
	curtainLight.Brightness = 0.5
	curtainLight.Range = 15
	curtainLight.Shadows = false
	curtainLight.Parent = curtain
	local motes = Instance.new("ParticleEmitter")
	motes.Name = "PortalMotes"
	motes.Color = ColorSequence.new(Color3.fromRGB(255, 232, 150), Color3.fromRGB(255, 170, 80))
	motes.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(1, 0),
	})
	motes.Lifetime = NumberRange.new(1.2, 2.4)
	motes.Rate = 6
	motes.Speed = NumberRange.new(1.5, 4.5)
	motes.SpreadAngle = Vector2.new(30, 60)
	motes.EmissionDirection = Enum.NormalId.Back -- drift outward, into the storm
	motes.LightEmission = 1
	motes.Parent = curtain

	-- Framed dark-slate dock signboard perched on the canopy front
	local _, gui = BuildKit.BuildSignboard(
		model,
		archFacing * CFrame.new(0, 16.4, -0.4),
		Vector2.new(9.2, 3.3),
		55
	)
	local nameLabel = BuildKit.AddSignLabel(
		gui,
		"DockName",
		0.06,
		0.36,
		Enum.Font.GothamBlack,
		P.Gold,
		def.DisplayName
	)
	local countLabel =
		BuildKit.AddSignLabel(gui, "Count", 0.44, 0.24, Enum.Font.GothamBold, P.Chalk)
	local statusLabel =
		BuildKit.AddSignLabel(gui, "Status", 0.7, 0.24, Enum.Font.GothamBold, P.Amber)

	-- Crafted trail lanterns fading out into the mountain pass toward the Outpost
	for i, dist in { 17, 29, 42 } do
		local side = if i % 2 == 0 then 3.5 else -3.5
		local lpPos = center + outward * dist + tangent * side
		local faceTrail = math.atan2(-tangent.X * side, -tangent.Z * side)
		BuildKit.BuildTrailLantern(model, lpPos, nil, faceTrail)
	end

	model.Parent = folder
	return {
		Definition = def,
		Center = padTop,
		GlowRing = ring,
		Curtain = curtain,
		CurtainLight = curtainLight,
		Motes = motes,
		NameLabel = nameLabel,
		CountLabel = countLabel,
		StatusLabel = statusLabel,
	}
end

-- Cozy Alpine market booth with distinct Forge shed roof (`"Forge"`) or striped canopy
-- (`"Awning"`), standing floor mats, knee-braces, back shelves, and warm work lamp.
local function buildStall(
	folder: Folder,
	shopId: Types.ShopId,
	title: string,
	angleDeg: number,
	style: "Forge" | "Awning"
): (StallRefs, CFrame)
	local position = polar(angleDeg, 31.5, 0.45)
	local frame = facingCenter(position) -- front (-Z) faces the plaza centre
	local model = Instance.new("Model")
	model.Name = shopId

	-- Raised timber floor deck + cozy warm runner mat in front of the counter
	makePart({
		Name = "StallDeck",
		Size = Vector3.new(10.6, 0.5, 6.8),
		CFrame = frame * CFrame.new(0, 0.25, 1.0),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "StallFrontMat",
		Size = Vector3.new(8.2, 0.14, 2.4),
		CFrame = frame * CFrame.new(0, 0.08, -3.6),
		Color = if style == "Forge"
			then Color3.fromRGB(116, 84, 58)
			else Color3.fromRGB(122, 42, 48),
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "StallMatTrim",
		Size = Vector3.new(8.45, 0.1, 2.65),
		CFrame = frame * CFrame.new(0, 0.05, -3.6),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	-- Counter base + projecting countertop ledge + front wainscoting trim
	local counter = makePart({
		Name = "Counter",
		Size = Vector3.new(9.2, 3.1, 2.3),
		CFrame = frame * CFrame.new(0, 2.0, -0.35),
		Color = P.Timber,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "CounterTop",
		Size = Vector3.new(9.8, 0.38, 2.9),
		CFrame = frame * CFrame.new(0, 3.65, -0.45),
		Color = P.TimberWarm,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	for _, x in { -3.2, 0, 3.2 } do
		makePart({
			Name = "CounterTrim",
			Size = Vector3.new(0.35, 2.9, 0.2),
			CFrame = frame * CFrame.new(x, 2.0, -1.52),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Four sturdy posts + diagonal corner knee-braces + back timber wall & display shelf
	for _, x in { -4.8, 4.8 } do
		for _, z in { -1.5, 3.6 } do
			makePart({
				Name = "StallPost",
				Size = Vector3.new(0.7, 9.6, 0.7),
				CFrame = frame * CFrame.new(x, 5.1, z),
				Color = P.TimberDark,
				Material = Enum.Material.Wood,
				Parent = model,
			})
		end
		-- Front knee-braces
		makePart({
			Name = "KneeBrace",
			Size = Vector3.new(0.4, 2.4, 0.4),
			CFrame = frame
				* CFrame.new(x * 0.78, 8.2, -1.5)
				* CFrame.Angles(0, 0, math.rad(if x > 0 then 42 else -42)),
			Color = P.Timber,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "BackWall",
		Size = Vector3.new(10.0, 8.2, 0.48),
		CFrame = frame * CFrame.new(0, 4.6, 3.75),
		Color = P.TimberDark,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	-- Side half-walls for cozy sheltered booth feel
	for _, side in { -4.8, 4.8 } do
		makePart({
			Name = "SideWall",
			Size = Vector3.new(0.4, 3.4, 4.8),
			CFrame = frame * CFrame.new(side, 2.1, 1.15),
			Color = P.Timber,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Interior back wall wooden display shelves
	for _, yShelf in { 4.2, 6.2 } do
		makePart({
			Name = "BackShelf",
			Size = Vector3.new(8.6, 0.28, 1.3),
			CFrame = frame * CFrame.new(0, yShelf, 3.0),
			Color = P.TimberWarm,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end

	if style == "Forge" then
		-- Heavy dark-timber & slate pitched Alpine forge shed roof + iron stovepipe chimney
		for _, roofSide in { -1, 1 } do
			local slabCF = frame
				* CFrame.new(0, 10.6, 1.0 + roofSide * 2.15)
				* CFrame.Angles(roofSide * math.rad(22), 0, 0)
			makePart({
				Name = "ForgeRoofSlope",
				Size = Vector3.new(11.4, 0.48, 4.9),
				CFrame = slabCF,
				Color = P.SlateDark,
				Material = Enum.Material.Slate,
				CanCollide = false,
				Parent = model,
			})
			makePart({
				Name = "ForgeRoofSnow",
				Size = Vector3.new(11.6, 0.4, 5.0),
				CFrame = slabCF * CFrame.new(0, 0.42, 0),
				Color = P.SnowCap,
				Material = Enum.Material.Snow,
				CanCollide = false,
				Parent = model,
			})
		end
		makePart({
			Name = "ForgeRidgeTrim",
			Size = Vector3.new(11.8, 0.65, 0.7),
			CFrame = frame * CFrame.new(0, 11.7, 1.0),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "ForgeFascia",
			Size = Vector3.new(11.0, 0.72, 0.35),
			CFrame = frame * CFrame.new(0, 9.35, -2.25),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		-- Iron stovepipe rising out of the forge roof
		makePart({
			Name = "ForgeFlue",
			Size = Vector3.new(4.2, 1.05, 1.05),
			CFrame = frame * CFrame.new(-3.4, 12.1, 2.2) * CFrame.Angles(0, 0, math.rad(90)),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
		makePart({
			Name = "ForgeFlueCap",
			Size = Vector3.new(1.5, 0.25, 1.5),
			CFrame = frame * CFrame.new(-3.4, 14.3, 2.2),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	else
		-- Striped fabric pitched awning + front hanging valance + thick snow cap exclusive to Lantern Maker
		for i = 0, 5 do
			makePart({
				Name = "Awning",
				Size = Vector3.new(1.85, 0.28, 7.4),
				CFrame = frame
					* CFrame.new(-4.62 + i * 1.85, 9.85, 1.0)
					* CFrame.Angles(math.rad(-16), 0, 0),
				Color = if i % 2 == 0 then P.AwningRed else P.Chalk,
				Material = Enum.Material.Fabric,
				CanCollide = false,
				Parent = model,
			})
			makePart({
				Name = "Valance",
				Size = Vector3.new(1.82, 0.85, 0.16),
				CFrame = frame * CFrame.new(-4.62 + i * 1.85, 8.45, -2.55),
				Color = if i % 2 == 0 then P.AwningRed else P.Chalk,
				Material = Enum.Material.Fabric,
				CanCollide = false,
				Parent = model,
			})
		end
		makePart({
			Name = "AwningSnow",
			Size = Vector3.new(11.3, 0.45, 5.2),
			CFrame = frame * CFrame.new(0, 10.45, 2.0) * CFrame.Angles(math.rad(-16), 0, 0),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
	end

	local _, signGui = BuildKit.BuildSignboard(
		model,
		frame * CFrame.new(0, if style == "Forge" then 12.65 else 11.45, -2.5),
		Vector2.new(8.2, 1.8),
		55
	)
	BuildKit.AddSignLabel(signGui, "Title", 0.1, 0.8, Enum.Font.GothamBlack, P.Gold, title)

	-- Hooded hanging brass work lamp inside the booth
	makePart({
		Name = "LampHood",
		Size = Vector3.new(1.3, 0.35, 1.3),
		CFrame = frame * CFrame.new(0, 8.2, 0.2),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	local lamp = makePart({
		Name = "StallLamp",
		Size = Vector3.new(0.8, 0.9, 0.8),
		CFrame = frame * CFrame.new(0, 7.6, 0.2),
		Color = P.Gold,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	local light = Instance.new("PointLight")
	light.Color = P.LampWarm
	light.Brightness = 2.0
	light.Range = 20
	light.Shadows = false
	light.Parent = lamp
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "PurchaseSparks"
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 232, 138))
	sparks.Size = NumberSequence.new(0.32, 0)
	sparks.Lifetime = NumberRange.new(0.5, 1.1)
	sparks.Rate = 0
	sparks.Speed = NumberRange.new(4, 9)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -10, 0)
	sparks.LightEmission = 1
	sparks.Parent = lamp

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ShopPrompt"
	prompt.ActionText = "Browse"
	prompt.ObjectText = title
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = counter

	model.Parent = folder
	return { ShopId = shopId, Anchor = counter, Prompt = prompt, Sparks = sparks }, frame
end

local function decorateWorkbench(parent: Instance, frame: CFrame)
	-- Heavy iron anvil + hammer on the counter + glowing forge pot beside it
	makePart({
		Name = "AnvilBase",
		Size = Vector3.new(1.75, 0.85, 1.25),
		CFrame = frame * CFrame.new(-2.7, 4.25, -0.35),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = parent,
	})
	makePart({
		Name = "AnvilHorn",
		Size = Vector3.new(2.55, 0.52, 1.05),
		CFrame = frame * CFrame.new(-2.7, 4.82, -0.35),
		Color = Color3.fromRGB(64, 68, 80),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = parent,
	})
	makePart({
		Name = "HammerHandle",
		Size = Vector3.new(0.22, 0.22, 1.9),
		CFrame = frame * CFrame.new(0.8, 3.95, -0.3) * CFrame.Angles(0, math.rad(28), 0),
		Color = P.TimberWarm,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = parent,
	})
	makePart({
		Name = "HammerHead",
		Size = Vector3.new(0.75, 0.42, 0.42),
		CFrame = frame * CFrame.new(1.2, 4.02, -1.05) * CFrame.Angles(0, math.rad(28), 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = parent,
	})
	-- Glowing stone & iron forge coal pot at the side of the workbench deck
	makePart({
		Name = "ForgePot",
		Size = Vector3.new(1.4, 2.0, 2.0),
		CFrame = frame * CFrame.new(-3.5, 1.2, 1.45) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = parent,
	})
	local forgeCoals = makePart({
		Name = "ForgeCoals",
		Size = Vector3.new(0.45, 1.55, 1.55),
		CFrame = frame * CFrame.new(-3.5, 1.85, 1.45) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(255, 114, 34),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = parent,
	})
	local fLight = Instance.new("PointLight")
	fLight.Color = Color3.fromRGB(255, 146, 56)
	fLight.Brightness = 1.2
	fLight.Range = 11
	fLight.Shadows = false
	fLight.Parent = forgeCoals
	-- Interlocking brass gears + rolled fur coats & fuel crates on back shelves
	makePart({
		Name = "GearMain",
		Size = Vector3.new(0.32, 2.0, 2.0),
		CFrame = frame * CFrame.new(2.85, 4.75, -0.2) * CFrame.Angles(0, math.rad(90), 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = parent,
	})
	makePart({
		Name = "GearPinion",
		Size = Vector3.new(0.32, 1.25, 1.25),
		CFrame = frame * CFrame.new(3.55, 5.7, 2.8) * CFrame.Angles(0, math.rad(90), 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = parent,
	})
	for i, xShelf in { -2.4, 0, 2.4 } do
		makePart({
			Name = `FurBolt_{i}`,
			Size = Vector3.new(1.8, 0.85, 0.85),
			CFrame = frame * CFrame.new(xShelf, 4.75, 2.95),
			Color = if i == 2 then Color3.fromRGB(168, 138, 106) else Color3.fromRGB(132, 98, 72),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Shape = Enum.PartType.Cylinder,
			Parent = parent,
		})
	end
	makePart({
		Name = "ShelfCrate",
		Size = Vector3.new(1.6, 1.3, 1.1),
		CFrame = frame * CFrame.new(-2.6, 7.0, 2.95),
		Color = P.Plank,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = parent,
	})
	buildBarrelCluster(parent, frame * CFrame.new(6.8, 0, 1.2))
end

-- Each Lantern Maker style hangs as a framed brass cage lantern along the awning + back shelves.
local function decorateLanternMaker(parent: Instance, frame: CFrame)
	local styles: { Types.LanternStyleDefinition } = {}
	for _, style in Config.LanternStyles do
		table.insert(styles, style)
	end
	table.sort(styles, function(x, y)
		return x.Order < y.Order
	end)
	for i, style in styles do
		local x = -3.45 + (i - 1) * 2.3
		makePart({
			Name = "LanternCord",
			Size = Vector3.new(0.08, 1.35, 0.08),
			CFrame = frame * CFrame.new(x, 8.2, -2.05),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = parent,
		})
		BuildKit.BuildFramedLantern(
			parent,
			frame * CFrame.new(x, 6.98, -2.05),
			1.22,
			style.Color,
			true,
			0.85,
			7
		)

		-- Framed miniature lantern seated cleanly on the interior display shelf (no bare neon cube)
		BuildKit.BuildFramedLantern(
			parent,
			frame * CFrame.new(x * 0.9, 4.88, 2.95),
			1.0,
			style.Color,
			false
		)
	end
	buildWoodpile(parent, frame * CFrame.new(-7.0, 0, 1.4) * CFrame.Angles(0, math.rad(16), 0))
end

local function buildHallOfLanterns(folder: Folder): ({ TextLabel }, TextLabel)
	local position = polar(122, 34, 0.45)
	local frame = facingCenter(position)
	local model = Instance.new("Model")
	model.Name = "HallOfLanterns"

	-- Stepped stone pedestal + timber posts + snow-capped rooflet over the leaderboard
	makePart({
		Name = "BoardBase",
		Size = Vector3.new(11.4, 1.1, 2.6),
		CFrame = frame * CFrame.new(0, 0.55, 0.25),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	for _, x in { -4.8, 4.8 } do
		makePart({
			Name = "BoardLeg",
			Size = Vector3.new(0.75, 11.4, 0.75),
			CFrame = frame * CFrame.new(x, 6.2, 0.3),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			Parent = model,
		})
		makePart({
			Name = "BoardLampCap",
			Size = Vector3.new(1.15, 0.24, 1.15),
			CFrame = frame * CFrame.new(x, 12.6, 0.3),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		local bulb = makePart({
			Name = "BoardLamp",
			Size = Vector3.new(0.75, 0.9, 0.75),
			CFrame = frame * CFrame.new(x, 12.05, 0.3),
			Color = P.Gold,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Color = P.LampWarm
		light.Brightness = 1.4
		light.Range = 14
		light.Shadows = false
		light.Parent = bulb
	end

	local _, gui =
		BuildKit.BuildSignboard(model, frame * CFrame.new(0, 6.8, 0), Vector2.new(9.2, 8.2), 50)
	BuildKit.AddSignLabel(
		gui,
		"Title",
		0.03,
		0.09,
		Enum.Font.GothamBlack,
		P.Gold,
		"HALL OF LANTERNS"
	)
	BuildKit.AddSignLabel(
		gui,
		"Subtitle",
		0.12,
		0.05,
		Enum.Font.GothamMedium,
		P.Chalk,
		"MOST NIGHTS SURVIVED"
	)
	local rows: { TextLabel } = {}
	for i = 1, Config.LeaderboardSize do
		local row = BuildKit.AddSignLabel(
			gui,
			`Row_{i}`,
			0.19 + (i - 1) * 0.071,
			0.06,
			Enum.Font.GothamBold,
			P.Chalk
		)
		row.TextXAlignment = Enum.TextXAlignment.Left
		table.insert(rows, row)
	end
	local status =
		BuildKit.AddSignLabel(gui, "Status", 0.91, 0.055, Enum.Font.GothamMedium, P.Chalk)
	status.TextTransparency = 0.3
	model.Parent = folder
	return rows, status
end

-- Sculpted jagged Arctic Mountain Bowl + dense conical evergreen clusters + clean snowbanks.
local function buildScenery(folder: Folder)
	local o = origin()
	local rng = Random.new(1225)

	-- 1. Ring of true pointed snow-capped Alpine peaks surrounding the village bowl
	local mountains = Instance.new("Folder")
	mountains.Name = "ArcticPeaks"
	for i = 0, 21 do
		local deg = (i / 22) * 360 + rng:NextNumber(-5, 5)
		local eastDelta = math.abs(((deg + 180) % 360) - 180)
		local isDockPass = eastDelta < 38
		-- Keep a dramatic open snowy mountain pass behind the Sled Docks
		if isDockPass and i % 2 == 0 then
			continue
		end
		local r = rng:NextNumber(if isDockPass then 134 else 124, Config.HubHalfSize - 6)
		local a = math.rad(deg)
		local peakPos = o + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local height = if isDockPass then rng:NextNumber(34, 48) else rng:NextNumber(52, 92)
		local radius = rng:NextNumber(22, 34)
		BuildKit.BuildMountainPeak(
			mountains,
			peakPos,
			radius,
			height,
			rng:NextNumber(0, math.pi * 2)
		)

		-- Secondary shoulder peak beside tall ridges for organic alpine silhouette
		if not isDockPass and height > 66 then
			local subA = a + math.rad(rng:NextNumber(-7, 7))
			local subPos = o + Vector3.new(math.cos(subA) * (r - 10), 0, math.sin(subA) * (r - 10))
			BuildKit.BuildMountainPeak(
				mountains,
				subPos,
				radius * 0.72,
				height * 0.62,
				rng:NextNumber(0, math.pi * 2)
			)
		end
	end
	mountains.Parent = folder

	-- 2. Dense varied-height conical alpine pine clusters framing the village & mountain slopes
	local forest = Instance.new("Folder")
	forest.Name = "SquarePines"
	local placed = 0
	local attempts = 0
	while placed < 64 and attempts < 520 do
		attempts += 1
		local angle = rng:NextNumber(0, 360)
		local radius = rng:NextNumber(Config.HubPlazaRadius + 10, 108)
		local eastDelta = math.abs(((angle + 180) % 360) - 180) -- 0 = due east
		local northDelta = math.abs(((angle - 270 + 180) % 360) - 180)
		local blocksDockRoads = eastDelta < 48 and radius < 114
		local blocksWorkshop = northDelta < 28 and radius < 118
		if blocksDockRoads or blocksWorkshop then
			continue
		end
		local a = math.rad(angle)
		local pos = o + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local treeScale = rng:NextNumber(0.95, 1.75)
		BuildKit.BuildPineTree(forest, pos, treeScale, rng:NextNumber(0, math.pi * 2))
		placed += 1
	end
	forest.Parent = folder

	-- 3. Low wind-swept snowdrifts tucked beside tree bases (strictly excluding Docks & Workshop)
	local driftsPlaced = 0
	local driftTries = 0
	while driftsPlaced < 18 and driftTries < 160 do
		driftTries += 1
		local deg = rng:NextNumber(0, 360)
		local eastDelta = math.abs(((deg + 180) % 360) - 180)
		local northDelta = math.abs(((deg - 270 + 180) % 360) - 180)
		if eastDelta < 56 or northDelta < 32 then
			continue
		end
		local a = math.rad(deg)
		local size = rng:NextNumber(9, 15)
		local r = rng:NextNumber(Config.HubPlazaRadius + 6, Config.HubPlazaRadius + 28)
		makeSnowdrift(
			folder,
			o + Vector3.new(math.cos(a) * r, -0.1, math.sin(a) * r),
			Vector3.new(size * 1.35, size * 0.16, size * 0.58),
			rng:NextNumber(0, math.pi)
		)
		driftsPlaced += 1
	end
end

local HubBuilder = {}

function HubBuilder.Build(): BuiltHub
	BuildKit.ConfigureLighting()
	local existing = workspace:FindFirstChild("WorkshopSquare")
	if existing then
		existing:Destroy()
	end
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate then
		baseplate:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = "WorkshopSquare"

	buildGround(folder)
	local spawnCFrame = buildBrazierCircle(folder)
	buildWorkshopAndBeacon(folder)

	local docks: { DockRefs } = {}
	for _, def in Config.Docks do
		table.insert(docks, buildDock(folder, def))
	end

	local workbench, workbenchFrame =
		buildStall(folder, "Workbench", "TINKER'S WORKBENCH", 152, "Forge")
	decorateWorkbench(workbench.Anchor.Parent :: Instance, workbenchFrame)
	local lanternMaker, makerFrame =
		buildStall(folder, "LanternMaker", "LANTERN MAKER", 208, "Awning")
	decorateLanternMaker(lanternMaker.Anchor.Parent :: Instance, makerFrame)

	local rows, status = buildHallOfLanterns(folder)
	buildScenery(folder)

	folder.Parent = workspace
	return {
		Folder = folder,
		SpawnCFrame = spawnCFrame,
		Docks = docks,
		Stalls = { workbench, lanternMaker },
		LeaderboardRows = rows,
		LeaderboardStatus = status,
	}
end

return HubBuilder
