--!strict
-- Pure, Roblox-independent economy rules for the Workshop Square shops (Tinker's Workbench and
-- the Lantern Maker) plus the gameplay perks those upgrades grant. Lune-tested headlessly.

local UpgradeMath = {}

local MAX_BELLS = 1_000_000_000

export type PurchaseResult = {
	Ok: boolean,
	Reason: "OK" | "Invalid" | "MaxTier" | "NotEnoughBells" | "AlreadyOwned",
	Cost: number,
	NewBells: number,
	NewTier: number,
}

local function isFiniteNumber(value: unknown): boolean
	return typeof(value) == "number" and value == value and math.abs(value) < math.huge
end

-- Coerce any stored/loaded value into a safe integer tier in [0, maxTier].
function UpgradeMath.SanitizeTier(value: unknown, maxTier: number): number
	if not isFiniteNumber(value) then
		return 0
	end
	return math.clamp(math.floor(value :: number), 0, maxTier)
end

-- Coerce any stored/loaded value into a safe non-negative integer Bell balance.
function UpgradeMath.SanitizeBells(value: unknown): number
	if not isFiniteNumber(value) then
		return 0
	end
	return math.clamp(math.floor(value :: number), 0, MAX_BELLS)
end

-- Server-side Bell grants: rejects NaN/inf/negative/fractional amounts, caps the balance.
function UpgradeMath.AddBells(current: number, amount: unknown): number
	local safeCurrent = UpgradeMath.SanitizeBells(current)
	if not isFiniteNumber(amount) then
		return safeCurrent
	end
	local n = amount :: number
	if n <= 0 or n ~= math.floor(n) then
		return safeCurrent
	end
	return math.min(MAX_BELLS, safeCurrent + n)
end

function UpgradeMath.NextUpgradeCost(costs: { number }, currentTier: number): number?
	return costs[currentTier + 1]
end

function UpgradeMath.ValidateUpgradePurchase(
	bells: number,
	costs: { number },
	currentTier: number
): PurchaseResult
	local safeBells = UpgradeMath.SanitizeBells(bells)
	local tier = UpgradeMath.SanitizeTier(currentTier, #costs)
	local cost = UpgradeMath.NextUpgradeCost(costs, tier)
	if cost == nil then
		return { Ok = false, Reason = "MaxTier", Cost = 0, NewBells = safeBells, NewTier = tier }
	end
	if not isFiniteNumber(cost) or cost < 0 then
		return { Ok = false, Reason = "Invalid", Cost = 0, NewBells = safeBells, NewTier = tier }
	end
	if safeBells < cost then
		return {
			Ok = false,
			Reason = "NotEnoughBells",
			Cost = cost,
			NewBells = safeBells,
			NewTier = tier,
		}
	end
	return { Ok = true, Reason = "OK", Cost = cost, NewBells = safeBells - cost, NewTier = tier + 1 }
end

function UpgradeMath.ValidateStylePurchase(
	bells: number,
	cost: number,
	alreadyOwned: boolean
): PurchaseResult
	local safeBells = UpgradeMath.SanitizeBells(bells)
	if alreadyOwned then
		return { Ok = false, Reason = "AlreadyOwned", Cost = 0, NewBells = safeBells, NewTier = 0 }
	end
	if not isFiniteNumber(cost) or cost < 0 or cost ~= math.floor(cost) then
		return { Ok = false, Reason = "Invalid", Cost = 0, NewBells = safeBells, NewTier = 0 }
	end
	if safeBells < cost then
		return {
			Ok = false,
			Reason = "NotEnoughBells",
			Cost = cost,
			NewBells = safeBells,
			NewTier = 0,
		}
	end
	return { Ok = true, Reason = "OK", Cost = cost, NewBells = safeBells - cost, NewTier = 0 }
end

-- Gameplay perks ------------------------------------------------------------------------------

function UpgradeMath.MaxCarryFuel(baseCarry: number, sackTier: number): number
	return baseCarry + math.max(0, math.floor(sackTier))
end

function UpgradeMath.ColdDrainMultiplier(coatTier: number, reductionPerTier: number): number
	return math.max(0.5, 1 - math.max(0, math.floor(coatTier)) * reductionPerTier)
end

function UpgradeMath.LanternDrainMultiplier(
	baseMultiplier: number,
	lanternTier: number,
	reductionPerTier: number
): number
	return math.max(0.3, baseMultiplier - math.max(0, math.floor(lanternTier)) * reductionPerTier)
end

function UpgradeMath.LanternRangeMultiplier(lanternTier: number, bonusPerTier: number): number
	return 1 + math.max(0, math.floor(lanternTier)) * bonusPerTier
end

return UpgradeMath
