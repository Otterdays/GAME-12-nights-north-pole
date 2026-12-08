# 01 — Story, Lore & World Bible

> **Audience:** Every AI model, game designer, writer, 3D artist, and engineer touching *12 Nights At The North Pole*. Read this before inventing characters, writing UI copy, naming items, or building map landmarks.

---

## 1. The Premise (Why We Are Here)
On the first night of December, the **Great Workshop Beacon** at the North Pole went dark. Santa's sleigh crashed somewhere beyond the Frozen Ridge, scattering enchanted cargo across the timberline—and without the Beacon's warmth, an unnatural **Endless Blizzard** swallowed the valley.

Something older and colder crept out of the snowdrifts: broken clockwork guardians, twisted toy soldiers, and the ancient frost spirit behind the storm.

The players are **North Pole Scouts / Elves**. They muster in **Workshop Square**, the snowbound village square beneath the dead Great Workshop Beacon, then ride cargo sleds out along the lantern trails to the last surviving **Outpost Cabin**. Inside sits the **Outpost Hearth**—the only flame left strong enough to push back the storm and guide Santa's rescue signal through the clouds.

**The Goal:** Keep the Outpost Hearth burning across **12 escalating Nights**. Each dawn brings brief twilight to venture deeper into the snowy forest, recover fallen gifts and enchanted fuel, and drag them home before darkness falls. Survive Night 12 and the Hearth flares into a golden sky-beacon, piercing the storm so Santa's rescue sleigh can land.

---

## 2. Tone & Emotional Arc ("Cozy-Dark Holiday Folklore")
Think **warm glowing hearthlight colliding with eerie winter storybook mystery**—similar in emotional DNA to *Don't Starve*, *Over the Garden Wall*, *99 Nights in the Forest*, and classic Brothers Grimm winter tales.

### What This Game **IS**
- **Warm refuge vs. biting danger:** Stepping inside the cabin feels *relieving, golden, and safe*; stepping past the lantern posts into the blue fog feels *tense, thrilling, and worthwhile*.
- **Readable, fair tension:** Players always hear or see a telegraph before danger strikes (crimson eyes in the fog, brass clockwork ticks, howling wind swell). Deaths feel like *"I got greedy for one more Fallen Present!"*, never *"Wait, what killed me?"*
- **Co-op hero moments:** Shouting to a friend to hold the fire, sprinting back through the snow with 10% warmth left, throwing coal into a dying 8% hearth just as the Nutcracker hisses at the doorway.
- **PG-friendly & family-playable:** Spooky-tense and dramatic, never gory, grotesque, or mean-spirited—so 9-year-olds and 22-year-olds both play together comfortably.

### What This Game **IS NOT** (Strict Anti-Goals)
Do **not** let future edits drift into any of these traps:
- **NOT a bright rainbow plastic "Christmas Simulator"** with blinding neon rainbows, floating pet spam, or cluttered 14-button pop-up HUDs covering the screen.
- **NOT cheap jump-scare gore horror** (no blood splatters, loud ear-piercing screeches, or pitch-black unplayable darkness).
- **NOT a lore-dump visual novel** (no 5-paragraph intro cutscenes—players should understand the loop in 10 seconds purely by seeing the glowing fire, freezing outside, and spotting a glowing present).
- **NOT pay-to-win frustration** (solo F2P players must be able to beat Night 12 cleanly through skill and risk management).

---

## 3. World Geography

### The Hub: Workshop Square (where every scout spawns)
A sheltered village square of frosted cobbles at the foot of the **Great Workshop**. The Workshop is boarded up and its windows are dark, and above it rises the **Great Workshop Beacon** tower. Its iron cage is cold except for **one stubborn ember**, which acts as a landmark that's always visible and states the goal without words.
| Spot | What's There | Role |
| :--- | :--- | :--- |
| **Centre** | Warming Brazier circled by log benches; spawn faces north toward the Beacon. | Gathering point, social hangout. |
| **North** | The Great Workshop (boarded doors, frosted windows) + the unlit Beacon tower. | Story landmark; future Sky-Beacon payoff. |
| **East** | Four **Sled Docks**: wooden boarding pads with a parked sled and a shimmering warm **lantern-arch portal**, each with trail lanterns fading into the storm. `Lone Sled` (solo) + `Sled Dock I–III` (up to 6). | Queue into an expedition: stand on the pad, the arch charges, the sled sets out. |
| **West** | Market stalls: **Tinker's Workbench** (permanent upgrades) and the **Lantern Maker** (cosmetic warm lantern glows, each hanging on the stall as a preview). | Bell sinks between runs. |
| **South-west** | **Hall of Lanterns** board: global *Most Nights Survived*. | Aspiration + social proof. |

Rules: the Square is **always safe** (no cold, no Stalker). Portals are diegetic (sleds and lantern arches), never sci-fi swirls. Everything warm still means safety, guidance or reward.

### The Outpost (Concentric Risk-Reward Rings)
Every landmark and biome follows a simple mental map centered on `(0, 0, 0)` so players can navigate intuitively even in heavy fog:

