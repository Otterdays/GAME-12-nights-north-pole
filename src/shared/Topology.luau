--!strict
-- Pure server-topology rules. One published place plays two roles:
--   * Public (and player-owned private) servers are the Workshop Square hub.
--   * Reserved servers (created by a departing Sled Dock) run a single Outpost expedition.
-- In Studio, TeleportService is unavailable, so the hub also hosts a local Outpost.

local Topology = {}

export type ServerMode = "Hub" | "Expedition"

function Topology.ResolveServerMode(
	privateServerId: string,
	privateServerOwnerId: number,
	isStudio: boolean
): (ServerMode, boolean)
	local isReserved = privateServerId ~= "" and privateServerOwnerId == 0
	if isReserved then
		return "Expedition", false
	end
	return "Hub", isStudio
end

-- TeleportData travels through the client, so treat it as a hint: integer in [1, maxParty].
function Topology.ParsePartySize(teleportData: unknown, maxParty: number): number?
	if typeof(teleportData) ~= "table" then
		return nil
	end
	local size = (teleportData :: { [string]: unknown }).PartySize
	if typeof(size) ~= "number" or size ~= size or size ~= math.floor(size) then
		return nil
	end
	if size < 1 or size > maxParty then
		return nil
	end
	return size
end

return Topology
