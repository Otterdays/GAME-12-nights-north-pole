--!strict
-- Silky 60+ FPS client-side articulated animator for the Corrupted Nutcracker.
-- Drives all 24 Motor6D joints locally on RenderStepped with smooth state blending, live
-- head-tracking, expressive animated brows, jaw-clack lever sync, real second-order damped
-- springs on plume/tassel/cape, ratcheting brass winding key & counter-rotating chest gear,
-- clutching 4-finger claw, wrist-snapping sabre, boot-stomp snow bursts, and lunge slash VFX.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StalkerPose = require(Shared:WaitForChild("StalkerPose"))

local AtmosphereController = require(script.Parent.AtmosphereController)
local AudioController = require(script.Parent.AudioController)

local BASE_C0: { [string]: CFrame } = {}
for name, offset in StalkerPose.JOINT_OFFSETS do
	BASE_C0[name] = CFrame.new(offset[1], offset[2], offset[3])
end

type BoundNutcracker = {
	Model: Model,
	Root: BasePart,
	Joints: { [string]: Motor6D },
	EyeLight: PointLight?,
	HeartLight: PointLight?,
	SabreTrail: Trail?,
	SabreSparks: ParticleEmitter?,
	FrostBreath: ParticleEmitter?,
	EyeWisps: { ParticleEmitter },
	LeftBoot: BasePart?,
	RightBoot: BasePart?,
	Clock: StalkerPose.AnimClock,
	CurrentPose: StalkerPose.BonePose,
	LastState: StalkerPose.StalkerState,
}

local JOINT_NAMES = {
	"Torso",
	"ChestGear",
	"Head",
	"BrowL",
	"BrowR",
	"Jaw",
	"JawLever",
	"Plume",
	"ShakoTassel",
	"LeftUpperArm",
	"LeftForearm",
	"LeftWrist",
	"LeftFingers",
	"RightUpperArm",
	"RightForearm",
	"RightWrist",
	"LeftThigh",
	"LeftShin",
	"RightThigh",
	"RightShin",
	"CapeCenter",
	"CoatTailL",
	"CoatTailR",
	"ClockworkKey",
}

local StalkerAnimator = {}

local activeRig: BoundNutcracker? = nil
local worldConnections: { RBXScriptConnection } = {}
local renderConn: RBXScriptConnection? = nil

local function parseState(raw: unknown): StalkerPose.StalkerState
	if raw == "Hunt" then
		return "Hunt"
	elseif raw == "Windup" then
		return "Windup"
	elseif raw == "Lunge" then
		return "Lunge"
	elseif raw == "Recoil" then
		return "Recoil"
	end
	return "Prowl"
end

-- Spawns a crisp local puff of kicked-up snow under the stomping boot sole (zero server traffic).
local function spawnSnowKick(position: Vector3, heavy: boolean)
	local anchor = Instance.new("Part")
	anchor.Name = "NutcrackerStepSnow"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.CFrame = CFrame.new(position.X, math.max(0.2, position.Y - 0.15), position.Z)
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1

	local emitter = Instance.new("ParticleEmitter")
	emitter.Color = ColorSequence.new(Color3.fromRGB(234, 244, 255), Color3.fromRGB(154, 206, 245))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if heavy then 0.62 else 0.38),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.22),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.35, 0.7)
	emitter.Rate = 0
	emitter.Speed = NumberRange.new(3.5, if heavy then 10.5 else 6.5)
	emitter.SpreadAngle = Vector2.new(88, 88)
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.Parent = anchor

	anchor.Parent = workspace
	emitter:Emit(if heavy then 14 else 8)

	task.delay(0.85, function()
		anchor:Destroy()
	end)
end

