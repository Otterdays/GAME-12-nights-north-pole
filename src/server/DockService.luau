--!strict
-- Sled Dock boarding queues in Workshop Square. Standing on a dock's glowing pad = boarding;
-- stepping off = leaving the queue (no buttons, works on touch/gamepad/keyboard alike).
-- The fuse reuses the Hearthside rules: anyone aboard -> 15s, sled full -> 5s, empty -> cancel.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local LobbyMath = require(Shared:WaitForChild("LobbyMath"))
local Net = require(Shared:WaitForChild("Net"))
local Types = require(Shared:WaitForChild("Types"))

local HubBuilder = require(script.Parent.HubBuilder)

export type DockCallbacks = {
	IsEligible: (player: Player) -> boolean,
	CanDepart: () -> boolean,
	Depart: (party: { Player }) -> boolean, -- yields
}

type DockState = {
	Refs: HubBuilder.DockRefs,
	EnteredAt: { [Player]: number },
	Party: { Player },
	Overflow: { [Player]: boolean },
	Countdown: number?,
	Departing: boolean,
	CooldownUntil: number,
	Busy: boolean,
}

local TICK = 0.1

local DockService = {}

local docks: { DockState } = {}
local callbacks: DockCallbacks? = nil
local remotes: Net.RemotesTable? = nil
local accumulator = 0
local lastHubSync: { [Player]: string } = {}
local connections: { RBXScriptConnection } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if hrp and hrp:IsA("BasePart") then hrp else nil
end

local function isOnPad(dock: DockState, position: Vector3): boolean
	local center = dock.Refs.Center
	local flat = Vector3.new(position.X - center.X, 0, position.Z - center.Z).Magnitude
	local dy = position.Y - center.Y
	return flat <= Config.DockRadius and dy > -2 and dy < 10
end

local function updateVisuals(dock: DockState)
	local refs = dock.Refs
	local capacity = refs.Definition.Capacity
	local aboard = #dock.Party
	-- Portal charge: 0 idle -> 1 at the moment of departure
	local charge = 0
	if dock.Departing then
		charge = 1
	elseif dock.Countdown then
		charge = 0.35 + 0.65 * (1 - math.clamp(dock.Countdown / Config.DockFuseSeconds, 0, 1))
	end
	refs.GlowRing.Transparency = 0.76 - charge * 0.56
	refs.Curtain.Transparency = 0.76 - charge * 0.36
	refs.CurtainLight.Brightness = 0.5 + charge * 2.3
	refs.Motes.Rate = 4 + charge * 26

	refs.CountLabel.Text = if capacity == 1
		then (if aboard > 0 then "1 SCOUT ABOARD" else "ONE SCOUT")
		else `{aboard} / {capacity} SCOUTS`
	refs.StatusLabel.Text = if dock.Departing
		then "SETTING OUT!"
		elseif dock.Busy then "OUTPOST BUSY"
		elseif os.clock() < dock.CooldownUntil then "SLED RETURNING..."
		elseif dock.Countdown then `SETS OUT IN {math.max(0, math.ceil(dock.Countdown))}s`
		else "STEP ON TO BOARD"
end

local function depart(dock: DockState)
	if not callbacks then
		return
	end
	local party = table.clone(dock.Party)
	dock.Departing = true
	dock.Countdown = nil
	dock.Refs.Motes:Emit(40)
	updateVisuals(dock)
	task.spawn(function()
		local ok = callbacks.Depart(party)
		if not ok then
			warn(
				`[DockService] {dock.Refs.Definition.Id} departure failed; party stays in the Square`
			)
		end
		dock.Departing = false
		dock.CooldownUntil = os.clock() + Config.DockCooldownSeconds
		table.clear(dock.EnteredAt)
		table.clear(dock.Party)
		table.clear(dock.Overflow)
		updateVisuals(dock)
	end)
end

