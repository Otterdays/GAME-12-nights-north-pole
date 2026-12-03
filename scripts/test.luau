--!strict
-- Headless Lune unit tests for 12 Nights at the North Pole pure gameplay & security math.
-- Run with: lune run scripts/test

local process = require("@lune/process")
local LobbyMath = require("../src/shared/LobbyMath")
local SurvivalMath = require("../src/shared/SurvivalMath")
local Topology = require("../src/shared/Topology")
local UpgradeMath = require("../src/shared/UpgradeMath")

local passed = 0
local failed = 0

local function test(name: string, fn: () -> ())
	local ok, err = pcall(fn)
	if ok then
		passed += 1
		print(`  PASS  {name}`)
	else
		failed += 1
		print(`  FAIL  {name}: {err}`)
	end
end

local function expect(condition: boolean, message: string)
	if not condition then
		error(message, 2)
	end
end

print("Running 12 Nights at the North Pole Lune unit tests...")

test("hearth drain scales upward from Night 1 to Night 12 and drains faster at Night", function()
	local day1 = SurvivalMath.ComputeHearthDrainRate(1, false, 0.45, 1.15, 0.08)
	local night1 = SurvivalMath.ComputeHearthDrainRate(1, true, 0.45, 1.15, 0.08)
	local night12 = SurvivalMath.ComputeHearthDrainRate(12, true, 0.45, 1.15, 0.08)

	expect(night1 > day1, "Night should drain faster than Day")
	expect(night12 > night1 * 1.8, `Night 12 should scale significantly (got {night12})`)
end)

test("hearth fire clamps cleanly and ignores NaN or negative delta time", function()
	local unchanged = SurvivalMath.StepHearthFire({
		CurrentFire = 50,
		MaxFire = 100,
		DeltaTime = 0 / 0,
		NightNumber = 3,
		IsNight = true,
		BaseDrainDay = 0.45,
		BaseDrainNight = 1.15,
		DrainPerNightScale = 0.08,
	})
	expect(unchanged == 50, "NaN dt must not corrupt HearthFire")

	local floored = SurvivalMath.StepHearthFire({
		CurrentFire = 5,
		MaxFire = 100,
		DeltaTime = 30,
		NightNumber = 10,
		IsNight = true,
		BaseDrainDay = 0.45,
		BaseDrainNight = 1.15,
		DrainPerNightScale = 0.08,
	})
	expect(floored == 0, "HearthFire must clamp at 0")
end)

test("player warms up inside lit safe zone and chills slower with lantern on", function()
	local warmed = SurvivalMath.StepPlayerWarmth({
		CurrentWarmth = 40,
		MaxWarmth = 100,
		DeltaTime = 2,
		InSafeZone = true,
		HearthFire = 80,
		MinHearthForWarmth = 15,
		IsNight = true,
		LanternOn = true,
		RecoveryPerSec = 14,
		DayDrainPerSec = 1.8,
		NightDrainPerSec = 4.6,
		LanternDrainMultiplier = 0.62,
	})
	expect(warmed == 68, `Expected 68 warmth, got {warmed}`)

	local withLantern = SurvivalMath.StepPlayerWarmth({
		CurrentWarmth = 100,
		MaxWarmth = 100,
		DeltaTime = 5,
		InSafeZone = false,
		HearthFire = 80,
		MinHearthForWarmth = 15,
		IsNight = true,
		LanternOn = true,
		RecoveryPerSec = 14,
		DayDrainPerSec = 1.8,
		NightDrainPerSec = 4.6,
		LanternDrainMultiplier = 0.62,
	})
	local withoutLantern = SurvivalMath.StepPlayerWarmth({
		CurrentWarmth = 100,
		MaxWarmth = 100,
		DeltaTime = 5,
		InSafeZone = false,
		HearthFire = 80,
		MinHearthForWarmth = 15,
		IsNight = true,
		LanternOn = false,
		RecoveryPerSec = 14,
		DayDrainPerSec = 1.8,
		NightDrainPerSec = 4.6,
		LanternDrainMultiplier = 0.62,
	})
	expect(withLantern > withoutLantern, "Lantern ON must reduce cold drain")
end)

test("carry validation blocks NaN, inf, zero, negative, non-integers, and overflow", function()
	expect(not SurvivalMath.CanCarryResource(0, 5, 0 / 0).Ok, "NaN must fail")
	expect(not SurvivalMath.CanCarryResource(0, 5, math.huge).Ok, "inf must fail")
	expect(not SurvivalMath.CanCarryResource(0, 5, -1).Ok, "negative must fail")
	expect(not SurvivalMath.CanCarryResource(0, 5, 1.5).Ok, "fractional must fail")
	expect(not SurvivalMath.CanCarryResource(4, 5, 2).Ok, "overflow must fail")

	local okCheck = SurvivalMath.CanCarryResource(3, 5, 2)
	expect(okCheck.Ok and okCheck.NewCarry == 5, "exact fit should pass")
end)

