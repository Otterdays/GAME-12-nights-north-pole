--!strict
-- Pure, Roblox-independent 20-bone hierarchical animation, clockwork ratchets, and real
-- second-order damped spring physics for the Corrupted Nutcracker. Shared between server
-- (initial/headless posing), client (60+ FPS silky Motor6D animation), and Lune unit tests.

export type StalkerState = "Prowl" | "Hunt" | "Windup" | "Lunge" | "Recoil"

export type SpringState = {
	Value: number,
	Velocity: number,
}

export type BonePose = {
	-- Torso root offset (bob, breathing heave, lean, counter-twist, sway)
	RootBob: number,
	TorsoPitch: number,
	TorsoYaw: number,
	TorsoRoll: number,
	-- Spinning toothed brass gear visible inside the cracked crimson chest
	ChestGearSpin: number,
	-- Head tracking & eerie clockwork doll head-snaps
	HeadPitch: number,
	HeadYaw: number,
	HeadRoll: number,
	-- Expressive animated wooden eyebrows
	BrowLPitch: number,
	BrowLRoll: number,
	BrowRPitch: number,
	BrowRRoll: number,
	-- Hinged wooden jaw & classic nutcracker back-of-head lever
	JawOpen: number,
	JawLeverPitch: number,
	-- Real spring-damped secondary plume & hanging Shako gold tassel
	PlumePitch: number,
	PlumeRoll: number,
	TasselPitch: number,
	TasselRoll: number,
	-- Articulated 4-bone Left Arm (shoulder -> elbow -> wrist -> clutching claw fingers)
	LeftShoulderPitch: number,
	LeftShoulderRoll: number,
	LeftElbowBend: number,
	LeftWristPitch: number,
	LeftFingerCurl: number,
	-- Articulated 3-bone Right Arm (shoulder -> elbow -> wrist-snapping frosted sabre)
	RightShoulderPitch: number,
	RightShoulderRoll: number,
	RightElbowBend: number,
	RightWristPitch: number,
	RightWristRoll: number,
	-- Articulated 2-joint legs (hip -> knee)
	LeftHipPitch: number,
	LeftKneeBend: number,
	RightHipPitch: number,
	RightKneeBend: number,
	-- Secondary spring-damped billowing cape & split coat tails
	CapeCenterPitch: number,
	CapeCenterRoll: number,
	CoatTailLeftPitch: number,
	CoatTailRightPitch: number,
	-- Mechanical ratcheting brass winding key on back
	KeySpin: number,
	-- Expressive light & trail intensities
	EyeBrightness: number,
	HeartPulse: number,
	TrailEnabled: boolean,
}

export type AnimClock = {
	MarchPhase: number,
	IdleTime: number,
	KeyAccum: number,
	SnapTimer: number,
	SnapTargetRoll: number,
	SnapTargetYaw: number,
	CurrentSnapRoll: number,
	CurrentSnapYaw: number,
	PrevStrideSin: number,
	PrevJawCycle: number,
	-- Real second-order damped springs for organic secondary inertia
	PlumePitchSpring: SpringState,
	PlumeRollSpring: SpringState,
	TasselRollSpring: SpringState,
	CapePitchSpring: SpringState,
	CapeRollSpring: SpringState,
}

export type StepEvents = {
	StepFoot: "Left" | "Right" | nil,
	JawClacked: boolean,
	KeyTicked: boolean,
}

local StalkerPose = {}

-- Canonical 20-bone anatomical rest offsets (pure {x, y, z} tuples so Lune tests stay Roblox-free)
StalkerPose.JOINT_OFFSETS = table.freeze({
	Torso = { 0, 0, 0 },
	ChestGear = { 0, 0.52, -0.87 },
	Head = { 0, 1.92, 0 },
	BrowL = { -0.46, 1.5, -1.16 },
	BrowR = { 0.46, 1.5, -1.16 },
	Jaw = { 0, 0.34, -0.58 },
	JawLever = { 0, 0.62, 1.08 },
	Plume = { 0, 4.72, -0.58 },
	ShakoTassel = { 1.38, 3.35, -0.35 },
	LeftUpperArm = { -1.82, 1.28, 0 },
	LeftForearm = { -0.24, -1.7, -0.22 },
	LeftWrist = { 0, -1.68, -0.04 },
	LeftFingers = { 0, -0.32, -0.18 },
	RightUpperArm = { 1.82, 1.28, 0 },
	RightForearm = { 0.24, -1.7, -0.22 },
	RightWrist = { 0, -1.68, -0.04 },
	LeftThigh = { -0.76, -1.52, 0 },
	LeftShin = { 0, -1.44, -0.04 },
	RightThigh = { 0.76, -1.52, 0 },
	RightShin = { 0, -1.44, -0.04 },
	CapeCenter = { 0, 1.58, 0.88 },
	CoatTailL = { -0.78, -1.08, 0.72 },
	CoatTailR = { 0.78, -1.08, 0.72 },
	ClockworkKey = { 0, 0.45, 0.96 },
} :: { [string]: { number } })

