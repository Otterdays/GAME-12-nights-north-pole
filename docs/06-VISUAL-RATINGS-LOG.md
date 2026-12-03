# 06 — Visual Craft & Vibe Ratings Log

> **Audience:** Any AI agent or developer editing world geometry (`BuildKit`, `HubBuilder`, `WorldBuilder`, `StalkerService`, `GatheringService`), lighting/atmosphere, or running a **`VIBE PASS`**.
> **Rule:** After every visual/asset change, run `./scripts/preview.sh`, inspect `preview/contact_sheet.png` (and individual shots in `preview/`), and **append a new dated pass** below with honest `0–10` ratings and concrete next fixes.

---

## How to Run the Visual Critique Loop

```bash
./scripts/preview.sh
```

1. `scripts/export_scene.luau` runs the real `HubBuilder`, `WorldBuilder`, and `StalkerService` modules headlessly via Lune (`@lune/roblox`) and writes `preview/scene.json`.
2. `scripts/render_scene.py` renders 6 diagnostic camera views in Blender Cycles (`01_hub_spawn_pov` through `06_nutcracker`) and stitches `preview/contact_sheet.png`.
   - For fast partial re-renders: `blender --background --python scripts/render_scene.py -- --only=01,05`
3. Inspect the renders, score every shot honestly (`0–10`), fix anything below `8.0`, and log the pass below.

### Rating Scale (`0–10`)
- **0–4:** Raw greybox / broken framing / visual bugs / clashing colors.
- **5–6:** Functional placeholder; silhouette readable but blocky, flat, or sparse.
- **7:** Solid indie Roblox craft; cohesive palette and layout, minor rough edges.
- **8:** High-craft stylized Roblox; strong silhouettes, layered lighting, atmospheric depth, zero obvious flaws.
- **9–10:** Studio-grade / thumbnail-worthy; unmistakable identity, rich foreground-midground-background storytelling, tight polish.

---

## Score Trend Summary

### 6 Rendered Camera Shots

| Shot | Baseline (Studio) | Pass 1 (2026-11-28) | Pass 2 (2026-11-28) | Hydrogen 5-Agent Consensus (2026-11-28) | Pass 3 — Hydrogen 3-Agent Consensus (2026-11-28) | Target |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: |
| **1. Hub Spawn POV** | `4.5` | `7.0` | **8.5** | `6.8` (`27.0 / 4 = 6.75`) | **7.2** (`21.5 / 3 = 7.17`, `+0.4`) | `9.0+` |
| **2. Hub Overview** | `4.5` | `6.5` | **8.0** | `6.6` (`26.4 / 4 = 6.60`) | **7.2** (`21.7 / 3 = 7.23`, `+0.6`) | `9.0+` |
| **3. Market Stalls** | `5.0` | `8.0` | **8.5** | `6.6` (`26.5 / 4 = 6.625`) | **7.0** (`20.9 / 3 = 6.97`, `+0.4`) | `9.0+` |
| **4. Sled Docks** | `5.0` | `7.5` | **8.5** | `6.3` (`25.2 / 4 = 6.30`) | **7.2** (`21.5 / 3 = 7.17`, `+0.9`) | `9.0+` |
| **5. Outpost Cabin** | `5.0` | `7.0` | **7.5** | `5.2` (`20.9 / 4 = 5.225`) | **7.2** (`21.5 / 3 = 7.17`, `+2.0`) | `9.0+` |
| **6. Corrupted Nutcracker** | `4.0` | `8.5` | **9.0** | `4.8` (`19.2 / 4 = 4.80`) | **7.4** (`22.1 / 3 = 7.37`, `+2.6`) | `9.5` |
| **Average** | **4.7 / 10** | **7.4 / 10** | **8.3 / 10** | **6.1 / 10** (`36.30 / 6 = 6.05`) | **7.2 / 10** (`43.07 / 6 = 7.18`, **`+1.1`**) | **9.0+ / 10** |

### 6 VIBE PASS Pillars

