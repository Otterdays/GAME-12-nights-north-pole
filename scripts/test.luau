--!strict
-- Headless Lune unit tests for 12 Nights At The North Pole pure gameplay & security math.
-- Run with: lune run scripts/test

local process = require("@lune/process")
local LobbyMath = require("../src/shared/LobbyMath")
local StalkerPose = require("../src/shared/StalkerPose")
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

print("Running 12 Nights At The North Pole Lune unit tests...")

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

test("concentric risk rings map zone names and scale outer cold drain", function()
	local z0, m0 = SurvivalMath.GetZoneInfo(12, 24, 45, 88, 125, 1.2, 1.38)
	local z1, m1 = SurvivalMath.GetZoneInfo(32, 24, 45, 88, 125, 1.2, 1.38)
	local z2, m2 = SurvivalMath.GetZoneInfo(64, 24, 45, 88, 125, 1.2, 1.38)
	local z3, m3 = SurvivalMath.GetZoneInfo(105, 24, 45, 88, 125, 1.2, 1.38)
	local z4, m4 = SurvivalMath.GetZoneInfo(140, 24, 45, 88, 125, 1.2, 1.38)
	expect(z0 == "OUTPOST CABIN" and m0 == 1, "Ring 0")
	expect(z1 == "LANTERN TRAIL" and m1 == 1, "Ring 1")
	expect(z2 == "WHISPERING PINES" and m2 == 1, "Ring 2")
	expect(z3 == "COAL HOLLOWS" and m3 == 1.2, "Ring 3")
	expect(z4 == "WRECKAGE RIM" and m4 == 1.38, "Ring 4")

	local inner = SurvivalMath.StepPlayerWarmth({
		CurrentWarmth = 100,
		MaxWarmth = 100,
		DeltaTime = 5,
		InSafeZone = false,
		HearthFire = 80,
		MinHearthForWarmth = 15,
		IsNight = false,
		LanternOn = false,
		RecoveryPerSec = 14,
		DayDrainPerSec = 1.8,
		NightDrainPerSec = 4.6,
		LanternDrainMultiplier = 0.62,
		ZoneColdMultiplier = m2,
	})
	local outer = SurvivalMath.StepPlayerWarmth({
		CurrentWarmth = 100,
		MaxWarmth = 100,
		DeltaTime = 5,
		InSafeZone = false,
		HearthFire = 80,
		MinHearthForWarmth = 15,
		IsNight = false,
		LanternOn = false,
		RecoveryPerSec = 14,
		DayDrainPerSec = 1.8,
		NightDrainPerSec = 4.6,
		LanternDrainMultiplier = 0.62,
		ZoneColdMultiplier = m4,
	})
	expect(outer < inner, "Wreckage Rim must chill faster than Whispering Pines")
end)

test(
	"co-op revive validation enforces active phase, living reviver, downed target, and range",
	function()
		expect(SurvivalMath.ValidateRevive("Night", false, false, true, 6, 14).Ok, "valid revive")
		expect(
			SurvivalMath.ValidateRevive("Lobby", false, false, true, 6, 14).Reason == "InvalidPhase",
			"lobby rejected"
		)
		expect(
			SurvivalMath.ValidateRevive("Day", true, false, true, 0, 14).Reason == "SelfRevive",
			"self-revive rejected"
		)
		expect(
			SurvivalMath.ValidateRevive("Night", false, true, true, 4, 14).Reason == "ReviverDowned",
			"downed reviver rejected"
		)
		expect(
			SurvivalMath.ValidateRevive("Night", false, false, false, 4, 14).Reason
				== "TargetNotDowned",
			"healthy target rejected"
		)
		expect(
			SurvivalMath.ValidateRevive("Night", false, false, true, 20, 14).Reason == "TooFar",
			"out-of-range rejected"
		)
		expect(
			SurvivalMath.ValidateRevive("Night", false, false, true, 0 / 0, 14).Reason == "TooFar",
			"NaN distance rejected"
		)
	end
)