local function isFiniteNumber(value: unknown): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

local function lerp(a: number, b: number, alpha: number): number
	return a + (b - a) * alpha
end

local function clamp(x: number, lo: number, hi: number): number
	if x < lo then
		return lo
	end
	if x > hi then
		return hi
	end
	return x
end

-- Real second-order damped harmonic spring for silky secondary cloth/plume/tassel inertia.
function StalkerPose.StepSpring(
	spring: SpringState,
	target: number,
	dt: number,
	stiffness: number,
	damping: number
): number
	if not isFiniteNumber(dt) or dt <= 0 or not isFiniteNumber(target) then
		return spring.Value
	end
	local safeDt = math.min(dt, 0.05)
	local accel = (target - spring.Value) * stiffness - spring.Velocity * damping
	spring.Velocity += accel * safeDt
	spring.Value += spring.Velocity * safeDt
	return spring.Value
end

-- Mechanical clockwork spring-detent ratchet: turns in crisp 45-degree ticks with brief holds
-- so the brass winding key & chest gear read like a haunted wind-up automaton.
function StalkerPose.ComputeRatchetAngle(accumulatedTicks: number): number
	if not isFiniteNumber(accumulatedTicks) then
		return 0
	end
	local stepIndex = math.floor(accumulatedTicks)
	local frac = accumulatedTicks - stepIndex
	local progress = 0
	if frac > 0.6 then
		local t = (frac - 0.6) / 0.4
		progress = t * t * (3 - 2 * t) + math.sin(t * math.pi) * 0.09
	end
	return (stepIndex + progress) * (math.pi * 0.25)
end

-- Sharp asymmetric nutcracker jaw chomp: brisk opening followed by a hard wooden CLACK shut.
function StalkerPose.ComputeJawClack(phase: number, amplitudeRad: number): number
	if not isFiniteNumber(phase) or not isFiniteNumber(amplitudeRad) then
		return 0
	end
	local cycle = (phase / (math.pi * 2)) % 1
	local openRatio = 0
	if cycle < 0.65 then
		local t = cycle / 0.65
		openRatio = math.sin(t * math.pi * 0.5)
	elseif cycle < 0.82 then
		local t = (cycle - 0.65) / 0.17
		openRatio = 1 - t * t
	else
		openRatio = 0
	end
	return math.max(0, openRatio * amplitudeRad)
end

-- Two-joint wooden-soldier stride kinematics: hip swing + knee lift on the forward swing,
-- snapping straight like a toy soldier on heel strike!
function StalkerPose.ComputeLegAngles(
	strideSin: number,
	strideCos: number,
	hipAmpRad: number,
	kneeAmpRad: number
): (number, number)
	local hip = strideSin * hipAmpRad
	local lift = math.max(0, strideCos)
	local knee = (lift * lift) * kneeAmpRad
	return hip, knee
end

function StalkerPose.NewClock(): AnimClock
	return {
		MarchPhase = 0.65,
		IdleTime = 0,
		KeyAccum = 0,
		SnapTimer = 1.6,
		SnapTargetRoll = 0,
		SnapTargetYaw = 0,
		CurrentSnapRoll = 0,
		CurrentSnapYaw = 0,
		PrevStrideSin = math.sin(0.65),
		PrevJawCycle = 0,
		PlumePitchSpring = { Value = math.rad(14), Velocity = 0 },
		PlumeRollSpring = { Value = 0, Velocity = 0 },
		TasselRollSpring = { Value = math.rad(8), Velocity = 0 },
		CapePitchSpring = { Value = math.rad(20), Velocity = 0 },
		CapeRollSpring = { Value = 0, Velocity = 0 },
	}
