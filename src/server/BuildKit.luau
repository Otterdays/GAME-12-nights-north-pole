--!strict
-- Shared procedural "craft kit" for both spaces (Outpost + Workshop Square): base lighting,
-- anchored part factory, conical snow-dusted pines, wrought-iron hanging lanterns, framed
-- alpine signboards, supported log benches, expedition cargo sleds, and wrought-iron fire pits.

local Lighting = game:GetService("Lighting")

local BuildKit = {}

BuildKit.Palette = table.freeze({
	Timber = Color3.fromRGB(78, 50, 36),
	TimberDark = Color3.fromRGB(54, 34, 24),
	TimberWarm = Color3.fromRGB(104, 68, 44),
	Plank = Color3.fromRGB(98, 66, 44),
	BoardWood = Color3.fromRGB(84, 56, 38),
	SignSlate = Color3.fromRGB(22, 32, 48),
	Slate = Color3.fromRGB(98, 110, 128),
	SlateDark = Color3.fromRGB(56, 66, 82),
	Iron = Color3.fromRGB(36, 40, 48),
	Brass = Color3.fromRGB(190, 146, 74),
	Snow = Color3.fromRGB(218, 232, 246),
	SnowCap = Color3.fromRGB(234, 244, 255),
	PineDark = Color3.fromRGB(28, 68, 52),
	PineMid = Color3.fromRGB(38, 86, 66),
	Pine = Color3.fromRGB(34, 78, 60),
	Chalk = Color3.fromRGB(240, 234, 220),
	Gold = Color3.fromRGB(255, 212, 108),
	Amber = Color3.fromRGB(255, 162, 68),
	LampWarm = Color3.fromRGB(255, 184, 96),
	AwningRed = Color3.fromRGB(146, 36, 42),
})

local P = BuildKit.Palette

function BuildKit.MakePart(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material,
	CanCollide: boolean?,
	Transparency: number?,
	Shape: Enum.PartType?,
	Parent: Instance,
}): Part
	local part = Instance.new("Part")
	part.Name = props.Name
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = props.Material
	part.Anchored = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	part.Transparency = props.Transparency or 0
	if props.Shape then
		part.Shape = props.Shape
	end
	part.Parent = props.Parent
	return part
end

function BuildKit.MakeWedge(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material,
	CanCollide: boolean?,
	Parent: Instance,
}): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = props.Name
	wedge.Size = props.Size
	wedge.CFrame = props.CFrame
	wedge.Color = props.Color
	wedge.Material = props.Material
	wedge.Anchored = true
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	wedge.Parent = props.Parent
	return wedge
end

function BuildKit.MakeCornerWedge(props: {
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material,
	CanCollide: boolean?,
	Parent: Instance,
}): CornerWedgePart
	local corner = Instance.new("CornerWedgePart")
	corner.Name = props.Name
	corner.Size = props.Size
	corner.CFrame = props.CFrame
	corner.Color = props.Color
	corner.Material = props.Material
	corner.Anchored = true
	corner.TopSurface = Enum.SurfaceType.Smooth
	corner.BottomSurface = Enum.SurfaceType.Smooth
	corner.CanCollide = if props.CanCollide ~= nil then props.CanCollide else true
	corner.Parent = props.Parent
	return corner
end

-- Assembles a true 4-sided pyramid from 4 CornerWedgeParts meeting cleanly at a sharp apex.
function BuildKit.BuildPyramid(
	parent: Instance,
	name: string,
	baseCenter: Vector3,
	width: number,
	height: number,
	depth: number,
	yaw: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?
)
	local offsets = {
		Vector3.new(-0.25, 0, 0.25),
		Vector3.new(0.25, 0, 0.25),
		Vector3.new(0.25, 0, -0.25),
		Vector3.new(-0.25, 0, -0.25),
	}
	local rootCF = CFrame.new(baseCenter + Vector3.new(0, height * 0.5, 0))
		* CFrame.Angles(0, yaw, 0)
	for i = 1, 4 do
		local sx = if i % 2 == 0 then depth * 0.5 else width * 0.5
		local sz = if i % 2 == 0 then width * 0.5 else depth * 0.5
		local off = Vector3.new(offsets[i].X * width, 0, offsets[i].Z * depth)
		BuildKit.MakeCornerWedge({
			Name = `{name}_{i}`,
			Size = Vector3.new(sx, height, sz),
			CFrame = rootCF * CFrame.new(off) * CFrame.Angles(0, (i - 1) * math.rad(90), 0),
			Color = color,
			Material = material,
			CanCollide = canCollide or false,
			Parent = parent,
		})
	end
end

-- Layered asymmetric Alpine peak: primary jagged crag + 2-3 offset rock shoulders
-- with staggered snowlines so horizons read as dramatic Arctic peaks, never flat pyramids.
function BuildKit.BuildMountainPeak(
	parent: Instance,
	basePos: Vector3,
	radius: number,
	height: number,
	yaw: number
)
	local model = Instance.new("Model")
	model.Name = "AlpinePeak"

	local rockDark = Color3.fromRGB(40, 52, 74)
	local rockMid = Color3.fromRGB(50, 64, 88)

	local function addSpire(
		suffix: string,
		offset: Vector3,
		w: number,
		h: number,
		d: number,
		spireYaw: number,
		snowRatio: number,
		rockColor: Color3
	)
		local p = basePos + offset
		BuildKit.BuildPyramid(
			model,
			`RockPeak_{suffix}`,
			p + Vector3.new(0, -2.5, 0),
			w,
			h,
			d,
			spireYaw,
			rockColor,
			Enum.Material.Slate,
			false
		)
		local snowW = w * snowRatio + 1.0
		local snowD = d * snowRatio + 1.0
		local snowH = h * snowRatio + 0.75
		BuildKit.BuildPyramid(
			model,
			`SnowPeak_{suffix}`,
			p + Vector3.new(0, h - snowH - 1.75, 0),
			snowW,
			snowH,
			snowD,
			spireYaw,
			P.Snow,
			Enum.Material.Snow,
			false
		)
	end

	-- Primary elongated asymmetric summit ridge
	addSpire("Main", Vector3.zero, radius * 2.15, height, radius * 1.78, yaw, 0.54, rockDark)

	-- Flanking secondary crag shoulder (offset left-forward, rotated, higher snowline)
	local rot = CFrame.Angles(0, yaw, 0)
	local leftOff = (rot * Vector3.new(-radius * 0.56, 0, radius * 0.24))
	addSpire(
		"LeftShoulder",
		leftOff,
		radius * 1.48,
		height * 0.72,
		radius * 1.28,
		yaw + 0.52,
		0.48,
		rockMid
	)

	-- Opposite steeper rocky buttress spur (offset right-back, lower snowline)
	local rightOff = (rot * Vector3.new(radius * 0.54, 0, -radius * 0.22))
	addSpire(
		"RightSpur",
		rightOff,
		radius * 1.32,
		height * 0.58,
		radius * 1.52,
		yaw - 0.64,
		0.42,
		rockDark
	)

	-- Low snow-crusted foothill ridge grounding tall peaks into the valley snow
	if height > 42 then
		local footOff = (rot * Vector3.new(radius * 0.14, 0, radius * 0.58))
		addSpire(
			"Foothill",
			footOff,
			radius * 1.24,
			height * 0.36,
			radius * 1.05,
			yaw + 0.3,
			0.62,
			rockMid
		)
	end

	model.Parent = parent
