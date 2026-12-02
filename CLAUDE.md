# BLOOD//RUSH — notes for AI-assisted sessions

- Roblox FPS in Luau, synced with Rojo. Read `docs/ARCHITECTURE.md` before changing systems and `docs/ROADMAP.md` for the current milestone's acceptance criteria.
- Run `./scripts/check.sh` after every significant change (StyLua, selene, Rojo build of both places, offline Lune unit tests). Specs listed as Studio-only in `tools/lune/run-tests.luau`, and anything involving physics/camera/input, need Roblox Studio; never report them as run unless they were.
- Server is authoritative for damage, health, score, waves and saves. Remotes carry intent only; register new ones in `src/shared/Remotes/Remotes.luau`.
- All tuning values live in `src/shared/Config/*` (frozen). Add validation rules to `ConfigValidator` for new config, with a spec in `tests/specs`.
- New services go in `src/server/Services`, controllers in `src/client/Controllers`; they are picked up by the Loader (`Init` sync, `Start` async).
- `--!strict` in source files, tabs, 120 columns. No runtime third-party dependencies.
- Check uncertain Roblox APIs against the API dump before using them; avoid deprecated members (`Lighting.Technology`, `Player:LoadCharacter` → `LoadCharacterAsync`).
- Record architectural decisions in `docs/DECISIONS.md`; track placeholder assets in `docs/ASSETS.md`.
