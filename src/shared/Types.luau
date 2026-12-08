--!strict

export type RoundPhase = "Lobby" | "Day" | "Night" | "Victory" | "Defeat"

export type ResourceKind = "PineLog" | "CoalBundle" | "FallenPresent"

export type WorldSnapshot = {
	NightNumber: number,
	MaxNights: number,
	Phase: RoundPhase,
	PhaseTimeLeft: number,
	PhaseDuration: number,
	HearthFire: number,
	MaxHearthFire: number,
	StalkerActive: boolean,
	StalkerDistance: number?,
	-- Escalation & co-op awareness
	DownedCount: number,
	ActiveWisps: number,
	WispsDraining: number,
	BeaconCharge: number, -- 0..1 during Night 12 finale & Victory
	-- Hearthside (Lobby) muster state; ReadyCount/ScoutCount are 0 outside the Lobby phase
	ReadyCount: number,
	ScoutCount: number,
	DepartureCountdownActive: boolean,
}

export type PlayerSnapshot = {
	Warmth: number,
	MaxWarmth: number,
	CarryFuel: number,
	MaxCarryFuel: number,
	Bells: number,
	LanternOn: boolean,
	InSafeZone: boolean,
	IsDowned: boolean,
	IsReady: boolean,
	ZoneName: string,
}

-- Which space the local player is in: the Workshop Square hub or an Outpost expedition
export type PlayContext = "Hub" | "Expedition"

export type UpgradeKind = "Sack" | "Coat" | "Lantern"

export type UpgradeLevels = {
	Sack: number,
	Coat: number,
	Lantern: number,
}

-- Owner-only persistent profile view (sent via ProfileSync)
export type ProfileSnapshot = {
	Loaded: boolean,
	Bells: number,
	BestNight: number,
	NightsSurvivedTotal: number,
	Expeditions: number,
	Upgrades: UpgradeLevels,
	OwnedLanterns: { [string]: boolean },
	EquippedLantern: string,
}

-- Owner-only hub view: the Sled Dock the player is standing on, if any (sent via HubSync)
export type HubSnapshot = {
	DockName: string?,
	Occupants: number,
	Capacity: number,
	TimeLeft: number,
	Departing: boolean,
	DockFull: boolean,
	OutpostBusy: boolean,
}

export type ShopId = "Workbench" | "LanternMaker"

export type DockDefinition = {
	Id: string,
	DisplayName: string,
	Capacity: number,
	Angle: number, -- degrees around the plaza, 0 = due east
}

export type UpgradeDefinition = {
	Kind: UpgradeKind,
	DisplayName: string,
	Description: string,
	Costs: { number },
	Order: number,
}

export type LanternStyleDefinition = {
	Id: string,
	DisplayName: string,
	Cost: number,
	Color: Color3,
	Order: number,
}

export type LeaderboardEntry = {
	Rank: number,
	Name: string,
	BestNight: number,
}

export type SyncPayload = {
	World: WorldSnapshot,
	Player: PlayerSnapshot,
}

export type VfxCueKind =
	"HearthFed"
	| "LootCollected"
	| "StalkerWarn"
	| "StalkerRepel"
	| "PlayerDowned"
	| "PlayerRevived"
	| "WispBanished"
	| "NightStarted"
	| "DayStarted"
	| "Victory"
	| "Defeat"
	| "ScoutReady"

export type ResourceDefinition = {
	Kind: ResourceKind,
	DisplayName: string,
	FuelValue: number,
	BellReward: number,
	CarryWeight: number,
	HoldDuration: number,
	RespawnSeconds: number,
	MinRadius: number,
	MaxRadius: number,
	Color: Color3,
}

return {}
