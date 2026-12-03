# 03 — Systems Architecture & Codebase Map

> **Audience:** Engineers and AI coding agents (Antigravity, Claude, Codex, Gemini, DeepSeek, Qwen, Cursor). Read this before editing any `.luau` script.

---

## 1. Source-of-Truth & Tooling Rules
- **Filesystem + Rojo is the source of truth.** Edit `.luau` files in `src/` and sync into Roblox Studio via `rojo serve` (or build standalone places via `rojo build -o 12-nights-north-pole.rbxl`). Never treat manual edits inside Studio scripts as canonical without syncing back to `src/`.
- **Mandatory Verification Gate:** Before declaring any change complete, run:
  ```bash
  export PATH="$HOME/.rokit/bin:$PATH"
  ./scripts/check.sh
  ```
  All 5 stages must pass with **0 errors and 0 warnings**:
  1. `rojo sourcemap default.project.json --output sourcemap.json`
  2. `stylua --check src scripts`
  3. `selene src`
  4. `luau-lsp analyze --defs=globalTypes.d.luau --sourcemap=sourcemap.json src`
  5. `lune run scripts/test`

---

## 2. Server Topology (One Place, Two Roles)
`src/shared/Topology.luau` decides each server's role at boot (`init.server.luau`):

| Server | How it's created | Builds | Runs |
| :--- | :--- | :--- | :--- |
| **Hub** (public or player-owned private server) | Normal join | `HubBuilder` (Workshop Square) | `DataService`, `HubService` → `DockService`, `ShopService`, Hall of Lanterns |
| **Expedition** (reserved server: `PrivateServerId ~= ""` and `PrivateServerOwnerId == 0`) | A departing Sled Dock calls `TeleportService:ReserveServer` + `TeleportToPrivateServer` (party size in TeleportData) | `WorldBuilder` (Outpost) | `DataService`, `SurvivalService` (every arrival auto-enrolled + auto-ready) |
| **Studio hub** | Pressing Play in Studio | Both zones (Outpost at origin, Square at `Config.HubOrigin`) | Hub services **plus** a local `SurvivalService`; docks enroll the party locally instead of teleporting so the full loop is testable |

The Return Sled teleports a scout back to a public hub (or, in Studio, releases them and places them in the Square). Only **enrolled** scouts receive expedition `StateSync` / toasts / VFX or count toward the Stalker, Hearthside and defeat checks.

**Packages:** `wally.toml` pulls `lm-loleris/profilestore` into `ServerPackages/` (git-ignored, mapped to `ServerScriptService.ServerPackages`). `check.sh` runs `wally install` if it is missing.

## 3. Rojo DataModel & File Map

```text
default.project.json maps:
  src/shared  ──▶  ReplicatedStorage.Shared
  src/server  ──▶  ServerScriptService.Server
  src/client  ──▶  StarterPlayer.StarterPlayerScripts.Client
```

