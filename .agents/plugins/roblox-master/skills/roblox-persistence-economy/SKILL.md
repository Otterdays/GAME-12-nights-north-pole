---
name: roblox-persistence-economy
description: >-
  Implement bulletproof Roblox player data persistence and monetization: ProfileStore
  session-locking, schema versioning and migrations, atomic currency/inventory mutations,
  and idempotent MarketplaceService ProcessReceipt handlers. Use for saving data,
  shops, inventories, trading, or Robux purchases.
---

# Roblox Persistence & Economy

Data loss and duplication exploits kill Roblox games faster than anything else. Never write raw `DataStore:SetAsync()` wrappers from scratch when **`MadStudioRoblox/ProfileStore`** solves session-locking, crash recovery, and auto-saving.

## 1. ProfileStore Standard Pattern
Always load player data through `ProfileStore` with a strict template, reconcile missing fields, and cleanly release on `PlayerRemoving` and `game:BindToClose`:

```luau
--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
-- Adjust path to your pesde/wally/shared ProfileStore location
local ProfileStore = require(ReplicatedStorage.Packages.ProfileStore)

export type PlayerData = {
    SchemaVersion: number,
    Coins: number,
    Gems: number,
    Inventory: { [string]: number },
    ProcessedReceipts: { [string]: boolean },
}

local PROFILE_TEMPLATE: PlayerData = {
    SchemaVersion = 1,
    Coins = 100,
    Gems = 0,
    Inventory = {},
    ProcessedReceipts = {},
}

local PlayerStore = ProfileStore.New("PlayerData_v1", PROFILE_TEMPLATE)
local Profiles: { [Player]: typeof(PlayerStore:StartSessionAsync("", {})) } = {}

local function migrate(data: PlayerData)
    -- Apply deterministic, idempotent schema upgrades in order
    if data.SchemaVersion < 1 then
        data.SchemaVersion = 1
    end
end

local function loadProfile(player: Player)
    local profile = PlayerStore:StartSessionAsync(`Player_{player.UserId}`, {
        Cancel = function()
            return player.Parent ~= Players
        end,
    })

    if not profile then
        player:Kick("Unable to load your save data. Please rejoin.")
        return
    end

    profile:AddUserId(player.UserId) -- GDPR compliance
    profile:Reconcile()
    migrate(profile.Data)

    profile.OnSessionEnd:Connect(function()
        Profiles[player] = nil
        if player.Parent == Players then
            player:Kick("Your data session ended (joined another server). Please rejoin.")
        end
    end)

    if player.Parent == Players then
        Profiles[player] = profile
    else
        profile:EndSession()
    end
end
```

### Critical Rules
- **Always call `profile:AddUserId(player.UserId)`** so Roblox GDPR right-to-erasure requests link cleanly.
- **Wait for profile load** before enabling gameplay/shop actions for that player; reject mutations if `Profiles[player] == nil`.
- **Keep `DataStore` payloads clean**: JSON-serializable tables only—no `Vector3`, `CFrame`, `Color3`, or `Instance` values, no mixed array/dictionary tables.

## 2. Atomic Economy & Dupe Prevention
- Centralize all currency and item changes in a single `EconomyService` (`AddCurrency`, `SpendCurrency`, `GrantItem`, `ConsumeItem`). Never mutate `profile.Data.Coins` from random scripts.
- Validate the **entire** transaction before applying **any** mutation:
  ```luau
  function EconomyService.PurchaseItem(player: Player, itemId: string, qty: number): (boolean, string)
      if typeof(itemId) ~= "string" or typeof(qty) ~= "number" or qty ~= math.floor(qty) or qty < 1 or qty > 99 then
          return false, "Invalid request"
      end
      local item = ItemCatalog[itemId]
      local profile = DataService.GetProfile(player)
      if not item or not profile then
          return false, "Unavailable"
      end
      local totalCost = item.Price * qty
      if profile.Data.Coins < totalCost then
          return false, "Insufficient coins"
      end
      profile.Data.Coins -= totalCost
      profile.Data.Inventory[itemId] = (profile.Data.Inventory[itemId] or 0) + qty
      return true, "Purchased"
  end
  ```

## 3. Idempotent `MarketplaceService.ProcessReceipt`
Developer Product receipts **can be redelivered** after crashes or retries. Never double-grant rewards and never return `PurchaseGranted` until the reward is durably recorded in the player's profile:

1. Look up `player = Players:GetPlayerByUserId(receiptInfo.PlayerId)`. If absent or profile not loaded, return `Enum.ProductPurchaseDecision.NotProcessedYet`.
2. Check if `receiptInfo.PurchaseId` is already recorded in `profile.Data.ProcessedReceipts` (keep a bounded history, e.g., latest 100 receipt IDs). If already present, return `Enum.ProductPurchaseDecision.PurchaseGranted`.
3. Look up the handler for `receiptInfo.ProductId` inside `pcall`. If it errors or fails, return `NotProcessedYet`.
4. Record `receiptInfo.PurchaseId` in `profile.Data.ProcessedReceipts`, trigger a `profile:Save()`, and return `Enum.ProductPurchaseDecision.PurchaseGranted` once saved.
5. **Single handler rule**: Only ONE script in the entire experience may assign `MarketplaceService.ProcessReceipt`.
