---
name: roblox-architect
description: >-
  Design Roblox games from concept to production architecture: vertical-slice PRDs,
  core 30-second game loops, Rojo DataModel layouts, client-server boundaries, and
  choosing OOP vs ECS (jecs). Use when starting a new Roblox game, planning a major
  system, or restructuring an existing codebase.
---

# Roblox Game Architect

Use this skill whenever designing a new Roblox experience, breaking down a feature into milestones, or laying out a Rojo repository.

## 1. Vertical-Slice First (Anti-Spaghetti Rule)
Never attempt to implement an entire game in one shot. Break every game into testable vertical slices:

1. **Slice 0 — Bootable Skeleton**: `rokit.toml`, `default.project.json`, strict `.luaurc`, bootstrap server/client entry points, passing `check.sh`.
2. **Slice 1 — Core 30-Second Loop (Greybox)**: Movement/action + one primary objective + clear feedback + win/reset cycle. Zero cosmetics, zero shop.
3. **Slice 2 — Persistence & Progression**: `ProfileStore` save/load, currency/XP/unlocks, server-validated upgrades.
4. **Slice 3 — Juice, Audio, & Responsive UI**: Mobile/console/PC HUD (`Vide`/`Fusion`), VFX/SFX, hitstop/tweens, onboarding tutorial.
5. **Slice 4 — Retention, Monetization, & Live-Ops**: Daily rewards, idempotent `ProcessReceipt` dev products, analytics events, stress testing.

## 2. Standard Rojo Directory Layout
Organize projects so client/server boundaries are impossible to violate accidentally:

```text
src/
├── shared/                   # Syncs -> ReplicatedStorage.Shared (pure, client-safe)
│   ├── Config/               # Immutable balance tables, item catalogs, constants
│   ├── Types.luau            # Shared Luau type exports
│   ├── Net/                  # Generated Blink/Zap client+server modules or remote wrappers
│   └── Util/                 # Pure math, formatting, Trove helpers
├── server/                   # Syncs -> ServerScriptService.Server (authoritative)
│   ├── init.server.luau      # Deterministic service boot order (Init -> Start)
│   ├── Services/             # Domain services (DataService, CombatService, EconomyService)
│   └── Systems/              # ECS systems (if using Jecs)
└── client/                   # Syncs -> StarterPlayer.StarterPlayerScripts.Client
    ├── init.client.luau      # Deterministic controller boot order
    ├── Controllers/          # InputController, CameraController, AudioController
    └── UI/                   # Vide / Fusion components & root HUD
```

### Deterministic Bootstrap Pattern
Prefer a clean two-phase bootstrap (`Init()` then `Start()`) over tangled circular `require()` calls:
- **Phase 1 (`Init`)**: Each service/controller registers internal state and creates remotes/signals without calling into other services' live methods.
- **Phase 2 (`Start`)**: Each service/controller connects `Players.PlayerAdded`, `RunService.Heartbeat`, and cross-service listeners safely.

## 3. Architecture Choice: Services vs. ECS (`jecs`)
- **Service-Oriented Modules (default)**: Best for obbies, tycoons, simulators, social RP, round-based minigames, and small-to-medium projects. Simple to read, type-check, and debug.
- **ECS with `Ukendio/jecs`**: Choose when the game simulates **100+ dynamic entities** with composable traits (tower defense waves, bullet-hell, vampire-survivors, RTS units, status-effect-heavy RPGs). Keep pure ECS world state in `src/server/Systems/` and replicate diffs cleanly to clients.

## 4. Mini-PRD Template (Write Before Coding Big Features)
Before writing code for a new game or major feature, produce a tight 1-page design note covering:
- **Fantasy & 30-Second Core Loop**: What does the player do every 10–30 seconds?
- **State Ownership Table**: Every piece of state → Owner (`Server` vs `Client-predicted` vs `Client-cosmetic`) → Persistence (`ProfileStore` vs `Session`).
- **Network Contract**: List of client-to-server intents and server-to-client broadcasts with payload types.
- **Failure & Exploit Modes**: Top 3 ways a malicious client could abuse this feature, and the exact server check that blocks each.
- **Acceptance Criteria**: Concrete observable checks in Studio / Lune tests.