| Pillar | Pre-VIBE PASS | Post-VIBE PASS + Craft Pass 2 | Notes |
| :--- | :---: | :---: | :--- |
| **1. Core Gameplay Feel & Loop** | `7.5` | **8.2** | Added Hearth compass, tweened bars, counter pop juice, Regroup button. |
| **2. Theme & World Cohesion** | `8.5` | **9.2** | Removed red neon from friendly arches/eaves; added Ring 4 crashed sleigh + alpine village dressing. |
| **3. Visuals, Lighting & Atmosphere** | `6.5` | **8.5** | Arctic blue-hour twilight (`ClockTime 17.75`), wind-slanted Blizzard snow, firelight flicker, starry `Sky` + `SunRaysEffect`. |
| **4. Asset Quality & Craft Bar** | `5.0` | **8.3** | Conical snow-capped pines, wrought-iron lampposts + string lights, Tudor Workshop + stepped Beacon, Nordic Sled Docks, 9-stud Nutcracker. |
| **5. Gameplay VFX, Feedback & Audio** | `4.5` | **7.0** | Added local `LootCollected`/`StalkerRepel`/`Victory` bursts, hit flash, and `AudioController` (4 `SoundGroup`s); awaiting real `rbxassetid://` audio IDs in `Config.Audio.Ids` to hit `9+`. |
| **6. UI-to-World Harmony** | `7.5` | **8.5** | Unified `HudController` onto `UiKit`, fixed gamepad selection ring leak on PC/Mobile, added `OutpostBusy` HUD state. |

---

## Pass History

### Baseline — Live Studio Screenshot (2026-11-28)
- **Overall:** `4.7 / 10`
- **Diagnosis:** Bright daytime cobalt sky washed out warm lighting; pine trees looked like stacked black blocks; Great Workshop was a flat dark box with a bare pipe behind it; flat brown cobblestone pancake plaza; spindly market stalls; bare stick trail lanterns; flat horizon ice wall.

### Pass 1 — Full Craft Overhaul + First Headless Blender Render (2026-11-28)
- **Overall:** `7.4 / 10` (`5,236` parts, `54` lights)
- **Upgrades landed:** `BuildKit` conical `WedgePart` pines, wrought-iron hanging lanterns, expedition cargo sleds, stone+iron Warming Brazier, supported benches, framed dark-slate signboards; `HubBuilder` Tudor Great Workshop + stepped stone Beacon tower, catenary warm string lights, Alpine market stalls with shelves/props, Nordic pitched-roof Sled Docks; `AtmosphereController` blue-hour twilight preset.
- **Visual bugs caught by Pass 1 render:**
  1. Single-wedge perimeter mountains looked like giant flat-topped rectangular ski ramps.
  2. `HearthCourtTrim` sat higher than `HearthCourtRing`, turning the center court into a giant metallic gold pancake.
  3. One pine tree clipped halfway into a mountain slab behind the Sled Docks.
  4. Top snow crown on pine trees let tiny green corner slivers poke through.
  5. Outpost Cabin pillars lacked stone plinths & timber knee-braces.

### Pass 2 — Pointed Alpine Peaks, Plaza Paths & Silhouette Polish (2026-11-28)
- **Overall:** `8.3 / 10` (`5,512` parts, `54` lights)
- **Files updated:** `src/server/HubBuilder.luau`, `src/server/BuildKit.luau`, `src/server/WorldBuilder.luau`, `src/server/StalkerService.luau`, `scripts/export_scene.luau`, `scripts/render_scene.py`
- **Fixes verified in render:**
  - Replaced flat ski-ramp mountains with **true 4-sided pointed Alpine peaks** + secondary shoulder crags and an open mountain pass behind the Sled Docks (`Hub Spawn POV: 7.0 → 8.5`, `Sled Docks: 7.5 → 8.5`).
  - Fixed `HearthCourtRing` above `HearthCourtTrim` (cool dark slate court + crisp inlaid brass rim) and added radial slate flagstone walkways (`Hub Overview: 6.5 → 8.0`).
  - Widened pine snow crowns and bough slopes (`Market Stalls: 8.0 → 8.5`).
  - Added stone plinths & diagonal timber knee-braces to Outpost Cabin (`Outpost Cabin: 7.0 → 7.5`).
  - Added white tunic collar + crimson Shako plume to Corrupted Nutcracker (`Corrupted Nutcracker: 8.5 → 9.0`).

