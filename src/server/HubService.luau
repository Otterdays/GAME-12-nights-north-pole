--!strict
-- Orchestrates Workshop Square: welcomes scouts into the hub, gives every hub player a warm
-- carry-lantern glow in their equipped Lantern Maker colour (a quiet social flex), refreshes
-- the Hall of Lanterns board, and wires the Sled Docks + shops to the ExpeditionRouter.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))

local DataService = require(script.Parent.DataService)
local DockService = require(script.Parent.DockService)
local ExpeditionRouter = require(script.Parent.ExpeditionRouter)
local HubBuilder = require(script.Parent.HubBuilder)
local LeaderboardStore = require(script.Parent.LeaderboardStore)
local ShopService = require(script.Parent.ShopService)

export type HubOptions = {
	-- true while this player is enrolled in the local (Studio) Outpost expedition
	IsAway: (player: Player) -> boolean,
}

local HubService = {}

local hub: HubBuilder.BuiltHub? = nil
local options: HubOptions? = nil
local remotes: Net.RemotesTable? = nil
local connections: { [Player]: { RBXScriptConnection } } = {}

local function isInSquare(player: Player): boolean
	return options ~= nil and not options.IsAway(player)
end

local function lanternColor(player: Player): Color3
	local data = DataService.GetData(player)
	local style = if data then Config.LanternStyles[data.Cosmetics.EquippedLantern] else nil
	return if style then style.Color else Config.LanternStyles[Config.DefaultLanternStyle].Color
end

local function removeHubLantern(player: Player)
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local existing = if hrp then hrp:FindFirstChild("HubLantern") else nil
	if existing then
		existing:Destroy()
	end
end

local function refreshHubLantern(player: Player)
	if not isInSquare(player) then
		removeHubLantern(player)
		return
	end
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not hrp then
		return
	end
	local light = hrp:FindFirstChild("HubLantern")
	if not light or not light:IsA("PointLight") then
		local created = Instance.new("PointLight")
		created.Name = "HubLantern"
		created.Brightness = 1.1
		created.Range = 13
		created.Shadows = false
		created.Parent = hrp
		light = created
	end
	if light and light:IsA("PointLight") then
		light.Color = lanternColor(player)
	end
end

local function refreshNightDial()
	if not hub then
		return
	end
	local highestNight = 1 -- Night 1 always glows as the First Spark welcoming new scouts
	for _, player in Players:GetPlayers() do
		if isInSquare(player) then
			local data = DataService.GetData(player)
			if data and data.BestNight > highestNight then
				highestNight = data.BestNight
			end
		end
	end
	highestNight = math.clamp(highestNight, 1, Config.MaxNights)
	for _, node in hub.NightDialNodes do
		local lit = node.Index <= highestNight
		node.Lens.Color = if lit then Color3.fromRGB(255, 212, 108) else Color3.fromRGB(48, 66, 94)
		node.Lens.Material = if lit then Enum.Material.Neon else Enum.Material.Glass
		node.Lens.Transparency = if lit then 0 else 0.35
		node.Light.Enabled = lit
		node.Light.Brightness = if lit then 0.75 else 0
	end
end

local function onPlayerAdded(player: Player)
	local list: { RBXScriptConnection } = {}
	connections[player] = list
	table.insert(
		list,
		player.CharacterAdded:Connect(function(character: Model)
			character:WaitForChild("HumanoidRootPart", 5)
			refreshHubLantern(player)
		end)
	)
	if player.Character then
		task.spawn(refreshHubLantern, player)
	end
	if isInSquare(player) then
		player:SetAttribute("PlayContext", "Hub")
		if remotes then
			remotes.ContextSync:FireClient(player, "Hub")
		end
	end
	refreshNightDial()
end

local function onPlayerRemoving(player: Player)
	local list = connections[player]
	connections[player] = nil
	if list then
		for _, conn in list do
			conn:Disconnect()
		end
	end
	task.defer(refreshNightDial)
end