end

-- Evergreen pine-needle garland swag with warm golden fairy bulbs (Art Bible: zero red neon).
function BuildKit.BuildGarlandSpan(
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
			BuildKit.MakePart({
				Name = "GarlandBough",
				Size = Vector3.new(0.46, 0.46, segLen + 0.12),
				CFrame = CFrame.lookAt((prev + nextPt) * 0.5, nextPt),
				Color = if i % 2 == 0 then P.PineDark else P.Pine,
				Material = Enum.Material.LeafyGrass,
				CanCollide = false,
				Parent = parent,
			})
		end
		if i < segments then
			BuildKit.MakePart({
				Name = "GarlandBulb",
				Size = Vector3.new(0.32, 0.32, 0.32),
				CFrame = CFrame.new(nextPt - Vector3.new(0, 0.22, 0)),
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

-- Sculpted brass clockwork gear with rim, dark iron axle hub, and 8 radial teeth.
function BuildKit.BuildToothedGear(
	parent: Instance,
	centerCF: CFrame,
	radius: number,
	thickness: number,
	toothCount: number?
)
	local teeth = toothCount or 8
	local model = Instance.new("Model")
	model.Name = "BrassGear"

	BuildKit.MakePart({
		Name = "GearBody",
		Size = Vector3.new(thickness, radius * 1.72, radius * 1.72),
		CFrame = centerCF * CFrame.Angles(0, math.rad(90), 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "GearAxle",
		Size = Vector3.new(thickness + 0.12, radius * 0.56, radius * 0.56),
		CFrame = centerCF * CFrame.Angles(0, math.rad(90), 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	local toothW = math.max(0.18, radius * 0.28)
	local toothL = radius * 0.36
	for i = 0, teeth - 1 do
		local a = (i / teeth) * math.pi * 2
		local toothCF = centerCF * CFrame.Angles(0, 0, a) * CFrame.new(0, radius * 0.9, 0)
		BuildKit.MakePart({
			Name = `GearTooth_{i}`,
			Size = Vector3.new(toothW, toothL, thickness * 0.92),
			CFrame = toothCF,
			Color = P.Brass,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end

	model.Parent = parent
end

-- Crafted miniature framed lantern with brass base, hooded roof cap, 4 iron corner mullions,
-- and warm glowing glass core (replaces bare floating Neon cubes on shelves and eaves).
function BuildKit.BuildFramedLantern(
	parent: Instance,
	centerCF: CFrame,
	scale: number,
	glowColor: Color3,
	addLight: boolean?,
	lightBrightness: number?,
	lightRange: number?
): BasePart
	local model = Instance.new("Model")
	model.Name = "FramedLantern"

	BuildKit.MakePart({
		Name = "LanternBase",
		Size = Vector3.new(0.76 * scale, 0.14 * scale, 0.76 * scale),
		CFrame = centerCF * CFrame.new(0, -0.44 * scale, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "LanternHood",
		Size = Vector3.new(0.86 * scale, 0.18 * scale, 0.86 * scale),
		CFrame = centerCF * CFrame.new(0, 0.45 * scale, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "LanternFinial",
		Size = Vector3.new(0.28 * scale, 0.2 * scale, 0.28 * scale),
		CFrame = centerCF * CFrame.new(0, 0.61 * scale, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})

	local mullionOffset = 0.31 * scale
	local mullionSize = Vector3.new(0.08 * scale, 0.82 * scale, 0.08 * scale)
	for _, xSign in { -1, 1 } do
		for _, zSign in { -1, 1 } do
			BuildKit.MakePart({
				Name = "LanternMullion",
				Size = mullionSize,
				CFrame = centerCF * CFrame.new(xSign * mullionOffset, 0, zSign * mullionOffset),
				Color = P.Iron,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Parent = model,
			})
		end
	end

	local core = BuildKit.MakePart({
		Name = "LanternCore",
		Size = Vector3.new(0.56 * scale, 0.76 * scale, 0.56 * scale),
		CFrame = centerCF,
		Color = glowColor,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})
	if addLight then
		local light = Instance.new("PointLight")
		light.Color = glowColor
		light.Brightness = lightBrightness or 1.0
		light.Range = lightRange or 16
		light.Shadows = false
		light.Parent = core
	end

	model.Parent = parent
	return core
end

function BuildKit.ConfigureLighting()
	-- Cozy-dark Arctic Blue-Hour Twilight so warm amber lanterns, hearths, and string lights pop
	Lighting.GlobalShadows = true
	Lighting.ClockTime = 17.75
	Lighting.Brightness = 0.95
	Lighting.Ambient = Color3.fromRGB(34, 48, 78)
	Lighting.OutdoorAmbient = Color3.fromRGB(48, 68, 106)
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.5

	if not Lighting:FindFirstChildOfClass("Sky") then
		local sky = Instance.new("Sky")
		sky.Name = "NorthPoleSky"
		sky.CelestialBodiesShown = true
		sky.MoonAngularSize = 16
		sky.StarCount = 3000
		sky.SunAngularSize = 8
		sky.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("SunRaysEffect") then
		local rays = Instance.new("SunRaysEffect")
		rays.Name = "NorthPoleSunRays"
		rays.Intensity = 0.05
		rays.Spread = 0.4
		rays.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("Atmosphere") then
		local atmosphere = Instance.new("Atmosphere")
		atmosphere.Density = 0.36
		atmosphere.Offset = 0.22
		atmosphere.Color = Color3.fromRGB(64, 92, 136)
		atmosphere.Decay = Color3.fromRGB(18, 30, 56)
		atmosphere.Glare = 0.1
		atmosphere.Haze = 4.2
		atmosphere.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("ColorCorrectionEffect") then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "NorthPoleColor"
		cc.Contrast = 0.12
		cc.Saturation = 0.08
		cc.TintColor = Color3.fromRGB(224, 236, 255)
		cc.Parent = Lighting
	end

	if not Lighting:FindFirstChildOfClass("BloomEffect") then
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "NorthPoleBloom"
		bloom.Intensity = 0.4
		bloom.Size = 24
		bloom.Threshold = 1.05
		bloom.Parent = Lighting
	end
end

-- Sculpted conical evergreen tree built from cylindrical bark + 4 sharp CornerWedgePart
-- pyramids with proud snow-cap crowns (zero green corner z-intersections).
function BuildKit.BuildPineTree(parent: Instance, position: Vector3, scale: number, yaw: number)
	local model = Instance.new("Model")
	model.Name = "PineTree"

	local trunkHeight = 7.4 * scale
	local trunkDia = 1.35 * scale
	-- Cylindrical trunk (only colliding part so players never snag on foliage)
	BuildKit.MakePart({
		Name = "Trunk",
		Size = Vector3.new(trunkHeight, trunkDia, trunkDia),
		CFrame = CFrame.new(position + Vector3.new(0, trunkHeight * 0.5, 0))
			* CFrame.Angles(0, yaw, math.rad(90)),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	-- Subtle low snow drift collar blending seamlessly around the base of the trunk
	local collar = BuildKit.MakePart({
		Name = "RootSnow",
		Size = Vector3.new(3.8 * scale, 0.55 * scale, 3.8 * scale),
		CFrame = CFrame.new(position + Vector3.new(0, 0.05 * scale, 0)),
		Color = P.Snow,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	local collarMesh = Instance.new("SpecialMesh")
	collarMesh.MeshType = Enum.MeshType.Sphere
	collarMesh.Parent = collar

	-- Four lush evergreen bough tiers (8-pointed layered star silhouette on lower tiers
	-- so trees read as soft organic snow-laden spruces rather than sharp square pyramids).
	local tiers = {
		{ Y = 4.4, W = 10.8, H = 5.9, Color = P.PineDark, Octagonal = true },
		{ Y = 7.7, W = 8.5, H = 5.3, Color = P.Pine, Octagonal = true },
		{ Y = 10.6, W = 6.2, H = 4.5, Color = P.PineMid, Octagonal = false },
		{ Y = 13.0, W = 4.1, H = 4.7, Color = P.SnowCap, Octagonal = false },
	}

	for tierIndex, spec in tiers do
		local w = spec.W * scale
		local h = spec.H * scale
		local baseY = spec.Y * scale
		local tierYaw = yaw + tierIndex * 0.68
		local isSnowCrown = tierIndex == #tiers

		BuildKit.BuildPyramid(
			model,
			`Bough_{tierIndex}`,
			position + Vector3.new(0, baseY, 0),
			w,
			h,
			w,
			tierYaw,
			spec.Color,
			if isSnowCrown then Enum.Material.Snow else Enum.Material.LeafyGrass,
			false
		)

		if spec.Octagonal then
			local w2 = w * 0.94
			local h2 = h * 0.96
			BuildKit.BuildPyramid(
				model,
				`BoughSub_{tierIndex}`,
				position + Vector3.new(0, baseY + 0.12 * scale, 0),
				w2,
				h2,
				w2,
				tierYaw + math.rad(45),
				P.Pine,
				Enum.Material.LeafyGrass,
				false
			)
		end

		-- Proud snow cap seated cleanly above each green pyramid tier
		if not isSnowCrown then
			local snowRatio = 0.62
			local snowW = w * snowRatio + 0.32 * scale
			local snowH = h * snowRatio + 0.24 * scale
			local snowY = (spec.Y + spec.H * (1 - snowRatio)) * scale + 0.12 * scale
			BuildKit.BuildPyramid(
				model,
				`SnowCap_{tierIndex}`,
				position + Vector3.new(0, snowY, 0),
				snowW,
				snowH,
				snowW,
				tierYaw,
				P.SnowCap,
				Enum.Material.Snow,
				false
			)
			if spec.Octagonal then
				BuildKit.BuildPyramid(
					model,
					`SnowCapSub_{tierIndex}`,
					position + Vector3.new(0, snowY + 0.08 * scale, 0),
					snowW * 0.94,
					snowH * 0.95,
					snowW * 0.94,
					tierYaw + math.rad(45),
					P.SnowCap,
					Enum.Material.Snow,
					false
				)
			end
		end
	end

	model.Parent = parent
end

-- Crafted wrought-iron & timber alpine lamppost with stone plinth, angled cross-arm,
-- and a hooded lantern housing (replaces bare stick + floating cube).
function BuildKit.BuildTrailLantern(
	parent: Instance,
	position: Vector3,
	color: Color3?,
	yaw: number?
)
	local rot = CFrame.new(position) * CFrame.Angles(0, yaw or 0, 0)
	local model = Instance.new("Model")
	model.Name = "TrailLantern"

	-- Stone plinth base
	BuildKit.MakePart({
		Name = "StoneBase",
		Size = Vector3.new(1.5, 1.0, 1.5),
		CFrame = rot * CFrame.new(0, 0.5, 0),
		Color = P.Slate,
		Material = Enum.Material.Cobblestone,
		Parent = model,
	})
	-- Timber post + iron collar
	BuildKit.MakePart({
		Name = "TrailPost",
		Size = Vector3.new(0.55, 8.2, 0.55),
		CFrame = rot * CFrame.new(0, 4.8, 0),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "IronCollar",
		Size = Vector3.new(0.76, 0.35, 0.76),
		CFrame = rot * CFrame.new(0, 8.75, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "PostFinial",
		Size = Vector3.new(0.45, 0.65, 0.45),
		CFrame = rot * CFrame.new(0, 9.25, 0),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})

	-- Projecting wrought-iron cross-arm + diagonal brace
	BuildKit.MakePart({
		Name = "BracketArm",
		Size = Vector3.new(0.24, 0.26, 2.0),
		CFrame = rot * CFrame.new(0, 8.5, -0.85),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "BracketBrace",
		Size = Vector3.new(0.18, 0.18, 1.5),
		CFrame = rot * CFrame.new(0, 7.95, -0.58) * CFrame.Angles(math.rad(42), 0, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})

	-- Hanging hooded lantern cage
	local lanternPos = CFrame.new(0, 7.35, -1.55)
	BuildKit.MakePart({
		Name = "LanternChain",
		Size = Vector3.new(0.1, 0.55, 0.1),
		CFrame = rot * CFrame.new(0, 8.2, -1.55),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "LanternHood",
		Size = Vector3.new(1.35, 0.32, 1.35),
		CFrame = rot * lanternPos * CFrame.new(0, 0.65, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "LanternSnow",
		Size = Vector3.new(1.15, 0.18, 1.15),
		CFrame = rot * lanternPos * CFrame.new(0, 0.86, 0),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "LanternBase",
		Size = Vector3.new(1.05, 0.24, 1.05),
		CFrame = rot * lanternPos * CFrame.new(0, -0.62, 0),
		Color = P.Iron,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = model,
	})

	local bulb = BuildKit.MakePart({
		Name = "LanternGlow",
		Size = Vector3.new(0.82, 1.02, 0.82),
		CFrame = rot * lanternPos,
		Color = color or Color3.fromRGB(255, 204, 114),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = model,
	})

	local light = Instance.new("PointLight")
	light.Color = color or P.LampWarm
	light.Brightness = 2.0
	light.Range = 22
	light.Shadows = false
	light.Parent = bulb

	model.Parent = parent
end

-- Framed dark-slate alpine signboard with timber trim border and snow cap.
function BuildKit.BuildSignboard(
	parent: Instance,
	facing: CFrame,
	size: Vector2,
	pixelsPerStud: number?
): (BasePart, SurfaceGui)
	-- Outer timber frame backing
	BuildKit.MakePart({
		Name = "SignFrame",
		Size = Vector3.new(size.X + 0.55, size.Y + 0.55, 0.42),
		CFrame = facing * CFrame.new(0, 0, 0.12),
		Color = P.TimberDark,
		Material = Enum.Material.Wood,
		CanCollide = false,
		Parent = parent,
	})
	-- Dark arctic slate face so golden & chalk typography reads with high contrast
	local board = BuildKit.MakePart({
		Name = "Signboard",
		Size = Vector3.new(size.X, size.Y, 0.28),
		CFrame = facing,
		Color = P.SignSlate,
		Material = Enum.Material.SmoothPlastic,
		Parent = parent,
	})
	-- Brass corner rivets / trim strip along bottom
	BuildKit.MakePart({
		Name = "SignBrassTrim",
		Size = Vector3.new(size.X + 0.2, 0.14, 0.36),
		CFrame = facing * CFrame.new(0, -size.Y * 0.5 - 0.14, 0.04),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		CanCollide = false,
		Parent = parent,
	})
	BuildKit.MakePart({
		Name = "SignSnowCap",
		Size = Vector3.new(size.X + 0.7, 0.34, 0.75),
		CFrame = facing * CFrame.new(0, size.Y * 0.5 + 0.34, 0.06),
		Color = P.SnowCap,
		Material = Enum.Material.Snow,
		CanCollide = false,
		Parent = parent,
	})
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SignFace"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = pixelsPerStud or 55
	gui.LightInfluence = 0.25
	gui.Brightness = 1.55
	gui.Parent = board
	return board, gui
end

function BuildKit.AddSignLabel(
	gui: SurfaceGui,
	name: string,
	y: number,
	height: number,
	font: Enum.Font,
	color: Color3,
	text: string?
): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Position = UDim2.fromScale(0.05, y)
	label.Size = UDim2.fromScale(0.9, height)
	label.BackgroundTransparency = 1
	label.Font = font
	label.TextColor3 = color
	label.TextScaled = true
	label.Text = text or ""
	label.Parent = gui
	return label
end

-- Crafted rustic bench with hewn plank seat, timber leg supports, and iron bands (non-colliding).
function BuildKit.BuildLogBench(
	parent: Instance,
	center: Vector3,
	yaw: number,
	lookTarget: Vector3,
	seatsEnabled: boolean
): { Seat }
	local orient = CFrame.new(center) * CFrame.Angles(0, yaw, 0)
	local model = Instance.new("Model")
	model.Name = "LogBench"

	-- Stump leg supports
	for _, xOff in { -2.2, 2.2 } do
		BuildKit.MakePart({
			Name = "BenchLeg",
			Size = Vector3.new(0.85, 1.15, 1.45),
			CFrame = orient * CFrame.new(xOff, 0.58, 0),
			Color = P.TimberDark,
			Material = Enum.Material.Wood,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Thick hewn timber seat plank + iron straps
	BuildKit.MakePart({
		Name = "BenchLog",
		Size = Vector3.new(6.8, 0.55, 1.65),
		CFrame = orient * CFrame.new(0, 1.32, 0),
		Color = P.TimberWarm,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})
	for _, xOff in { -2.2, 2.2 } do
		BuildKit.MakePart({
			Name = "BenchStrap",
			Size = Vector3.new(0.22, 0.62, 1.72),
			CFrame = orient * CFrame.new(xOff, 1.32, 0),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		-- Wrought-iron backrest stanchion + curved end armrest along the outer (+Z) edge
		BuildKit.MakePart({
			Name = "BenchBackPost",
			Size = Vector3.new(0.2, 1.65, 0.2),
			CFrame = orient * CFrame.new(xOff, 2.1, 0.78) * CFrame.Angles(math.rad(-10), 0, 0),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	for _, xArm in { -3.28, 3.28 } do
		BuildKit.MakePart({
			Name = "BenchArmrest",
			Size = Vector3.new(0.22, 0.16, 1.45),
			CFrame = orient * CFrame.new(xArm, 2.02, 0.08),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		BuildKit.MakePart({
			Name = "BenchArmPost",
			Size = Vector3.new(0.18, 0.62, 0.18),
			CFrame = orient * CFrame.new(xArm, 1.72, -0.54),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end
	-- Hewn timber backrest slat with brass rivets
	BuildKit.MakePart({
		Name = "BenchBackrest",
		Size = Vector3.new(6.8, 0.68, 0.26),
		CFrame = orient * CFrame.new(0, 2.52, 0.88) * CFrame.Angles(math.rad(-10), 0, 0),
		Color = P.TimberWarm,
		Material = Enum.Material.WoodPlanks,
		CanCollide = false,
		Parent = model,
	})

	local seats: { Seat } = {}
	for _, offset in { -1.7, 1.7 } do
		local seatPos = (orient * CFrame.new(offset, 1.5, 0)).Position
		local seat = Instance.new("Seat")
		seat.Name = "BenchSeat"
		seat.Size = Vector3.new(1.8, 0.3, 1.8)
		seat.CFrame = CFrame.lookAt(seatPos, Vector3.new(lookTarget.X, seatPos.Y, lookTarget.Z))
		seat.Anchored = true
		seat.CanCollide = false
		seat.Transparency = 1
		seat.Disabled = not seatsEnabled
		seat.Parent = model
		table.insert(seats, seat)
	end
	model.Parent = parent
	return seats
end

-- Detailed North Pole expedition sled: compact agile 1-scout runner (`isSolo == true`)
-- vs. wider 2-bench 6-scout expedition cargo sled (`isSolo ~= true`).
function BuildKit.BuildSled(parent: Instance, base: CFrame, isSolo: boolean?): Model
	local solo = isSolo == true
	local runnerX = if solo then 0.98 else 1.55
	local runnerLen = if solo then 4.8 else 6.8
	local deckWidth = if solo then 2.25 else 3.55
	local deckLen = if solo then 4.1 else 5.8
	local railLen = deckLen - 0.2
	local curlZ = if solo then -2.55 else -3.55
	local curlTopZ = if solo then -2.8 else -3.82
	local dashZ = if solo then -1.9 else -2.65
	local backZ = if solo then 2.15 else 2.95

	local sled = Instance.new("Model")
	sled.Name = "Sled"
	local function piece(
		name: string,
		size: Vector3,
		offset: CFrame,
		color: Color3,
		mat: Enum.Material,
		shape: Enum.PartType?
	): Part
		return BuildKit.MakePart({
			Name = name,
			Size = size,
			CFrame = base * offset,
			Color = color,
			Material = mat,
			CanCollide = false,
			Shape = shape,
			Parent = sled,
		})
	end

	-- Brass runners with curved upturned front prows + struts + side rails
	local strutZs: { number } = if solo then { -1.4, 1.4 } else { -2.2, 0, 2.2 }
	for _, x in { -runnerX, runnerX } do
		piece(
			"Runner",
			Vector3.new(0.26, 0.26, runnerLen),
			CFrame.new(x, 0.14, 0.15),
			P.Brass,
			Enum.Material.Metal
		)
		piece(
			"RunnerCurlLow",
			Vector3.new(0.26, 1.05, 0.26),
			CFrame.new(x, 0.56, curlZ) * CFrame.Angles(math.rad(-32), 0, 0),
			P.Brass,
			Enum.Material.Metal
		)
		piece(
			"RunnerCurlTop",
			Vector3.new(0.26, 0.9, 0.26),
			CFrame.new(x, 1.3, curlTopZ) * CFrame.Angles(math.rad(12), 0, 0),
			P.Brass,
			Enum.Material.Metal
		)
		for _, z in strutZs do
			piece(
				"Strut",
				Vector3.new(0.26, 1.0, 0.26),
				CFrame.new(x, 0.72, z),
				P.TimberDark,
				Enum.Material.Wood
			)
		end
		piece(
			"SideRail",
			Vector3.new(0.22, 0.72, railLen),
			CFrame.new(x * 1.08, 1.78, 0.2),
			if solo then P.TimberWarm else P.AwningRed,
			Enum.Material.Wood
		)
		piece(
			"RailTrim",
			Vector3.new(0.26, 0.14, railLen + 0.1),
			CFrame.new(x * 1.08, 2.18, 0.2),
			P.Brass,
			Enum.Material.Metal
		)
	end

	-- Plank deck, sculpted backrest, and front dashboard
	piece(
		"Deck",
		Vector3.new(deckWidth, 0.34, deckLen),
		CFrame.new(0, 1.25, 0.15),
		P.TimberWarm,
		Enum.Material.WoodPlanks
	)
	piece(
		"FrontDash",
		Vector3.new(deckWidth, 1.1, 0.28),
		CFrame.new(0, 1.82, dashZ) * CFrame.Angles(math.rad(-14), 0, 0),
		if solo then P.SlateDark else P.AwningRed,
		Enum.Material.Wood
	)
	piece(
		"DashTrim",
		Vector3.new(deckWidth + 0.15, 0.16, 0.34),
		CFrame.new(0, 2.4, dashZ - 0.14),
		P.Brass,
		Enum.Material.Metal
	)
	piece(
		"Backrest",
		Vector3.new(deckWidth, if solo then 1.55 else 1.9, 0.32),
		CFrame.new(0, if solo then 2.15 else 2.35, backZ) * CFrame.Angles(math.rad(10), 0, 0),
		if solo then P.TimberDark else P.AwningRed,
		Enum.Material.Wood
	)
	piece(
		"BackTrim",
		Vector3.new(deckWidth + 0.15, 0.18, 0.38),
		CFrame.new(0, if solo then 2.95 else 3.3, backZ + 0.15),
		P.Brass,
		Enum.Material.Metal
	)

	if solo then
		-- Single scout leather seat cushion + solo field pack + 1 bow lantern
		piece(
			"ScoutSeat",
			Vector3.new(1.5, 0.36, 1.4),
			CFrame.new(0, 1.58, 0.2),
			Color3.fromRGB(118, 72, 46),
			Enum.Material.Leather
		)
		piece(
			"SoloPack",
			Vector3.new(1.25, 0.9, 1.05),
			CFrame.new(0, 1.85, 1.35),
			P.Plank,
			Enum.Material.WoodPlanks
		)
		BuildKit.BuildFramedLantern(
			sled,
			base * CFrame.new(0, 2.92, dashZ - 0.18),
			0.72,
			P.Gold,
			true,
			0.95,
			9
		)
	else
		-- Two transverse scout benches + expedition cargo crate, sack, fur roll + twin bow lanterns
		for idx, zBench in { -1.15, 0.3 } do
			piece(
				`ScoutBench_{idx}`,
				Vector3.new(deckWidth - 0.35, 0.36, 0.85),
				CFrame.new(0, 1.62, zBench),
				P.TimberWarm,
				Enum.Material.WoodPlanks
			)
		end
		piece(
			"CargoCrate",
			Vector3.new(1.5, 1.2, 1.45),
			CFrame.new(-0.7, 2.0, 1.8),
			P.Plank,
			Enum.Material.WoodPlanks
		)
		piece(
			"CargoSack",
			Vector3.new(1.35, 1.15, 1.35),
			CFrame.new(0.8, 1.95, 1.75),
			Color3.fromRGB(148, 118, 86),
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		piece(
			"FurRoll",
			Vector3.new(2.3, 0.68, 0.68),
			CFrame.new(0, 1.74, -2.05) * CFrame.Angles(0, math.rad(4), 0),
			Color3.fromRGB(168, 146, 122),
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
		for idx, xLamp in { -1.1, 1.1 } do
			BuildKit.BuildFramedLantern(
				sled,
				base * CFrame.new(xLamp, 2.92, dashZ - 0.16),
				0.68,
				P.Gold,
				idx == 1,
				1.1,
				11
			)
		end
	end

	sled.Parent = parent
	return sled
end

-- Handcrafted North Pole Hearth Brazier: staggered hand-laid fieldstone masonry ring,
-- forged wrought-iron cradle & brass crown, mounded ash + glowing ember-coal bed, charred
-- firewood pyre with glowing inner tips, 7 sculpted animated flame tongues, 4-layer modern
-- ParticleEmitter stack (core flames, outer licks, rising sparks, woodsmoke), and dual warm lights.
function BuildKit.BuildFirePit(parent: Instance, position: Vector3, radius: number): BasePart
	local model = Instance.new("Model")
	model.Name = "WarmingBrazier"

	-- Outer stone step apron + inner recessed masonry basin + coping lip
	BuildKit.MakePart({
		Name = "BrazierApron",
		Size = Vector3.new(0.68, radius * 2.74, radius * 2.74),
		CFrame = CFrame.new(position + Vector3.new(0, 0.34, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	BuildKit.MakePart({
		Name = "FirePitStones",
		Size = Vector3.new(1.55, radius * 2.02, radius * 2.02),
		CFrame = CFrame.new(position + Vector3.new(0, 0.88, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.SlateDark,
		Material = Enum.Material.Cobblestone,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	-- Twelve staggered hand-laid carved fieldstone masonry blocks ringing the basin
	local stoneCount = 12
	local stoneR = radius * 1.02
	for i = 0, stoneCount - 1 do
		local a = (i / stoneCount) * math.pi * 2
		local hVar = if i % 2 == 0 then 1.72 else 1.56
		local rVar = stoneR + (if i % 3 == 0 then 0.08 else 0)
		local stonePos = position
			+ Vector3.new(math.cos(a) * rVar, hVar * 0.5 + 0.14, math.sin(a) * rVar)
		BuildKit.MakePart({
			Name = `MasonryStone_{i}`,
			Size = Vector3.new(radius * 0.54, hVar, 0.88),
			CFrame = CFrame.lookAt(stonePos, Vector3.new(position.X, stonePos.Y, position.Z)),
			Color = if i % 2 == 0 then P.Slate else Color3.fromRGB(76, 88, 106),
			Material = Enum.Material.Cobblestone,
			CanCollide = false,
			Parent = model,
		})
	end
	BuildKit.MakePart({
		Name = "BrazierBrassBand",
		Size = Vector3.new(0.24, radius * 2.24, radius * 2.24),
		CFrame = CFrame.new(position + Vector3.new(0, 1.56, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = P.Brass,
		Material = Enum.Material.Metal,
		Shape = Enum.PartType.Cylinder,
		CanCollide = false,
		Parent = model,
	})

	-- Eight forged wrought-iron cradle posts, curved ribs, brass finials & iron fire-grate ring
	local grateR = radius * 1.0
	local chordLen = 2 * grateR * math.sin(math.pi / 8) + 0.16
	for i = 0, 7 do
		local a = i * (math.pi * 0.25)
		local nextA = (i + 1) * (math.pi * 0.25)
		local p1 = position + Vector3.new(math.cos(a) * grateR, 2.38, math.sin(a) * grateR)
		local p2 = position + Vector3.new(math.cos(nextA) * grateR, 2.38, math.sin(nextA) * grateR)
		local rimPos = position + Vector3.new(math.cos(a) * grateR, 2.04, math.sin(a) * grateR)
		BuildKit.MakePart({
			Name = "IronPost",
			Size = Vector3.new(0.32, 1.05, 0.32),
			CFrame = CFrame.new(rimPos),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		-- Angled inward iron cradle rib cradling the fire logs
		local ribMid = position
			+ Vector3.new(math.cos(a) * (grateR * 0.78), 1.92, math.sin(a) * (grateR * 0.78))
		BuildKit.MakePart({
			Name = `CradleRib_{i}`,
			Size = Vector3.new(0.18, 0.2, grateR * 0.44),
			CFrame = CFrame.lookAt(ribMid, Vector3.new(position.X, 1.62, position.Z)),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
		if i % 2 == 0 then
			BuildKit.MakePart({
				Name = "PostFinial",
				Size = Vector3.new(0.44, 0.44, 0.44),
				CFrame = CFrame.new(rimPos + Vector3.new(0, 0.62, 0)),
				Color = P.Brass,
				Material = Enum.Material.Metal,
				CanCollide = false,
				Shape = Enum.PartType.Ball,
				Parent = model,
			})
			local buttressPos = position
				+ Vector3.new(math.cos(a) * (radius * 1.18), 0.78, math.sin(a) * (radius * 1.18))
			BuildKit.MakePart({
				Name = "StoneButtress",
				Size = Vector3.new(1.12, 1.38, 1.12),
				CFrame = CFrame.new(buttressPos) * CFrame.Angles(0, -a, 0),
				Color = P.SlateDark,
				Material = Enum.Material.Slate,
				CanCollide = false,
				Parent = model,
			})
		end
		BuildKit.MakePart({
			Name = `GrateRing_{i}`,
			Size = Vector3.new(0.22, 0.22, chordLen),
			CFrame = CFrame.lookAt((p1 + p2) * 0.5, p2),
			Color = P.Iron,
			Material = Enum.Material.Metal,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Mounded dark charcoal & ash bed anchoring the coals
	BuildKit.MakePart({
		Name = "CharcoalBed",
		Size = Vector3.new(0.65, radius * 1.72, radius * 1.72),
		CFrame = CFrame.new(position + Vector3.new(0, 1.58, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(32, 26, 26),
		Material = Enum.Material.Basalt,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})

	-- Deep glowing ember core + 14 faceted incandescent coal chunks nestled in the ash
	local core = BuildKit.MakePart({
		Name = "FirePitEmbers",
		Size = Vector3.new(0.58, radius * 1.15, radius * 1.15),
		CFrame = CFrame.new(position + Vector3.new(0, 1.72, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color = Color3.fromRGB(238, 92, 6),
		Material = Enum.Material.Neon,
		CanCollide = false,
		Shape = Enum.PartType.Cylinder,
		Parent = model,
	})
	local coalPalette = {
		Color3.fromRGB(224, 58, 4),
		Color3.fromRGB(246, 112, 8),
		Color3.fromRGB(255, 174, 22),
	}
	for i = 0, 13 do
		local a = (i / 14) * math.pi * 2 + (i % 3) * 0.14
		local dist = radius * (if i < 5 then 0.24 else 0.56 + (i % 3) * 0.08)
		local coalSz = 0.48 + (i % 3) * 0.15
		BuildKit.MakePart({
			Name = `GlowingCoal_{i}`,
			Size = Vector3.new(coalSz, coalSz * 0.62, coalSz * 0.88),
			CFrame = CFrame.new(
				position
					+ Vector3.new(
						math.cos(a) * dist,
						1.84 + (if i < 5 then 0.16 else 0.03),
						math.sin(a) * dist
					)
			) * CFrame.Angles(math.rad(14 * (i % 3)), a, math.rad(18 * ((i + 1) % 3))),
			Color = coalPalette[(i % #coalPalette) + 1],
			Material = Enum.Material.Neon,
			CanCollide = false,
			Parent = model,
		})
	end

	-- Six low-slung charred firewood logs seated snugly inside the wrought-iron cradle
	for i = 0, 5 do
		local a = i * (math.pi / 3) + 0.22
		local logCF = CFrame.new(position + Vector3.new(0, 1.88, 0))
			* CFrame.Angles(0, a, math.rad(17))
		BuildKit.MakePart({
			Name = `FireLog_{i}`,
			Size = Vector3.new(radius * 1.38, 0.56, 0.56),
			CFrame = logCF,
			Color = Color3.fromRGB(40, 24, 18),
			Material = Enum.Material.Wood,
			CanCollide = false,
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
		-- Glowing scorched char seam deep inside the log junction
		BuildKit.MakePart({
			Name = `LogEmberTip_{i}`,
			Size = Vector3.new(radius * 0.34, 0.59, 0.59),
			CFrame = logCF,
			Color = Color3.fromRGB(238, 86, 6),
			Material = Enum.Material.Neon,
			Transparency = 0.2,
			CanCollide = false,
			Shape = Enum.PartType.Cylinder,
			Parent = model,
		})
	end

	-- Eleven sculpted, organic teardrop flame tongues (golden heart grazing the kettle bottom,
	-- roaring amber mid-crown, deep furnace-orange outer licks — smoothly animated on client
	-- every frame and seamlessly blended with the 4-layer ParticleEmitter fire stack).
	local flameSpecs = {
		-- Central molten-gold heart grazing the bottom of the hanging kettle
		{
			Off = Vector3.new(0, 2.95, 0),
			Size = Vector3.new(1.55, 2.85, 1.55),
			Rot = Vector3.new(3, 12, -3),
			Color = Color3.fromRGB(255, 224, 62),
			Trans = 0.2,
			Phase = 0.0,
		},
		-- Secondary bright golden twin licking up alongside the heart
		{
			Off = Vector3.new(0.28, 2.82, 0.22),
			Size = Vector3.new(1.22, 2.55, 1.22),
			Rot = Vector3.new(7, 74, -8),
			Color = Color3.fromRGB(255, 202, 36),
			Trans = 0.26,
			Phase = 0.7,
		},
		-- Four roaring amber mid-crown plumes swirling around the logs
		{
			Off = Vector3.new(-0.72, 2.7, 0.44),
			Size = Vector3.new(1.28, 2.55, 1.28),
			Rot = Vector3.new(12, 48, 15),
			Color = Color3.fromRGB(255, 164, 16),
			Trans = 0.3,
			Phase = 1.4,
		},
		{
			Off = Vector3.new(0.74, 2.68, -0.36),
			Size = Vector3.new(1.24, 2.48, 1.24),
			Rot = Vector3.new(-13, 132, -14),
			Color = Color3.fromRGB(255, 154, 14),
			Trans = 0.3,
			Phase = 2.2,
		},
		{
			Off = Vector3.new(0.16, 2.62, 0.78),
			Size = Vector3.new(1.16, 2.35, 1.16),
			Rot = Vector3.new(16, 215, -6),
			Color = Color3.fromRGB(255, 144, 12),
			Trans = 0.34,
			Phase = 3.1,
		},
		{
			Off = Vector3.new(-0.36, 2.6, -0.76),
			Size = Vector3.new(1.16, 2.3, 1.16),
			Rot = Vector3.new(-16, 290, 10),
			Color = Color3.fromRGB(252, 136, 10),
			Trans = 0.34,
			Phase = 3.9,
		},
		-- Five deep furnace-orange outer licking tongues hugging the charred logs
		{
			Off = Vector3.new(1.08, 2.38, 0.54),
			Size = Vector3.new(1.04, 1.95, 1.04),
			Rot = Vector3.new(14, 82, -20),
			Color = Color3.fromRGB(244, 102, 8),
			Trans = 0.4,
			Phase = 4.6,
		},
		{
			Off = Vector3.new(-1.1, 2.36, -0.24),
			Size = Vector3.new(1.02, 1.9, 1.02),
			Rot = Vector3.new(-9, 172, 20),
			Color = Color3.fromRGB(242, 96, 8),
			Trans = 0.4,
			Phase = 5.3,
		},
		{
			Off = Vector3.new(-0.84, 2.34, 0.9),
			Size = Vector3.new(0.96, 1.8, 0.96),
			Rot = Vector3.new(18, 118, 15),
			Color = Color3.fromRGB(238, 88, 6),
			Trans = 0.42,
			Phase = 6.1,
		},
		{
			Off = Vector3.new(0.86, 2.32, -0.9),
			Size = Vector3.new(0.96, 1.75, 0.96),
			Rot = Vector3.new(-18, 245, -15),
			Color = Color3.fromRGB(238, 86, 6),
			Trans = 0.42,
			Phase = 6.8,
		},
		{
			Off = Vector3.new(-0.08, 2.28, -1.14),
			Size = Vector3.new(0.92, 1.68, 0.92),
			Rot = Vector3.new(-21, 340, 4),
			Color = Color3.fromRGB(232, 78, 6),
			Trans = 0.44,
			Phase = 7.5,
		},
	}
	for idx, spec in flameSpecs do
		local tongueCF = CFrame.new(position + spec.Off)
			* CFrame.Angles(math.rad(spec.Rot.X), math.rad(spec.Rot.Y), math.rad(spec.Rot.Z))
		local tongue = BuildKit.MakePart({
			Name = `FlameTongue_{idx}`,
			Size = spec.Size,
			CFrame = tongueCF,
			Color = spec.Color,
			Material = Enum.Material.Neon,
			Transparency = spec.Trans,
			CanCollide = false,
			Parent = model,
		})
		tongue.CanQuery = false
		tongue:SetAttribute("FlamePhase", spec.Phase)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = tongue
	end

	-- Dual warm hearth lighting: hero shadow-casting core + soft golden upper fill
	local light = Instance.new("PointLight")
	light.Name = "HearthMainLight"
	light.Color = Color3.fromRGB(255, 164, 52)
	light.Brightness = 6.2
	light.Range = 68
	light.Shadows = true
	light.Parent = core

	local upperAnchor = BuildKit.MakePart({
		Name = "FlameFillAnchor",
		Size = Vector3.new(0.6, 0.6, 0.6),
		CFrame = CFrame.new(position + Vector3.new(0, 3.35, 0)),
		Color = P.Amber,
		Material = Enum.Material.SmoothPlastic,
		Transparency = 1,
		CanCollide = false,
		Parent = model,
	})
	upperAnchor.CanQuery = false
	local upperLight = Instance.new("PointLight")
	upperLight.Name = "HearthWarmBounce"
	upperLight.Color = Color3.fromRGB(255, 190, 86)
	upperLight.Brightness = 2.6
	upperLight.Range = 36
	upperLight.Shadows = false
	upperLight.Parent = upperAnchor

	-- 4-layer modern ParticleEmitter stack for rich, living stylized fire
	-- Layer 1: Bright golden-white heart flames
	local coreFlames = Instance.new("ParticleEmitter")
	coreFlames.Name = "CoreFlames"
	coreFlames.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 246, 178)),
		ColorSequenceKeypoint.new(0.45, Color3.fromRGB(255, 184, 54)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(238, 92, 18)),
	})
	coreFlames.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.25, 1.65),
		NumberSequenceKeypoint.new(0.75, 1.05),
		NumberSequenceKeypoint.new(1, 0),
	})
	coreFlames.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.7, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	coreFlames.Squash = NumberSequence.new(0.45)
	coreFlames.Lifetime = NumberRange.new(0.45, 0.85)
	coreFlames.Rate = 28
	coreFlames.Speed = NumberRange.new(3.5, 6.8)
	coreFlames.SpreadAngle = Vector2.new(14, 14)
	coreFlames.RotSpeed = NumberRange.new(-60, 60)
	coreFlames.Drag = 2.0
	coreFlames.Acceleration = Vector3.new(1.5, 7.5, 0.8)
	coreFlames.LightEmission = 1
	coreFlames.Parent = core

	-- Layer 2: Deeper amber-orange outer flame licks
	local outerFlames = Instance.new("ParticleEmitter")
	outerFlames.Name = "OuterFlames"
	outerFlames.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 154, 34)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(232, 82, 16)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(168, 38, 12)),
	})
	outerFlames.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.8),
		NumberSequenceKeypoint.new(0.35, 1.95),
		NumberSequenceKeypoint.new(1, 0),
	})
	outerFlames.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.75, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	outerFlames.Squash = NumberSequence.new(0.35)
	outerFlames.Lifetime = NumberRange.new(0.55, 1.05)
	outerFlames.Rate = 22
	outerFlames.Speed = NumberRange.new(3.0, 6.2)
	outerFlames.SpreadAngle = Vector2.new(26, 26)
	outerFlames.RotSpeed = NumberRange.new(-90, 90)
	outerFlames.Drag = 1.6
	outerFlames.Acceleration = Vector3.new(2.4, 6.2, 1.2)
	outerFlames.LightEmission = 0.9
	outerFlames.Parent = core

	-- Layer 3: Crisp rising golden-orange ember sparks drifting into the Arctic night
	local embers = Instance.new("ParticleEmitter")
	embers.Name = "RisingEmbers"
	embers.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 232, 124)),
		ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 148, 36)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 78, 18)),
	})
	embers.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.28),
		NumberSequenceKeypoint.new(0.7, 0.16),
		NumberSequenceKeypoint.new(1, 0),
	})
	embers.Lifetime = NumberRange.new(1.5, 3.0)
	embers.Rate = 32
	embers.Speed = NumberRange.new(4.5, 11.5)
	embers.SpreadAngle = Vector2.new(32, 32)
	embers.Acceleration = Vector3.new(3.2, 3.8, 1.4)
	embers.Drag = 0.6
	embers.LightEmission = 1
	embers.Parent = core

	-- Layer 4: Soft atmospheric woodsmoke plume curling upward into the blue-hour sky
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "HearthSmoke"
	smoke.Color = ColorSequence.new(Color3.fromRGB(142, 162, 192), Color3.fromRGB(72, 92, 124))
	smoke.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.2),
		NumberSequenceKeypoint.new(0.5, 2.8),
		NumberSequenceKeypoint.new(1, 4.4),
	})
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.84),
		NumberSequenceKeypoint.new(0.4, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(2.4, 3.8)
	smoke.Rate = 7
	smoke.Speed = NumberRange.new(2.8, 4.8)
	smoke.SpreadAngle = Vector2.new(14, 14)
	smoke.Acceleration = Vector3.new(2.2, 1.2, 1.0)
	smoke.LightEmission = 0
	smoke.Parent = upperAnchor

	model.Parent = parent
	return core
end

return BuildKit