### Independent Audit — 5-Agent Gemini 4 Hydrogen Panel (2026-11-28)
- **5-Agent Shot Consensus Average:** `6.1 / 10` across Shots 1–6 (`36.30 / 6 = 6.05`, delta `-2.2` vs. Pass 2 self-rating `8.3 / 10`). Critics #1–#2 were scoped specialists (Hub vs. Outpost/Nutcracker), while Critics #3–#5 were blind/unanchored full-panel reviewers who did not read `docs/06-VISUAL-RATINGS-LOG.md`.
- **Pipeline Note:** Headless Cycles renders omit Roblox procedural materials and `SurfaceGui` text (so blank signboards and smooth floors are partly preview-pipeline artifacts), while flagging genuine geometry, clipping, framing, lighting, wayfinding, and cohesion flaws.

#### 5-Agent Score Matrix
| Shot | #1 Hub | #2 Outpost | #3 Lighting/CTR | #4 UX/Wayfinding | #5 3D Craft | Consensus | Delta vs. Pass 2 |
| :--- | :---: | :---: | :---: | :---: | :---: | :---: | :---: |
| **1. Hub Spawn POV** | `7.3` | — | `6.3` | `6.2` | `7.2` | **6.8** | `-1.7` |
| **2. Hub Overview** | `6.8` | — | `6.0` | `6.8` | `6.8` | **6.6** | `-1.4` |
| **3. Market Stalls** | `7.2` | — | `6.2` | `6.0` | `7.1` | **6.6** | `-1.9` |
| **4. Sled Docks** | `7.0` | — | `5.2` | `6.7` | `6.3` | **6.3** | `-2.2` |
| **5. Outpost Cabin** | — | `5.5` | `4.4` | `5.8` | `5.2` | **5.2** | `-2.3` |
| **6. Corrupted Nutcracker** | — | `4.5` | `4.5` | `5.2` | `5.0` | **4.8** | `-4.2` |
| **Mean** | — | — | `5.4` | `6.1` | `6.3` | **6.1 / 10** | **`-2.2`** |

