# 02 — Art, Atmosphere, Audio & Vibe Bible

> **Audience:** Technical artists, UI designers, sound designers, and any AI running a **`VIBE PASS`** or implementing visuals/UI/VFX. This is the visual law of *12 Nights at the North Pole*.

---

## 1. The 60 / 30 / 10 Color Law
Every scene, prop, particle, and UI screen MUST obey this visual contrast hierarchy so players can read danger and objectives in **under 1 second on a 390×844 phone screen**:

| Share | Role | Hex Codes | RGB | Usage |
| :--- | :--- | :--- | :--- | :--- |
| **60% Base** | Arctic Storm & Snow | `#0F1D33`, `#1C3458`, `#DCE8F4` | `(15,29,51)`, `(28,52,88)`, `(220,232,244)` | Sky, fog, snow ground, night shadows, deep ice ridges. |
| **30% Structure** | Cozy Timber & Slate | `#422A1E`, `#6C4830`, `#1C4434`, `#5C606C` | `(66,42,30)`, `(108,72,48)`, `(28,68,52)`, `(92,96,108)` | Cabin logs, plank decks, pine needles, stone hearth, slate rocks. |
| **10% Focal** | Hearth Fire & Loot | `#FF9F43`, `#FFD166`, `#DC2F3E` | `(255,159,67)`, `(255,209,102)`, `(220,47,62)` | Hearth flames, lantern cones, Fallen Presents, Bells UI, trail lanterns. |
| **Danger Accent** | Corrupted Frost Threat | `#FF2A55` | `(255,42,85)` | Stalker eyes, critical fire bar (`< 25%`), Night alert header. |

**Rule of Contrast:** Warm amber/gold ALWAYS means *safety, warmth, guidance, or reward*. Cold cyan/slate means *exposure and frost*. Piercing crimson-magenta (`#FF2A55`) ALWAYS means *predator or immediate failure*. Never put red-magenta neon on friendly decorations!

---

## 2. Lighting & Atmosphere Presets
Always run `Lighting.Technology = Enum.Technology.Future` (set in Studio Lighting properties for maximum warm-fire vs. cold-storm shadow contrast) with `GlobalShadows = true`.

| Property | Twilight (Day) | Blizzard (Night) | Night 12 Finale (Target) |
| :--- | :--- | :--- | :--- |
| `ClockTime` | `16.4` | `0.8` | `0.2` |
| `Brightness` | `1.6` | `0.55` | `0.35` |
| `Ambient` | `(48, 66, 98)` | `(16, 26, 48)` | `(12, 18, 38)` |
| `OutdoorAmbient` | `(64, 88, 126)` | `(20, 34, 62)` | `(14, 24, 52)` |
| `Atmosphere.Density` | `0.34` | `0.58` | `0.66` |
| `Atmosphere.Color` | `(145, 178, 214)` | `(28, 52, 88)` | `(20, 36, 70)` |
| `Atmosphere.Decay` | `(48, 76, 114)` | `(10, 18, 36)` | `(8, 12, 26)` |
| `ColorCorrection.TintColor` | `(232, 242, 255)` | `(184, 212, 255)` | `(168, 198, 255)` |
| `Bloom.Intensity / Threshold` | `0.35 / 1.1` | `0.35 / 1.1` | `0.45 / 1.0` |
| `Client Snow Rate` | `45/s` | `135/s` | `210/s` (wind-slanted) |

**Workshop Square (hub) preset:** `ClockTime 16.8`, `Brightness 1.7`, `Ambient (52,68,100)`, `OutdoorAmbient (70,92,128)`, `Atmosphere.Density 0.28`, `Color (150,180,214)`, `Decay (52,78,114)`, `Tint (240,242,255)`, snow `38/s`. It reads as sheltered and a touch warmer than the open Outpost, with the Beacon tower still showing through the haze.

**Lantern Maker styles must stay warm:** Hearth Amber `(255,190,102)`, Beeswax Gold `(255,214,120)`, Moonlit Cream `(255,238,210)`, Cinder Orange `(255,128,56)`. Never sell cyan/blue (= exposure) or crimson/magenta (= predator) lantern glows.

**Hearthside (Lobby) preset:** identical to Twilight except `Atmosphere.Density = 0.30`, `Client Snow Rate = 24/s`, `TintColor = (236, 242, 255)` — the storm "holds its breath" so the cabin reads as a true refuge before the first Night.

**Lighting Hygiene:**
- Keep `BloomEffect.Threshold >= 1.0` so snow does not glow blindingly white while `Neon` embers, presents, and Stalker eyes still pop crisply.
- Only enable `Shadows = true` on hero lights (the Hearth `PointLight` and player Lanterns)—keep decorative trail/loot lights `Shadows = false` for locked 60 FPS on mobile.

---

