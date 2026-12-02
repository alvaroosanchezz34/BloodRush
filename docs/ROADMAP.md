# BLOOD//RUSH — Roadmap and Acceptance Criteria

A milestone is **done** only when every acceptance criterion is met, `scripts/check.sh` passes, the TestEZ suite passes in the test place, and the playtest checklist for that milestone has been run in Roblox Studio. Anything verified only by code inspection is labelled as such in the milestone report.

---

## M1 — Foundation ✅ verified in Studio (2026-12-02: boot handshake clean, 47/47 TestEZ tests passed)

**Scope:** Rojo project, folder structure, Git setup, configuration, tooling, technical documentation.

**Deliverables**
- `default.project.json` (game) and `test.project.json` (tests) building with Rojo 7.7.1.
- Pinned toolchain (`rokit.toml`), dev dependency TestEZ (`wally.toml`), StyLua/selene config, strict Luau mode, CI workflow, `scripts/check.sh`.
- Shared foundation: `Log`, `Signal`, `Cleanup`, `RateLimiter`, `Loader`, `Freeze`, `Remotes`, `Types`.
- Complete configuration for movement, combat, weapons, enemies, style, audio and input, deep-frozen and validated by `ConfigValidator`.
- Server and client bootstraps with the `ClientReady` → `ServerNotice` handshake.
- Documentation: architecture, risks, roadmap, workflow, testing (including the movement test plan), decisions, asset manifest.

**Acceptance criteria**
1. `scripts/check.sh` passes: StyLua clean, selene 0 errors/0 warnings, both places build. *(verified in the dev container)*
2. Opening the built place in Studio and pressing Play produces, with no errors:
   - server: `BLOOD//RUSH v0.1.0 (M1-Foundation) starting`, placeholder-asset count, `started 0/0 module(s)`, `<player> is ready`, `bootstrap complete`;
   - client: `client starting`, `started 0/0 module(s)`, `handshake complete: ... config errors 0 ...`.
3. Breaking a config value (e.g. `Parry.Window = 1`) makes the server stop with a clear configuration error.
4. The test place (`test.project.json` after `wally install`) runs all specs and prints `all N test(s) passed`.
5. The player spawns on the graybox floor in first person, Shift-lock is unavailable.

Criteria 2–5 require Roblox Studio and must be confirmed by a developer on a Windows/macOS machine.

---

## M2 — Graybox movement prototype 🔶 implemented, awaiting Studio playtest

**Scope:** InputController, MovementCore (pure), MovementController, CameraController, debug overlay, PlayerService (character spawn via `LoadCharacterAsync` after `ClientReady`, fast restart, movement sanity checks), Movement Lab graybox level.

**Status:** all code written; `scripts/check.sh` passes; MovementCore's 31 unit tests pass offline (Lune), including frame-rate independence. Everything that involves Roblox physics, the camera, input devices and replication is **not yet verified** and needs the Studio playtest below. Deferred: the "flow loop" circuit of the Movement Lab (added after the first feel pass, once station tuning is stable).

**Acceptance criteria**
- Run, jump (coyote + buffer), double jump, slide, slide-jump, dash (3 charges), wall jump all work and chain without input lock.
- Measured values within 5% of config: run speed 22, slide entry ≥ 34, jump apex ≈ `v²/2g`, dash distance ≈ `Speed × Duration`.
- MovementCore unit tests pass, including frame-rate independence at dt = 1/30, 1/60, 1/144, 1/240.
- Movement Lab courses (see TESTING.md) completable; target times recorded.
- Death/restart in ≤ 1.5 s.
- Server sanity check never triggers during legitimate play in the Movement Lab; does trigger on a scripted teleport.
- 60 FPS with debug overlay on.

## M3 — Weapons, damage, Blood Engine, first enemy

**Scope:** WeaponController + viewmodel (graybox), RIFT-6, BREACH-12, GRAVEMAKER (primary + alt), CombatService (validation, lag-compensated hits, server projectiles), EnemyService + AI state machine, SCRAPPER, Blood Engine healing, HUD (health, ammo, crosshair, hit markers).

**Acceptance criteria**
- All three weapons fire, reload and use alt fire with values from `WeaponConfig`; shotgun recoil and rocket jump move the player.
- Server rejects: fire faster than allowed, shots from impossible origins, unknown weapon ids, malformed arguments (unit-tested validators).
- Scrapper chases, telegraphs, attacks, dies; close-range damage heals per `CombatConfig.Blood`.
- Hit registration correct at 100 ms simulated lag.

## M4 — Parry, Style Rank, audiovisual feedback

**Acceptance criteria**
- Parry succeeds inside the window, fails outside; projectiles reflect; Scrapper is interrupted; heal + style awarded.
- Style meter climbs D→SSS with varied play, decays, penalises damage and repetition; ranks displayed with colours from config.
- Hitstop, hit flashes, kill feedback, damage direction indicator; camera shake stays within comfort limits.

## M5 — IntensityDirector and EnemyVoiceService

**Acceptance criteria**
- Music moves through states 0–4 driven by gameplay, crossfades smoothly, stays in sync for 10+ minutes.
- Voices respect concurrency, cooldowns, priority, spatialisation; subtitles shown; no spam with 20 enemies.
- Volume sliders for Master/Music/SFX/Voice/UI work and persist (persistence finalised in M7).

## M6 — Campaign Chapter 01 "THE FOUNDRY", remaining enemies, boss

**Acceptance criteria**
- Sentry and Juggernaut complete; Red Warden with three phases, vulnerability windows, unique voice lines and music.
- Chapter flow: tutorial → first arena → movement challenge → ranged encounter → mixed arena → boss → results screen.
- First playthrough 5–8 minutes for a new tester.

## M7 — The Blood Pit and persistence

**Acceptance criteria**
- Infinite waves from budget rules, difficulty ramps, enemy caps respected, restart works.
- Records and settings saved with DataStores; survives rejoin; tolerant to DataStore errors.
- Server step < 8 ms at the enemy cap (MicroProfiler capture attached to the milestone report).

## M8 — Polish, optimisation, release

**Acceptance criteria**
- Real art/audio replace placeholders (ASSETS.md fully checked off).
- Controller support validated end to end.
- Performance budgets met; no errors in a 30-minute soak test; release tag `v1.0.0`.
