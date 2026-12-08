--!strict
-- Pure, Roblox-independent gameplay & security math so Lune can unit-test every rule headlessly.

local SurvivalMath = {}

export type WarmthStepParams = {
	CurrentWarmth: number,
	MaxWarmth: number,
	DeltaTime: number,
	InSafeZone: boolean,
	HearthFire: number,
	MinHearthForWarmth: number,
	IsNight: boolean,
	LanternOn: boolean,
	RecoveryPerSec: number,
	DayDrainPerSec: number,
	NightDrainPerSec: number,
	LanternDrainMultiplier: number,
	ColdDrainMultiplier: number?, -- Fur-Lined Coat upgrade (1 = no coat)
	ZoneColdMultiplier: number?, -- Deeper risk rings chill faster (1 = inner forest)
}

export type HearthDrainParams = {
	CurrentFire: number,
	MaxFire: number,
	DeltaTime: number,
	NightNumber: number,
	IsNight: boolean,
	BaseDrainDay: number,
	BaseDrainNight: number,
	DrainPerNightScale: number,
	ExtraDrainPerSec: number?, -- Frost Wisp siphon drain
}

export type CarryCheck = {
	Ok: boolean,
	Reason: string,
	NewCarry: number,
}

export type ReviveCheck = {
	Ok: boolean,
	Reason: "OK" | "InvalidPhase" | "SelfRevive" | "ReviverDowned" | "TargetNotDowned" | "TooFar",
}

function SurvivalMath.IsFiniteNumber(value: unknown): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

function SurvivalMath.Clamp(value: number, minValue: number, maxValue: number): number
	if value < minValue then
		return minValue
	end
	if value > maxValue then
		return maxValue
	end
	return value
end

function SurvivalMath.ComputeHearthDrainRate(
	nightNumber: number,
	isNight: boolean,
	baseDrainDay: number,
	baseDrainNight: number,
	drainPerNightScale: number
): number
	local safeNight = math.max(1, math.floor(nightNumber))
	local base = if isNight then baseDrainNight else baseDrainDay
	local nightMultiplier = 1 + (safeNight - 1) * drainPerNightScale
	return base * nightMultiplier
end

function SurvivalMath.StepHearthFire(params: HearthDrainParams): number
	if not SurvivalMath.IsFiniteNumber(params.DeltaTime) or params.DeltaTime <= 0 then
		return SurvivalMath.Clamp(params.CurrentFire, 0, params.MaxFire)
	end

	local drainRate = SurvivalMath.ComputeHearthDrainRate(
		params.NightNumber,
		params.IsNight,
		params.BaseDrainDay,
		params.BaseDrainNight,
		params.DrainPerNightScale
	)
	local extra = params.ExtraDrainPerSec
	if extra ~= nil and SurvivalMath.IsFiniteNumber(extra) and extra > 0 then
		drainRate += extra
	end
	return SurvivalMath.Clamp(params.CurrentFire - drainRate * params.DeltaTime, 0, params.MaxFire)
end

function SurvivalMath.StepPlayerWarmth(params: WarmthStepParams): number
	if not SurvivalMath.IsFiniteNumber(params.DeltaTime) or params.DeltaTime <= 0 then
		return SurvivalMath.Clamp(params.CurrentWarmth, 0, params.MaxWarmth)
	end

	local hearthLit = params.HearthFire >= params.MinHearthForWarmth
	if params.InSafeZone and hearthLit then
		return SurvivalMath.Clamp(
			params.CurrentWarmth + params.RecoveryPerSec * params.DeltaTime,
			0,
			params.MaxWarmth
		)
	end

	local baseDrain = if params.IsNight then params.NightDrainPerSec else params.DayDrainPerSec
	if params.LanternOn then
		baseDrain *= params.LanternDrainMultiplier
	end
	baseDrain *= params.ColdDrainMultiplier or 1
	local zoneMult = params.ZoneColdMultiplier
	if zoneMult ~= nil and SurvivalMath.IsFiniteNumber(zoneMult) and zoneMult > 0 then
		baseDrain *= zoneMult
	end
	-- Standing in the cabin without a lit fire still chills slightly slower than the open storm
	if params.InSafeZone and not hearthLit then
		baseDrain *= 0.65
	end

	return SurvivalMath.Clamp(
		params.CurrentWarmth - baseDrain * params.DeltaTime,
		0,
		params.MaxWarmth
	)
