--!strict
-- Workshop Square stalls: Tinker's Workbench (permanent upgrades) and the Lantern Maker
-- (cosmetic lantern glows). Clients only ever send an item id; the server validates type,
-- catalogue membership, stall proximity, cooldown, profile state, and Bell balance, then
-- commits the spend + unlock atomically (no yields between check and write).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Net = require(Shared:WaitForChild("Net"))
local Types = require(Shared:WaitForChild("Types"))
local UpgradeMath = require(Shared:WaitForChild("UpgradeMath"))

local DataService = require(script.Parent.DataService)
local HubBuilder = require(script.Parent.HubBuilder)

local ShopService = {}

local stalls: { [Types.ShopId]: HubBuilder.StallRefs } = {}
local lastAction: { [Player]: number } = {}
local isEligible: (player: Player) -> boolean = function(_player: Player)
	return false
end
local remotes: Net.RemotesTable? = nil

local function toast(player: Player, message: string)
	if remotes then
		remotes.Toast:FireClient(player, message)
	end
end

local function upgradeDef(kind: string): Types.UpgradeDefinition?
	if kind == "Sack" then
		return Config.Upgrades.Sack
	elseif kind == "Coat" then
		return Config.Upgrades.Coat
	elseif kind == "Lantern" then
		return Config.Upgrades.Lantern
	end
	return nil
end

local function isNearStall(player: Player, shopId: Types.ShopId): boolean
	local stall = stalls[shopId]
	local character = player.Character
	local hrp = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not stall or not hrp or not hrp:IsA("BasePart") then
		return false
	end
	return (hrp.Position - stall.Anchor.Position).Magnitude <= Config.ShopInteractDistance + 4
end

-- Shared intent gate: string id, eligible (in the Square), rate-limited, near the stall.
local function gate(player: Player, id: unknown, shopId: Types.ShopId): string?
	if typeof(id) ~= "string" or #id == 0 or #id > 32 then
		return nil
	end
	if not isEligible(player) or not isNearStall(player, shopId) then
		return nil
	end
	local now = os.clock()
	if now - (lastAction[player] or 0) < Config.PurchaseCooldown then
		return nil
	end
	lastAction[player] = now
	if DataService.GetData(player) == nil then
		toast(player, "Your scout records are still loading...")
		return nil
	end
	return id :: string
end

local function celebrate(shopId: Types.ShopId)
	local stall = stalls[shopId]
	if stall then
		stall.Sparks:Emit(16)
	end
end

local function handleBuyUpgrade(player: Player, rawKind: unknown)
	local kind = gate(player, rawKind, "Workbench")
	local def = if kind then upgradeDef(kind) else nil
	local data = DataService.GetData(player)
	if not def or not data then
		return
	end
	local field = if def.Kind == "Sack"
		then "SackLevel"
		elseif def.Kind == "Coat" then "CoatLevel"
		else "LanternLevel"
	local currentTier = (data.Upgrades :: any)[field] :: number
	local result = UpgradeMath.ValidateUpgradePurchase(data.Bells, def.Costs, currentTier)
	if not result.Ok then
		if result.Reason == "MaxTier" then
			toast(player, `{def.DisplayName} is already fully upgraded.`)
		elseif result.Reason == "NotEnoughBells" then
			toast(player, `Not enough Bells — {def.DisplayName} costs {result.Cost}.`)
		end
		DataService.PushSnapshot(player)
		return
	end
	DataService.Commit(player, function(d)
		d.Bells = result.NewBells;
		(d.Upgrades :: any)[field] = result.NewTier
	end)
	celebrate("Workbench")
	toast(player, `{def.DisplayName} upgraded to Tier {result.NewTier}! (-{result.Cost} Bells)`)
end

local function handleBuyLantern(player: Player, rawId: unknown)
	local id = gate(player, rawId, "LanternMaker")
	local style = if id then Config.LanternStyles[id] else nil
	local data = DataService.GetData(player)
	if not style or not data then
		return
	end
	local owned = data.Cosmetics.OwnedLanterns[style.Id] == true
	local result = UpgradeMath.ValidateStylePurchase(data.Bells, style.Cost, owned)
	if not result.Ok then
		if result.Reason == "NotEnoughBells" then
			toast(player, `Not enough Bells — {style.DisplayName} costs {result.Cost}.`)
		end
		DataService.PushSnapshot(player)
		return
	end
	DataService.Commit(player, function(d)
		d.Bells = result.NewBells
		d.Cosmetics.OwnedLanterns[style.Id] = true
		d.Cosmetics.EquippedLantern = style.Id
	end)
	celebrate("LanternMaker")
	toast(player, `{style.DisplayName} lantern crafted and lit! (-{result.Cost} Bells)`)
end

local function handleEquipLantern(player: Player, rawId: unknown)
	local id = gate(player, rawId, "LanternMaker")
	local style = if id then Config.LanternStyles[id] else nil
	local data = DataService.GetData(player)
	if not style or not data or not data.Cosmetics.OwnedLanterns[style.Id] then
		return
	end
	if data.Cosmetics.EquippedLantern == style.Id then
		return
	end
	DataService.Commit(player, function(d)
		d.Cosmetics.EquippedLantern = style.Id
	end)
	toast(player, `Now carrying the {style.DisplayName} lantern.`)
end

function ShopService.Start(
	stallRefs: { HubBuilder.StallRefs },
	eligible: (player: Player) -> boolean
)
	local net = Net.Get()
	remotes = net
	isEligible = eligible
	for _, stall in stallRefs do
		stalls[stall.ShopId] = stall
		stall.Prompt.Triggered:Connect(function(player: Player)
			if isEligible(player) and isNearStall(player, stall.ShopId) and remotes then
				DataService.PushSnapshot(player)
				remotes.ShopOpen:FireClient(player, stall.ShopId)
			end
		end)
	end
	net.BuyUpgrade.OnServerEvent:Connect(handleBuyUpgrade)
	net.BuyLantern.OnServerEvent:Connect(handleBuyLantern)
	net.EquipLantern.OnServerEvent:Connect(handleEquipLantern)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastAction[player] = nil
	end)
end

return ShopService
