# 05 — Master Roadmap & Executable Task Specs

> **Audience:** Any AI agent or engineer picking up this project next. Check the current status below and execute slices in order—never skip ahead to polish before the underlying slice passes `./scripts/check.sh`.

---

## Current Project Status
- **Slice 0 (Skeleton & Toolchain):** **COMPLETE** (`rokit.toml`, Rojo, strict `.luaurc`, Selene, StyLua, `luau-lsp` + `globalTypes.d.luau`, Lune, `scripts/check.sh`).
- **Slice 1 (Playable 12-Night Loop):** **COMPLETE & VERIFIED** (0 Selene warnings, 0 `luau-lsp` errors, 6/6 Lune tests passing, `12-nights-north-pole.rbxl` built cleanly).
- **Slice 1.5 (Hearthside Lobby):** **COMPLETE — static checks verified, needs Studio playtest** (2026-11-28). Server boots into a `Lobby` phase at the Cabin; scouts ring the diegetic **Departure Bell** to ready up (`5s` fuse when all ready, `30s` when any ready); Victory/Defeat regroup at the Hearthside instead of auto-restarting. Adds `LobbyMath` (3 new Lune tests, 9/9 passing), `LobbyService`, Night Tally board, hearthside benches, and a calmer Hearthside lighting preset. Night Tally records are **session-only** until `DataService` lands.
  - *Studio playtest checklist:* bell swing looks right (welded assembly), Tally `SurfaceGui` faces the Hearth and is legible on a phone, benches seat facing the fire, 2-player Test Server: one ring → `30s` fuse, both → `5s`, standing down cancels when no one is ready.

---

- **Slice 2A (Workshop Square Hub + Persistence + Shops):** **COMPLETE — static checks verified, needs Studio playtest** (2026-11-28). Players spawn in Workshop Square; Sled Docks queue parties into reserved expedition servers (local Outpost in Studio); Return Sled rides home. ProfileStore `DataService` (cards 1–2), Tinker's Workbench upgrades + Lantern Maker cosmetics (card 3, placed in the hub rather than the cabin so all shopping happens between expeditions), and the Hall of Lanterns leaderboard (Slice 4 card 2, as a hub board) shipped. 16/16 Lune tests.
  - *Studio playtest checklist:* spawn faces the Beacon; Lone Sled → 5s → arrive at Hearthside → 5s → Night 1; Return Sled → back at the brazier with Bells intact; Workbench + Lantern Maker purchases persist across Stop → Play (enable Studio API access); shop panel fits a 390×844 phone and works on gamepad; dock signs/curtain charge read well at distance.
  - *Live checklist (before publishing):* publish the place, enable **Studio Access to API Services**, and confirm a 2-account Team Test can board Sled Dock I together and land in the same reserved server.
- **VIBE PASS APPLY (Visual Craft, Juice & Spatial Audio Scaffolding):** **COMPLETE — static checks verified, needs Studio playtest** (2026-11-28). Upgraded Outpost Cabin (pitched snow-capped gable roof, timber gables, stone chimney + rising smoke plume, warm-only eave lanterns), Corrupted Nutcracker (full 8.5-stud ceremonial wooden soldier silhouette + clockwork march animation), layered snow-trimmed pines, Ring 4 Crashed Sleigh landmark + forest snowdrifts, winter `Sky` + `SunRaysEffect`, wind-slanted Blizzard snow + organic firelight flicker, local `LootCollected`/`StalkerRepel`/`Victory` VFX bursts + screen hit flash, `AudioController.luau` (4 `SoundGroup`s wired to `Config.Audio.Ids`), and `UiKit`-unified `HudController` with diegetic Hearth compass, tweened bars, counter pop juice, and `"RETURN TO HEARTHSIDE"` button.
- **Pass 4B (Outpost Game Zone & Expedition Flow Overhaul):** **COMPLETE — static checks + 20/20 Lune tests + Blender renders verified** (2026-12-07). Landed Slice 2 Card 4 (co-op teammate revive + icy beacon highlight + Stalker grace shield) and Slice 3 Card 4 (Night 4+ Frost Wisps in `WispService.luau`, Night 12 Sky-Beacon ridge rig + super-blizzard Finale preset), Dawn survival Bell bonuses, concentric Ring cold scaling + HUD zone compass & threat/co-op alert pill, persistent Night Tally best, Ring 1–4 landmarks (2 Coal Hollows, SE Frozen Toy Rocking Horse, upgraded Crashed Sleigh), multi-part resource nodes, inlaid stone-and-brass Safe Ring curb, and Nutcracker coat tails + clockwork key + forward hunch.

## Slice 2 — Persistence, Co-op Revives, Workbench Upgrades & Monetization (REMAINING: card 5)
**Goal:** Turn the playable Slice 1 loop into a sticky, monetizable game where Bells save permanently, friends can revive each other, and Robux products work safely.

### Task Cards (Execute in Order)
1. **Install Production Packages (`pesde` / `wally`):**
   - Add `MadStudioRoblox/ProfileStore` (data persistence) and optionally `1Axen/blink` (typed buffer networking).
