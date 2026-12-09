--!strict
-- Authoritative server controller for the Corrupted Nutcracker Stalker.
-- Builds a 24-bone hierarchical Motor6D articulated rig: counter-twisting torso, live spinning
-- toothed chest gear, tattered officer cape + split coat tails, expressive animated brows,
-- hinged jaw + classic nutcracker back-of-head lever, 5-tier springy feathered Shako plume,
-- swinging gold Shako tassel, 4-bone clutching wooden claw, basket-hilted frosted ceremonial
-- sabre + slash Trail, 2-joint knees with rowel-spurred officer boots, and ratcheting back key.
-- Server owns root movement, hit detection, and lightweight AI attributes; clients animate all
-- 24 Motor6D joints at 60+ FPS via StalkerAnimator.luau with zero network part spam.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local StalkerPose = require(Shared:WaitForChild("StalkerPose"))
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

type VisualPiece = {
	Part: BasePart,
	Offset: CFrame,
}

type BoneNode = {
	Name: string,
	Part: Part,
	Motor: Motor6D,
	BaseC0: CFrame,
	Pieces: { VisualPiece },
}

type StalkerRig = {
	Model: Model,
	Root: Part,
	Bones: { [string]: BoneNode },
	EyeLight: PointLight,
	HeartLight: PointLight,
	SabreTrail: Trail,
}

-- Canonical 24-bone anatomical rest offsets shared with StalkerAnimator
local BASE_C0: { [string]: CFrame } = {}
for name, offset in StalkerPose.JOINT_OFFSETS do
	BASE_C0[name] = CFrame.new(offset[1], offset[2], offset[3])
end

local StalkerService = {}

local rig: StalkerRig? = nil
local isActive = false
local aiState: SurvivalMath.StalkerState = "Prowl"
local stateTimer = 0
local lungeTargetPos: Vector3? = nil
local lastAttackTime: { [Player]: number } = {}
local lastWarnTime: { [Player]: number } = {}
local lastRepelCue = 0
local patrolAngle = 0

local function createBone(
	model: Model,
	bones: { [string]: BoneNode },
	name: string,
	parentPart: BasePart,
	baseC0: CFrame
): BoneNode
	local bonePart = Instance.new("Part")
	bonePart.Name = `Bone_{name}`
	bonePart.Size = Vector3.new(0.35, 0.35, 0.35)
	bonePart.Transparency = 1
	bonePart.Anchored = false
	bonePart.CanCollide = false
	bonePart.CanQuery = false
	bonePart.CanTouch = false
	bonePart.Massless = true
	bonePart.CFrame = parentPart.CFrame * baseC0
	bonePart.Parent = model

	local motor = Instance.new("Motor6D")
	motor.Name = `Joint_{name}`
	motor.Part0 = parentPart
	motor.Part1 = bonePart
	motor.C0 = baseC0
	motor.C1 = CFrame.identity
	motor.Parent = bonePart

	local node: BoneNode = {
		Name = name,
		Part = bonePart,
		Motor = motor,
		BaseC0 = baseC0,
		Pieces = {},
	}
	bones[name] = node
	return node
end