end

-- Advances animation clock, springs, and returns discrete mechanical/footstep beat events.
function StalkerPose.StepClock(clock: AnimClock, state: StalkerState, dt: number): StepEvents
	local safeDt = if isFiniteNumber(dt) and dt > 0 then math.min(dt, 0.15) else 0
	clock.IdleTime += safeDt

	local cadence = if state == "Lunge"
		then 15.0
		elseif state == "Hunt" then 9.4
		elseif state == "Windup" then 2.4
		elseif state == "Recoil" then 5.4
		else 4.9

	clock.MarchPhase += safeDt * cadence

	-- Clockwork ratchet ticks faster while hunting, stalls & shudders in firelight recoil
	local keyRate = if state == "Lunge"
		then 4.8
		elseif state == "Hunt" then 3.2
		elseif state == "Windup" then 1.5
		elseif state == "Recoil" then 0.35
		else 1.4
	local prevTickFloor = math.floor(clock.KeyAccum)
	clock.KeyAccum += safeDt * keyRate
	local keyTicked = math.floor(clock.KeyAccum) > prevTickFloor

	-- Eerie periodic mechanical doll head-snap during Prowl & Hunt
	clock.SnapTimer -= safeDt
	if clock.SnapTimer <= 0 then
		if state == "Prowl" or state == "Hunt" then
			local dir = if math.sin(clock.IdleTime * 7.3) >= 0 then 1 else -1
			local amp = if state == "Prowl" then 18 else 14
			clock.SnapTargetRoll = math.rad(dir * amp)
			clock.SnapTargetYaw = math.rad(dir * (amp * 0.6))
			clock.SnapTimer = 1.5 + math.abs(math.cos(clock.IdleTime * 3.1)) * 1.8
			-- Kick plume & tassel springs when the head snaps mechanically!
			clock.PlumeRollSpring.Velocity -= dir * 7.5
			clock.TasselRollSpring.Velocity -= dir * 9.5
		else
			clock.SnapTargetRoll = 0
			clock.SnapTargetYaw = 0
			clock.SnapTimer = 0.9
		end
	elseif clock.SnapTimer < 0.72 and (state == "Prowl" or state == "Hunt") then
		clock.SnapTargetRoll = 0
		clock.SnapTargetYaw = 0
	end

	local snapAlpha = 1 - math.exp(-safeDt * 20)
	clock.CurrentSnapRoll = lerp(clock.CurrentSnapRoll, clock.SnapTargetRoll, snapAlpha)
	clock.CurrentSnapYaw = lerp(clock.CurrentSnapYaw, clock.SnapTargetYaw, snapAlpha)

	-- Detect boot-stomp zero-crossings for snow-kick VFX & wooden footstep clacks
	local curSin = math.sin(clock.MarchPhase)
	local stepFoot: "Left" | "Right" | nil = nil
	if state ~= "Windup" then
		if clock.PrevStrideSin < 0 and curSin >= 0 then
			stepFoot = "Left"
			clock.PlumePitchSpring.Velocity += 4.2
			clock.CapePitchSpring.Velocity += 2.6
		elseif clock.PrevStrideSin > 0 and curSin <= 0 then
			stepFoot = "Right"
			clock.PlumePitchSpring.Velocity += 4.2
			clock.CapePitchSpring.Velocity += 2.6
		end
	end
	clock.PrevStrideSin = curSin

	-- Detect exact jaw-clack shut beat (crossing 0.80 in the jaw cycle during Hunt/Prowl)
	local jawSpeed = if state == "Hunt" then 0.9 else 0.65
	local curJawCycle = ((clock.MarchPhase * jawSpeed) / (math.pi * 2)) % 1
	local jawClacked = (state == "Hunt" or state == "Prowl")
		and clock.PrevJawCycle < 0.8
		and curJawCycle >= 0.8
	clock.PrevJawCycle = curJawCycle

	-- Drive real second-order damped springs for secondary cloth & feather inertia
	local windGust = math.sin(clock.IdleTime * 2.1) * math.rad(6)
		+ math.sin(clock.IdleTime * 5.3) * math.rad(3)
	local plumePitchTarget = if state == "Lunge"
		then math.rad(34)
		elseif state == "Windup" then math.rad(-22)
		elseif state == "Recoil" then math.rad(-26)
		elseif state == "Hunt" then math.rad(16) + math.cos(clock.MarchPhase) * math.rad(8)
		else math.rad(7) + math.cos(clock.MarchPhase) * math.rad(4)
	local plumeRollTarget = -clock.CurrentSnapRoll * 0.7 - curSin * math.rad(8) + windGust * 0.6
	local tasselRollTarget = math.rad(10)
		- clock.CurrentSnapRoll * 0.9
		- curSin * math.rad(12)
		+ windGust
	local capePitchTarget = if state == "Lunge"
		then math.rad(48)
		elseif state == "Hunt" then math.rad(28) + math.abs(curSin) * math.rad(10)
		elseif state == "Windup" then math.rad(20)
		elseif state == "Recoil" then math.rad(6)
		else math.rad(14) + math.abs(curSin) * math.rad(5)
	local capeRollTarget = -curSin * math.rad(7) + windGust * 1.1

	StalkerPose.StepSpring(clock.PlumePitchSpring, plumePitchTarget, safeDt, 78, 8.5)
	StalkerPose.StepSpring(clock.PlumeRollSpring, plumeRollTarget, safeDt, 72, 7.8)
	StalkerPose.StepSpring(clock.TasselRollSpring, tasselRollTarget, safeDt, 56, 6.2)
	StalkerPose.StepSpring(clock.CapePitchSpring, capePitchTarget, safeDt, 46, 6.8)
	StalkerPose.StepSpring(clock.CapeRollSpring, capeRollTarget, safeDt, 42, 6.4)

	return {
		StepFoot = stepFoot,
		JawClacked = jawClacked,
		KeyTicked = keyTicked,
	}
