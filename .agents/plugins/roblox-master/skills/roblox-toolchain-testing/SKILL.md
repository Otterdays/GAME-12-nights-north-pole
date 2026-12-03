---
name: roblox-toolchain-testing
description: >-
  Run and maintain the modern external Roblox toolchain: Rokit, Rojo, pesde,
  luau-lsp, Selene, StyLua, Lune headless unit testing, Asphalt assets, and
  Open Cloud CI. Use when setting up a project, installing packages, fixing
  type/lint errors, or running automated tests.
---

# Roblox Toolchain & Automated Testing

Use external CLI tools to create a fast, deterministic self-correction loop before opening Roblox Studio.

## 1. Standard Tool Stack (`rokit.toml`)
- **`rokit`** — Manages pinned CLI binary versions per repository (`rokit install`).
- **`rojo`** — Syncs `src/` into Roblox Studio (`rojo serve`) or builds `.rbxl` / `.rbxm` files (`rojo build -o game.rbxl`).
- **`pesde`** — Modern Luau package manager (supports native `pesde` registry, Wally bridge, and Git deps).
- **`luau-lsp`** — Full static type-checker (`luau-lsp analyze`) using Roblox's official global type definitions + Rojo sourcemap.
- **`selene`** — Fast Luau linter catching unused variables, shadowing, and deprecated patterns.
- **`stylua`** — Deterministic code formatter.
- **`lune`** — Standalone Luau runtime for unit tests, build pipelines, and `.rbxl`/`.rbxm` manipulation without Studio.

## 2. Standard Verification Pipeline
Run this exact sequence after every meaningful edit (wrapped in `scripts/check.sh` in the starter template):

```bash
# 1. Generate fresh Rojo sourcemap for luau-lsp
rojo sourcemap default.project.json --output sourcemap.json

# 2. Format check
stylua --check src scripts

# 3. Lint
selene src

# 4. Strict type analysis (with Roblox type defs if downloaded)
luau-lsp analyze --sourcemap=sourcemap.json src

# 5. Headless unit tests via Lune
lune run scripts/test
```

If any step fails, **fix all reported issues in one pass** before re-running.

## 3. Fetching Roblox Global Type Definitions for `luau-lsp`
To enable full Roblox Engine API type checking offline in `luau-lsp analyze`:
```bash
curl -fsSL https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau -o globalTypes.d.luau
luau-lsp analyze --defs=globalTypes.d.luau --sourcemap=sourcemap.json src
```
Add `globalTypes.d.luau` and `sourcemap.json` to `.gitignore`.

## 4. Writing Lune-Testable Pure Logic
Design gameplay math, economy formulas, inventory reducers, combat damage calculators, and loot tables as **pure Luau modules** in `src/shared/` that do not depend on `game:GetService(...)`. That lets `lune run scripts/test` verify core game rules in milliseconds on Linux/macOS/Windows CI without booting Studio.

For integration tests that require real Roblox services (`DataStoreService`, `PhysicsService`, `Players`), use either:
- **Roblox Studio MCP playtest runner**, or
- **Roblox Open Cloud Luau Execution API** (`Sleitnick/rbxcloud` / CI script) to run tests headlessly against a staging place.
