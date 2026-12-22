# AGAR ARENA: notes for AI-assisted sessions

This folder is an independent project. The notes in the parent folder describe another game (BLOOD//RUSH) and do not apply here; do not mix code, docs or tooling of the two.

- Read `docs/ARCHITECTURE.md` before changing a system, `docs/DECISIONS.md` before undoing something that looks odd, and `docs/ROADMAP.md` for what is still waiting for the owner. Version 2 is built: the work now is to polish the game with what the owner finds when playing.
- Run `./scripts/check.sh` after every significant change. The specs run the real scripts on an emulated Roblox (`tests/harness/Engine.luau`); they say nothing about rendering, sound, real devices or real performance. Never report something as tested in Studio unless it was.
- The server owns every competitive rule. Clients only send intent: a place, two buttons, requests. Validate the type, size and rate of everything they send.
- `Simulation/Body` is the only place where cells move, and it runs on both sides. It must stay deterministic: no time, no random numbers, no instances. The same goes for `Whirlpools` and `Crystals`.
- There is an arena for each mode in every server. What makes a mode different is a number in `Config/Modes`, read from `Ground` on both sides: no code asks which mode it is.
- The server creates no visible instances. Everything on screen is built by each client.
- What a client receives about other cells is what fits on its screen (`Simulation/Sight`). If the camera changes, both sides change with it.
- Tuning values live in `src/shared/Config`. New values need a rule in `ConfigValidator` and, if they depend on another value, a case in `tests/specs/config.spec.luau`. Texts go in `Config/Text`, in every language.
- Everything that is won, spent or bought is decided in `server/Progress/Economy`, which knows nothing about Roblox. Clients only ask (`Trade`); what depends on the date comes from `shared/Economy`, the same on both sides.
- What is random is never sold, neither directly nor through something that is bought with Robux, and nothing bought with Robux turns into sparks. No cosmetic gives an advantage. A purchase is granted only when it is saved (`PurchaseService`).
- Never change the `Id` of a cosmetic or of a chest, the order of the seasons, or the names of the data stores: what players have saved depends on them. `Profile` only adds changes, it never writes a whole copy, and it keeps the fields that it does not know.
- New services go in `src/server/Services` and controllers in `src/client/Controllers`. The Loader finds them: `Priority`, `Init`, `Start`, `Update`.
- `--!strict` in every source file, tabs, 120 columns, no runtime dependencies, no assets taken from other games. Do not use the `//` operator: the pinned StyLua cannot read it.
- Record architectural decisions in `docs/DECISIONS.md`.
