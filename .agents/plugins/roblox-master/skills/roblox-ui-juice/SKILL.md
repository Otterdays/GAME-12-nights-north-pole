---
name: roblox-ui-juice
description: >-
  Build responsive, code-first Roblox UI (Vide or Fusion) and high-craft game feel
  (springs, tweens, VFX, SFX, camera shake, hitstop, mobile/console/PC ergonomics).
  Use when creating HUDs, menus, inventories, shops, or polishing game feel.
---

# Roblox UI & Game Feel ("Juice")

Agents excel at **code-driven declarative UI** (`Vide` or `Fusion`) because every layout, state binding, and animation lives in readable, version-controlled `.luau` files instead of opaque Studio property trees.

## 1. Code-First Reactive UI (`Vide` / `Fusion`)
- Prefer **Vide** (`centau/vide`) for minimal, ultra-fast fine-grained reactivity, or **Fusion** (`Elttob/Fusion`) for built-in spring/tween motion objects.
- Keep a single `Theme.luau` module defining palette tokens, typography (`Enum.Font.GothamMedium` / `BuilderSans`), corner radii, stroke weights, and spacing so every screen looks cohesive.
- Separate **State/Store** (reactive sources updated from server remotes) from **Presentational Components** (pure functions returning `Instance`s).

## 2. Cross-Platform Ergonomics (Mobile + PC + Console)
Over half of Roblox players are on phones and tablets. Enforce these defaults on every UI:
- **ScreenGui settings**: Always set `ResetOnSpawn = false`, `IgnoreGuiInset = true` (for full-bleed overlays/backdrops), and `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`.
- **Safe scaling**: Use `Scale` + `UIAspectRatioConstraint` + `UISizeConstraint` (min/max pixel bounds) or a single `UIScale` driven by viewport size—never hardcode 1080p pixel coordinates that overflow a 390×844 phone screen.
- **Touch targets**: Minimum `48×48` logical pixels for interactive mobile buttons; leave generous corner padding away from Roblox's topbar (`TopbarInset`) and mobile thumbstick/jump zones.
- **Gamepad readiness**: Set `Selectable = true` on interactive buttons and `GuiService.SelectedObject` when opening modal menus for console players.
- **Text readability**: Enable `TextScaled = true` paired with `UITextSizeConstraint` (`MinTextSize`, `MaxTextSize`) and subtle `UIStroke` over busy 3D backgrounds.

## 3. Game Feel ("Juice") Checklist
Great Roblox games *feel* electric within the first 5 seconds. Whenever implementing a player action (hit, jump, collect, purchase, level-up), layer at least 3 channels of feedback:

1. **Motion**: Spring overshoot on button presses (`1.0 → 0.92 → 1.04 → 1.0`), floating damage/coin numbers with upward arc + fade, subtle recoil/squash-and-stretch.
2. **Audio**: Play `Sound`s with slight `PlaybackSpeed` randomization (`math.random(94, 106) / 100`) so rapid pickups/hits never sound robotic. Route sounds through `SoundGroup`s (`SFX`, `Music`, `UI`).
3. **Visual VFX**: Short-lived `ParticleEmitter:Emit(count)` bursts (never leave `Enabled = true` on one-shot impacts), brief `Highlight` flash on enemy hit, `Beam` or `Trail` on fast attacks.
4. **Camera**: Subtle damped trauma-based camera shake (clamped, toggleable for accessibility) and brief FOV punch (`70 → 76 → 70`) on dashes or critical hits.
5. **Anticipation & Response**: Play client-side local feedback **immediately** on input (zero perceived latency), then reconcile smoothly with server confirmation.
