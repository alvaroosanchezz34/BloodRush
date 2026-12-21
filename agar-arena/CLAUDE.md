# AGAR ARENA: notes for AI-assisted sessions

This folder is an independent project. The notes in the parent folder describe another game (BLOOD//RUSH) and do not apply here; do not mix code, docs or tooling of the two.

- Read `docs/ARCHITECTURE.md` before changing a system, and `docs/ROADMAP.md` for the current phase. Work on one phase at a time: the next one starts only when the owner has validated the current one in Roblox Studio.
- Run `./scripts/check.sh` after every significant change. The specs run the real scripts on an emulated Roblox (`tests/harness/Engine.luau`); they say nothing about rendering, real devices or real performance. Never report something as tested in Studio unless it was.
- The server owns every competitive rule. Clients only send intent: directions, requests. Validate the type, size and rate of everything they send.
- `Simulation/CellMotion` is the only place where cells move, and it runs on both sides. It must stay deterministic: no time, no random numbers, no instances.
- The server creates no instances. Everything visible is built by each client.
- Tuning values live in `src/shared/Config`. New values need a rule in `ConfigValidator` and, if they depend on another value, a case in `tests/specs/config.spec.luau`. Texts go in `Config/Text`, in every language.
- New services go in `src/server/Services` and controllers in `src/client/Controllers`. The Loader finds them: `Priority`, `Init`, `Start`, `Update`.
- `--!strict` in every source file, tabs, 120 columns, no runtime dependencies, no assets taken from other games.
- Record architectural decisions in `docs/DECISIONS.md`.
