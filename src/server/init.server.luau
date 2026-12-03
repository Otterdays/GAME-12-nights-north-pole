--!strict
-- Deterministic server bootstrap. One place, two roles (see shared/Topology.luau):
--   Hub        -> Workshop Square (spawn, shops, Sled Docks). In Studio it ALSO hosts a local
--                 Outpost so the full hub -> expedition -> hub loop is testable without teleports.
--   Expedition -> a reserved server running a single Outpost run for one sled party.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Topology = require(Shared:WaitForChild("Topology"))

local DataService = require(script.DataService)
local ExpeditionRouter = require(script.ExpeditionRouter)
local HubBuilder = require(script.HubBuilder)
local HubService = require(script.HubService)
local SurvivalService = require(script.SurvivalService)

Net.Get() -- create every remote before any client looks for them

local mode, hostsLocalOutpost = Topology.ResolveServerMode(
	game.PrivateServerId,
	game.PrivateServerOwnerId,
	RunService:IsStudio()
)

DataService.Start()

if mode == "Expedition" then
	SurvivalService.Init({ SharedWithHub = false, OnReturnToHub = ExpeditionRouter.ReturnToHub })
	SurvivalService.Start()
	ExpeditionRouter.Start(nil, function() end)

	local partySizeKnown = false
	local function onScoutArrived(player: Player)
		if not partySizeKnown then
			local joinData = player:GetJoinData()
			local size = Topology.ParsePartySize(joinData.TeleportData, Config.MaxPartySize)
			if size then
				partySizeKnown = true
				SurvivalService.SetExpectedScouts(size)
			end
		end
		SurvivalService.Enroll(player, true)
	end
	Players.PlayerAdded:Connect(onScoutArrived)
	for _, player in Players:GetPlayers() do
		task.spawn(onScoutArrived, player)
	end
else
	local hub = HubBuilder.Build()

	local localOutpost: ExpeditionRouter.LocalOutpost? = nil
	if hostsLocalOutpost then
		SurvivalService.Init({ SharedWithHub = true, OnReturnToHub = ExpeditionRouter.ReturnToHub })
		SurvivalService.Start()
		localOutpost = {
			IsIdle = SurvivalService.IsIdle,
			Enroll = function(player: Player, autoReady: boolean)
				HubService.SendAway(player)
				SurvivalService.Enroll(player, autoReady)
			end,
			Release = SurvivalService.Release,
			SetExpectedScouts = SurvivalService.SetExpectedScouts,
		}
	end

	ExpeditionRouter.Start(localOutpost, HubService.WelcomeBack)
	HubService.Start(hub, {
		IsAway = function(player: Player)
			return hostsLocalOutpost and SurvivalService.IsEnrolled(player)
		end,
	})
end

print(
	`[Server] {Config.GameTitle} v{Config.GameVersion} booted as {mode}`
		.. (if hostsLocalOutpost then " (+ local Studio Outpost)" else "")
)
