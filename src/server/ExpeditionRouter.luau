--!strict
-- Moves scouts between Workshop Square and an Outpost expedition.
--   * Live game: a departing Sled Dock teleports its party into a fresh RESERVED server of this
--     same place (which boots as an expedition); the Return Sled teleports back to a public hub.
--   * Studio (no TeleportService): the hub also hosts a local Outpost, so the party is enrolled
--     into the in-server SurvivalService and physically moved there instead.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

export type LocalOutpost = {
	IsIdle: () -> boolean,
	Enroll: (player: Player, autoReady: boolean) -> (),
	Release: (player: Player) -> (),
	SetExpectedScouts: (count: number) -> (),
}

local ExpeditionRouter = {}

local localOutpost: LocalOutpost? = nil
local hubArrival: ((player: Player) -> ())? = nil
local remotes: Net.RemotesTable? = nil

local function toast(players: { Player }, message: string)
	if not remotes then
		return
	end
	for _, player in players do
		if player.Parent == Players then
			remotes.Toast:FireClient(player, message)
		end
	end
end

local function presentOnly(players: { Player }): { Player }
	local present = {}
	for _, player in players do
		if player.Parent == Players then
			table.insert(present, player)
		end
	end
	return present
end

-- Teleports yield and can fail transiently: retry with a short backoff.
-- `accessCode` = reserved expedition server; nil = any public Workshop Square server.
local function teleportWithRetry(
	players: { Player },
	accessCode: string?,
	partySize: number
): boolean
	for attempt = 1, Config.TeleportRetries do
		local present = presentOnly(players)
		if #present == 0 then
			return false
		end
		local ok, err = pcall(function()
			if accessCode then
				TeleportService:TeleportToPrivateServer(
					game.PlaceId,
					accessCode,
					present,
					nil,
					{ PartySize = partySize, Version = 1 }
				)
			else
				TeleportService:TeleportAsync(game.PlaceId, present)
			end
		end)
		if ok then
			return true
		end
		warn(`[ExpeditionRouter] Teleport attempt {attempt} failed: {err}`)
		task.wait(attempt * 1.5)
	end
	return false
end

-- `outpost` is non-nil only when this hub server also hosts a local Outpost (Studio).
-- `onHubArrival` places a returning scout back in Workshop Square.
function ExpeditionRouter.Start(outpost: LocalOutpost?, onHubArrival: (player: Player) -> ())
	remotes = Net.Get()
	localOutpost = outpost
	hubArrival = onHubArrival

	TeleportService.TeleportInitFailed:Connect(function(player: Player, result, message)
		warn(`[ExpeditionRouter] TeleportInitFailed for {player.Name}: {result} {message}`)
		toast({ player }, "The sled couldn't break through the storm. Try boarding again.")
	end)
end

function ExpeditionRouter.CanDepart(): boolean
	if localOutpost then
		return localOutpost.IsIdle()
	end
	return true
end

function ExpeditionRouter.IsLocal(): boolean
	return localOutpost ~= nil
end

-- Yields. Returns true if the party left Workshop Square.
function ExpeditionRouter.Depart(party: { Player }): boolean
	if #party == 0 then
		return false
	end

	if localOutpost then
		if not localOutpost.IsIdle() then
			toast(party, "The Outpost is already holding an expedition. Wait for it to return.")
			return false
		end
		localOutpost.SetExpectedScouts(#party)
		for _, player in party do
			if player.Parent == Players then
				localOutpost.Enroll(player, true)
			end
		end
		return true
	end

	-- Reserve a fresh server of this same place; it boots as an expedition (see Topology)
	local reserved, accessCode = pcall(function()
		return (TeleportService:ReserveServer(game.PlaceId))
	end)
	if
		reserved
		and typeof(accessCode) == "string"
		and teleportWithRetry(party, accessCode, #party)
	then
		return true
	end
	toast(party, "The sled couldn't break through the storm. Try boarding again.")
	return false
end

-- Return Sled: ride from the Outpost back to Workshop Square.
function ExpeditionRouter.ReturnToHub(player: Player)
	if localOutpost then
		localOutpost.Release(player)
		if hubArrival then
			hubArrival(player)
		end
		return
	end
	task.spawn(function()
		if not teleportWithRetry({ player }, nil, 1) then
			toast({ player }, "The Return Sled is snowed in. Try again in a moment.")
		end
	end)
end

return ExpeditionRouter
