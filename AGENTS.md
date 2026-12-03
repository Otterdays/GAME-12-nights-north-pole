# AGENTS.md — Senior Director Briefing for *12 Nights at the North Pole*

> **Read this first.** This file is the universal onboarding brief for **any AI model or coding agent** (Antigravity, Claude, Codex/GPT, Gemini, DeepSeek, Qwen, Kimi, Cursor, Windsurf) and any human developer or artist working on this project.

---

## 1. Project North Star
- **Game:** *12 Nights at the North Pole* (Roblox — Co-op Atmospheric Blizzard Survival & Extraction, 1–6 players).
- **Elevator Pitch:** Santa vanished, the North Pole went dark, and an Endless Blizzard swallowed the valley. Players huddle around the last glowing **Outpost Hearth**, venture out in arctic Twilight to scavenge pine logs, enchanted coal, and fallen presents across concentric risk rings, and race back before Blizzard Night—when the **Corrupted Nutcracker** stalks anyone caught outside the firelight. Survive **12 escalating Nights** to ignite the Sky-Beacon and rescue Santa.
- **Structure:** players spawn in the **Workshop Square** hub (shops, Sled Docks, Hall of Lanterns); Sled Docks send parties to reserved **Outpost expedition** servers of the same place (see `docs/03` §2 Server Topology).
- **Commercial Goal:** Ship a studio-grade, high-retention holiday experience capturing December discovery + Dec 24–Jan 5 gift-card spending via fair, social monetization (*Self-Revive*, *Server-Wide Santa's Supply Drop*, *Starter Classes*, *VIP*), built on a winter-survival chassis that survives past Christmas into Chapter 2.

## 2. Vibe & Anti-Goals (Protect the Identity!)
- **Vibe:** **Cozy-dark holiday folklore** (*Don't Starve* / *Over the Garden Wall* / *99 Nights* energy). Warm golden cabin hearthlight vs. biting deep-blue snowstorm + glowing crimson Stalker eyes. PG-friendly tension, never gory.
- **Strict Anti-Goals — NEVER drift into:**
  - Bright rainbow plastic "Christmas Simulator" clutter or 14-button pop-up UI spam.
  - Cheap jump-scare gore horror or unplayable pitch-black darkness with unfair off-screen deaths.
  - Pay-to-win walls (solo F2P players must be able to beat Night 12 through skill).
  - Lore-dump text walls (show story through glowing landmarks, audio, and props).

---

## 3. Studio Bible Reading Map (Read Before Acting)
Always read the relevant chapter in `docs/` before making design, visual, or architectural changes:

| Before Working On... | Read First |
| :--- | :--- |
| New features, enemies, lore, UI copy, naming, map landmarks | [docs/01-STORY-AND-WORLD-BIBLE.md](./docs/01-STORY-AND-WORLD-BIBLE.md) |
| Lighting, Atmosphere, colors, 3D assets, VFX, audio, HUD, or `VIBE PASS` | [docs/02-ART-AUDIO-AND-VIBE-BIBLE.md](./docs/02-ART-AUDIO-AND-VIBE-BIBLE.md) |
| Editing `.luau` scripts, remotes, math, server/client boundaries | [docs/03-ARCHITECTURE-AND-CODEBASE.md](./docs/03-ARCHITECTURE-AND-CODEBASE.md) |
| Economy, ProfileStore saving, Robux passes/products, retention | [docs/04-MONETIZATION-AND-RETENTION.md](./docs/04-MONETIZATION-AND-RETENTION.md) |
| Picking the next milestone, task cards, or acceptance criteria | [docs/05-ROADMAP-AND-SPECS.md](./docs/05-ROADMAP-AND-SPECS.md) |
| Visual/3D craft passes, `./scripts/preview.sh`, or logging `0–10` ratings | [docs/06-VISUAL-RATINGS-LOG.md](./docs/06-VISUAL-RATINGS-LOG.md) |
| Quick 1-page overview & initial state/network tables | [docs/PRD.md](./docs/PRD.md) |

Specialized Roblox engineering playbooks also live in `.agents/plugins/roblox-master/skills/*/SKILL.md`.

---

## 4. Non-Negotiable Engineering Rules
1. **Modern `--!strict` Luau only:** Every `.luau` script starts with `--!strict`, uses `game:GetService("ServiceName")`, and **never** uses deprecated APIs (`wait`, `spawn`, `delay`, `BodyVelocity`, `Ray.new`, `Region3`, legacy `Chat`, or 2-arg `Instance.new("Part", parent)`).
2. **Zero-Trust Server Authority:** Clients send **intent** only; the server validates `typeof`, finite numbers (`x == x and math.abs(x) < math.huge`), integer/range bounds, distance, alive/downed state, ownership, and cooldowns.
3. **Pure Logic = Headless Lune Tests:** Put all gameplay formulas, economy calculations, and validation rules into pure Roblox-independent modules (`src/shared/SurvivalMath.luau`, etc.) and add unit tests in `scripts/test.luau`.
4. **Static Require Hygiene:** Write `require(Shared:WaitForChild("Config"))` (never cast the argument with `:: ModuleScript`) so `luau-lsp analyze` resolves all types statically against `sourcemap.json`.
5. **Memory & Lifecycle Hygiene:** Clean up every `RBXScriptConnection`, task, and per-player table entry on `Players.PlayerRemoving` / `CharacterRemoving`, and iterate `Players:GetPlayers()` after connecting `PlayerAdded`.
6. **Rojo Source of Truth:** Edit code in `src/`, never treat manual Roblox Studio script edits as canonical without syncing back to `src/`.

---

## 5. Master Trigger Word: `VIBE PASS`
If the user says **`VIBE PASS`** (or `DIRECTOR PASS` / `GAME FEEL PASS`), load `.agents/plugins/roblox-master/skills/roblox-vibe-pass/SKILL.md` and [docs/02-ART-AUDIO-AND-VIBE-BIBLE.md](./docs/02-ART-AUDIO-AND-VIBE-BIBLE.md), audit all 6 pillars (gameplay feel, theme cohesion, visuals/lighting, asset craft, VFX/SFX juice, UI-to-world harmony), and deliver a scored critique + top 5 80/20 upgrades (or immediately implement them if the user wrote **`VIBE PASS APPLY`**).

---

## 6. Required Verification Gate (Run Before Declaring Done)
Always run this exact verification command after editing code and ensure **0 errors, 0 warnings, and all tests green**:

```bash
export PATH="$HOME/.rokit/bin:$PATH"
./scripts/check.sh
rojo build -o 12-nights-north-pole.rbxl
```
