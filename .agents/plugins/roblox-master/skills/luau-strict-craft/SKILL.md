---
name: luau-strict-craft
description: >-
  Write idiomatic, high-performance, strictly-typed Luau for Roblox. Covers --!strict
  type annotations, modern Roblox engine APIs, task scheduler, buffer manipulation,
  Trove/cleanup patterns, and frame-budget optimization. Use when writing, refactoring,
  or debugging any .luau scripts.
---

# Modern Luau Craft (`--!strict`)

Apply these patterns whenever writing or refactoring Luau code.

## 1. Strict Typing Conventions
- Put `--!strict` on line 1 of every script.
- Export shared domain types from `src/shared/Types.luau`:
  ```luau
  --!strict
  export type ItemId = string
  export type PlayerProfile = {
      Coins: number,
      Inventory: { [ItemId]: number },
      Version: number,
  }
  ```
- Type `Instance` references explicitly and narrow `FindFirstChild` results before indexing:
  ```luau
  local humanoid = character:FindFirstChildOfClass("Humanoid")
  if not humanoid or humanoid.Health <= 0 then
      return
  end
  ```
- Avoid `any` unless interfacing with untyped third-party boundaries; prefer `unknown` + runtime type guards (`typeof(x) == "number"`).

## 2. Modern API Quick-Translation Table
| Avoid (Legacy / Slow) | Use Instead (Modern) |
| :--- | :--- |
| `wait(t)` / `spawn(fn)` / `delay(t, fn)` | `task.wait(t)` / `task.spawn(fn)` / `task.delay(t, fn)` |
| `BodyVelocity` / `BodyGyro` / `BodyPosition` | `LinearVelocity` / `AlignOrientation` / `AlignPosition` |
| `Ray.new` / `FindPartOnRay` | `workspace:Raycast(origin, dir, params)` |
| `Region3` | `workspace:GetPartBoundsInBox(cf, size, params)` |
| `Instance.new("Part", workspace)` | Configure properties first, set `part.Parent = workspace` last |
| `pairs(t)` / `ipairs(t)` | Generalized iteration: `for k, v in t do` |
| `string.format` for simple interpolation | Backtick interpolation: `` `Coins: {coins}` `` |
| Polling `while task.wait() do` | Event-driven signals (`GetPropertyChangedSignal`, `AttributeChanged`, `CollectionService:GetInstanceAddedSignal`) |

## 3. Memory & Connection Safety
Always bind cleanup to lifecycle events so no script leaks across respawns or player leaves:

```luau
--!strict
local Players = game:GetService("Players")

local playerCleanups: { [Player]: { () -> () } } = {}

local function trackCleanup(player: Player, fn: () -> ())
    local list = playerCleanups[player]
    if list then
        table.insert(list, fn)
    end
end

local function onPlayerAdded(player: Player)
    playerCleanups[player] = {}
    local conn = player.CharacterAdded:Connect(function(character)
        -- setup character listeners, tear down on CharacterRemoving
    end)
    trackCleanup(player, function()
        conn:Disconnect()
    end)
end

local function onPlayerRemoving(player: Player)
    local list = playerCleanups[player]
    if list then
        for _, fn in list do
            fn()
        end
        playerCleanups[player] = nil
    end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in Players:GetPlayers() do
    task.spawn(onPlayerAdded, player)
end
```

## 4. Performance & Frame-Budget Discipline
- **Server tick**: 60 Hz (`16.6 ms` budget). Keep per-frame `Heartbeat` loops O(active entities), reuse `RaycastParams` and `OverlapParams` objects instead of allocating new ones every frame.
- **Native codegen**: Add `--!native` to pure math, procedural generation, voxel/grid, or ECS tight loops.
- **Buffers**: Use Luau's `buffer` library (`buffer.create`, `buffer.writef32`, `buffer.writeu16`) for compact binary serialization, custom replication snapshots, and spatial grids.
- **Bulk movement**: Use `workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)` when moving many parts per frame.
- **Attributes & Tags**: Prefer `Instance:SetAttribute` / `CollectionService` tags over dozens of `StringValue`/`IntValue` child instances.
- **Parallel Luau**: Use `Actor` + `task.desynchronize()` / `task.synchronize()` for heavy CPU work (pathfinding batches, procedural terrain noise, AI line-of-sight).
