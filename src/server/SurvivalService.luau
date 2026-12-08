--!strict
-- Authoritative core game loop for 12 Nights At The North Pole.
-- Manages the Hearthside muster (Lobby), Night 1..12 Day/Night phases, Hearth Fire, Player Warmth,
-- Lanterns, Feeding, and Win/Loss -> back to the Hearthside.
-- Only ENROLLED scouts take part: in an expedition server that's everyone; in a Studio hub that
-- hosts a local Outpost, it's just the sled party (Workshop Square players are untouched).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local LobbyMath = require(Shared:WaitForChild("LobbyMath"))
local SurvivalMath = require(Shared:WaitForChild("SurvivalMath"))
local Types = require(Shared:WaitForChild("Types"))
local UpgradeMath = require(Shared:WaitForChild("UpgradeMath"))

local DataService = require(script.Parent.DataService)
local GatheringService = require(script.Parent.GatheringService)
local LeaderboardStore = require(script.Parent.LeaderboardStore)
local LobbyService = require(script.Parent.LobbyService)
local StalkerService = require(script.Parent.StalkerService)
local WispService = require(script.Parent.WispService)
local WorldBuilder = require(script.Parent.WorldBuilder)

type PlayerRecord = {
	Warmth: number,
	CarryFuel: number,
	LanternOn: boolean,
	InSafeZone: boolean,
	IsDowned: boolean,
	ZoneName: string,
	StalkerGraceUntil: number,
	LastLanternToggle: number,
	LastFeedAttempt: number,
	LastReviveAttempt: number,
	RevivePrompt: ProximityPrompt?,
	ReviveConn: RBXScriptConnection?,
	DownedHighlight: Highlight?,
	Cleanups: { () -> () },
	LanternLights: { Light },
}

type Perks = {
	MaxCarry: number,
	ColdDrain: number,
	LanternDrain: number,
	LanternRange: number,
	LanternColor: Color3,
}

export type HostOptions = {
	-- true when this server's spawn is Workshop Square (Studio hub hosting a local Outpost)
	SharedWithHub: boolean,
	OnReturnToHub: (player: Player) -> (),
}

local SurvivalService = {}

local hostOptions: HostOptions? = nil

local world: WorldBuilder.BuiltWorld? = nil
local remotes: Net.RemotesTable? = nil

local nightNumber = 1
local phase: Types.RoundPhase = "Lobby"
local phaseTimeLeft = 0
local phaseDuration = 0
local hearthFire = Config.StartingHearthFire
local syncAccumulator = 0

