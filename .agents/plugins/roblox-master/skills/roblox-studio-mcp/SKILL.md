---
name: roblox-studio-mcp
description: >-
  Operate Roblox Studio through official or community MCP servers: inspect the live
  DataModel, edit scripts/properties safely, run playtests, read Output logs, and
  capture viewport screenshots. Use whenever a Roblox Studio MCP server is active
  in the session.
---

# Operating Roblox Studio via MCP

When connected to a Roblox Studio MCP server (Roblox's official built-in MCP server, `Chrrxs/robloxstudio-mcp`, `jundayoo/roblox-studio-ultimate-mcp`, `boshyxd/robloxstudio-mcp`, or `EL4CTEO/rbx-studio-mcp`), follow this disciplined workflow so edits stay clean, reversible, and verifiable.

## 1. Rojo vs. Direct MCP Source-of-Truth Rule
Before editing any script, check whether the project uses **Rojo** (`default.project.json` exists):
- **Rojo project**: Edit `.luau` files on the local filesystem (so Git stays the source of truth) and let Rojo live-sync into Studio. Use Studio MCP for **DataModel inspection, 3D scene/terrain/lighting placement, playtesting, runtime evaluation, Output log inspection, and screenshots**.
- **Studio-only project (no Rojo)**: Use MCP script/instance tools directly, and keep edits modular and minimal.

## 2. Inspect Before Mutating
1. Read the target hierarchy first (e.g., `Workspace`, `ServerScriptService`, `ReplicatedStorage`, `StarterGui`, `Lighting`) so you never duplicate instances or clobber existing objects.
2. Check existing attributes, tags, and script names before creating new ones.
3. Prefer batching related structural edits cleanly rather than dozens of noisy piecemeal mutations.

## 3. Automated Playtest Verification Loop
After implementing a feature or UI change, run a closed verification loop whenever your MCP server exposes playtest/console/screenshot tools:

1. **Start Playtest** (or run server/client verification script).
2. **Read Output Console**: Check for any `Error` or `Warning` lines (red/yellow output). Zero runtime errors is the baseline bar.
3. **Verify State**: Execute a small read-only diagnostic check (e.g., verify expected services initialized, player profile loaded, expected UI mounted).
4. **Visual Check (if supported)**: Capture a viewport screenshot after UI or 3D level changes and inspect it for clipping, overlapping HUD elements, broken lighting, or misaligned parts.
5. **Stop Playtest** cleanly before making the next round of edits (changes made during Play mode are discarded on Stop!).

## 4. Safety Guardrails
- Never run destructive bulk wipes (`workspace:ClearAllChildren()`) without explicit user confirmation.
- Never hardcode API keys, Open Cloud secrets, or webhooks inside `ReplicatedStorage` or `StarterPlayerScripts`.
- If the MCP connection drops or times out, inform the user clearly (Studio may be paused, unfocused, or in a modal dialog) instead of retrying blindly.