local function bindNutcracker(model: Instance)
	if not model:IsA("Model") or model.Name ~= "CorruptedNutcracker" then
		return
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return
	end

	local joints: { [string]: Motor6D } = {}
	for _, name in JOINT_NAMES do
		local found = model:FindFirstChild(`Joint_{name}`, true)
		if found and found:IsA("Motor6D") then
			joints[name] = found
		end
	end
	if not joints.Torso then
		return
	end

	local eyeLightInst = model:FindFirstChild("StalkerEyeGlow", true)
	local heartLightInst = model:FindFirstChild("HeartGlow", true)
	local trailInst = model:FindFirstChild("SabreTrail", true)
	local sabreSparksInst = model:FindFirstChild("SabreFrostSparks", true)
	local breathInst = model:FindFirstChild("FrostBreath", true)
	local leftBootInst = model:FindFirstChild("LeftBootSole", true)
	local rightBootInst = model:FindFirstChild("RightBootSole", true)

	local eyeWisps: { ParticleEmitter } = {}
	for _, desc in model:GetDescendants() do
		if desc.Name == "EyeEmberWisp" and desc:IsA("ParticleEmitter") then
			table.insert(eyeWisps, desc)
		end
	end

	activeRig = {
		Model = model,
		Root = root,
		Joints = joints,
		EyeLight = if eyeLightInst and eyeLightInst:IsA("PointLight") then eyeLightInst else nil,
		HeartLight = if heartLightInst and heartLightInst:IsA("PointLight")
			then heartLightInst
			else nil,
		SabreTrail = if trailInst and trailInst:IsA("Trail") then trailInst else nil,
		SabreSparks = if sabreSparksInst and sabreSparksInst:IsA("ParticleEmitter")
			then sabreSparksInst
			else nil,
		FrostBreath = if breathInst and breathInst:IsA("ParticleEmitter") then breathInst else nil,
		EyeWisps = eyeWisps,
		LeftBoot = if leftBootInst and leftBootInst:IsA("BasePart") then leftBootInst else nil,
		RightBoot = if rightBootInst and rightBootInst:IsA("BasePart") then rightBootInst else nil,
		Clock = StalkerPose.NewClock(),
		CurrentPose = table.clone(StalkerPose.HERO_POSE),
		LastState = parseState(model:GetAttribute("StalkerState")),
	}
end

local function computeHeadTrackAngles(rootCF: CFrame, targetPos: Vector3): (number, number)
	local localOffset = rootCF:PointToObjectSpace(targetPos)
	local flatDist = math.sqrt(localOffset.X * localOffset.X + localOffset.Z * localOffset.Z)
	if flatDist < 0.1 then
		return 0, 0
	end
	local yaw = math.atan2(-localOffset.X, -localOffset.Z)
	local pitch = math.atan2(localOffset.Y - 2.6, flatDist)
	return yaw, pitch
end