end

-- Computes target 20-bone pose for the current AI state, spring clock, and live head tracking.
function StalkerPose.ComputeTarget(
	state: StalkerState,
	clock: AnimClock,
	headTrackYaw: number?,
	headTrackPitch: number?
): BonePose
	local phase = clock.MarchPhase
	local s = math.sin(phase)
	local c = math.cos(phase)
	local breath = math.sin(clock.IdleTime * 2.6)
	local keySpin = StalkerPose.ComputeRatchetAngle(clock.KeyAccum)
	local chestGearSpin = -keySpin * 1.5 -- interlocked counter-rotating brass gear!
	local heartPulse = 0.5
		+ 0.5
			* math.sin(clock.IdleTime * (if state == "Hunt" or state == "Lunge" then 8.0 else 3.6))

	local trackYaw = clamp(headTrackYaw or 0, math.rad(-40), math.rad(40))
	local trackPitch = clamp(headTrackPitch or 0, math.rad(-18), math.rad(16))

	local plumeP = clamp(clock.PlumePitchSpring.Value, math.rad(-42), math.rad(46))
	local plumeR = clamp(clock.PlumeRollSpring.Value, math.rad(-38), math.rad(38))
	local tasselR = clamp(clock.TasselRollSpring.Value, math.rad(-35), math.rad(45))
	local capeP = clamp(clock.CapePitchSpring.Value, math.rad(2), math.rad(62))
	local capeR = clamp(clock.CapeRollSpring.Value, math.rad(-26), math.rad(26))

	if state == "Windup" then
		local jaw = math.rad(32)
		return {
			RootBob = 0.14 + breath * 0.05,
			TorsoPitch = math.rad(10),
			TorsoYaw = math.rad(-24),
			TorsoRoll = math.rad(-7),
			ChestGearSpin = chestGearSpin,
			HeadPitch = math.rad(-10) + trackPitch * 0.5,
			HeadYaw = math.rad(22) + trackYaw * 0.6,
			HeadRoll = math.rad(15),
			BrowLPitch = math.rad(12),
			BrowLRoll = math.rad(-16),
			BrowRPitch = math.rad(12),
			BrowRRoll = math.rad(16),
			JawOpen = jaw,
			JawLeverPitch = -jaw * 0.9,
			PlumePitch = plumeP,
			PlumeRoll = plumeR,
			TasselPitch = math.rad(-12),
			TasselRoll = tasselR,
			LeftShoulderPitch = math.rad(58),
			LeftShoulderRoll = math.rad(22),
			LeftElbowBend = math.rad(48),
			LeftWristPitch = math.rad(-16),
			LeftFingerCurl = math.rad(14), -- fingers splayed wide ready to grab
			RightShoulderPitch = math.rad(116),
			RightShoulderRoll = math.rad(18),
			RightElbowBend = math.rad(58),
			RightWristPitch = math.rad(-36), -- sabre cocked sharply backward!
			RightWristRoll = math.rad(14),
			LeftHipPitch = math.rad(24),
			LeftKneeBend = math.rad(28),
			RightHipPitch = math.rad(-18),
			RightKneeBend = math.rad(14),
			CapeCenterPitch = capeP,
			CapeCenterRoll = capeR,
			CoatTailLeftPitch = math.rad(24),
			CoatTailRightPitch = math.rad(18),
			KeySpin = keySpin,
			EyeBrightness = 4.6,
			HeartPulse = 1.0,
			TrailEnabled = true,
		}
	elseif state == "Lunge" then
		local lHip, lKnee = StalkerPose.ComputeLegAngles(s, c, math.rad(36), math.rad(54))
		local rHip, rKnee = StalkerPose.ComputeLegAngles(-s, -c, math.rad(36), math.rad(54))
		local jaw = math.rad(24)
		return {
			RootBob = math.abs(s) * 0.5,
			TorsoPitch = math.rad(-19),
			TorsoYaw = math.rad(28),
			TorsoRoll = math.rad(8),
			ChestGearSpin = chestGearSpin,
			HeadPitch = math.rad(13) + trackPitch * 0.4,
			HeadYaw = math.rad(-20) + trackYaw * 0.5,
			HeadRoll = math.rad(-9),
			BrowLPitch = math.rad(16),
			BrowLRoll = math.rad(-18),
			BrowRPitch = math.rad(16),
			BrowRRoll = math.rad(18),
			JawOpen = jaw,
			JawLeverPitch = -jaw * 0.9,
			PlumePitch = plumeP,
			PlumeRoll = plumeR,
			TasselPitch = math.rad(26),
			TasselRoll = tasselR,
			LeftShoulderPitch = math.rad(78),
			LeftShoulderRoll = math.rad(12),
			LeftElbowBend = math.rad(28),
			LeftWristPitch = math.rad(18),
			LeftFingerCurl = math.rad(56), -- claw snaps shut in lunge!
			RightShoulderPitch = math.rad(-26),
			RightShoulderRoll = math.rad(-14),
			RightElbowBend = math.rad(10),
			RightWristPitch = math.rad(42), -- violent wrist whip through cleave!
			RightWristRoll = math.rad(-18),
			LeftHipPitch = lHip,
			LeftKneeBend = lKnee,
			RightHipPitch = rHip,
			RightKneeBend = rKnee,
			CapeCenterPitch = capeP,
			CapeCenterRoll = capeR,
			CoatTailLeftPitch = math.rad(38) + math.max(0, -s) * math.rad(15),
			CoatTailRightPitch = math.rad(38) + math.max(0, s) * math.rad(15),
			KeySpin = keySpin,
			EyeBrightness = 4.4,
			HeartPulse = 1.0,
			TrailEnabled = true,
		}
	elseif state == "Recoil" then
		local shudder = math.sin(clock.IdleTime * 30) * math.rad(4.5)
		local jaw = math.rad(22) + math.abs(shudder) * 1.4
		return {
			RootBob = 0.08 + math.abs(s) * 0.14,
			TorsoPitch = math.rad(17),
			TorsoYaw = math.rad(-13) + shudder,
			TorsoRoll = math.rad(-10),
			ChestGearSpin = chestGearSpin,
			HeadPitch = math.rad(-17),
			HeadYaw = math.rad(20) + shudder,
			HeadRoll = math.rad(-17),
			BrowLPitch = math.rad(-14),
			BrowLRoll = math.rad(14),
			BrowRPitch = math.rad(-14),
			BrowRRoll = math.rad(-14),
			JawOpen = jaw,
			JawLeverPitch = -jaw * 0.9,
			PlumePitch = plumeP,
			PlumeRoll = plumeR,
			TasselPitch = math.rad(-18),
			TasselRoll = tasselR,
			LeftShoulderPitch = math.rad(92),
			LeftShoulderRoll = math.rad(-32),
			LeftElbowBend = math.rad(74),
			LeftWristPitch = math.rad(-20),
			LeftFingerCurl = math.rad(12),
			RightShoulderPitch = math.rad(-28),
			RightShoulderRoll = math.rad(28),
			RightElbowBend = math.rad(18),
			RightWristPitch = math.rad(22),
			RightWristRoll = math.rad(16) + shudder * 2,
			LeftHipPitch = math.rad(-16) + s * math.rad(8),
			LeftKneeBend = math.rad(20),
			RightHipPitch = math.rad(14) - s * math.rad(8),
			RightKneeBend = math.rad(24),
			CapeCenterPitch = capeP,
			CapeCenterRoll = capeR,
			CoatTailLeftPitch = math.rad(8),
			CoatTailRightPitch = math.rad(12),
			KeySpin = keySpin,
			EyeBrightness = 1.35,
			HeartPulse = 0.2,
			TrailEnabled = false,
		}
	elseif state == "Hunt" then
		local lHip, lKnee = StalkerPose.ComputeLegAngles(s, c, math.rad(31), math.rad(50))
		local rHip, rKnee = StalkerPose.ComputeLegAngles(-s, -c, math.rad(31), math.rad(50))
		local jaw = StalkerPose.ComputeJawClack(phase * 0.9, math.rad(23))
		local clawClutch = 0.5 + 0.5 * math.sin(clock.IdleTime * 5.2)
		return {
			RootBob = math.abs(s) * 0.45 + breath * 0.04,
			TorsoPitch = math.rad(-11) + math.abs(s) * math.rad(-2.5),
			TorsoYaw = -s * math.rad(12),
			TorsoRoll = s * math.rad(5.5),
			ChestGearSpin = chestGearSpin,
			HeadPitch = math.rad(6) + trackPitch,
			HeadYaw = trackYaw + clock.CurrentSnapYaw + s * math.rad(5),
			HeadRoll = clock.CurrentSnapRoll - s * math.rad(4),
			BrowLPitch = math.rad(8),
			BrowLRoll = math.rad(-11),
			BrowRPitch = math.rad(8),
			BrowRRoll = math.rad(11),
			JawOpen = jaw,
			JawLeverPitch = -jaw * 0.9,
			PlumePitch = plumeP,
			PlumeRoll = plumeR,
			TasselPitch = math.rad(12) + c * math.rad(6),
			TasselRoll = tasselR,
			LeftShoulderPitch = math.rad(44) - s * math.rad(22),
			LeftShoulderRoll = math.rad(15),
			LeftElbowBend = math.rad(38) + math.max(0, -s) * math.rad(24),
			LeftWristPitch = math.rad(-8) + clawClutch * math.rad(18),
			LeftFingerCurl = math.rad(20) + clawClutch * math.rad(34),
			RightShoulderPitch = math.rad(36) + s * math.rad(22),
			RightShoulderRoll = math.rad(14),
			RightElbowBend = math.rad(30) + math.max(0, s) * math.rad(20),
			RightWristPitch = math.rad(-10) + c * math.rad(16),
			RightWristRoll = s * math.rad(12),
			LeftHipPitch = lHip,
			LeftKneeBend = lKnee,
			RightHipPitch = rHip,
			RightKneeBend = rKnee,
			CapeCenterPitch = capeP,
			CapeCenterRoll = capeR,
			CoatTailLeftPitch = math.rad(24) + math.max(0, -s) * math.rad(16),
			CoatTailRightPitch = math.rad(24) + math.max(0, s) * math.rad(16),
			KeySpin = keySpin,
			EyeBrightness = 3.2 + heartPulse * 0.6,
			HeartPulse = 0.65 + heartPulse * 0.35,
			TrailEnabled = false,
		}
	end

	-- Prowl: eerie deliberate patrol with sabre wrist flourishes & periodic clockwork head-snaps
	local lHip, lKnee = StalkerPose.ComputeLegAngles(s, c, math.rad(19), math.rad(34))
	local rHip, rKnee = StalkerPose.ComputeLegAngles(-s, -c, math.rad(19), math.rad(34))
	local jaw = StalkerPose.ComputeJawClack(phase * 0.65, math.rad(10))
	local flourish = math.sin(clock.IdleTime * 1.9)
	return {
		RootBob = math.abs(s) * 0.2 + breath * 0.06,
		TorsoPitch = math.rad(-4) + breath * math.rad(1.8),
		TorsoYaw = -s * math.rad(6),
		TorsoRoll = s * math.rad(2.8),
		ChestGearSpin = chestGearSpin,
		HeadPitch = math.rad(2) + trackPitch,
		HeadYaw = trackYaw + clock.CurrentSnapYaw,
		HeadRoll = clock.CurrentSnapRoll,
		BrowLPitch = math.rad(4),
		BrowLRoll = math.rad(-5),
		BrowRPitch = math.rad(4),
		BrowRRoll = math.rad(5),
		JawOpen = jaw,
		JawLeverPitch = -jaw * 0.9,
		PlumePitch = plumeP,
		PlumeRoll = plumeR,
		TasselPitch = math.rad(4) + c * math.rad(4),
		TasselRoll = tasselR,
		LeftShoulderPitch = math.rad(18) - s * math.rad(14),
		LeftShoulderRoll = math.rad(9),
		LeftElbowBend = math.rad(24) + math.max(0, -s) * math.rad(12),
		LeftWristPitch = math.rad(4) + breath * math.rad(8),
		LeftFingerCurl = math.rad(24) + breath * math.rad(12),
		RightShoulderPitch = math.rad(18) + s * math.rad(14),
		RightShoulderRoll = math.rad(11),
		RightElbowBend = math.rad(24) + math.max(0, s) * math.rad(12),
		RightWristPitch = flourish * math.rad(14),
		RightWristRoll = flourish * math.rad(10),
		LeftHipPitch = lHip,
		LeftKneeBend = lKnee,
		RightHipPitch = rHip,
		RightKneeBend = rKnee,
		CapeCenterPitch = capeP,
		CapeCenterRoll = capeR,
		CoatTailLeftPitch = math.rad(10) + math.max(0, -s) * math.rad(9) + breath * math.rad(2),
		CoatTailRightPitch = math.rad(10) + math.max(0, s) * math.rad(9) - breath * math.rad(2),
		KeySpin = keySpin,
		EyeBrightness = 2.6 + heartPulse * 0.4,
		HeartPulse = 0.42 + heartPulse * 0.3,
		TrailEnabled = false,
	}