| Ring | Radius (Studs) | Mood & Landmarks | Gameplay Role |
| :--- | :--- | :--- | :--- |
| **Ring 0: Outpost Cabin** | `0–24` | Warm timber pavilion, crackling stone Hearth, hanging red/gold bulbs, log benches facing the fire, the brass **Departure Bell** gate framing the north trail, and the wooden **Night Tally** board. | Hearthside muster between expeditions, rapid Warmth recovery, Hearth feeding, Stalker repel barrier, Slice 2 Upgrade/Class Bench. |
| **Ring 1: Lantern Trail** | `24–45` | Four cardinal brass lantern posts marking N/S/E/W exits; snow-dusted pines. | Breadcrumb navigation home during whiteout nights; safe orientation for new players. |
| **Ring 2: Whispering Pines** | `36–95` | Dense evergreen trunks, fallen frozen pine logs, occasional snowdrifts. | Reliable low-risk fuel (`Frozen Pine Log`, +1 Fuel) for steady survival. |
| **Ring 3: The Coal Hollows** | `68–135` | Darker slate ridges, smoldering crates, broken sleigh tracks in the snow. | Mid-risk, high-value `Enchanted Coal` (+2 Fuel) and faster cold drain. |
| **Ring 4: Wreckage Rim** | `95–155` | Glowing crashed-sleigh debris, shimmering golden-ribbon `Fallen Presents`, eerie wind. | High-risk extraction (`Fallen Present`, +3 Fuel + big Bell payout) — prime Stalker hunting ground. |

### Environmental Storytelling Rules
Tell the story through props instead of text boxes:
- A snapped red-and-gold sleigh runner jutting out of a snowbank at Ring 4.
- Half-buried wooden rocking horses, frozen gift tags, and scattered brass jingle bells along the Coal Hollows.
- A wooden **Night Tally** board inside the Cabin with 12 carved notches that glow gold as Nights are survived; between runs it shows the last and best expedition (implemented with the Hearthside).

---

## 4. Cast & Threat Escalation (Nights 1 → 12)
Keep the enemy roster **small, iconic, and mechanically distinct** rather than bloating with generic reskins:

1. **The Corrupted Nutcracker (Implemented in Slice 1 — Active Night 1+)**
   - *Fantasy:* A 8.5-stud-tall wooden ceremonial Nutcracker warped by the Endless Blizzard—tall black shako hat, tattered crimson coat, and twin glowing `#FF2A55` eyes cutting through the blue mist.
   - *Rule:* Relentlessly stalks players outside the lit Hearth ring. **Strictly repelled by firelight** when `HearthFire >= 15%`. If the fire goes below 15%, it stalks even in Twilight!
   - *Counterplay:* Keep your lantern ready, read its crimson glow + dread camera pulse, and sprint back inside the golden Safe Ring.

2. **Frost Wisps / Candle Thieves (Planned Slice 3 — Active Night 4+)**
   - *Fantasy:* Floating icy blue lanterns that mimic trail posts to lure greedy scouts off-path, or drift toward the cabin to drain Hearth Fire faster unless shined with a Lantern or swatted back.

3. **Hollow Caroler (Planned Slice 3 — Active Night 7+)**
   - *Fantasy:* A tall cloaked winter figure whose haunting music-box chime slows nearby players' movement and chills them rapidly if they keep looking directly at it.

4. **Krampus, Warden of the Frost (Planned Slice 3/4 — Night 12 Finale)**
   - *Fantasy:* Massive horned winter titan dragging rattling sleigh chains. Appears on Night 12 alongside a whiteout super-blizzard; players must survive 60 seconds and keep the Hearth above 50% to fire the **Sky-Beacon** and banish him as Santa's Sleigh breaks through the clouds.

---

## 5. The Hearthside (Between Expeditions)
Every run begins and ends at the fire. The **Hearthside** is the calm before the storm: snow falls softly, the Nutcracker withdraws, presents glimmer beyond the lanterns (visible but not yet claimable), and scouts can sit on the log benches facing the Hearth.
- **Ready-up is diegetic:** scouts walk to the brass **Departure Bell** at the north trail exit and *ring in*. Ringing again stands you down. Never add a floating "READY" button.
- **Departure fuse:** everyone rung in → set out in `5s`; at least one rung in → `30s`, so an AFK scout never stalls the group. Wanderers are brought back to the fire when the expedition sets out.
- After **Victory** or **Defeat**, the outpost regroups at the Hearthside: the Hearth is restocked, everyone is thawed and returned to the fire, and the Night Tally records the result.

## 6. Terminology & Naming Guide
Use consistent, flavorful vocabulary across all code, prompts, and UI:
- **Currency:** `Bells` (never "Coins" or "Cash" in player-facing UI).
- **Safe Refuge:** `Outpost Cabin` / `The Hearth` (never "Spawn Base").
- **Hub:** `Workshop Square` (never "Lobby" in player-facing copy). Queue portals = `Sled Docks` (`Lone Sled`, `Sled Dock I/II/III`); the ride home = `Return Sled`. Shops = `Tinker's Workbench`, `Lantern Maker`. Leaderboard = `Hall of Lanterns`.
- **Between-Run Phase:** `Hearthside` (code phase `"Lobby"`; never show "Lobby" or "Waiting Room" to players). Ready-up = *ring in* at the `Departure Bell`; the run = an `Expedition`.
- **Day Phase:** `Twilight` (the North Pole in December never has bright summer noon—it's crisp arctic dusk/twilight).
- **Night Phase:** `Blizzard` (deep midnight storm).
- **Loot:** `Frozen Pine Log`, `Enchanted Coal`, `Fallen Present`, `Starlight Shard` (future rare extractable).
- **Player Status:** `Warmth` (`Warming` / `Chilling` / `Frozen`), `Fuel Sack`.
