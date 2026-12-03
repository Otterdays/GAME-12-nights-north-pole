# 12 Nights at the North Pole — Vertical-Slice PRD

## 1. High Concept & Target Window
- **Genre:** Co-op Atmospheric Blizzard Survival & Extraction (1–6 players)
- **Theme:** Cozy-dark Christmas folklore. Santa vanished, the North Pole went dark, and only the **Outpost Hearth** keeps the freezing void—and **The Nutcracker Stalker**—at bay.
- **Target Launch:** Mid-December (capturing peak holiday discovery + Dec 24–Jan 5 Robux gift-card wave).
- **Post-Holiday Longevity:** Built on a modular winter-survival chassis that easily expands into *Chapter 2: The Frozen Spire* and year-round blizzard modes.

## 2. Core 30-Second Loop
1. **Venture Out** from the warm, golden Outpost Cabin into the cold blue snowstorm carrying your **Lantern**.
2. **Scavenge Fuel & Presents** (Enchanted Pine Logs, Coal Bundles, Fallen Presents) in radial risk rings—closer is safe small fuel, deeper in the forest yields rich fuel + **Bells** (currency), faster freezing, and Stalker sightings.
3. **Race the Cold & the Dark** as your Body Warmth drops (frost creeps onto the screen edges) and Twilight shifts into a howling **Blizzard Night**.
4. **Feed the Hearth** back inside the cabin to restore the firelight barrier, warm up rapidly, bank **Bells**, and repel the Stalker lurking outside the light ring.
5. **Survive Nights 1 → 12** (escalating fire burn rate, blizzard intensity, and Stalker aggression) to trigger the **Santa Rescue Extraction**, or spend banked Bells on permanent upgrades.

## 3. Visual & Vibe Direction (60 / 30 / 10 Palette)
- **60% Base (Cold Void):** Deep arctic slate & moonlit snow (`#0F1D33` → `#D9E6F2`) with thick `Atmosphere` fog + howling snow particles.
- **30% Architecture (Cozy Refuge):** Dark cedar logs, frosted timber, brass lanterns (`#3E2723`, `#5D4037`).
- **10% Focal Accents (Readability):** Warm amber hearth fire (`#FF9F43`), crimson-gold fallen presents (`#E63946` / `#FFD166`), and eerie glowing Stalker eyes (`#FF2A55`).

## 4. State Ownership Table
| State | Owner | Persistence | Replication |
| :--- | :--- | :--- | :--- |
| `NightNumber` (1–12), `Phase` (`Lobby`/`Day`/`Night`/`Victory`/`Defeat`), `PhaseTimeLeft` | Server (`SurvivalService`) | Session | Server → All Clients (`StateSync`) |
| Hearthside ready flags, departure countdown, Night Tally | Server (`LobbyService`) | Session | Server → All Clients (`StateSync` `ReadyCount`/`ScoutCount`/`IsReady` + replicated `SurfaceGui`) |
| `HearthFire` (0–100) | Server (`SurvivalService`) | Session | Server → All Clients (`StateSync`) |
| `Warmth` (0–100), `CarryFuel` (0–Max), `IsDowned`, `LanternOn` | Server (`SurvivalService`) | Session | Server → Owner + Attributes |
| `Bells`, `BestNight`, `NightsSurvivedTotal`, `Expeditions`, `Upgrades`, `Cosmetics`, `UnlockedClasses`, `ProcessedReceipts` | Server (`DataService` via ProfileStore) | ProfileStore | Server → Owner (`ProfileSync`; Bells also in `StateSync`) |
| Sled Dock queues + countdowns | Server (`DockService`, hub servers) | Session | Server → Owner (`HubSync`) + replicated dock signboards |
| Play context (`Hub` / `Expedition`) | Server (`HubService` / `SurvivalService`) | Session | `ContextSync` + `PlayContext` player attribute |
| Falling Snow VFX, Frost Vignette, Camera Trauma Shake, Local Footsteps | Client (`AtmosphereController` / `HudController`) | None | Local only |