end

-- Exponentially smooths `current` toward `target` so state transitions feel weighty and fluid.
function StalkerPose.Blend(
	current: BonePose,
	target: BonePose,
	dt: number,
	responsiveness: number
): BonePose
	local safeDt = if isFiniteNumber(dt) and dt > 0 then math.min(dt, 0.15) else 0
	local alpha = 1 - math.exp(-safeDt * math.max(1, responsiveness))
	local crispAlpha = 1 - math.exp(-safeDt * math.max(1, responsiveness * 1.9))
	return {
		RootBob = lerp(current.RootBob, target.RootBob, alpha),
		TorsoPitch = lerp(current.TorsoPitch, target.TorsoPitch, alpha),
		TorsoYaw = lerp(current.TorsoYaw, target.TorsoYaw, alpha),
		TorsoRoll = lerp(current.TorsoRoll, target.TorsoRoll, alpha),
		ChestGearSpin = target.ChestGearSpin,
		HeadPitch = lerp(current.HeadPitch, target.HeadPitch, alpha),
		HeadYaw = lerp(current.HeadYaw, target.HeadYaw, crispAlpha),
		HeadRoll = lerp(current.HeadRoll, target.HeadRoll, crispAlpha),
		BrowLPitch = lerp(current.BrowLPitch, target.BrowLPitch, crispAlpha),
		BrowLRoll = lerp(current.BrowLRoll, target.BrowLRoll, crispAlpha),
		BrowRPitch = lerp(current.BrowRPitch, target.BrowRPitch, crispAlpha),
		BrowRRoll = lerp(current.BrowRRoll, target.BrowRRoll, crispAlpha),
		JawOpen = lerp(current.JawOpen, target.JawOpen, crispAlpha),
		JawLeverPitch = lerp(current.JawLeverPitch, target.JawLeverPitch, crispAlpha),
		PlumePitch = target.PlumePitch,
		PlumeRoll = target.PlumeRoll,
		TasselPitch = lerp(current.TasselPitch, target.TasselPitch, alpha),
		TasselRoll = target.TasselRoll,
		LeftShoulderPitch = lerp(current.LeftShoulderPitch, target.LeftShoulderPitch, alpha),
		LeftShoulderRoll = lerp(current.LeftShoulderRoll, target.LeftShoulderRoll, alpha),
		LeftElbowBend = lerp(current.LeftElbowBend, target.LeftElbowBend, alpha),
		LeftWristPitch = lerp(current.LeftWristPitch, target.LeftWristPitch, alpha),
		LeftFingerCurl = lerp(current.LeftFingerCurl, target.LeftFingerCurl, alpha),
		RightShoulderPitch = lerp(current.RightShoulderPitch, target.RightShoulderPitch, alpha),
		RightShoulderRoll = lerp(current.RightShoulderRoll, target.RightShoulderRoll, alpha),
		RightElbowBend = lerp(current.RightElbowBend, target.RightElbowBend, alpha),
		RightWristPitch = lerp(current.RightWristPitch, target.RightWristPitch, alpha),
		RightWristRoll = lerp(current.RightWristRoll, target.RightWristRoll, alpha),
		LeftHipPitch = lerp(current.LeftHipPitch, target.LeftHipPitch, alpha),
		LeftKneeBend = lerp(current.LeftKneeBend, target.LeftKneeBend, alpha),
		RightHipPitch = lerp(current.RightHipPitch, target.RightHipPitch, alpha),
		RightKneeBend = lerp(current.RightKneeBend, target.RightKneeBend, alpha),
		CapeCenterPitch = target.CapeCenterPitch,
		CapeCenterRoll = target.CapeCenterRoll,
		CoatTailLeftPitch = lerp(current.CoatTailLeftPitch, target.CoatTailLeftPitch, alpha * 0.78),
		CoatTailRightPitch = lerp(
			current.CoatTailRightPitch,
			target.CoatTailRightPitch,
			alpha * 0.78
		),
		KeySpin = target.KeySpin,
		EyeBrightness = lerp(current.EyeBrightness, target.EyeBrightness, alpha),
		HeartPulse = lerp(current.HeartPulse, target.HeartPulse, alpha),
		TrailEnabled = target.TrailEnabled,
	}
