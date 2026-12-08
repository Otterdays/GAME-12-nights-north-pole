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

export type InspectPromptRef = {
	Prompt: ProximityPrompt,
	Message: string,
	VfxKind: Types.VfxCueKind?,
}

export type NightDialNodeRef = {
	Index: number,
	Lens: Part,
	Light: PointLight,
}

export type BuiltHub = {
	Folder: Folder,
	SpawnCFrame: CFrame,
	Docks: { DockRefs },
	Stalls: { StallRefs },
	LeaderboardRows: { TextLabel },
	LeaderboardStatus: TextLabel,
	InspectPrompts: { InspectPromptRef },
	NightDialNodes: { NightDialNodeRef },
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
	-- Extend visual snow terrain far outward beneath the outer forest belt & towering mountain rings
	local visualSpan = (half + 140) * 2
	makePart({
		Name = "SquareSnow",
		Size = Vector3.new(visualSpan, 6, visualSpan),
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
	-- Inlaid 8-point North Pole brass compass star radiating from the Warming Brazier
	for i = 0, 3 do
		local isCardinal = i % 2 == 0
		makePart({
			Name = `HearthCompassRay_{i}`,
			Size = Vector3.new(
				if isCardinal then 0.55 else 0.34,
				0.58,
				if isCardinal then 25.4 else 21.5
			),
			CFrame = CFrame.new(o + Vector3.new(0, 0.285, 0))
				* CFrame.Angles(0, math.rad(i * 45), 0),
			Color = P.Brass,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = folder,
		})
	end
	makePart({
		Name = "HearthInnerBrassRing",
		Size = Vector3.new(0.58, 12.8, 12.8),
		CFrame = CFrame.new(o + Vector3.new(0, 0.285, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = folder,
	})
	makePart({
		Name = "HearthInnerSlate",
		Size = Vector3.new(0.59, 12.1, 12.1),
		CFrame = CFrame.new(o + Vector3.new(0, 0.288, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(64, 76, 98),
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

	-- Concentric inlaid dark-slate & brass town-square promenade ring tying all radial spokes together
	makePart({
		Name = "PlazaMidRingBrass",
		Size = Vector3.new(0.49, 53.2, 53.2),
		CFrame = CFrame.new(o + Vector3.new(0, 0.245, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = folder,
	})
	makePart({
		Name = "PlazaMidRingSlate",
		Size = Vector3.new(0.505, 52.0, 52.0),
		CFrame = CFrame.new(o + Vector3.new(0, 0.248, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(92, 108, 132),
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = folder,
	})
	makePart({
		Name = "PlazaMidRingInner",
		Size = Vector3.new(0.515, 45.6, 45.6),
		CFrame = CFrame.new(o + Vector3.new(0, 0.25, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(112, 128, 152),
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = folder,
	})

	-- Segmented raised cobblestone perimeter curb blocks + snow pillows ringing the plaza edge
	for i = 0, 23 do
		local deg = i * 15
		local eastDelta = math.abs(((deg + 180) % 360) - 180)
		local northDelta = math.abs(((deg - 270 + 180) % 360) - 180)
		if eastDelta < 42 or northDelta < 12 then
			continue
		end
		local rCurb = Config.HubPlazaRadius + 0.65
		local curbPos = polar(deg, rCurb, 0.52)
		local curbCF = facingCenter(curbPos)
		makePart({
			Name = `PlazaRimStone_{i}`,
			Size = Vector3.new(9.2, 0.68, 1.35),
			CFrame = curbCF,
			Color = P.SlateDark,
			Material = Enum.Material.Cobblestone,
			CanCollide = false,
			Parent = folder,
		})
		-- Soft wind-blown snow cushions resting naturally along alternating outer plaza curbs
		if i % 2 == 0 then
			makeSnowdrift(
				folder,
				polar(deg, rCurb + 1.35, 0.35),
				Vector3.new(6.8, 0.72, 3.4),
				math.rad(deg + 90)
			)
		end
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

	-- Inlaid Brass Hearth Conduit visually linking the Center Brazier -> Great Workshop -> Sky-Beacon
	makePart({
		Name = "HearthBeaconConduit",
		Size = Vector3.new(0.75, 0.54, 54.5),
		CFrame = CFrame.new(o + Vector3.new(0, 0.27, -41.5)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = folder,
	})
	for i = 0, 5 do
		local zNode = -18.5 - i * 9.2
		makePart({
			Name = `ConduitEmberNode_{i}`,
			Size = Vector3.new(0.32, 0.58, 1.35),
			CFrame = CFrame.new(o + Vector3.new(0, 0.29, zNode)),
			Color = Color3.fromRGB(255, 178, 62),
			Material = Enum.Material.Neon,
			Transparency = 0.25,
			CanCollide = false,
			Parent = folder,
		})
	end

	-- Inlaid brass wayfinding chevrons (>>>) flush in the East Promenade pointing to Sled Docks
	for idx, xOff in { 19.5, 26.5, 33.5 } do
		for _, armSign in { -1, 1 } do
			makePart({
				Name = `EastWayfindingChevron_{idx}_{armSign}`,
				Size = Vector3.new(3.2, 0.52, 0.42),
				CFrame = CFrame.new(o + Vector3.new(xOff, 0.26, armSign * 1.15))
					* CFrame.Angles(0, math.rad(armSign * 38), 0),
				Color = P.Brass,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = folder,
			})
		end
	end
end

-- Sculpted multi-tiered snow-dusted Courtyard Planter with layered spruce boughs,
-- warm golden fairy bulbs, and a brass finial (no boxy miniature triangle).
local function buildPlanterCluster(parent: Instance, position: Vector3, yaw: number)
	local model = Instance.new("Model")
	model.Name = "PlazaPlanter"
	local rot = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	makePart({
		Name = "PlanterPlinth",
		Size = Vector3.new(0.45, 5.2, 5.2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.22, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "PlanterBasin",
		Size = Vector3.new(1.05, 4.4, 4.4),
		CFrame = CFrame.new(position + Vector3.new(0, 0.82, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "PlanterBrassRim",
		Size = Vector3.new(0.16, 4.6, 4.6),
		CFrame = CFrame.new(position + Vector3.new(0, 1.24, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "PlanterSnow",
		Size = Vector3.new(0.36, 3.9, 3.9),
		CFrame = CFrame.new(position + Vector3.new(0, 1.4, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Two rotated layered spruce tiers (8-pointed silhouette) + snow crown + 4 warm bulbs
	for tierIdx, spec in
		{
			{ Y = 1.45, W = 3.6, H = 2.4, Color = P.PineDark },
			{ Y = 2.75, W = 2.4, H = 2.1, Color = P.Pine },
		}
	do
		BuildKit.BuildPyramid(
			model,
			`PlanterBoughA_{tierIdx}`,
			position + Vector3.new(0, spec.Y, 0),
			spec.W,
			spec.H,
			spec.W,
			yaw + tierIdx * 0.4,
			spec.Color,
			Enum.Material.LeafyGrass,
			false
		)
		BuildKit.BuildPyramid(
			model,
			`PlanterBoughB_{tierIdx}`,
			position + Vector3.new(0, spec.Y + 0.08, 0),
			spec.W * 0.92,
			spec.H * 0.94,
			spec.W * 0.92,
			yaw + tierIdx * 0.4 + math.rad(45),
			P.PineMid,
			Enum.Material.LeafyGrass,
			false
		)
	end
	BuildKit.BuildPyramid(
		model,
		"PlanterCrownSnow",
		position + Vector3.new(0, 3.85, 0),
		1.55,
		1.45,
		1.55,
		yaw + 0.5,
		P.SnowCap,
		Enum.Material.Snow,
		false
	)
	for i = 0, 3 do
		local a = yaw + i * (math.pi * 0.5) + 0.3
		makePart({
			Name = `PlanterBulb_{i}`,
			Size = Vector3.new(0.32, 0.32, 0.32),
			CFrame = CFrame.new(
				position + Vector3.new(math.cos(a) * 1.35, 2.35 + (i % 2) * 0.7, math.sin(a) * 1.35)
			),
			Color = if i % 2 == 0 then P.Gold else P.Amber,
			Material = Enum.Material.Neon,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Tiny brass star finial on top
	makePart({
		Name = "PlanterFinial",
		Size = Vector3.new(0.42, 0.42, 0.42),
		CFrame = rot * CFrame.new(0, 5.42, 0) * CFrame.Angles(0, math.rad(45), math.rad(45)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	model.Parent = parent
end

-- Grand stone-and-timber Gateway Obelisk framing the East Sled-Dock Promenade entrance.
local function buildDockGatewayPillar(parent: Instance, position: Vector3, lookTarget: Vector3)
	local model = Instance.new("Model")
	model.Name = "DockGatewayPillar"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))
	makePart({
		Name = "GateBase",
		Size = Vector3.new(2.7, 1.3, 2.7),
		CFrame = cf * CFrame.new(0, 0.65, 0),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "GateShaft",
		Size = Vector3.new(2.05, 4.2, 2.05),
		CFrame = cf * CFrame.new(0, 3.2, 0),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "GateBrassBand",
		Size = Vector3.new(2.22, 0.24, 2.22),
		CFrame = cf * CFrame.new(0, 4.95, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "GateCap",
		Size = Vector3.new(2.55, 0.55, 2.55),
		CFrame = cf * CFrame.new(0, 5.5, 0),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "GateCapSnow",
		Size = Vector3.new(2.35, 0.26, 2.35),
		CFrame = cf * CFrame.new(0, 5.88, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	-- Hero brass beacon lantern perched atop the gateway pillar
	BuildKit.BuildFramedLantern(model, cf * CFrame.new(0, 6.72, 0), 1.32, P.Gold, true, 1.8, 22)
	model.Parent = parent
end

-- Cozy North Pole Expedition Mail-Post beside the spawn pad with interactive Outpost dispatch.
local function buildMailPost(
	parent: Instance,
	position: Vector3,
	lookTarget: Vector3
): InspectPromptRef
	local model = Instance.new("Model")
	model.Name = "ExpeditionMailPost"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))
	makePart({
		Name = "MailPlinth",
		Size = Vector3.new(1.5, 0.65, 1.5),
		CFrame = cf * CFrame.new(0, 0.32, 0),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "MailStand",
		Size = Vector3.new(0.45, 3.2, 0.45),
		CFrame = cf * CFrame.new(0, 2.1, 0),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	local box = makePart({
		Name = "MailBox",
		Size = Vector3.new(1.55, 1.9, 1.25),
		CFrame = cf * CFrame.new(0, 4.3, 0),
		Color = P.AwningRed,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	makePart({
		Name = "MailSlotTrim",
		Size = Vector3.new(1.1, 0.24, 0.16),
		CFrame = cf * CFrame.new(0, 4.65, -0.64),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "MailRoof",
		Size = Vector3.new(1.9, 0.32, 1.65),
		CFrame = cf * CFrame.new(0, 5.38, 0) * CFrame.Angles(math.rad(-8), 0, 0),
		Color = P.TimberDark,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "MailSnow",
		Size = Vector3.new(1.85, 0.28, 1.6),
		CFrame = cf * CFrame.new(0, 5.64, 0) * CFrame.Angles(math.rad(-8), 0, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.BuildFramedLantern(model, cf * CFrame.new(0.95, 4.65, -0.45), 0.62, P.Gold, false)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MailPostPrompt"
	prompt.ActionText = "Read Dispatch"
	prompt.ObjectText = "North Pole Mail-Post"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = box

	model.Parent = parent
	return {
		Prompt = prompt,
		Message = "Last Outpost dispatch: 'The blizzard grew teeth after Night 3. Stock extra coal before dusk.'",
	}
end

-- Iconic handcrafted North Pole Milestone Post: painted crimson-and-cream barber-stripe timber
-- shaft in a carved snow-dusted stone plinth crowned by a rotating brass North Pole globe.
local function buildNorthPoleMarker(
	parent: Instance,
	position: Vector3,
	lookTarget: Vector3
): InspectPromptRef
	local model = Instance.new("Model")
	model.Name = "NorthPoleMarker"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))

	-- Octagonal stepped stone plinth + brass collar
	makePart({
		Name = "PoleBase",
		Size = Vector3.new(0.65, 3.6, 3.6),
		CFrame = CFrame.new(position + Vector3.new(0, 0.32, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "PolePlinth",
		Size = Vector3.new(1.15, 2.4, 2.4),
		CFrame = CFrame.new(position + Vector3.new(0, 1.1, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "PoleSnowCollar",
		Size = Vector3.new(0.28, 2.55, 2.55),
		CFrame = CFrame.new(position + Vector3.new(0, 1.72, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Classic painted matte crimson-and-cream striped pole shaft (6 stacked bands)
	local poleAnchor: BasePart? = nil
	for i = 0, 5 do
		local seg = makePart({
			Name = `PoleBand_{i}`,
			Size = Vector3.new(1.02, 0.72, 0.72),
			CFrame = CFrame.new(position + Vector3.new(0, 2.25 + i * 1.0, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = if i % 2 == 0 then P.AwningRed else P.Chalk,
			Material = Enum.Material.Wood,
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
		if i == 2 then
			poleAnchor = seg
		end
	end
	makePart({
		Name = "PoleTopCollar",
		Size = Vector3.new(0.35, 1.15, 1.15),
		CFrame = CFrame.new(position + Vector3.new(0, 7.9, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Gleaming brass North Pole globe + equatorial brass ring (gently spun on client!)
	local globe = makePart({
		Name = "NorthPoleGlobe",
		Size = Vector3.new(1.55, 1.55, 1.55),
		CFrame = cf * CFrame.new(0, 8.95, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	globe:SetAttribute("SpinSpeed", 0.55)
	makePart({
		Name = "PoleGlobeBand",
		Size = Vector3.new(0.18, 1.92, 1.92),
		CFrame = cf * CFrame.new(0, 8.95, 0) * CFrame.Angles(math.rad(22), 0, math.rad(90)),
		Color = P.Gold,
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Small warm brass plaque & hanging side lantern illuminating the stripes
	BuildKit.BuildFramedLantern(model, cf * CFrame.new(0.88, 6.95, 0), 0.72, P.Gold, true, 1.2, 14)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "NorthPolePrompt"
	prompt.ActionText = "Inspect"
	prompt.ObjectText = "90° N — The North Pole"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = poleAnchor :: BasePart

	model.Parent = parent
	return {
		Prompt = prompt,
		Message = "90° 00' N — The True North Pole. Every compass needle in the Square still pulls toward the Outpost.",
	}
end

-- Weathered vintage North Pole Supply Sleigh parked in the NW alcove piled with wrapped
-- parcels, bundled pine logs, and a warm bow lantern for instant holiday village storytelling.
local function buildSupplySleigh(parent: Instance, baseCF: CFrame)
	local model = Instance.new("Model")
	model.Name = "ParkedSupplySleigh"
	BuildKit.BuildSled(model, baseCF, false)
	-- Stacked holiday parcels (matte holiday fabrics + brass ribbon, zero red neon!)
	local parcels = {
		{
			Off = CFrame.new(-0.55, 2.25, -0.35) * CFrame.Angles(0, math.rad(14), 0),
			Size = Vector3.new(1.35, 1.15, 1.35),
			Color = P.AwningRed,
		},
		{
			Off = CFrame.new(0.65, 2.15, -0.65) * CFrame.Angles(0, math.rad(-18), 0),
			Size = Vector3.new(1.15, 0.95, 1.15),
			Color = P.Pine,
		},
		{
			Off = CFrame.new(-0.1, 3.18, -0.45) * CFrame.Angles(0, math.rad(28), 0),
			Size = Vector3.new(0.95, 0.85, 0.95),
			Color = Color3.fromRGB(168, 126, 62),
		},
	}
	for idx, spec in parcels do
		makePart({
			Name = `SleighParcel_{idx}`,
			Size = spec.Size,
			CFrame = baseCF * spec.Off,
			Color = spec.Color,
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = `SleighRibbon_{idx}`,
			Size = Vector3.new(spec.Size.X + 0.06, spec.Size.Y + 0.06, 0.2),
			CFrame = baseCF * spec.Off,
			Color = P.Gold,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	model.Parent = parent
end

-- Cozy Frozen Alpine Wishing Well balancing the NE plaza alcove between Workshop and Lone Sled
-- (stone well wall, frozen turquoise ice water, timber posts, snow-capped rooflet, brass lantern).
local function buildFrozenWishingWell(
	parent: Instance,
	position: Vector3,
	lookTarget: Vector3
): InspectPromptRef
	local model = Instance.new("Model")
	model.Name = "FrozenWishingWell"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))

	makePart({
		Name = "WellBase",
		Size = Vector3.new(0.55, 6.2, 6.2),
		CFrame = CFrame.new(position + Vector3.new(0, 0.28, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	local wellWall = makePart({
		Name = "WellWall",
		Size = Vector3.new(2.35, 5.1, 5.1),
		CFrame = CFrame.new(position + Vector3.new(0, 1.45, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "WellRim",
		Size = Vector3.new(0.38, 5.55, 5.55),
		CFrame = CFrame.new(position + Vector3.new(0, 2.65, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "WellIce",
		Size = Vector3.new(0.25, 4.35, 4.35),
		CFrame = CFrame.new(position + Vector3.new(0, 2.52, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(132, 188, 224),
		Material = Enum.Material.Ice,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Twin timber roof posts + cross-roller + hanging brass bucket
	for _, x in { -2.25, 2.25 } do
		makePart({
			Name = "WellPost",
			Size = Vector3.new(0.48, 5.4, 0.48),
			CFrame = cf * CFrame.new(x, 5.1, 0),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			Parent = model,
		})
	end
	makePart({
		Name = "WellAxle",
		Size = Vector3.new(4.6, 0.34, 0.34),
		CFrame = cf * CFrame.new(0, 5.3, 0),
		Color = P.TimberWarm,
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "WellRope",
		Size = Vector3.new(0.1, 1.5, 0.1),
		CFrame = cf * CFrame.new(0, 4.45, 0),
		Color = P.Plank,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "WellBucket",
		Size = Vector3.new(0.85, 0.92, 0.92),
		CFrame = cf * CFrame.new(0, 3.55, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Pitched snow-capped miniature gable roof + brass finial + warm hanging well lantern
	for _, side in { -1, 1 } do
		local slopeCF = cf
			* CFrame.new(0, 8.2, side * 1.45)
			* CFrame.Angles(side * math.rad(28), 0, 0)
		makePart({
			Name = "WellRoof",
			Size = Vector3.new(6.2, 0.38, 3.5),
			CFrame = slopeCF,
			Color = P.TimberDark,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "WellRoofSnow",
			Size = Vector3.new(6.35, 0.34, 3.6),
			CFrame = slopeCF * CFrame.new(0, 0.34, 0),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
	end
	BuildKit.BuildFramedLantern(
		model,
		cf * CFrame.new(0, 6.85, -1.65),
		0.78,
		P.Gold,
		true,
		1.25,
		16
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "WishingWellPrompt"
	prompt.ActionText = "Make a Wish"
	prompt.ObjectText = "Frozen Wishing Well"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = wellWall

	model.Parent = parent
	return {
		Prompt = prompt,
		Message = "You toss a silent wish onto the frosted ice. Somewhere beyond the ridge, a sleigh bell echoes.",
		VfxKind = "LootCollected",
	}
end

-- Crafted stone-rimmed lantern bollard with warm brass lantern cap.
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
	BuildKit.BuildFramedLantern(model, rot * CFrame.new(0, 3.05, 0), 0.95, P.Gold, true, 1.0, 14)
	model.Parent = parent
end

-- Inlaid dark-slate & brass Compass Rose medallion grounding the player spawn pad.
local function buildSpawnMedallion(parent: Instance, spawnPos: Vector3, lookTarget: Vector3)
	local model = Instance.new("Model")
	model.Name = "SpawnCompassRose"
	local flatLook = Vector3.new(lookTarget.X, spawnPos.Y, lookTarget.Z)
	local cf = CFrame.lookAt(
		Vector3.new(spawnPos.X, 0.49, spawnPos.Z),
		Vector3.new(flatLook.X, 0.49, flatLook.Z)
	)

	makePart({
		Name = "MedallionOuter",
		Size = Vector3.new(0.12, 10.6, 10.6),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "MedallionSlate",
		Size = Vector3.new(0.15, 9.7, 9.7),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(58, 70, 92),
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "MedallionInnerRing",
		Size = Vector3.new(0.17, 4.4, 4.4),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "MedallionCore",
		Size = Vector3.new(0.19, 3.6, 3.6),
		CFrame = cf * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Four brass cardinal compass rays inlaid flush in the medallion
	for i = 0, 3 do
		local rayYaw = i * math.rad(90)
		makePart({
			Name = `CompassRay_{i}`,
			Size = Vector3.new(0.42, 0.18, 9.0),
			CFrame = cf * CFrame.Angles(0, rayYaw, 0),
			Color = P.Brass,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	model.Parent = parent
end

-- Cozy lantern-draped Village Spruce tucked in the SE plaza alcove (warm gold bulbs + brass star,
-- zero red neon) giving Workshop Square unmistakable holiday folklore warmth.
local function buildVillageTree(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "VillageSpruce"

	-- Circular stone planter base + brass trim band
	makePart({
		Name = "TreePlanter",
		Size = Vector3.new(1.5, 9.6, 9.6),
		CFrame = CFrame.new(position + Vector3.new(0, 0.75, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "TreePlanterSnow",
		Size = Vector3.new(0.4, 8.6, 8.6),
		CFrame = CFrame.new(position + Vector3.new(0, 1.55, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})

	-- Tall layered spruce seated cleanly inside the planter
	BuildKit.BuildPineTree(model, position + Vector3.new(0, 1.0, 0), 1.12, math.rad(22))

	-- Spiral of warm golden fairy bulbs around the spruce boughs
	for i = 0, 15 do
		local t = i / 15
		local angle = t * math.pi * 5.5
		local y = 6.5 + t * 12.2
		local r = (1 - t) * 4.9 + 0.8
		makePart({
			Name = `TreeBulb_{i}`,
			Size = Vector3.new(0.44, 0.44, 0.44),
			CFrame = CFrame.new(
				position + Vector3.new(math.cos(angle) * r, y, math.sin(angle) * r)
			),
			Color = if i % 2 == 0 then P.Gold else P.Amber,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Shape = Enum.PartType.Ball,
			Parent = model,
		})
	end

	-- Brass North Star finial crowning the village spruce
	local starPos = position + Vector3.new(0, 21.0, 0)
	for _, rot in { CFrame.Angles(0, 0, 0), CFrame.Angles(0, math.rad(45), math.rad(45)) } do
		makePart({
			Name = "TreeStar",
			Size = Vector3.new(1.4, 1.4, 1.4),
			CFrame = CFrame.new(starPos) * rot,
			Color = P.Gold,
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		})
	end
	local starLight = Instance.new("PointLight")
	starLight.Color = P.LampWarm
	starLight.Brightness = 1.6
	starLight.Range = 22
	starLight.Shadows = false
	starLight.Parent = model:FindFirstChild("TreeStar") :: BasePart

	model.Parent = parent
end

-- Charming weathered North Pole Snowman holding a tiny brass lantern beside the plaza court.
local function buildSnowman(
	parent: Instance,
	position: Vector3,
	lookTarget: Vector3
): InspectPromptRef
	local model = Instance.new("Model")
	model.Name = "ScoutSnowman"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))

	local bottom = makePart({
		Name = "SnowBase",
		Size = Vector3.new(3.1, 2.8, 3.1),
		CFrame = cf * CFrame.new(0, 1.3, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	makePart({
		Name = "SnowTorso",
		Size = Vector3.new(2.25, 2.1, 2.25),
		CFrame = cf * CFrame.new(0, 3.15, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "SnowHead",
		Size = Vector3.new(1.55, 1.5, 1.55),
		CFrame = cf * CFrame.new(0, 4.65, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	-- Knit crimson wool scarf (matte Fabric, never Neon)
	makePart({
		Name = "ScarfRing",
		Size = Vector3.new(0.42, 1.65, 1.65),
		CFrame = cf * CFrame.new(0, 3.98, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.AwningRed,
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "ScarfTail",
		Size = Vector3.new(0.45, 1.3, 0.22),
		CFrame = cf
			* CFrame.new(0.55, 3.35, -0.78)
			* CFrame.Angles(math.rad(-14), 0, math.rad(-10)),
		Color = P.AwningRed,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	-- Coal eyes, buttons, and carrot nose
	for _, xEye in { -0.32, 0.32 } do
		makePart({
			Name = "CoalEye",
			Size = Vector3.new(0.22, 0.22, 0.22),
			CFrame = cf * CFrame.new(xEye, 4.82, -0.7),
			Color = P.Iron,
			Material = Enum.Material.Slate,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end
	for _, yBtn in { 2.8, 3.35 } do
		makePart({
			Name = "CoalButton",
			Size = Vector3.new(0.24, 0.24, 0.24),
			CFrame = cf * CFrame.new(0, yBtn, -1.08),
			Color = P.Iron,
			Material = Enum.Material.Slate,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "CarrotNose",
		Size = Vector3.new(0.22, 0.22, 0.72),
		CFrame = cf * CFrame.new(0, 4.62, -0.98),
		Color = Color3.fromRGB(224, 114, 38),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})
	-- Jaunty dark slate top hat with brass hatband
	makePart({
		Name = "HatBrim",
		Size = Vector3.new(0.18, 1.85, 1.85),
		CFrame = cf * CFrame.new(0, 5.38, 0) * CFrame.Angles(math.rad(-6), 0, math.rad(96)),
		Color = P.Iron,
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "HatCrown",
		Size = Vector3.new(1.05, 1.15, 1.15),
		CFrame = cf * CFrame.new(-0.04, 5.9, 0) * CFrame.Angles(math.rad(-6), 0, math.rad(96)),
		Color = P.Iron,
		Material = Enum.Material.Fabric,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Stick arms + miniature brass lantern held in right hand
	makePart({
		Name = "ArmLeft",
		Size = Vector3.new(1.9, 0.16, 0.16),
		CFrame = cf * CFrame.new(-1.55, 3.45, -0.1) * CFrame.Angles(0, math.rad(-14), math.rad(18)),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "ArmRight",
		Size = Vector3.new(1.9, 0.16, 0.16),
		CFrame = cf * CFrame.new(1.55, 3.45, -0.2) * CFrame.Angles(0, math.rad(16), math.rad(-12)),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.BuildFramedLantern(
		model,
		cf * CFrame.new(2.35, 2.75, -0.45),
		0.72,
		P.Gold,
		true,
		0.85,
		10
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "SnowmanPrompt"
	prompt.ActionText = "Inspect"
	prompt.ObjectText = "Scout Snowman"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = bottom

	model.Parent = parent
	return {
		Prompt = prompt,
		Message = "Built by the last watch before the blizzard hit. Its brass lantern never went out.",
	}
end

-- Wrought-iron campfire tripod + hanging steaming brass cocoa kettle suspended over the Brazier.
local function buildBrazierKettleRig(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "BrazierKettleRig"
	local apex = center + Vector3.new(0, 7.6, 0)
	for i = 0, 2 do
		local a = math.rad(i * 120 + 30)
		local foot = center + Vector3.new(math.cos(a) * 3.35, 1.85, math.sin(a) * 3.35)
		local len = (apex - foot).Magnitude
		makePart({
			Name = `TripodLeg_{i}`,
			Size = Vector3.new(0.22, 0.22, len),
			CFrame = CFrame.lookAt((foot + apex) * 0.5, apex),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "TripodRing",
		Size = Vector3.new(0.45, 0.55, 0.55),
		CFrame = CFrame.new(apex),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "KettleChain",
		Size = Vector3.new(0.12, 2.05, 0.12),
		CFrame = CFrame.new(apex - Vector3.new(0, 1.1, 0)),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	local kettle = makePart({
		Name = "CocoaKettle",
		Size = Vector3.new(1.75, 1.48, 1.75),
		CFrame = CFrame.new(apex - Vector3.new(0, 2.65, 0)),
		Color = Color3.fromRGB(48, 42, 44),
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "KettleRim",
		Size = Vector3.new(0.22, 1.48, 1.48),
		CFrame = CFrame.new(apex - Vector3.new(0, 2.0, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "KettleSteam"
	steam.Color = ColorSequence.new(Color3.fromRGB(232, 240, 250))
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(1, 1.35),
	})
	steam.Lifetime = NumberRange.new(1.4, 2.2)
	steam.Rate = 5
	steam.Speed = NumberRange.new(1.2, 2.4)
	steam.SpreadAngle = Vector2.new(12, 12)
	steam.Parent = kettle
	model.Parent = parent
end

-- Cozy stump side-table with a steaming brass cocoa mug beside a Hearth Court bench.
local function buildCocoaStump(parent: Instance, position: Vector3)
	local model = Instance.new("Model")
	model.Name = "CocoaStump"
	makePart({
		Name = "Stump",
		Size = Vector3.new(1.65, 1.35, 1.35),
		CFrame = CFrame.new(position + Vector3.new(0, 0.82, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	local mug = makePart({
		Name = "BrassMug",
		Size = Vector3.new(0.55, 0.44, 0.44),
		CFrame = CFrame.new(position + Vector3.new(0.12, 1.92, -0.08))
			* CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	local steam = Instance.new("ParticleEmitter")
	steam.Color = ColorSequence.new(Color3.fromRGB(238, 244, 255))
	steam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.7),
		NumberSequenceKeypoint.new(1, 1),
	})
	steam.Size = NumberSequence.new(0.16, 0.55)
	steam.Lifetime = NumberRange.new(0.9, 1.5)
	steam.Rate = 3
	steam.Speed = NumberRange.new(0.7, 1.4)
	steam.Parent = mug
	model.Parent = parent
end

-- Chopping stump with embedded iron camp hatchet & split kindling beside the Brazier.
local function buildChoppingStump(parent: Instance, position: Vector3, yaw: number)
	local model = Instance.new("Model")
	model.Name = "ChoppingStump"
	local rot = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
	makePart({
		Name = "BlockStump",
		Size = Vector3.new(1.9, 1.85, 1.85),
		CFrame = rot * CFrame.new(0, 0.95, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Timber,
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "HatchetBlade",
		Size = Vector3.new(0.14, 0.65, 0.82),
		CFrame = rot * CFrame.new(0.15, 2.08, 0) * CFrame.Angles(math.rad(-22), 0, 0),
		Color = Color3.fromRGB(110, 120, 136),
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "HatchetHandle",
		Size = Vector3.new(0.18, 0.22, 1.95),
		CFrame = rot * CFrame.new(0.15, 2.68, 0.72) * CFrame.Angles(math.rad(36), 0, 0),
		Color = P.TimberWarm,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	for i, off in { Vector3.new(-1.25, 0.26, 0.45), Vector3.new(-1.05, 0.26, -0.38) } do
		makePart({
			Name = `Kindling_{i}`,
			Size = Vector3.new(1.35, 0.44, 0.44),
			CFrame = rot * CFrame.new(off) * CFrame.Angles(0, math.rad(i * 35), 0),
			Color = P.BoardWood,
			Material = Enum.Material.Wood,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = model,
		})
	end
	model.Parent = parent
end

-- Refined wrought-iron & stone Victorian/Alpine courtyard lamppost framing the central
-- Hearth Court gracefully without thick timber posts slicing across the spawn sightline.
local function buildHearthCornerPillar(
	parent: Instance,
	position: Vector3,
	lookTarget: Vector3
): Vector3
	local model = Instance.new("Model")
	model.Name = "HearthCornerPillar"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))
	makePart({
		Name = "PillarPlinth",
		Size = Vector3.new(1.55, 1.15, 1.55),
		CFrame = cf * CFrame.new(0, 0.58, 0),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "PillarCollar",
		Size = Vector3.new(0.95, 0.72, 0.95),
		CFrame = cf * CFrame.new(0, 1.48, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "PillarPost",
		Size = Vector3.new(6.9, 0.36, 0.36),
		CFrame = cf * CFrame.new(0, 5.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	makePart({
		Name = "PillarBrassRing",
		Size = Vector3.new(0.24, 0.52, 0.52),
		CFrame = cf * CFrame.new(0, 8.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "PillarFinial",
		Size = Vector3.new(0.42, 0.72, 0.42),
		CFrame = cf * CFrame.new(0, 8.85, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "PillarArm",
		Size = Vector3.new(0.18, 0.18, 1.65),
		CFrame = cf * CFrame.new(0, 8.15, -0.78),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "PillarBrace",
		Size = Vector3.new(0.14, 0.14, 1.25),
		CFrame = cf * CFrame.new(0, 7.65, -0.48) * CFrame.Angles(math.rad(42), 0, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.BuildFramedLantern(model, cf * CFrame.new(0, 7.12, -1.48), 1.0, P.Gold, true, 1.65, 22)
	-- Miniature evergreen holiday wreath & brass bell hanging cleanly beneath the iron scroll bracket
	local wrCenter = cf * CFrame.new(0, 5.45, -0.34)
	for i = 0, 5 do
		local a = (i / 6) * math.pi * 2
		makePart({
			Name = `PostWreath_{i}`,
			Size = Vector3.new(0.46, 0.46, 0.28),
			CFrame = wrCenter * CFrame.new(math.cos(a) * 0.58, math.sin(a) * 0.58, 0),
			Color = if i % 2 == 0 then P.PineDark else P.Pine,
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "PostWreathBell",
		Size = Vector3.new(0.32, 0.36, 0.32),
		CFrame = wrCenter * CFrame.new(0, -0.05, -0.08),
		Color = P.Gold,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	model.Parent = parent
	return position + Vector3.new(0, 8.45, 0)
end

-- The 12-Night Hearth Dial: twelve miniature carved brass-and-slate Night Pedestal Lenses
-- ringing the central Brazier like a 12-hour clock (Night 1 kindled as the First Spark;
-- Nights 1..N ignite dynamically in gold as scouts survive deeper Nights at the Outpost!).
local function buildTwelveNightDial(parent: Instance, center: Vector3): { NightDialNodeRef }
	local model = Instance.new("Model")
	model.Name = "TwelveNightDial"
	local nodes: { NightDialNodeRef } = {}
	local dialR = 4.95
	for i = 1, Config.MaxNights do
		-- Clockwise starting due North (12 o'clock pointing straight at the Beacon!)
		local angle = math.rad(-90 + (i - 1) * (360 / Config.MaxNights))
		local pos = center + Vector3.new(math.cos(angle) * dialR, 0, math.sin(angle) * dialR)
		local isQuarter = (i - 1) % 3 == 0
		local pedH = if isQuarter then 0.92 else 0.72
		makePart({
			Name = `NightPedestal_{i}`,
			Size = Vector3.new(pedH, 0.72, 0.72),
			CFrame = CFrame.new(pos + Vector3.new(0, pedH * 0.5, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = P.SlateDark,
			Material = Enum.Material.Cobblestone,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = `NightCollar_{i}`,
			Size = Vector3.new(0.14, 0.82, 0.82),
			CFrame = CFrame.new(pos + Vector3.new(0, pedH + 0.05, 0))
				* CFrame.Angles(0, 0, math.rad(90)),
			Color = P.Brass,
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = model,
		})
		local litByDefault = i == 1
		local lens = makePart({
			Name = `NightLens_{i}`,
			Size = Vector3.new(0.46, 0.54, 0.46),
			CFrame = CFrame.new(pos + Vector3.new(0, pedH + 0.36, 0)),
			Color = if litByDefault then P.Gold else Color3.fromRGB(48, 66, 94),
			Material = if litByDefault then Enum.Material.Neon else Enum.Material.Glass,
			Transparency = if litByDefault then 0 else 0.35,
			Shape = Enum.PartType.Ball,
			CanCollide = false,
			Parent = model,
		})
		local light = Instance.new("PointLight")
		light.Name = `NightDialLight_{i}`
		light.Color = P.LampWarm
		light.Brightness = if litByDefault then 0.75 else 0
		light.Range = 7
		light.Shadows = false
		light.Enabled = litByDefault
		light.Parent = lens
		table.insert(nodes, { Index = i, Lens = lens, Light = light })
	end
	model.Parent = parent
	return nodes
end

-- Expedition War Table & 3D Relief Map positioned on the North rim of the Hearth Court,
-- visually explaining the 12-Nights Rescue Mission (Board Sled -> Keep Hearth Lit -> Relight Beacon).
local function buildExpeditionMapTable(
	parent: Instance,
	position: Vector3,
	lookTarget: Vector3
): InspectPromptRef
	local model = Instance.new("Model")
	model.Name = "ExpeditionMapTable"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))

	-- Stone plinth base + dark-timber X-frame legs + brass-trimmed angled tabletop
	makePart({
		Name = "TableBase",
		Size = Vector3.new(5.8, 0.45, 3.6),
		CFrame = cf * CFrame.new(0, 0.22, 0),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	for _, lx in { -2.2, 2.2 } do
		for _, lz in { -1.1, 1.1 } do
			makePart({
				Name = "TableLeg",
				Size = Vector3.new(0.38, 2.8, 0.38),
				CFrame = cf * CFrame.new(lx, 1.7, lz),
				Color = P.TimberDark,
				Material = Enum.Material.Wood,
				Parent = model,
			})
		end
	end
	local deck = makePart({
		Name = "TableTop",
		Size = Vector3.new(5.8, 0.38, 3.6),
		CFrame = cf * CFrame.new(0, 3.2, 0) * CFrame.Angles(math.rad(-10), 0, 0),
		Color = P.Timber,
		Material = Enum.Material.WoodPlanks,
		Parent = model,
	})
	makePart({
		Name = "TableBrassEdge",
		Size = Vector3.new(5.96, 0.22, 3.76),
		CFrame = deck.CFrame * CFrame.new(0, -0.04, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	-- Parchment map sheet + 3D miniature Outpost Relief Diorama (risk rings + glowing Hearth pin!)
	makePart({
		Name = "MapParchment",
		Size = Vector3.new(4.9, 0.08, 2.85),
		CFrame = deck.CFrame * CFrame.new(0, 0.22, 0),
		Color = Color3.fromRGB(224, 210, 178),
		Material = Enum.Material.SmoothPlastic,
		CanCollide = false,
		Parent = model,
	})
	for idx, rDia in { 2.35, 1.45 } do
		makePart({
			Name = `MapRiskRing_{idx}`,
			Size = Vector3.new(0.06, rDia, rDia),
			CFrame = deck.CFrame * CFrame.new(-0.35, 0.26, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = if idx == 1 then Color3.fromRGB(72, 112, 152) else P.Brass,
			Material = Enum.Material.Metal,
			Shape = Enum.PartType.Cylinder,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Tiny miniature Outpost Cabin & glowing Hearth pin right in the center of the relief map
	makePart({
		Name = "MiniOutpostPin",
		Size = Vector3.new(0.42, 0.42, 0.42),
		CFrame = deck.CFrame * CFrame.new(-0.35, 0.46, 0),
		Color = P.Amber,
		Material = Enum.Material.Neon,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = model,
	})
	-- Tiny miniature snow peaks ringing the parchment map
	for idx, off in
		{
			Vector3.new(-1.65, 0.26, -0.75),
			Vector3.new(0.95, 0.26, -0.82),
			Vector3.new(-1.55, 0.26, 0.78),
		}
	do
		BuildKit.BuildPyramid(
			model,
			`MiniPeak_{idx}`,
			(deck.CFrame * CFrame.new(off)).Position,
			0.55,
			0.48,
			0.55,
			idx * 0.7,
			P.Slate,
			Enum.Material.Slate,
			false
		)
	end
	-- Brass reading lamp perched on the right corner illuminating the expedition map
	BuildKit.BuildFramedLantern(
		model,
		deck.CFrame * CFrame.new(2.15, 0.92, -0.95),
		0.68,
		P.Gold,
		true,
		1.25,
		12
	)
	-- Front diegetic brass-framed mission plaque facing Spawn
	local _, missionGui =
		BuildKit.BuildSignboard(model, cf * CFrame.new(0, 1.95, -1.55), Vector2.new(4.6, 1.75), 55)
	BuildKit.AddSignLabel(
		missionGui,
		"Header",
		0.08,
		0.36,
		Enum.Font.GothamBlack,
		P.Gold,
		"THE 12 NIGHTS — RESCUE SANTA"
	)
	BuildKit.AddSignLabel(
		missionGui,
		"Step1",
		0.48,
		0.22,
		Enum.Font.GothamBold,
		P.Chalk,
		"BOARD EAST SLED DOCKS  •  FEED THE OUTPOST HEARTH"
	)
	BuildKit.AddSignLabel(
		missionGui,
		"Step2",
		0.72,
		0.22,
		Enum.Font.GothamMedium,
		P.Amber,
		"SURVIVE NIGHT 12 TO RE-IGNITE THE SKY-BEACON"
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "MissionMapPrompt"
	prompt.ActionText = "Study Expedition Map"
	prompt.ObjectText = "12-Night Rescue Plan"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = deck

	model.Parent = parent
	return {
		Prompt = prompt,
		Message = "Mission: Ride an East Sled Dock to the Outpost, survive 12 Blizzard Nights, and re-ignite the Sky-Beacon to bring Santa home.",
	}
end

-- Vintage wooden Scout Ski & Snowshoe Rack beside the East promenade approach.
local function buildSkiRack(parent: Instance, position: Vector3, lookTarget: Vector3)
	local model = Instance.new("Model")
	model.Name = "ScoutSkiRack"
	local cf = CFrame.lookAt(position, Vector3.new(lookTarget.X, position.Y, lookTarget.Z))
	makePart({
		Name = "RackBase",
		Size = Vector3.new(3.8, 0.35, 1.6),
		CFrame = cf * CFrame.new(0, 0.18, 0),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	for _, x in { -1.65, 1.65 } do
		makePart({
			Name = "RackUpright",
			Size = Vector3.new(0.26, 3.6, 0.26),
			CFrame = cf * CFrame.new(x, 1.95, 0.25),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "RackCrossbar",
		Size = Vector3.new(3.6, 0.24, 0.28),
		CFrame = cf * CFrame.new(0, 3.3, 0.25),
		Color = P.TimberWarm,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	-- Two pairs of vintage wooden skis leaning upright against the rack
	for idx, xSki in { -1.0, -0.58, 0.48, 0.9 } do
		makePart({
			Name = `VintageSki_{idx}`,
			Size = Vector3.new(0.28, 4.9, 0.1),
			CFrame = cf * CFrame.new(xSki, 2.55, -0.18) * CFrame.Angles(math.rad(-10), 0, 0),
			Color = if idx <= 2 then P.AwningRed else P.TimberWarm,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = `SkiTip_{idx}`,
			Size = Vector3.new(0.28, 0.65, 0.12),
			CFrame = cf * CFrame.new(xSki, 5.15, -0.72) * CFrame.Angles(math.rad(18), 0, 0),
			Color = P.Brass,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	model.Parent = parent
end

local function buildBrazierCircle(
	folder: Folder
): (CFrame, { InspectPromptRef }, { NightDialNodeRef })
	local o = origin()
	local inspectPrompts: { InspectPromptRef } = {}

	local brazierCore = BuildKit.BuildFirePit(folder, o + Vector3.new(0, 0.45, 0), 3.4)
	buildBrazierKettleRig(folder, o + Vector3.new(0, 0.45, 0))
	local nightDialNodes = buildTwelveNightDial(folder, o + Vector3.new(0, 0.45, 0))
	local warmPrompt = Instance.new("ProximityPrompt")
	warmPrompt.Name = "WarmHandsPrompt"
	warmPrompt.ActionText = "Warm Hands"
	warmPrompt.ObjectText = "Outpost Brazier"
	warmPrompt.HoldDuration = 0
	warmPrompt.MaxActivationDistance = 10
	warmPrompt.RequiresLineOfSight = false
	warmPrompt.Parent = brazierCore
	table.insert(inspectPrompts, {
		Prompt = warmPrompt,
		Message = "You warm your gloves over the crackling pine coals. The kettle hums softly.",
		VfxKind = "HearthFed",
	})

	for idx, deg in { 45, 135, 225, 315 } do
		local a = math.rad(deg)
		local center = o + Vector3.new(math.cos(a) * 9.0, 0.45, math.sin(a) * 9.0)
		local yaw = math.atan2(-math.cos(a), -math.sin(a))
		BuildKit.BuildLogBench(folder, center, yaw, o, true)
		-- Cozy folded wool blanket throw draped casually over one side of each bench
		local benchCF = CFrame.new(center) * CFrame.Angles(0, yaw, 0)
		local blanketSide = if idx % 2 == 0 then 1.65 else -1.65
		makePart({
			Name = `BenchBlanket_{idx}`,
			Size = Vector3.new(1.75, 0.16, 1.8),
			CFrame = benchCF * CFrame.new(blanketSide, 1.64, 0),
			Color = if idx % 2 == 0 then P.AwningRed else Color3.fromRGB(48, 86, 68),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = folder,
		})
		makePart({
			Name = `BenchBlanketDrop_{idx}`,
			Size = Vector3.new(1.75, 0.52, 0.14),
			CFrame = benchCF * CFrame.new(blanketSide, 1.38, 0.86),
			Color = if idx % 2 == 0 then P.AwningRed else Color3.fromRGB(48, 86, 68),
			Material = Enum.Material.Fabric,
			CanCollide = false,
			Parent = folder,
		})
	end

	-- Cozy hearthside props: steaming cocoa stumps + chopping block with hatchet
	buildCocoaStump(folder, polar(28, 9.6, 0.45))
	buildCocoaStump(folder, polar(208, 9.6, 0.45))
	buildChoppingStump(folder, polar(70, 6.8, 0.45), math.rad(28))

	-- Four sculpted Hearth Court corner curbs + lantern pillars + evergreen curb garlands
	local courtPillarTops: { Vector3 } = {}
	for _, deg in { 45, 135, 225, 315 } do
		local curbPos = polar(deg, 13.7, 0.72)
		local curbCF = facingCenter(curbPos)
		makePart({
			Name = "HearthCurb",
			Size = Vector3.new(6.8, 0.56, 0.95),
			CFrame = curbCF,
			Color = P.SlateDark,
			Material = Enum.Material.Cobblestone,
			CanCollide = false,
			Parent = folder,
		})
		for _, sx in { -3.2, 3.2 } do
			makePart({
				Name = "HearthCurbFinial",
				Size = Vector3.new(0.45, 0.45, 0.45),
				CFrame = curbCF * CFrame.new(sx, 0.45, 0),
				Color = P.Brass,
				Material = Enum.Material.Metal,
				Shape = Enum.PartType.Ball,
				CanCollide = false,
				Parent = folder,
			})
		end
		BuildKit.BuildGarlandSpan(
			folder,
			(curbCF * CFrame.new(-3.0, 0.42, 0)).Position,
			(curbCF * CFrame.new(3.0, 0.42, 0)).Position,
			0.12,
			4
		)
		local pillarTop = buildHearthCornerPillar(folder, polar(deg, 15.0, 0.45), o)
		table.insert(courtPillarTops, pillarTop)
	end

	-- Foreground & midground cozy village dressing (signpost beside Spawn, clear of Docks cone)
	table.insert(
		inspectPrompts,
		buildExpeditionMapTable(folder, o + Vector3.new(0, 0.45, -15.4), o)
	)
	buildSkiRack(folder, polar(338, 17.5, 0.45), o)
	buildDirectionalSignpost(folder, o + Vector3.new(10.5, 0.45, 22.5))
	table.insert(inspectPrompts, buildMailPost(folder, o + Vector3.new(-17.8, 0.45, 16.5), o))
	table.insert(
		inspectPrompts,
		buildNorthPoleMarker(folder, o + Vector3.new(-11.2, 0.45, -17.5), o)
	)
	buildSupplySleigh(folder, CFrame.lookAt(polar(244, 34.5, 0.45), o + Vector3.new(4, 0.45, 6)))
	table.insert(inspectPrompts, buildFrozenWishingWell(folder, polar(310, 34.0, 0.45), o))
	buildWoodpile(
		folder,
		CFrame.new(o + Vector3.new(12.2, 0.45, -62.5)) * CFrame.Angles(0, math.rad(-18), 0)
	)
	buildBarrelCluster(
		folder,
		CFrame.new(o + Vector3.new(14.5, 0.45, -12.0)) * CFrame.Angles(0, math.rad(-26), 0)
	)
	buildPlanterCluster(folder, polar(232, 24.0, 0.45), math.rad(-24))
	buildVillageTree(folder, polar(74, 33.0, 0.45))
	table.insert(inspectPrompts, buildSnowman(folder, polar(104, 27.5, 0.45), o))
	buildDockGatewayPillar(folder, polar(-26, 39.5, 0.45), o)
	buildDockGatewayPillar(folder, polar(26, 39.5, 0.45), o)
	buildLanternBollard(folder, o + Vector3.new(-7.4, 0.45, -45.5), math.rad(180))
	buildLanternBollard(folder, o + Vector3.new(7.4, 0.45, -45.5), math.rad(180))
	buildBarrelCluster(folder, facingCenter(polar(180, 29.0, 0.45)))

	-- Spawn SW of hearth facing NE so first frame reveals Beacon ember, Workshop, Brazier & East Docks
	local spawnPos = o + Vector3.new(-12, 0.55, 21)
	local spawnLookTarget = o + Vector3.new(10, 0.55, -24)
	buildSpawnMedallion(folder, spawnPos, spawnLookTarget)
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
	-- Radial overhead festive string-light spokes linking the Hearth Court corner pillars
	-- out to the plaza perimeter lampposts (45° -> idx 2, 135° -> idx 5, 225° -> idx 8, 315° -> idx 11)
	local spokeTargets = { 2, 5, 8, 11 }
	for idx, lampIdx in spokeTargets do
		buildStringLightSpan(garlandFolder, courtPillarTops[idx], lampAnchors[lampIdx], 2.1, 7)
	end
	garlandFolder.Parent = folder

	return CFrame.lookAt(o + Vector3.new(-12, 4.5, 21), o + Vector3.new(10, 4.5, -24)),
		inspectPrompts,
		nightDialNodes
end

-- Handcrafted Tudor/Alpine Great Workshop (boarded doors, timber pilasters, recessed paned
-- windows, porch portico, icicles) crowned by a stepped stone Beacon lighthouse tower.
local function buildWorkshopAndBeacon(folder: Folder): InspectPromptRef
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
	-- Snow-dusted stone balustrade cheek-walls flanking the Great Workshop front stairs
	for _, bx in { -8.6, 8.6 } do
		makePart({
			Name = "PorchBalustrade",
			Size = Vector3.new(1.5, 2.2, 6.4),
			CFrame = CFrame.new(base + Vector3.new(bx, 1.4, 17.2))
				* CFrame.Angles(math.rad(-16), 0, 0),
			Color = P.SlateDark,
			Material = Enum.Material.Cobblestone,
			Parent = model,
		})
		makePart({
			Name = "BalustradeSnow",
			Size = Vector3.new(1.4, 0.35, 6.2),
			CFrame = CFrame.new(base + Vector3.new(bx, 2.62, 17.2))
				* CFrame.Angles(math.rad(-16), 0, 0),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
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
	-- Diagonal Tudor half-timber braces flanking the upper facade bays
	for _, brace in
		{
			{ X = -30.0, Tilt = 32 },
			{ X = -21.2, Tilt = -32 },
			{ X = 21.2, Tilt = 32 },
			{ X = 30.0, Tilt = -32 },
		}
	do
		makePart({
			Name = "TudorBrace",
			Size = Vector3.new(0.7, 5.2, 0.75),
			CFrame = CFrame.new(base.X + brace.X, 18.4, front + 0.05)
				* CFrame.Angles(0, 0, math.rad(brace.Tilt)),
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
		-- Carved brass gable-end spire finial crowning both ends of the Great Workshop ridge
		makePart({
			Name = "GableFinial",
			Size = Vector3.new(0.55, 2.8, 0.55),
			CFrame = CFrame.new(base + Vector3.new(x, 31.0, 0)),
			Color = P.Brass,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Exposed projecting timber rafter tails along the front roof overhang for rich roofline silhouette
	for i = -16, 16 do
		makePart({
			Name = "RafterTail",
			Size = Vector3.new(0.42, 0.55, 1.8),
			CFrame = CFrame.new(base.X + i * 2.0, 20.85, front + 1.1)
				* CFrame.Angles(math.rad(32), 0, 0),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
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
	-- Warm attic dormer window framing the facade focal axis + festive brass North Star crest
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
		Color = Color3.fromRGB(255, 186, 86),
		Material = Enum.Material.Neon,
		Transparency = 0.16,
		CanCollide = false,
		Parent = model,
	})
	-- Frozen 11:55 North Pole Brass Clock mounted inside the central dormer gable peak
	-- (environmental storytelling: time stopped at 5 minutes to Christmas when Santa vanished)
	local clockCenter = Vector3.new(base.X, 27.55, dormerZ + 0.42)
	makePart({
		Name = "WorkshopClockRim",
		Size = Vector3.new(0.42, 2.85, 2.85),
		CFrame = CFrame.new(clockCenter) * CFrame.Angles(0, math.rad(90), 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "WorkshopClockFace",
		Size = Vector3.new(0.46, 2.38, 2.38),
		CFrame = CFrame.new(clockCenter + Vector3.new(0, 0, 0.04))
			* CFrame.Angles(0, math.rad(90), 0),
		Color = Color3.fromRGB(238, 224, 186),
		Material = Enum.Material.Neon,
		Transparency = 0.25,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	-- Hour hand near 12 (-8°), minute hand at 11 (-30° -> 11:55)
	makePart({
		Name = "ClockHourHand",
		Size = Vector3.new(0.14, 0.78, 0.12),
		CFrame = CFrame.new(clockCenter + Vector3.new(-0.06, 0.34, 0.32))
			* CFrame.Angles(0, 0, math.rad(10)),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "ClockMinHand",
		Size = Vector3.new(0.11, 1.05, 0.12),
		CFrame = CFrame.new(clockCenter + Vector3.new(-0.26, 0.42, 0.34))
			* CFrame.Angles(0, 0, math.rad(32)),
		Color = P.Iron,
		Material = Enum.Material.Metal,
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

	-- Two flanking pitched timber side dormers breaking up the wide Great Workshop roofline
	for _, sideX in { -21.5, 21.5 } do
		local sdZ = base.Z + 10.6
		makePart({
			Name = "SideDormerBody",
			Size = Vector3.new(7.4, 3.6, 5.2),
			CFrame = CFrame.new(base.X + sideX, 24.1, sdZ - 2.6),
			Color = Color3.fromRGB(64, 74, 94),
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		for _, sx in { -1, 1 } do
			local sSlab = CFrame.new(base.X + sideX + sx * 2.05, 26.85, sdZ - 2.4)
				* CFrame.Angles(0, 0, sx * math.rad(-26))
			makePart({
				Name = "SideDormerRoof",
				Size = Vector3.new(4.8, 0.48, 6.2),
				CFrame = sSlab,
				Color = P.TimberDark,
				Material = Enum.Material.WoodPlanks,
				CanCollide = false,
				Parent = model,
			})
			makePart({
				Name = "SideDormerSnow",
				Size = Vector3.new(4.95, 0.36, 6.35),
				CFrame = sSlab * CFrame.new(0, 0.36, 0),
				Color = P.SnowCap,
				Material = Enum.Material.Snow,
				CanCollide = false,
				Parent = model,
			})
		end
		makePart({
			Name = "SideDormerWin",
			Size = Vector3.new(3.2, 2.3, 0.25),
			CFrame = CFrame.new(base.X + sideX, 24.2, sdZ + 0.14),
			Color = Color3.fromRGB(48, 70, 104),
			Material = Enum.Material.Glass,
			Transparency = 0.14,
			CanCollide = false,
			Parent = model,
		})
	end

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
	-- Portico pillars + stone plinths + snow-capped entry canopy + flanking framed brass sconces
	for _, side in { -7.6, 7.6 } do
		makePart({
			Name = "PorchPlinth",
			Size = Vector3.new(2.0, 2.2, 2.0),
			CFrame = CFrame.new(base.X + side, 4.4, front + 4.4),
			Color = P.SlateDark,
			Material = Enum.Material.Cobblestone,
			Parent = model,
		})
		makePart({
			Name = "PorchPost",
			Size = Vector3.new(1.1, 12.5, 1.1),
			CFrame = CFrame.new(base.X + side, 9.6, front + 4.4),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			Parent = model,
		})
		-- Diagonal portico knee-brace tying pillar cleanly into the entry canopy
		makePart({
			Name = "PorchKneeBrace",
			Size = Vector3.new(0.55, 2.8, 0.55),
			CFrame = CFrame.new(base.X + side * 0.84, 14.3, front + 4.4)
				* CFrame.Angles(0, 0, math.rad(if side > 0 then 42 else -42)),
			Color = P.Timber,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		BuildKit.BuildFramedLantern(
			model,
			CFrame.new(base.X + side, 11.4, front + 5.25),
			1.05,
			P.Gold,
			true,
			1.6,
			20
		)
	end
	-- Festive snow-dusted evergreen garlands draped across the portico eaves
	BuildKit.BuildGarlandSpan(
		model,
		Vector3.new(base.X - 7.6, 15.2, front + 5.4),
		Vector3.new(base.X, 15.35, front + 5.4),
		1.15,
		6
	)
	BuildKit.BuildGarlandSpan(
		model,
		Vector3.new(base.X, 15.35, front + 5.4),
		Vector3.new(base.X + 7.6, 15.2, front + 5.4),
		1.15,
		6
	)
	-- Abandoned wrapped holiday parcel + crate beside the boarded doors (storytelling prop)
	makePart({
		Name = "PorchCrate",
		Size = Vector3.new(2.2, 1.9, 2.2),
		CFrame = CFrame.new(base.X - 4.8, 4.6, front + 2.3) * CFrame.Angles(0, math.rad(14), 0),
		Color = P.Plank,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "AbandonedParcel",
		Size = Vector3.new(1.5, 1.35, 1.5),
		CFrame = CFrame.new(base.X + 4.7, 4.35, front + 2.2) * CFrame.Angles(0, math.rad(-22), 0),
		Color = P.AwningRed,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "ParcelRibbon",
		Size = Vector3.new(1.56, 1.4, 0.28),
		CFrame = CFrame.new(base.X + 4.7, 4.35, front + 2.2) * CFrame.Angles(0, math.rad(-22), 0),
		Color = P.Gold,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	-- Festive evergreen wreath mounted cleanly on the crossed boarding planks (storytelling!)
	local doorWreath = Vector3.new(base.X, 10.6, front + 1.25)
	for i = 0, 9 do
		local a = (i / 10) * math.pi * 2
		makePart({
			Name = `DoorWreath_{i}`,
			Size = Vector3.new(0.95, 0.95, 0.48),
			CFrame = CFrame.new(
				doorWreath + Vector3.new(math.cos(a) * 1.65, math.sin(a) * 1.65, 0)
			) * CFrame.Angles(0, 0, a),
			Color = if i % 2 == 0 then P.PineDark else P.Pine,
			Material = Enum.Material.LeafyGrass,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "DoorWreathBow",
		Size = Vector3.new(1.25, 0.65, 0.45),
		CFrame = CFrame.new(doorWreath + Vector3.new(0, -1.65, 0.16)),
		Color = P.AwningRed,
		Material = Enum.Material.Fabric,
		CanCollide = false,
		Parent = model,
	})
	-- Lower ground-floor recessed workshop bay windows with warm inner candle glow & snow flowerboxes
	for idx, x in { -25.6, -14.4, 14.4, 25.6 } do
		local lowWinPos = Vector3.new(base.X + x, 8.2, front + 0.22)
		local dimWarm = idx == 2 or idx == 3
		makePart({
			Name = "LowerWinFrame",
			Size = Vector3.new(6.2, 4.6, 0.58),
			CFrame = CFrame.new(lowWinPos),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "LowerWinGlass",
			Size = Vector3.new(5.2, 3.7, 0.28),
			CFrame = CFrame.new(lowWinPos + Vector3.new(0, 0, 0.2)),
			Color = if dimWarm then Color3.fromRGB(162, 112, 62) else Color3.fromRGB(40, 58, 88),
			Material = if dimWarm then Enum.Material.Neon else Enum.Material.Glass,
			Transparency = if dimWarm then 0.34 else 0.12,
			CanCollide = false,
			Parent = model,
		})
		for _, mx in { -1.25, 1.25 } do
			makePart({
				Name = "LowerMuntinV",
				Size = Vector3.new(0.22, 3.8, 0.36),
				CFrame = CFrame.new(lowWinPos + Vector3.new(mx, 0, 0.3)),
				Color = P.TimberDark,
				Material = Enum.Material.Wood,
				CanCollide = false,
				Parent = model,
			})
		end
		makePart({
			Name = "LowerMuntinH",
			Size = Vector3.new(5.3, 0.22, 0.36),
			CFrame = CFrame.new(lowWinPos + Vector3.new(0, 0, 0.3)),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		-- Snow-heaped timber windowbox beneath each ground-floor bay window
		makePart({
			Name = "WindowBox",
			Size = Vector3.new(6.6, 0.95, 1.35),
			CFrame = CFrame.new(lowWinPos + Vector3.new(0, -2.55, 0.55)),
			Color = P.TimberWarm,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "WindowBoxSnow",
			Size = Vector3.new(6.4, 0.48, 1.2),
			CFrame = CFrame.new(lowWinPos + Vector3.new(0, -1.96, 0.55)),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Warm facade bounce wash under the portico eaves so the Workshop woodwork glows against twilight
	local facadeWash = makePart({
		Name = "WorkshopFacadeWash",
		Size = Vector3.new(0.4, 0.4, 0.4),
		CFrame = CFrame.new(base.X, 14.2, front + 6.5),
		Color = P.LampWarm,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
		CanCollide = false,
		Parent = model,
	})
	facadeWash.CanQuery = false
	local washLight = Instance.new("PointLight")
	washLight.Color = Color3.fromRGB(255, 184, 92)
	washLight.Brightness = 2.0
	washLight.Range = 36
	washLight.Shadows = false
	washLight.Parent = facadeWash
	-- Interactive lore prompt on the boarded Great Workshop doors
	local doorPrompt = Instance.new("ProximityPrompt")
	doorPrompt.Name = "WorkshopDoorPrompt"
	doorPrompt.ActionText = "Inspect"
	doorPrompt.ObjectText = "Boarded Workshop Doors"
	doorPrompt.HoldDuration = 0
	doorPrompt.MaxActivationDistance = 11
	doorPrompt.RequiresLineOfSight = false
	doorPrompt.Parent = model:FindFirstChild("DoorRecess") :: BasePart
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
		-- Projecting stone buttress ribs anchoring the lower & middle tower tiers
		if idx <= 2 then
			for b = 0, 3 do
				local ba = b * (math.pi * 0.5) + math.rad(45)
				local ribR = tier.Dia * 0.5
				makePart({
					Name = `TowerButtress_{idx}_{b}`,
					Size = Vector3.new(1.8, tier.H - 1.5, 2.2),
					CFrame = CFrame.new(
						tower + Vector3.new(math.cos(ba) * ribR, tier.Y, math.sin(ba) * ribR)
					) * CFrame.Angles(0, -ba + math.rad(90), 0),
					Color = P.SlateDark,
					Material = Enum.Material.Slate,
					CanCollide = false,
					Parent = model,
				})
			end
		end
		-- Narrow gothic arrow-slit window on the south (plaza-facing) face (upper slit glows warmly)
		local isUpperSlit = idx == 3
		makePart({
			Name = `TowerSlit_{idx}`,
			Size = Vector3.new(1.5, 5.4, 0.5),
			CFrame = CFrame.new(tower + Vector3.new(0, tier.Y, tier.Dia * 0.5 + 0.08)),
			Color = if isUpperSlit
				then Color3.fromRGB(255, 184, 78)
				else Color3.fromRGB(36, 52, 78),
			Material = if isUpperSlit then Enum.Material.Neon else Enum.Material.Glass,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Cantilevered observation gallery deck + corbel brackets + full wrought-iron railing ring
	makePart({
		Name = "BeaconGallery",
		Size = Vector3.new(2.0, 22, 22),
		CFrame = CFrame.new(tower + Vector3.new(0, 79, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Slate,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	local railR = 10.2
	local railChord = 2 * railR * math.sin(math.pi / 8) + 0.18
	for i = 0, 7 do
		local a = i * (math.pi * 0.25)
		local nextA = (i + 1) * (math.pi * 0.25)
		local rx, rz = math.cos(a) * railR, math.sin(a) * railR
		makePart({
			Name = "GalleryPost",
			Size = Vector3.new(0.55, 3.6, 0.55),
			CFrame = CFrame.new(tower + Vector3.new(rx, 81.8, rz)),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		-- Top horizontal gallery handrail connecting adjacent posts
		local p1 = tower + Vector3.new(rx, 83.4, rz)
		local p2 = tower + Vector3.new(math.cos(nextA) * railR, 83.4, math.sin(nextA) * railR)
		makePart({
			Name = `GalleryRail_{i}`,
			Size = Vector3.new(0.28, 0.28, railChord),
			CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		-- Stone corbel bracket beneath the gallery overhang
		local corbPos = tower + Vector3.new(math.cos(a) * 8.4, 76.8, math.sin(a) * 8.4)
		makePart({
			Name = `GalleryCorbel_{i}`,
			Size = Vector3.new(1.2, 2.8, 1.8),
			CFrame = CFrame.lookAt(corbPos, Vector3.new(tower.X, 76.8, tower.Z))
				* CFrame.Angles(math.rad(-22), 0, 0),
			Color = P.SlateDark,
			Material = Enum.Material.Slate,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Six iron lantern-cage columns + diagonal cross-bracing rising to a pointed cupola roof
	for i = 0, 5 do
		local a = i * (math.pi / 3)
		local nextA = (i + 1) * (math.pi / 3)
		local colPos = tower + Vector3.new(math.cos(a) * 5.8, 85.8, math.sin(a) * 5.8)
		local nextColPos = tower + Vector3.new(math.cos(nextA) * 5.8, 85.8, math.sin(nextA) * 5.8)
		makePart({
			Name = "CageRib",
			Size = Vector3.new(0.85, 11.5, 0.85),
			CFrame = CFrame.new(colPos),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		-- Diagonal wrought-iron brace between adjacent cage columns
		local pLow = colPos - Vector3.new(0, 4.4, 0)
		local pHigh = nextColPos + Vector3.new(0, 4.4, 0)
		local diagLen = (pHigh - pLow).Magnitude
		makePart({
			Name = "CageBrace",
			Size = Vector3.new(0.28, 0.28, diagLen),
			CFrame = CFrame.lookAt((pLow + pHigh) * 0.5, pHigh),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "CageCrown",
		Size = Vector3.new(1.4, 15.8, 15.8),
		CFrame = CFrame.new(tower + Vector3.new(0, 92, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.BuildPyramid(
		model,
		"CupolaRoof",
		tower + Vector3.new(0, 92.6, 0),
		14.6,
		7.8,
		14.6,
		math.rad(45),
		P.Iron,
		Enum.Material.Metal,
		false
	)
	BuildKit.BuildPyramid(
		model,
		"CupolaSnow",
		tower + Vector3.new(0, 95.8, 0),
		8.8,
		4.8,
		8.8,
		math.rad(45),
		P.SnowCap,
		Enum.Material.Snow,
		false
	)
	makePart({
		Name = "CupolaSpire",
		Size = Vector3.new(9.5, 1.5, 1.5),
		CFrame = CFrame.new(tower + Vector3.new(0, 102.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})

	-- Dark Beacon Crystal holding one glowing stubborn ember (visible across the entire valley)
	local lens = makePart({
		Name = "DarkBeaconLens",
		Size = Vector3.new(7.2, 7.2, 7.2),
		CFrame = CFrame.new(tower + Vector3.new(0, 85.4, 0)),
		Color = Color3.fromRGB(168, 108, 52),
		Material = Enum.Material.Glass,
		Transparency = 0.5,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	makePart({
		Name = "LastEmberCore",
		Size = Vector3.new(4.2, 4.2, 4.2),
		CFrame = CFrame.new(tower + Vector3.new(0, 85.4, 0)),
		Color = Color3.fromRGB(255, 196, 78),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Shape = Enum.PartType.Ball,
		Parent = model,
	})
	local ember = Instance.new("PointLight")
	ember.Name = "LastEmber"
	ember.Color = Color3.fromRGB(255, 184, 78)
	ember.Brightness = 3.8
	ember.Range = 52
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

	-- Poetic faint golden Lighthouse Spotlight Beam streaming from the Last Ember into the twilight sky
	local beamStart = Instance.new("Attachment")
	beamStart.Name = "BeaconBeamStart"
	beamStart.Parent = lens
	local beamEndAnchor = makePart({
		Name = "BeaconBeamEndAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(tower + Vector3.new(56, 116, 48)),
		Color = P.Gold,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
		CanCollide = false,
		Parent = model,
	})
	beamEndAnchor.CanQuery = false
	local beamEnd = Instance.new("Attachment")
	beamEnd.Name = "BeaconBeamEnd"
	beamEnd.Parent = beamEndAnchor
	local lightBeam = Instance.new("Beam")
	lightBeam.Name = "BeaconSpotlightBeam"
	lightBeam.Attachment0 = beamStart
	lightBeam.Attachment1 = beamEnd
	lightBeam.Width0 = 4.2
	lightBeam.Width1 = 26
	lightBeam.Segments = 16
	lightBeam.FaceCamera = true
	lightBeam.LightEmission = 1
	lightBeam.LightInfluence = 0
	lightBeam.Color = ColorSequence.new(Color3.fromRGB(255, 212, 112), Color3.fromRGB(255, 178, 72))
	lightBeam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.72),
		NumberSequenceKeypoint.new(0.45, 0.86),
		NumberSequenceKeypoint.new(1, 1),
	})
	lightBeam.Parent = model

	model.Parent = folder
	return {
		Prompt = doorPrompt,
		Message = "Boarded from the inside. A brass note on the latch reads: 'Keep the Outpost Hearth lit for 12 Nights — S.'",
	}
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
		Color = if isSolo then Color3.fromRGB(78, 92, 114) else P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	-- Mooring posts flanking the boardwalk entry
	for _, side in { -2.6, 2.6 } do
		makePart({
			Name = "MooringPost",
			Size = Vector3.new(0.55, 2.5, 0.55),
			CFrame = walkCF * CFrame.new(side, 1.15, (walkEnd - walkStart) * 0.42),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "MooringCap",
			Size = Vector3.new(0.68, 0.22, 0.68),
			CFrame = walkCF * CFrame.new(side, 2.45, (walkEnd - walkStart) * 0.42),
			Color = P.Brass,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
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
		-- Distinctive brass North Star crest crowning the Lone Sled shelter arch
		for _, rot in { CFrame.Angles(0, 0, 0), CFrame.Angles(0, 0, math.rad(45)) } do
			makePart({
				Name = "ArchSoloCrest",
				Size = Vector3.new(1.35, 1.35, 0.35),
				CFrame = archFacing * CFrame.new(0, 15.6, -0.1) * rot,
				Color = P.Brass,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = model,
			})
		end
	else
		-- Grand party docks: twin brass finials + festive evergreen garland swag beneath the lintel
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
		BuildKit.BuildGarlandSpan(
			model,
			(archFacing * CFrame.new(-4.3, 12.1, -0.82)).Position,
			(archFacing * CFrame.new(4.3, 12.1, -0.82)).Position,
			0.95,
			6
		)
	end

	-- Warm overhead arch lantern illuminating the parked sled + warm lintel bulbs
	BuildKit.BuildFramedLantern(
		model,
		archFacing * CFrame.new(0, 11.15, -1.6),
		1.0,
		P.Gold,
		true,
		2.0,
		20
	)
	for i = -2, 2 do
		if i == 0 then
			continue
		end
		makePart({
			Name = "ArchBulb",
			Size = Vector3.new(0.5, 0.5, 0.5),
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
	light.Brightness = 2.8
	light.Range = 22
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
	-- Interlocking sculpted toothed brass gears + rolled fur coats & fuel crates on back shelves
	BuildKit.BuildToothedGear(parent, frame * CFrame.new(2.85, 4.78, -0.2), 1.02, 0.34, 8)
	BuildKit.BuildToothedGear(
		parent,
		frame * CFrame.new(3.55, 5.75, 2.75) * CFrame.Angles(0, 0, math.rad(22)),
		0.72,
		0.28,
		8
	)
	-- Festive evergreen garland swag along the Forge fascia
	BuildKit.BuildGarlandSpan(
		parent,
		(frame * CFrame.new(-4.8, 9.0, -2.42)).Position,
		(frame * CFrame.new(4.8, 9.0, -2.42)).Position,
		0.62,
		6
	)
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
	-- Wrought-iron lantern display tree beside the Lantern Maker booth
	local treeBase = frame * CFrame.new(6.4, 0, -0.8)
	makePart({
		Name = "DisplayTreeBase",
		Size = Vector3.new(1.4, 0.5, 1.4),
		CFrame = treeBase * CFrame.new(0, 0.25, 0),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		CanCollide = false,
		Parent = parent,
	})
	makePart({
		Name = "DisplayTreePole",
		Size = Vector3.new(0.28, 6.2, 0.28),
		CFrame = treeBase * CFrame.new(0, 3.3, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = parent,
	})
	makePart({
		Name = "DisplayTreeBar",
		Size = Vector3.new(2.8, 0.2, 0.2),
		CFrame = treeBase * CFrame.new(0, 6.1, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = parent,
	})
	BuildKit.BuildFramedLantern(parent, treeBase * CFrame.new(-1.15, 5.2, 0), 0.85, P.Gold, false)
	BuildKit.BuildFramedLantern(parent, treeBase * CFrame.new(1.15, 5.2, 0), 0.85, P.Amber, false)
	buildWoodpile(parent, frame * CFrame.new(-7.0, 0, 1.4) * CFrame.Angles(0, math.rad(16), 0))
end

local function buildHallOfLanterns(folder: Folder): ({ TextLabel }, TextLabel)
	local position = polar(122, 34, 0.45)
	local frame = facingCenter(position)
	local model = Instance.new("Model")
	model.Name = "HallOfLanterns"

	-- Stepped stone pedestal dais + sturdy timber posts + pitched snow-capped rooflet
	makePart({
		Name = "BoardDais",
		Size = Vector3.new(12.8, 0.55, 4.2),
		CFrame = frame * CFrame.new(0, 0.28, -0.1),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	makePart({
		Name = "BoardBase",
		Size = Vector3.new(11.4, 1.1, 2.6),
		CFrame = frame * CFrame.new(0, 0.8, 0.25),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	for _, x in { -5.1, 5.1 } do
		makePart({
			Name = "BoardLeg",
			Size = Vector3.new(0.8, 11.8, 0.8),
			CFrame = frame * CFrame.new(x, 6.4, 0.3),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			Parent = model,
		})
		makePart({
			Name = "BoardBrace",
			Size = Vector3.new(0.42, 2.4, 0.42),
			CFrame = frame
				* CFrame.new(x * 0.8, 10.6, 0.3)
				* CFrame.Angles(0, 0, math.rad(if x > 0 then 42 else -42)),
			Color = P.Timber,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
		BuildKit.BuildFramedLantern(
			model,
			frame * CFrame.new(x, 10.9, -0.95),
			0.95,
			P.Gold,
			true,
			1.5,
			16
		)
	end
	-- Pitched snow-capped shelter rooflet + brass ridge finial
	for _, roofSide in { -1, 1 } do
		local slopeCF = frame
			* CFrame.new(0, 13.0, 0.3 + roofSide * 1.45)
			* CFrame.Angles(roofSide * math.rad(24), 0, 0)
		makePart({
			Name = "BoardRoof",
			Size = Vector3.new(12.6, 0.55, 3.5),
			CFrame = slopeCF,
			Color = P.TimberDark,
			Material = Enum.Material.WoodPlanks,
			CanCollide = false,
			Parent = model,
		})
		makePart({
			Name = "BoardRoofSnow",
			Size = Vector3.new(12.8, 0.42, 3.6),
			CFrame = slopeCF * CFrame.new(0, 0.42, 0),
			Color = P.SnowCap,
			Material = Enum.Material.Snow,
			CanCollide = false,
			Parent = model,
		})
	end
	makePart({
		Name = "BoardRidge",
		Size = Vector3.new(13.0, 0.65, 0.7),
		CFrame = frame * CFrame.new(0, 13.8, 0.3),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = model,
	})
	makePart({
		Name = "BoardFinial",
		Size = Vector3.new(0.5, 1.35, 0.5),
		CFrame = frame * CFrame.new(0, 14.7, 0.3),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})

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

-- Deep, multi-ring Arctic Mountain Range + dense outward evergreen forest belt
-- (thickens outward into the wilderness while keeping the inner village plaza wide open).
local function buildScenery(folder: Folder)
	local o = origin()
	local rng = Random.new(1225)

	-- 1. Three concentric outward rings of layered Alpine peaks surrounding the valley
	local mountains = Instance.new("Folder")
	mountains.Name = "ArcticPeaks"

	-- Ring A: Inner rim foothills (r = 132..148, never inward of the valley rim)
	for i = 0, 23 do
		local deg = (i / 24) * 360 + rng:NextNumber(-4, 4)
		local eastDelta = math.abs(((deg + 180) % 360) - 180)
		local isDockPass = eastDelta < 36
		if isDockPass and i % 2 == 0 then
			continue
		end
		local r = rng:NextNumber(if isDockPass then 142 else 132, 148)
		local a = math.rad(deg)
		local peakPos = o + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local height = if isDockPass then rng:NextNumber(38, 52) else rng:NextNumber(54, 82)
		local radius = rng:NextNumber(24, 34)
		BuildKit.BuildMountainPeak(
			mountains,
			peakPos,
			radius,
			height,
			rng:NextNumber(0, math.pi * 2)
		)
	end

	-- Ring B: Thick overlapping mid-range Alpine wall (r = 162..190) closing all horizon gaps
	for i = 0, 25 do
		local deg = (i / 26) * 360 + 7 + rng:NextNumber(-4, 4)
		local eastDelta = math.abs(((deg + 180) % 360) - 180)
		local isDockPass = eastDelta < 24
		local r = rng:NextNumber(if isDockPass then 178 else 162, 190)
		local a = math.rad(deg)
		local peakPos = o + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local height = if isDockPass then rng:NextNumber(62, 84) else rng:NextNumber(86, 126)
		local radius = rng:NextNumber(34, 48)
		BuildKit.BuildMountainPeak(
			mountains,
			peakPos,
			radius,
			height,
			rng:NextNumber(0, math.pi * 2)
		)
	end

	-- Ring C: Far towering Arctic massifs (r = 204..238) receding into the blue-hour mist
	for i = 0, 17 do
		local deg = (i / 18) * 360 + 11 + rng:NextNumber(-5, 5)
		local r = rng:NextNumber(204, 238)
		local a = math.rad(deg)
		local peakPos = o + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local height = rng:NextNumber(122, 168)
		local radius = rng:NextNumber(46, 64)
		BuildKit.BuildMountainPeak(
			mountains,
			peakPos,
			radius,
			height,
			rng:NextNumber(0, math.pi * 2)
		)
	end
	mountains.Parent = folder

	-- 2. Dense outward evergreen forest belt (inner ring keeps plaza spacious; outer belt thickens outward)
	local forest = Instance.new("Folder")
	forest.Name = "SquarePines"

	-- Inner valley ring (r = 58..106, strictly clear of plaza, East Dock roads & North Workshop)
	local placed = 0
	local attempts = 0
	while placed < 62 and attempts < 520 do
		attempts += 1
		local angle = rng:NextNumber(0, 360)
		local radius = rng:NextNumber(Config.HubPlazaRadius + 12, 106)
		local eastDelta = math.abs(((angle + 180) % 360) - 180) -- 0 = due east
		local northDelta = math.abs(((angle - 270 + 180) % 360) - 180)
		local blocksDockRoads = eastDelta < 48 and radius < 114
		local blocksWorkshop = northDelta < 28 and radius < 118
		if blocksDockRoads or blocksWorkshop then
			continue
		end
		local a = math.rad(angle)
		local pos = o + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local treeScale = rng:NextNumber(0.95, 1.72)
		BuildKit.BuildPineTree(forest, pos, treeScale, rng:NextNumber(0, math.pi * 2))
		placed += 1
	end

	-- Outer deep forest belt (r = 104..156) thickening outward up into the mountain foothills
	local outerPlaced = 0
	local outerAttempts = 0
	while outerPlaced < 84 and outerAttempts < 600 do
		outerAttempts += 1
		local angle = rng:NextNumber(0, 360)
		local radius = rng:NextNumber(104, 156)
		local eastDelta = math.abs(((angle + 180) % 360) - 180)
		local northDelta = math.abs(((angle - 270 + 180) % 360) - 180)
		-- Keep the immediate sled departure lanes clear while packing pines deeply along the pass flanks
		if eastDelta < 34 and radius < 126 then
			continue
		end
		if northDelta < 18 and radius < 122 then
			continue
		end
		local a = math.rad(angle)
		local pos = o + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
		local treeScale = rng:NextNumber(1.25, 2.1)
		BuildKit.BuildPineTree(forest, pos, treeScale, rng:NextNumber(0, math.pi * 2))
		outerPlaced += 1
	end

	-- Framing evergreen clusters along the North/South canyon walls of the East Mountain Pass
	local passPines = {
		{ Deg = -52, R = 78, Scale = 1.45 },
		{ Deg = -47, R = 94, Scale = 1.65 },
		{ Deg = -43, R = 112, Scale = 1.8 },
		{ Deg = -40, R = 132, Scale = 1.95 },
		{ Deg = -38, R = 152, Scale = 2.05 },
		{ Deg = -24, R = 118, Scale = 1.6 },
		{ Deg = -18, R = 142, Scale = 1.9 },
		{ Deg = 0, R = 124, Scale = 1.7 },
		{ Deg = 18, R = 142, Scale = 1.85 },
		{ Deg = 24, R = 118, Scale = 1.55 },
		{ Deg = 38, R = 152, Scale = 2.0 },
		{ Deg = 40, R = 132, Scale = 1.9 },
		{ Deg = 44, R = 112, Scale = 1.75 },
		{ Deg = 48, R = 94, Scale = 1.6 },
		{ Deg = 53, R = 78, Scale = 1.4 },
	}
	for idx, spec in passPines do
		BuildKit.BuildPineTree(forest, polar(spec.Deg, spec.R, 0), spec.Scale, idx * 0.9)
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

	-- 4. Silky Arctic Aurora Borealis sky curtains (real curved Roblox Beams with smooth edge
	-- fade for zero seams in live play + soft wispy vertical veil plumes for 3D depth) + Moon
	local aurora = Instance.new("Folder")
	aurora.Name = "AuroraBorealis"

	local function makeAuroraAnchor(name: string, pos: Vector3): Attachment
		local p = makePart({
			Name = name,
			Size = Vector3.new(1, 1, 1),
			CFrame = CFrame.new(pos),
			Color = Color3.fromRGB(72, 224, 198),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1,
			CanCollide = false,
			Parent = aurora,
		})
		p.CanQuery = false
		local att = Instance.new("Attachment")
		att.Parent = p
		return att
	end

	-- Five sweeping multi-color Arctic Northern Lights (Aurora Borealis) Beam curtains
	-- arching across both the Northern and Eastern skies in emerald -> arctic-cyan -> amethyst-violet.
	local beamSpecs = {
		{
			A = o + Vector3.new(-210, 142, -205),
			B = o + Vector3.new(175, 134, -220),
			Curve0 = 66,
			Curve1 = -56,
			Width0 = 38,
			Width1 = 48,
			ColorA = Color3.fromRGB(58, 244, 168), -- luminous emerald-mint
			ColorB = Color3.fromRGB(72, 226, 246), -- electric arctic-cyan
			MidTrans = 0.44,
		},
		{
			A = o + Vector3.new(-188, 168, -226),
			B = o + Vector3.new(196, 158, -236),
			Curve0 = -52,
			Curve1 = 62,
			Width0 = 32,
			Width1 = 40,
			ColorA = Color3.fromRGB(78, 220, 248), -- cyan mid-veil
			ColorB = Color3.fromRGB(154, 124, 255), -- soft amethyst-violet fringe
			MidTrans = 0.54,
		},
		{
			A = o + Vector3.new(-165, 126, -238),
			B = o + Vector3.new(220, 122, -214),
			Curve0 = 48,
			Curve1 = -44,
			Width0 = 34,
			Width1 = 42,
			ColorA = Color3.fromRGB(46, 232, 156), -- deep horizon emerald
			ColorB = Color3.fromRGB(64, 206, 238),
			MidTrans = 0.56,
		},
		{
			A = o + Vector3.new(-135, 190, -252),
			B = o + Vector3.new(155, 180, -248),
			Curve0 = 40,
			Curve1 = -36,
			Width0 = 26,
			Width1 = 34,
			ColorA = Color3.fromRGB(144, 120, 255), -- high ethereal amethyst
			ColorB = Color3.fromRGB(92, 230, 212),
			MidTrans = 0.64,
		},
		{
			-- Sweeping East Mountain Pass Northern Lights curtain visible over the Sled Docks
			A = o + Vector3.new(178, 146, -185),
			B = o + Vector3.new(225, 138, 125),
			Curve0 = 54,
			Curve1 = -48,
			Width0 = 36,
			Width1 = 44,
			ColorA = Color3.fromRGB(60, 242, 168),
			ColorB = Color3.fromRGB(98, 198, 255),
			MidTrans = 0.48,
		},
	}
	for bIdx, spec in beamSpecs do
		local att0 = makeAuroraAnchor(`AuroraStart_{bIdx}`, spec.A)
		local att1 = makeAuroraAnchor(`AuroraEnd_{bIdx}`, spec.B)
		local beam = Instance.new("Beam")
		beam.Name = `AuroraBeam_{bIdx}`
		beam.Attachment0 = att0
		beam.Attachment1 = att1
		beam.CurveSize0 = spec.Curve0
		beam.CurveSize1 = spec.Curve1
		beam.Width0 = spec.Width0
		beam.Width1 = spec.Width1
		beam.Segments = 48
		beam.FaceCamera = false
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(spec.ColorA, spec.ColorB)
		beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.16, spec.MidTrans + 0.14),
			NumberSequenceKeypoint.new(0.5, spec.MidTrans),
			NumberSequenceKeypoint.new(0.84, spec.MidTrans + 0.16),
			NumberSequenceKeypoint.new(1, 1),
		})
		beam:SetAttribute("BaseCurve0", spec.Curve0)
		beam:SetAttribute("BaseCurve1", spec.Curve1)
		beam:SetAttribute("BaseWidth0", spec.Width0)
		beam:SetAttribute("BaseWidth1", spec.Width1)
		beam:SetAttribute("AuroraPhase", bIdx * 1.85)
		beam.Parent = aurora
	end

	-- Pale silver-blue Arctic moon perched cleanly in open sky above the right Alpine ridge
	local moon = makePart({
		Name = "ArcticMoon",
		Size = Vector3.new(15, 15, 15),
		CFrame = CFrame.new(o + Vector3.new(138, 178, -245)),
		Color = Color3.fromRGB(224, 238, 255),
		Material = Enum.Material.Neon,
		Transparency = 0.12,
		Shape = Enum.PartType.Ball,
		CanCollide = false,
		Parent = aurora,
	})
	moon.CanQuery = false
	aurora.Parent = folder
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
	local spawnCFrame, inspectPrompts, nightDialNodes = buildBrazierCircle(folder)
	table.insert(inspectPrompts, buildWorkshopAndBeacon(folder))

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
		InspectPrompts = inspectPrompts,
		NightDialNodes = nightDialNodes,
	}
end

return HubBuilder