local function refreshLeaderboard()
	if not hub then
		return
	end
	local entries = LeaderboardStore.FetchTop()
	for i, row in hub.LeaderboardRows do
		local entry = if entries then entries[i] else nil
		row.Text = if entry
			then `{entry.Rank}.  {entry.Name}  —  {entry.BestNight} / {Config.MaxNights} Nights`
			else ""
	end
	hub.LeaderboardStatus.Text = if entries == nil
		then "The records are sleeping (no DataStore access)"
		elseif #entries == 0 then "No expedition has returned yet. Be the first."
		else "Refreshed every few minutes"
end

-- A scout is leaving the Square for the local Outpost (Studio only).
function HubService.SendAway(player: Player)
	removeHubLantern(player)
end

-- A scout rode the Return Sled home: place them by the Warming Brazier.
function HubService.WelcomeBack(player: Player)
	local character = player.Character
	if hub and character then
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			local seat = humanoid.SeatPart
			local weld = if seat then seat:FindFirstChild("SeatWeld") else nil
			if weld then
				weld:Destroy()
			end
			humanoid.Sit = false
		end
		local jitter = Vector3.new(math.random(-4, 4), 0, math.random(-2, 2))
		character:PivotTo(hub.SpawnCFrame + jitter)
	end
	refreshHubLantern(player)
	DockService.Resync(player)
	DataService.PushSnapshot(player)
	player:SetAttribute("PlayContext", "Hub")
	if remotes then
		remotes.ContextSync:FireClient(player, "Hub")
		remotes.Toast:FireClient(player, "Welcome back to Workshop Square. Your Bells are safe.")
	end
end

function HubService.Start(builtHub: HubBuilder.BuiltHub, hubOptions: HubOptions)
	hub = builtHub
	options = hubOptions
	local net = Net.Get()
	remotes = net

	DockService.Start(builtHub.Docks, {
		IsEligible = isInSquare,
		CanDepart = ExpeditionRouter.CanDepart,
		Depart = ExpeditionRouter.Depart,
	})
	ShopService.Start(builtHub.Stalls, function(player: Player)
		return isInSquare(player) and player.Character ~= nil
	end)

	DataService.OnChanged(function(player: Player)
		refreshHubLantern(player)
		refreshNightDial()
	end)

	-- Interactive Workshop Square storytelling prompts (rate-limited, distance-checked)
	local lastInspect: { [Player]: number } = {}
	for _, entry in builtHub.InspectPrompts do
		entry.Prompt.Triggered:Connect(function(player: Player)
			if not isInSquare(player) then
				return
			end
			local character = player.Character
			local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
			local parentPart = entry.Prompt.Parent
			if
				not hrp
				or not hrp:IsA("BasePart")
				or not parentPart
				or not parentPart:IsA("BasePart")
			then
				return
			end
			if
				(hrp.Position - parentPart.Position).Magnitude
				> entry.Prompt.MaxActivationDistance + 4
			then
				return
			end
			local now = os.clock()
			if now - (lastInspect[player] or 0) < 1.5 then
				return
			end
			lastInspect[player] = now
			if remotes then
				remotes.Toast:FireClient(player, entry.Message)
				if entry.VfxKind then
					remotes.VfxCue:FireClient(player, entry.VfxKind, parentPart.Position)
				end
			end
		end)
	end

	-- Late-wiring clients re-request their initial Square state (rate-limited)
	local lastReady: { [Player]: number } = {}
	net.ClientReady.OnServerEvent:Connect(function(player: Player)
		local now = os.clock()
		if now - (lastReady[player] or 0) < 2 or not isInSquare(player) then
			return
		end
		lastReady[player] = now
		if remotes then
			remotes.ContextSync:FireClient(player, "Hub")
		end
		DockService.Resync(player)
		DataService.PushSnapshot(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastReady[player] = nil
		lastInspect[player] = nil
	end)

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while hub do
			refreshLeaderboard()
			task.wait(Config.LeaderboardRefreshSeconds)
		end
	end)
end

return HubService