end

-- Signature mid-stride predatory Hunt hero pose (used at spawn & Blender preview renders).
StalkerPose.HERO_POSE = table.freeze({
	RootBob = 0.24,
	TorsoPitch = math.rad(-10),
	TorsoYaw = math.rad(-12),
	TorsoRoll = math.rad(4),
	ChestGearSpin = math.rad(-24),
	HeadPitch = math.rad(5),
	HeadYaw = math.rad(10),
	HeadRoll = math.rad(11),
	BrowLPitch = math.rad(8),
	BrowLRoll = math.rad(-11),
	BrowRPitch = math.rad(8),
	BrowRRoll = math.rad(11),
	JawOpen = math.rad(18),
	JawLeverPitch = math.rad(-16),
	PlumePitch = math.rad(16),
	PlumeRoll = math.rad(-9),
	TasselPitch = math.rad(10),
	TasselRoll = math.rad(14),
	LeftShoulderPitch = math.rad(40),
	LeftShoulderRoll = math.rad(16),
	LeftElbowBend = math.rad(44),
	LeftWristPitch = math.rad(8),
	LeftFingerCurl = math.rad(36),
	RightShoulderPitch = math.rad(40),
	RightShoulderRoll = math.rad(16),
	RightElbowBend = math.rad(38),
	RightWristPitch = math.rad(-14),
	RightWristRoll = math.rad(8),
	LeftHipPitch = math.rad(27),
	LeftKneeBend = math.rad(30),
	RightHipPitch = math.rad(-22),
	RightKneeBend = math.rad(16),
	CapeCenterPitch = math.rad(28),
	CapeCenterRoll = math.rad(-6),
	CoatTailLeftPitch = math.rad(28),
	CoatTailRightPitch = math.rad(20),
	KeySpin = math.rad(35),
	EyeBrightness = 3.5,
	HeartPulse = 0.92,
	TrailEnabled = false,
}) :: BonePose

return StalkerPose