### `src/shared/` (Pure, Client-Safe Shared Modules)
| File | Responsibility | Rules / Invariants |
| :--- | :--- | :--- |
| [Types.luau](../src/shared/Types.luau) | Single source of truth for all exported Luau types (`RoundPhase` = `Lobby`/`Day`/`Night`/`Victory`/`Defeat`, `ResourceKind`, `WorldSnapshot`, `PlayerSnapshot`, `SyncPayload`, `VfxCueKind`, `ResourceDefinition`). | No runtime logic; pure type exports. |
| [Config.luau](../src/shared/Config.luau) | Immutable (`table.freeze`) gameplay balance table: durations, radii, fire/warmth rates, Stalker speed curve, and `Resources` record (`PineLog`, `CoalBundle`, `FallenPresent`). | Never store secrets/API keys here (visible to clients). Keep `Resources` typed as an explicit record so `luau-lsp` checks key access statically. |
| [SurvivalMath.luau](../src/shared/SurvivalMath.luau) | **Pure, Roblox-independent math & validation** (no `game:GetService`). Computes hearth drain, warmth step, carry validation (`NaN`/`inf`/int checks), feed Bell rewards, Stalker speed, and firelight protection. | **Every new gameplay formula or economy rule MUST live here (or a sibling pure module) and have Lune unit tests in `scripts/test.luau`.** |
| [Topology.luau](../src/shared/Topology.luau) | **Pure** server-role resolution + TeleportData party-size validation. | Lune-tested. |
| [UpgradeMath.luau](../src/shared/UpgradeMath.luau) | **Pure** economy: Bell grant/spend sanitising, Workbench tier purchase validation, Lantern style purchase validation, upgrade perks (carry, coat drain, lantern drain/range). | Lune-tested; perks are deliberately weaker than paid Classes. |
| [LobbyMath.luau](../src/shared/LobbyMath.luau) | **Pure** Hearthside rules: departure fuse target from the ready tally (`ComputeDepartureTarget`), shorten-only countdown step (`StepCountdown`), and Night Tally count (`NightsSurvived`). | Lune-tested; never call Roblox APIs here. |
| [Net.luau](../src/shared/Net.luau) | Creates (server) / waits for (client) `ReplicatedStorage.NorthPoleRemotes`. S→C: `StateSync`, `VfxCue`, `Toast`, `ContextSync`, `ProfileSync`, `HubSync`, `ShopOpen`. C→S intents: `ClientReady`, `ToggleLantern`, `RequestRestart`, `BuyUpgrade(kind)`, `BuyLantern(styleId)`, `EquipLantern(styleId)`. | Clean abstraction boundary designed to swap directly to **`1Axen/blink`** in Slice 2 without rewriting callers. |

### `src/server/` (Zero-Trust Authoritative Server)
| File | Responsibility |
| :--- | :--- |
| [init.server.luau](../src/server/init.server.luau) | Resolves the server role via `Topology`, starts `DataService`, then boots Hub and/or Expedition services (see §2). |
| [BuildKit.luau](../src/server/BuildKit.luau) | Shared craft kit + palette for both zones: lighting, part factory, pines, trail lanterns, signboards, log benches, sleds, fire pits. |
| [DataService.luau](../src/server/DataService.luau) | ProfileStore profiles (`Scout_<UserId>`, schema v1 + `Expeditions` + `Cosmetics`), sanitising on load, `AddBells` / `Commit` / `RecordExpedition`, `ProfileSync` pushes, `OnChanged` listeners. Mock mode automatically in Studio without API access. |
| [LeaderboardStore.luau](../src/server/LeaderboardStore.luau) | OrderedDataStore for the Hall of Lanterns (`Submit` on new personal best, `FetchTop`); fully pcall-guarded. |
| [HubBuilder.luau](../src/server/HubBuilder.luau) | Procedural Workshop Square: plaza, brazier + benches + spawn, Great Workshop + Beacon tower, 4 Sled Docks (pad, sled, lantern-arch portal, sign, trail lanterns), 2 stalls, Hall of Lanterns, pines + drifts. |
| [HubService.luau](../src/server/HubService.luau) | Hub orchestration: `ContextSync`/`PlayContext` attribute, carried hub lantern in the equipped colour, Hall of Lanterns refresh, `WelcomeBack` for Return Sled arrivals, `ClientReady` re-push. |
| [DockService.luau](../src/server/DockService.luau) | Sled Dock queues: on-pad membership, first-come boarding (`LobbyMath.SelectDockParty`), 15s / 5s-when-full fuse, portal charge visuals, signboards, per-player `HubSync`, departure via `ExpeditionRouter`. |
| [ShopService.luau](../src/server/ShopService.luau) | Stall prompts → `ShopOpen`; validates `BuyUpgrade` / `BuyLantern` / `EquipLantern` (string id, catalogue, stall distance, cooldown, loaded profile, balance via `UpgradeMath`) and commits atomically. |
| [ExpeditionRouter.luau](../src/server/ExpeditionRouter.luau) | Reserved-server teleports out (with retries), Return Sled teleports home, or local Studio enrollment/release. |
| [WorldBuilder.luau](../src/server/WorldBuilder.luau) | Procedurally generates base `Lighting` + `Atmosphere` + `ColorCorrection` + `Bloom`, snowy ground, ice ridge bounds, Outpost Cabin, dynamic Hearth Fireplace + `FeedHearthPrompt`, breadcrumb trail lanterns, 72 snow-dusted pine trees, and the Hearthside props (Departure Bell gate + `DepartureBellPrompt`, Night Tally `SurfaceGui`, log benches with `Seat`s) returned as `BuiltWorld.Hearthside`. |
| [LobbyService.luau](../src/server/LobbyService.luau) | Owns the Hearthside muster: per-player ready flags (toggled only via the server-owned bell prompt with cooldown + distance checks), the departure countdown (via `LobbyMath`), bell swing/spark juice, Night Tally board updates, and bench seats (enabled only in the Hearthside; everyone is unseated on departure). |
| [GatheringService.luau](../src/server/GatheringService.luau) | Spawns 26 risk-ring resource nodes with server-owned `ProximityPrompt`s. Enforces atomic `Available` locking, server distance verification (`<= MaxInteractDistance + 4`), and timed respawns via `task.delay`. |
| [StalkerService.luau](../src/server/StalkerService.luau) | Builds and steers the Corrupted Nutcracker Stalker during Night (or when Hearth `< 15%`). Targets nearest unprotected player, fires rate-limited `StalkerWarn` telegraphs, deals `StalkerWarmthHit`, and is strictly repelled outside `SafeZoneRadius` whenever the Hearth is lit. |
| [SurvivalService.luau](../src/server/SurvivalService.luau) | Master authoritative game loop: owns the `Lobby → Day ⇄ Night → Victory/Defeat → Lobby` phase state machine (server boots into `Lobby`), `HearthFire`, per-player records (`Warmth`, `CarryFuel`, `Bells`, `LanternOn`, `InSafeZone`, `IsDowned`), character Lantern light lifecycle/cleanup, Hearth feeding, Defeat/Victory transitions, and 2.5 Hz `StateSync` broadcasts. |