local function applyMotors(bound: BoundNutcracker, pose: StalkerPose.BonePose)
	local j = bound.Joints
	if j.Torso then
		j.Torso.C0 = BASE_C0.Torso
			* CFrame.new(0, pose.RootBob, 0)
			* CFrame.Angles(pose.TorsoPitch, pose.TorsoYaw, pose.TorsoRoll)
	end
	if j.ChestGear then
		j.ChestGear.C0 = BASE_C0.ChestGear * CFrame.Angles(0, 0, pose.ChestGearSpin)
	end
	if j.Head then
		j.Head.C0 = BASE_C0.Head * CFrame.Angles(pose.HeadPitch, pose.HeadYaw, pose.HeadRoll)
	end
	if j.BrowL then
		j.BrowL.C0 = BASE_C0.BrowL * CFrame.Angles(pose.BrowLPitch, 0, pose.BrowLRoll)
	end
	if j.BrowR then
		j.BrowR.C0 = BASE_C0.BrowR * CFrame.Angles(pose.BrowRPitch, 0, pose.BrowRRoll)
	end
	if j.Jaw then
		j.Jaw.C0 = BASE_C0.Jaw * CFrame.Angles(-pose.JawOpen, 0, 0)
	end
	if j.JawLever then
		j.JawLever.C0 = BASE_C0.JawLever * CFrame.Angles(pose.JawLeverPitch, 0, 0)
	end
	if j.Plume then
		j.Plume.C0 = BASE_C0.Plume * CFrame.Angles(pose.PlumePitch, 0, pose.PlumeRoll)
	end
	if j.ShakoTassel then
		j.ShakoTassel.C0 = BASE_C0.ShakoTassel * CFrame.Angles(pose.TasselPitch, 0, pose.TasselRoll)
	end
	if j.LeftUpperArm then
		j.LeftUpperArm.C0 = BASE_C0.LeftUpperArm
			* CFrame.Angles(pose.LeftShoulderPitch, 0, pose.LeftShoulderRoll)
	end
	if j.LeftForearm then
		j.LeftForearm.C0 = BASE_C0.LeftForearm * CFrame.Angles(pose.LeftElbowBend, 0, 0)
	end
	if j.LeftWrist then
		j.LeftWrist.C0 = BASE_C0.LeftWrist * CFrame.Angles(pose.LeftWristPitch, 0, 0)
	end
	if j.LeftFingers then
		j.LeftFingers.C0 = BASE_C0.LeftFingers * CFrame.Angles(pose.LeftFingerCurl, 0, 0)
	end
	if j.RightUpperArm then
		j.RightUpperArm.C0 = BASE_C0.RightUpperArm
			* CFrame.Angles(pose.RightShoulderPitch, 0, pose.RightShoulderRoll)
	end
	if j.RightForearm then
		j.RightForearm.C0 = BASE_C0.RightForearm * CFrame.Angles(pose.RightElbowBend, 0, 0)
	end
	if j.RightWrist then
		j.RightWrist.C0 = BASE_C0.RightWrist
			* CFrame.Angles(pose.RightWristPitch, 0, pose.RightWristRoll)
	end
	if j.LeftThigh then
		j.LeftThigh.C0 = BASE_C0.LeftThigh * CFrame.Angles(pose.LeftHipPitch, 0, 0)
	end
	if j.LeftShin then
		j.LeftShin.C0 = BASE_C0.LeftShin * CFrame.Angles(-pose.LeftKneeBend, 0, 0)
	end
	if j.RightThigh then
		j.RightThigh.C0 = BASE_C0.RightThigh * CFrame.Angles(pose.RightHipPitch, 0, 0)
	end
	if j.RightShin then
		j.RightShin.C0 = BASE_C0.RightShin * CFrame.Angles(-pose.RightKneeBend, 0, 0)
	end
	if j.CapeCenter then
		j.CapeCenter.C0 = BASE_C0.CapeCenter
			* CFrame.Angles(-pose.CapeCenterPitch, 0, pose.CapeCenterRoll)
	end
	if j.CoatTailL then
		j.CoatTailL.C0 = BASE_C0.CoatTailL * CFrame.Angles(-pose.CoatTailLeftPitch, 0, 0)
	end
	if j.CoatTailR then
		j.CoatTailR.C0 = BASE_C0.CoatTailR * CFrame.Angles(-pose.CoatTailRightPitch, 0, 0)
	end
	if j.ClockworkKey then
		j.ClockworkKey.C0 = BASE_C0.ClockworkKey * CFrame.Angles(0, 0, pose.KeySpin)
	end

	if bound.EyeLight then
		bound.EyeLight.Brightness = pose.EyeBrightness
	end
	if bound.HeartLight then
		bound.HeartLight.Brightness = 0.55 + pose.HeartPulse * 0.95
	end
	if bound.SabreTrail then
		bound.SabreTrail.Enabled = pose.TrailEnabled
	end
end