test("feeding hearth clamps fire at max and scales Bell rewards with night number", function()
	local fireN1, bellsN1 = SurvivalMath.ComputeFeedOutcome(90, 100, 3, 11, 1)
	local _, bellsN10 = SurvivalMath.ComputeFeedOutcome(20, 100, 3, 11, 10)
	expect(fireN1 == 100, "fire should clamp at 100")
	expect(bellsN1 == 24, `expected 24 bells on Night 1, got {bellsN1}`)
	expect(bellsN10 > bellsN1, "higher nights should grant more Bells per fuel unit")
end)

test("stalker protection requires both safe-zone radius AND lit hearth", function()
	expect(SurvivalMath.IsProtectedFromStalker(18, 24, 50, 15), "inside lit zone is safe")
	expect(not SurvivalMath.IsProtectedFromStalker(30, 24, 50, 15), "outside radius is unsafe")
	expect(not SurvivalMath.IsProtectedFromStalker(10, 24, 10, 15), "unlit hearth offers no safety")
	expect(not SurvivalMath.IsProtectedFromStalker(0 / 0, 24, 90, 15), "NaN distance is never safe")
end)

test("departure target: all-ready departs fast, partial muster on long fuse, none waits", function()
	expect(LobbyMath.ComputeDepartureTarget(0, 3, 5, 30) == nil, "nobody ready must not depart")
	expect(LobbyMath.ComputeDepartureTarget(0, 0, 5, 30) == nil, "empty lobby must not depart")
	expect(LobbyMath.ComputeDepartureTarget(1, 3, 5, 30) == 30, "partial muster uses long fuse")
	expect(LobbyMath.ComputeDepartureTarget(3, 3, 5, 30) == 5, "all ready uses short fuse")
	expect(LobbyMath.ComputeDepartureTarget(1, 1, 5, 30) == 5, "solo scout departs fast")
	expect(LobbyMath.ComputeDepartureTarget(0 / 0, 3, 5, 30) == nil, "NaN ready count rejected")
	expect(LobbyMath.ComputeDepartureTarget(1.5, 3, 5, 30) == nil, "fractional count rejected")
	expect(LobbyMath.ComputeDepartureTarget(-1, 3, 5, 30) == nil, "negative count rejected")
end)

test("departure countdown only shortens, cancels when muster empties, ignores bad dt", function()
	local t = LobbyMath.StepCountdown(nil, 30, 0.1)
	expect(t == 30, "countdown starts at target")
	t = LobbyMath.StepCountdown(t, 30, 10)
	expect(t == 20, `expected 20 after 10s, got {t}`)
	t = LobbyMath.StepCountdown(t, 5, 0.5)
	expect(t == 5, "everyone ringing in clamps the fuse down to the short target")
	t = LobbyMath.StepCountdown(t, 30, 1)
	expect(t == 4, "a scout standing down must not extend the fuse")
	expect(LobbyMath.StepCountdown(t, 30, 0 / 0) == 4, "NaN dt must not corrupt countdown")
	expect(LobbyMath.StepCountdown(t, nil, 1) == nil, "empty muster cancels countdown")
end)

test("night tally counts fully survived nights and fills on rescue", function()
	expect(LobbyMath.NightsSurvived(1, 12, false) == 0, "Night 1 in progress = 0 survived")
	expect(LobbyMath.NightsSurvived(6, 12, false) == 5, "frozen on Night 6 = 5 survived")
	expect(LobbyMath.NightsSurvived(12, 12, true) == 12, "rescue lights all 12")
	expect(LobbyMath.NightsSurvived(0 / 0, 12, false) == 0, "NaN night clamps to 0")
	expect(LobbyMath.NightsSurvived(99, 12, false) == 12, "overflow clamps to max")
end)