### `src/client/` (Presentation, Input & Local VFX Only)
| File | Responsibility |
| :--- | :--- |
| [init.client.luau](../src/client/init.client.luau) | Switches between **Hub** and **Expedition** presentation on `ContextSync` (or the `PlayContext` attribute), routes profile/hub/shop/state events, binds `[F]` / `ButtonY` lantern intent, installs the sled-ride teleport screen, fires `ClientReady`. |
| [UiKit.luau](../src/client/UiKit.luau) | Shared UI tokens + helpers (slate cards, labels, 48px buttons with press pop, Bell formatting). |
| [HubHudController.luau](../src/client/HubHudController.luau) | Workshop Square HUD: arrival title card, Bells/Best card, Sled Dock card, toasts, departure fade. |
| [ShopController.luau](../src/client/ShopController.luau) | Modal Workbench / Lantern Maker panel driven by `ProfileSnapshot`; gamepad-selectable, closes on walk-away/B/Esc. |
| [AtmosphereController.luau](../src/client/AtmosphereController.luau) | Smoothly interpolates Hub/Hearthside/Twilight/Blizzard lighting, fog, and wind-slanted snowfall on `RenderStepped`, runs client-side Hearth/Brazier firelight flicker, spawns local VFX bursts (`LootCollected`, `StalkerRepel`, `Victory`), and applies damped trauma shake + freezing shiver. |
| [AudioController.luau](../src/client/AudioController.luau) | Spatial audio manager routed through 4 `SoundGroup`s (`Ambience`, `SFX`, `Music`, `UI`), scaling wind/music intensity by phase, anchoring 3D fireplace loops to Hearth/Brazier cores, and playing pitch-varied SFX from `Config.Audio.Ids` (silent no-error fallback when IDs are empty). |
| [HudController.luau](../src/client/HudController.luau) | Unified on `UiKit`: 4-edge frost vignette, hit/warmth pulse flash, Night/Hearth card, diegetic Hearth compass outside the Safe Zone, tweened Warmth/Fuel/Bells cluster with pop juice, touch-friendly Lantern toggle, and Victory/Defeat banner with `"RETURN TO HEARTHSIDE"` (`RequestRestart`). |

