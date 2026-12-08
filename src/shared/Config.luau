--!strict

local Types = require(script.Parent.Types)

local Config = {
	GameTitle = "12 Nights At The North Pole",
	GameVersion = "0.2.0-workshop-square",

	-- Core 12-night progression
	MaxNights = 12,
	DayDurationSeconds = 75,
	NightDurationSeconds = 55,
	IntermissionSeconds = 8,

	-- Hearthside (Lobby) muster: scouts gather at the Hearth and ring the Departure Bell
	LobbyAllReadyCountdown = 5, -- every scout rang in: depart almost immediately
	LobbySomeReadyCountdown = 30, -- at least one rang in: AFK scouts never stall the lobby
	LobbyReadyCooldown = 0.6,
	DepartureBellPosition = Vector3.new(0, 10.6, -14), -- bell pivot, framing the north trail exit
	ExpeditionTallyPosition = Vector3.new(-8, 1, -11.5), -- freestanding Night Tally board

	-- World layout (centered on the Outpost Hearth at origin)
	HearthPosition = Vector3.new(0, 3, 0),
	SafeZoneRadius = 24,
	ForestInnerRadius = 34,
	ForestOuterRadius = 155,
	MapHalfSize = 185,
	TreeCount = 72,
	ResourceNodeCount = 26,

	-- Hearth fire tuning
	MaxHearthFire = 100,
	StartingHearthFire = 85,
	BaseHearthDrainDay = 0.45,
	BaseHearthDrainNight = 1.15,
	HearthDrainPerNightScale = 0.08,
	HearthFuelRestorePerUnit = 11,
	MinHearthFireForSafeRepel = 15,

	-- Player warmth & carry tuning
	MaxWarmth = 100,
	StartingWarmth = 100,
	MaxCarryFuel = 5,
	WarmthRecoveryPerSec = 14,
	WarmthDrainDayPerSec = 1.8,
	WarmthDrainNightPerSec = 4.6,
	LanternWarmthDrainMultiplier = 0.62,
	MaxInteractDistance = 12,
	LanternToggleCooldown = 0.35,

	-- Stalker (Corrupted Nutcracker) tuning
	StalkerSpawnRadius = 74,
	StalkerBaseSpeed = 14.5,
	StalkerSpeedPerNight = 0.55,
	StalkerAttackDistance = 5.8,
	StalkerAttackCooldown = 3.0,
	StalkerWarmthHit = 45,
	StalkerWarnDistance = 42,
	StalkerWindupDistance = 13.5,
	StalkerWindupDuration = 0.45,
	StalkerLungeDuration = 0.35,
	StalkerRecoilDuration = 1.0,

	-- Co-op teammate revive ("Warm Up Friend")
	ReviveHoldDuration = 2.5,
	ReviveDistance = 10,
	ReviveWarmthRestore = 50,
	ReviveBellReward = 15,
	ReviveGraceSeconds = 3.5,
	ReviveCooldown = 1.0,

	-- Dawn survival bonus Bells (rewards pushing deeper even before Night 12)
	NightBonusBaseBells = 15,
	NightBonusPerNightBells = 5,
	VictoryBonusBells = 250,

	-- Concentric Risk-Reward Rings (Story Bible §3)
	LanternTrailOuterRadius = 45,
	WhisperingPinesOuterRadius = 88,
	CoalHollowsOuterRadius = 125,
	CoalHollowsColdMultiplier = 1.2,
	WreckageRimColdMultiplier = 1.38,

	-- Night 4+ Frost Wisps (drift toward Hearth to siphon fire unless banished)
	WispStartNight = 4,
	WispSpawnRadius = 64,
	WispDrainRadius = 26,
	WispMoveSpeed = 7.5,
	WispDrainPerSec = 0.55,
	WispBanishHoldDuration = 0.45,
	WispBanishBellReward = 18,
	WispBanishFireRestore = 6,
	WispRespawnSeconds = 18,

	-- Night 12 Sky-Beacon Finale threshold
	BeaconMinHearthFire = 50,

	-- Workshop Square (hub): every scout spawns here; Sled Docks carry parties out to an Outpost.
	-- Public servers are hubs; expeditions run in reserved servers of this same place.
	HubOrigin = Vector3.new(0, 0, 1400), -- far from the Outpost so Studio can host both
	HubHalfSize = 150,
	HubPlazaRadius = 46,
	MaxPartySize = 6,
	DockRadius = 7,
	DockFuseSeconds = 15, -- someone stepped on: the sled leaves in 15s
	DockFullFuseSeconds = 5, -- sled is full: leave almost immediately
	DockCooldownSeconds = 4,
	TeleportRetries = 3,
	ShopInteractDistance = 14,
	PurchaseCooldown = 0.3,
	LeaderboardSize = 10,
	LeaderboardRefreshSeconds = 120,
	ProfileStoreName = "NorthPoleScouts_v1",
	LeaderboardStoreName = "NorthPoleBestNight_v1",

	Docks = {
		{ Id = "LoneSled", DisplayName = "LONE SLED", Capacity = 1, Angle = -36 },
		{ Id = "DockI", DisplayName = "SLED DOCK I", Capacity = 6, Angle = -12 },
		{ Id = "DockII", DisplayName = "SLED DOCK II", Capacity = 6, Angle = 12 },
		{ Id = "DockIII", DisplayName = "SLED DOCK III", Capacity = 6, Angle = 36 },
	} :: { Types.DockDefinition },

	-- Tinker's Workbench: permanent, fair upgrades (deliberately weaker than the paid Classes)
	Upgrades = {
		Sack = {
			Kind = "Sack",
			DisplayName = "Bigger Fuel Sack",
			Description = "+1 Fuel carried per tier",
			Costs = { 200, 450, 900 },
			Order = 1,
		},
		Coat = {
			Kind = "Coat",
			DisplayName = "Fur-Lined Coat",
			Description = "-10% cold drain per tier",
			Costs = { 250, 550, 1000 },
			Order = 2,
		},
		Lantern = {
			Kind = "Lantern",
			DisplayName = "Enchanted Lantern",
			Description = "Wider beam, stronger cold ward",
			Costs = { 250, 550, 1000 },
			Order = 3,
		},
	} :: {
		Sack: Types.UpgradeDefinition,
		Coat: Types.UpgradeDefinition,
		Lantern: Types.UpgradeDefinition,
	},
	UpgradeMaxTier = 3,
	CoatDrainReductionPerTier = 0.10,
	LanternDrainReductionPerTier = 0.04,
	LanternRangeBonusPerTier = 0.08,

	-- Lantern Maker: cosmetic glows. Warm tones ONLY (Art Bible: warm = safety/guidance).
	LanternStyles = {
		Hearth = {
			Id = "Hearth",
			DisplayName = "Hearth Amber",
			Cost = 0,
			Color = Color3.fromRGB(255, 190, 102),
			Order = 1,
		},
		Beeswax = {
			Id = "Beeswax",
			DisplayName = "Beeswax Gold",
			Cost = 300,
			Color = Color3.fromRGB(255, 214, 120),
			Order = 2,
		},
		Moonlit = {
			Id = "Moonlit",
			DisplayName = "Moonlit Cream",
			Cost = 600,
			Color = Color3.fromRGB(255, 238, 210),
			Order = 3,
		},
		Cinder = {
			Id = "Cinder",
			DisplayName = "Cinder Orange",
			Cost = 1200,
			Color = Color3.fromRGB(255, 148, 38),
			Order = 4,
		},
	} :: { [string]: Types.LanternStyleDefinition },
	DefaultLanternStyle = "Hearth",

	-- Audio direction (4 SoundGroups in AudioController). Paste Roblox rbxassetid:// IDs here
	-- once uploaded to Creator Store; empty strings stay silently disabled with zero Studio errors.
	Audio = {
		Ids = {
			WindLoop = "",
			HearthCrackleLoop = "",
			TwilightMusic = "",
			BlizzardMusic = "",
			LootChime = "",
			HearthWhoosh = "",
			LanternClick = "",
			BellToll = "",
			StalkerChime = "",
			StalkerRepelHiss = "",
			FrostShatter = "",
			VictorySwell = "",
			UiClick = "",
		},
		FireRollOffMin = 12,
		FireRollOffMax = 42,
	},

	-- Resource nodes (closer = small pine logs, deeper = coal & fallen presents)
	Resources = {
		PineLog = {
			Kind = "PineLog",
			DisplayName = "Frozen Pine Log",
			FuelValue = 1,
			BellReward = 6,
			CarryWeight = 1,
			HoldDuration = 0.6,
			RespawnSeconds = 26,
			MinRadius = 36,
			MaxRadius = 95,
			Color = Color3.fromRGB(109, 76, 65),
		},
		CoalBundle = {
			Kind = "CoalBundle",
			DisplayName = "Enchanted Coal",
			FuelValue = 2,
			BellReward = 14,
			CarryWeight = 2,
			HoldDuration = 1.0,
			RespawnSeconds = 40,
			MinRadius = 68,
			MaxRadius = 135,
			Color = Color3.fromRGB(48, 52, 66),
		},
		FallenPresent = {
			Kind = "FallenPresent",
			DisplayName = "Fallen Present",
			FuelValue = 3,
			BellReward = 28,
			CarryWeight = 2,
			HoldDuration = 1.2,
			RespawnSeconds = 55,
			MinRadius = 95,
			MaxRadius = 150,
			Color = Color3.fromRGB(220, 47, 62),
		},
	} :: {
		PineLog: Types.ResourceDefinition,
		CoalBundle: Types.ResourceDefinition,
		FallenPresent: Types.ResourceDefinition,
	},
}

return table.freeze(Config)
