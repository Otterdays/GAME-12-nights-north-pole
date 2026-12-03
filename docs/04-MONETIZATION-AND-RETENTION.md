# 04 — Commercial, Monetization & Retention Design

> **Audience:** Product designers, engineers building Slice 2–4 economy/monetization, and any AI agent optimizing retention, conversion, or live-ops.

---

## 1. Why This Game Can Profit (Business Thesis)
Roblox's discovery algorithm rewards three metrics above all else:
1. **CTR (Icon & Thumbnail):** Warm golden cabin glowing inside a dark blue snowstorm + crimson Nutcracker eyes peering from the pines + bold *"12 NIGHTS"* title reads cleanly even at tiny phone thumbnail sizes.
2. **Average Session Time (Target: 20–35 min):** A full 12-night run takes ~26 minutes (`12 × (75s + 55s)`), with constant tension peaks every 2 minutes. Players naturally stay to beat *"just one more night."*
3. **Friend Joins & Social Play (Algorithm Multiplier):** Co-op survival encourages inviting friends ("come help me keep the fire alive, I'm on Night 8!") and creates natural moments to **gift passes** or **revive teammates**.

### Peak Timing Strategy
- **Launch Target:** Early-to-mid December so the game has telemetry, tuned difficulty, and zero crashes *before* schools let out (~Dec 18–20).
- **Dec 24 – Jan 5 ("Gift Card Week"):** Millions of Roblox players redeem holiday Robux gift cards. Server-wide celebratory products (**Santa's Supply Drop**) and **Gift-a-GamePass** buttons convert dramatically higher during this window than quiet personal stat boosts.
- **Post-Christmas Longevity (Jan–Mar+):** Do NOT let the game die on Dec 26. After January 5, ship **Chapter 2: The Frozen Spire** (keeping the cozy-dark winter survival identity alive year-round while Christmas becomes "Chapter 1: The North Pole").

---

## 2. Retention Loops
- **10-Second Hook:** Player spawns beside a roaring golden fireplace inside a snowstorm, immediately sees glowing Fallen Presents beyond the lanterns, and feels warmth drop the moment they step outside.
- **3-Minute Hook:** First Blizzard Night hits—fog thickens, snow roars, crimson eyes emerge from the trees, and sprinting back into the firelight repels the Stalker.
- **Session Hook (Bells Meta-Progression — implemented in Workshop Square):** Even on a failed run (say, wiped on Night 5), players **keep their banked Bells** via `ProfileStore` and spend them at **Tinker's Workbench** in Workshop Square (Sack `200/450/900`, Coat `250/550/1000`, Lantern `250/550/1000`) or on warm cosmetic glows at the **Lantern Maker** (`300/600/1200`) on permanent upgrades (bigger Fuel Sack, warmer Coat, brighter Brass Lantern, faster Harvest) so every run makes them stronger.
- **Day-1 / Day-7 Return Hook (Slice 4):** **12-Day Advent Calendar** (claim daily Bells, free Revive token on Day 3, exclusive **Starlight Lantern** cosmetic on Day 7, **Golden Sleigh Trail** on Day 12) + Global Leaderboard (*Most Nights Survived* / *Fastest Night 12 Rescue*).

---

## 3. Ethical, High-Converting Robux Catalog
**Design Rule:** Every Robux purchase must feel **exciting, social, or convenient**—never a frustrating paywall. A skilled F2P player must be able to clear all 12 Nights.

### Developer Products (Repeatable Impulse Spends)
| Product | Target Price | Exact Effect | Why It Converts |
| :--- | :--- | :--- | :--- |
| **Self-Revive (Warmth Surge)** | `39 R$` | Immediately thaws a downed player at 100% Warmth with 6s of Stalker immunity (max 2 per run so stakes stay real). | #1 proven conversion moment in Roblox survival games—especially on Night 7–12. |
| **Revive Teammate** | `29 R$` | Instantly thaws a downed friend from anywhere on the map + announces hero credit in server toast. | Cheap, heroic, drives co-op loyalty. |
| **Santa's Supply Drop (Server-Wide)** | `149 R$` | Triggers a glowing sleigh flyover VFX + rains 4 Golden Presents (+35% Hearth Fire + 100 Bells for *everyone* in the server) with a festive banner: *"[Player] called in Santa's Supply Drop!"* | Massive Dec 25 social flex; turns one spender into delight for the whole lobby. |
| **Bell Pouches (Small / Medium / Mega)** | `49 / 149 / 399 R$` | Grants Bells (`250 / 900 / 3,000`) for faster Workbench upgrades & cosmetics. | Standard convenience sink for time-short players. |

### Game Passes (Permanent One-Time Unlocks — All Giftable!)
| Game Pass | Target Price | Exact Effect |
| :--- | :--- | :--- |
| **Lumberjack Class** | `149 R$` | +2 Max Fuel Carry, 35% faster Pine Log harvesting, cozy plaid trapper coat cosmetic. |
| **Lantern-Bearer Class** | `199 R$` | Wide golden Lantern cone (+35% range), 50% slower cold drain while Lantern is on, reveals Fallen Presents faintly through blizzard fog. |
| **Cocoa Medic Class** | `199 R$` | Free co-op Revive speed (2x faster) + deployable **Hot Cocoa Thermos** (heals nearby teammates' warmth once per night). |
| **VIP North Pole Supporter** | `399 R$` | **2x Bells** from all sources, Golden Brass Lantern glow, `[VIP]` golden nametag, +1 free Self-Revive per day. |
| **Private Server** | `25 R$/mo` (or Free/Low) | Keeps friend squads together; cheap/free private servers maximize friend-invite virality. |

---

## 4. Hard Monetization Engineering Rules
1. **Single `ProcessReceipt` Owner:** Only `src/server/MonetizationService.luau` may assign `MarketplaceService.ProcessReceipt`.
2. **Idempotency Always:** Record `receiptInfo.PurchaseId` inside `profile.Data.ProcessedReceipts` (capped ring buffer of last 100 IDs) and call `profile:Save()` BEFORE returning `Enum.ProductPurchaseDecision.PurchaseGranted`.
3. **Never Trust Client Prompts:** Clients request a prompt or Roblox fires `ProcessReceipt` / `PromptGamePassPurchaseFinished`; the server re-verifies ownership via `MarketplaceService:UserOwnsGamePassAsync(player.UserId, passId)` (cached per session with safe fallback) before granting class perks.
4. **Clear Disclosure:** Show exact odds on any future cosmetic crate, and make sure every Robux button clearly displays its R$ price (fetched live via `MarketplaceService:GetProductInfo`) and never tricks accidental clicks on mobile.