---

## 3. Data Flow Diagram

```text
  [Client Input: E / F / Touch]
               │ (Intent only — never numbers or state)
               ▼
  [Server: SurvivalService / GatheringService]
    ├─ Validates alive, distance, cooldown, NaN/inf/bounds
    ├─ Calls pure SurvivalMath formulas
    ├─ Updates authoritative state + Hearth lights + StalkerService
    └─ Fires StateSync / VfxCue / Toast ──▶ [Client: HudController + AtmosphereController]
                                               ├─ Updates HUD bars & frost vignette
                                               ├─ Tweens Lighting / Atmosphere / Snow
                                               └─ Applies camera trauma shake
```

---

## 4. Non-Negotiable Engineering Invariants
1. **`--!strict` on line 1** of every `.luau` file; `luau-lsp analyze` must stay at **0 errors**.
2. **Never cast `require(...)` arguments** (`require(Shared:WaitForChild("Config"))` works in both runtime and `luau-lsp` static resolution; `:: ModuleScript` breaks `luau-lsp`).
3. **Zero deprecated APIs**: No `wait()`, `spawn()`, `delay()`, `BodyVelocity`, `Ray.new`, `Region3`, or 2-arg `Instance.new("Part", parent)`.
4. **Zero client trust**: Never accept damage, currency, warmth, item IDs, or coordinates from clients. Validate every remote argument's `typeof`, finiteness (`x == x and math.abs(x) < math.huge`), integer check, bounds, ownership, and cooldown.
5. **Cleanup every connection & player table entry** on `Players.PlayerRemoving` / `CharacterRemoving`, and always loop `Players:GetPlayers()` after connecting `Players.PlayerAdded`.

---

## 5. How to Extend Safely
- **Adding a New Resource Type:** Add its literal to `Types.ResourceKind`, add its entry to `Config.Resources` (and its record type), add visual builder branch in `GatheringService.luau`, and add a Lune test if it introduces new carry/scoring math.
- **Adding a Hub Attraction or Shop:** Build it in `HubBuilder` (use `BuildKit`), keep prompts server-owned, gate on `HubService`'s "in the Square" check, add items to `Config` + pure validation to `UpgradeMath` with Lune tests, and commit balance changes only through `DataService.Commit` with no yields between check and write.
- **Adding Hearthside Features (Workbench, Leaderboard, Advent Calendar):** Place props inside the Cabin via `WorldBuilder`, gate their prompts on `phase == "Lobby"` where they should only work between expeditions, and keep GatheringService / FeedPrompt disabled in the Hearthside so nobody can pre-stock fuel.
- **Adding Persistent Data (Slice 2):** Add `MadStudioRoblox/ProfileStore` via `pesde` or `wally`, create `src/server/DataService.luau` with `SchemaVersion = 1`, `profile:AddUserId(player.UserId)` (GDPR), `Reconcile()`, and wait for profile load before granting Bells or processing purchases.
- **Adding Robux Monetization (Slice 2):** Create ONE dedicated `src/server/MonetizationService.luau` that owns `MarketplaceService.ProcessReceipt`, checks `profile.Data.ProcessedReceipts[purchaseId]` for idempotency, saves before returning `PurchaseGranted`, and delegates actual rewards to `SurvivalService` / `EconomyService`.
- **Upgrading to `Blink` Networking (Slice 2):** Define schemas in `net.blink`, generate into `src/shared/Net/`, and update `SurvivalService` + `init.client.luau` with zero changes to pure math or UI components.
