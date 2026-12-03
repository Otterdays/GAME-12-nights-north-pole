--!strict
-- Persistent scout profiles via ProfileStore (session-locked, auto-saved, GDPR-tagged).
-- Bells, Workbench upgrades, Lantern Maker cosmetics, and expedition records live here so they
-- follow the player between Workshop Square hubs and Outpost expedition servers.
-- In Studio without API access, ProfileStore transparently runs in mock mode.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Types = require(Shared:WaitForChild("Types"))
local UpgradeMath = require(Shared:WaitForChild("UpgradeMath"))

local ProfileStore =
	require(ServerScriptService:WaitForChild("ServerPackages"):WaitForChild("ProfileStore"))

export type ScoutData = {
	SchemaVersion: number,
	Bells: number,
	BestNight: number,
	NightsSurvivedTotal: number,
	Expeditions: number,
	Upgrades: { SackLevel: number, CoatLevel: number, LanternLevel: number },
	EquippedClass: string,
	UnlockedClasses: { [string]: boolean },
	Cosmetics: { OwnedLanterns: { [string]: boolean }, EquippedLantern: string },
	ProcessedReceipts: { string },
}

local TEMPLATE: ScoutData = {
	SchemaVersion = 1,
	Bells = 0,
	BestNight = 0,
	NightsSurvivedTotal = 0,
	Expeditions = 0,
	Upgrades = { SackLevel = 0, CoatLevel = 0, LanternLevel = 0 },
	EquippedClass = "Scout",
	UnlockedClasses = { Scout = true },
	Cosmetics = { OwnedLanterns = { Hearth = true }, EquippedLantern = "Hearth" },
	ProcessedReceipts = {},
}

type LoadedProfile = {
	Data: ScoutData,
	EndSession: (self: any) -> (),
}

local DataService = {}

local store = ProfileStore.New(Config.ProfileStoreName, TEMPLATE)
local profiles: { [Player]: LoadedProfile } = {}
local loadWaiters: { [Player]: { thread } } = {}
local changedListeners: { (player: Player, data: ScoutData) -> () } = {}
local remotes: Net.RemotesTable? = nil

-- Repair anything a corrupted/old save could contain before gameplay trusts it.
local function sanitize(data: ScoutData)
	data.Bells = UpgradeMath.SanitizeBells(data.Bells)
	data.BestNight = math.clamp(UpgradeMath.SanitizeBells(data.BestNight), 0, Config.MaxNights)
	data.NightsSurvivedTotal = UpgradeMath.SanitizeBells(data.NightsSurvivedTotal)
	data.Expeditions = UpgradeMath.SanitizeBells(data.Expeditions)
	local maxTier = Config.UpgradeMaxTier
	data.Upgrades.SackLevel = UpgradeMath.SanitizeTier(data.Upgrades.SackLevel, maxTier)
	data.Upgrades.CoatLevel = UpgradeMath.SanitizeTier(data.Upgrades.CoatLevel, maxTier)
	data.Upgrades.LanternLevel = UpgradeMath.SanitizeTier(data.Upgrades.LanternLevel, maxTier)
	data.Cosmetics.OwnedLanterns[Config.DefaultLanternStyle] = true
	local equipped = data.Cosmetics.EquippedLantern
	if Config.LanternStyles[equipped] == nil or not data.Cosmetics.OwnedLanterns[equipped] then
		data.Cosmetics.EquippedLantern = Config.DefaultLanternStyle
	end
end

local function buildSnapshot(data: ScoutData?): Types.ProfileSnapshot
	if not data then
		return {
			Loaded = false,
			Bells = 0,
			BestNight = 0,
			NightsSurvivedTotal = 0,
			Expeditions = 0,
			Upgrades = { Sack = 0, Coat = 0, Lantern = 0 },
			OwnedLanterns = { [Config.DefaultLanternStyle] = true },
			EquippedLantern = Config.DefaultLanternStyle,
		}
	end
	return {
		Loaded = true,
		Bells = data.Bells,
		BestNight = data.BestNight,
		NightsSurvivedTotal = data.NightsSurvivedTotal,
		Expeditions = data.Expeditions,
		Upgrades = {
			Sack = data.Upgrades.SackLevel,
			Coat = data.Upgrades.CoatLevel,
			Lantern = data.Upgrades.LanternLevel,
		},
		OwnedLanterns = table.clone(data.Cosmetics.OwnedLanterns),
		EquippedLantern = data.Cosmetics.EquippedLantern,
	}