test("dock boarding is first-come first-served and respects capacity", function()
	local party = LobbyMath.SelectDockParty({
		{ Key = "late", EnteredAt = 9 },
		{ Key = "first", EnteredAt = 1 },
		{ Key = "second", EnteredAt = 4 },
	}, 2)
	expect(#party == 2, `expected 2 boarded, got {#party}`)
	expect(party[1] == "first" and party[2] == "second", "earliest scouts board first")
	expect(#LobbyMath.SelectDockParty({ { Key = "x", EnteredAt = 1 } }, 0) == 0, "0 capacity")
end)

test(
	"server topology: reserved servers run expeditions, hubs host a local outpost in Studio",
	function()
		local mode, localOutpost = Topology.ResolveServerMode("", 0, false)
		expect(mode == "Hub" and not localOutpost, "public live server is a pure hub")
		mode, localOutpost = Topology.ResolveServerMode("", 0, true)
		expect(mode == "Hub" and localOutpost, "Studio hub hosts a local outpost")
		mode = Topology.ResolveServerMode("abc", 0, false)
		expect(mode == "Expedition", "reserved server runs an expedition")
		mode = Topology.ResolveServerMode("abc", 12345, false)
		expect(mode == "Hub", "player-owned private server is a private hub")
	end
)

test("party size teleport hint is validated", function()
	expect(Topology.ParsePartySize({ PartySize = 3 }, 6) == 3, "valid size")
	expect(Topology.ParsePartySize({ PartySize = 0 }, 6) == nil, "zero rejected")
	expect(Topology.ParsePartySize({ PartySize = 99 }, 6) == nil, "oversize rejected")
	expect(Topology.ParsePartySize({ PartySize = 2.5 }, 6) == nil, "fraction rejected")
	expect(Topology.ParsePartySize({ PartySize = 0 / 0 }, 6) == nil, "NaN rejected")
	expect(Topology.ParsePartySize("6", 6) == nil, "non-table rejected")
end)

test("workbench purchases spend exact Bells, advance one tier, stop at max", function()
	local costs = { 200, 450, 900 }
	local r = UpgradeMath.ValidateUpgradePurchase(500, costs, 0)
	expect(r.Ok and r.NewBells == 300 and r.NewTier == 1, "tier 1 purchase")
	r = UpgradeMath.ValidateUpgradePurchase(300, costs, 1)
	expect(not r.Ok and r.Reason == "NotEnoughBells" and r.NewBells == 300, "too poor")
	r = UpgradeMath.ValidateUpgradePurchase(99999, costs, 3)
	expect(not r.Ok and r.Reason == "MaxTier", "max tier blocks")
	r = UpgradeMath.ValidateUpgradePurchase(0 / 0, costs, 0)
	expect(not r.Ok and r.NewBells == 0, "NaN balance treated as 0")
	r = UpgradeMath.ValidateUpgradePurchase(1000, costs, 0 / 0)
	expect(r.Ok and r.NewTier == 1, "corrupt tier sanitized to 0")
end)

test("lantern styles cannot be double-bought or bought with bad prices", function()
	expect(not UpgradeMath.ValidateStylePurchase(5000, 300, true).Ok, "already owned")
	expect(not UpgradeMath.ValidateStylePurchase(100, 300, false).Ok, "too poor")
	expect(not UpgradeMath.ValidateStylePurchase(5000, -5, false).Ok, "negative price")
	local r = UpgradeMath.ValidateStylePurchase(1000, 300, false)
	expect(r.Ok and r.NewBells == 700, "valid style purchase")
end)

test("bell grants reject exploit amounts and balances sanitize", function()
	expect(UpgradeMath.AddBells(10, 5) == 15, "normal grant")
	expect(UpgradeMath.AddBells(10, -5) == 10, "negative rejected")
	expect(UpgradeMath.AddBells(10, 1.5) == 10, "fraction rejected")
	expect(UpgradeMath.AddBells(10, math.huge) == 10, "inf rejected")
	expect(UpgradeMath.AddBells(10, 0 / 0) == 10, "NaN rejected")
	expect(UpgradeMath.SanitizeBells(-40) == 0, "negative balance clamps")
	expect(UpgradeMath.SanitizeTier(7, 3) == 3, "tier clamps to max")
end)

test("upgrade perks stay fair: bounded and weaker than paid classes", function()
	expect(UpgradeMath.MaxCarryFuel(5, 3) == 8, "sack 5 -> 8")
	expect(math.abs(UpgradeMath.ColdDrainMultiplier(3, 0.1) - 0.7) < 1e-9, "coat -30%")
	expect(UpgradeMath.ColdDrainMultiplier(99, 0.1) >= 0.5, "coat floor")
	local lantern = UpgradeMath.LanternDrainMultiplier(0.62, 3, 0.04)
	expect(math.abs(lantern - 0.50) < 1e-9, `lantern tier 3 = 0.50, got {lantern}`)
	expect(UpgradeMath.LanternRangeMultiplier(3, 0.08) < 1.35, "below Lantern-Bearer's +35%")
end)

print(`\nSummary: {passed} passed, {failed} failed`)
if failed > 0 then
	process.exit(1)
end