-- Night Tally records for this Outpost (each scout's personal best is saved in DataService)
local lastExpeditionNights: number? = nil
local bestExpeditionNights = 0

local playerRecords: { [Player]: PlayerRecord } = {}

-- `nil` player = every enrolled scout (never Workshop Square players sharing a Studio server)
local function fireToast(player: Player?, message: string)
	if not remotes then
		return
	end
	if player then
		remotes.Toast:FireClient(player, message)
	else
		for scout in playerRecords do
			remotes.Toast:FireClient(scout, message)
		end
	end
end

local function fireVfx(player: Player?, cue: Types.VfxCueKind, position: Vector3?)
	if not remotes then
		return
	end
	if player then
		remotes.VfxCue:FireClient(player, cue, position)
	else
		for scout in playerRecords do
			remotes.VfxCue:FireClient(scout, cue, position)
		end
	end
end

local function perksFor(player: Player): Perks
	local data = DataService.GetData(player)
	local sack = if data then data.Upgrades.SackLevel else 0
	local coat = if data then data.Upgrades.CoatLevel else 0
	local lantern = if data then data.Upgrades.LanternLevel else 0
	local style = if data then Config.LanternStyles[data.Cosmetics.EquippedLantern] else nil
	return {
		MaxCarry = UpgradeMath.MaxCarryFuel(Config.MaxCarryFuel, sack),
		ColdDrain = UpgradeMath.ColdDrainMultiplier(coat, Config.CoatDrainReductionPerTier),
		LanternDrain = UpgradeMath.LanternDrainMultiplier(
			Config.LanternWarmthDrainMultiplier,
			lantern,
			Config.LanternDrainReductionPerTier
		),
		LanternRange = UpgradeMath.LanternRangeMultiplier(lantern, Config.LanternRangeBonusPerTier),
		LanternColor = if style
			then style.Color
			else Config.LanternStyles[Config.DefaultLanternStyle].Color,
	}
end

local function applyLanternVisuals(record: PlayerRecord)
	for _, light in record.LanternLights do
		if light.Parent ~= nil then
			light.Enabled = record.LanternOn and not record.IsDowned
		end
	end
end

local function attachLanternToCharacter(player: Player, character: Model)
	local record = playerRecords[player]
	if not record then
		return
	end
	table.clear(record.LanternLights)

	local hrp = character:WaitForChild("HumanoidRootPart", 5)
	if not hrp or not hrp:IsA("BasePart") or playerRecords[player] ~= record then
		return
	end

	-- Warm close-range glow + forward beam so players can navigate the blizzard.
	-- Colour = equipped Lantern Maker style; range = Enchanted Lantern upgrade.
	local perks = perksFor(player)
	local glow = Instance.new("PointLight")
	glow.Name = "LanternGlow"
	glow.Color = perks.LanternColor
	glow.Brightness = 1.9
	glow.Range = 22 * perks.LanternRange
	glow.Shadows = true
	glow.Parent = hrp

	local cone = Instance.new("SpotLight")
	cone.Name = "LanternCone"
	cone.Color = perks.LanternColor:Lerp(Color3.new(1, 1, 1), 0.2)
	cone.Brightness = 2.6
	cone.Range = math.min(60, 46 * perks.LanternRange)
	cone.Angle = 72
	cone.Face = Enum.NormalId.Front
	cone.Shadows = true
	cone.Parent = hrp

	table.insert(record.LanternLights, glow)
	table.insert(record.LanternLights, cone)
	applyLanternVisuals(record)
end

local function applyDownedMovement(player: Player, downed: boolean)
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	if not humanoid then
		return
	end
	if downed then
		humanoid.WalkSpeed = 4
		humanoid.JumpPower = 0
	else
		humanoid.WalkSpeed = 16
		humanoid.JumpPower = 50
	end
end

local function clearReviveArtifacts(record: PlayerRecord)
	if record.ReviveConn then
		record.ReviveConn:Disconnect()
		record.ReviveConn = nil
	end
	if record.RevivePrompt then
		record.RevivePrompt:Destroy()
		record.RevivePrompt = nil
	end
	if record.DownedHighlight then
		record.DownedHighlight:Destroy()
		record.DownedHighlight = nil
	end
end

local setDownedState: (player: Player, record: PlayerRecord, downed: boolean) -> ()
local syncAllPlayers: () -> ()

local function handleReviveAttempt(reviver: Player, target: Player)
	local reviverRec = playerRecords[reviver]
	local targetRec = playerRecords[target]
	if not reviverRec or not targetRec then
		return
	end

	local now = os.clock()
	if now - reviverRec.LastReviveAttempt < Config.ReviveCooldown then
		return
	end
	reviverRec.LastReviveAttempt = now

	local reviverChar = reviver.Character
	local targetChar = target.Character
	local reviverHrp = if reviverChar then reviverChar:FindFirstChild("HumanoidRootPart") else nil
	local targetHrp = if targetChar then targetChar:FindFirstChild("HumanoidRootPart") else nil
	if
		not reviverHrp
		or not reviverHrp:IsA("BasePart")
		or not targetHrp
		or not targetHrp:IsA("BasePart")
	then
		return
	end

	local dist = (reviverHrp.Position - targetHrp.Position).Magnitude
	local check = SurvivalMath.ValidateRevive(
		phase,
		reviver == target,
		reviverRec.IsDowned,
		targetRec.IsDowned,
		dist,
		Config.ReviveDistance + 4
	)
	if not check.Ok then
		return
	end

	targetRec.Warmth = math.max(targetRec.Warmth, Config.ReviveWarmthRestore)
	targetRec.StalkerGraceUntil = now + Config.ReviveGraceSeconds
	setDownedState(target, targetRec, false)

	DataService.AddBells(reviver, Config.ReviveBellReward)
	fireVfx(nil, "PlayerRevived", targetHrp.Position)
	fireToast(
		nil,
		`{reviver.DisplayName} warmed up {target.DisplayName} in the snow! (+{Config.ReviveBellReward} Bells)`
	)
	syncAllPlayers()
end

setDownedState = function(player: Player, record: PlayerRecord, downed: boolean)
	record.IsDowned = downed
	applyDownedMovement(player, downed)
	applyLanternVisuals(record)
	clearReviveArtifacts(record)

	if not downed then
		return
	end

	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not character or not hrp or not hrp:IsA("BasePart") then
		return
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ReviveScoutPrompt"
	prompt.ActionText = "Warm Up Friend"
	prompt.ObjectText = player.DisplayName
	prompt.HoldDuration = Config.ReviveHoldDuration
	prompt.MaxActivationDistance = Config.ReviveDistance
	prompt.RequiresLineOfSight = false
	prompt.Parent = hrp

	local highlight = Instance.new("Highlight")
	highlight.Name = "FrozenScoutBeacon"
	highlight.FillColor = Color3.fromRGB(96, 202, 255)
	highlight.FillTransparency = 0.58
	highlight.OutlineColor = Color3.fromRGB(214, 242, 255)
	highlight.OutlineTransparency = 0.1
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = character

	record.RevivePrompt = prompt
	record.DownedHighlight = highlight
	record.ReviveConn = prompt.Triggered:Connect(function(reviver: Player)
		handleReviveAttempt(reviver, player)
	end)
end

local function buildPayloadFor(player: Player, record: PlayerRecord): Types.SyncPayload
	local readyCount, scoutCount = LobbyService.GetMuster()
	local departure = LobbyService.GetCountdown()
	local timeLeft = if phase == "Lobby" then (departure or 0) else phaseTimeLeft
	local stalkerDist: number? = nil
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		stalkerDist = StalkerService.GetDistanceTo(hrp.Position)
	end

	local downedCount = 0
	for _, rec in playerRecords do
		if rec.IsDowned then
			downedCount += 1
		end
	end
	local activeWisps, wispsDraining = WispService.GetCounts()
	local beaconCharge = SurvivalMath.ComputeBeaconCharge(
		phase,
		nightNumber,
		Config.MaxNights,
		phaseTimeLeft,
		phaseDuration,
		hearthFire,
		Config.BeaconMinHearthFire
	)

	return {
		World = {
			NightNumber = nightNumber,
			MaxNights = Config.MaxNights,
			Phase = phase,
			PhaseTimeLeft = math.ceil(math.max(0, timeLeft)),
			PhaseDuration = phaseDuration,
			HearthFire = math.floor(hearthFire + 0.5),
			MaxHearthFire = Config.MaxHearthFire,
			StalkerActive = StalkerService.IsActive(),
			StalkerDistance = stalkerDist,
			DownedCount = downedCount,
			ActiveWisps = activeWisps,
			WispsDraining = wispsDraining,
			BeaconCharge = beaconCharge,
			ReadyCount = readyCount,
			ScoutCount = scoutCount,
			DepartureCountdownActive = departure ~= nil,
		},
		Player = {
			Warmth = math.floor(record.Warmth + 0.5),
			MaxWarmth = Config.MaxWarmth,
			CarryFuel = record.CarryFuel,
			MaxCarryFuel = perksFor(player).MaxCarry,
			Bells = DataService.GetBells(player),
			LanternOn = record.LanternOn,
			InSafeZone = record.InSafeZone,
			IsDowned = record.IsDowned,
			IsReady = LobbyService.IsReady(player),
			ZoneName = record.ZoneName,
		},
	}
end

local function syncPlayer(player: Player)
	if not remotes then
		return
	end
	local record = playerRecords[player]
	if not record then
		return
	end
	remotes.StateSync:FireClient(player, buildPayloadFor(player, record))
end

syncAllPlayers = function()
	for player in playerRecords do
		syncPlayer(player)
	end
end

local function updateHearthVisuals()
	if not world then
		return
	end
	local ratio = SurvivalMath.Clamp(hearthFire / Config.MaxHearthFire, 0, 1)
	world.HearthLight.Brightness = 0.55 + ratio * 4.85
	world.HearthLight.Range = 18 + ratio * 46
	world.HearthFire.Enabled = ratio > 0.04
	world.HearthFire.Size = 2 + ratio * 7.5
	world.HearthEmbers.Rate = math.floor(ratio * 24)
	world.SafeRingPart.Transparency = if hearthFire >= Config.MinHearthFireForSafeRepel
		then 0.94 + (1 - ratio) * 0.04
		else 0.99

	-- Night 12 Sky-Beacon Finale + Victory Aurora Pillar
	local charge = SurvivalMath.ComputeBeaconCharge(
		phase,
		nightNumber,
		Config.MaxNights,
		phaseTimeLeft,
		phaseDuration,
		hearthFire,
		Config.BeaconMinHearthFire
	)
	if charge > 0.01 then
		local beamWidth = if phase == "Victory" then 7.2 else 2.2 + charge * 4.0
		world.SkyBeaconBeam.Size = Vector3.new(260, beamWidth, beamWidth)
		world.SkyBeaconBeam.Transparency = if phase == "Victory"
			then 0.14
			else math.clamp(0.72 - charge * 0.52, 0.18, 0.72)
		world.SkyBeaconCore.Transparency = 0.05
		world.SkyBeaconLight.Brightness = 2.0 + charge * 5.0
		world.SkyBeaconLight.Range = 28 + charge * 36
	else
		world.SkyBeaconBeam.Transparency = 1
		world.SkyBeaconCore.Transparency = 0.32
		world.SkyBeaconLight.Brightness = 0.85
		world.SkyBeaconLight.Range = 20
	end
end

local function flatDistanceFromHearth(position: Vector3): number
	return (Vector3.new(position.X, 0, position.Z) - Vector3.new(
		Config.HearthPosition.X,
		0,
		Config.HearthPosition.Z
	)).Magnitude
end

-- Fan scouts out in a warm arc on the south side of the Hearth, facing the fire.
local function cabinArrivalCFrame(index: number, total: number): CFrame
	local spread = (index - 1 - (total - 1) / 2) * 0.38
	local pos = Vector3.new(math.sin(spread) * 10, 4.5, math.cos(spread) * 10)
	return CFrame.lookAt(pos, Vector3.new(Config.HearthPosition.X, 4.5, Config.HearthPosition.Z))
end

local function bringScoutsHome(onlyStragglers: boolean)
	local scouts: { Player } = {}
	for player in playerRecords do
		local character = player.Character
		local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if not character or not hrp or not hrp:IsA("BasePart") then
			continue
		end
		if onlyStragglers and flatDistanceFromHearth(hrp.Position) <= Config.SafeZoneRadius then
			continue
		end
		table.insert(scouts, player)
	end
	for index, player in scouts do
		local character = player.Character
		if not character then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			LobbyService.Unseat(humanoid)
		end
		character:PivotTo(cabinArrivalCFrame(index, #scouts))
	end
end

local function refreshTally()
	local recordText = if lastExpeditionNights == nil
		then "The bell has not rung yet this season"
		else `Last expedition: {lastExpeditionNights}  •  Best: {bestExpeditionNights}`

	if phase == "Lobby" then
		local readyCount, scoutCount = LobbyService.GetMuster()
		local departure = LobbyService.GetCountdown()
		local status = if departure
			then `SETTING OUT IN {math.max(0, math.ceil(departure))}s`
			else `{readyCount} / {scoutCount} SCOUTS RUNG IN`
		LobbyService.SetTally(lastExpeditionNights or 0, recordText, status)
		return
	end

	local status = if phase == "Night"
		then `BLIZZARD NIGHT {nightNumber} OF {Config.MaxNights}`
		elseif phase == "Day" then `NIGHT {nightNumber} OF {Config.MaxNights}  •  TWILIGHT`
		elseif phase == "Victory" then "SANTA RESCUED!"
		else "THE OUTPOST FROZE"
	local lit = LobbyMath.NightsSurvived(nightNumber, Config.MaxNights, phase == "Victory")
	LobbyService.SetTally(lit, `Best this season: {bestExpeditionNights}`, status)
end

local function recordExpeditionResult(rescued: boolean)
	local survived = LobbyMath.NightsSurvived(nightNumber, Config.MaxNights, rescued)
	lastExpeditionNights = survived
	bestExpeditionNights = math.max(bestExpeditionNights, survived)
	for scout in playerRecords do
		if DataService.RecordExpedition(scout, survived) then
			LeaderboardStore.Submit(scout.UserId, survived)
		end
	end
end

local function resetScoutsForCabin()
	for player, record in playerRecords do
		record.Warmth = Config.StartingWarmth
		record.CarryFuel = 0
		record.LanternOn = true
		record.InSafeZone = true
		record.ZoneName = "OUTPOST CABIN"
		record.StalkerGraceUntil = 0
		setDownedState(player, record, false)
	end
end

-- Between expeditions: the storm calms, the Stalker withdraws, the Hearth is restocked, and
-- scouts muster around the fire until someone rings the Departure Bell.
local function enterLobby()
	phase = "Lobby"
	phaseDuration = 0
	phaseTimeLeft = 0
	nightNumber = 1
	hearthFire = Config.StartingHearthFire

	if world then
		StalkerService.SetActive(false, world.WorldFolder)
		world.FeedPrompt.Enabled = false
	end
	WispService.Reset()
	GatheringService.ResetAll()
	GatheringService.SetEnabled(false)

	resetScoutsForCabin()
	bringScoutsHome(false)
	LobbyService.Open()

	updateHearthVisuals()
	refreshTally()
	fireVfx(nil, "DayStarted", Config.HearthPosition)
	fireToast(
		nil,
		"Back at the Hearthside. Ring the Departure Bell to go again, or ride the Return Sled home."
	)
	syncAllPlayers()
end

local function startNewRun()
	LobbyService.Close()
	nightNumber = 1
	phase = "Day"
	phaseDuration = Config.DayDurationSeconds
	phaseTimeLeft = Config.DayDurationSeconds
	hearthFire = Config.StartingHearthFire

	if world then
		StalkerService.SetActive(false, world.WorldFolder)
		world.FeedPrompt.Enabled = true
	end
	WispService.Reset()
	GatheringService.ResetAll()
	GatheringService.SetEnabled(true)

	resetScoutsForCabin()
	-- Scouts already huddled at the fire set out from where they stand; only wanderers return.
	bringScoutsHome(true)

	updateHearthVisuals()
	refreshTally()
	fireVfx(nil, "DayStarted", Config.HearthPosition)
	fireToast(nil, "NIGHT 1 / 12 — Scavenge pine & presents before the blizzard falls!")
	syncAllPlayers()
end

-- Enroll a scout into this Outpost's expedition. `autoReady` = they arrived on a sled that
-- already committed to leaving, so they count as rung in at the Departure Bell.
function SurvivalService.Enroll(player: Player, autoReady: boolean)
	if playerRecords[player] then
		return
	end
	local record: PlayerRecord = {
		Warmth = Config.StartingWarmth,
		CarryFuel = 0,
		LanternOn = true,
		InSafeZone = true,
		IsDowned = false,
		ZoneName = "OUTPOST CABIN",
		StalkerGraceUntil = 0,
		LastLanternToggle = 0,
		LastFeedAttempt = 0,
		LastReviveAttempt = 0,
		RevivePrompt = nil,
		ReviveConn = nil,
		DownedHighlight = nil,
		Cleanups = {},
		LanternLights = {},
	}
	playerRecords[player] = record

	local saved = DataService.GetData(player)
	if saved and saved.BestNight > bestExpeditionNights then
		bestExpeditionNights = saved.BestNight
		refreshTally()
	end

	local sharedWithHub = hostOptions ~= nil and hostOptions.SharedWithHub
	local charAddedConn = player.CharacterAdded:Connect(function(character: Model)
		record.Warmth = Config.StartingWarmth
		record.StalkerGraceUntil = 0
		setDownedState(player, record, false)
		if sharedWithHub then
			-- This server spawns players in Workshop Square; respawning scouts belong at the Hearth
			task.defer(function()
				if playerRecords[player] == record and character.Parent ~= nil then
					character:PivotTo(cabinArrivalCFrame(1, 1))
				end
			end)
		end
		task.spawn(attachLanternToCharacter, player, character)
		syncPlayer(player)
	end)
	table.insert(record.Cleanups, function()
		charAddedConn:Disconnect()
	end)

	local charRemovingConn = player.CharacterRemoving:Connect(function()
		table.clear(record.LanternLights)
		clearReviveArtifacts(record)
	end)
	table.insert(record.Cleanups, function()
		charRemovingConn:Disconnect()
	end)
	table.insert(record.Cleanups, function()
		clearReviveArtifacts(record)
		for _, light in record.LanternLights do
			light:Destroy()
		end
		table.clear(record.LanternLights)
	end)

	if player.Character then
		if sharedWithHub then
			-- Studio: the scout is still standing on a Workshop Square dock; carry them to the fire
			local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
			if humanoid then
				LobbyService.Unseat(humanoid)
			end
			local arrivalIndex = 0
			for _ in playerRecords do
				arrivalIndex += 1
			end
			local _, expectedTotal = LobbyService.GetMuster()
			local fanTotal = math.max(arrivalIndex, expectedTotal, 1)
			player.Character:PivotTo(cabinArrivalCFrame(arrivalIndex, fanTotal))
		end
		task.spawn(attachLanternToCharacter, player, player.Character)
	end

	player:SetAttribute("PlayContext", "Expedition")
	if remotes then
		remotes.ContextSync:FireClient(player, "Expedition")
	end
	if phase == "Lobby" then
		if autoReady then
			LobbyService.SetReady(player)
		end
		fireToast(
			player,
			"Welcome to the Outpost, Scout. The sled sets out once your party arrives."
		)
	else
		fireToast(player, "Keep the Hearth burning through 12 Nights. Press [F] to toggle Lantern.")
	end
	syncAllPlayers()
end

-- Remove a scout from the expedition (left the server or rode the Return Sled home).
function SurvivalService.Release(player: Player)
	local record = playerRecords[player]
	if record then
		for _, fn in record.Cleanups do
			fn()
		end
		playerRecords[player] = nil
		applyDownedMovement(player, false)
	end
	StalkerService.ClearPlayer(player)
	WispService.ClearPlayer(player)
	LobbyService.ClearPlayer(player)
end

function SurvivalService.IsEnrolled(player: Player): boolean
	return playerRecords[player] ~= nil
end

-- True when no scouts are enrolled (a Studio hub can launch a new local expedition).
function SurvivalService.IsIdle(): boolean
	return next(playerRecords) == nil
end

function SurvivalService.SetExpectedScouts(count: number)
	LobbyService.SetExpectedScouts(count)
end

local function handleHarvestAttempt(
	player: Player,
	def: Types.ResourceDefinition,
	nodePosition: Vector3
): boolean
	if phase ~= "Day" and phase ~= "Night" then
		return false
	end

	local record = playerRecords[player]
	if not record or record.IsDowned then
		return false
	end

	local maxCarry = perksFor(player).MaxCarry
	local check = SurvivalMath.CanCarryResource(record.CarryFuel, maxCarry, def.CarryWeight)
	if not check.Ok then
		fireToast(player, "Sack is full! Return to the Cabin Hearth to feed the fire.")
		return false
	end

	record.CarryFuel = check.NewCarry
	DataService.AddBells(player, def.BellReward)
	fireVfx(player, "LootCollected", nodePosition)
	fireToast(
		player,
		`+{def.FuelValue} Fuel ({record.CarryFuel}/{maxCarry})  •  +{def.BellReward} Bells`
	)
	syncPlayer(player)
	return true
end

local function handleFeedHearth(player: Player)
	if (phase ~= "Day" and phase ~= "Night") or not world then
		return
	end
	local record = playerRecords[player]
	if not record or record.IsDowned then
		return
	end

	local now = os.clock()
	if now - record.LastFeedAttempt < 0.4 then
		return
	end
	record.LastFeedAttempt = now

	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not hrp or not hrp:IsA("BasePart") then
		return
	end
	if (hrp.Position - world.HearthPart.Position).Magnitude > Config.MaxInteractDistance + 4 then
		return
	end

	if record.CarryFuel <= 0 then
		fireToast(player, "No fuel in your sack! Scavenge pine logs or presents in the forest.")
		return
	end

	local fuelDelivered = record.CarryFuel
	local newFire, bonusBells = SurvivalMath.ComputeFeedOutcome(
		hearthFire,
		Config.MaxHearthFire,
		fuelDelivered,
		Config.HearthFuelRestorePerUnit,
		nightNumber
	)
	hearthFire = newFire
	record.CarryFuel = 0
	DataService.AddBells(player, bonusBells)
	record.Warmth = math.min(Config.MaxWarmth, record.Warmth + 20)

	updateHearthVisuals()
	world.HearthEmbers:Emit(24)
	fireVfx(nil, "HearthFed", world.HearthPart.Position)
	fireToast(
		player,
		`Fed Hearth (+{fuelDelivered * Config.HearthFuelRestorePerUnit}% Fire, +{bonusBells} Bells!)`
	)
	syncAllPlayers()
end

local function stepPhaseTransition()
	if not world then
		return
	end
	if phase == "Day" then
		phase = "Night"
		phaseDuration = Config.NightDurationSeconds
		phaseTimeLeft = Config.NightDurationSeconds
		StalkerService.SetActive(true, world.WorldFolder)
		fireVfx(nil, "NightStarted", Config.HearthPosition)
		if nightNumber >= Config.MaxNights then
			fireToast(
				nil,
				"FINAL NIGHT 12 / 12 — Keep the Hearth above 50% to charge the Sky-Beacon and guide Santa home!"
			)
		elseif nightNumber == Config.WispStartNight then
			fireToast(
				nil,
				`BLIZZARD NIGHT {nightNumber} / {Config.MaxNights} — Frost Wisps approach! Banish them before they drain the Hearth!`
			)
		else
			fireToast(
				nil,
				`BLIZZARD NIGHT {nightNumber} / {Config.MaxNights} — Stay in the firelight! The Nutcracker hunts.`
			)
		end
	elseif phase == "Night" then
		WispService.Reset()
		if nightNumber >= Config.MaxNights then
			recordExpeditionResult(true)
			phase = "Victory"
			phaseDuration = Config.IntermissionSeconds
			phaseTimeLeft = Config.IntermissionSeconds
			StalkerService.SetActive(false, world.WorldFolder)
			for scout in playerRecords do
				DataService.AddBells(scout, Config.VictoryBonusBells)
			end
			updateHearthVisuals()
			fireVfx(nil, "Victory", Config.HearthPosition)
			fireToast(
				nil,
				`SANTA RESCUED! The Sky-Beacon pierced the storm! (+{Config.VictoryBonusBells} Bells)`
			)
		else
			local survivedNight = nightNumber
			local dawnBonus = SurvivalMath.ComputeNightBonus(
				survivedNight,
				Config.NightBonusBaseBells,
				Config.NightBonusPerNightBells
			)
			for scout in playerRecords do
				DataService.AddBells(scout, dawnBonus)
			end
			nightNumber += 1
			phase = "Day"
			phaseDuration = Config.DayDurationSeconds
			phaseTimeLeft = Config.DayDurationSeconds
			StalkerService.SetActive(false, world.WorldFolder)
			updateHearthVisuals()
			fireVfx(nil, "DayStarted", Config.HearthPosition)
			fireToast(
				nil,
				`DAWN OF NIGHT {nightNumber} / {Config.MaxNights} — Survived Night {survivedNight}! (+{dawnBonus} Bells)`
			)
		end
	elseif phase == "Victory" or phase == "Defeat" then
		enterLobby()
		return
	end
	refreshTally()
	syncAllPlayers()
end

local function updateSafeZone(player: Player, record: PlayerRecord): (BasePart?, number)
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if hrp and hrp:IsA("BasePart") then
		local dist = flatDistanceFromHearth(hrp.Position)
		record.InSafeZone = dist <= Config.SafeZoneRadius
		local zoneName, coldMult = SurvivalMath.GetZoneInfo(
			dist,
			Config.SafeZoneRadius,
			Config.LanternTrailOuterRadius,
			Config.WhisperingPinesOuterRadius,
			Config.CoalHollowsOuterRadius,
			Config.CoalHollowsColdMultiplier,
			Config.WreckageRimColdMultiplier
		)
		record.ZoneName = zoneName
		return hrp, coldMult
	end
	record.InSafeZone = true
	record.ZoneName = "OUTPOST CABIN"
	return nil, 1
end

-- Hearthside muster: no hearth drain, no Stalker, no freezing. Scouts thaw by the fire and
-- hold steady if they wander out to peek at the glowing presents beyond the lanterns.
local function stepLobby(dt: number)
	for player, record in playerRecords do
		updateSafeZone(player, record)
		if record.InSafeZone then
			record.Warmth =
				math.min(Config.MaxWarmth, record.Warmth + Config.WarmthRecoveryPerSec * dt)
		end
	end

	LobbyService.Step(dt)
	if phase ~= "Lobby" then
		return -- the Departure Bell's fuse burned down and the expedition set out this frame
	end

	refreshTally()
	syncAccumulator += dt
	if syncAccumulator >= 0.4 then
		syncAccumulator = 0
		syncAllPlayers()
	end
end

local function onHeartbeat(dt: number)
	if not world then
		return
	end

	local clampedDt = math.min(dt, 0.25)

	if phase == "Lobby" then
		stepLobby(clampedDt)
		return
	end

	-- Every scout left or rode home mid-expedition: quietly reset the Outpost for the next sled
	if next(playerRecords) == nil then
		enterLobby()
		return
	end

	phaseTimeLeft -= clampedDt

	if phase == "Victory" or phase == "Defeat" then
		if phaseTimeLeft <= 0 then
			enterLobby()
		end
		syncAccumulator += clampedDt
		if syncAccumulator >= 0.5 then
			syncAccumulator = 0
			syncAllPlayers()
		end
		return
	end

	local isNight = phase == "Night"

	-- 1. Step Frost Wisps (Night 4+) & Hearth Fire
	local wispDrain = WispService.Step(clampedDt, nightNumber, isNight)
	hearthFire = SurvivalMath.StepHearthFire({
		CurrentFire = hearthFire,
		MaxFire = Config.MaxHearthFire,
		DeltaTime = clampedDt,
		NightNumber = nightNumber,
		IsNight = isNight,
		BaseDrainDay = Config.BaseHearthDrainDay,
		BaseDrainNight = Config.BaseHearthDrainNight,
		DrainPerNightScale = Config.HearthDrainPerNightScale,
		ExtraDrainPerSec = wispDrain,
	})
	updateHearthVisuals()

	-- If hearth goes dark during the day, the Stalker awakens early
	if not isNight and hearthFire < Config.MinHearthFireForSafeRepel then
		StalkerService.SetActive(true, world.WorldFolder)
	end

	-- 2. Step each player's safe-zone status, risk-ring cold & body warmth
	local totalPlayers = 0
	local downedPlayers = 0

	for player, record in playerRecords do
		totalPlayers += 1
		local hrp, zoneColdMult = updateSafeZone(player, record)

		if not record.IsDowned then
			local perks = perksFor(player)
			record.Warmth = SurvivalMath.StepPlayerWarmth({
				CurrentWarmth = record.Warmth,
				MaxWarmth = Config.MaxWarmth,
				DeltaTime = clampedDt,
				InSafeZone = record.InSafeZone,
				HearthFire = hearthFire,
				MinHearthForWarmth = Config.MinHearthFireForSafeRepel,
				IsNight = isNight,
				LanternOn = record.LanternOn,
				RecoveryPerSec = Config.WarmthRecoveryPerSec,
				DayDrainPerSec = Config.WarmthDrainDayPerSec,
				NightDrainPerSec = Config.WarmthDrainNightPerSec,
				LanternDrainMultiplier = perks.LanternDrain,
				ColdDrainMultiplier = perks.ColdDrain,
				ZoneColdMultiplier = zoneColdMult,
			})

			if record.Warmth <= 0 then
				setDownedState(player, record, true)
				fireVfx(player, "PlayerDowned", if hrp then hrp.Position else nil)
				fireToast(
					player,
					"FROZEN SOLID! Crawl to the lit Hearth — or let a teammate warm you up!"
				)
			end
		else
			-- Allow thawing if a downed player manages to reach a lit hearth
			if record.InSafeZone and hearthFire >= Config.MinHearthFireForSafeRepel then
				record.Warmth = math.min(Config.MaxWarmth, record.Warmth + 12 * clampedDt)
				if record.Warmth >= 35 then
					record.StalkerGraceUntil = os.clock() + Config.ReviveGraceSeconds
					setDownedState(player, record, false)
					fireVfx(player, "PlayerRevived", if hrp then hrp.Position else nil)
					fireToast(player, "Thawed out by the Hearth! Back in the fight!")
				end
			end
		end

		if record.IsDowned then
			downedPlayers += 1
		end
	end

	-- 3. Step Stalker AI
	local nowClock = os.clock()
	StalkerService.Step(clampedDt, {
		GetNightNumber = function()
			return nightNumber
		end,
		GetHearthFire = function()
			return hearthFire
		end,
		IsPlayerDowned = function(p: Player)
			local rec = playerRecords[p]
			return rec == nil or rec.IsDowned
		end,
		CanTargetPlayer = function(p: Player)
			local rec = playerRecords[p]
			return rec ~= nil and nowClock >= rec.StalkerGraceUntil
		end,
		OnPlayerStruck = function(p: Player)
			local rec = playerRecords[p]
			if not rec or rec.IsDowned then
				return
			end
			rec.Warmth = math.max(0, rec.Warmth - Config.StalkerWarmthHit)
			fireVfx(p, "PlayerDowned", nil)
			fireToast(p, "THE NUTCRACKER STRUCK YOU! Run back to the firelight!")
			if rec.Warmth <= 0 then
				setDownedState(p, rec, true)
			end
			syncPlayer(p)
		end,
		OnWarnPlayer = function(p: Player)
			fireVfx(p, "StalkerWarn", nil)
		end,
		OnRepelled = function()
			fireVfx(nil, "StalkerRepel", Config.HearthPosition)
		end,
	})

	-- 4. Check Defeat or Phase Transition
	if (totalPlayers > 0 and downedPlayers >= totalPlayers) or hearthFire <= 0 then
		recordExpeditionResult(false)
		phase = "Defeat"
		phaseDuration = Config.IntermissionSeconds
		phaseTimeLeft = Config.IntermissionSeconds
		StalkerService.SetActive(false, world.WorldFolder)
		WispService.Reset()
		updateHearthVisuals()
		fireVfx(nil, "Defeat", Config.HearthPosition)
		local reason = if hearthFire <= 0
			then "THE HEARTH WENT OUT! The North Pole froze over."
			else "EVERYONE FROZE! The blizzard claimed the outpost."
		fireToast(nil, `{reason} Regrouping at the Hearthside...`)
		refreshTally()
		syncAllPlayers()
		return
	end

	if phaseTimeLeft <= 0 then
		stepPhaseTransition()
		return
	end

	-- 5. Periodic lightweight state sync (~2.5 Hz)
	syncAccumulator += clampedDt
	if syncAccumulator >= 0.4 then
		syncAccumulator = 0
		syncAllPlayers()
	end
end

function SurvivalService.Init(options: HostOptions)
	hostOptions = options
	remotes = Net.Get()
	world = WorldBuilder.Build(not options.SharedWithHub)
	updateHearthVisuals()
end

function SurvivalService.Start()
	assert(world ~= nil and remotes ~= nil, "SurvivalService.Init must be called before Start")

	GatheringService.Start(world.NodesFolder, handleHarvestAttempt)
	WispService.Start(world.WorldFolder, {
		CanBanish = function(player: Player)
			local rec = playerRecords[player]
			return phase == "Night" and rec ~= nil and not rec.IsDowned
		end,
		OnBanished = function(player: Player, position: Vector3)
			hearthFire = SurvivalMath.Clamp(
				hearthFire + Config.WispBanishFireRestore,
				0,
				Config.MaxHearthFire
			)
			DataService.AddBells(player, Config.WispBanishBellReward)
			updateHearthVisuals()
			if world then
				world.HearthEmbers:Emit(14)
			end
			fireVfx(nil, "WispBanished", position)
			fireToast(
				nil,
				`{player.DisplayName} banished a Frost Wisp! (+{Config.WispBanishFireRestore}% Fire, +{Config.WispBanishBellReward} Bells)`
			)
			syncAllPlayers()
		end,
	})
	world.FeedPrompt.Triggered:Connect(handleFeedHearth)

	LobbyService.Start(world.Hearthside, {
		GetScouts = function()
			local scouts = {}
			for scout in playerRecords do
				table.insert(scouts, scout)
			end
			return scouts
		end,
		OnReturnRequested = function(player: Player)
			if hostOptions then
				hostOptions.OnReturnToHub(player)
			end
		end,
		CanRingIn = function(player: Player)
			local record = playerRecords[player]
			return phase == "Lobby" and record ~= nil and not record.IsDowned
		end,
		OnReadyChanged = function(
			player: Player,
			isReady: boolean,
			readyCount: number,
			scoutCount: number
		)
			if isReady then
				fireVfx(player, "ScoutReady", Config.DepartureBellPosition)
				fireToast(
					nil,
					`{player.DisplayName} rang the Departure Bell ({readyCount}/{scoutCount} ready)`
				)
			else
				fireToast(player, "You stood down. Ring the bell again when you're ready.")
			end
			refreshTally()
			syncAllPlayers()
		end,
		OnCountdownStarted = function(seconds: number, allReady: boolean)
			-- A partial muster's fuse is already shown on the HUD + Tally board; only announce
			-- the short all-ready fuse so "<Scout> rang the Departure Bell" isn't overwritten.
			if allReady then
				fireToast(nil, `All scouts ready! Setting out in {seconds}s...`)
			end
		end,
		OnCountdownCancelled = function()
			fireToast(nil, "Departure called off. The bell waits for a scout.")
		end,
		OnDepart = startNewRun,
	})

	remotes.ToggleLantern.OnServerEvent:Connect(function(player: Player)
		local record = playerRecords[player]
		if not record or record.IsDowned then
			return
		end
		local now = os.clock()
		if now - record.LastLanternToggle < Config.LanternToggleCooldown then
			return
		end
		record.LastLanternToggle = now
		record.LanternOn = not record.LanternOn
		applyLanternVisuals(record)
		syncPlayer(player)
	end)

	-- Skip the end-of-run banner and regroup at the Hearthside (rate-limited server-wide)
	local lastRestartRequest = 0
	remotes.RequestRestart.OnServerEvent:Connect(function(player: Player)
		local now = os.clock()
		if not playerRecords[player] or now - lastRestartRequest < 2 then
			return
		end
		if phase == "Victory" or phase == "Defeat" then
			lastRestartRequest = now
			enterLobby()
		end
	end)

	enterLobby()

	-- Enrollment is driven by the server role (see init.server.luau); always release leavers
	Players.PlayerRemoving:Connect(SurvivalService.Release)

	-- Late-wiring clients re-request their initial expedition state (rate-limited)
	local lastReady: { [Player]: number } = {}
	remotes.ClientReady.OnServerEvent:Connect(function(player: Player)
		local now = os.clock()
		if not playerRecords[player] or now - (lastReady[player] or 0) < 2 or not remotes then
			return
		end
		lastReady[player] = now
		remotes.ContextSync:FireClient(player, "Expedition")
		DataService.PushSnapshot(player)
		syncPlayer(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastReady[player] = nil
	end)

	-- Profiles can finish loading after a scout arrives (or change mid-run): refresh the carried
	-- lantern's colour/range from the equipped style + Enchanted Lantern tier, seed Tally best, then re-sync.
	DataService.OnChanged(function(player: Player)
		local record = playerRecords[player]
		if not record then
			return
		end
		local saved = DataService.GetData(player)
		if saved and saved.BestNight > bestExpeditionNights then
			bestExpeditionNights = saved.BestNight
			refreshTally()
		end
		local perks = perksFor(player)
		for _, light in record.LanternLights do
			if light:IsA("PointLight") then
				light.Color = perks.LanternColor
				light.Range = 22 * perks.LanternRange
			elseif light:IsA("SpotLight") then
				light.Color = perks.LanternColor:Lerp(Color3.new(1, 1, 1), 0.2)
				light.Range = math.min(60, 46 * perks.LanternRange)
			end
		end
		syncPlayer(player)
	end)

	RunService.Heartbeat:Connect(onHeartbeat)
end

return SurvivalService