#### Specialist Dimension Ratings (Mean `5.8 / 10`)
- **Overall Art-Direction & World Cohesion (#2):** `6.5 / 10` — Strong macro 60/30/10 Hub palette, abrupt cohesion/horizon drop in the Outpost.
- **Thumbnail / First-Impression Lighting Hook (#3):** `4.5 / 10` — Pale-peach fire blowout with weak bounce onto benches/snow, over-bright Sled Dock portals outshining the Hearth, no atmospheric depth haze in previews, razor-edged Outpost safe-ring disc, and daylight-lit cropped Nutcracker lacking `390×844` mobile CTR contrast.
- **10-Second Wayfinding & Readability (#4):** `6.0 / 10` — Spawn faces straight down a path into a boarded `X` door while all East Sled Docks sit off-screen right and the Beacon's top ember is cropped; perimeter string-light wires cut across dock approaches like a fence; both market stalls share identical red-and-white awnings and all 3 Sled Docks look identical (`Lone Sled` vs. `Dock I–III` indistinguishable without text).
- **Asset Craft & Silhouette Quality (#5):** `6.3 / 10` — Hub facade/arches/sleds have solid trim, pulled down by pure un-beveled R6 block Nutcracker anatomy, bare open-carport Outpost Cabin with giant blank roof, blocky fire cubes, unframed bare-cube lower shelf lanterns, severe snow-on-dock clipping, bowtie mountain snow-wedge pinches, and green/white pine crown z-intersections.

---

## Pass 3 Big Refinement Master Checklist (Ranked by 5-Agent Consensus)

### P0 Must-Fix (Flagged by 3–5/5 Agents)
1. **Eliminate snow-dome clipping & deck bleed (`4/5 agents` — `src/server/HubBuilder.luau`):** Enforce a `6`-stud snowdrift exclusion radius around all Sled Dock pads, boardwalk ramps, and Workshop steps; raise circular Sled Dock platforms `+0.35` studs above snow; replace repetitive faceted half-spheres with lower asymmetric wind-drifts tucked along curbs and foundations.
2. **Sculpt Corrupted Nutcracker full-body silhouette & fix `#FF2A55` eyes (`4/4 on Shot 6` — `src/server/StalkerService.luau`, `scripts/render_scene.py`):** Upgrade limbs/torso with `Cylinder` sleeves, `Ball` shoulder/elbow joints, flared gold cuffs, overhanging `WedgePart` furrowed brow + nose, crisp white collar/gorget, brass buttons + diagonal cross-sash, recessed jaw-hinge grooves, and flared `Cylinder` Shako + brim + crest + plume; saturate eyes to pure `#FF2A55` (no pastel salmon washout); pull back Shot 6 camera to frame the full ~8.5-stud figure in **Blizzard Night** darkness with a cold-blue rim light.
3. **Upgrade Outpost Cabin from bare pavilion to refuge + alpine perimeter + fix Shot 5 framing (`4/4 on Shot 5` — `src/server/WorldBuilder.luau`, `scripts/render_scene.py`):** Add a prominent staggered fieldstone chimney stack piercing the ridge above the Hearth, front timber gable/dormer with fascia & exposed rafter tails, waist-high stacked `Cylinder` log half-walls at corners (keeping >=7w × 9h entry openings clear), warm hanging corner lanterns on knee braces, and a sconce illuminating the Night Tally board; soften the abrupt `SafeWarmthRing` edge into a natural radial firelight falloff; carry pointed Alpine peaks & dense pine silhouettes around the Outpost perimeter; lower Shot 5 camera to eye/3-4 height outside the safe ring in Blizzard/Twilight contrast showing the Departure Bell threshold.
4. **Replace boxy fire primitives & re-balance warm-vs-cold light bounce (`5/5 agents` — `src/server/BuildKit.luau`, `src/server/WorldBuilder.luau`, `scripts/export_scene.luau`, `scripts/render_scene.py`):** Replace stacked fire cubes with angled tapered flame tongues over crossed charred `Cylinder` logs + iron grate ring; tune hearth/lantern hues to rich amber-gold (`#FF9F43` / `#FFD166`, preventing pale-peach blowout) and boost hero `PointLight` spill onto benches, cobbles, and snow.
5. **Soften Sled Dock portal curtains & open the East string-light fence (`3/5 agents` — `src/server/HubBuilder.luau`, `scripts/render_scene.py`):** Reduce Sled Dock curtain opacity/emissive so the snowy mountain pass & trail lanterns show cleanly through the gold shimmer and no longer outshine the central Hearth; remove the perimeter string-light wire spans crossing in front of the East dock bridges.
6. **Fix mountain snow-cap bowtie pinches & pine crown z-intersections (`4/5 agents` — `src/server/HubBuilder.luau`, `src/server/BuildKit.luau`):** Replace recessed inverted-V mountain snow wedges with clean proud `CornerWedgePart`/pyramid ridge caps; offset pine snow caps radially outward (`+0.2` studs) and clean up truncated prism apices so green triangles never poke through; soften flat grey trunk discs into tapered snow collars.

### P1 High-Impact (Flagged by 2–3/5 Agents)
7. **Fix 10-second spawn sightline & uncrop Beacon ember (`3/5 agents` — `src/server/HubBuilder.luau`, `scripts/render_scene.py`):** Angle spawn orientation slightly NE (and adjust Shot 1 POV) so Frame 1 shows the **Beacon's glowing ember**, the boarded Great Workshop, AND at least one glowing Sled Dock archway simultaneously.
8. **Break up Great Workshop flat roof slab & refine windows/icicles (`3/5 agents` — `src/server/HubBuilder.luau`):** Add a central gabled timber dormer / roof silhouette over the Workshop entrance; vary icicle lengths/spacing organically.
9. **Finish Hub walkways, plaza curbing, midground dressing & shelf lantern cages (`4/5 agents` — `src/server/HubBuilder.luau`):** Extend radial flagstone paths cleanly to stall counters, dock ramps, and Workshop steps with raised slate curb edging; add a perimeter stone curb around the plaza rim + 3–4 low-profile midground clusters (snow-dusted planters, lantern bollards, or crates) preserving center sightlines; frame lower-shelf Lantern Maker cubes with thin brass cages & caps.
10. **Differentiate stalls & Sled Dock capacities by silhouette (`1/5 UX specialist — high phone-UX leverage` — `src/server/HubBuilder.luau`, `src/server/BuildKit.luau`):** Give `Tinker's Workbench` a distinct timber/slate forge roof + anvil/gear prominence (keeping red-and-white striped awning exclusive to `Lantern Maker`) + subtle warm standing mats; distinguish `Lone Sled` (compact 1-scout sled) from `Sled Dock I–III` (wider 2-bench/6-scout sled).

### P2 Preview Fidelity, Audio & Live Studio Verification
11. **Preview pipeline atmospheric mist & Blizzard Night staging (`scripts/render_scene.py`):** Add distance mist/fog falloff in Blender Cycles so mountain ridges recede like Roblox `Atmosphere`, and render Shots 5–6 in Blizzard Night to test real `390×844` CTR readability.
12. **Audio IDs & Live Studio `Future` Lighting check (`src/shared/Config.luau`):** Paste real Roblox Creator Store `rbxassetid://` IDs into `Config.Audio.Ids`, verify `Lighting.Technology = Future` in Studio, and capture a fresh live Studio screenshot to compare against Pass 3 renders.

---

### Pass 3 — Big Refinement Sweep & Blind 3-Agent Hydrogen Re-Audit (2026-11-28)
- **Overall Blind 3-Agent Consensus:** **`7.2 / 10`** (`43.07 / 6 = 7.18`, **delta `+1.1`** vs. the prior `6.1 / 10` 5-Agent Hydrogen consensus). Every single shot now sits at or above `7.0 / 10` ("Solid indie craft with minor rough edges"), led by massive gains on the Outpost Cabin (`5.2 → 7.2`, `+2.0`) and Corrupted Nutcracker (`4.8 → 7.4`, `+2.6`).
- **Build & Verification:** `7,118` parts, `60` lights exported from headless Lune; `stylua --check`, `selene` (0 errors, 0 warnings), `luau-lsp analyze` (0 errors), `lune run scripts/test` (16/16 passing), and `rojo build -o 12-nights-north-pole.rbxl` all green.
- **Files updated:** `src/server/BuildKit.luau`, `src/server/HubBuilder.luau`, `src/server/DockService.luau`, `src/server/WorldBuilder.luau`, `src/server/SurvivalService.luau`, `src/server/StalkerService.luau`, `scripts/export_scene.luau`, `scripts/render_scene.py`.

#### Pass 3 Upgrades Landed
- **Geometry & Snow Clearance:** Replaced bowtie-pinched mountains and intersecting pine boughs with shared `BuildKit.MakeCornerWedge` / `BuildPyramid` / `BuildMountainPeak` geometry (zero rock/green pokethroughs); raised Sled Docks and enforced strict East Dock & North Workshop snowdrift exclusion radii (zero snow-on-dock clipping).
- **Hub Wayfinding, Stalls & Sightlines:** Rotated `WorkshopSquareSpawn` NE to reveal Beacon ember, Workshop, Brazier, and East Docks cleanly; opened the East string-light barrier; added full curbed radial flagstone paths + perimeter cobble curb stones + midground planters/lantern bollards; differentiated `Tinker's Workbench` (heavy timber/slate Forge roof, stovepipe flue, anvil, interlocking brass gears, glowing forge pot, burlap mat) from `Lantern Maker` (striped awning, crimson mat, brass-caged shelf lanterns) and `Lone Sled` (sleek 1-scout runner) from `Dock I–III` (2-bench 6-scout sleds); added Workshop central timber dormer, attic window, East chimney, and brighter Last Ember lens.
- **Outpost Cabin Refuge & Corrupted Nutcracker:** Upgraded Outpost Cabin with visible staggered fieldstone chimney above ridge, South timber dormer + glowing loft window, exposed rafter tails + bargeboard trim, waist-high stacked `Cylinder` log half-walls at corners (17-stud cardinal doorways kept wide open), hanging framed corner lanterns, Night Tally sconce, circular grate Hearth, softened `SafeWarmthRing` + 8 perimeter cairns, and 28 pointed Alpine peaks + 24 sentinel pines; resculpted ~12-stud Corrupted Nutcracker with articulated cylindrical sleeves/legs, brass buttons/cross-sash, white collar gorget, overhanging furrowed brows, hooked nose, cheek grooves, `#FF2A55` eyes, and flared cylindrical Shako + plume; added Cycles Mist Pass compositor and Blizzard Night staging for Shots 5–6.

#### Pass 3 Blind 3-Agent Score Matrix
| Shot | Critic A (Lighting/CTR) | Critic B (UX/Wayfinding) | Critic C (3D Craft) | Pass 3 Consensus | Delta vs. Prior Hydrogen |
| :--- | :---: | :---: | :---: | :---: | :---: |
| **1. Hub Spawn POV** | `7.0` | `7.4` | `7.1` | **7.2** | `+0.4` |
| **2. Hub Overview** | `7.1` | `7.6` | `7.0` | **7.2** | `+0.6` |
| **3. Market Stalls** | `6.5` | `7.2` | `7.2` | **7.0** | `+0.4` |
| **4. Sled Docks** | `7.3` | `7.3` | `6.9` | **7.2** | `+0.9` |
| **5. Outpost Cabin** | `6.4` | `7.5` | `7.6` | **7.2** | **`+2.0`** |
| **6. Corrupted Nutcracker** | `6.8` | `7.8` | `7.5` | **7.4** | **`+2.6`** |
| **Mean** | `6.85` | `7.47` | `7.22` | **7.2 / 10** | **`+1.1`** |

#### Specialist Dimension Progress (Blind Panel Means)
- **Thumbnail / First-Impression Lighting Hook (Critic A):** `4.5 → 6.7 / 10` (`+2.2`)
- **10-Second Wayfinding & Readability (Critic B):** `6.0 → 7.4 / 10` (`+1.4`)
- **3D Asset Craft & Silhouettes (Critic C):** `6.3 → 7.2 / 10` (`+0.9`)
- **Specialist Mean:** `5.6 → 7.1 / 10` (`+1.5` across lighting, UX, and craft)

#### Pass 4 Target List (`7.2 → 8.5+` Roadmap)
1. **Lighting & Fire Hue Polish (Shots 1, 3, 5, 6):** Push Outpost Hearth & Hub Brazier warm bounce further onto cabin rafters, floorboards, Departure Bell, Tinker's Workbench counter, and parked sleds; eliminate remaining salmon/pink shift on center flames and `Cinder Orange` sample lantern; remove/reposition the bright foreground lantern on Shot 5's right margin; strengthen Nutcracker cold moonlight rim in Blizzard Night (`06`).
2. **Multi-Ridged Alpine Silhouettes & Evergreen Screening (Shots 1, 2, 4, 6):** Replace regular 4-sided pyramid mountain silhouettes with layered asymmetric rock shoulders and slanted snowlines; soften pine tier corners and trunk-to-snow skirts; screen empty gaps behind East Sled Docks with flanking pines.
3. **UX & Anatomy Polish (Shots 1, 3, 4, 5, 6):** Shift Hub directional signpost slightly right of the spawn-to-docks cone; clear the small woodpile/table off Tinker's Workbench approach and make `Lone Sled` unmistakably distinct by pad/arch trim; add a warm inlaid Safe Ring floor curb in the Outpost and loosen Return Sled East clearance; extend tattered crimson coat tails and pose the Corrupted Nutcracker with a slight predatory forward hunch.
4. **Live Studio Pass (P2):** Populate real `rbxassetid://` audio IDs in `Config.Audio.Ids`, verify `Lighting.Technology = Future`, `SurfaceGui` legibility on all signboards/Night Tally, and stylized `MaterialVariant`s in a live Studio playtest.
