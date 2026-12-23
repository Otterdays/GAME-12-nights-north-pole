<div align="center">

<img src="./assets/hero-banner.svg" alt="12 Nights At The North Pole — Cozy-dark Christmas folklore co-op blizzard survival game for Roblox" width="100%" />

# 12 Nights At The North Pole

**A cozy-dark Christmas folklore co-op blizzard survival & extraction game for Roblox (1–6 players).**

[![Version](https://img.shields.io/badge/Version-0.2.0-F59E0B?style=for-the-badge&labelColor=0B1320)](./wally.toml)
[![Platform](https://img.shields.io/badge/Roblox-Studio-10B981?style=for-the-badge&labelColor=0B1320&logo=roblox&logoColor=white)](https://create.roblox.com/)
[![Luau](https://img.shields.io/badge/Luau---!strict-38BDF8?style=for-the-badge&labelColor=0B1320&logo=lua&logoColor=white)](#tech-stack)
[![Rojo](https://img.shields.io/badge/Rojo-7.7.1-22D3EE?style=for-the-badge&labelColor=0B1320)](./rokit.toml)
<br />
[![Players](https://img.shields.io/badge/Co--op-1--6_Players-F43F5E?style=for-the-badge&labelColor=0B1320)](#highlights)
[![Stars](https://img.shields.io/github/stars/Otterdays/GAME-12-nights-north-pole?style=for-the-badge&labelColor=0B1320&color=F59E0B&logo=github&logoColor=white)](https://github.com/Otterdays/GAME-12-nights-north-pole/stargazers)
[![Last Commit](https://img.shields.io/github/last-commit/Otterdays/GAME-12-nights-north-pole?style=for-the-badge&labelColor=0B1320&color=10B981)](https://github.com/Otterdays/GAME-12-nights-north-pole/commits/main)

<p align="center">
  <a href="#highlights">Highlights</a> &nbsp;·&nbsp;
  <a href="#preview">Preview</a> &nbsp;·&nbsp;
  <a href="#how-it-works">How It Works</a> &nbsp;·&nbsp;
  <a href="#quick-start">Quick Start</a> &nbsp;·&nbsp;
  <a href="#controls">Controls</a> &nbsp;·&nbsp;
  <a href="#project-structure">Structure</a> &nbsp;·&nbsp;
  <a href="#documentation">Docs</a>
</p>

</div>

---

Santa vanished, the North Pole went dark, and an Endless Blizzard swallowed the valley. Spawn in **Workshop Square**, board a **Sled Dock** to reach the **Outpost**, huddle around the last glowing **Hearth**, scavenge fuel and fallen presents during Twilight, and race back before Blizzard Night—when **The Corrupted Nutcracker** stalks anyone caught outside the firelight. Survive **12 escalating Nights** to ignite the Sky-Beacon and rescue Santa.

## Highlights

| Feature | What It Delivers |
| :--- | :--- |
| **Workshop Square Hub** | Social spawn square with **Lone Sled** and **Docks I–III** (1–6 players), **Tinker's Workbench** upgrades, **Lantern Maker** cosmetics, and the **Hall of Lanterns** leaderboard. |
| **Hearthside Lobby & Extraction** | Ring the **Departure Bell** (`5s` countdown when all scouts are ready, `30s` if partial) and ride the **Return Sled** back between runs with Bells and upgrades saved. |
| **Risk-Ring Scavenging** | Push deeper from **Frozen Pine Logs** (near) → **Enchanted Coal** (mid) → **Fallen Presents** (deep forest) for higher fuel yield and **Bells**. |
| **Blizzard Night & The Stalker** | Feed the **Hearth** to restore firelight and repel **The Corrupted Nutcracker** (24-bone Motor6D rig with 60 fps client animation) outside the golden safe ring. |
| **Lantern Mechanics** | Toggle your **Lantern** to cut through heavy fog and reduce cold drain by `38%`. |
| **Zero-Trust Strict Luau** | Server-authoritative `--!strict` codebase with ProfileStore persistence, Rojo sync, and headless Lune unit tests. |

## Preview

Rendered offline directly from the procedural builders via `./scripts/preview.sh`:

| Workshop Square Spawn | Outpost Cabin & Hearth | The Corrupted Nutcracker |
| :---: | :---: | :---: |
| <img src="./assets/preview-hub.png" alt="Workshop Square hub spawn view under aurora borealis" width="280" /> | <img src="./assets/preview-outpost.png" alt="Outpost cabin with glowing hearth brazier and bell" width="280" /> | <img src="./assets/preview-nutcracker.png" alt="The Corrupted Nutcracker stalker in snowy pines" width="280" /> |

## How It Works

A single Roblox place serves dual roles based on server type (and boots both zones together in Studio Mode for seamless playtesting):

```mermaid
flowchart LR
    Hub["Workshop Square (Hub)"] --> Dock["Sled Dock (1–6 Players)"]
    Dock --> Hearth["Outpost Hearthside (Lobby)"]
    Hearth --> Bell["Ring Departure Bell"]
    Bell --> Twilight["Twilight Scavenge (Risk Rings)"]
    Twilight --> Night["Blizzard Night (Repel Stalker)"]
    Night -->|"Survive Night 1–11"| Twilight
    Night -->|"Survive Night 12"| Victory["Sky-Beacon Victory"]
    Victory --> Return["Return Sled (Bank Bells)"]
    Return --> Hub
```

## Quick Start

### Prerequisites

- **Roblox Studio** (Windows, macOS, or Linux via `flatpak run org.vinegarhq.Vinegar`)
- **[Rokit](https://github.com/rojo-rbx/rokit)** — installs the pinned toolchain from [`rokit.toml`](./rokit.toml) (`rojo`, `wally`, `selene`, `stylua`, `luau-lsp`, `lune`)

### Build & Play Standalone (`.rbxl`)

```bash
export PATH="$HOME/.rokit/bin:$PATH"
rokit install
wally install
rojo build -o 12-nights-north-pole.rbxl
```

Open `12-nights-north-pole.rbxl` in Roblox Studio (**File → Open from File...**) and press **Play (F5)**.

<details>
<summary><strong>Live-Sync Development (<code>rojo serve</code>)</strong></summary>

```bash
export PATH="$HOME/.rokit/bin:$PATH"
rokit install
wally install
rojo serve
```

Open a blank Baseplate in Roblox Studio, open the **Rojo** plugin, and click **Connect** (`localhost:34872`).

</details>

## Controls

| Action | Input |
| :--- | :--- |
| **Move** | `WASD` |
| **Interact / Scavenge / Feed Hearth / Ring Bell** | `E` or on-screen Tap Prompt |
| **Toggle Lantern** | `F`, Gamepad `Y`, or on-screen Lantern button |

## Tech Stack

| Layer | Technology |
| :--- | :--- |
| **Language** | Strict Luau (`--!strict`) |
| **Networking** | [`src/shared/Net.luau`](./src/shared/Net.luau) remote abstraction |
| **Persistence** | Wally `lm-loleris/profilestore@1.0.3` (`ServerPackages/`, git-ignored) |
| **Sync & Build** | Rojo `7.7.1` ([`default.project.json`](./default.project.json)) |
| **Quality Gate** | StyLua `2.6.0`, Selene `0.32.0`, `luau-lsp` `1.68.1`, Lune `0.11.1` |

### Server Topology

- **Hub Server:** Public/private join running `HubBuilder`, `HubService`, `DockService`, `ShopService`, and `LeaderboardStore`.
- **Expedition Server:** Reserved server created by Sled Dock teleports running `WorldBuilder`, `SurvivalService`, `LobbyService`, `GatheringService`, and `StalkerService`.
- **Studio Mode:** Boots both zones locally in one server so the full Hub → Expedition → Return loop runs without live teleports.

## Verification

Run the full quality gate (Rojo sourcemap, StyLua format check, Selene lint, `luau-lsp analyze`, and headless Lune unit tests):

```bash
export PATH="$HOME/.rokit/bin:$PATH"

./scripts/check.sh                       # Full lint, typecheck & Lune unit test suite
rojo build -o 12-nights-north-pole.rbxl  # Rebuild standalone place file
./scripts/preview.sh                     # Export scene via Lune & render 3D diagnostic views
```

## Project Structure

```text
12-nights-north-pole/
├── assets/                          # Hero banner (hero-banner.svg) & preview renders
├── docs/                            # Studio Bible (01–06) and PRD.md
├── scripts/                         # check.sh, test.luau, preview.sh, export/render tools
├── src/
│   ├── client/                      # HUD, Atmosphere, Audio, Shop, StalkerAnimator, UiKit
│   ├── server/                      # Hub/Outpost builders, Survival, Stalker, Data, Docks
│   └── shared/                      # Config, Net, Types, Topology, pure Lune-tested math
├── AGENTS.md                        # Master engineering & creative brief
├── CLAUDE.md                        # Claude agent entrypoint (references AGENTS.md)
├── GEMINI.md                        # Gemini agent entrypoint (references AGENTS.md)
├── default.project.json             # Rojo DataModel mapping
├── rokit.toml                       # Pinned toolchain versions
├── selene.toml                      # Selene lint configuration
├── stylua.toml                      # StyLua formatting configuration
└── wally.toml                       # Wally package manifest (ProfileStore)
```

## Documentation

| Document | Scope |
| :--- | :--- |
| [`AGENTS.md`](./AGENTS.md) | Master engineering rules, vibe guardrails, and verification gate |
| [`docs/PRD.md`](./docs/PRD.md) | One-page vertical-slice PRD, state ownership, and exploit mitigations |
| [`docs/01-STORY-AND-WORLD-BIBLE.md`](./docs/01-STORY-AND-WORLD-BIBLE.md) | Lore, landmarks, naming, and tone |
| [`docs/02-ART-AUDIO-AND-VIBE-BIBLE.md`](./docs/02-ART-AUDIO-AND-VIBE-BIBLE.md) | Lighting, 60/30/10 palette, VFX, audio, and HUD rules |
| [`docs/03-ARCHITECTURE-AND-CODEBASE.md`](./docs/03-ARCHITECTURE-AND-CODEBASE.md) | Server topology, remotes, math modules, and boundaries |
| [`docs/04-MONETIZATION-AND-RETENTION.md`](./docs/04-MONETIZATION-AND-RETENTION.md) | Economy, ProfileStore schema, passes/products, and retention |
| [`docs/05-ROADMAP-AND-SPECS.md`](./docs/05-ROADMAP-AND-SPECS.md) | Milestones, task cards, and acceptance criteria |
| [`docs/06-VISUAL-RATINGS-LOG.md`](./docs/06-VISUAL-RATINGS-LOG.md) | 3D craft passes and visual ratings log |

## License

No `LICENSE` file has been added to this repository yet. All rights reserved by default until a license is chosen.

---

<div align="center">
  <sub><a href="#12-nights-at-the-north-pole">Back to top ↑</a></sub>
</div>
