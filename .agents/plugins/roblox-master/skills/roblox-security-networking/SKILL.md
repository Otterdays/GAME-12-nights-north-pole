---
name: roblox-security-networking
description: >-
  Design exploit-resistant Roblox client-server networking: server-authoritative
  validation, Blink/Zap typed remote schemas, rate limiting, sanity checks, and
  security audits. Use when creating remotes, combat/hit detection, trading,
  movement validation, or auditing scripts for vulnerabilities.
---

# Roblox Security & Networking

Assume any client can run arbitrary Luau executors, forge any `RemoteEvent` arguments, spoof `LocalScript` state, and fire remotes 1,000 times per second.

## 1. Golden Rules of Client-Server Design
1. **Intents In, Outcomes Out**:
   - Bad: `DealDamage:FireServer(targetPlayer, 500)`
   - Good: `RequestSwing:FireServer(aimDirection)` → Server validates cooldown, weapon equipped, raycast/hitbox distance, calculates damage from server config, applies damage, broadcasts VFX cue.
2. **Validate Every Argument Explicitly**:
   Because Luau types are erased at runtime, always validate raw remote arguments (or use `Blink`/`Zap` generated runtime deserializers):
   ```luau
   local function isFiniteNumber(v: unknown): boolean
       return typeof(v) == "number" and v == v and math.abs(v) < math.huge
   end

   local function isValidUnitVector(v: unknown): boolean
       if typeof(v) ~= "Vector3" then
           return false
       end
       local mag = v.Magnitude
       return mag == mag and mag > 0.001 and mag < 1.05
   end
   ```
3. **Never Trust `NaN` or `inf`**: Passing `0/0` (`NaN`) or `math.huge` into currency or shop quantities breaks `<` and `>` checks (`NaN < 0` is `false`!). Always check `isFiniteNumber(qty)` and `qty == math.floor(qty)` and `qty >= 1 and qty <= MAX_STACK`.
4. **Rate-Limit Every Remote**: Maintain a per-player token bucket or timestamp cooldown on every server-side remote handler. Silently drop or log bursts; kick only on unmistakable impossible abuse to avoid false positives from lag spikes.
5. **Avoid `RemoteFunction:InvokeClient()`**: A malicious client can yield indefinitely, hanging your server thread. Use one-way `RemoteEvent`s with timeouts instead.

## 2. Schema-Driven Networking (`Blink` / `Zap`)
For real games, prefer **`1Axen/blink`** (or **Zap**) over raw `RemoteEvent`s:
- Compiles a single `.blink` schema into strictly-typed server & client Luau modules.
- Packs payloads into `buffer`s (massive bandwidth savings + automatic binary deserialization validation).

Example `net.blink` pattern:
```text
option ClientOutput = "src/shared/Net/Client.luau"
option ServerOutput = "src/shared/Net/Server.luau"

event RequestPurchase {
    from: Client,
    type: Reliable,
    call: SingleSync,
    data: struct {
        itemId: string(1..32),
        quantity: u8,
    },
}

event CurrencyUpdated {
    from: Server,
    type: Reliable,
    call: ManyAsync,
    data: u32,
}
```

## 3. Combat & Hit Verification (Lag-Fair + Exploit-Safe)
- **Melee / Hitscan**: Client plays immediate local animation/VFX (responsiveness) and sends aim origin/direction or target candidate. Server checks:
  1. Attacker is alive and owns the weapon.
  2. Server-side cooldown elapsed (with small ~10% latency forgiveness window).
  3. Distance from attacker's `HumanoidRootPart` to target is within `weaponRange + latencyBuffer` (e.g., `+6 studs`).
  4. Optional server line-of-sight `Raycast` with world-geometry-only `RaycastParams`.
- **Network Ownership**: Never call `part:SetNetworkOwner(player)` on projectiles or critical gameplay objects unless strictly needed—exploiters can teleport any part they own.

## 4. Security Audit Checklist
When auditing an existing codebase, check every item:
- [ ] Every `OnServerEvent` validates `typeof`, finiteness, bounds, ownership, and cooldown.
- [ ] Zero `loadstring` or dynamic code execution on user input.
- [ ] No admin commands trusting client-sent user IDs or rank flags (always check `player.UserId` against a server-side allowlist or `player:GetRankInGroup(GROUP_ID)`).
- [ ] All player-submitted text (pet names, signs, guild names) runs through `TextService:FilterStringAsync` before display or saving.
- [ ] Trading / gifting uses atomic server locks so a player cannot trade the same item twice in the same tick (dupe prevention).