## 3. Asset Quality & Silhouette Standards
Currently Slice 1 uses clean procedural greybox geometry in `WorldBuilder.luau`, `GatheringService.luau`, and `StalkerService.luau`. When upgrading to production assets (Slice 3):
- **Scale Reference:** Standard R15 avatar = `~5.2` studs tall. Doorways must be at least `9` studs high × `7` studs wide; pine trees `14–28` studs tall; the Nutcracker Stalker `~8.5` studs tall so it towers unmistakably over players.
- **Silhouette First:** Every loot item and enemy must be identifiable as a pure black silhouette in thick fog (present ribbon + sparkle, coal glow, Nutcracker shako hat + glowing eyes).
- **No Raw Plastic Look:** Replace flat `SmoothPlastic` surfaces with textured `MaterialVariant`s or PBR `SurfaceAppearance` (rough bark, snow-crusted shingles, worn brass lanterns, frosted cobble).
- **Collision Discipline:** Complex decorative meshes (pine branches, antlers, garlands) use `CanCollide = false` with simple invisible trunk/box colliders so players never snag while fleeing the Stalker.
- **Mobile Budget:** Keep total active scene triangles disciplined, use `StreamingEnabled = true` if map expands beyond 400 studs, and keep client snow particles capped locally around the camera.

---

## 4. Game Feel ("Juice") Contract
Every core player verb MUST deliver **Telegraph → Impact → Aftermath** across visual, motion, and audio channels:

| Player Action / Event | Immediate Feedback (Frame 1) | Aftermath / Readability |
| :--- | :--- | :--- |
| **Grab Fuel / Present** | Hold progress ring → pop burst of golden sparkles + pitch-varied chime (`0.94–1.06` speed). | Sack HUD bumps (`1.0 → 1.12 → 1.0`), toast confirms `+Fuel & +Bells`, node vanishes cleanly. |
| **Feed Hearth** | 24-spark ember eruption (`HearthEmbers:Emit(24)`), subtle warm camera pulse (`0.18` trauma), roaring whoosh SFX. | Hearth flame size & golden light radius immediately expand; warmth bar jumps `+20%`. |
| **Toggle Lantern (`[F]`)** | Crisp brass click SFX + instant warm beam cone cutting the fog. | Lantern button switches gold/muted; cold drain slows by 38%. |
| **Freezing (`Warmth < 55%`)** | 4-edge icy frost vignette creeps inward smoothly; subtle camera shiver below 25%. | Warmth bar shifts gold → icy cyan; player instinctively looks for the golden Hearth glow. |
| **Stalker Nearby (`< 34 studs`)** | Proximity dread camera tremor + eerie brass clockwork/music-box chime cue. | Twin `#FF2A55` eyes pierce the fog; fleeing into the Safe Ring triggers a sharp fire-hiss repel cue. |
| **Board a Sled Dock** | Pad glow ring + lantern-arch curtain (`ForceField`, warm gold) charge brighter as the fuse burns down; motes stream outward into the storm. | HUD dock card shows `n/6 • SETS OUT 0:12`; on departure a 40-mote burst + deep-blue screen fade into the sled-ride teleport screen. |
| **Buy at a Stall** | Button squash-pop, 16 golden sparks from the stall lamp, toast names the item + cost. | Bells counter bumps (`1.0 → 1.14 → 1.0`); tier pips fill; new lantern colour lights up on your character instantly. |
| **Ring the Departure Bell** | Bell swings (`24°` sine, 2 beats), 18 golden sparks, tiny `0.12` trauma pulse; server-wide toast names the scout. | Bell glow brightens with the ready ratio; Night Tally + HUD top card show `n/m READY` and the departure fuse. |
| **Stalker Strike / Frozen** | Strong trauma shake (`0.85`), frost-shatter SFX, brief red/ice flash, downed crawl speed. | Clear callout: crawl to lit Hearth (or Slice 2: teammate revive / Self-Revive). |

---

## 5. Audio Direction (Planned Slice 3 Implementation)
Route every sound through 4 `SoundGroup`s inside `SoundService` so players can mix volumes cleanly:
1. **`Ambience`:** Looping low wind bed (pitch & volume swell during Blizzard Nights) + warm crackling fireplace loop anchored to `HearthEmberCore` (`RollOffMinDistance = 12`, `RollOffMaxDistance = 42`).
2. **`SFX`:** Snow-crunch footsteps (pitch-randomized), wood-chop / present-rustle, hearth fire whoosh, brass lantern click, Nutcracker wooden clack footsteps + fire-repel hiss.
3. **`Music`:** Sparse celesta / music-box winter motif during Twilight; deep low cello drone + ticking clockwork during Blizzard; triumphant sleigh-bell orchestral swell on Night 12 rescue.
4. **`UI`:** Soft wooden/bell clicks—never harsh arcade beeps.

---

## 6. UI-to-World Harmony Rules
- **Style:** Dark Arctic Slate panels (`#0E182A`, 78% opacity) with crisp frosted-ice `UIStroke` (`#A2C8EC`), rounded corners (`12px`), and bold clean typography (`GothamBold` / `BuilderSans`).
- **Modal exception:** shop panels may sit centre-screen because they only open from a stall prompt in the safe Square, dim the world, close on walk-away / `B` / `Esc` / tap-outside, and never appear during an expedition.
- **Center Screen Sacred:** Never place permanent HUD boxes near the center of the viewport; keep sightlines open so the player sees the Hearth, trees, and Stalker eyes unobstructed.
- **Mobile & Console Ready:** Every screen uses `ResetOnSpawn = false`, `IgnoreGuiInset = true`, `Scale` + `UISizeConstraint` + `UITextSizeConstraint`, `>= 48×48` touch buttons, and `Selectable = true` for gamepads.
