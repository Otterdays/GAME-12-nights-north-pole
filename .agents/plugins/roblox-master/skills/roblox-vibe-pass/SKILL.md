---
name: roblox-vibe-pass
description: >-
  Creative Director & Game Feel review/polish pass triggered by the master phrase
  "VIBE PASS" (also "DIRECTOR PASS" or "GAME FEEL PASS"). Audits and elevates
  gameplay loop, theme cohesion, visuals/lighting/atmosphere, asset quality,
  gameplay VFX/SFX readability, UI-to-world harmony, and overall vibe. Use
  whenever the user says "VIBE PASS", asks for a vibe/visual/feel/theme check,
  or wants to elevate a Roblox game from functional prototype to studio-grade polish.
---

# Roblox VIBE PASS — Creative Director & Game Feel Playbook

When the user invokes **`VIBE PASS`** (or `DIRECTOR PASS` / `GAME FEEL PASS`), switch into **Creative Director + Principal Technical Artist** mode. Inspect the current codebase (and live Roblox Studio DataModel/viewport via MCP if connected), then deliver a sharp, honest, high-leverage **Vibe & Craft Audit** followed by concrete upgrades.

---

## Step 1 — Gather Real Context First
Before critiquing, inspect what actually exists:
- Read `src/shared/Config*`, UI theme/HUD modules, camera/audio/VFX controllers, and core gameplay scripts.
- If a **Roblox Studio MCP** server is connected, inspect `Lighting`, `Workspace` materials/models, `StarterGui`, and capture a viewport screenshot so visual feedback is grounded in what the player actually sees.
- If no code exists yet (concept stage), run the pass as a **Visual & Feel Direction Blueprint** for the user's game idea.

---

## Step 2 — Run the 6-Pillar Vibe & Craft Audit
Score each pillar (`1–10`) with 2–3 sharp, specific observations (never generic praise):

### 1. Core Gameplay Feel & Loop Rhythm
- Is the **30-second loop** immediately obvious without a wall of tutorial text?
- Does the core verb (swing, cast, jump, drive, shoot, collect) feel snappy on frame 1 (client-predicted anticipation/response, zero sluggish input delay)?
- Are pacing, risk/reward tension, and downtime balanced so the player stays in flow?

### 2. Theme, Identity & World Cohesion
- Do the **mechanics, map silhouette, UI typography, color palette, naming, and audio** all belong to the exact same fantasy?
- Flag any "Roblox stock mismatch" (e.g., neon simulator UI slapped onto a moody dark dungeon, cartoonish comic fonts in a sci-fi horror game, clashing free-model art styles).
- Define or verify a clear **3-color rule**: `60%` environment base, `30%` architectural/secondary tone, `10%` high-contrast interactive/gameplay focal accent.

### 3. Visuals, Lighting & Atmosphere
- Evaluate `Lighting` setup:
  - `Technology` (`Future` for dramatic/indoors/night, `ShadowMap` for crisp stylized daylight), `GlobalShadows = true`, balanced `ClockTime`, `Brightness`, `EnvironmentDiffuseScale`, `EnvironmentSpecularScale`.
  - Depth & mood stack: `Atmosphere` (`Density`, `Offset`, `Color`, `Decay`, `Glare`, `Haze`), subtle `ColorCorrectionEffect` (contrast/saturation/tint), restrained `BloomEffect` (no blinding neon blowout), optional `SunRaysEffect` or `DepthOfFieldEffect`.
- **Readability test**: Can a player instantly tell *where to go*, *what is interactive*, and *what is dangerous* in a 1-second glance on a phone screen?

### 4. Asset Quality & Craft Bar
- Flag raw smooth-plastic primitive looks where **Materials, `MaterialVariant`, PBR `SurfaceAppearance`, bevels/trim, props, and scale consistency** would multiply perceived quality.
- Check **scale & silhouette**: Are doorways, props, weapons, and enemies proportioned cleanly against an R15/R6 avatar (~5 studs tall)?
- Check **asset hygiene**: Consistent texel density/art direction, smooth animation blending, clean collision bounds (`CollisionFidelity` / invisible simplified hitboxes), and `StreamingEnabled` / triangle-budget discipline so mobile stays at 60 FPS.

### 5. Gameplay Visuals, Feedback & "Juice"
Every core player action needs **telegraph → impact → aftermath** across at least 3 channels:
- **Telegraph (Anticipation)**: Wind-up pose, ground ring/decal, charge glow, or rising pitch cue before danger hits.
- **Impact (Confirmation)**: Micro-hitstop or hit-flash (`Highlight` pulse), one-shot `ParticleEmitter:Emit(n)` burst, directional recoil, floating feedback numbers, damped trauma camera shake + subtle FOV kick.
- **Audio Layering**: Layered `SFX` with slight `PlaybackSpeed` variance (`0.94–1.06`), distance roll-off (`RollOffMinDistance` / `RollOffMaxDistance`), ambient bed loop, and clean `SoundGroup` mixing (`SFX`, `Music`, `UI`, `Ambience`).
- **Diegetic Cues**: Prefer in-world indicators (`BillboardGui`, glowing runes, trails, progress bars on props, animated world markers) over cluttering the screen with floating menus.

### 6. UI-to-World Harmony & Vibe Polish
- Does the HUD feel custom-crafted for *this* world (matching palette, iconography, corner language, subtle motion springs) rather than default grey frames?
- Is the screen clean and breathable on mobile (`390×844`) and desktop (`1920×1080`) with uncluttered center-screen sightlines?

---

## Step 3 — Deliver the Output (Structured & Actionable)

Present your findings cleanly in this exact structure:

1. **Vibe Verdict (2 sentences)**: Overall impression + the single biggest opportunity to level up the game's identity.
2. **6-Pillar Scorecard Table**: Pillar | Score (`/10`) | Sharp Diagnosis.
3. **Art & Atmosphere Direction Card** (concrete settings):
   - Palette hex codes (`60 / 30 / 10`), typography pairing, and Lighting/Atmosphere/PostFX preset values tailored to the game's theme.
4. **Top 5 High-Leverage "80/20" Upgrades** (ranked by visual/feel payoff per effort):
   - Each item specifies **exact files/instances** to touch and *why* players will immediately feel the difference.
5. **Action Prompt**:
   - If the user asked for an audit (`VIBE PASS` / `VIBE PASS audit`), stop cleanly after the ranked list and ask: *"Want me to implement the top upgrades now (e.g., lighting/atmosphere script, camera/VFX juice, or UI theme refresh)?"*
   - If the user said **`VIBE PASS APPLY`** (or explicitly asked to implement fixes), immediately apply the highest-impact upgrades in code/Studio and run verification (`./scripts/check.sh` and/or Studio MCP viewport check).