test("frost wisps escalate from Night 4 and siphon extra Hearth Fire", function()
	expect(SurvivalMath.ComputeWispCap(1, 4) == 0, "no wisps on Night 1")
	expect(SurvivalMath.ComputeWispCap(3, 4) == 0, "no wisps on Night 3")
	expect(SurvivalMath.ComputeWispCap(4, 4) == 1, "1 wisp on Night 4")
	expect(SurvivalMath.ComputeWispCap(7, 4) == 2, "2 wisps on Night 7")
	expect(SurvivalMath.ComputeWispCap(12, 4) == 3, "3 wisps cap on Night 12")

	local extra = SurvivalMath.ComputeWispDrain(2, 0.55)
	expect(math.abs(extra - 1.1) < 1e-9, `expected 1.1 extra drain, got {extra}`)
	expect(SurvivalMath.ComputeWispDrain(0 / 0, 0.55) == 0, "NaN wisp count ignored")

	local baseFire = SurvivalMath.StepHearthFire({
		CurrentFire = 80,
		MaxFire = 100,
		DeltaTime = 4,
		NightNumber = 6,
		IsNight = true,
		BaseDrainDay = 0.45,
		BaseDrainNight = 1.15,
		DrainPerNightScale = 0.08,
	})
	local siphonedFire = SurvivalMath.StepHearthFire({
		CurrentFire = 80,
		MaxFire = 100,
		DeltaTime = 4,
		NightNumber = 6,
		IsNight = true,
		BaseDrainDay = 0.45,
		BaseDrainNight = 1.15,
		DrainPerNightScale = 0.08,
		ExtraDrainPerSec = extra,
	})
	expect(siphonedFire < baseFire, "siphoning wisps must drain Hearth faster")
end)

test("dawn survival bonuses scale with night number and Sky-Beacon charges on Night 12", function()
	expect(SurvivalMath.ComputeNightBonus(1, 15, 5) == 15, "Night 1 bonus = 15")
	expect(SurvivalMath.ComputeNightBonus(11, 15, 5) == 65, "Night 11 bonus = 65")
	expect(SurvivalMath.ComputeNightBonus(0 / 0, 15, 5) == 0, "NaN night = 0")

	expect(
		SurvivalMath.ComputeBeaconCharge("Night", 11, 12, 10, 55, 80, 50) == 0,
		"dormant before N12"
	)
	local half = SurvivalMath.ComputeBeaconCharge("Night", 12, 12, 27.5, 55, 80, 50)
	expect(math.abs(half - 0.5) < 1e-9, `expected 0.5 charge halfway through N12, got {half}`)
	local dimmed = SurvivalMath.ComputeBeaconCharge("Night", 12, 12, 27.5, 55, 30, 50)
	expect(dimmed < half, "low Hearth fire dims Sky-Beacon charge")
	expect(
		SurvivalMath.ComputeBeaconCharge("Victory", 12, 12, 5, 8, 80, 50) == 1,
		"full on Victory"
	)
end)

test("stalker state multipliers and lunge windup telegraph rules", function()
	expect(SurvivalMath.ComputeStalkerSpeedMultiplier("Lunge") > 1.4, "lunge bursts faster")
	expect(SurvivalMath.ComputeStalkerSpeedMultiplier("Windup") < 0.4, "windup slows to telegraph")
	expect(SurvivalMath.ComputeStalkerSpeedMultiplier("Recoil") < 0.6, "firelight recoil slows")
	expect(
		SurvivalMath.ShouldStartStalkerWindup(10, 13.5, 4.0, 3.0, "Hunt"),
		"close + off cooldown triggers windup"
	)
	expect(
		not SurvivalMath.ShouldStartStalkerWindup(10, 13.5, 1.0, 3.0, "Hunt"),
		"attack cooldown blocks windup"
	)
	expect(
		not SurvivalMath.ShouldStartStalkerWindup(10, 13.5, 4.0, 3.0, "Recoil"),
		"recoil never starts windup"
	)
	expect(
		not SurvivalMath.ShouldStartStalkerWindup(0 / 0, 13.5, 4.0, 3.0, "Hunt"),
		"NaN distance rejected"
	)
end)

