--!strict
-- Controls the Corrupted Nutcracker Stalker that prowls outside the Hearth's firelight at Night.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SurvivalMath = require(Shared:WaitForChild("SurvivalMath"))

export type StalkerCallbacks = {
	GetNightNumber: () -> number,
	GetHearthFire: () -> number,
	IsPlayerDowned: (player: Player) -> boolean,
	CanTargetPlayer: ((player: Player) -> boolean)?,
	OnPlayerStruck: (player: Player) -> (),
	OnWarnPlayer: (player: Player) -> (),
	OnRepelled: () -> (),
}

local StalkerService = {}

local stalkerModel: Model? = nil
local stalkerRoot: BasePart? = nil
local isActive = false
local lastAttackTime: { [Player]: number } = {}
local lastWarnTime: { [Player]: number } = {}
local lastRepelCue = 0
local patrolAngle = 0
local marchPhase = 0

local function addStalkerPart(
	model: Model,
	root: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.Color = color
	part.Material = material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.CFrame = root.CFrame * offset
	part.Parent = model
	return part
end

local function addStalkerWedge(
	model: Model,
	root: BasePart,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.Anchored = true
	wedge.CanCollide = false
	wedge.CanQuery = false
	wedge.Color = color
	wedge.Material = material
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.CFrame = root.CFrame * offset
	wedge.Parent = model
	return wedge
end

local function buildStalkerModel(parent: Instance): (Model, BasePart)
	local model = Instance.new("Model")
	model.Name = "CorruptedNutcracker"

	local COAT_RED = Color3.fromRGB(122, 22, 36)
	local COAT_DARK = Color3.fromRGB(36, 16, 24)
	local BRASS = Color3.fromRGB(196, 152, 74)
	local WOOD_PALE = Color3.fromRGB(214, 204, 212)
	local SHAKO_BLACK = Color3.fromRGB(20, 18, 26)
	local CRIMSON_EYE = Color3.fromRGB(255, 42, 85)
	local IVORY = Color3.fromRGB(240, 238, 234)
	local upright = CFrame.Angles(0, 0, math.rad(90))

	-- Cinched ceremonial waist/torso core (root sits at y = 4.5; boots touch y = 0)
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(2.35, 3.2, 1.52)
	root.Anchored = true
	root.CanCollide = false
	root.Color = COAT_RED
	root.Material = Enum.Material.Fabric
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.CFrame = CFrame.new(Config.StalkerSpawnRadius, 4.5, 0)
	root.Parent = model

	-- Flared upper chest + lower ceremonial coat-tails + leather belt & buckle
	addStalkerPart(
		model,
		root,
		"UpperChest",
		Vector3.new(2.96, 1.5, 1.74),
		CFrame.new(0, 0.85, 0),
		COAT_RED,
		Enum.Material.Fabric
	)
	addStalkerPart(
		model,
		root,
		"CoatSkirt",
		Vector3.new(2.76, 1.15, 1.78),
		CFrame.new(0, -1.42, 0.06),
		COAT_DARK,
		Enum.Material.Fabric
	)
	-- Tattered crimson ceremonial coat tails flaring behind the legs (unmistakable 3/4 silhouette)
	for _, xSide in { -0.78, 0.78 } do
		addStalkerWedge(
			model,
			root,
			"CoatTailMain",
			Vector3.new(1.18, 2.45, 0.78),
			CFrame.new(xSide, -2.25, 0.96) * CFrame.Angles(math.rad(-14), 0, math.rad(xSide * -6)),
			COAT_RED,
			Enum.Material.Fabric
		)
		addStalkerPart(
			model,
			root,
			"CoatTailHem",
			Vector3.new(1.22, 0.16, 0.24),
			CFrame.new(xSide, -3.32, 1.24) * CFrame.Angles(math.rad(-14), 0, math.rad(xSide * -6)),
			BRASS,
			Enum.Material.Metal
		)
	end
	-- Tarnished brass clockwork winding key protruding from the Nutcracker's back
	addStalkerPart(
		model,
		root,
		"ClockworkStem",
		Vector3.new(0.28, 0.28, 1.45),
		CFrame.new(0, 0.55, 1.38),
		BRASS,
		Enum.Material.Metal
	)
	for _, ySign in { -0.62, 0.62 } do
		addStalkerPart(
			model,
			root,
			"ClockworkKeyLoop",
			Vector3.new(0.24, 0.92, 0.92),
			CFrame.new(0, 0.55 + ySign, 2.15),
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end
	-- Frost-crusted snow dust clinging to the brass epaulettes
	for _, xSide in { -1, 1 } do
		addStalkerPart(
			model,
			root,
			"ShoulderFrost",
			Vector3.new(0.95, 0.18, 1.12),
			CFrame.new(xSide * 1.72, 1.9, 0.08),
			Color3.fromRGB(224, 238, 250),
			Enum.Material.Snow
		)
	end
	addStalkerPart(
		model,
		root,
		"Belt",
		Vector3.new(2.72, 0.48, 1.68),
		CFrame.new(0, -0.82, 0),
		SHAKO_BLACK,
		Enum.Material.Leather
	)
	addStalkerPart(
		model,
		root,
		"BeltBuckle",
		Vector3.new(0.74, 0.62, 0.22),
		CFrame.new(0, -0.82, -0.86),
		BRASS,
		Enum.Material.Metal
	)

	-- Diagonal brass cross-sash, chest frogs, coat lapels, and double-row brass buttons
	addStalkerPart(
		model,
		root,
		"CrossSash",
		Vector3.new(0.38, 2.8, 0.16),
		CFrame.new(0, 0.45, -0.88) * CFrame.Angles(0, 0, math.rad(-38)),
		BRASS,
		Enum.Material.Metal
	)
	for _, yFrog in { -0.25, 0.35, 0.95, 1.42 } do
		addStalkerPart(
			model,
			root,
			"ChestFrog",
			Vector3.new(1.36, 0.14, 0.14),
			CFrame.new(0, yFrog, -0.9),
			BRASS,
			Enum.Material.Metal
		)
		for _, xBtn in { -0.68, 0.68 } do
			addStalkerPart(
				model,
				root,
				"CoatButton",
				Vector3.new(0.16, 0.26, 0.26),
				CFrame.new(xBtn, yFrog, -0.9) * CFrame.Angles(0, math.rad(90), 0),
				BRASS,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
	end
	for _, xSide in { -1, 1 } do
		addStalkerPart(
			model,
			root,
			"CoatLapel",
			Vector3.new(0.42, 1.65, 0.18),
			CFrame.new(xSide * 1.08, 0.72, -0.84) * CFrame.Angles(0, 0, math.rad(xSide * -10)),
			COAT_DARK,
			Enum.Material.Fabric
		)
	end

	-- Articulated cylindrical legs & tall polished ceremonial boots (bottom touches world y = 0)
	for _, xSide in { -0.76, 0.76 } do
		addStalkerPart(
			model,
			root,
			"HipJoint",
			Vector3.new(0.86, 0.86, 0.86),
			CFrame.new(xSide, -1.55, 0),
			COAT_DARK,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		addStalkerPart(
			model,
			root,
			"Leg",
			Vector3.new(1.5, 0.9, 0.9),
			CFrame.new(xSide, -2.25, 0) * upright,
			COAT_DARK,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		addStalkerPart(
			model,
			root,
			"KneeCap",
			Vector3.new(0.88, 0.88, 0.88),
			CFrame.new(xSide, -2.95, -0.04),
			SHAKO_BLACK,
			Enum.Material.Leather,
			Enum.PartType.Ball
		)
		addStalkerPart(
			model,
			root,
			"BootShaft",
			Vector3.new(1.45, 0.98, 0.98),
			CFrame.new(xSide, -3.72, 0) * upright,
			SHAKO_BLACK,
			Enum.Material.Leather,
			Enum.PartType.Cylinder
		)
		addStalkerPart(
			model,
			root,
			"BootCuff",
			Vector3.new(0.24, 1.1, 1.1),
			CFrame.new(xSide, -3.05, 0) * upright,
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addStalkerPart(
			model,
			root,
			"BootSole",
			Vector3.new(1.0, 0.42, 1.38),
			CFrame.new(xSide, -4.29, -0.22),
			SHAKO_BLACK,
			Enum.Material.Leather
		)
		addStalkerPart(
			model,
			root,
			"BootToe",
			Vector3.new(0.92, 0.56, 0.72),
			CFrame.new(xSide, -4.22, -0.78),
			SHAKO_BLACK,
			Enum.Material.Leather,
			Enum.PartType.Ball
		)
	end

	-- Brass epaulettes + jointed cylindrical sleeves + flared brass cuffs + carved claw hands
	for _, xSide in { -1, 1 } do
		addStalkerPart(
			model,
			root,
			"Epaulette",
			Vector3.new(1.18, 0.36, 1.48),
			CFrame.new(xSide * 1.72, 1.68, 0),
			BRASS,
			Enum.Material.Metal
		)
		addStalkerPart(
			model,
			root,
			"EpauletteRoll",
			Vector3.new(1.5, 0.34, 0.34),
			CFrame.new(xSide * 2.22, 1.6, 0) * CFrame.Angles(0, math.rad(90), 0),
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addStalkerPart(
			model,
			root,
			"ShoulderJoint",
			Vector3.new(0.96, 0.96, 0.96),
			CFrame.new(xSide * 1.78, 1.28, 0),
			COAT_RED,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		addStalkerPart(
			model,
			root,
			"UpperArm",
			Vector3.new(1.75, 0.84, 0.84),
			CFrame.new(xSide * 1.98, 0.38, -0.1)
				* CFrame.Angles(math.rad(-8), 0, math.rad(xSide * 10))
				* upright,
			COAT_RED,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
		addStalkerPart(
			model,
			root,
			"ElbowJoint",
			Vector3.new(0.86, 0.86, 0.86),
			CFrame.new(xSide * 2.12, -0.48, -0.22),
			COAT_DARK,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		addStalkerPart(
			model,
			root,
			"Forearm",
			Vector3.new(1.55, 0.88, 0.88),
			CFrame.new(xSide * 2.18, -1.25, -0.52)
				* CFrame.Angles(math.rad(-26), 0, math.rad(xSide * 4))
				* upright,
			COAT_RED,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
		addStalkerPart(
			model,
			root,
			"CuffRing",
			Vector3.new(0.28, 1.04, 1.04),
			CFrame.new(xSide * 2.22, -1.82, -0.82)
				* CFrame.Angles(math.rad(-26), 0, math.rad(xSide * 4))
				* upright,
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addStalkerPart(
			model,
			root,
			"Hand",
			Vector3.new(0.72, 0.82, 0.72),
			CFrame.new(xSide * 2.24, -2.14, -0.98),
			WOOD_PALE,
			Enum.Material.Wood,
			Enum.PartType.Ball
		)
		addStalkerPart(
			model,
			root,
			"HandClaws",
			Vector3.new(0.48, 0.56, 0.24),
			CFrame.new(xSide * 2.24, -2.52, -1.12) * CFrame.Angles(math.rad(18), 0, 0),
			WOOD_PALE,
			Enum.Material.Wood
		)
	end

	-- Crisp raised white ceremonial collar / gorget separating chest from head
	addStalkerPart(
		model,
		root,
		"CollarTrim",
		Vector3.new(0.42, 2.34, 2.34),
		CFrame.new(0, 1.78, 0) * upright,
		IVORY,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)

	-- Lathe-turned wooden Nutcracker head, recessed eye sockets, furrowed brows, nose, cheek grooves & teeth
	local head = addStalkerPart(
		model,
		root,
		"Head",
		Vector3.new(2.15, 2.24, 2.24),
		CFrame.new(0, 2.95, 0) * upright,
		WOOD_PALE,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	addStalkerPart(
		model,
		root,
		"EyeSocket",
		Vector3.new(1.44, 0.42, 0.28),
		CFrame.new(0, 3.2, -1.0),
		SHAKO_BLACK,
		Enum.Material.Wood
	)
	-- Sculpted hooked nose
	addStalkerWedge(
		model,
		root,
		"Nose",
		Vector3.new(0.36, 0.58, 0.42),
		CFrame.new(0, 2.94, -1.2) * CFrame.Angles(math.pi, 0, 0),
		Color3.fromRGB(194, 180, 188),
		Enum.Material.Wood
	)
	addStalkerPart(
		model,
		root,
		"JawPlate",
		Vector3.new(1.38, 0.7, 0.24),
		CFrame.new(0, 2.26, -1.06),
		SHAKO_BLACK,
		Enum.Material.Wood
	)
	for _, xTooth in { -0.46, -0.16, 0.16, 0.46 } do
		addStalkerPart(
			model,
			root,
			"Tooth",
			Vector3.new(0.24, 0.48, 0.14),
			CFrame.new(xTooth, 2.28, -1.16),
			IVORY,
			Enum.Material.Wood
		)
	end
	for _, xSide in { -1, 1 } do
		-- Recessed vertical Nutcracker jaw-hinge cheek grooves
		addStalkerPart(
			model,
			root,
			"JawGroove",
			Vector3.new(0.14, 0.96, 0.24),
			CFrame.new(xSide * 0.76, 2.38, -0.95),
			SHAKO_BLACK,
			Enum.Material.Wood
		)
		-- Swept tapered white mustache
		addStalkerWedge(
			model,
			root,
			"Mustache",
			Vector3.new(0.22, 0.28, 0.92),
			CFrame.new(xSide * 0.5, 2.64, -1.14)
				* CFrame.Angles(0, math.rad(xSide * 90), math.rad(xSide * -16)),
			IVORY,
			Enum.Material.Fabric
		)
		-- Overhanging angled furrowed brows casting shadow above the glowing eyes
		addStalkerWedge(
			model,
			root,
			"FurrowedBrow",
			Vector3.new(0.68, 0.28, 0.36),
			CFrame.new(xSide * 0.48, 3.44, -1.14)
				* CFrame.Angles(math.rad(16), 0, math.rad(xSide * -18)),
			Color3.fromRGB(40, 24, 30),
			Enum.Material.Wood
		)
	end
	addStalkerWedge(
		model,
		root,
		"ChinBeard",
		Vector3.new(0.92, 0.56, 0.24),
		CFrame.new(0, 1.88, -1.06) * CFrame.Angles(math.pi, 0, 0),
		IVORY,
		Enum.Material.Fabric
	)

	-- Tall flared cylindrical ceremonial Shako hat with brim, visor, brass crown band & crimson plume
	addStalkerPart(
		model,
		root,
		"ShakoBrim",
		Vector3.new(0.28, 2.75, 2.75),
		CFrame.new(0, 4.02, 0) * upright,
		SHAKO_BLACK,
		Enum.Material.Leather,
		Enum.PartType.Cylinder
	)
	addStalkerPart(
		model,
		root,
		"ShakoVisor",
		Vector3.new(2.35, 0.22, 1.15),
		CFrame.new(0, 3.92, -1.24) * CFrame.Angles(math.rad(14), 0, 0),
		SHAKO_BLACK,
		Enum.Material.Leather
	)
	addStalkerPart(
		model,
		root,
		"ShakoBase",
		Vector3.new(1.35, 2.28, 2.28),
		CFrame.new(0, 4.75, 0) * upright,
		SHAKO_BLACK,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addStalkerPart(
		model,
		root,
		"ShakoCrown",
		Vector3.new(1.15, 2.64, 2.64),
		CFrame.new(0, 5.75, 0) * upright,
		SHAKO_BLACK,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addStalkerPart(
		model,
		root,
		"ShakoBrassBand",
		Vector3.new(0.24, 2.72, 2.72),
		CFrame.new(0, 6.22, 0) * upright,
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addStalkerPart(
		model,
		root,
		"ShakoCrest",
		Vector3.new(0.8, 0.8, 0.22),
		CFrame.new(0, 5.25, -1.32) * CFrame.Angles(0, 0, math.rad(45)),
		BRASS,
		Enum.Material.Metal
	)
	addStalkerPart(
		model,
		root,
		"ShakoPlumeStem",
		Vector3.new(1.35, 0.62, 0.62),
		CFrame.new(0, 6.72, -0.5) * CFrame.Angles(math.rad(-14), 0, 0) * upright,
		Color3.fromRGB(168, 24, 48),
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addStalkerPart(
		model,
		root,
		"ShakoPlumeTip",
		Vector3.new(0.76, 0.76, 0.76),
		CFrame.new(0, 7.25, -0.66),
		Color3.fromRGB(186, 28, 54),
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)

	-- Piercing crimson eyes cutting through the blizzard fog (#FF2A55 Predator signature ONLY)
	for _, xOffset in { -0.44, 0.44 } do
		addStalkerPart(
			model,
			root,
			if xOffset < 0 then "LeftEye" else "RightEye",
			Vector3.new(0.42, 0.24, 0.22),
			CFrame.new(xOffset, 3.18, -1.1),
			CRIMSON_EYE,
			Enum.Material.Neon
		)
	end

	local eerieLight = Instance.new("PointLight")
	eerieLight.Color = CRIMSON_EYE
	eerieLight.Brightness = 2.6
	eerieLight.Range = 24
	eerieLight.Shadows = false
	eerieLight.Parent = head

	local mist = Instance.new("ParticleEmitter")
	mist.Color = ColorSequence.new(Color3.fromRGB(24, 14, 30), Color3.fromRGB(160, 24, 58))
	mist.Size = NumberSequence.new(1.8, 3.8)
	mist.Transparency = NumberSequence.new(0.45, 1)
	mist.Lifetime = NumberRange.new(0.7, 1.4)
	mist.Rate = 20
	mist.Speed = NumberRange.new(1, 3.2)
	mist.Parent = root

	model.PrimaryPart = root
	model.Parent = parent
	return model, root
end

local function moveStalkerTo(targetCFrame: CFrame)
	if not stalkerModel then
		return
	end
	stalkerModel:PivotTo(targetCFrame)
end

function StalkerService.IsActive(): boolean
	return isActive
end

function StalkerService.GetDistanceTo(position: Vector3): number?
	if not isActive or not stalkerRoot then
		return nil
	end
	return (stalkerRoot.Position - position).Magnitude
end

function StalkerService.SetActive(active: boolean, worldFolder: Folder)
	if active == isActive then
		return
	end
	isActive = active

	if active then
		if not stalkerModel or stalkerModel.Parent == nil then
			local model, root = buildStalkerModel(worldFolder)
			stalkerModel = model
			stalkerRoot = root
		end
		patrolAngle = math.random() * math.pi * 2
		local spawnPos = Vector3.new(
			math.cos(patrolAngle) * Config.StalkerSpawnRadius,
			4.5,
			math.sin(patrolAngle) * Config.StalkerSpawnRadius
		)
		moveStalkerTo(CFrame.lookAt(spawnPos, Vector3.new(0, 4.5, 0)))
	else
		if stalkerModel then
			stalkerModel:Destroy()
			stalkerModel = nil
			stalkerRoot = nil
		end
	end
end

function StalkerService.ClearPlayer(player: Player)
	lastAttackTime[player] = nil
	lastWarnTime[player] = nil
end

function StalkerService.Step(dt: number, callbacks: StalkerCallbacks)
	if not isActive or not stalkerRoot then
		return
	end

	local now = os.clock()
	local currentPos = stalkerRoot.Position
	local hearthFire = callbacks.GetHearthFire()
	local nightNumber = callbacks.GetNightNumber()
	local speed = SurvivalMath.ComputeStalkerSpeed(
		Config.StalkerBaseSpeed,
		Config.StalkerSpeedPerNight,
		nightNumber
	)

	-- Find nearest vulnerable player outside the lit safe zone
	local nearestTarget: Player? = nil
	local nearestPos: Vector3? = nil
	local nearestDist = math.huge

	for _, player in Players:GetPlayers() do
		if callbacks.IsPlayerDowned(player) then
			continue
		end
		if callbacks.CanTargetPlayer and not callbacks.CanTargetPlayer(player) then
			continue
		end
		local character = player.Character
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not hrp or not hrp:IsA("BasePart") then
			continue
		end

		local distFromHearth = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(
			Config.HearthPosition.X,
			0,
			Config.HearthPosition.Z
		)).Magnitude

		if
			SurvivalMath.IsProtectedFromStalker(
				distFromHearth,
				Config.SafeZoneRadius,
				hearthFire,
				Config.MinHearthFireForSafeRepel
			)
		then
			continue
		end

		local distToStalker = (hrp.Position - currentPos).Magnitude
		if distToStalker < nearestDist then
			nearestDist = distToStalker
			nearestTarget = player
			nearestPos = hrp.Position
		end
	end

	local desiredPos: Vector3
	if nearestTarget and nearestPos then
		-- Telegraph warning when Stalker closes in
		if nearestDist <= Config.StalkerWarnDistance then
			local prevWarn = lastWarnTime[nearestTarget] or 0
			if now - prevWarn >= 5.0 then
				lastWarnTime[nearestTarget] = now
				callbacks.OnWarnPlayer(nearestTarget)
			end
		end

		-- Strike player if within reach
		if nearestDist <= Config.StalkerAttackDistance then
			local prevHit = lastAttackTime[nearestTarget] or 0
			if now - prevHit >= Config.StalkerAttackCooldown then
				lastAttackTime[nearestTarget] = now
				callbacks.OnPlayerStruck(nearestTarget)
			end
		end

		local flatDir = Vector3.new(nearestPos.X - currentPos.X, 0, nearestPos.Z - currentPos.Z)
		local stepDist = math.min(flatDir.Magnitude, speed * dt)
		if flatDir.Magnitude > 0.05 then
			desiredPos = currentPos + flatDir.Unit * stepDist
		else
			desiredPos = currentPos
		end
	else
		-- No exposed players: prowl just outside the firelight edge
		patrolAngle += dt * 0.42
		local orbitRadius = Config.SafeZoneRadius + 24
		local orbitPoint = Vector3.new(
			math.cos(patrolAngle) * orbitRadius,
			4.2,
			math.sin(patrolAngle) * orbitRadius
		)
		local toOrbit = Vector3.new(orbitPoint.X - currentPos.X, 0, orbitPoint.Z - currentPos.Z)
		if toOrbit.Magnitude > 0.1 then
			desiredPos = currentPos + toOrbit.Unit * math.min(toOrbit.Magnitude, speed * 0.7 * dt)
		else
			desiredPos = currentPos
		end
	end

	-- Enforce hearth firelight repel barrier so the Stalker can never enter a lit cabin
	local desiredFlatFromHearth = Vector3.new(desiredPos.X, 0, desiredPos.Z)
		- Vector3.new(Config.HearthPosition.X, 0, Config.HearthPosition.Z)
	if
		hearthFire >= Config.MinHearthFireForSafeRepel
		and desiredFlatFromHearth.Magnitude < Config.SafeZoneRadius + 2.5
	then
		local outward = if desiredFlatFromHearth.Magnitude > 0.01
			then desiredFlatFromHearth.Unit
			else Vector3.new(1, 0, 0)
		desiredPos = Vector3.new(
			Config.HearthPosition.X + outward.X * (Config.SafeZoneRadius + 10),
			4.2,
			Config.HearthPosition.Z + outward.Z * (Config.SafeZoneRadius + 10)
		)
		if now - lastRepelCue >= 4.0 then
			lastRepelCue = now
			callbacks.OnRepelled()
		end
	end

	local lookTarget = if nearestPos
		then Vector3.new(nearestPos.X, 4.5, nearestPos.Z)
		else Vector3.new(Config.HearthPosition.X, 4.5, Config.HearthPosition.Z)
	if (lookTarget - desiredPos).Magnitude < 0.05 then
		lookTarget = desiredPos + Vector3.new(0, 0, -1)
	end

	-- Eerie wooden clockwork march: rhythmic stride bob + predatory forward hunch
	local hunting = nearestTarget ~= nil
	marchPhase += dt * (if hunting then 9.5 else 4.8)
	local strideBob = math.abs(math.sin(marchPhase)) * (if hunting then 0.42 else 0.18)
	local swayRoll = math.sin(marchPhase) * math.rad(if hunting then 6.5 else 3.0)
	local forwardLean = math.rad(if hunting then -10 else -5)
	local baseCFrame =
		CFrame.lookAt(Vector3.new(desiredPos.X, 4.5 + strideBob, desiredPos.Z), lookTarget)
	moveStalkerTo(baseCFrame * CFrame.Angles(forwardLean, 0, swayRoll))
end

return StalkerService
