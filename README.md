# 12 Nights At The North Pole

> A cozy-dark Christmas folklore co-op blizzard survival & extraction game for Roblox (1–6 players).

Santa vanished, the North Pole went dark, and an Endless Blizzard swallowed the valley. Players spawn in **Workshop Square**, board a **Sled Dock** to reach the **Outpost**, huddle around the last glowing **Outpost Hearth**, venture into the snowstorm during Twilight to scavenge fuel and fallen presents, and race back before Blizzard Night—when **The Corrupted Nutcracker** stalks anyone caught outside the firelight. Survive **12 escalating Nights** to ignite the Sky-Beacon and rescue Santa.

---

## Core Gameplay & Features

- **Workshop Square (Spawn Hub):**
  - Board a **Sled Dock** on the east side (**Lone Sled** for solo, **Docks I–III** for up to 6 players) to launch an expedition.
  - Spend earned **Bells** at **Tinker's Workbench** (permanent upgrades) and the **Lantern Maker** (lantern color cosmetics) on the west side.
  - Check the **Hall of Lanterns** leaderboard for top scouts.
- **Hearthside Lobby & Departure:**
  - Every expedition begins at the **Hearthside** around the cabin fire.
  - Ring the **Departure Bell** at the north gate to ready up (`5s` countdown when all scouts are ready, `30s` if partial).
  - Ride the **Return Sled** back to Workshop Square between runs with Bells and upgrades saved.
- **Twilight Scavenging (Risk Rings):**
  - **Frozen Pine Logs** (near ring) — reliable baseline hearth fuel.
  - **Enchanted Coal** (mid ring) — higher-value fuel.
  - **Fallen Presents** (deep forest) — highest fuel yield and **Bells** reward.
- **Blizzard Night & The Stalker:**
  - Feed the **Hearth** to restore firelight, warm up rapidly, bank **Bells**, and repel **The Corrupted Nutcracker** outside the golden safe ring.
  - Use your **Lantern** to cut through heavy fog and reduce cold drain by 38%.

### Controls
- **Interact / Scavenge / Feed Hearth / Ring Bell:** `E` or on-screen Tap Prompt
- **Move:** `WASD`
- **Toggle Lantern:** `F`, Gamepad `Y`, or on-screen Lantern button

---

## Usage & Installation

### Prerequisites
- **Roblox Studio** (Windows, macOS, or Linux via `flatpak run org.vinegarhq.Vinegar`)
- **[Rokit](https://github.com/rojo-rbx/rokit)** — installs the pinned toolchain from `rokit.toml` (`rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`)

### Option 1 — Build & Play Locally (Standalone `.rbxl`)
1. Install the pinned toolchain and Wally packages:
   ```bash
   export PATH="$HOME/.rokit/bin:$PATH"
   rokit install
   wally install
   ```
2. Build the Roblox place file:
   ```bash
   rojo build -o 12-nights-north-pole.rbxl
   ```
3. Open `12-nights-north-pole.rbxl` in Roblox Studio (**File → Open from File...**) and press **Play (F5)**.

### Option 2 — Live-Sync Development (`rojo serve`)
1. Install the toolchain and dependencies (first time only):
   ```bash
   export PATH="$HOME/.rokit/bin:$PATH"
   rokit install
   wally install
   ```
2. Start the Rojo live-sync server:
   ```bash
   rojo serve
   ```
3. Open a blank Baseplate in Roblox Studio, open the **Rojo** plugin, and click **Connect** (`localhost:34872`).

### Verification & Diagnostic Commands
```bash
export PATH="$HOME/.rokit/bin:$PATH"

./scripts/check.sh                       # Rojo sourcemap + StyLua + Selene + luau-lsp + Lune unit tests
rojo build -o 12-nights-north-pole.rbxl  # Rebuild standalone place file
./scripts/preview.sh                     # Export scene via Lune & render 3D diagnostic views (Blender + Pillow)
```

---

## Technicals & Architecture

### Tech Stack
- **Language:** Strict Luau (`--!strict`)
- **Networking:** `src/shared/Net.luau` remote abstraction (designed for typed buffer swap)
- **Packages:** Wally (`lm-loleris/profilestore@1.0.3` into `ServerPackages/`, git-ignored)
- **Sync & Build:** Rojo (`default.project.json`)
- **Verification:** StyLua, Selene, `luau-lsp`, and Lune headless unit tests (`scripts/test.luau`)

### Server Topology (Single Place, Dual Role)
- **Expedition Server:** Reserved server created by Sled Dock teleports; runs `WorldBuilder`, `SurvivalService`, `LobbyService`, `GatheringService`, and `StalkerService`.
- **Hub Server:** Normal public/private join; runs `HubBuilder`, `HubService`, `DockService`, `ShopService`, and `LeaderboardStore`.
- **Studio Mode:** Boots both zones locally in one server so the full loop (Hub → Sled Dock → Hearthside → Nights 1–12 → Return Sled) can be playtested without live teleports.

### Repository Layout
- `AGENTS.md` — Master engineering & creative brief (also referenced by `CLAUDE.md`, `GEMINI.md`, and `.cursorrules`)
- `docs/` — Studio Bible (`01-STORY-AND-WORLD-BIBLE.md` through `06-VISUAL-RATINGS-LOG.md`, plus `PRD.md`)
- `scripts/` — Toolchain checks (`check.sh`), Lune unit tests (`test.luau`), and 3D preview pipeline (`export_scene.luau`, `preview.sh`, `render_scene.py`)
- `src/client/` — Presentation, HUD (`HudController.luau`, `HubHudController.luau`, `ShopController.luau`, `UiKit.luau`), lighting/VFX (`AtmosphereController.luau`), and spatial audio (`AudioController.luau`)
- `src/server/` — Zero-trust authoritative game loop, procedural builders (`HubBuilder.luau`, `WorldBuilder.luau`, `BuildKit.luau`), and ProfileStore persistence (`DataService.luau`, `LeaderboardStore.luau`)
- `src/shared/` — Client-safe config (`Config.luau`), types (`Types.luau`), remotes (`Net.luau`), and pure Lune-tested math (`LobbyMath.luau`, `SurvivalMath.luau`, `Topology.luau`, `UpgradeMath.luau`)
