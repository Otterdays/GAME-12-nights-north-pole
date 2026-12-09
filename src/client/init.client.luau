--!strict
-- Deterministic client bootstrap. Wires remotes into the two presentation contexts:
--   Hub        -> Workshop Square HUD + shop panel + hub atmosphere
--   Expedition -> Outpost survival HUD + Hearthside/Twilight/Blizzard atmosphere
-- The server is authoritative about which context we're in (ContextSync + "PlayContext" attr).

local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Types = require(Shared:WaitForChild("Types"))

local AtmosphereController = require(script.AtmosphereController)
local AudioController = require(script.AudioController)
local HubHudController = require(script.HubHudController)
local HudController = require(script.HudController)
local ShopController = require(script.ShopController)
local StalkerAnimator = require(script.StalkerAnimator)
local UiKit = require(script.UiKit)

local remotes = Net.Get()
local localPlayer = Players.LocalPlayer
local context: Types.PlayContext? = nil

local function requestToggleLantern()
	if context == "Expedition" then
		AudioController.PlayLanternToggle()
		remotes.ToggleLantern:FireServer()
	end
end

local function requestRestart()
	if context == "Expedition" then
		AudioController.PlayUiClick()
		remotes.RequestRestart:FireServer()
	end
end

HudController.Init(requestToggleLantern, requestRestart)
HudController.SetVisible(false)
HubHudController.Init()
ShopController.Init({
	BuyUpgrade = function(kind: string)
		AudioController.PlayUiClick()
		remotes.BuyUpgrade:FireServer(kind)
	end,
	BuyLantern = function(styleId: string)
		AudioController.PlayUiClick()
		remotes.BuyLantern:FireServer(styleId)
	end,
	EquipLantern = function(styleId: string)
		AudioController.PlayUiClick()
		remotes.EquipLantern:FireServer(styleId)
	end,
})
AtmosphereController.Start()
AudioController.Start()
StalkerAnimator.Start()

-- Matching loading screen for sled teleports (shown by Roblox during the transfer, and
-- picked back up on arrival so the hand-off feels like one continuous sled ride).
local teleportGui = Instance.new("ScreenGui")
teleportGui.Name = "SledRideScreen"
teleportGui.IgnoreGuiInset = true
teleportGui.ResetOnSpawn = false
teleportGui.DisplayOrder = 100
local teleportBg = Instance.new("Frame")
teleportBg.Size = UDim2.fromScale(1, 1)
teleportBg.BackgroundColor3 = UiKit.Theme.Night
teleportBg.BorderSizePixel = 0
teleportBg.Parent = teleportGui
local teleportText = UiKit.Label({
	Name = "Caption",
	Parent = teleportBg,
	Position = UDim2.fromScale(0.1, 0.44),
	Size = UDim2.fromScale(0.8, 0.08),
	Text = "Sledding out to the Outpost...",
	Font = Enum.Font.GothamBold,
	Color = UiKit.Theme.Gold,
	MinSize = 16,
	MaxSize = 30,
})

local function updateTeleportGui()
	teleportText.Text = if context == "Expedition"
		then "Riding home to Workshop Square..."
		else "Sledding out to the Outpost..."
	pcall(function()
		TeleportService:SetTeleportGui(teleportGui)
	end)
end

-- Arriving from a sled teleport: briefly keep the ride screen up, then fade it away.
local arriving = TeleportService:GetArrivingTeleportGui()
if arriving then
	arriving.Parent = localPlayer:WaitForChild("PlayerGui")
	task.delay(1.5, function()
		arriving:Destroy()
	end)
end

local function setContext(newContext: Types.PlayContext)
	if newContext == context then
		return
	end
	context = newContext
	local inHub = newContext == "Hub"
	HudController.SetVisible(not inHub)
	HubHudController.SetVisible(inHub)
	AtmosphereController.SetContext(newContext)
	AudioController.SetContext(newContext)
	if not inHub then
		ShopController.Close()
	end
	updateTeleportGui()
end

ContextActionService:BindAction("ToggleLantern", function(_name, inputState)
	if inputState == Enum.UserInputState.Begin then
		requestToggleLantern()
	end
	return Enum.ContextActionResult.Pass
end, false, Enum.KeyCode.F, Enum.KeyCode.ButtonY)

-- The Departure Bell prompt is server-owned; relabel it locally so each scout sees whether
-- ringing will ready them up or stand them down (local-only, never replicated).
local bellPrompt: ProximityPrompt? = nil
local function updateBellPromptLabel(isReady: boolean)
	if not bellPrompt or bellPrompt.Parent == nil then
		local worldFolder = workspace:FindFirstChild("NorthPoleWorld")
		local found = if worldFolder
			then worldFolder:FindFirstChild("DepartureBellPrompt", true)
			else nil
		bellPrompt = if found and found:IsA("ProximityPrompt") then found else nil
	end
	if bellPrompt then
		bellPrompt.ActionText = if isReady then "Stand Down" else "Ring In (Ready)"
	end
end

remotes.ContextSync.OnClientEvent:Connect(function(newContext: unknown)
	if newContext == "Hub" or newContext == "Expedition" then
		setContext(newContext)
	end
end)

remotes.StateSync.OnClientEvent:Connect(function(payload: Types.SyncPayload)
	if typeof(payload) ~= "table" or context ~= "Expedition" then
		return
	end
	HudController.ApplySync(payload)
	AtmosphereController.ApplySync(payload)
	AudioController.ApplySync(payload)
	if payload.World.Phase == "Lobby" then
		updateBellPromptLabel(payload.Player.IsReady)
	end
end)

remotes.ProfileSync.OnClientEvent:Connect(function(snapshot: Types.ProfileSnapshot)
	if typeof(snapshot) ~= "table" then
		return
	end
	HubHudController.ApplyProfile(snapshot)
	ShopController.ApplyProfile(snapshot)
end)

remotes.HubSync.OnClientEvent:Connect(function(snapshot: Types.HubSnapshot)
	if typeof(snapshot) == "table" and context == "Hub" then
		HubHudController.ApplyHub(snapshot)
	end
end)

remotes.ShopOpen.OnClientEvent:Connect(function(shopId: unknown)
	if context == "Hub" and (shopId == "Workbench" or shopId == "LanternMaker") then
		ShopController.Open(shopId)
	end
end)

remotes.VfxCue.OnClientEvent:Connect(function(cue: Types.VfxCueKind, rawPosition: unknown)
	if typeof(cue) ~= "string" then
		return
	end
	local position = if typeof(rawPosition) == "Vector3" then rawPosition else nil
	AtmosphereController.HandleVfxCue(cue, position)
	AudioController.HandleVfxCue(cue, position)
	HudController.HandleVfxCue(cue)
end)

remotes.Toast.OnClientEvent:Connect(function(message: unknown)
	if typeof(message) ~= "string" then
		return
	end
	if context == "Hub" then
		HubHudController.ShowToast(message)
	else
		HudController.ShowToast(message)
	end
end)

-- Recover from any initial event fired before these handlers existed
local initialContext = localPlayer:GetAttribute("PlayContext")
if initialContext == "Hub" or initialContext == "Expedition" then
	setContext(initialContext)
end
localPlayer:GetAttributeChangedSignal("PlayContext"):Connect(function()
	local value = localPlayer:GetAttribute("PlayContext")
	if value == "Hub" or value == "Expedition" then
		setContext(value)
	end
end)
remotes.ClientReady:FireServer()

print(`[Client] {Config.GameTitle} v{Config.GameVersion} initialized.`)