end

local function notifyChanged(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	if remotes then
		remotes.ProfileSync:FireClient(player, buildSnapshot(profile.Data))
	end
	for _, listener in changedListeners do
		task.spawn(listener, player, profile.Data)
	end
end

local function resumeWaiters(player: Player)
	local waiters = loadWaiters[player]
	loadWaiters[player] = nil
	if waiters then
		for _, waiter in waiters do
			task.spawn(waiter)
		end
	end
end

local function onPlayerAdded(player: Player)
	local profile = store:StartSessionAsync(`Scout_{player.UserId}`, {
		Cancel = function()
			return player.Parent ~= Players
		end,
	})

	if profile == nil then
		resumeWaiters(player)
		if player.Parent == Players then
			player:Kick("Your scout records couldn't load. Please rejoin in a moment.")
		end
		return
	end

	profile:AddUserId(player.UserId)
	profile:Reconcile()
	profile.OnSessionEnd:Connect(function()
		profiles[player] = nil
		if player.Parent == Players then
			player:Kick("Your scout records were opened on another server. Please rejoin.")
		end
	end)

	if player.Parent ~= Players then
		profile:EndSession()
		resumeWaiters(player)
		return
	end

	local loaded: LoadedProfile = {
		Data = profile.Data :: any,
		EndSession = function()
			profile:EndSession()
		end,
	}
	sanitize(loaded.Data)
	profiles[player] = loaded
	resumeWaiters(player)
	notifyChanged(player)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	profiles[player] = nil
	resumeWaiters(player)
	if profile then
		profile.EndSession()
	end
end

function DataService.Start()
	remotes = Net.Get()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
end

function DataService.GetData(player: Player): ScoutData?
	local profile = profiles[player]
	return if profile then profile.Data else nil
end

-- Yields until the profile is loaded (or the player leaves / load fails).
function DataService.WaitForData(player: Player): ScoutData?
	if profiles[player] then
		return profiles[player].Data
	end
	if player.Parent ~= Players then
		return nil
	end
	local waiters = loadWaiters[player] or {}
	loadWaiters[player] = waiters
	table.insert(waiters, coroutine.running())
	coroutine.yield()
	return DataService.GetData(player)
end

function DataService.OnChanged(listener: (player: Player, data: ScoutData) -> ())
	table.insert(changedListeners, listener)
end

function DataService.Snapshot(player: Player): Types.ProfileSnapshot
	return buildSnapshot(DataService.GetData(player))
end

function DataService.PushSnapshot(player: Player)
	if remotes then
		remotes.ProfileSync:FireClient(player, DataService.Snapshot(player))
	end
end

function DataService.GetBells(player: Player): number
	local data = DataService.GetData(player)
	return if data then data.Bells else 0
end

-- Server-only grant. Returns false if the profile isn't loaded or the amount is invalid.
function DataService.AddBells(player: Player, amount: number): boolean
	local data = DataService.GetData(player)
	if not data then
		return false
	end
	local newBells = UpgradeMath.AddBells(data.Bells, amount)
	if newBells == data.Bells then
		return false
	end
	data.Bells = newBells
	notifyChanged(player)
	return true
end

-- Apply an already-validated balance change + mutation atomically (no yields in between).
function DataService.Commit(player: Player, mutate: (data: ScoutData) -> ())
	local data = DataService.GetData(player)
	if not data then
		return
	end
	mutate(data)
	sanitize(data)
	notifyChanged(player)
end

-- Returns true if this expedition set a new personal best.
function DataService.RecordExpedition(player: Player, nightsSurvived: number): boolean
	local data = DataService.GetData(player)
	if not data then
		return false
	end
	local nights = math.clamp(math.floor(nightsSurvived), 0, Config.MaxNights)
	local improved = nights > data.BestNight
	data.Expeditions += 1
	data.NightsSurvivedTotal += nights
	if improved then
		data.BestNight = nights
	end
	notifyChanged(player)
	return improved
end

return DataService
