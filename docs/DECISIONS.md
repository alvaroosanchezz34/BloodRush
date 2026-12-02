# BLOOD//RUSH — Architecture Decision Log

Short records of decisions that shape the codebase. New decisions are appended; superseded ones are marked, never deleted.

---

### ADR-001 — One player per server
**Status:** Accepted (M1)
**Context:** Campaign and Blood Pit are single-player.
**Decision:** Max players = 1 (experience setting). Code still keys all state by `Player`.
**Consequences:** Cheap server authority, simple lag compensation and budgets. Co-op later requires revisiting enemy targeting and score attribution, not the architecture.

### ADR-002 — Single entry script per side + two-phase Loader
**Status:** Accepted (M1)
**Decision:** Only `Bootstrap.server.luau` and `Bootstrap.client.luau` are scripts. Services/controllers are modules with `Init` (sync) and `Start` (async), ordered by `Priority` then name. Modules require each other directly.
**Why not a framework (Knit etc.)?** No runtime dependencies (ADR-006), and plain `require` keeps luau-lsp type inference across modules.

### ADR-003 — Client-owned movement, server sanity checks
**Status:** Accepted (M1)
**Decision:** The client simulates and owns its character (Roblox's default network ownership). The server validates displacement against generous bounds and corrects teleports/speed hacks.
**Consequences:** Zero-latency movement (Pillar A). Records must be plausibility-checked (R16).

### ADR-004 — Server-authoritative combat, intent-only remotes
**Status:** Accepted (M1)
**Decision:** Clients send intent (fire/aim/time, parry pressed). The server computes hits, damage, healing, deaths, style and score. Client effects are predicted cosmetics only.

### ADR-005 — Configuration as frozen data + startup validation
**Status:** Accepted (M1)
**Decision:** All tuning in `Shared/Config/*`, deep-frozen. `ConfigValidator` runs on both sides at boot; the server aborts on errors (`StrictConfigValidation`).
**Consequences:** Balance changes are data-only and safe; invalid values never reach a playtest silently.

### ADR-006 — No runtime third-party dependencies
**Status:** Accepted (M1)
**Decision:** The shipped game uses only Roblox services and our own modules. TestEZ is a dev dependency installed by Wally for the test place only.

### ADR-007 — Movement implementation: hovering body, Humanoid state machine disabled, velocity-driven root
**Status:** Implemented (M2) — pending Studio validation (risk R1)
**Decision:** A server-built `StarterCharacter` (root cube + upper collider + head, frictionless) keeps a Humanoid for compatibility with `EvaluateStateMachine = false`. The client drives `HumanoidRootPart.AssemblyLinearVelocity` from the pure `MovementCore` each `PreSimulation`; a `VectorForce` cancels engine gravity, a rigid `AlignOrientation` keeps it upright, and a hover correction holds the root `StepHeight` above the ground (steps pass under the collider). Ground/wall/ceiling are probed with `Spherecast`, `Raycast` and `GetPartBoundsInBox`. Velocity changes caused by collisions are adopted from physics each step.
**Alternative:** `ControllerManager` with `GroundController`/`AirController`. Chosen only if the spike shows unsolvable collision or replication issues, since its acceleration model is less controllable for momentum preservation.

### ADR-008 — Instance-path `require`s
**Status:** Accepted (M1)
**Decision:** Modules use `require(script.Parent...)` paths. They work identically under Rojo sync, built places and luau-lsp (via the Rojo sourcemap).

### ADR-009 — Audio responsibility split
**Status:** Accepted (M1)
**Decision:** Music (IntensityDirector) runs on the client; it only needs a coarse combat context from the server. Enemy voice **scheduling** runs on the server (it knows AI events) and **playback** on the client (spatial sound, subtitles, local volume settings).

### ADR-010 — `Sound` + `SoundGroup` mixing
**Status:** Accepted for M1–M5; revisit in M5
**Decision:** Nested `SoundGroup`s under `SoundService.Master` (Music, SFX, Voice, UI). The newer Audio API (`AudioPlayer`, `AudioFader`, …) exists and is the fallback if stem synchronisation or bus effects are insufficient (R10).

### ADR-011 — Streaming disabled
**Status:** Accepted (M1)
**Decision:** `Workspace.StreamingEnabled = false`. Small, fully known arenas; avoids unloaded-part edge cases in hit detection and AI.

### ADR-012 — Lighting via `LightingStyle`
**Status:** Accepted (M1)
**Decision:** `Lighting.Technology` is deprecated; the project sets `LightingStyle = Realistic` (hard, high-contrast lighting suits the brutalist look) with `PrioritizeLightingQuality = false` for performance. Requires Rojo ≥ 7.7 (R19).

### ADR-013 — Toolchain pinned with Rokit
**Status:** Accepted (M1)
**Decision:** `rokit.toml` pins Rojo 7.7.1, selene 0.29.0, StyLua 2.1.0, Wally 0.3.2, Lune 0.11.2. CI downloads the same versions. Bumps are deliberate commits that re-run `scripts/check.sh`.

### ADR-014 — Offline unit tests with Lune
**Status:** Accepted (M2)
**Decision:** `tools/lune/run-tests.luau` runs the specs that only need pure Luau and Roblox datatypes (from `@lune/roblox`) outside Studio, emulating Rojo's `script`/`require` mapping and the TestEZ subset we use. It is part of `scripts/check.sh` and CI. Specs that need the live DataModel (currently `Cleanup.spec`) are listed as Studio-only and still run in the Studio test place.
**Consequences:** Movement feel regressions (apex height, distances, frame-rate independence) are caught on every commit without opening Studio.

### ADR-015 — Graybox levels generated from code
**Status:** Accepted (M2)
**Decision:** The Movement Lab is built by `src/server/Levels/MovementLab.luau` at server start. Exact dimensions (gap widths, step heights, ramp angles) are reviewable in diffs and tied to the movement test plan. Final art levels (M6+) will be authored in Studio and exported as `.rbxm`.