end

function SurvivalMath.CanCarryResource(
	currentCarry: number,
	maxCarry: number,
	itemWeight: unknown
): CarryCheck
	if not SurvivalMath.IsFiniteNumber(itemWeight) then
		return { Ok = false, Reason = "InvalidWeight", NewCarry = currentCarry }
	end

	local weight = itemWeight :: number
	if weight <= 0 or weight ~= math.floor(weight) then
		return { Ok = false, Reason = "InvalidWeight", NewCarry = currentCarry }
	end

	if currentCarry + weight > maxCarry then
		return { Ok = false, Reason = "SackFull", NewCarry = currentCarry }
	end

	return { Ok = true, Reason = "OK", NewCarry = currentCarry + weight }
end

function SurvivalMath.ComputeFeedOutcome(
	currentFire: number,
	maxFire: number,
	carriedFuel: number,
	restorePerUnit: number,
	nightNumber: number
): (number, number)
	if not SurvivalMath.IsFiniteNumber(carriedFuel) or carriedFuel <= 0 then
		return SurvivalMath.Clamp(currentFire, 0, maxFire), 0
	end
	local units = math.floor(carriedFuel)
	local newFire = SurvivalMath.Clamp(currentFire + units * restorePerUnit, 0, maxFire)
	local safeNight = math.max(1, math.floor(nightNumber))
	local bonusBells = units * (8 + (safeNight - 1) * 2)
	return newFire, bonusBells
end

export type StalkerState = "Prowl" | "Hunt" | "Windup" | "Lunge" | "Recoil"

function SurvivalMath.ComputeStalkerSpeed(
	baseSpeed: number,
	speedPerNight: number,
	nightNumber: number
): number
	local safeNight = math.max(1, math.floor(nightNumber))
	return baseSpeed + (safeNight - 1) * speedPerNight
end

-- State-driven speed multiplier for the Corrupted Nutcracker (telegraphed windup -> burst lunge).
function SurvivalMath.ComputeStalkerSpeedMultiplier(state: StalkerState): number
	if state == "Lunge" then
		return 1.55
	elseif state == "Windup" then
		return 0.25
	elseif state == "Recoil" then
		return 0.45
	elseif state == "Prowl" then
		return 0.7
	end
	return 1.0
end

-- Decides whether the Stalker should begin a telegraphed windup before lunging at an exposed scout.
function SurvivalMath.ShouldStartStalkerWindup(
	distance: number,
	windupDistance: number,
	timeSinceLastAttack: number,
	attackCooldown: number,
	currentState: StalkerState
): boolean
	if currentState ~= "Hunt" then
		return false
	end
	if
		not SurvivalMath.IsFiniteNumber(distance)
		or not SurvivalMath.IsFiniteNumber(timeSinceLastAttack)
	then
		return false
	end
	return distance <= windupDistance and timeSinceLastAttack >= attackCooldown
end

function SurvivalMath.IsProtectedFromStalker(
	distanceFromHearth: number,
	safeZoneRadius: number,
	hearthFire: number,
	minHearthForRepel: number
): boolean
	if not SurvivalMath.IsFiniteNumber(distanceFromHearth) then
		return false
	end
	return hearthFire >= minHearthForRepel and distanceFromHearth <= safeZoneRadius
end

