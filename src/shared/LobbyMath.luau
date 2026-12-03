--!strict
-- Pure, Roblox-independent Hearthside (Lobby) muster rules so Lune can unit-test them headlessly.

local LobbyMath = {}

local function isNonNegativeInteger(value: unknown): boolean
	return typeof(value) == "number"
		and value == value
		and math.abs(value) < math.huge
		and value >= 0
		and value == math.floor(value)
end

-- Returns the departure countdown (seconds) the current ready tally earns, or nil if nobody
-- has rung the Departure Bell. Everyone ready departs fast; a partial muster departs on a
-- longer fuse so a single AFK scout can never hold the whole lobby hostage.
function LobbyMath.ComputeDepartureTarget(
	readyCount: unknown,
	scoutCount: unknown,
	allReadySeconds: number,
	someReadySeconds: number
): number?
	if not isNonNegativeInteger(readyCount) or not isNonNegativeInteger(scoutCount) then
		return nil
	end
	local ready = readyCount :: number
	local scouts = scoutCount :: number
	if scouts <= 0 or ready <= 0 then
		return nil
	end
	if ready >= scouts then
		return allReadySeconds
	end
	return someReadySeconds
end

-- Advances a running countdown toward departure. A stronger muster (shorter target) can only
-- shorten the fuse, never extend it; losing every ready scout cancels it (returns nil).
function LobbyMath.StepCountdown(current: number?, target: number?, deltaTime: number): number?
	if target == nil then
		return nil
	end
	if current == nil then
		return target
	end
	local dt = if deltaTime == deltaTime
			and math.abs(deltaTime) < math.huge
			and deltaTime > 0
		then deltaTime
		else 0
	return math.min(current - dt, target)
end

-- How many full Nights an expedition survived, for the Night Tally board.
function LobbyMath.NightsSurvived(nightNumber: number, maxNights: number, rescued: boolean): number
	if rescued then
		return maxNights
	end
	local safeNight = if nightNumber == nightNumber then math.floor(nightNumber) else 1
	return math.clamp(safeNight - 1, 0, maxNights)
end

export type DockCandidate<T> = {
	Key: T,
	EnteredAt: number,
}

-- First-come, first-served boarding: the earliest `capacity` scouts on the pad form the party.
function LobbyMath.SelectDockParty<T>(candidates: { DockCandidate<T> }, capacity: number): { T }
	local sorted = table.clone(candidates)
	table.sort(sorted, function(a, b)
		return a.EnteredAt < b.EnteredAt
	end)
	local party = {}
	for i = 1, math.min(#sorted, math.max(0, math.floor(capacity))) do
		table.insert(party, sorted[i].Key)
	end
	return party
end

return LobbyMath
