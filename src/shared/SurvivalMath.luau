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
}

export type CarryCheck = {
	Ok: boolean,
	Reason: string,
	NewCarry: number,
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

function SurvivalMath.ComputeStalkerSpeed(
	baseSpeed: number,
	speedPerNight: number,
	nightNumber: number
): number
	local safeNight = math.max(1, math.floor(nightNumber))
	return baseSpeed + (safeNight - 1) * speedPerNight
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

return SurvivalMath
