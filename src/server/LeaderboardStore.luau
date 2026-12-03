--!strict
-- Global "Most Nights Survived" board (Hall of Lanterns) backed by an OrderedDataStore.
-- Every call is pcall-guarded: Studio without API access, throttling, or outages must never
-- break gameplay — the board simply shows a quiet placeholder.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Types = require(Shared:WaitForChild("Types"))

local LeaderboardStore = {}

local orderedStore: OrderedDataStore? = nil
local nameCache: { [number]: string } = {}

local function getStore(): OrderedDataStore?
	if orderedStore then
		return orderedStore
	end
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(Config.LeaderboardStoreName)
	end)
	if ok then
		orderedStore = result
	end
	return orderedStore
end

local function nameFor(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local resolved = if ok and typeof(name) == "string" then name else "Unknown Scout"
	nameCache[userId] = resolved
	return resolved
end

-- Called when a scout sets a new personal best (fire-and-forget).
function LeaderboardStore.Submit(userId: number, bestNight: number)
	task.spawn(function()
		local store = getStore()
		if not store or userId <= 0 then
			return
		end
		local value = math.clamp(math.floor(bestNight), 0, Config.MaxNights)
		pcall(function()
			store:UpdateAsync(tostring(userId), function(previous: any): any
				if previous and previous >= value then
					return nil -- keep the existing (higher) record
				end
				return value
			end)
		end)
	end)
end

-- Yields. Returns nil when the store is unavailable (e.g. Studio without API access).
function LeaderboardStore.FetchTop(): { Types.LeaderboardEntry }?
	local store = getStore()
	if not store then
		return nil
	end
	local ok, pages = pcall(function()
		return store:GetSortedAsync(false, Config.LeaderboardSize)
	end)
	if not ok or not pages then
		return nil
	end
	local entries: { Types.LeaderboardEntry } = {}
	local pageOk, page = pcall(function()
		return pages:GetCurrentPage()
	end)
	if not pageOk then
		return nil
	end
	for rank, row in page do
		local userId = tonumber(row.key)
		local value = tonumber(row.value)
		if userId and value then
			table.insert(entries, {
				Rank = rank,
				Name = nameFor(userId),
				BestNight = math.clamp(math.floor(value), 0, Config.MaxNights),
			})
		end
	end
	return entries
end

return LeaderboardStore