test(
	"nutcracker 24-bone clockwork kinematics: ratchet key, jaw clack, knee lift, springs, and state blending",
	function()
		-- Mechanical ratchet holds steady during first half of beat then advances 45 deg per full tick
		local t0 = StalkerPose.ComputeRatchetAngle(0.2)
		local t1 = StalkerPose.ComputeRatchetAngle(1.2)
		expect(t0 == 0, `expected hold at 0 during detent, got {t0}`)
		expect(math.abs(t1 - math.pi * 0.25) < 1e-9, `expected 45 deg after 1 tick, got {t1}`)
		expect(StalkerPose.ComputeRatchetAngle(0 / 0) == 0, "NaN ratchet rejected")

		-- Real second-order damped spring settles cleanly toward target and rejects NaN dt
		local spring: StalkerPose.SpringState = { Value = 0, Velocity = 0 }
		for _ = 1, 60 do
			StalkerPose.StepSpring(spring, 1.0, 0.03, 64, 10)
		end
		expect(
			math.abs(spring.Value - 1.0) < 0.05,
			`spring should converge near 1, got {spring.Value}`
		)
		expect(StalkerPose.StepSpring(spring, 99, 0 / 0, 64, 10) == spring.Value, "NaN dt ignored")

		-- Asymmetric jaw clack stays bounded in [0, amp] and snaps shut near end of cycle
		local peakJaw = StalkerPose.ComputeJawClack(math.pi * 1.1, math.rad(22))
		local shutJaw = StalkerPose.ComputeJawClack(math.pi * 1.9, math.rad(22))
		expect(peakJaw > math.rad(15), "jaw opens wide mid-cycle")
		expect(shutJaw == 0, "jaw snaps fully shut at end of clack")

		-- 2-joint leg bends knee on forward lift and locks straight when planted
		local _, liftKnee = StalkerPose.ComputeLegAngles(0, 1, math.rad(30), math.rad(48))
		local _, plantKnee = StalkerPose.ComputeLegAngles(0, -1, math.rad(30), math.rad(48))
		expect(liftKnee > math.rad(40), "forward swing lifts knee")
		expect(plantKnee == 0, "planted stance locks knee straight")

		-- Clock step detects alternating boot stomps, jaw clacks, and ratchet ticks
		local clock = StalkerPose.NewClock()
		local sawLeft, sawRight, sawJawClack, sawKeyTick = false, false, false, false
		for _ = 1, 80 do
			local events = StalkerPose.StepClock(clock, "Hunt", 0.04)
			if events.StepFoot == "Left" then
				sawLeft = true
			elseif events.StepFoot == "Right" then
				sawRight = true
			end
			if events.JawClacked then
				sawJawClack = true
			end
			if events.KeyTicked then
				sawKeyTick = true
			end
		end
		expect(sawLeft and sawRight, "stride clock must detect both Left and Right boot stomps")
		expect(sawJawClack, "hunt clock must emit discrete JawClacked beat")
		expect(sawKeyTick, "clock must emit discrete KeyTicked ratchet beat")

		local windup = StalkerPose.ComputeTarget("Windup", clock, 0, 0)
		local lunge = StalkerPose.ComputeTarget("Lunge", clock, 0, 0)
		local recoil = StalkerPose.ComputeTarget("Recoil", clock, 0, 0)
		expect(
			windup.RightShoulderPitch > lunge.RightShoulderPitch,
			"windup raises sabre before lunge cleave"
		)
		expect(
			windup.RightWristPitch < lunge.RightWristPitch,
			"windup cocks wrist back before lunge wrist whip"
		)
		expect(
			lunge.LeftFingerCurl > windup.LeftFingerCurl,
			"claw fingers splay in windup and clutch shut in lunge"
		)
		expect(
			windup.BrowLPitch > 0 and recoil.BrowLPitch < 0,
			"brows furrow down in windup and shoot up in firelight recoil"
		)
		expect(
			windup.TrailEnabled and lunge.TrailEnabled and not recoil.TrailEnabled,
			"trail active only on attack"
		)
		local mid = StalkerPose.Blend(windup, lunge, 0.05, 12)
		expect(
			mid.RightShoulderPitch < windup.RightShoulderPitch
				and mid.RightShoulderPitch > lunge.RightShoulderPitch,
			"pose blend must interpolate smoothly between states"
		)
	end
)

print(`\nSummary: {passed} passed, {failed} failed`)
if failed > 0 then
	process.exit(1)
end