local function addPiece(
	model: Model,
	bone: BoneNode,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		part.Shape = shape
	end
	part.CFrame = bone.Part.CFrame * offset
	part.Parent = model

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = bone.Part
	weld.Part1 = part
	weld.Parent = part

	table.insert(bone.Pieces, { Part = part :: BasePart, Offset = offset })
	return part
end

local function addWedgePiece(
	model: Model,
	bone: BoneNode,
	name: string,
	size: Vector3,
	offset: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.Anchored = false
	wedge.CanCollide = false
	wedge.CanQuery = false
	wedge.CanTouch = false
	wedge.Massless = true
	wedge.Color = color
	wedge.Material = material
	wedge.Transparency = transparency or 0
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.CFrame = bone.Part.CFrame * offset
	wedge.Parent = model

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = bone.Part
	weld.Part1 = wedge
	weld.Parent = wedge

	table.insert(bone.Pieces, { Part = wedge :: BasePart, Offset = offset })
	return wedge
end

-- Applies a BonePose down the full 24-bone hierarchy, updating Motor6D.C0 AND exact world CFrames
-- so live Roblox joints and headless Lune scene export match identically with zero skew.
local function applyHierarchyPose(targetRig: StalkerRig, rootCF: CFrame, pose: StalkerPose.BonePose)
	targetRig.Root.CFrame = rootCF
	local b = targetRig.Bones

	local function solveBone(node: BoneNode, parentWorldCF: CFrame, animDelta: CFrame): CFrame
		local jointC0 = node.BaseC0 * animDelta
		node.Motor.C0 = jointC0
		local worldCF = parentWorldCF * jointC0
		node.Part.CFrame = worldCF
		for _, piece in node.Pieces do
			piece.Part.CFrame = worldCF * piece.Offset
		end
		return worldCF
	end

	local torsoCF = solveBone(
		b.Torso,
		rootCF,
		CFrame.new(0, pose.RootBob, 0)
			* CFrame.Angles(pose.TorsoPitch, pose.TorsoYaw, pose.TorsoRoll)
	)
	solveBone(b.ChestGear, torsoCF, CFrame.Angles(0, 0, pose.ChestGearSpin))

	local headCF =
		solveBone(b.Head, torsoCF, CFrame.Angles(pose.HeadPitch, pose.HeadYaw, pose.HeadRoll))
	solveBone(b.BrowL, headCF, CFrame.Angles(pose.BrowLPitch, 0, pose.BrowLRoll))
	solveBone(b.BrowR, headCF, CFrame.Angles(pose.BrowRPitch, 0, pose.BrowRRoll))
	solveBone(b.Jaw, headCF, CFrame.Angles(-pose.JawOpen, 0, 0))
	solveBone(b.JawLever, headCF, CFrame.Angles(pose.JawLeverPitch, 0, 0))
	solveBone(b.Plume, headCF, CFrame.Angles(pose.PlumePitch, 0, pose.PlumeRoll))
	solveBone(b.ShakoTassel, headCF, CFrame.Angles(pose.TasselPitch, 0, pose.TasselRoll))

	local lUpperCF = solveBone(
		b.LeftUpperArm,
		torsoCF,
		CFrame.Angles(pose.LeftShoulderPitch, 0, pose.LeftShoulderRoll)
	)
	local lForeCF = solveBone(b.LeftForearm, lUpperCF, CFrame.Angles(pose.LeftElbowBend, 0, 0))
	local lWristCF = solveBone(b.LeftWrist, lForeCF, CFrame.Angles(pose.LeftWristPitch, 0, 0))
	solveBone(b.LeftFingers, lWristCF, CFrame.Angles(pose.LeftFingerCurl, 0, 0))

	local rUpperCF = solveBone(
		b.RightUpperArm,
		torsoCF,
		CFrame.Angles(pose.RightShoulderPitch, 0, pose.RightShoulderRoll)
	)
	local rForeCF = solveBone(b.RightForearm, rUpperCF, CFrame.Angles(pose.RightElbowBend, 0, 0))
	solveBone(b.RightWrist, rForeCF, CFrame.Angles(pose.RightWristPitch, 0, pose.RightWristRoll))

	local lThighCF = solveBone(b.LeftThigh, rootCF, CFrame.Angles(pose.LeftHipPitch, 0, 0))
	solveBone(b.LeftShin, lThighCF, CFrame.Angles(-pose.LeftKneeBend, 0, 0))

	local rThighCF = solveBone(b.RightThigh, rootCF, CFrame.Angles(pose.RightHipPitch, 0, 0))
	solveBone(b.RightShin, rThighCF, CFrame.Angles(-pose.RightKneeBend, 0, 0))

	solveBone(b.CapeCenter, torsoCF, CFrame.Angles(-pose.CapeCenterPitch, 0, pose.CapeCenterRoll))
	solveBone(b.CoatTailL, torsoCF, CFrame.Angles(-pose.CoatTailLeftPitch, 0, 0))
	solveBone(b.CoatTailR, torsoCF, CFrame.Angles(-pose.CoatTailRightPitch, 0, 0))
	solveBone(b.ClockworkKey, torsoCF, CFrame.Angles(0, 0, pose.KeySpin))

	targetRig.EyeLight.Brightness = pose.EyeBrightness
	targetRig.HeartLight.Brightness = 0.55 + pose.HeartPulse * 0.95
	targetRig.SabreTrail.Enabled = pose.TrailEnabled
end

local function buildStalkerRig(parent: Instance): StalkerRig
	local model = Instance.new("Model")
	model.Name = "CorruptedNutcracker"

	local COAT_RED = Color3.fromRGB(134, 22, 36)
	local COAT_VELVET = Color3.fromRGB(82, 14, 26)
	local CAPE_DARK = Color3.fromRGB(58, 12, 22)
	local COAT_DARK = Color3.fromRGB(26, 16, 24)
	local FUR_TRIM = Color3.fromRGB(206, 212, 222)
	local BRASS = Color3.fromRGB(204, 158, 76)
	local BRASS_BRIGHT = Color3.fromRGB(234, 194, 102)
	local IRON_DARK = Color3.fromRGB(36, 40, 48)
	local WOOD_PALE = Color3.fromRGB(220, 208, 210)
	local WOOD_SHADE = Color3.fromRGB(178, 162, 168)
	local CRACK_DARK = Color3.fromRGB(48, 32, 38)
	local SHAKO_BLACK = Color3.fromRGB(18, 16, 24)
	local CRIMSON_EYE = Color3.fromRGB(255, 42, 85)
	local EYE_HOT_CORE = Color3.fromRGB(255, 224, 232)
	local IVORY = Color3.fromRGB(244, 240, 234)
	local FROST_ICE = Color3.fromRGB(154, 218, 255)
	local FROST_SNOW = Color3.fromRGB(226, 240, 254)
	local STEEL_BLADE = Color3.fromRGB(148, 166, 192)
	local upright = CFrame.Angles(0, 0, math.rad(90))

	-- Anchored Pelvis Root: the single part replicated by the server during movement
	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.new(1.4, 1.4, 1.4)
	root.Anchored = true
	root.CanCollide = false
	root.CanQuery = false
	root.CanTouch = false
	root.Transparency = 1
	root.CFrame = CFrame.new(Config.StalkerSpawnRadius, 4.55, 0)
	root.Parent = model

	-- Construct 24 hierarchical Motor6D bones
	local bones: { [string]: BoneNode } = {}
	local bTorso = createBone(model, bones, "Torso", root, BASE_C0.Torso)
	local bChestGear = createBone(model, bones, "ChestGear", bTorso.Part, BASE_C0.ChestGear)
	local bHead = createBone(model, bones, "Head", bTorso.Part, BASE_C0.Head)
	local bBrowL = createBone(model, bones, "BrowL", bHead.Part, BASE_C0.BrowL)
	local bBrowR = createBone(model, bones, "BrowR", bHead.Part, BASE_C0.BrowR)
	local bJaw = createBone(model, bones, "Jaw", bHead.Part, BASE_C0.Jaw)
	local bJawLever = createBone(model, bones, "JawLever", bHead.Part, BASE_C0.JawLever)
	local bPlume = createBone(model, bones, "Plume", bHead.Part, BASE_C0.Plume)
	local bTassel = createBone(model, bones, "ShakoTassel", bHead.Part, BASE_C0.ShakoTassel)
	local bLeftUpper = createBone(model, bones, "LeftUpperArm", bTorso.Part, BASE_C0.LeftUpperArm)
	local bLeftFore = createBone(model, bones, "LeftForearm", bLeftUpper.Part, BASE_C0.LeftForearm)
	local bLeftWrist = createBone(model, bones, "LeftWrist", bLeftFore.Part, BASE_C0.LeftWrist)
	local bLeftFingers =
		createBone(model, bones, "LeftFingers", bLeftWrist.Part, BASE_C0.LeftFingers)
	local bRightUpper =
		createBone(model, bones, "RightUpperArm", bTorso.Part, BASE_C0.RightUpperArm)
	local bRightFore =
		createBone(model, bones, "RightForearm", bRightUpper.Part, BASE_C0.RightForearm)
	local bRightWrist = createBone(model, bones, "RightWrist", bRightFore.Part, BASE_C0.RightWrist)
	local bLeftThigh = createBone(model, bones, "LeftThigh", root, BASE_C0.LeftThigh)
	local bLeftShin = createBone(model, bones, "LeftShin", bLeftThigh.Part, BASE_C0.LeftShin)
	local bRightThigh = createBone(model, bones, "RightThigh", root, BASE_C0.RightThigh)
	local bRightShin = createBone(model, bones, "RightShin", bRightThigh.Part, BASE_C0.RightShin)
	local bCape = createBone(model, bones, "CapeCenter", bTorso.Part, BASE_C0.CapeCenter)
	local bTailL = createBone(model, bones, "CoatTailL", bTorso.Part, BASE_C0.CoatTailL)
	local bTailR = createBone(model, bones, "CoatTailR", bTorso.Part, BASE_C0.CoatTailR)
	local bKey = createBone(model, bones, "ClockworkKey", bTorso.Part, BASE_C0.ClockworkKey)

	-- =========================================================================
	-- TORSO: Ceremonial officer jacket, glowing clockwork cavity, fur mantle
	-- =========================================================================
	addPiece(
		model,
		bTorso,
		"TorsoCore",
		Vector3.new(2.26, 3.12, 1.48),
		CFrame.identity,
		COAT_RED,
		Enum.Material.Fabric
	)
	addPiece(
		model,
		bTorso,
		"UpperChest",
		Vector3.new(3.12, 1.58, 1.8),
		CFrame.new(0, 0.88, 0),
		COAT_RED,
		Enum.Material.Fabric
	)
	addPiece(
		model,
		bTorso,
		"CoatSkirt",
		Vector3.new(2.74, 1.02, 1.74),
		CFrame.new(0, -1.36, 0.04),
		COAT_DARK,
		Enum.Material.Fabric
	)
	-- Pointed ceremonial front tunic lappets + gilded hem trim
	for _, xSide in { -1, 1 } do
		addWedgePiece(
			model,
			bTorso,
			"CoatFrontLappet",
			Vector3.new(1.06, 0.84, 0.28),
			CFrame.new(xSide * 0.72, -1.42, -0.78) * CFrame.Angles(math.pi, 0, math.rad(xSide * 6)),
			COAT_RED,
			Enum.Material.Fabric
		)
		addPiece(
			model,
			bTorso,
			"CoatFrontTrim",
			Vector3.new(1.14, 0.12, 0.38),
			CFrame.new(xSide * 0.72, -1.04, -0.82),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
	end

	-- Heavy officer leather belt, double brass frame buckle & hanging gold sash tassels
	addPiece(
		model,
		bTorso,
		"Belt",
		Vector3.new(2.8, 0.5, 1.74),
		CFrame.new(0, -0.8, 0),
		SHAKO_BLACK,
		Enum.Material.Leather
	)
	addPiece(
		model,
		bTorso,
		"BeltBuckleOuter",
		Vector3.new(0.9, 0.7, 0.26),
		CFrame.new(0, -0.8, -0.88),
		BRASS_BRIGHT,
		Enum.Material.Metal
	)
	addPiece(
		model,
		bTorso,
		"BeltBuckleCore",
		Vector3.new(0.48, 0.36, 0.3),
		CFrame.new(0, -0.8, -0.9),
		SHAKO_BLACK,
		Enum.Material.Leather
	)
	addPiece(
		model,
		bTorso,
		"BeltBucklePin",
		Vector3.new(0.1, 0.42, 0.32),
		CFrame.new(0, -0.8, -0.91),
		BRASS_BRIGHT,
		Enum.Material.Metal
	)
	for _, zTassel in { -0.22, 0.22 } do
		addPiece(
			model,
			bTorso,
			"WaistTassel",
			Vector3.new(0.24, 1.15, 0.24),
			CFrame.new(-1.42, -1.45, zTassel) * CFrame.Angles(0, 0, math.rad(-10)),
			BRASS_BRIGHT,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end

	-- Recessed clockwork heart cavity + pulsing crimson core + LIVE SPINNING CHEST GEAR!
	addPiece(
		model,
		bTorso,
		"HeartCavity",
		Vector3.new(0.88, 1.24, 0.28),
		CFrame.new(0, 0.52, -0.82),
		COAT_DARK,
		Enum.Material.Metal
	)
	local heartCore = addPiece(
		model,
		bTorso,
		"ClockworkHeart",
		Vector3.new(0.56, 0.82, 0.16),
		CFrame.new(0, 0.52, -0.86),
		CRIMSON_EYE,
		Enum.Material.Neon
	)
	local heartLight = Instance.new("PointLight")
	heartLight.Name = "HeartGlow"
	heartLight.Color = CRIMSON_EYE
	heartLight.Brightness = 0.95
	heartLight.Range = 10
	heartLight.Shadows = false
	heartLight.Parent = heartCore

	-- Live counter-rotating 6-tooth brass clockwork gear spinning inside the chest cavity
	addPiece(
		model,
		bChestGear,
		"ChestGearHub",
		Vector3.new(0.16, 0.58, 0.58),
		CFrame.Angles(0, math.rad(90), 0),
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bChestGear,
		"ChestGearAxle",
		Vector3.new(0.22, 0.22, 0.22),
		CFrame.Angles(0, math.rad(90), 0),
		IRON_DARK,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	for i = 0, 5 do
		local a = (i / 6) * math.pi * 2
		addPiece(
			model,
			bChestGear,
			`ChestGearTooth_{i}`,
			Vector3.new(0.14, 0.22, 0.14),
			CFrame.Angles(0, 0, a) * CFrame.new(0, 0.34, 0),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
	end

	-- Diagonal gilded baldric cross-sash, chest frogs, coat lapels, fur mantle & epaulettes
	addPiece(
		model,
		bTorso,
		"CrossSash",
		Vector3.new(0.44, 3.04, 0.2),
		CFrame.new(0, 0.48, -0.94) * CFrame.Angles(0, 0, math.rad(-38)),
		BRASS,
		Enum.Material.Metal
	)
	addPiece(
		model,
		bTorso,
		"CloakChain",
		Vector3.new(2.6, 0.14, 0.14),
		CFrame.new(0, 1.56, -0.96),
		BRASS_BRIGHT,
		Enum.Material.Metal
	)
	for _, yFrog in { -0.18, 0.24, 0.68, 1.14, 1.48 } do
		addPiece(
			model,
			bTorso,
			"ChestFrog",
			Vector3.new(1.56, 0.12, 0.14),
			CFrame.new(0, yFrog, -0.95),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
		for _, xBtn in { -0.78, 0.78 } do
			addPiece(
				model,
				bTorso,
				"CoatButton",
				Vector3.new(0.18, 0.26, 0.26),
				CFrame.new(xBtn, yFrog, -0.96) * CFrame.Angles(0, math.rad(90), 0),
				BRASS_BRIGHT,
				Enum.Material.Metal,
				Enum.PartType.Cylinder
			)
		end
	end
	for _, xSide in { -1, 1 } do
		addPiece(
			model,
			bTorso,
			"CoatLapel",
			Vector3.new(0.52, 1.76, 0.22),
			CFrame.new(xSide * 1.14, 0.76, -0.88) * CFrame.Angles(0, 0, math.rad(xSide * -11)),
			COAT_VELVET,
			Enum.Material.Fabric
		)
		-- Frosted fur-trimmed winter cloak shoulder clasp + brass medallion
		addPiece(
			model,
			bTorso,
			"CloakClasp",
			Vector3.new(0.2, 0.46, 0.46),
			CFrame.new(xSide * 1.24, 1.56, -0.94) * CFrame.Angles(0, math.rad(90), 0),
			BRASS_BRIGHT,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addPiece(
			model,
			bTorso,
			"EpaulettePad",
			Vector3.new(1.32, 0.36, 1.62),
			CFrame.new(xSide * 1.76, 1.74, 0),
			BRASS,
			Enum.Material.Metal
		)
		addPiece(
			model,
			bTorso,
			"EpauletteRoll",
			Vector3.new(1.62, 0.4, 0.4),
			CFrame.new(xSide * 2.3, 1.66, 0) * CFrame.Angles(0, math.rad(90), 0),
			BRASS_BRIGHT,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		for _, zFringe in { -0.56, -0.28, 0, 0.28, 0.56 } do
			addPiece(
				model,
				bTorso,
				"EpauletteFringe",
				Vector3.new(0.13, 0.56, 0.13),
				CFrame.new(xSide * 2.38, 1.28, zFringe) * CFrame.Angles(0, 0, math.rad(xSide * 8)),
				BRASS_BRIGHT,
				Enum.Material.Metal
			)
		end
	end

	-- Fur-trimmed upper winter mantle collar framing the back & shoulders
	addPiece(
		model,
		bTorso,
		"MantleFurCollar",
		Vector3.new(3.35, 0.52, 1.05),
		CFrame.new(0, 1.72, 0.56),
		FUR_TRIM,
		Enum.Material.Fabric
	)
	-- Jagged blizzard frost crystals bursting from left epaulette
	addWedgePiece(
		model,
		bTorso,
		"ShoulderFrostShardA",
		Vector3.new(0.46, 1.48, 0.46),
		CFrame.new(-1.98, 2.34, 0.16) * CFrame.Angles(math.rad(-12), 0, math.rad(26)),
		FROST_ICE,
		Enum.Material.Ice,
		0.18
	)
	addWedgePiece(
		model,
		bTorso,
		"ShoulderFrostShardB",
		Vector3.new(0.36, 0.98, 0.36),
		CFrame.new(-1.54, 2.2, -0.18) * CFrame.Angles(math.rad(14), math.rad(35), math.rad(12)),
		FROST_SNOW,
		Enum.Material.Ice,
		0.15
	)
	addWedgePiece(
		model,
		bTorso,
		"ShoulderFrostShardC",
		Vector3.new(0.3, 0.72, 0.3),
		CFrame.new(-2.22, 2.08, -0.22) * CFrame.Angles(math.rad(18), math.rad(-25), math.rad(38)),
		FROST_ICE,
		Enum.Material.Ice,
		0.22
	)
	addPiece(
		model,
		bTorso,
		"RightShoulderSnow",
		Vector3.new(0.98, 0.2, 1.2),
		CFrame.new(1.76, 1.96, 0.05),
		FROST_SNOW,
		Enum.Material.Snow
	)
	addPiece(
		model,
		bTorso,
		"CollarTrim",
		Vector3.new(0.46, 2.42, 2.42),
		CFrame.new(0, 1.84, 0) * upright,
		IVORY,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bTorso,
		"KeyEscutcheon",
		Vector3.new(0.24, 1.2, 1.2),
		CFrame.new(0, 0.45, 0.9) * CFrame.Angles(0, math.rad(90), 0),
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)

	-- =========================================================================
	-- TATTERED CRIMSON WINTER OFFICER CAPE (spring-damped secondary bone!)
	-- Splits cleanly around the back clockwork winding key so both read clearly!
	-- =========================================================================
	for _, xSide in { -1, 1 } do
		addPiece(
			model,
			bCape,
			"CapePanelSide",
			Vector3.new(1.22, 4.1, 0.16),
			CFrame.new(xSide * 1.18, -2.1, 0.26)
				* CFrame.Angles(0, math.rad(xSide * -14), math.rad(xSide * -5)),
			CAPE_DARK,
			Enum.Material.Fabric
		)
		addWedgePiece(
			model,
			bCape,
			"CapeTatterTip",
			Vector3.new(1.18, 1.35, 0.18),
			CFrame.new(xSide * 1.32, -4.75, 0.28)
				* CFrame.Angles(math.pi, math.rad(xSide * -14), math.rad(xSide * -5)),
			COAT_VELVET,
			Enum.Material.Fabric
		)
		addPiece(
			model,
			bCape,
			"CapeGoldEdge",
			Vector3.new(0.12, 4.15, 0.2),
			CFrame.new(xSide * 1.78, -2.1, 0.26)
				* CFrame.Angles(0, math.rad(xSide * -14), math.rad(xSide * -5)),
			BRASS,
			Enum.Material.Metal
		)
	end
	addWedgePiece(
		model,
		bCape,
		"CapeLowerCenter",
		Vector3.new(1.56, 2.75, 0.2),
		CFrame.new(0, -3.55, 0.34) * CFrame.Angles(math.pi, 0, 0),
		CAPE_DARK,
		Enum.Material.Fabric
	)

	-- =========================================================================
	-- BILLOWING SPLIT COAT TAILS (independent secondary follow-through bones)
	-- =========================================================================
	for _, spec in { { Bone = bTailL, Sign = -1 }, { Bone = bTailR, Sign = 1 } } do
		addWedgePiece(
			model,
			spec.Bone,
			"CoatTailOuter",
			Vector3.new(1.22, 2.85, 0.88),
			CFrame.new(0, -1.34, 0.3) * CFrame.Angles(0, 0, math.rad(spec.Sign * -6)),
			COAT_RED,
			Enum.Material.Fabric
		)
		addPiece(
			model,
			spec.Bone,
			"CoatTailHem",
			Vector3.new(1.28, 0.18, 0.24),
			CFrame.new(spec.Sign * 0.06, -2.62, 0.56)
				* CFrame.Angles(0, 0, math.rad(spec.Sign * -6)),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
	end

	-- =========================================================================
	-- RATCHETING BRASS WINDING KEY ON BACK (45-deg spring-detent ticks!)
	-- =========================================================================
	addPiece(
		model,
		bKey,
		"KeyShaft",
		Vector3.new(0.3, 0.3, 1.55),
		CFrame.new(0, 0, 0.68),
		BRASS,
		Enum.Material.Metal
	)
	addPiece(
		model,
		bKey,
		"KeyHub",
		Vector3.new(0.42, 0.6, 0.6),
		CFrame.new(0, 0, 1.38),
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	for _, ySign in { -0.72, 0.72 } do
		addPiece(
			model,
			bKey,
			"KeyLoopOuter",
			Vector3.new(0.24, 1.08, 1.08),
			CFrame.new(0, ySign, 1.42),
			BRASS_BRIGHT,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addPiece(
			model,
			bKey,
			"KeyLoopHole",
			Vector3.new(0.28, 0.56, 0.56),
			CFrame.new(0, ySign, 1.42),
			COAT_DARK,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end

	-- =========================================================================
	-- 5x CARVED ANTIQUE WOODEN HEAD, ANIMATED BROWS, JAW LEVER, SHAKO & PLUME
	-- =========================================================================
	local head = addPiece(
		model,
		bHead,
		"Head",
		Vector3.new(2.08, 2.26, 2.26),
		CFrame.new(0, 1.06, 0) * upright,
		WOOD_PALE,
		Enum.Material.Wood,
		Enum.PartType.Cylinder
	)
	-- Antique porcelain-wood fracture crack creeping down the left cheek
	addPiece(
		model,
		bHead,
		"FaceCrackUpper",
		Vector3.new(0.06, 0.42, 0.08),
		CFrame.new(-0.58, 1.0, -1.08) * CFrame.Angles(0, 0, math.rad(22)),
		CRACK_DARK,
		Enum.Material.Wood
	)
	addPiece(
		model,
		bHead,
		"FaceCrackLower",
		Vector3.new(0.05, 0.34, 0.08),
		CFrame.new(-0.68, 0.72, -1.04) * CFrame.Angles(0, 0, math.rad(-16)),
		CRACK_DARK,
		Enum.Material.Wood
	)

	-- Carved ivory sideburns, curled temple locks, rosy cracked cheeks, jaw grooves & 3-part mustache
	for _, xSide in { -1, 1 } do
		addPiece(
			model,
			bHead,
			"Sideburn",
			Vector3.new(0.32, 1.25, 0.48),
			CFrame.new(xSide * 1.12, 1.18, -0.18),
			IVORY,
			Enum.Material.Fabric
		)
		addPiece(
			model,
			bHead,
			"TempleCurl",
			Vector3.new(0.42, 0.42, 0.42),
			CFrame.new(xSide * 1.14, 0.62, -0.22),
			IVORY,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		addPiece(
			model,
			bHead,
			"CheekRouge",
			Vector3.new(0.42, 0.34, 0.14),
			CFrame.new(xSide * 0.7, 0.88, -0.96) * CFrame.Angles(0, math.rad(xSide * -22), 0),
			Color3.fromRGB(156, 54, 66),
			Enum.Material.Wood,
			Enum.PartType.Ball
		)
		addPiece(
			model,
			bHead,
			"JawGroove",
			Vector3.new(0.14, 1.08, 0.24),
			CFrame.new(xSide * 0.8, 0.56, -0.95),
			SHAKO_BLACK,
			Enum.Material.Wood
		)
		-- Razor-sharp layered predator eye (outer #FF2A55 slit + white-hot pinpoint pupil + ember wisps)
		local eye = addPiece(
			model,
			bHead,
			if xSide < 0 then "LeftEye" else "RightEye",
			Vector3.new(0.48, 0.16, 0.2),
			CFrame.new(xSide * 0.45, 1.26, -1.12) * CFrame.Angles(0, 0, math.rad(xSide * 10)),
			CRIMSON_EYE,
			Enum.Material.Neon
		)
		addPiece(
			model,
			bHead,
			if xSide < 0 then "LeftPupil" else "RightPupil",
			Vector3.new(0.14, 0.08, 0.23),
			CFrame.new(xSide * 0.43, 1.26, -1.14) * CFrame.Angles(0, 0, math.rad(xSide * 10)),
			EYE_HOT_CORE,
			Enum.Material.Neon
		)
		local eyeWisp = Instance.new("ParticleEmitter")
		eyeWisp.Name = "EyeEmberWisp"
		eyeWisp.Color = ColorSequence.new(EYE_HOT_CORE, CRIMSON_EYE)
		eyeWisp.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.14),
			NumberSequenceKeypoint.new(1, 0),
		})
		eyeWisp.Transparency = NumberSequence.new(0.2, 1)
		eyeWisp.Lifetime = NumberRange.new(0.22, 0.42)
		eyeWisp.Rate = 8
		eyeWisp.Speed = NumberRange.new(1.0, 2.4)
		eyeWisp.SpreadAngle = Vector2.new(25, 25)
		eyeWisp.LightEmission = 1
		eyeWisp.Parent = eye

		-- 3-segment sweeping curled imperial mustache
		addWedgePiece(
			model,
			bHead,
			"MustacheInner",
			Vector3.new(0.24, 0.28, 0.88),
			CFrame.new(xSide * 0.48, 0.74, -1.17)
				* CFrame.Angles(0, math.rad(xSide * 90), math.rad(xSide * -14)),
			IVORY,
			Enum.Material.Fabric
		)
		addWedgePiece(
			model,
			bHead,
			"MustacheCurl",
			Vector3.new(0.18, 0.22, 0.56),
			CFrame.new(xSide * 1.06, 0.86, -1.14)
				* CFrame.Angles(0, math.rad(xSide * 90), math.rad(xSide * 34)),
			IVORY,
			Enum.Material.Fabric
		)
		addPiece(
			model,
			bHead,
			"MustacheTip",
			Vector3.new(0.2, 0.2, 0.2),
			CFrame.new(xSide * 1.32, 1.04, -1.12),
			IVORY,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
	end

	-- Expressive animated wooden eyebrows (pivoting on BrowL & BrowR!)
	addWedgePiece(
		model,
		bBrowL,
		"FurrowedBrowL",
		Vector3.new(0.78, 0.28, 0.46),
		CFrame.Angles(math.rad(16), 0, math.rad(14)),
		Color3.fromRGB(36, 20, 26),
		Enum.Material.Wood
	)
	addWedgePiece(
		model,
		bBrowR,
		"FurrowedBrowR",
		Vector3.new(0.78, 0.28, 0.46),
		CFrame.Angles(math.rad(16), 0, math.rad(-14)),
		Color3.fromRGB(36, 20, 26),
		Enum.Material.Wood
	)

	addPiece(
		model,
		bHead,
		"EyeSocket",
		Vector3.new(1.62, 0.46, 0.34),
		CFrame.new(0, 1.28, -1.0),
		SHAKO_BLACK,
		Enum.Material.Wood
	)
	addWedgePiece(
		model,
		bHead,
		"Nose",
		Vector3.new(0.36, 0.64, 0.48),
		CFrame.new(0, 1.02, -1.25) * CFrame.Angles(math.pi, 0, 0),
		WOOD_SHADE,
		Enum.Material.Wood
	)
	local mouthCavity = addPiece(
		model,
		bHead,
		"MouthCavity",
		Vector3.new(1.42, 0.62, 0.38),
		CFrame.new(0, 0.44, -0.98),
		SHAKO_BLACK,
		Enum.Material.Wood
	)
	-- Five individually carved rounded ivory upper teeth
	for _, xTooth in { -0.52, -0.26, 0, 0.26, 0.52 } do
		addPiece(
			model,
			bHead,
			"UpperTooth",
			Vector3.new(0.2, 0.25, 0.15),
			CFrame.new(xTooth, 0.54, -1.15),
			IVORY,
			Enum.Material.Wood
		)
	end

	-- Freezing frost breath curling from the wooden jaw
	local breath = Instance.new("ParticleEmitter")
	breath.Name = "FrostBreath"
	breath.Color = ColorSequence.new(Color3.fromRGB(214, 238, 255), Color3.fromRGB(130, 198, 248))
	breath.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.32),
		NumberSequenceKeypoint.new(0.6, 1.0),
		NumberSequenceKeypoint.new(1, 1.6),
	})
	breath.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.62),
		NumberSequenceKeypoint.new(1, 1),
	})
	breath.Lifetime = NumberRange.new(0.65, 1.25)
	breath.Rate = 5
	breath.Speed = NumberRange.new(1.8, 3.8)
	breath.EmissionDirection = Enum.NormalId.Front
	breath.SpreadAngle = Vector2.new(26, 20)
	breath.Acceleration = Vector3.new(0, 1.4, 0)
	breath.Parent = mouthCavity

	-- Classic Nutcracker Back-of-Head Wooden Jaw Lever (pumps in sync with Jaw!)
	addPiece(
		model,
		bJawLever,
		"JawLeverBar",
		Vector3.new(0.38, 1.35, 0.26),
		CFrame.new(0, -0.52, 0.14) * CFrame.Angles(math.rad(-14), 0, 0),
		WOOD_SHADE,
		Enum.Material.Wood
	)
	addPiece(
		model,
		bJawLever,
		"JawLeverKnob",
		Vector3.new(0.46, 0.46, 0.46),
		CFrame.new(0, -1.18, 0.3),
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)

	-- Hinged Lower Jaw + 5 lower teeth + sculpted 3-piece royal goatee beard
	addPiece(
		model,
		bJaw,
		"LowerJawBlock",
		Vector3.new(1.46, 0.46, 0.78),
		CFrame.new(0, -0.14, -0.26),
		WOOD_PALE,
		Enum.Material.Wood
	)
	for _, xTooth in { -0.52, -0.26, 0, 0.26, 0.52 } do
		addPiece(
			model,
			bJaw,
			"LowerTooth",
			Vector3.new(0.2, 0.24, 0.15),
			CFrame.new(xTooth, 0.04, -0.57),
			IVORY,
			Enum.Material.Wood
		)
	end
	addWedgePiece(
		model,
		bJaw,
		"GoateeCenter",
		Vector3.new(0.76, 0.86, 0.3),
		CFrame.new(0, -0.5, -0.54) * CFrame.Angles(math.pi, 0, 0),
		IVORY,
		Enum.Material.Fabric
	)
	for _, xSide in { -1, 1 } do
		addWedgePiece(
			model,
			bJaw,
			"GoateeFlank",
			Vector3.new(0.36, 0.56, 0.24),
			CFrame.new(xSide * 0.44, -0.38, -0.48)
				* CFrame.Angles(math.pi, 0, math.rad(xSide * -14)),
			IVORY,
			Enum.Material.Fabric
		)
	end

	-- 5x Ornate Ceremonial Shako Hat + Brass Rim + Star Cockade + Swinging Gold Tassel
	addPiece(
		model,
		bHead,
		"ShakoBrim",
		Vector3.new(0.28, 2.82, 2.82),
		CFrame.new(0, 2.1, 0) * upright,
		SHAKO_BLACK,
		Enum.Material.Leather,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bHead,
		"ShakoVisor",
		Vector3.new(2.48, 0.22, 1.28),
		CFrame.new(0, 2.0, -1.3) * CFrame.Angles(math.rad(16), 0, 0),
		SHAKO_BLACK,
		Enum.Material.Leather
	)
	addPiece(
		model,
		bHead,
		"ShakoVisorTrim",
		Vector3.new(2.52, 0.1, 0.14),
		CFrame.new(0, 1.82, -1.9) * CFrame.Angles(math.rad(16), 0, 0),
		BRASS_BRIGHT,
		Enum.Material.Metal
	)
	addPiece(
		model,
		bHead,
		"ShakoBase",
		Vector3.new(1.48, 2.32, 2.32),
		CFrame.new(0, 2.88, 0) * upright,
		SHAKO_BLACK,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bHead,
		"ShakoCrown",
		Vector3.new(1.26, 2.78, 2.78),
		CFrame.new(0, 3.94, 0) * upright,
		SHAKO_BLACK,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bHead,
		"ShakoSnowCap",
		Vector3.new(0.24, 2.7, 2.7),
		CFrame.new(0, 4.6, 0) * upright,
		FROST_SNOW,
		Enum.Material.Snow,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bHead,
		"ShakoTopBand",
		Vector3.new(0.26, 2.86, 2.86),
		CFrame.new(0, 4.4, 0) * upright,
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bHead,
		"ShakoLowBand",
		Vector3.new(0.2, 2.42, 2.42),
		CFrame.new(0, 2.32, 0) * upright,
		BRASS,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	for _, xSide in { -1, 1 } do
		addPiece(
			model,
			bHead,
			"ShakoCord",
			Vector3.new(1.32, 0.11, 0.11),
			CFrame.new(xSide * 0.64, 2.82, -1.24)
				* CFrame.Angles(0, math.rad(xSide * -18), math.rad(xSide * 28)),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
	end
	for _, rotDeg in { 0, 45 } do
		addPiece(
			model,
			bHead,
			`ShakoStar_{rotDeg}`,
			Vector3.new(0.92, 0.92, 0.22),
			CFrame.new(0, 3.44, -1.38) * CFrame.Angles(0, 0, math.rad(rotDeg)),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
	end
	addPiece(
		model,
		bHead,
		"ShakoStarGem",
		Vector3.new(0.36, 0.36, 0.28),
		CFrame.new(0, 3.44, -1.46),
		CRIMSON_EYE,
		Enum.Material.Neon,
		Enum.PartType.Ball
	)
	addWedgePiece(
		model,
		bHead,
		"ShakoIceCrystalA",
		Vector3.new(0.38, 1.24, 0.38),
		CFrame.new(1.18, 4.68, -0.25) * CFrame.Angles(math.rad(-14), 0, math.rad(-26)),
		FROST_ICE,
		Enum.Material.Ice,
		0.18
	)
	addWedgePiece(
		model,
		bHead,
		"ShakoIceCrystalB",
		Vector3.new(0.28, 0.78, 0.28),
		CFrame.new(1.38, 4.44, 0.14) * CFrame.Angles(math.rad(16), 0, math.rad(-40)),
		FROST_SNOW,
		Enum.Material.Ice,
		0.16
	)

	-- Spring-damped swinging gold Shako Tassel (Joint_ShakoTassel)
	addPiece(
		model,
		bTassel,
		"TasselCord",
		Vector3.new(0.1, 0.92, 0.1),
		CFrame.new(0, -0.44, 0),
		BRASS_BRIGHT,
		Enum.Material.Metal
	)
	addPiece(
		model,
		bTassel,
		"TasselKnot",
		Vector3.new(0.28, 0.28, 0.28),
		CFrame.new(0, -0.92, 0),
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	addWedgePiece(
		model,
		bTassel,
		"TasselFringe",
		Vector3.new(0.32, 0.62, 0.32),
		CFrame.new(0, -1.32, 0),
		BRASS,
		Enum.Material.Metal
	)

	-- 5-tier spring-damped graduated feathered crimson hackle plume (Joint_Plume)
	addPiece(
		model,
		bPlume,
		"PlumeSocket",
		Vector3.new(0.58, 0.48, 0.48),
		CFrame.identity * upright,
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	local plumeSpecs = {
		{ Y = 0.5, Z = 0.05, H = 0.95, D = 0.68, Pitch = 8, Color = Color3.fromRGB(154, 20, 42) },
		{ Y = 1.12, Z = 0.2, H = 0.88, D = 0.62, Pitch = 18, Color = Color3.fromRGB(178, 26, 50) },
		{ Y = 1.7, Z = 0.44, H = 0.78, D = 0.52, Pitch = 28, Color = Color3.fromRGB(202, 34, 60) },
		{ Y = 2.18, Z = 0.72, H = 0.62, D = 0.38, Pitch = 38, Color = Color3.fromRGB(224, 46, 74) },
	}
	for idx, spec in plumeSpecs do
		addPiece(
			model,
			bPlume,
			`PlumeTier_{idx}`,
			Vector3.new(spec.H, spec.D, spec.D),
			CFrame.new(0, spec.Y, spec.Z) * CFrame.Angles(math.rad(spec.Pitch), 0, 0) * upright,
			spec.Color,
			Enum.Material.Fabric,
			Enum.PartType.Cylinder
		)
	end
	addPiece(
		model,
		bPlume,
		"PlumeTip",
		Vector3.new(0.34, 0.34, 0.34),
		CFrame.new(0, 2.48, 0.94),
		Color3.fromRGB(238, 62, 88),
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)

	-- =========================================================================
	-- 4-BONE LEFT ARM (Shoulder -> Elbow -> Wrist -> 4-Finger Clutching Claw)
	-- =========================================================================
	addPiece(
		model,
		bLeftUpper,
		"LeftShoulder",
		Vector3.new(0.98, 0.98, 0.98),
		CFrame.identity,
		COAT_RED,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	addPiece(
		model,
		bLeftUpper,
		"LeftUpperArm",
		Vector3.new(1.75, 0.84, 0.84),
		CFrame.new(-0.14, -0.86, -0.1) * CFrame.Angles(math.rad(8), 0, math.rad(-8)) * upright,
		COAT_RED,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bLeftFore,
		"LeftElbow",
		Vector3.new(0.88, 0.88, 0.88),
		CFrame.identity,
		COAT_DARK,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	addPiece(
		model,
		bLeftFore,
		"LeftForearm",
		Vector3.new(1.55, 0.86, 0.86),
		CFrame.new(0, -0.78, 0) * upright,
		COAT_RED,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bLeftFore,
		"LeftCuff",
		Vector3.new(0.32, 1.08, 1.08),
		CFrame.new(0, -1.48, 0) * upright,
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bLeftWrist,
		"LeftPalm",
		Vector3.new(0.68, 0.62, 0.58),
		CFrame.new(0, -0.22, -0.02),
		WOOD_PALE,
		Enum.Material.Wood,
		Enum.PartType.Ball
	)
	addPiece(
		model,
		bLeftWrist,
		"LeftClawThumb",
		Vector3.new(0.15, 0.46, 0.15),
		CFrame.new(0.34, -0.38, -0.14) * CFrame.Angles(math.rad(18), 0, math.rad(-36)),
		WOOD_PALE,
		Enum.Material.Wood
	)
	-- 4 articulated clawed wooden fingers with brass knuckle pins & frosted tips (Joint_LeftFingers)
	for _, xFinger in { -0.24, -0.08, 0.08, 0.24 } do
		addPiece(
			model,
			bLeftFingers,
			"LeftKnuckle",
			Vector3.new(0.14, 0.14, 0.14),
			CFrame.new(xFinger, 0, 0),
			BRASS,
			Enum.Material.Metal,
			Enum.PartType.Ball
		)
		addPiece(
			model,
			bLeftFingers,
			"LeftFingerProx",
			Vector3.new(0.12, 0.42, 0.12),
			CFrame.new(xFinger, -0.22, -0.06) * CFrame.Angles(math.rad(16), 0, 0),
			WOOD_PALE,
			Enum.Material.Wood
		)
		addWedgePiece(
			model,
			bLeftFingers,
			"LeftFingerClaw",
			Vector3.new(0.11, 0.34, 0.14),
			CFrame.new(xFinger, -0.52, -0.18) * CFrame.Angles(math.rad(198), 0, 0),
			FROST_ICE,
			Enum.Material.Ice,
			0.15
		)
	end

	-- =========================================================================
	-- 3-BONE RIGHT ARM (Shoulder -> Elbow -> Wrist -> Masterwork Frosted Sabre)
	-- =========================================================================
	addPiece(
		model,
		bRightUpper,
		"RightShoulder",
		Vector3.new(0.98, 0.98, 0.98),
		CFrame.identity,
		COAT_RED,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	addPiece(
		model,
		bRightUpper,
		"RightUpperArm",
		Vector3.new(1.75, 0.84, 0.84),
		CFrame.new(0.14, -0.86, -0.1) * CFrame.Angles(math.rad(8), 0, math.rad(8)) * upright,
		COAT_RED,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bRightFore,
		"RightElbow",
		Vector3.new(0.88, 0.88, 0.88),
		CFrame.identity,
		COAT_DARK,
		Enum.Material.Fabric,
		Enum.PartType.Ball
	)
	addPiece(
		model,
		bRightFore,
		"RightForearm",
		Vector3.new(1.55, 0.86, 0.86),
		CFrame.new(0, -0.78, 0) * upright,
		COAT_RED,
		Enum.Material.Fabric,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bRightFore,
		"RightCuff",
		Vector3.new(0.32, 1.08, 1.08),
		CFrame.new(0, -1.48, 0) * upright,
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Cylinder
	)
	addPiece(
		model,
		bRightWrist,
		"RightHand",
		Vector3.new(0.72, 0.72, 0.72),
		CFrame.new(0, -0.2, -0.02),
		WOOD_PALE,
		Enum.Material.Wood,
		Enum.PartType.Ball
	)

	-- Masterwork Basket-Hilted Frosted Ceremonial Officer Sabre on Joint_RightWrist
	local sabreBase = CFrame.new(0, -0.2, -0.08) * CFrame.Angles(math.rad(-88), 0, math.rad(8))
	addPiece(
		model,
		bRightWrist,
		"SabreGrip",
		Vector3.new(0.26, 1.2, 0.26),
		sabreBase * CFrame.new(0, 0.05, 0),
		SHAKO_BLACK,
		Enum.Material.Leather
	)
	for _, yWrap in { -0.28, 0.04, 0.36 } do
		addPiece(
			model,
			bRightWrist,
			"SabreGripWire",
			Vector3.new(0.3, 0.07, 0.3),
			sabreBase * CFrame.new(0, yWrap, 0),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
	end
	addPiece(
		model,
		bRightWrist,
		"SabrePommel",
		Vector3.new(0.46, 0.46, 0.46),
		sabreBase * CFrame.new(0, -0.64, 0),
		BRASS_BRIGHT,
		Enum.Material.Metal,
		Enum.PartType.Ball
	)
	addPiece(
		model,
		bRightWrist,
		"SabreCrossguard",
		Vector3.new(0.42, 0.26, 1.48),
		sabreBase * CFrame.new(0, 0.7, -0.14),
		BRASS_BRIGHT,
		Enum.Material.Metal
	)
	addPiece(
		model,
		bRightWrist,
		"SabreKnuckleBow",
		Vector3.new(0.16, 1.38, 0.16),
		sabreBase * CFrame.new(0, 0.02, -0.78),
		BRASS,
		Enum.Material.Metal
	)
	for _, xRing in { -0.24, 0.24 } do
		addPiece(
			model,
			bRightWrist,
			"SabreBasketBar",
			Vector3.new(0.1, 1.15, 0.12),
			sabreBase * CFrame.new(xRing, 0.08, -0.58) * CFrame.Angles(0, 0, math.rad(xRing * 32)),
			BRASS_BRIGHT,
			Enum.Material.Metal
		)
	end
	local bladeLower = addPiece(
		model,
		bRightWrist,
		"SabreBladeLower",
		Vector3.new(0.14, 3.15, 0.52),
		sabreBase * CFrame.new(0, 2.32, -0.04),
		STEEL_BLADE,
		Enum.Material.Metal
	)
	addPiece(
		model,
		bRightWrist,
		"SabreBladeUpper",
		Vector3.new(0.12, 2.15, 0.42),
		sabreBase * CFrame.new(0, 4.86, 0.1) * CFrame.Angles(math.rad(7), 0, 0),
		STEEL_BLADE,
		Enum.Material.Metal
	)
	local bladeTip = addWedgePiece(
		model,
		bRightWrist,
		"SabreBladeTip",
		Vector3.new(0.12, 1.25, 0.42),
		sabreBase * CFrame.new(0, 6.48, 0.28) * CFrame.Angles(math.rad(10), 0, 0),
		FROST_ICE,
		Enum.Material.Ice,
		0.14
	)
	addPiece(
		model,
		bRightWrist,
		"SabreCorruptFuller",
		Vector3.new(0.18, 2.7, 0.13),
		sabreBase * CFrame.new(0, 2.2, 0.04),
		CRIMSON_EYE,
		Enum.Material.Neon
	)
	addWedgePiece(
		model,
		bRightWrist,
		"SabreFrostShardA",
		Vector3.new(0.3, 1.05, 0.38),
		sabreBase * CFrame.new(0.1, 1.24, -0.36) * CFrame.Angles(math.rad(-22), 0, math.rad(14)),
		FROST_ICE,
		Enum.Material.Ice,
		0.18
	)
	addWedgePiece(
		model,
		bRightWrist,
		"SabreFrostShardB",
		Vector3.new(0.24, 0.72, 0.3),
		sabreBase * CFrame.new(-0.1, 1.02, 0.28) * CFrame.Angles(math.rad(24), 0, math.rad(-12)),
		FROST_SNOW,
		Enum.Material.Ice,
		0.18
	)

	-- Blade frost sparks + glowing crimson-to-ice slash Trail
	local sabreSparks = Instance.new("ParticleEmitter")
	sabreSparks.Name = "SabreFrostSparks"
	sabreSparks.Color = ColorSequence.new(FROST_ICE, CRIMSON_EYE)
	sabreSparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 0),
	})
	sabreSparks.Lifetime = NumberRange.new(0.3, 0.65)
	sabreSparks.Rate = 6
	sabreSparks.Speed = NumberRange.new(1.5, 4.5)
	sabreSparks.SpreadAngle = Vector2.new(180, 180)
	sabreSparks.LightEmission = 0.9
	sabreSparks.Parent = bladeTip

	local trailAtt0 = Instance.new("Attachment")
	trailAtt0.Name = "SabreTrailBase"
	trailAtt0.Position = Vector3.new(0, -1.2, 0)
	trailAtt0.Parent = bladeLower
	local trailAtt1 = Instance.new("Attachment")
	trailAtt1.Name = "SabreTrailTip"
	trailAtt1.Position = Vector3.new(0, 0.6, 0)
	trailAtt1.Parent = bladeTip

	local sabreTrail = Instance.new("Trail")
	sabreTrail.Name = "SabreTrail"
	sabreTrail.Attachment0 = trailAtt0
	sabreTrail.Attachment1 = trailAtt1
	sabreTrail.Color = ColorSequence.new(CRIMSON_EYE, FROST_ICE)
	sabreTrail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	sabreTrail.Lifetime = 0.32
	sabreTrail.MinLength = 0.12
	sabreTrail.LightEmission = 0.95
	sabreTrail.Enabled = false
	sabreTrail.Parent = bladeLower

	-- =========================================================================
	-- 2-JOINT LEGS & 5x SCULPTED CEREMONIAL OFFICER BOOTS + ROWEL SPURS
	-- =========================================================================
	local legPairs = {
		{ Prefix = "Left", Thigh = bLeftThigh, Shin = bLeftShin },
		{ Prefix = "Right", Thigh = bRightThigh, Shin = bRightShin },
	}
	for _, leg in legPairs do
		local p = leg.Prefix
		addPiece(
			model,
			leg.Thigh,
			`{p}Hip`,
			Vector3.new(0.88, 0.88, 0.88),
			CFrame.identity,
			COAT_DARK,
			Enum.Material.Fabric,
			Enum.PartType.Ball
		)
		addPiece(
			model,
			leg.Thigh,
			`{p}Thigh`,
			Vector3.new(1.5, 0.92, 0.92),
			CFrame.new(0, -0.74, 0) * upright,
			COAT_DARK,
			Enum.Material.Wood,
			Enum.PartType.Cylinder
		)
		addPiece(
			model,
			leg.Shin,
			`{p}Knee`,
			Vector3.new(0.92, 0.92, 0.92),
			CFrame.identity,
			SHAKO_BLACK,
			Enum.Material.Leather,
			Enum.PartType.Ball
		)
		addPiece(
			model,
			leg.Shin,
			`{p}BootCuff`,
			Vector3.new(0.28, 1.18, 1.18),
			CFrame.new(0, -0.1, 0.04) * upright,
			BRASS_BRIGHT,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
		addPiece(
			model,
			leg.Shin,
			`{p}BootShaft`,
			Vector3.new(1.48, 1.0, 1.0),
			CFrame.new(0, -0.78, 0.04) * upright,
			SHAKO_BLACK,
			Enum.Material.Leather,
			Enum.PartType.Cylinder
		)
		-- Brass boot-lacing studs down the shin front
		for _, yStud in { -0.45, -0.78, -1.08 } do
			addPiece(
				model,
				leg.Shin,
				`{p}BootStud`,
				Vector3.new(0.14, 0.14, 0.14),
				CFrame.new(0, yStud, -0.48),
				BRASS_BRIGHT,
				Enum.Material.Metal,
				Enum.PartType.Ball
			)
		end
		addPiece(
			model,
			leg.Shin,
			`{p}BootSole`,
			Vector3.new(1.06, 0.42, 1.48),
			CFrame.new(0, -1.38, -0.2),
			SHAKO_BLACK,
			Enum.Material.Leather
		)
		addPiece(
			model,
			leg.Shin,
			`{p}BootToe`,
			Vector3.new(0.96, 0.56, 0.78),
			CFrame.new(0, -1.3, -0.8),
			SHAKO_BLACK,
			Enum.Material.Leather,
			Enum.PartType.Ball
		)
		addPiece(
			model,
			leg.Shin,
			`{p}BootSpurStem`,
			Vector3.new(0.18, 0.14, 0.56),
			CFrame.new(0, -1.28, 0.62),
			BRASS,
			Enum.Material.Metal
		)
		addPiece(
			model,
			leg.Shin,
			`{p}BootSpurRowel`,
			Vector3.new(0.08, 0.34, 0.34),
			CFrame.new(0, -1.28, 0.92),
			BRASS_BRIGHT,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	end

	-- Eerie crimson eye glow + swirling shadow-frost mist around the figure
	local eerieLight = Instance.new("PointLight")
	eerieLight.Name = "StalkerEyeGlow"
	eerieLight.Color = CRIMSON_EYE
	eerieLight.Brightness = 3.2
	eerieLight.Range = 26
	eerieLight.Shadows = false
	eerieLight.Parent = head

	local mist = Instance.new("ParticleEmitter")
	mist.Name = "CorruptedMist"
	mist.Color = ColorSequence.new(Color3.fromRGB(24, 14, 30), Color3.fromRGB(160, 24, 58))
	mist.Size = NumberSequence.new(1.8, 4.0)
	mist.Transparency = NumberSequence.new(0.45, 1)
	mist.Lifetime = NumberRange.new(0.7, 1.4)
	mist.Rate = 24
	mist.Speed = NumberRange.new(1, 3.6)
	mist.Parent = bTorso.Part

	model:SetAttribute("StalkerState", "Prowl")
	model:SetAttribute("StalkerLookTarget", Config.HearthPosition)
	model:SetAttribute("StalkerMoveSpeed", 0)

	model.PrimaryPart = root
	model.Parent = parent

	local builtRig: StalkerRig = {
		Model = model,
		Root = root,
		Bones = bones,
		EyeLight = eerieLight,
		HeartLight = heartLight,
		SabreTrail = sabreTrail,
	}

	applyHierarchyPose(builtRig, root.CFrame, StalkerPose.HERO_POSE)
	return builtRig
end

function StalkerService.IsActive(): boolean
	return isActive
end

function StalkerService.GetDistanceTo(position: Vector3): number?
	if not isActive or not rig then
		return nil
	end
	return (rig.Root.Position - position).Magnitude
end

-- Poses the active 24-bone Nutcracker cleanly at a given CFrame (used by spawn & Blender preview).
function StalkerService.PoseAt(rootCFrame: CFrame, customPose: StalkerPose.BonePose?)
	if not rig then
		return
	end
	applyHierarchyPose(rig, rootCFrame, customPose or StalkerPose.HERO_POSE)
end

function StalkerService.SetActive(active: boolean, worldFolder: Folder)
	if active == isActive then
		return
	end
	isActive = active
	aiState = "Prowl"
	stateTimer = 0
	lungeTargetPos = nil

	if active then
		if not rig or rig.Model.Parent == nil then
			rig = buildStalkerRig(worldFolder)
		end
		patrolAngle = math.random() * math.pi * 2
		local spawnPos = Vector3.new(
			math.cos(patrolAngle) * Config.StalkerSpawnRadius,
			4.55,
			math.sin(patrolAngle) * Config.StalkerSpawnRadius
		)
		if rig then
			applyHierarchyPose(
				rig,
				CFrame.lookAt(spawnPos, Vector3.new(0, 4.55, 0)),
				StalkerPose.HERO_POSE
			)
			rig.Model:SetAttribute("StalkerState", aiState)
			rig.Model:SetAttribute("StalkerLookTarget", Config.HearthPosition)
		end
	else
		if rig then
			rig.Model:Destroy()
			rig = nil
		end
	end
end

function StalkerService.ClearPlayer(player: Player)
	lastAttackTime[player] = nil
	lastWarnTime[player] = nil
end

function StalkerService.Step(dt: number, callbacks: StalkerCallbacks)
	if not isActive or not rig then
		return
	end

	local now = os.clock()
	local currentPos = rig.Root.Position
	local hearthFire = callbacks.GetHearthFire()
	local nightNumber = callbacks.GetNightNumber()
	local baseSpeed = SurvivalMath.ComputeStalkerSpeed(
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

	-- Advance timed states (Recoil / Windup / Lunge)
	if stateTimer > 0 then
		stateTimer -= dt
		if stateTimer <= 0 then
			if aiState == "Windup" then
				aiState = "Lunge"
				stateTimer = Config.StalkerLungeDuration
				lungeTargetPos = nearestPos
			else
				aiState = if nearestTarget then "Hunt" else "Prowl"
				lungeTargetPos = nil
			end
		end
	else
		aiState = if nearestTarget then "Hunt" else "Prowl"
	end

	-- Begin telegraphed Windup when closing in on a vulnerable scout
	if nearestTarget and nearestPos then
		local timeSinceHit = now - (lastAttackTime[nearestTarget] or 0)
		if
			SurvivalMath.ShouldStartStalkerWindup(
				nearestDist,
				Config.StalkerWindupDistance,
				timeSinceHit,
				Config.StalkerAttackCooldown,
				aiState
			)
		then
			aiState = "Windup"
			stateTimer = Config.StalkerWindupDuration
			lungeTargetPos = nearestPos
			if now - (lastWarnTime[nearestTarget] or 0) >= 2.0 then
				lastWarnTime[nearestTarget] = now
				callbacks.OnWarnPlayer(nearestTarget)
			end
		elseif nearestDist <= Config.StalkerWarnDistance then
			local prevWarn = lastWarnTime[nearestTarget] or 0
			if now - prevWarn >= 5.0 then
				lastWarnTime[nearestTarget] = now
				callbacks.OnWarnPlayer(nearestTarget)
			end
		end

		-- Strike player if within reach (never during Recoil)
		if aiState ~= "Recoil" and nearestDist <= Config.StalkerAttackDistance then
			local prevHit = lastAttackTime[nearestTarget] or 0
			if now - prevHit >= Config.StalkerAttackCooldown then
				lastAttackTime[nearestTarget] = now
				callbacks.OnPlayerStruck(nearestTarget)
			end
		end
	end

	local speed = baseSpeed * SurvivalMath.ComputeStalkerSpeedMultiplier(aiState)
	local desiredPos: Vector3

	if aiState == "Recoil" then
		local away = Vector3.new(
			currentPos.X - Config.HearthPosition.X,
			0,
			currentPos.Z - Config.HearthPosition.Z
		)
		local dir = if away.Magnitude > 0.05 then away.Unit else Vector3.new(1, 0, 0)
		desiredPos = currentPos + dir * (speed * dt)
	elseif aiState == "Lunge" and (lungeTargetPos or nearestPos) then
		local goal = (nearestPos or lungeTargetPos) :: Vector3
		local flatDir = Vector3.new(goal.X - currentPos.X, 0, goal.Z - currentPos.Z)
		if flatDir.Magnitude > 0.05 then
			desiredPos = currentPos + flatDir.Unit * math.min(flatDir.Magnitude, speed * dt)
		else
			desiredPos = currentPos
		end
	elseif nearestTarget and nearestPos then
		local flatDir = Vector3.new(nearestPos.X - currentPos.X, 0, nearestPos.Z - currentPos.Z)
		if flatDir.Magnitude > 0.05 then
			desiredPos = currentPos + flatDir.Unit * math.min(flatDir.Magnitude, speed * dt)
		else
			desiredPos = currentPos
		end
	else
		-- No exposed players: prowl just outside the firelight edge
		patrolAngle += dt * 0.42
		local orbitRadius = Config.SafeZoneRadius + 24
		local orbitPoint = Vector3.new(
			math.cos(patrolAngle) * orbitRadius,
			4.55,
			math.sin(patrolAngle) * orbitRadius
		)
		local toOrbit = Vector3.new(orbitPoint.X - currentPos.X, 0, orbitPoint.Z - currentPos.Z)
		if toOrbit.Magnitude > 0.1 then
			desiredPos = currentPos + toOrbit.Unit * math.min(toOrbit.Magnitude, speed * dt)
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
			4.55,
			Config.HearthPosition.Z + outward.Z * (Config.SafeZoneRadius + 10)
		)
		aiState = "Recoil"
		stateTimer = Config.StalkerRecoilDuration
		lungeTargetPos = nil
		if now - lastRepelCue >= 4.0 then
			lastRepelCue = now
			callbacks.OnRepelled()
		end
	end

	local lookTarget = if nearestPos
		then nearestPos
		else Vector3.new(Config.HearthPosition.X, 4.55, Config.HearthPosition.Z)
	local flatLookTarget = Vector3.new(lookTarget.X, 4.55, lookTarget.Z)
	if (flatLookTarget - desiredPos).Magnitude < 0.05 then
		flatLookTarget = desiredPos + Vector3.new(0, 0, -1)
	end

	-- Server replicates ONLY the single anchored root CFrame + lightweight AI state attributes.
	-- Every client animates all 24 Motor6D joints at 60+ FPS in StalkerAnimator.luau!
	rig.Root.CFrame = CFrame.lookAt(Vector3.new(desiredPos.X, 4.55, desiredPos.Z), flatLookTarget)
	rig.Model:SetAttribute("StalkerState", aiState)
	rig.Model:SetAttribute("StalkerLookTarget", lookTarget)
	rig.Model:SetAttribute("StalkerMoveSpeed", speed)
end

return StalkerService