-- Concentric Risk-Reward Rings (Story Bible §3): returns zone display name & cold multiplier.
function SurvivalMath.GetZoneInfo(
	distanceFromHearth: number,
	safeZoneRadius: number,
	lanternTrailOuterRadius: number,
	whisperingPinesOuterRadius: number,
	coalHollowsOuterRadius: number,
	coalHollowsColdMult: number,
	wreckageRimColdMult: number
): (string, number)
	if
		not SurvivalMath.IsFiniteNumber(distanceFromHearth)
		or distanceFromHearth <= safeZoneRadius
	then
		return "OUTPOST CABIN", 1
	end
	if distanceFromHearth <= lanternTrailOuterRadius then
		return "LANTERN TRAIL", 1
	end
	if distanceFromHearth <= whisperingPinesOuterRadius then
		return "WHISPERING PINES", 1
	end
	if distanceFromHearth <= coalHollowsOuterRadius then
		return "COAL HOLLOWS", coalHollowsColdMult
	end
	return "WRECKAGE RIM", wreckageRimColdMult
end

-- Zero-trust co-op revive validation: active phase, different living scout, downed target, in range.
function SurvivalMath.ValidateRevive(
	phase: string,
	samePlayer: boolean,
	reviverDowned: boolean,
	targetDowned: boolean,
	distance: unknown,
	maxDistance: number
): ReviveCheck
	if phase ~= "Day" and phase ~= "Night" then
		return { Ok = false, Reason = "InvalidPhase" }
	end
	if samePlayer then
		return { Ok = false, Reason = "SelfRevive" }
	end
	if reviverDowned then
		return { Ok = false, Reason = "ReviverDowned" }
	end
	if not targetDowned then
		return { Ok = false, Reason = "TargetNotDowned" }
	end
	if not SurvivalMath.IsFiniteNumber(distance) or (distance :: number) > maxDistance then
		return { Ok = false, Reason = "TooFar" }
	end
	return { Ok = true, Reason = "OK" }
end

-- Dawn survival Bell bonus for surviving a Blizzard Night (Night 1 -> base, scaling upward).
function SurvivalMath.ComputeNightBonus(
	nightSurvived: number,
	baseBells: number,
	perNightBells: number
): number
	if not SurvivalMath.IsFiniteNumber(nightSurvived) or nightSurvived < 1 then
		return 0
	end
	local safeNight = math.floor(nightSurvived)
	return math.max(0, math.floor(baseBells + (safeNight - 1) * perNightBells))
end

-- Frost Wisp threat escalation: 0 before startNight, 1 on Nights 4-6, 2 on 7-9, 3 on 10-12.
function SurvivalMath.ComputeWispCap(nightNumber: number, startNight: number): number
	if not SurvivalMath.IsFiniteNumber(nightNumber) or nightNumber < startNight then
		return 0
	end
	local tier = math.floor((math.floor(nightNumber) - startNight) / 3) + 1
	return SurvivalMath.Clamp(tier, 1, 3)
end

-- Total extra Hearth drain per second caused by Frost Wisps currently siphoning the fire.
function SurvivalMath.ComputeWispDrain(drainingCount: number, drainPerSec: number): number
	if
		not SurvivalMath.IsFiniteNumber(drainingCount)
		or drainingCount <= 0
		or not SurvivalMath.IsFiniteNumber(drainPerSec)
		or drainPerSec <= 0
	then
		return 0
	end
	return math.floor(drainingCount) * drainPerSec
end

-- Night 12 Sky-Beacon charge progress in [0, 1]. Charges across Blizzard Night 12 and locks at 1 on Victory.
function SurvivalMath.ComputeBeaconCharge(
	phase: string,
	nightNumber: number,
	maxNights: number,
	phaseTimeLeft: number,
	phaseDuration: number,
	hearthFire: number,
	minHearthFire: number
): number
	if phase == "Victory" then
		return 1
	end
	if phase ~= "Night" or nightNumber < maxNights then
		return 0
	end
	if
		not SurvivalMath.IsFiniteNumber(phaseTimeLeft)
		or not SurvivalMath.IsFiniteNumber(phaseDuration)
		or phaseDuration <= 0
	then
		return 0
	end
	local progress = SurvivalMath.Clamp(1 - (phaseTimeLeft / phaseDuration), 0, 1)
	-- Dim slightly when Hearth drops below the Sky-Beacon threshold to signal urgency
	if hearthFire < minHearthFire then
		return progress * 0.45
	end
	return progress
end

return SurvivalMath
