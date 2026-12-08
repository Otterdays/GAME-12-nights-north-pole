# CLAUDE.md — Claude Code Entrypoint

Read and follow [AGENTS.md](./AGENTS.md) first — it is the canonical Senior Director & Principal Engineer brief for **12 Nights At The North Pole**.

Before editing code or designing features, consult the Studio Bible in `docs/`:
- [docs/01-STORY-AND-WORLD-BIBLE.md](./docs/01-STORY-AND-WORLD-BIBLE.md) — Story, lore, tone, anti-goals, map rings, enemy roster
- [docs/02-ART-AUDIO-AND-VIBE-BIBLE.md](./docs/02-ART-AUDIO-AND-VIBE-BIBLE.md) — 60/30/10 palette, Lighting/Atmosphere presets, asset craft, game feel, audio
- [docs/03-ARCHITECTURE-AND-CODEBASE.md](./docs/03-ARCHITECTURE-AND-CODEBASE.md) — Rojo layout, file map, invariants, extension guides
- [docs/04-MONETIZATION-AND-RETENTION.md](./docs/04-MONETIZATION-AND-RETENTION.md) — Commercial thesis, ethical Robux catalog, retention loops
- [docs/05-ROADMAP-AND-SPECS.md](./docs/05-ROADMAP-AND-SPECS.md) — Slice status and ready-to-execute Slice 2–4 task cards

Load specialized Roblox playbooks on demand from `.agents/plugins/roblox-master/skills/*/SKILL.md` (including `roblox-vibe-pass` whenever the user says **`VIBE PASS`**).

Always verify changes with `./scripts/check.sh` and `rojo build -o 12-nights-north-pole.rbxl`.