local function stepDock(dock: DockState, dt: number, now: number)
	if not callbacks then
		return
	end
	if dock.Departing then
		-- Party stays intact while the sled is leaving (teleport may still be yielding)
		updateVisuals(dock)
		return
	end
	if now < dock.CooldownUntil then
		table.clear(dock.Party)
		table.clear(dock.Overflow)
		updateVisuals(dock)
		return
	end

	-- Track who is standing on the pad and when they stepped on
	local present: { [Player]: boolean } = {}
	for _, player in Players:GetPlayers() do
		local hrp = rootOf(player)
		if hrp and callbacks.IsEligible(player) and isOnPad(dock, hrp.Position) then
			present[player] = true
			if dock.EnteredAt[player] == nil then
				dock.EnteredAt[player] = now
			end
		end
	end
	local candidates: { LobbyMath.DockCandidate<Player> } = {}
	for player, enteredAt in dock.EnteredAt do
		if present[player] then
			table.insert(candidates, { Key = player, EnteredAt = enteredAt })
		else
			dock.EnteredAt[player] = nil
		end
	end

	local capacity = dock.Refs.Definition.Capacity
	dock.Party = LobbyMath.SelectDockParty(candidates, capacity)
	table.clear(dock.Overflow)
	local boarded: { [Player]: boolean } = {}
	for _, player in dock.Party do
		boarded[player] = true
	end
	for player in present do
		if not boarded[player] then
			dock.Overflow[player] = true
		end
	end

	dock.Busy = #dock.Party > 0 and not callbacks.CanDepart()
	local target = if dock.Busy
		then nil
		else LobbyMath.ComputeDepartureTarget(
			#dock.Party,
			capacity,
			Config.DockFullFuseSeconds,
			Config.DockFuseSeconds
		)
	dock.Countdown = LobbyMath.StepCountdown(dock.Countdown, target, dt)
	updateVisuals(dock)

	if dock.Countdown and dock.Countdown <= 0 then
		depart(dock)
	end
end

local function hubSnapshotFor(player: Player): Types.HubSnapshot
	for _, dock in docks do
		local onThisDock = dock.Overflow[player] == true
		for _, member in dock.Party do
			if member == player then
				onThisDock = true
			end
		end
		if onThisDock then
			return {
				DockName = dock.Refs.Definition.DisplayName,
				Occupants = #dock.Party,
				Capacity = dock.Refs.Definition.Capacity,
				TimeLeft = if dock.Countdown then math.max(0, math.ceil(dock.Countdown)) else 0,
				Departing = dock.Departing,
				DockFull = dock.Overflow[player] == true,
				OutpostBusy = dock.Busy,
			}
		end
	end
	return {
		DockName = nil,
		Occupants = 0,
		Capacity = 0,
		TimeLeft = 0,
		Departing = false,
		DockFull = false,
		OutpostBusy = false,
	}
end

local function syncHub()
	if not remotes or not callbacks then
		return
	end
	for _, player in Players:GetPlayers() do
		if not callbacks.IsEligible(player) then
			continue
		end
		local snap = hubSnapshotFor(player)
		local key =
			`{snap.DockName}|{snap.Occupants}|{snap.TimeLeft}|{snap.Departing}|{snap.DockFull}|{snap.OutpostBusy}`
		if lastHubSync[player] ~= key then
			lastHubSync[player] = key
			remotes.HubSync:FireClient(player, snap)
		end
	end
end

function DockService.Start(refs: { HubBuilder.DockRefs }, dockCallbacks: DockCallbacks)
	remotes = Net.Get()
	callbacks = dockCallbacks
	for _, dockRefs in refs do
		local state: DockState = {
			Refs = dockRefs,
			EnteredAt = {},
			Party = {},
			Overflow = {},
			Countdown = nil,
			Departing = false,
			CooldownUntil = 0,
			Busy = false,
		}
		table.insert(docks, state)
		updateVisuals(state)
	end

	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			accumulator += math.min(dt, 0.25)
			if accumulator < TICK then
				return
			end
			local step = accumulator
			accumulator = 0
			local now = os.clock()
			for _, dock in docks do
				stepDock(dock, step, now)
			end
			syncHub()
		end)
	)
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			lastHubSync[player] = nil
			for _, dock in docks do
				dock.EnteredAt[player] = nil
				dock.Overflow[player] = nil
			end
		end)
	)
end

function DockService.Cleanup()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	table.clear(docks)
	table.clear(lastHubSync)
end

-- Force a fresh HubSync (e.g. after returning from a local expedition).
function DockService.Resync(player: Player)
	lastHubSync[player] = nil
end

return DockService