2. **`src/server/DataService.luau` (ProfileStore Persistence):**
   - Schema `v1`: `{ SchemaVersion = 1, Bells = 0, BestNight = 0, NightsSurvivedTotal = 0, Upgrades = { SackLevel = 0, CoatLevel = 0, LanternLevel = 0 }, EquippedClass = "Scout", UnlockedClasses = { Scout = true }, ProcessedReceipts = {} }`.
   - Call `profile:AddUserId(player.UserId)`, `profile:Reconcile()`, handle `OnSessionEnd` cleanly, and expose `GetProfile(player)` / `WaitForProfile(player)`.
   - Persist `BestNight` into the Night Tally board's "Best" line (currently session-only in `SurvivalService`).
3. **Permanent Cabin Workbench Upgrades (`src/shared/UpgradeMath.luau` + `src/server/EconomyService.luau`):**
   - Add a glowing **Workshop Workbench** inside the Outpost Cabin with a `ProximityPrompt` opening a clean Upgrade/Class UI (usable only at the Hearthside, so upgrades/classes are picked between expeditions).
   - Pure Lune-tested upgrade formulas:
     - *Bigger Fuel Sack* (`MaxCarryFuel`: `5 → 6 → 7 → 8`)
     - *Fur-Lined Coat* (reduces cold drain `-10%` per tier, max 3 tiers)
     - *Enchanted Lantern* (brighter cone + stronger cold protection, max 3 tiers)
   - Strictly validate Bell spend atomically on server.
4. **Co-op Teammate Revive + Downed Prompt:**
   - When a player is downed (`IsDowned == true`), attach a server-owned `ProximityPrompt` (`Hold 2.5s — Warm Up Friend`) to their `HumanoidRootPart` so teammates can revive them in the snow!
   - Server verifies reviver is alive, not downed, and within `10` studs; restores downed player to `50%` Warmth and grants reviver `+15 Bells`.
5. **Monetization (`src/server/MonetizationService.luau`):**
   - Single idempotent `MarketplaceService.ProcessReceipt` handler supporting:
     - `SelfRevive` (thaws player immediately + 6s Stalker grace shield)
     - `ServerSupplyDrop` (spawns 4 golden presents around the cabin + `+35%` Hearth Fire + `+100` Bells to all players + server announcement toast)
     - `BellPouchSmall` / `Medium` / `Mega`
   - Game Pass checks for `Lumberjack`, `LanternBearer`, `CocoaMedic`, and `VIP` (placeholder IDs centralized in `Config.luau` so Ryan just drops in real Roblox Asset IDs once published).
6. **Slice 2 Acceptance Criteria:**
   - Bells & Upgrades persist across Studio Stop → Play sessions (when API Services enabled).
   - Pure upgrade/economy validation passes new Lune unit tests.
   - `./scripts/check.sh` passes with 0 warnings/errors and `rojo build -o 12-nights-north-pole.rbxl` succeeds.

---

## Slice 3 — Studio-Grade Visual Craft, Spatial Audio & Escalating Threats (`VIBE PASS APPLY`)
**Goal:** Elevate from crisp greybox to screenshot-worthy, viral-clip-ready holiday polish.

### Task Cards
1. **Run `VIBE PASS APPLY`** against live Studio (via MCP if connected) and `WorldBuilder.luau` / `HudController.luau`.
2. **Spatial Audio Manager (`src/client/AudioController.luau`):**
   - 4 `SoundGroup`s (`Ambience`, `SFX`, `Music`, `UI`), hearth fire crackle loop, Blizzard wind intensity scaling, pitch-varied snow footsteps, loot chimes, Stalker proximity heartbeat/music-box cue, fire-repel hiss.
3. **Enhanced World & Landmarks:**
   - Replace blocky cabin/trees/presents with higher-craft multi-part stylized models (pitched gabled cabin roof with glowing frosted windowpanes, chimney with rising smoke plume, snowdrifts, crashed sleigh wreckage landmark at Ring 4, wooden Night Tally sign inside cabin).
   - Add subtle **Diegetic Compass / Hearth Direction Indicator** when deep in a Night blizzard so new players never feel unfairly lost.
4. **Enemy Escalation:**
   - Night 4+: Add **Frost Wisps** (flickering blue decoy lights that drain Hearth Fire if unchallenged).
   - Night 12 Finale: Add **Sky-Beacon Charge Sequence** + dramatic sleigh bells & golden aurora borealis sky beam when Santa arrives!

---

## Slice 4 — Launch Readiness, Retention & Live-Ops
**Goal:** Ship cleanly before mid-December and maximize Day-1 retention + holiday conversion.

### Task Cards
1. **12-Day Advent Login Calendar** (daily streak saved in `ProfileStore` using `os.time()` UTC day index).
2. **Global OrderedDataStore Leaderboard** displayed on a physical wooden board inside the Cabin (*Most Nights Survived*).
3. **Analytics Instrumentation (`AnalyticsService`):** Track onboarding funnel (`Joined → FirstLoot → FirstHearthFeed → SurvivedNight1 → ReachedNight5 → RescuedSanta`) and monetization funnel (`DownedPromptShown → SelfRevivePurchased`).
4. **Stress & Mobile QA:** Test 6-player server via Studio Test Server, verify 390×844 phone layout & gamepad navigation, verify zero memory leaks across 20 join/leave cycles, and prepare 3 A/B test thumbnails matching the Art Bible's 60/30/10 golden-cabin-in-blizzard hook.