local function onRenderStepped(dt: number)
	local bound = activeRig
	if not bound then
		local worldFolder = workspace:FindFirstChild("NorthPoleWorld")
		local candidate = if worldFolder
			then worldFolder:FindFirstChild("CorruptedNutcracker")
			else nil
		if candidate then
			bindNutcracker(candidate)
		end
		return
	end

	if bound.Model.Parent == nil or bound.Root.Parent == nil then
		activeRig = nil
		return
	end

	local state: StalkerPose.StalkerState = parseState(bound.Model:GetAttribute("StalkerState"))
	local rawTarget = bound.Model:GetAttribute("StalkerLookTarget")
	local trackYaw, trackPitch = 0, 0
	if typeof(rawTarget) == "Vector3" then
		trackYaw, trackPitch = computeHeadTrackAngles(bound.Root.CFrame, rawTarget)
	end

	-- State-entry dramatic bursts (icy windup exhale, lunge sabre spark explosion, recoil recoil!)
	if state ~= bound.LastState then
		if state == "Windup" then
			if bound.FrostBreath then
				bound.FrostBreath:Emit(16)
			end
			if bound.SabreSparks then
				bound.SabreSparks:Emit(14)
			end
		elseif state == "Lunge" then
			if bound.SabreSparks then
				bound.SabreSparks:Emit(24)
			end
			bound.Clock.CapePitchSpring.Velocity += 9.5
			bound.Clock.PlumePitchSpring.Velocity += 8.0
		elseif state == "Recoil" then
			if bound.FrostBreath then
				bound.FrostBreath:Emit(10)
			end
			bound.Clock.PlumePitchSpring.Velocity -= 8.0
		end
		bound.LastState = state
	end

	-- Dynamic VFX intensity scaling by state
	local aggressive = state == "Hunt" or state == "Windup" or state == "Lunge"
	if bound.FrostBreath then
		bound.FrostBreath.Rate = if aggressive then 14 else 4
	end
	if bound.SabreSparks then
		bound.SabreSparks.Rate = if state == "Windup" or state == "Lunge"
			then 22
			elseif state == "Hunt" then 10
			else 4
	end
	for _, wisp in bound.EyeWisps do
		if wisp.Parent ~= nil then
			wisp.Rate = if state == "Windup" or state == "Lunge"
				then 20
				elseif state == "Hunt" then 11
				else 4
		end
	end

	local events = StalkerPose.StepClock(bound.Clock, state, dt)
	if events.JawClacked and bound.FrostBreath then
		bound.FrostBreath:Emit(6)
	end

	if events.StepFoot then
		local boot = if events.StepFoot == "Left" then bound.LeftBoot else bound.RightBoot
		local stepPos = if boot then boot.Position else bound.Root.Position - Vector3.new(0, 4.3, 0)
		local heavy = state == "Hunt" or state == "Lunge"
		spawnSnowKick(stepPos, heavy)
		AudioController.PlayStalkerStep(stepPos, heavy)

		local localChar = Players.LocalPlayer.Character
		local localHrp = if localChar then localChar:FindFirstChild("HumanoidRootPart") else nil
		if localHrp and localHrp:IsA("BasePart") then
			local dist = (localHrp.Position - stepPos).Magnitude
			if dist < 36 then
				local strength = (1 - dist / 36) * (if heavy then 0.095 else 0.045)
				AtmosphereController.AddTrauma(strength)
			end
		end
	end

	local targetPose = StalkerPose.ComputeTarget(state, bound.Clock, trackYaw, trackPitch)
	local responsiveness = if state == "Windup" or state == "Lunge" then 19 else 11
	bound.CurrentPose = StalkerPose.Blend(bound.CurrentPose, targetPose, dt, responsiveness)
	applyMotors(bound, bound.CurrentPose)
end

local function watchWorldFolder(worldFolder: Instance)
	for _, conn in worldConnections do
		conn:Disconnect()
	end
	table.clear(worldConnections)

	local existing = worldFolder:FindFirstChild("CorruptedNutcracker")
	if existing then
		bindNutcracker(existing)
	end

	table.insert(
		worldConnections,
		worldFolder.ChildAdded:Connect(function(child: Instance)
			if child.Name == "CorruptedNutcracker" then
				task.defer(bindNutcracker, child)
			end
		end)
	)
	table.insert(
		worldConnections,
		worldFolder.ChildRemoved:Connect(function(child: Instance)
			if activeRig and activeRig.Model == child then
				activeRig = nil
			end
		end)
	)
end

function StalkerAnimator.Start()
	if renderConn then
		return
	end
	local existingWorld = workspace:FindFirstChild("NorthPoleWorld")
	if existingWorld then
		watchWorldFolder(existingWorld)
	end
	workspace.ChildAdded:Connect(function(child: Instance)
		if child.Name == "NorthPoleWorld" then
			watchWorldFolder(child)
		end
	end)
	renderConn = RunService.RenderStepped:Connect(onRenderStepped)
end

return StalkerAnimator
