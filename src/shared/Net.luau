--!strict
-- Centralized RemoteEvent container (cleanly swappable to Blink/Zap in Slice 2).
-- Client -> Server events carry INTENT only; the server re-validates everything.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "NorthPoleRemotes"

export type RemotesTable = {
	-- Server -> Client
	StateSync: RemoteEvent, -- expedition world + player snapshot
	VfxCue: RemoteEvent,
	Toast: RemoteEvent,
	ContextSync: RemoteEvent, -- "Hub" | "Expedition"
	ProfileSync: RemoteEvent, -- owner-only persistent profile
	HubSync: RemoteEvent, -- owner-only Sled Dock status
	ShopOpen: RemoteEvent, -- server-validated stall prompt -> open shop UI
	-- Client -> Server
	ClientReady: RemoteEvent, -- client finished wiring handlers: re-push initial state
	ToggleLantern: RemoteEvent,
	RequestRestart: RemoteEvent,
	BuyUpgrade: RemoteEvent, -- (upgradeKind: string)
	BuyLantern: RemoteEvent, -- (styleId: string)
	EquipLantern: RemoteEvent, -- (styleId: string)
}

local REMOTE_NAMES = {
	"StateSync",
	"VfxCue",
	"Toast",
	"ContextSync",
	"ProfileSync",
	"HubSync",
	"ShopOpen",
	"ClientReady",
	"ToggleLantern",
	"RequestRestart",
	"BuyUpgrade",
	"BuyLantern",
	"EquipLantern",
}

local cachedRemotes: RemotesTable? = nil

local function resolveFolder(): Folder
	if RunService:IsServer() then
		local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
		if existing and existing:IsA("Folder") then
			return existing
		end
		local folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = ReplicatedStorage
		return folder
	end
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	assert(folder:IsA("Folder"), `Expected Folder '{FOLDER_NAME}'`)
	return folder
end

local function resolveEvent(folder: Folder, name: string): RemoteEvent
	if RunService:IsServer() then
		local existing = folder:FindFirstChild(name)
		if existing and existing:IsA("RemoteEvent") then
			return existing
		end
		local event = Instance.new("RemoteEvent")
		event.Name = name
		event.Parent = folder
		return event
	end
	local child = folder:WaitForChild(name)
	assert(child:IsA("RemoteEvent"), `Expected RemoteEvent '{name}'`)
	return child
end

local Net = {}

function Net.Get(): RemotesTable
	if cachedRemotes then
		return cachedRemotes
	end

	local folder = resolveFolder()
	local events: { [string]: RemoteEvent } = {}
	for _, name in REMOTE_NAMES do
		events[name] = resolveEvent(folder, name)
	end

	local remotes: RemotesTable = {
		StateSync = events.StateSync,
		VfxCue = events.VfxCue,
		Toast = events.Toast,
		ContextSync = events.ContextSync,
		ProfileSync = events.ProfileSync,
		HubSync = events.HubSync,
		ShopOpen = events.ShopOpen,
		ClientReady = events.ClientReady,
		ToggleLantern = events.ToggleLantern,
		RequestRestart = events.RequestRestart,
		BuyUpgrade = events.BuyUpgrade,
		BuyLantern = events.BuyLantern,
		EquipLantern = events.EquipLantern,
	}
	cachedRemotes = remotes
	return remotes
end

return Net