## 5. Network Contract (Zero-Trust Server Authority)
- **Client → Server Intents**:
  - `ToggleLantern` — no payload; server toggles player's lantern state (rate-limited: 0.35s cooldown) and updates server-attached lantern light + warmth-drain modifier.
  - `RequestRestart` — allowed only when round state is `Victory` or `Defeat` (rate-limited).
  - `BuyUpgrade(kind)` / `BuyLantern(styleId)` / `EquipLantern(styleId)` — string ids only; server validates catalogue, stall proximity, cooldown, profile load and balance (`UpgradeMath`).
  - `ClientReady` — rate-limited request to re-push context/profile/hub/state after the client wires its handlers.
  - *Board a Sled Dock* — no remote: the server reads who is standing on each pad.
  - *Harvest & Feed Hearth* — driven by server-owned `ProximityPrompt.Triggered` with server-side distance, alive/downed, carry-cap, and cooldown validation.
- **Server → Client Broadcasts**:
  - `StateSync` — compact snapshot (`WorldState` + player's `PlayerState`) sent on change and 2 Hz heartbeat.
  - `VfxCue` — typed cue (`"HearthFed"`, `"LootCollected"`, `"StalkerWarn"`, `"StalkerRepel"`, `"PlayerDowned"`, `"NightStarted"`, `"DayStarted"`, `"Victory"`).
  - `Toast` — concise status/banner message.

## 6. Top 3 Exploit Vectors & Server Mitigations
1. **Remote Harvest / Infinite Fuel Teleporting**: Exploiters fire harvest prompts from across the map or spam fuel delivery.
   - *Mitigation*: Server validates `(rootPart.Position - node.Position).Magnitude <= MAX_INTERACT_DISTANCE + 4`, checks node `IsAvailable` lock atomically, enforces `CarryFuel < MaxCarry`, and enforces per-player interaction cooldown.
2. **Client-Spoofed Warmth / Invincibility**: Exploiters try to freeze local warmth UI or spoof safe-zone status.
   - *Mitigation*: Server computes `distanceToHearth` every tick from authoritative `HumanoidRootPart.Position`, drives `Warmth`, applies `IsDowned` / movement slowdown, and validates all actions against server `IsDowned == false`.
3. **Currency / Purchase Overflow (`NaN`, `inf`, Negative Qty)**: Exploiters send malicious quantities to shop remotes (Slice 2+).
   - *Mitigation*: Pure `SurvivalMath` guards reject non-numbers, `NaN`, `inf`, non-integers, and out-of-range values before touching profile state; `ProcessReceipt` records bounded `ProcessedReceipts` IDs before granting.

## 7. Monetization Blueprint (Fair, High-Converting)
| Product | Type | Price (R$) | Why It Converts |
| :--- | :--- | :--- | :--- |
| **Self-Revive / Revive Friend** | Dev Product | 39 R$ | Proven #1 survival impulse buy on Night 6+ when a run is on the line. |
| **Santa's Supply Drop (Server-Wide)** | Dev Product | 149 R$ | Rains golden fuel + Bells for the whole lobby + announces donor name (Dec 25 gift-card flex!). |
| **Starter Classes** *(Lumberjack / Lantern-Bearer / Cocoa Medic)* | Game Passes | 149–249 R$ | Distinct co-op roles without pay-to-win walls; giftable to friends. |
| **VIP Elf Supporter (2x Bells + Golden Lantern)** | Game Pass | 399 R$ | Clear permanent value + visible status glow. |
| **Festive Lantern & Sled Skins** | Cosmetic Shop | 49–199 R$ | Pure expression for repeat players. |

## 8. Vertical Slices
- **Slice 0 (Now):** Rojo + Rokit + strict Luau + Lune tests + `check.sh`.
- **Slice 1 (Now):** Full playable 12-Night loop in a procedural snowy North Pole cabin & pine forest—Lantern, Warmth, Hearth Fire, Fallen Presents & Logs, Corrupted Nutcracker Stalker, Twilight/Blizzard Lighting, Frost Vignette HUD, Snow VFX, Camera Shake.
- **Slice 1.5 (Done):** Hearthside lobby — Departure Bell ready-up, Night Tally, regroup after each run.
- **Slice 2 (Next):** `ProfileStore` persistence, Extraction flow, Co-op Revive + idempotent `ProcessReceipt` (Self-Revive & Server Supply Drop), Starter Classes, and `Blink` typed networking.
- **Slice 3:** Audio polish (spatial wind, crackling fire, sleigh bells, stalker chime), custom stylized meshes/animations, `VIBE PASS APPLY` lighting & VFX polish, and mobile/console ergonomics test.
- **Slice 4:** Daily Advent Calendar rewards, Global Leaderboard ("Most Nights Survived"), Analytics funnels, stress testing, and launch thumbnail/icon A/B test.
